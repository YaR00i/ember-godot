"""Humanoid pose controls for VRoid. Uses Blender's bundled numpy, no installed addon.
Solves a single pose of the existing deform rig; commits ordinary bone keys.
"""
import bpy
import numpy as np
import pose_trajectory as trajectory
from collections import namedtuple
from mathutils import Matrix, Vector, Quaternion
from math import floor, sqrt
from bpy.props import EnumProperty, BoolProperty, IntProperty, StringProperty, PointerProperty
from bpy.app.handlers import persistent
from workshop_wrist import clamp_wrist, palm_frame

PREFIX='Body · '
BeltFrame = namedtuple('BeltFrame', 'reference up outward back arm_length weight progress')
TARGETS={'LHand':'J_Bip_L_Hand','RHand':'J_Bip_R_Hand','LFoot':'J_Bip_L_Foot','RFoot':'J_Bip_R_Foot','Pelvis':'J_Bip_C_Hips','Head':'J_Bip_C_Head','Chest':'J_Bip_C_Chest','Neck':'J_Bip_C_Neck'}
LABELS={'LHand':'Кисть Л','RHand':'Кисть П','LFoot':'Стопа Л','RFoot':'Стопа П','Pelvis':'Таз','Head':'Голова','Chest':'Грудь','Neck':'Шея'}
PIN_BONES = dict(TARGETS, LElbow='J_Bip_L_LowerArm', RElbow='J_Bip_R_LowerArm')
PIN_LABELS = dict(LABELS, LElbow='Локоть Л', RElbow='Локоть П')
BODY=['J_Bip_C_Hips','J_Bip_C_Spine','J_Bip_C_Chest','J_Bip_C_UpperChest','J_Bip_C_Neck','J_Bip_C_Head']
for side in 'LR':
    BODY += [f'J_Bip_{side}_{part}' for part in ('Shoulder','UpperArm','LowerArm','Hand','UpperLeg','LowerLeg','Foot')]
SESSION=None


def pose_frame(scene):
    return round(scene.frame_current + scene.frame_subframe, 4)


def set_pose_frame(scene, frame):
    scene.frame_set(floor(frame), subframe=frame-floor(frame))


def skew(v):
    x,y,z=v
    return np.array([[0,-z,y],[z,0,-x],[-y,x,0]],dtype=float)


def exp(v):
    a=np.linalg.norm(v)
    if a<1e-9:return np.eye(3)+skew(v)
    k=skew(v/a)
    return np.eye(3)+np.sin(a)*k+(1-np.cos(a))*(k@k)


def log(r):
    q=Matrix(r.tolist()).to_quaternion()
    if q.w<0:q.negate()
    a=2*np.arctan2(sqrt(q.x*q.x+q.y*q.y+q.z*q.z),max(1e-12,q.w))
    axis=np.array([q.x,q.y,q.z]);n=np.linalg.norm(axis)
    return axis*(a/n) if n>1e-10 else np.zeros(3)


def local_limit(c):
    return (c.type == 'LIMIT_ROTATION' and c.owner_space == 'LOCAL' and
            c.influence == 1 and c.euler_order != 'AUTO')

def rig_for(scene, *, check_constraints=True):
    r=scene.workshop_body_rig
    if not r or r.type!='ARMATURE':raise ValueError('Выбери скелет персонажа.')
    if any(n not in r.pose.bones for n in BODY if n != 'J_Bip_C_UpperChest'):raise ValueError('Для управления нужны кости профиля VRoid J_Bip.')
    ad=r.animation_data
    if not ad or not ad.action:raise ValueError('На скелете нужен активный клип Action.')
    if ad.use_tweak_mode or any(not t.mute for t in ad.nla_tracks):raise ValueError('Для этой пробы нужен один Action без активных NLA-дорожек.')
    if ad.action_blend_type!='REPLACE' or abs(ad.action_influence-1)>1e-6:raise ValueError('Для Action нужны Replace и Influence 1.')
    if not check_constraints:
        return r
    for name in BODY:
        if name not in r.pose.bones:
            continue
        for c in r.pose.bones[name].constraints:
            if c.mute or c.influence == 0 or (c.name == 'Ember · передача предмета' and scene.get('workshop_handoff_rig') == r):
                continue
            if not local_limit(c):
                raise ValueError('Для правки нужно запечь ограничение ' + name + ' / ' + c.name)

    return r


def controls(scene):
    return {k:next((o for o in scene.objects if o.get('workshop_body_point')==k),None) for k in TARGETS}


def create_diagnostic(scene):
    """Separate rigid segments driven by the same deform bones; no asset edits."""
    rig=scene.workshop_body_rig
    if any(o.get('workshop_body_diagnostic') for o in scene.objects):return
    coll=bpy.data.collections.new('Body Workshop · диагностический манекен');scene.collection.children.link(coll)
    colors={'C':(.57,.62,.68,1),'L':(.17,.51,.66,1),'R':(.85,.43,.16,1)}
    materials={}
    for key,color in colors.items():
        mat=bpy.data.materials.new('Body Diagnostic '+key);mat.diffuse_color=color;mat.use_nodes=True
        bsdf=mat.node_tree.nodes.get('Principled BSDF');bsdf.inputs['Base Color'].default_value=color;bsdf.inputs['Roughness'].default_value=.72
        materials[key]=mat
    selected=list(bpy.context.selected_objects);active=bpy.context.view_layer.objects.active
    def oval(name,bone,center,radii,rotation=None):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16,ring_count=8)
        obj=bpy.context.object;obj.name='Body Diagnostic · '+name
        for c in list(obj.users_collection):c.objects.unlink(obj)
        coll.objects.link(obj)
        rot=rotation or Quaternion()
        for v in obj.data.vertices:v.co=Vector(center)+rot@Vector(tuple(v.co[j]*radii[j] for j in range(3)))
        obj.matrix_world=rig.matrix_world.copy()
        group=obj.vertex_groups.new(name=bone);group.add(list(range(len(obj.data.vertices))),1.,'REPLACE')
        mod=obj.modifiers.new('Same character pose','ARMATURE');mod.object=rig
        key='L' if '_L_' in bone else 'R' if '_R_' in bone else 'C';obj.data.materials.append(materials[key])
        for p in obj.data.polygons:p.use_smooth=True
        obj['workshop_body_diagnostic']=True;obj.hide_select=True
    def segment(bone,end,width,depth=None):
        a=rig.data.bones[bone].head_local;b=rig.data.bones[end].head_local;d=b-a
        oval(bone,bone,(a+b)*.5,(width,depth or width,d.length*.48),d.to_track_quat('Z','Y'))
    oval('Pelvis','J_Bip_C_Hips',rig.data.bones['J_Bip_C_Hips'].head_local+Vector((0,0,.012)),(.12,.077,.065))
    for first,last,width,depth in [('Spine','Chest',.11,.073),('Chest','UpperChest',.125,.077),('UpperChest','Neck',.14,.078),('Neck','Head',.035,.035)]:
        if 'J_Bip_C_'+first not in rig.data.bones or 'J_Bip_C_'+last not in rig.data.bones: continue
        segment('J_Bip_C_'+first,'J_Bip_C_'+last,width,depth)
    head=rig.data.bones['J_Bip_C_Head'].head_local
    oval('Head','J_Bip_C_Head',head+Vector((0,-.009,.105)),(.093,.081,.118))
    # A small nose makes facing direction unambiguous in front/side checks.
    oval('Facing','J_Bip_C_Head',head+Vector((0,-.091,.105)),(.022,.023,.022))
    for side in 'LR':
        for first,last,width in [('Shoulder','UpperArm',.044),('UpperArm','LowerArm',.042),('LowerArm','Hand',.032),('UpperLeg','LowerLeg',.062),('LowerLeg','Foot',.046)]:
            segment(f'J_Bip_{side}_{first}',f'J_Bip_{side}_{last}',width)
        for joint,radius in [('LowerArm',.032),('LowerLeg',.044)]:
            bone=f'J_Bip_{side}_{joint}';oval(side+joint+' Joint',bone,rig.data.bones[bone].head_local,(radius,radius,radius))
        hand=rig.data.bones[f'J_Bip_{side}_Hand'].head_local
        oval(side+'Hand',f'J_Bip_{side}_Hand',hand+Vector((.035 if side=='L' else -.035,0,0)),(.05,.027,.023))
        foot=rig.data.bones[f'J_Bip_{side}_Foot'].head_local
        oval(side+'Foot',f'J_Bip_{side}_Foot',foot+Vector((0,-.045,-.04)),(.047,.09,.04))
    for o in bpy.context.selected_objects:o.select_set(False)
    for o in selected:o.select_set(True)
    bpy.context.view_layer.objects.active=active


def diagnostic_update(scene,context):
    rig=scene.workshop_body_rig
    if not rig:return
    enabled=scene.workshop_body_diagnostic
    if enabled:create_diagnostic(scene)
    for o in scene.objects:
        if o.get('workshop_body_diagnostic'):
            o.hide_set(not enabled);o.hide_render=not enabled
        elif o.type=='MESH' and any(m.type=='ARMATURE' and m.object==rig for m in o.modifiers):
            if enabled:
                if 'workshop_body_original_visibility' not in o:o['workshop_body_original_visibility']=[o.hide_get(),o.hide_render]
                o.hide_set(True);o.hide_render=True
            elif 'workshop_body_original_visibility' in o:
                hidden,render=o['workshop_body_original_visibility'];o.hide_set(hidden);o.hide_render=render
                del o['workshop_body_original_visibility']


def create_controls(scene):
    existing=controls(scene)
    coll=bpy.data.collections.get('Управление позой') or bpy.data.collections.get('Body Workshop · шесть точек')
    if not coll:
        coll=bpy.data.collections.new('Управление позой');scene.collection.children.link(coll)
    for k in TARGETS:
        o=existing[k]
        if not o:
            o=bpy.data.objects.new(PREFIX+LABELS[k],None);coll.objects.link(o)
            o['workshop_body_point']=k
        o.empty_display_type='SPHERE';o.empty_display_size=.045 if k!='Pelvis' else .065
        o.show_in_front=True;o.hide_render=True;o.show_name=True
        o.rotation_mode='QUATERNION';o.lock_scale=(True,True,True)
        o.color=(.2,.8,1,1) if k.startswith('L') else (1,.4,.15,1)
        existing[k]=o
    return existing


class PoseSession:
    def __init__(self,context):
        self.rig=rig_for(context.scene);self.frame=pose_frame(context.scene)
        self.action=self.rig.animation_data.action
        self.names=sorted((n for n in BODY if n in self.rig.pose.bones),key=lambda n:len(self.rig.data.bones[n].parent_recursive))
        self.idx={n:i for i,n in enumerate(self.names)}
        self.parents=[next((self.idx[parent.name] for parent in self.rig.data.bones[n].parent_recursive if parent.name in self.idx),-1) for n in self.names]
        self.base_basis={n:self.rig.pose.bones[n].matrix_basis.copy() for n in self.names}
        self.world=np.array(self.rig.matrix_world)
        mats=[np.array(self.rig.matrix_world@self.rig.pose.bones[n].matrix) for n in self.names]
        self.base=np.stack([np.linalg.inv(mats[p])@m if p>=0 else m for p,m in zip(self.parents,mats)])
        self.local=self.base.copy();self.root_origin=self.base[0,:3,3].copy()
        self.limits = {}
        for i, name in enumerate(self.names):
            bone = self.rig.pose.bones[name]
            rules = [c for c in bone.constraints if not c.mute and local_limit(c)]
            if rules and bone.parent:
                rest = bone.parent.bone.matrix_local.inverted() @ bone.bone.matrix_local
                self.limits[i] = rest.to_quaternion().to_matrix(), rules
        self.wrists={}
        for k in ('LHand','RHand'):
            bone=self.rig.data.bones[TARGETS[k]]
            frame=palm_frame(self.rig.data.bones,bone)
            rest=(bone.parent.matrix_local.inverted()@bone.matrix_local).to_3x3()
            self.wrists[k]=(np.array(frame),np.array(rest))
        self.points=create_controls(context.scene)
        for k,o in self.points.items():
            o.hide_set(False);o.hide_select=False;o.matrix_world=Matrix(self.control_matrix(k,mats).tolist())
        # Endpoint rotations are applied after solving the position.
        self.rot_vars=[i for i,n in enumerate(self.names) if n not in [TARGETS[k] for k in ('LHand','RHand','LFoot','RFoot','Head')]]
        self.axes={i:np.eye(3) for i in self.rot_vars}
        self.hinges={}
        # Elbows/knees bend in the source pose's plane; they are not ball joints.
        # Joint positions, not display-bone Y axes, define this imported J_Bip rig.
        for side in 'LR':
            for upper,lower,end in (('UpperArm','LowerArm','Hand'),('UpperLeg','LowerLeg','Foot')):
                i=self.idx[f'J_Bip_{side}_{lower}'];a=self.idx[f'J_Bip_{side}_{upper}'];e=self.idx[f'J_Bip_{side}_{end}']
                u=mats[i][:3,3]-mats[a][:3,3];v=mats[e][:3,3]-mats[i][:3,3]
                u/=np.linalg.norm(u);v/=np.linalg.norm(v)
                angle=np.arccos(np.clip(u@v,-1,1));axis=np.cross(u,v)
                if np.linalg.norm(axis)<.01:
                    axis=mats[i][:3,:3]@np.array([1.,0.,0.]) if lower=='LowerLeg' else self.neutral_elbow_normal(a,i,mats)
                axis=np.array(Matrix(mats[i].tolist()).to_quaternion().inverted() @ Vector(axis).normalized())
                self.axes[i]=axis[:,None];self.hinges[i]=(axis,angle)
        self.col={};self.count=3
        for i in self.rot_vars:
            self.col[i]=self.count;self.count+=self.axes[i].shape[1]
        self.anc=[]
        for i in range(len(self.names)):
            chain=[];p=self.parents[i]
            while p>=0:chain.append(p);p=self.parents[p]
            self.anc.append(chain)
        context.view_layer.update()
        self.elbows = {}
        self.shoulders = {}
        self.authored_elbows = set()
        for side, title in (("L","Л"),("R","П")):
            shoulder = next((o for o in context.scene.objects if o.get("workshop_shoulder_control") == side), None)
            if shoulder is None:
                shoulder = bpy.data.objects.new(PREFIX + "Плечо " + title, None)
                self.points[side+"Hand"].users_collection[0].objects.link(shoulder)
                shoulder["workshop_shoulder_control"] = side
            shoulder.empty_display_type = 'SPHERE'
            shoulder.empty_display_size = .034
            shoulder.show_in_front = shoulder.show_name = shoulder.hide_render = True
            shoulder.rotation_mode = 'QUATERNION'
            shoulder.lock_scale = (True, True, True)
            shoulder.hide_set(False)
            self.shoulders[side] = shoulder
            name = PREFIX + "Локоть " + title
            point = next((o for o in context.scene.objects if o.get("workshop_elbow_control") == side), None)
            if point is None:
                point = bpy.data.objects.new(name, None)
                self.points[side+"Hand"].users_collection[0].objects.link(point)
                point["workshop_elbow_control"] = side
            point.empty_display_type = 'CUBE'
            point.empty_display_size = .023
            point.hide_set(False)
            point.show_in_front = point.show_name = True
            point.rotation_mode = 'QUATERNION'
            point.lock_scale = (True,True,True)
            self.elbows[side] = point
        self.sync_elbows()
        self.targets={k:np.array(o.matrix_world) for k,o in self.points.items()}
        self.published={k:m.copy() for k,m in self.targets.items()}
        self.active=set();self.reference=self.local.copy()
        self.hand_hold=None
        self.last_signature=self.signature(context.scene)
        self.last_error=0.;self.solve_ms=0.;self.dirty=False
        self.pin_positions = {}
        for key in context.scene.get("workshop_pose_pins", "").split():
            if key in PIN_BONES:
                self.pin_positions[key] = self.bone_position(key)
        self.update_locks()

    def bone_position(self, key):
        return np.array(self.rig.matrix_world @ self.rig.pose.bones[PIN_BONES[key]].head)

    def update_locks(self):
        for key, obj in self.handles().items():
            locked = key in self.pin_positions
            if key.endswith('Shoulder'):
                locked = any(key[0]+part in self.pin_positions for part in ('Hand','Elbow'))
            obj.lock_location = (locked,) * 3
            if key.endswith(('Elbow','Shoulder')):
                obj.lock_rotation = obj.lock_location[:]

    def handles(self):
        return dict(self.points, **{side+'Elbow':obj for side,obj in self.elbows.items()},
                    **{side+'Shoulder':obj for side,obj in self.shoulders.items()})

    def toggle_pin(self, scene, key):
        if key in self.pin_positions:
            del self.pin_positions[key]
        else:
            self.pin_positions[key] = self.bone_position(key)
            if key in self.points:
                self.targets[key][:3,3] = self.pin_positions[key]
                self.points[key].location = self.pin_positions[key]
        scene["workshop_pose_pins"] = " ".join(sorted(self.pin_positions))
        self.active.discard(key)
        self.reference = self.local.copy()
        self.hand_hold = None
        self.update_locks()
        bpy.context.view_layer.update()
        self.published = {k:np.array(o.matrix_world) for k,o in self.points.items()}
        self.last_signature = self.signature(scene)
        self.checkpoint(scene)

    def checkpoint(self, scene):
        # ID properties participate in Blender's native transform undo steps.
        scene["workshop_pose_basis"] = np.array([self.rig.pose.bones[n].matrix_basis for n in self.names]).ravel()
        scene["workshop_pose_handles"] = np.array([o.matrix_basis for o in self.handles().values()]).ravel()
        # A drag can be committed by Blender before our update timer runs. Keep
        # the solver's starting state so that replay of that final delta is exact.
        state = {"local": self.local.ravel(), "reference": self.reference.ravel(),
                 "active": " ".join(sorted(self.active)), "elbows": " ".join(sorted(self.authored_elbows))}
        if self.hand_hold is not None:
            pose, anchor, radius = self.hand_hold
            state.update(held=pose.ravel(), anchor=anchor, radius=radius)
        scene["workshop_pose_solver"] = state

    def sync_elbows(self):
        for side, point in self.elbows.items():
            pos = self.rig.matrix_world @ self.rig.pose.bones[f"J_Bip_{side}_LowerArm"].head
            point.location = pos
            mat = self.rig.matrix_world @ self.rig.pose.bones[f"J_Bip_{side}_UpperArm"].matrix
            self.shoulders[side].matrix_world = Matrix.LocRotScale(mat.translation, mat.to_quaternion(), None)
        self.remember_elbows()

    def remember_elbows(self):
        self.elbow_positions = {k:o.location.copy() for k,o in self.elbows.items()}
        self.elbow_rotations = {k:o.rotation_quaternion.copy() for k,o in self.elbows.items()}
        self.shoulder_matrices = {k:o.matrix_basis.copy() for k,o in self.shoulders.items()}

    def signature(self,scene):
        return (tuple(v for o in self.points.values() for row in o.matrix_world for v in row)
                + tuple(v for o in self.elbows.values() for v in (*o.location,*o.rotation_quaternion))
                + tuple(v for o in self.shoulders.values() for row in o.matrix_basis for v in row)
                + (scene.workshop_body_pin_left,scene.workshop_body_pin_right,scene.workshop_body_follow_hands))

    def fk(self, local=None):
        result=[]
        for p,m in zip(self.parents,self.local if local is None else local):result.append(result[p]@m if p>=0 else m.copy())
        return np.stack(result)

    def control_matrix(self,key,world):
        matrix=world[self.idx[TARGETS[key]]].copy()
        if key in self.wrists:
            frame,_=self.wrists[key]
            matrix[:3,:3]=matrix[:3,:3]@frame
        return matrix

    def limit_joint(self,i):
        if i in self.hinges:
            axis,start=self.hinges[i]
            delta=float(log(self.base[i,:3,:3].T@self.local[i,:3,:3])@axis)
            angle=np.clip(start+delta,0. if start<.035 else .035,np.deg2rad(145))
            self.local[i,:3,:3]=self.base[i,:3,:3]@exp(axis*(angle-start))
        else:
            n=self.names[i]
            # Editing envelope around the authored pose. These intentionally retain
            # the imported pose; they are not claims of universal anatomical limits.
            limit=25 if 'Neck' in n else 35 if n.endswith('Head') else 20 if 'Shoulder' in n else 16 if any(s in n for s in ('Spine','Chest')) else 65 if 'UpperArm' in n else 50 if 'UpperLeg' in n else 40
            delta=log(self.base[i,:3,:3].T@self.local[i,:3,:3]);length=np.linalg.norm(delta)
            if length>np.deg2rad(limit):self.local[i,:3,:3]=self.base[i,:3,:3]@exp(delta*(np.deg2rad(limit)/length))
            if 'UpperArm' in n:
                bones = self.rig.data.bones
                rotation = Matrix(self.local[i].tolist()).to_quaternion()
                reference = Matrix(self.base[i].tolist()).to_quaternion()
                bounded = trajectory.limit_upper_arm(bones[n], bones[n.replace('UpperArm','LowerArm')], rotation, reference)
                self.local[i,:3,:3] = np.array((bounded @ rotation.inverted()).to_matrix()) @ self.local[i,:3,:3]

        self.apply_rig_limits(i)

    def apply_rig_limits(self,i):
        if i in self.limits:
            rest, rules = self.limits[i]
            basis = rest.transposed() @ Matrix(self.local[i,:3,:3].tolist())
            for rule in rules:
                angles = basis.to_euler(rule.euler_order)
                for axis in 'xyz':
                    if getattr(rule, 'use_limit_' + axis):
                        value = getattr(angles, axis)
                        setattr(angles, axis, min(getattr(rule, 'max_' + axis), max(getattr(rule, 'min_' + axis), value)))
                basis = angles.to_matrix()
            self.local[i,:3,:3] = np.array(rest @ basis)

    def solve(self,scene,iterations=40):
        import time
        then=time.perf_counter()
        for side, point in self.shoulders.items():
            if not np.allclose(point.matrix_basis, self.shoulder_matrices[side], atol=1e-6, rtol=0):
                return self.move_shoulder(scene, side)
        for side, point in self.elbows.items():
            delta = point.rotation_quaternion @ self.elbow_rotations[side].inverted()
            if delta.w < 0: delta.negate()
            if (point.location-self.elbow_positions[side]).length > .00001 or max(abs(delta.x),abs(delta.y),abs(delta.z)) > .00001:
                return self.move_elbow(scene, side, delta)
        incoming={k:np.array(o.matrix_world) for k,o in self.points.items()}
        changed={k for k in TARGETS if np.max(np.abs(incoming[k]-self.published[k]))>1e-6}
        wrist_turns={k for k in changed & self.wrists.keys()
                     if np.max(np.abs(incoming[k][:3,:3]-self.published[k][:3,:3]))>1e-6}
        if changed and changed!=self.active:
            self.reference=self.local.copy();self.active=changed;self.hand_hold=None
        for k in changed:self.targets[k]=incoming[k]
        hands = self.active & self.wrists.keys()
        arms_only = bool(hands) and hands == self.active and not scene.workshop_body_follow_hands
        belt_frame = None
        if scene.workshop_body_follow_hands and len(hands) == 1 and hands == self.active:
            key = next(iter(hands))
            current = self.fk()
            belt_frame = self.belt_frame(key,current)
            shoulder = current[self.idx[f'J_Bip_{key[0]}_UpperArm'],:3,3]
            # A reachable hand on the belt does not require translating the trunk.
            # Keep full-body follow for targets that need the additional reach.
            arms_only = belt_frame.weight > .5 and np.linalg.norm(self.targets[key][:3,3]-shoulder) < .96*belt_frame.arm_length
        if arms_only:
            goals = hands | self.pin_positions.keys()
            goals.update(key for key, pinned in (('LFoot', scene.workshop_body_pin_left),
                                                  ('RFoot', scene.workshop_body_pin_right)) if pinned)
            for key in sorted(hands):
                # A palm rotation may follow a drag whose target was out of reach.
                # Re-solving that old position changes the elbow and shoulder during R.
                if key in changed and np.linalg.norm(incoming[key][:3,3]-self.published[key][:3,3]) > 1e-6:
                    self.reach_arm(key, belt_frame)
            world = self.fk()
        else:
            world, goals = self.solve_body(scene, iterations, changed)
        # Only active endpoints retain a world orientation. A passive head keeps
        # its local neck relationship; a passive hand and its grip follow the arm.
        for k in ('LHand','RHand','LFoot','RFoot','Head'):
            if arms_only and k not in hands: continue
            i=self.idx[TARGETS[k]];p=self.parents[i]
            if k in self.wrists:
                if k in wrist_turns:
                    frame,rest=self.wrists[k]
                    if arms_only:
                        self.turn_forearm(k, world)
                        world = self.fk()
                    parent_rot = Matrix(world[p].tolist()).to_quaternion()
                    goal_rot = Matrix(self.targets[k].tolist()).to_quaternion()
                    local=np.array((parent_rot.inverted() @ goal_rot).to_matrix())@frame.T
                    delta=frame.T@rest.T@local@frame
                    self.local[i,:3,:3]=rest@frame@np.array(clamp_wrist(Matrix(delta.tolist())))@frame.T
                elif k not in goals:
                    self.local[i,:3,:3]=self.reference[i,:3,:3]
            else:
                self.local[i,:3,:3]=world[p,:3,:3].T@self.targets[k][:3,:3] if k in goals else self.reference[i,:3,:3]
            if k=='Head' and k in goals:self.limit_joint(i)
        world=self.fk();inv=self.rig.matrix_world.inverted()
        edited = {f'J_Bip_{key[0]}_{part}' for key in hands for part in ('Shoulder','UpperArm','LowerArm','Hand')}
        for i,n in enumerate(self.names):
            if arms_only and n not in edited: continue
            b=self.rig.pose.bones[n]
            parent_pose=(inv@Matrix(world[self.parents[i]].tolist()) if self.parents[i]>=0 else b.parent.matrix.copy()) if b.parent else Matrix.Identity(4)
            basis=b.bone.convert_local_to_pose(inv@Matrix(world[i].tolist()),b.bone.matrix_local,
                parent_matrix=parent_pose,parent_matrix_local=b.parent.bone.matrix_local if b.parent else Matrix.Identity(4),invert=True)
            b.matrix_basis=basis
        # The targets below use the FK result. Evaluate bones and control objects together.
        self.errors={k:float(np.linalg.norm(world[self.idx[n],:3,3]-self.targets[k][:3,3])) for k,n in TARGETS.items()}
        self.last_error=max((self.errors[k] for k in goals if k in self.errors),default=0.)
        self.angular_errors={k:float(np.rad2deg(np.linalg.norm(log(self.control_matrix(k,world)[:3,:3].T@self.targets[k][:3,:3]))))
                             for k in self.active if k not in self.wrists or k in wrist_turns}
        angular_error=max(self.angular_errors.values(),default=0.)
        for k,o in self.points.items():
            if k not in goals:
                matrix=self.control_matrix(k,world)
                o.matrix_world=Matrix(matrix.tolist());self.targets[k]=matrix
                self.errors[k]=0.
            elif k in self.wrists and k not in wrist_turns:
                # During G, keep the position goal and show the wrist's actual
                # orientation so the next local-axis R starts from the palm.
                matrix=self.control_matrix(k,world)
                matrix[:3,3]=self.targets[k][:3,3]
                o.matrix_world=Matrix(matrix.tolist());self.targets[k]=matrix
        bpy.context.view_layer.update()
        self.published={k:np.array(o.matrix_world) for k,o in self.points.items()}
        self.sync_elbows()
        self.solve_ms=(time.perf_counter()-then)*1000;self.dirty=True
        self.last_signature=self.signature(scene)
        self.checkpoint(scene)
        limit_hint=' · предел кисти' if wrist_turns and angular_error>2 else ' · предел позы' if self.last_error>.015 or angular_error>2 else ''
        scene.workshop_body_status=f'Кадр {self.frame} · до цели {self.last_error*100:.2f} см'+(f' · поворот {angular_error:.1f}°' if angular_error>.5 else '')+limit_hint
        return world

    def write_joint_rotation(self, bone, target_local):
        current = (bone.parent.matrix.inverted() @ bone.matrix).to_quaternion()
        basis = bone.matrix_basis
        rotation = basis.to_quaternion() @ current.inverted() @ target_local
        bone.matrix_basis = Matrix.LocRotScale(basis.translation, rotation.normalized(), basis.to_scale())

    def sync_arm_edit(self, scene, side, status):
        """Publish the evaluated FK chain after a manual edit; the hand follows it."""
        bpy.context.view_layer.update()
        for part in ('Shoulder','UpperArm','LowerArm','Hand'):
            bone = self.rig.pose.bones[f'J_Bip_{side}_{part}']
            self.local[self.idx[bone.name]] = np.array(bone.parent.matrix.inverted() @ bone.matrix)
        world = self.fk()
        key = side+'Hand'
        self.points[key].matrix_world = Matrix(self.control_matrix(key, world).tolist())
        bpy.context.view_layer.update()
        self.targets[key] = np.array(self.points[key].matrix_world)
        self.published[key] = self.targets[key].copy()
        self.reference = self.local.copy()
        self.active.clear()
        self.hand_hold = None
        self.sync_elbows()
        self.dirty = True
        self.last_signature = self.signature(scene)
        self.checkpoint(scene)
        scene.workshop_body_status = status
        return world

    def move_shoulder(self, scene, side):
        if any(side+part in self.pin_positions for part in ('Elbow','Hand')):
            self.sync_elbows()
            self.last_signature = self.signature(scene)
            scene.workshop_body_status = 'Для свободного плеча открепи локоть и кисть этой руки.'
            return self.fk()
        mat = self.shoulders[side].matrix_basis
        before = self.shoulder_matrices[side]
        collar, upper, lower = [self.rig.pose.bones[f'J_Bip_{side}_{part}'] for part in ('Shoulder','UpperArm','LowerArm')]
        if (mat.translation-before.translation).length > 1e-6:
            # Translate the socket along the clavicle's arc, retaining its length.
            bone, tip = collar, upper
            pivot = self.rig.matrix_world @ collar.head
            ray = mat.translation-pivot
            turn = (before.translation-pivot).rotation_difference(ray) if ray.length > 1e-6 else Quaternion()
        else:
            # R pivots the humerus independently around the visible socket.
            bone, tip = upper, lower
            turn = mat.to_quaternion() @ before.to_quaternion().inverted()
        parent = (self.rig.matrix_world @ bone.parent.matrix).to_quaternion()
        current = (bone.parent.matrix.inverted() @ bone.matrix).to_quaternion()
        desired = parent.inverted() @ turn @ parent @ current
        if bone == collar:
            desired = trajectory.limit_swing_twist(bone.bone, tip.bone, desired, current, 35, 28)
        else:
            desired = trajectory.limit_upper_arm(bone.bone, tip.bone, desired, current)
        self.write_joint_rotation(bone, desired)
        return self.sync_arm_edit(scene,side,'Положение плеча' if bone == collar else 'Поворот руки в плече')

    def elbow_yaw(self, scene, side, angle):
        if side+'Hand' in self.pin_positions or side+'Elbow' in self.pin_positions:
            self.sync_elbows()
            self.last_signature = self.signature(scene)
            scene.workshop_body_status = 'Для бокового сгиба открепи локоть и кисть этой руки.'
            return self.fk()
        world = self.fk()
        upper, lower, hand = [self.idx[f'J_Bip_{side}_{part}'] for part in ('UpperArm','LowerArm','Hand')]
        up = Vector(world[self.idx[TARGETS['Neck']],:3,3]-world[self.idx[TARGETS['Pelvis']],:3,3]).normalized()
        direction = Vector(world[hand,:3,3]-world[lower,:3,3])
        self.aim_forearm(lower, hand, Matrix(world[upper].tolist()).to_quaternion(), Quaternion(up,angle) @ direction)
        self.write_joint_rotation(self.rig.pose.bones[self.names[lower]], Matrix(self.local[lower].tolist()).to_quaternion())
        return self.sync_arm_edit(scene, side, 'Боковой поворот локтя')

    def move_elbow(self, scene, side, delta):
        key = side+'Hand'
        hand = TARGETS[key]
        target = self.rig.matrix_world @ self.rig.pose.bones[hand].matrix
        shoulder, elbow = (self.rig.matrix_world @ self.rig.pose.bones[f'J_Bip_{side}_{part}'].head
                           for part in ('UpperArm','LowerArm'))
        axis = (target.translation-shoulder).normalized()
        pole = self.elbows[side].location.copy()
        vector = Vector((delta.x,delta.y,delta.z))
        if vector.length > .00001:
            # R Z on the unparented cube is a single lateral adjustment.
            if abs(vector.z) > .99999*vector.length:
                return self.elbow_yaw(scene, side, 2*np.arctan2(vector.z,delta.w))
            # Native R reports a view/axis rotation. Its signed angle controls the
            # swivel about the shoulder-to-wrist line, in every viewport.
            dominant = max(vector, key=abs)
            angle = np.copysign(2*np.arctan2(vector.length,delta.w), dominant)
            pole = shoulder + Quaternion(axis,angle) @ (elbow-shoulder)
        try:
            trajectory.fit_contact(bpy.context,self.rig,hand,target,pole,keep_palm=key in self.pin_positions)
        except ValueError as exc:
            scene.workshop_body_status = str(exc)
        else:
            mats = [np.array(self.rig.matrix_world @ self.rig.pose.bones[n].matrix) for n in self.names]
            self.local = np.stack([np.linalg.inv(mats[p])@m if p>=0 else m for p,m in zip(self.parents,mats)])
            self.reference = self.local.copy()
            self.active = {key}
            self.authored_elbows.add(side)
            self.hand_hold = None
            matrix = self.control_matrix(key, mats)
            self.points[key].matrix_world = Matrix(matrix.tolist())
            bpy.context.view_layer.update()
            self.targets[key] = np.array(self.points[key].matrix_world)
            self.published[key] = self.targets[key].copy()
            self.dirty = True
            actual = self.rig.matrix_world @ self.rig.pose.bones[f'J_Bip_{side}_LowerArm'].head
            def radial(position):
                ray = position-shoulder
                return ray-axis*ray.dot(axis)
            remaining = radial(actual).angle(radial(pole),0.)
            scene.workshop_body_status = 'Разворот локтя' if remaining < .04 else f'Предел разворота локтя · осталось {np.rad2deg(remaining):.0f}°'
        self.sync_elbows()
        self.last_signature = self.signature(scene)
        self.checkpoint(scene)
        return self.fk()

    def neutral_elbow_normal(self, upper, lower, world):
        bones = self.rig.data.bones
        rest = bones[self.names[upper]]
        lateral = bones[TARGETS['LHand']].head_local - bones[TARGETS['RHand']].head_local
        up = bones[TARGETS['Neck']].head_local - bones[TARGETS['Pelvis']].head_local
        axis = (bones[self.names[lower]].head_local-rest.head_local).cross(lateral.cross(up))
        rotation = Matrix(world[upper].tolist()).to_quaternion() @ rest.matrix_local.to_quaternion().inverted()
        return rotation @ axis

    def turn_forearm(self, key, world):
        """Share an authored palm turn with forearm pronation while keeping the wrist in place."""
        hand = self.idx[TARGETS[key]]
        lower = self.parents[hand]
        upper = self.parents[lower]
        bones = self.rig.data.bones
        axis = (bones[self.names[lower]].matrix_local.inverted() @ bones[self.names[hand]].head_local).normalized()
        along = Vector((0,1,0)).rotation_difference(axis)
        rest = bones[self.names[upper]].matrix_local.to_quaternion().inverted() @ bones[self.names[lower]].matrix_local.to_quaternion()
        local = Matrix(self.local[lower].tolist()).to_quaternion()
        _, twist = (along.inverted() @ rest.inverted() @ local @ along).to_swing_twist('Y')
        segment = Matrix(world[lower].tolist()).to_quaternion()
        palm = Matrix(self.control_matrix(key,world).tolist()).to_quaternion()
        goal = Matrix(self.targets[key].tolist()).to_quaternion()
        basis = segment @ along
        _, requested = (basis.inverted() @ goal @ palm.inverted() @ basis).to_swing_twist('Y')
        low = min(twist, np.deg2rad(-80))
        high = max(twist, np.deg2rad(80))
        preferred = float(np.clip(twist + requested*.9, low, high))
        frame, wrist_rest = (Matrix(m.tolist()).to_quaternion() for m in self.wrists[key])
        best = None
        for value in (preferred, twist, *np.linspace(low,high,33)):
            roll = Quaternion(axis,value-twist)
            wrist = frame.inverted() @ wrist_rest.inverted() @ (segment @ roll).inverted() @ goal
            # goal is the palm control orientation, already in the palm frame.
            allowed = clamp_wrist(wrist.to_matrix()).to_quaternion()
            miss = 2*np.arccos(min(1.,abs(allowed.dot(wrist))))
            cost = (max(0.,miss-.001), abs(value-preferred))
            if best is None or cost < best[0]: best = cost,roll
            if cost == (0.,0.): break
        self.local[lower,:3,:3] = self.local[lower,:3,:3] @ np.array(best[1].to_matrix())

    def belt_frame(self, key, world):
        """Torso axes, waist proximity and progress across the back, in rig proportions."""
        side = key[0]
        ref = self.fk(self.reference)
        upper, lower, hand = [self.idx[f'J_Bip_{side}_{part}'] for part in ('UpperArm','LowerArm','Hand')]
        other = self.idx[f"J_Bip_{'L' if side == 'R' else 'R'}_UpperArm"]
        shoulder = Vector(ref[upper,:3,3])
        hip = Vector(ref[self.idx[TARGETS['Pelvis']],:3,3])
        up = (Vector(ref[self.idx[TARGETS['Neck']],:3,3])-hip).normalized()
        across = shoulder - Vector(ref[other,:3,3])
        across -= up * across.dot(up)
        outward = across.normalized()
        back = up.cross(outward) * (1 if side=='L' else -1)
        length = (np.linalg.norm(world[upper,:3,3]-world[lower,:3,3])
                  + np.linalg.norm(world[lower,:3,3]-world[hand,:3,3]))
        target = Vector(self.targets[key][:3,3])
        ray = target-shoulder
        belt = float(np.clip((-ray.dot(up)/length-.12)/.18,0,1)
                     * np.clip((ray.dot(back)/length+.12)/.15,0,1)
                     * np.clip((.85-ray.dot(back)/length)/.25,0,1)
                     * np.clip((.82-ray.dot(outward)/length)/.35,0,1)
                     * np.clip(((target-hip).dot(up)/length+.18)/.18,0,1))
        half_width = max(.5*across.length, 1e-6)
        def across_back(lateral):
            t = float(np.clip((.26*half_width-lateral)/(1.50*half_width),0,1))
            return t*t*(3.-2.*t)
        progress = across_back(ray.dot(outward))
        if side in self.authored_elbows:
            # Keep a hand-placed elbow at its authored wrist position. Resume
            # automatic adduction gradually if the wrist travels farther inwards.
            previous_hand = Vector(ref[hand,:3,3])-shoulder
            belt *= float(np.clip((progress-across_back(previous_hand.dot(outward)))/.35,0,1))
        return BeltFrame(ref, up, outward, back, length, belt, progress)

    def aim_forearm(self, lower, hand, upper_world_rotation, direction):
        """Aim the lower arm in world space while retaining its authored axial roll."""
        bone = self.rig.data.bones[self.names[lower]]
        hand_bone = self.rig.data.bones[self.names[hand]]
        axis = (bone.matrix_local.inverted() @ hand_bone.head_local).normalized()
        rest = bone.parent.matrix_local.to_quaternion().inverted() @ bone.matrix_local.to_quaternion()
        current = Matrix(self.local[lower].tolist()).to_quaternion()
        axial_frame = Vector((0,1,0)).rotation_difference(axis)
        _, twist = (axial_frame.inverted() @ rest.inverted() @ current @ axial_frame).to_swing_twist('Y')
        desired = (upper_world_rotation @ rest).inverted() @ direction.normalized()
        new = rest @ axis.rotation_difference(desired) @ Quaternion(axis,twist)
        self.local[lower,:3,:3] = np.array((new @ current.inverted()).to_matrix()) @ self.local[lower,:3,:3]

    def reach_arm(self, key, belt_frame=None):
        """Solve shoulder and elbow in the author’s bend plane, leaving the trunk still."""
        if key in self.pin_positions:
            return
        side = key[0]
        upper, lower, hand = [self.idx[f'J_Bip_{side}_{part}'] for part in ('UpperArm','LowerArm','Hand')]
        world = self.fk()
        shoulder, elbow, palm = [Vector(world[i,:3,3]) for i in (upper, lower, hand)]
        target = Vector(self.targets[key][:3,3])
        if (target-palm).length < 1e-6:
            return
        clav = self.idx[f'J_Bip_{side}_Shoulder']
        ref, up, outward, back, length, belt, medial_reach = belt_frame or self.belt_frame(key, world)
        sign = 1 if side == 'L' else -1
        ref_shoulder = Vector(ref[upper,:3,3])
        hand_step = (target-palm).length
        def behind_flank(point):
            ray = point-ref_shoulder
            # A fist resting on the flank should be reachable by bending the elbow.
            # Engage the girdle gradually as the hand moves behind and towards the spine.
            depth = np.clip((ray.dot(back)/length-.04)/.24,0,1)
            medial = np.clip((.23-ray.dot(outward)/length)/.38,0,1)
            t = float(depth * medial)
            return t*t*(3.-2.*t)
        if side+'Elbow' not in self.pin_positions:
            ref_hand = Vector(ref[hand,:3,3])
            change = behind_flank(target)-behind_flank(ref_hand)
            angle = -np.deg2rad(14)*change
            parent_q = Matrix(world[self.parents[clav]].tolist()).to_quaternion()
            collar = (ref_shoulder-Vector(ref[clav,:3,3])).normalized()
            tilt = np.deg2rad(10)*change
            turn = Quaternion(parent_q.inverted() @ up, sign*angle)
            turn @= Quaternion(parent_q.inverted() @ collar, sign*tilt)
            ref_rot = Matrix(self.reference[clav].tolist()).to_quaternion()
            bones = self.rig.data.bones
            if belt:
                neutral = bones[self.names[upper]].head_local-bones[self.names[clav]].head_local
                rest_parent = bones[self.names[self.parents[clav]]].matrix_local.to_quaternion()
                neutral = (parent_q @ rest_parent.inverted() @ neutral).normalized()
                authored_forward = np.arctan2(neutral.dot(back)*collar.dot(outward)-neutral.dot(outward)*collar.dot(back),
                                              neutral.dot(back)*collar.dot(back)+neutral.dot(outward)*collar.dot(outward))
                yaw = np.clip(np.deg2rad(16)-authored_forward,0.,np.deg2rad(14))*medial_reach
                turn = Quaternion(parent_q.inverted() @ up, -sign*yaw).slerp(turn,1.-belt)
            bounded = trajectory.limit_swing_twist(bones[self.names[clav]],bones[self.names[upper]],
                                                   turn @ ref_rot,ref_rot,35,28)
            if belt:
                previous = Matrix(self.local[clav].tolist()).to_quaternion()
                gap = previous.rotation_difference(bounded).angle
                gap = min(gap, 2*np.pi-gap)
                bounded = previous.slerp(bounded,min(1.,4.*hand_step/(length*max(gap,1e-6))))
            self.local[clav,:3,:3] = np.array((bounded @ ref_rot.inverted()).to_matrix()) @ self.reference[clav,:3,:3]
            self.apply_rig_limits(clav)
            world = self.fk()
            shoulder, elbow, palm = [Vector(world[i,:3,3]) for i in (upper,lower,hand)]
        first, second = elbow-shoulder, palm-elbow
        upper_length, lower_length = first.length, second.length
        old_aim = (palm-shoulder).normalized()
        normal = first.normalized().cross(second.normalized())
        if normal.length < .025:
            # At extension the cross product is unreliable. Infer the flexion
            # direction in the humanoid's rest frame, then follow the upper arm roll.
            normal = self.neutral_elbow_normal(upper, lower, world)
        normal = (normal - first.normalized()*normal.dot(first.normalized())).normalized()
        bend = float(np.arctan2(normal.dot(first.cross(second)), first.dot(second)))
        max_bend = max(trajectory.MAX_ELBOW_BEND, bend)
        if side+'Elbow' in self.pin_positions:
            ray = target-elbow
            desired = np.arctan2(normal.dot(first.cross(ray)), first.dot(ray))
            flex = float(np.clip(desired, 0, max_bend))
        else:
            ray = target-shoulder
            aim = ray.normalized() if ray.length > 1e-6 else old_aim
            min_reach = np.sqrt(upper_length**2+lower_length**2+2*upper_length*lower_length*np.cos(max_bend))
            distance = np.clip(ray.length, min_reach, upper_length+lower_length)
            cosine = (distance**2-upper_length**2-lower_length**2)/(2*upper_length*lower_length)
            flex = float(np.arccos(np.clip(cosine,-1,1)))
            # Parallel transport the bend plane, including a pole chosen by the author.
            transported = old_aim.rotation_difference(aim) @ normal
            pole = aim.cross(transported).normalized()
            along = (upper_length**2-lower_length**2+distance**2)/(2*distance)
            parent = Matrix(world[self.parents[upper]].tolist()).to_quaternion()
            current = Matrix(self.local[upper].tolist()).to_quaternion()
            bones = self.rig.data.bones
            height = np.sqrt(max(0.,upper_length**2-along**2))
            if belt > .001 and height > .00001:
                # The elbow lies on a circle perpendicular to the shoulder–wrist
                # line. Project a torso-relative pole onto it: outward at the flank,
                # alongside the lower ribs as the wrist crosses behind the back.
                side_pole = .65*outward + .62*back - .42*up
                tucked = .02*outward + .29*back - .96*up
                preferred = upper_length*side_pole.lerp(tucked, medial_reach) - aim*along
                radial = preferred-aim*preferred.dot(aim)
                if radial.length > 1e-6:
                    angle = np.arctan2(aim.dot(pole.cross(radial)),pole.dot(radial))
                    limit = 3.*hand_step/max(height,.08*length)
                    swivel = Quaternion(aim,float(np.clip(angle,-limit,limit))*belt)
                    new_first = aim*along + (swivel @ pole)*height
                    flex_plane = swivel @ transported
                    # Transport the native hinge, then bound humeral roll while
                    # keeping the upper arm aimed at the chosen elbow.
                    swing = first.rotation_difference(new_first)
                    hinge = swing @ self.neutral_elbow_normal(upper, lower, world).normalized()
                    axis = new_first.normalized()
                    roll = np.arctan2(axis.dot(hinge.cross(flex_plane)),hinge.dot(flex_plane))
                    roll = np.clip(roll,-limit,limit)
                    wanted = parent.inverted() @ Quaternion(axis,roll) @ swing @ parent @ current
                    bounded = trajectory.limit_upper_arm(bones[self.names[upper]],bones[self.names[lower]],wanted,current)
                    self.local[upper,:3,:3] = np.array((bounded @ current.inverted()).to_matrix()) @ self.local[upper,:3,:3]
                    # Set the lower-arm swing to the wrist while retaining the
                    # author's axial forearm rotation (including a palm roll).
                    actual_first = parent @ bounded @ current.inverted() @ parent.inverted() @ first
                    self.aim_forearm(lower, hand, parent @ bounded, aim*distance-actual_first)
                    return
            # Several elbow positions reach the same wrist. Around the flank,
            # prefer clearance outside the ribs and keep the current swivel when feasible.
            rear = float(np.clip((target-shoulder).dot(back)/(.22*length),0,1))
            medial = float(np.clip(1-(target-shoulder).dot(outward)/(.4*length),0,1))
            # At belt height choose the outward bend plane already on approach to
            # the side. Waiting for the palm to cross behind can trap the elbow inside.
            below = np.clip((shoulder-target).dot(up)/(.45*length),0,1)
            flank = below * np.clip(1-max(0.,-(target-shoulder).dot(back))/(.3*length),0,1)
            needed = min(.47*length, max(0.,(shoulder-target).dot(outward)+.27*length))
            upper_bone = bones[self.names[upper]]
            rest = upper_bone.parent.matrix_local.to_quaternion().inverted() @ upper_bone.matrix_local.to_quaternion()
            axis_frame = Vector((0,1,0)).rotation_difference((upper_bone.matrix_local.inverted() @ bones[self.names[lower]].head_local).normalized())
            from_rest = axis_frame.inverted() @ rest.inverted()
            # A nearly straight imported elbow can have a noisy bend plane. Blend
            # toward the neutral hinge as it flexes, preserving the posed forearm roll.
            neutral = self.neutral_elbow_normal(upper, lower, world)
            neutral = (neutral - first.normalized()*neutral.dot(first.normalized())).normalized()
            correction = np.arctan2(first.normalized().dot(normal.cross(neutral)),normal.dot(neutral))
            correction *= flank*min(1., abs(flex-bend)/max(.01,bend)) if side not in self.authored_elbows else 0.
            if abs(correction) < np.deg2rad(.05):
                correction = 0.
            hinge = Quaternion(first.normalized(),correction) @ normal
            # Prefer a comfortable swivel, without undoing an explicitly placed elbow.
            # Limit the correction per unit of hand travel, including very small drags.
            travel = min(np.deg2rad(55), 5.*(target-palm).length/length)
            best = None
            for degrees in (0, np.rad2deg(travel), -np.rad2deg(travel), *range(-175,181,5)):
                swivel = Quaternion(aim, np.deg2rad(degrees))
                new_first = aim*along + (swivel @ pole)*height
                turn = first.rotation_difference(new_first)
                axis = new_first.normalized()
                swung = turn @ hinge
                preferred = swivel @ transported
                roll = np.arctan2(axis.dot(swung.cross(preferred)), swung.dot(preferred))
                turn = Quaternion(axis,roll) @ turn
                proposed = parent.inverted() @ turn @ parent @ current
                bounded = trajectory.limit_upper_arm(bones[self.names[upper]], bones[self.names[lower]], proposed, current)
                applied = parent @ bounded @ current.inverted() @ parent.inverted()
                residual = ((applied @ (turn.inverted() @ (aim*distance)))-ray).length
                clearance = (shoulder+new_first-target).dot(outward)
                blocked = 0. if side in self.authored_elbows else max(0.,needed-clearance)*rear*medial
                _, twist = (from_rest @ bounded @ axis_frame).to_swing_twist('Y')
                excess = max(0., abs(twist)-np.deg2rad(60)) if side not in self.authored_elbows else 0.
                swivel_angle = abs(np.deg2rad(degrees))
                unavoidable = abs(distance-ray.length)
                # Keep the elbow on its own side before trading clearance for less roll.
                minimum_clearance = max(min(needed,.32*length)*rear*medial,
                                        (.18*length-(target-shoulder).dot(outward))*flank)
                crossing = 0. if side in self.authored_elbows else max(0.,minimum_clearance-clearance)
                cost = (max(0.,residual-unavoidable-.0002), crossing, (blocked/length)**2*3 + .006*swivel_angle**2
                        + rear*medial*excess**2*4 + max(0.,swivel_angle-travel)**2)
                if best is None or cost < best[0]:
                    best = cost,bounded,turn
                if degrees == 0 and residual < .0001 and blocked < .0001 and crossing < .0001 and rear*medial*excess < .0001: break
            bounded = best[1]
            self.local[upper,:3,:3] = np.array((bounded @ current.inverted()).to_matrix()) @ self.local[upper,:3,:3]
            if abs(correction) > 1e-6:
                # Flex in the anatomical plane at the new bend angle. Keep the
                # existing longitudinal rotation in the forearm's own rest frame.
                new_elbow = best[2] @ first
                desired = (aim*distance-new_elbow).normalized()
                self.aim_forearm(lower, hand, best[2] @ parent @ current, desired)
                return
        # Rotation about the same hinge in lower-arm coordinates cannot add axial twist.
        local_axis = Matrix(world[lower].tolist()).to_quaternion().inverted() @ normal
        self.local[lower,:3,:3] = self.local[lower,:3,:3] @ np.array(Quaternion(local_axis,flex-bend).to_matrix())

    def solve_body(self, scene, iterations, changed):
        hand=next(iter(self.active)) if len(self.active)==1 and self.active <= {'LHand','RHand'} else None
        if hand:
            world=self.fk();shoulder=world[self.idx[f'J_Bip_{hand[0]}_UpperArm'],:3,3]
            goal=self.targets[hand][:3,3];previous=self.published[hand][:3,3]
            if self.hand_hold is None and np.linalg.norm(goal-shoulder)<np.linalg.norm(previous-shoulder)-1e-5:
                self.hand_hold=(self.local.copy(),shoulder.copy(),float(np.linalg.norm(previous-shoulder)))
            elif self.hand_hold is not None:
                _,anchor,radius=self.hand_hold
                # After an inward drag, first unfold the arm through its prior
                # reach. Only a renewed reach beyond that distance asks the body
                # to follow. This avoids flickering between modes near a tangent.
                if np.linalg.norm(goal-anchor)>radius+.003:self.hand_hold=None
        else:self.hand_hold=None
        inward=self.hand_hold is not None
        pins={k for k,pin in (('LFoot',scene.workshop_body_pin_left),('RFoot',scene.workshop_body_pin_right)) if pin}
        pins.update(self.pin_positions)
        goals=self.active|pins
        goal_positions = {key: self.targets[key][:3,3] for key in goals if key in self.targets}
        goal_positions.update(self.pin_positions)
        previous_pose = self.local.copy()
        # Passive endpoints inherit their parent's motion. Only an explicitly
        # moved point and the planted feet are world-space goals.
        enabled=set(self.rot_vars)
        for side in 'LR':
            for end,parts in (('Hand',('Shoulder','UpperArm','LowerArm')),('Foot',('UpperLeg','LowerLeg'))):
                if side+end not in goals and not (end=='Hand' and side+'Elbow' in pins):
                    for part in parts:
                        i=self.idx[f'J_Bip_{side}_{part}'];enabled.discard(i);self.local[i,:3,:3]=self.reference[i,:3,:3]
        if 'Head' not in goals and 'Neck' not in goals:
            i=self.idx['J_Bip_C_Neck'];enabled.discard(i);self.local[i,:3,:3]=self.reference[i,:3,:3]
        if inward:
            hold,_,_=self.hand_hold
            arm={self.idx[f'J_Bip_{hand[0]}_{part}'] for part in ('Shoulder','UpperArm','LowerArm')}
            for i in self.rot_vars:
                if i not in arm:self.local[i,:3,:3]=hold[i,:3,:3]
            self.local[0,:3,3]=hold[0,:3,3];enabled &= arm
        # A reach can use all joints below a locked torso point without spending
        # motion on the root or spine. For a body drag the positional goals allow compensation.
        torso_locks = self.pin_positions.keys() & {'Pelvis','Chest','Neck','Head'}
        arm_reach = bool(self.active) and self.active <= {'LHand','RHand'}
        fixed_root = inward or 'Pelvis' in pins or (arm_reach and bool(torso_locks))
        if arm_reach:
            for key in torso_locks:
                index = self.idx[TARGETS[key]]
                chain = [index, *self.anc[index]]
                enabled.difference_update(chain)
                self.local[chain] = previous_pose[chain]
        # A nearly straight planted leg is a local minimum for differential IK:
        # it may try to lift the foot by tipping the whole pelvis. Seed an
        # explicitly moved foot with the geometric two-segment knee bend.
        for key in changed & {'LFoot','RFoot'}:
            side=key[0];a=self.idx[f'J_Bip_{side}_UpperLeg'];b=self.idx[f'J_Bip_{side}_LowerLeg'];e=self.idx[TARGETS[key]]
            world=self.fk();hip=world[a,:3,3];goal=self.targets[key][:3,3]
            upper=np.linalg.norm(world[b,:3,3]-hip);lower=np.linalg.norm(world[e,:3,3]-world[b,:3,3]);distance=np.linalg.norm(goal-hip)
            bend=np.arccos(np.clip((distance**2-upper**2-lower**2)/(2*upper*lower),-1,1))
            axis,start=self.hinges[b];self.local[b,:3,:3]=self.base[b,:3,:3]@exp(axis*(bend-start));self.limit_joint(b)
            world=self.fk();ray=Vector(world[e,:3,3]-hip);desired=Vector(goal-hip)
            if ray.length>1e-6 and desired.length>1e-6:
                turn=np.array(ray.rotation_difference(desired).to_matrix())
                self.local[a,:3,:3]=world[self.parents[a],:3,:3].T@turn@world[a,:3,:3];self.limit_joint(a)
        stepping=bool(self.active & {'LFoot','RFoot'})
        reg=np.full(self.count,.04);reg[:3]=.4 if stepping else .12
        for i,col in self.col.items():
            n=self.names[i]
            w=.065 if any(s in n for s in ('Spine','Chest')) else .035
            if 'Shoulder' in n:w=.12
            if 'LowerArm' in n or 'LowerLeg' in n:w=.02 if stepping and 'LowerLeg' in n else .045
            if 'Hips' in n:w=.2 if stepping else .035
            reg[col:col+self.axes[i].shape[1]]=w if i in enabled else 100.
        best=None;best_distance=float('inf');protected=(pins-self.active) | self.pin_positions.keys()
        def pins_satisfied(world):
            return all(np.linalg.norm(world[self.idx[PIN_BONES[k]],:3,3]-goal_positions[k])
                       < (.00005 if k in self.pin_positions else .0005) for k in protected)
        for iteration in range(iterations):
            world=self.fk();rows=[];rhs=[]
            distance=sum(np.linalg.norm(world[self.idx[TARGETS[k]],:3,3]-self.targets[k][:3,3])**2 for k in self.active)
            if pins_satisfied(world) and distance<best_distance:best=self.local.copy();best_distance=distance
            for k,goal in goal_positions.items():
                i=self.idx[PIN_BONES[k]];point=world[i,:3,3]
                weight=250. if k in self.pin_positions else 45. if k in pins else 8.
                jac=np.zeros((3,self.count))
                if not fixed_root:jac[:,:3]=np.eye(3)
                for a in self.anc[i]:
                    if a in enabled:
                        col=self.col[a];jac[:,col:col+self.axes[a].shape[1]]=-skew(point-world[a,:3,3])@world[a,:3,:3]@self.axes[a]
                rows.append(jac*weight);rhs.append((goal-point)*weight)
            for key in self.active & {'Pelvis', 'Chest', 'Neck'}:
                i=self.idx[TARGETS[key]]
                rotation_error=log(world[i,:3,:3].T@self.targets[key][:3,:3])
                jac=np.zeros((3,self.count))
                # A chest turn is shared with the spine below it. Express both
                # joints' local axes in the frame of the chest orientation goal.
                chain = (i,self.idx['J_Bip_C_Spine']) if key == 'Chest' else (i,)
                for joint in chain:
                    if joint in enabled:
                        col = self.col[joint]
                        jac[:,col:col+3] = 1.5 * world[i,:3,:3].T @ world[joint,:3,:3]
                rows.append(jac);rhs.append(rotation_error*1.5)
            if not rows:break
            j=np.vstack(rows);e=np.concatenate(rhs)
            rest=np.zeros(self.count)
            if not fixed_root:rest[:3]=self.reference[0,:3,3]-self.local[0,:3,3]
            for i,col in self.col.items():
                if i in enabled:rest[col:col+self.axes[i].shape[1]]=self.axes[i].T@log(self.local[i,:3,:3].T@self.reference[i,:3,:3])
            damping=.003
            normal=j.T@j+np.diag(reg**2+damping**2);drive=j.T@e+reg**2*rest
            step=np.linalg.solve(normal,drive)
            # Solve again with an exhausted hinge fixed at its bound. Merely
            # clipping afterward lets the optimizer spend nonexistent knee
            # extension, which visibly slides a supposedly planted foot.
            bounded={}
            for _ in range(len(self.hinges)):
                for i,(axis,start) in self.hinges.items():
                    if i not in enabled:continue
                    c=self.col[i];angle=start+float(log(self.base[i,:3,:3].T@self.local[i,:3,:3])@axis)
                    lower=(0. if start<.035 else .035)-angle;upper=np.deg2rad(145)-angle
                    if step[c]<lower or step[c]>upper:bounded[c]=float(np.clip(step[c],lower,upper))
                if not bounded:break
                free=[c for c in range(self.count) if c not in bounded];fixed=list(bounded)
                step[fixed]=list(bounded.values())
                step[free]=np.linalg.solve(normal[np.ix_(free,free)],drive[free]-normal[np.ix_(free,fixed)]@step[fixed])
            # Bound an iteration; the whole pose remains connected and never stretches.
            largest=max(np.linalg.norm(step[col:col+self.axes[i].shape[1]]) for i,col in self.col.items())
            if largest>.15:step*=.15/largest
            length=np.linalg.norm(step[:3])
            if length>.025:step*=.025/length
            self.local[0,:3,3]+=step[:3]
            for i,col in self.col.items():
                if i in enabled:
                    self.local[i,:3,:3]=self.local[i,:3,:3]@exp(self.axes[i]@step[col:col+self.axes[i].shape[1]])
                    self.limit_joint(i)
            if np.linalg.norm(step)<1e-6:break
        world=self.fk()
        # At an unreachable goal, keep the best connected, planted pose instead
        # of sacrificing the feet to a clamped shoulder/spine. The active handle
        # remains at the requested location so the residual is visible.
        distance=sum(np.linalg.norm(world[self.idx[TARGETS[k]],:3,3]-self.targets[k][:3,3])**2 for k in self.active)
        if not pins_satisfied(world) or (best is not None and distance>best_distance+.0001):
            if best is not None or self.pin_positions:
                self.local=best if best is not None else previous_pose
                world=self.fk()
        return world, goals

    def base_target(self,k):
        i=self.idx[TARGETS[k]];chain=[i];p=self.parents[i]
        while p>=0:chain.append(p);p=self.parents[p]
        m=np.eye(4)
        for a in reversed(chain):m=m@self.base[a]
        return m[:3,3]


def pose_detail(scene, active):
    if scene.get("ember_clip_preview"):
        from blender_exchange import clip_detail
        clip_detail(scene, 'pose', active)


def begin(context):
    global SESSION
    if context.scene.get("workshop_mount_draft"):
        raise ValueError('Сначала сохрани или отмени положение предмета.')
    if SESSION:cancel(context)
    elif "workshop_pose_rig_hidden" in context.scene:
        end(context)
    if context.object and context.object.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
    context.view_layer.update()
    rig = context.scene.workshop_body_rig
    if rig and not (rig.animation_data and rig.animation_data.action):
        rig.animation_data_create().action = bpy.data.actions.new('Поза · ' + rig.name)
        context.scene.workshop_body_single_frame = False
    for area in context.screen.areas:
        if area.type == 'VIEW_3D':
            area.spaces.active.overlay.show_overlays = True
    live = bool(context.scene.get("workshop_live_contact") or context.scene.get("workshop_handoff_rig"))
    if live:
        from act_clip import update_support
        context.scene["workshop_editing_pose"] = True
        update_support(context.scene)
        context.view_layer.update()
    pose_detail(context.scene, True)
    try:
        SESSION=PoseSession(context)
    except Exception:
        pose_detail(context.scene, False)
        if live:
            context.scene["workshop_editing_pose"] = False
            update_support(context.scene)
        raise
    SESSION.rig_was_hidden = rig.hide_get()
    context.scene.workshop_pose_next_frame = min(context.scene.frame_end, floor(SESSION.frame)+1)
    context.scene["workshop_pose_rig_hidden"] = SESSION.rig_was_hidden
    context.scene["workshop_pose_origin"] = np.array(list(SESSION.base_basis.values())).ravel()
    SESSION.checkpoint(context.scene)
    rig.hide_set(True)
    context.scene.workshop_body_status=f'Правка кадра {SESSION.frame}: тяни точки G, вращай R'
    for o in context.selected_objects:o.select_set(False)
    o=SESSION.points['RHand'];o.select_set(True);context.view_layer.objects.active=o
    return SESSION


def end(context):
    global SESSION
    scene = context.scene
    rig = scene.workshop_body_rig
    saved = scene.get("workshop_pose_rig_hidden")
    if rig and saved is not None:
        rig.hide_set(bool(saved))
        del scene["workshop_pose_rig_hidden"]
    for obj in scene.objects:
        if obj.get("workshop_body_point") or obj.get("workshop_elbow_control") or obj.get("workshop_shoulder_control"):
            obj.hide_set(True)
    for key in ("workshop_pose_origin", "workshop_pose_basis", "workshop_pose_handles", "workshop_pose_solver"):
        if key in scene: del scene[key]
    SESSION=None
    pose_detail(context.scene, False)
    if context.scene.get("workshop_live_contact") or context.scene.get("workshop_handoff_rig"):
        from act_clip import update_support
        context.scene["workshop_editing_pose"] = False
        update_support(context.scene)
        context.view_layer.update()


def cancel(context):
    if not SESSION:return
    for n,m in SESSION.base_basis.items():SESSION.rig.pose.bones[n].matrix_basis=m
    end(context);context.scene.workshop_body_status='Правка отменена. Выбери кадр и начни снова.'
    context.view_layer.update()


def commit(context):
    s=SESSION
    if not s:raise ValueError('Сначала начни правку кадра.')
    if pose_frame(context.scene)!=s.frame or s.rig.animation_data.action!=s.action:raise ValueError('Кадр или клип изменился; начни правку заново.')
    if s.signature(context.scene)!=s.last_signature:s.solve(context.scene)
    source=s.action;rig=s.rig
    authored = {name: rig.pose.bones[name].matrix_basis.copy() for name in s.names}
    channels = trajectory.changed_channels(s.base_basis, authored, TARGETS["Pelvis"])
    active = context.view_layer.objects.active
    point = active.get("workshop_body_point") if active else None
    for hand in ("LHand", "RHand"):
        if hand in s.active or (not channels and point == hand):
            trajectory.arm_channels(channels, TARGETS[hand])
    if not channels and point in TARGETS:
        channels[TARGETS[point]] = {"position", "rotation"} if point == "Pelvis" else {"rotation"}
    if not channels and active:
        if side := active.get('workshop_shoulder_control'):
            channels = {f'J_Bip_{side}_{part}':{'rotation'} for part in ('Shoulder','UpperArm')}
        elif side := active.get('workshop_elbow_control'):
            channels[f'J_Bip_{side}_LowerArm'] = {'rotation'}
    clip = record_waypoint(context, rig, source, s.frame, authored, channels)
    end(context)
    set_pose_frame(context.scene, s.frame)
    context.scene.workshop_body_status = f"Опорная поза записана · кадр {s.frame}"
    return clip


def record_waypoint(context, rig, source, frame, authored, channels):
    if not channels:
        raise ValueError("Выбери точку марионетки для опорной позы.")
    clip = source
    if not source.get('workshop_body_working'):
        handle = rig.animation_data.action_slot_handle
        clip = source.copy()
        clip.name = source.name + ' | Body'
        clip.use_fake_user = source.use_fake_user = True
        clip['workshop_body_working'] = True
        clip['workshop_body_source'] = source.name
        rig.animation_data.action = clip
        rig.animation_data.action_slot_handle = handle
        for obj in context.scene.objects:
            if obj.get('workshop_grip_rig') == rig and obj.get('workshop_grip_clip') == source:
                obj['workshop_grip_clip'] = clip
    trajectory.record(context.scene, rig, clip, frame, authored, channels, context.scene.workshop_body_single_frame)
    return clip


def edit_contact_pose(context, operation):
    # Contact tools must read the animator's FK pose when capturing a new socket.
    from act_clip import update_handoff
    scene = context.scene
    previous = bool(scene.get('workshop_editing_pose'))
    try:
        scene['workshop_editing_pose'] = True
        update_handoff(scene)
        context.view_layer.update()
        if operation == 'HOLD_GRIP':
            grip_from_previous_pose(context)
        else:
            align_item_contact(context, operation)
    finally:
        scene['workshop_editing_pose'] = previous
        update_handoff(scene)
        context.view_layer.update()


def grip_from_previous_pose(context):
    from blender_exchange import capture_grip, mount_anchor
    scene = context.scene
    if SESSION or scene.get("workshop_mount_draft"):
        raise ValueError("Сначала заверши текущую правку позы или крепления.")
    marker = scene.timeline_markers.get('grip')
    rig = rig_for(scene)
    hand = scene.get('workshop_grip_bone')
    grip = mount_anchor(scene, 'grip_bone')
    holster = mount_anchor(scene, 'holster_bone')
    item = next((o for o in scene.objects if o.get('workshop_clip_item')), None)
    if not marker or marker.frame <= scene.frame_start or not grip or not grip.parent or not holster or not item:
        raise ValueError("Для передачи нужны маркер grip и оба крепления предмета.")
    if hand not in (TARGETS['LHand'], TARGETS['RHand']):
        raise ValueError("Выбери ведущую кисть предмета.")
    follows = {c.target:c for c in item.constraints if c.type == 'COPY_TRANSFORMS' and c.target}
    saved_frame = pose_frame(scene)
    try:
        for f, anchor in ((marker.frame-1, holster), (marker.frame, grip)):
            scene.frame_set(f)
            if anchor not in follows or follows[anchor].influence < .999:
                raise ValueError("Переключение креплений предмета не совпадает с маркером grip.")
        trajectory.hold_grip_pose(scene, rig, hand, marker.frame)
        scene.frame_set(marker.frame)
        # Both mounts locate the item's origin. Match the outgoing mount at
        # the switch instant, even when the character is moving in world space.
        grip.matrix_basis = (grip.parent.matrix_world @ grip.matrix_parent_inverse).inverted() @ holster.matrix_world
        context.view_layer.update()
        capture_grip()
    except Exception:
        set_pose_frame(scene, saved_frame)
        raise
    scene.workshop_body_status = f"Предмет подхвачен из позы {marker.frame-1} · кадр {marker.frame}"


def align_item_contact(context, marker_name):
    scene = context.scene
    if SESSION or scene.get("workshop_mount_draft"):
        raise ValueError("Заверши текущую правку позы или крепления.")
    marker = scene.timeline_markers.get(marker_name)
    anchors = {o.get("workshop_mount_edit"): o for o in scene.objects if o.get("workshop_mount_edit")}
    if not marker or not all(k in anchors for k in ("grip_bone","holster_bone")):
        raise ValueError("В клипе нужны маркер передачи и оба крепления предмета.")
    rig = rig_for(scene)
    hand = scene.get("workshop_grip_bone", "")
    if hand not in (TARGETS["LHand"], TARGETS["RHand"]):
        raise ValueError("Ведущая точка должна быть привязана к кисти.")
    previous_frame = scene.frame_current
    scene.frame_set(marker.frame)
    before = {n: rig.pose.bones[n].matrix_basis.copy() for n in BODY if n in rig.pose.bones}
    pose_detail(scene, True)
    try:
        # Both anchors describe the same item origin, so this includes grip offset and orientation.
        target = anchors["holster_bone"].matrix_world @ anchors["grip_bone"].matrix_local.inverted()
        trajectory.fit_contact(context, rig, hand, target)
        channels = {}
        trajectory.arm_channels(channels, hand)
        authored = {n:rig.pose.bones[n].matrix_basis.copy() for n in channels}
        record_waypoint(context, rig, rig.animation_data.action, marker.frame, authored, channels)
        scene.workshop_body_status = f"Кисть на рукояти · кадр {marker.frame}"
    except Exception:
        for name, matrix in before.items():
            rig.pose.bones[name].matrix_basis = matrix
        scene.frame_set(previous_frame)
        raise
    finally:
        pose_detail(scene, False)


def show_pose_curves(context):
    scene = context.scene
    if SESSION:
        raise ValueError("Сначала запиши или отмени текущую позу.")
    rig = scene.workshop_body_rig
    if not rig or not rig.animation_data or not rig.animation_data.action:
        raise ValueError("Выбери клип марионетки.")
    action = rig.animation_data.action
    points = trajectory.action_points(action)
    if not points:
        raise ValueError("Сначала запиши опорную позу.")
    # Migrate sampled spans written by the earlier pose editor on first use.
    import json
    known = json.loads(action.get(trajectory.NATIVE_CHANNELS, "{}"))
    by_frame = {}
    for name, kinds in points.items():
        bone = rig.pose.bones.get(name)
        if not bone: continue
        for kind, frames in kinds.items():
            if frames and bone.path_from_id(trajectory._property(bone, kind)) not in known:
                by_frame.setdefault(frames[0], {}).setdefault(name,set()).add(kind)
    original_frame = scene.frame_current
    try:
        for frame, channels in by_frame.items():
            scene.frame_set(int(frame), subframe=frame-int(frame))
            pose = {name:rig.pose.bones[name].matrix_basis.copy() for name in channels}
            trajectory.record(scene, rig, action, frame, pose, channels, False)
    finally:
        scene.frame_set(original_frame)

    if context.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    for obj in context.selected_objects:
        obj.select_set(False)
    rig.hide_set(False)
    rig.select_set(True)
    context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='POSE')
    for bone in rig.pose.bones:
        bone.select = bone.name in points
    chosen = next((rig.data.bones.get(n) for n in points if n in rig.data.bones), None)
    if chosen: rig.data.bones.active = chosen
    areas = context.screen.areas
    graph = next((a for a in areas if a.type == 'GRAPH_EDITOR'), None)
    if not graph:
        graph = next((a for a in areas if a.type == 'DOPESHEET_EDITOR'), None)
    if not graph:
        view = next(a for a in areas if a.type == 'VIEW_3D')
        existing = {a.as_pointer() for a in areas}
        with context.temp_override(area=view):
            bpy.ops.screen.area_split(direction='HORIZONTAL', factor=.3)
        graph = next(a for a in areas if a.as_pointer() not in existing)
    graph.type = 'GRAPH_EDITOR'
    target_height = min(320, round(context.window.height * .30))
    if graph.y < 80 and graph.height + 30 < target_height:
        with context.temp_override(area=graph):
            if bpy.ops.screen.area_move.poll():
                bpy.ops.screen.area_move(x=graph.x + graph.width//2, y=graph.y + graph.height,
                                         delta=target_height - graph.height)
    editor = graph.spaces.active
    editor.dopesheet.show_only_selected = True
    editor.show_handles = True
    bag = trajectory._bag(action,rig)
    paths = json.loads(action.get(trajectory.NATIVE_CHANNELS, "{}"))
    if bag:
        for c in bag.fcurves:
            c.select = c.data_path in paths
            c.hide = not c.select
            for k in c.keyframe_points:
                k.select_control_point = c.select and k.type != 'GENERATED'
    region = next(r for r in graph.regions if r.type == 'WINDOW')
    with context.temp_override(area=graph, region=region):
        bpy.ops.graph.view_all()
    graph.tag_redraw()


def tick():
    global SESSION
    try:
        s=SESSION
        if not s and bpy.context.scene and "workshop_pose_rig_hidden" in bpy.context.scene:
            end(bpy.context)
        if s:
            context=bpy.context
            if pose_frame(context.scene)!=s.frame or s.rig.animation_data.action!=s.action:
                # Rebind the visible controls to the pose at the playhead.
                selected = context.view_layer.objects.active
                key = selected.get("workshop_body_point") if selected else None
                side = selected.get("workshop_elbow_control") if selected else None
                shoulder = selected.get("workshop_shoulder_control") if selected else None
                end(context)
                if not (context.screen and context.screen.is_animation_playing):
                    fresh = begin(context)
                    selected = fresh.shoulders.get(shoulder) or fresh.elbows.get(side) or fresh.points.get(key)
                    if selected is not None:
                        for obj in context.selected_objects: obj.select_set(False)
                        selected.select_set(True)
                        context.view_layer.objects.active = selected
            elif s.signature(context.scene)!=s.last_signature:
                s.solve(context.scene)
                for screen in bpy.data.screens:
                    for area in screen.areas:
                        if area.type=='VIEW_3D':area.tag_redraw()
    except Exception as exc:
        # Undo/load can invalidate Blender RNA wrappers. Clear the actual viewport
        # controls using the current scene; a stale point must never look draggable.
        try:
            end(bpy.context)
            bpy.context.scene.workshop_body_status = 'Правка завершена: ' + str(exc)
        except (ReferenceError, RuntimeError, AttributeError):
            if bpy.context.scene is None:
                return .1
            # A modal/update context can temporarily prohibit RNA writes. Retry cleanup.
            return .05
    return .008 if SESSION else .033


@persistent
def restore_pose_history(_):
    """Undo replaces RNA objects. Rebind to the restored scene and its whole draft pose."""
    global SESSION
    SESSION = None
    context = bpy.context
    scene = context.scene
    if not scene or "workshop_pose_origin" not in scene:
        return
    rig = rig_for(scene)
    names = sorted((n for n in BODY if n in rig.pose.bones), key=lambda n:len(rig.data.bones[n].parent_recursive))
    def matrices(key):
        return [Matrix(m.tolist()) for m in np.asarray(scene[key]).reshape(-1,4,4)]
    origin = dict(zip(names, matrices("workshop_pose_origin")))
    saved = matrices("workshop_pose_basis")
    recorded_handles = matrices("workshop_pose_handles")
    points = controls(scene)
    elbows = {o.get("workshop_elbow_control"):o for o in scene.objects if o.get("workshop_elbow_control")}
    shoulders = {o.get("workshop_shoulder_control"):o for o in scene.objects if o.get("workshop_shoulder_control")}
    # Older undo records end after the elbow controls.
    old_objects = [*points.values(), elbows['L'], elbows['R'], shoulders.get('L'), shoulders.get('R')]
    moved = [o.matrix_basis.copy() if o else None for o in old_objects]
    for name, mat in origin.items():
        rig.pose.bones[name].matrix_basis = mat
    context.view_layer.update()
    session = PoseSession(context)
    for name, mat in zip(names, saved):
        rig.pose.bones[name].matrix_basis = mat
    context.view_layer.update()
    session.sync_elbows()
    session.pin_positions = {key:session.bone_position(key) for key in session.pin_positions}
    state = scene["workshop_pose_solver"]
    def joints(key):
        return np.asarray(state[key], dtype=float).reshape(-1,4,4).copy()
    session.local = joints("local")
    session.reference = joints("reference")
    session.active = set(state["active"].split())
    session.authored_elbows = set(state.get("elbows","").split())
    if "held" in state:
        session.hand_hold = joints("held"), np.array(state["anchor"]), state["radius"]
    session.base_basis = origin
    session.dirty = any(not np.allclose(mat, origin[name], atol=1e-6) for name, mat in zip(names,saved))
    session.rig_was_hidden = bool(scene["workshop_pose_rig_hidden"])
    SESSION = session
    # An unreachable target can legitimately be separate from its bone. Restore
    # the handles as well as the skeleton before replaying any unprocessed drag.
    handles = session.handles()
    for obj, old in zip(handles.values(), recorded_handles):
        obj.matrix_basis = old
    context.view_layer.update()
    session.targets = {k:np.array(o.matrix_world) for k,o in session.points.items()}
    session.published = {k:m.copy() for k,m in session.targets.items()}
    session.remember_elbows()
    session.last_signature = session.signature(scene)
    for obj, old, new in zip(handles.values(), recorded_handles, moved):
        if new is not None and not np.allclose(old, new, atol=1e-6):
            obj.matrix_basis = new
    context.view_layer.update()
    if session.signature(scene) != session.last_signature:
        session.solve(scene)
    scene.workshop_body_status = f'Правка кадра {session.frame} · тяни точки G, вращай R'


def draw_pose_pins(layout):
    if not SESSION: return
    obj = bpy.context.view_layer.objects.active
    key = obj.get('workshop_body_point') if obj else None
    elbow = obj.get('workshop_elbow_control') if obj else None
    shoulder = obj.get('workshop_shoulder_control') if obj else None
    if elbow:
        row = layout.row(align=True)
        row.enabled = all(elbow+part not in SESSION.pin_positions for part in ('Elbow','Hand'))
        row.label(text='Локоть вбок · R Z')
        row.operator('workshop_body.action', text='−5°').operation = 'YAW_MINUS'
        row.operator('workshop_body.action', text='+5°').operation = 'YAW_PLUS'
        if not row.enabled: layout.label(text="Для бокового поворота открепи кисть и локоть.")
    if shoulder:
        layout.label(text='G · поднять или подать плечо')
        layout.label(text='R · повернуть руку в плече')
        if any(shoulder+part in SESSION.pin_positions for part in ('Elbow','Hand')):
            layout.label(text="Для движения плечом открепи кисть и локоть.")
    if key in SESSION.wrists:
        _, _, angle = forearm_roll(SESSION, key)
        row = layout.row(align=True)
        row.enabled = key not in SESSION.pin_positions
        row.label(text=f'Предплечье {angle:.0f}°')
        row.operator('workshop_body.action', text='−5°').operation = 'ROLL_MINUS'
        row.operator('workshop_body.action', text='+5°').operation = 'ROLL_PLUS'
    layout.prop(bpy.context.scene, 'workshop_body_follow_hands', text='Тянуться корпусом')
    box = layout.box()
    box.label(text="Закрепить точки")
    for pair in (('Pelvis','Chest'),('Neck','Head'),('LHand','RHand'),('LElbow','RElbow'),('LFoot','RFoot')):
        row = box.row(align=True)
        for key in pair:
            locked = key in SESSION.pin_positions
            row.operator('workshop_body.action', text=PIN_LABELS[key], icon='LOCKED' if locked else 'UNLOCKED',
                         depress=locked).operation = 'PIN_' + key


def forearm_roll(session, key):
    hand = session.rig.pose.bones[TARGETS[key]]
    lower = hand.parent
    axis = (lower.bone.matrix_local.inverted() @ hand.bone.head_local).normalized()
    along = Vector((0,1,0)).rotation_difference(axis)
    _, twist = (along.inverted() @ lower.matrix_basis.to_quaternion() @ along).to_swing_twist('Y')
    return lower, axis, float(np.rad2deg(twist))


def adjust_forearm(context, step):
    s = SESSION
    obj = context.view_layer.objects.active
    key = obj.get('workshop_body_point') if obj else None
    if not s or key not in s.wrists or key in s.pin_positions:
        raise ValueError("Выбери свободную точку кисти.")
    if s.signature(context.scene) != s.last_signature:
        s.solve(context.scene)
    lower, axis, angle = forearm_roll(s, key)
    target = np.clip(angle+step, min(angle,-80.), max(angle,80.))
    if abs(target-angle) < .0001:
        return
    delta = Quaternion(axis, np.deg2rad(target-angle))
    basis = lower.matrix_basis
    lower.matrix_basis = Matrix.LocRotScale(basis.translation, basis.to_quaternion() @ delta, basis.to_scale())
    context.view_layer.update()
    index = s.idx[lower.name]
    s.local[index] = np.array(lower.parent.matrix.inverted() @ lower.matrix)
    s.reference = s.local.copy()
    s.active = {key}
    s.hand_hold = None
    s.points[key].matrix_world = Matrix(s.control_matrix(key,s.fk()).tolist())
    context.view_layer.update()
    s.targets[key] = np.array(s.points[key].matrix_world)
    s.published[key] = s.targets[key].copy()
    s.dirty = True
    s.last_signature = s.signature(context.scene)
    s.checkpoint(context.scene)
    context.scene.workshop_body_status = f'Предплечье · {target:.0f}°'


def visit_pose(context, frame):
    scene = context.scene
    if not scene.frame_start <= frame <= scene.frame_end:
        raise ValueError(f"Выбери кадр от {scene.frame_start} до {scene.frame_end}.")
    if scene.get("workshop_mount_draft"):
        raise ValueError("Сначала закончи правку крепления.")
    if SESSION and pose_frame(scene) == frame:
        return
    active = context.view_layer.objects.active
    point = active.get('workshop_body_point') if active else None
    elbow = active.get('workshop_elbow_control') if active else None
    shoulder = active.get('workshop_shoulder_control') if active else None
    if SESSION:
        if SESSION.dirty or SESSION.signature(scene) != SESSION.last_signature:
            commit(context)
        else:
            end(context)
    set_pose_frame(scene, frame)
    session = begin(context)
    selected = session.shoulders.get(shoulder) or session.elbows.get(elbow) or session.points.get(point)
    if selected:
        for obj in context.selected_objects:
            obj.select_set(False)
        selected.select_set(True)
        context.view_layer.objects.active = selected


def draw_pose_frames(layout, scene):
    rig = scene.workshop_body_rig
    if not rig or not rig.animation_data or not rig.animation_data.action:
        return
    points = trajectory.action_points(rig.animation_data.action, rig)
    frames = sorted({f for groups in points.values() for keys in groups.values() for f in keys
                     if scene.frame_start <= f <= scene.frame_end})
    box = layout.box()
    box.label(text="Опорные позы")
    dirty = SESSION and (SESSION.dirty or SESSION.signature(scene) != SESSION.last_signature)
    if dirty:
        box.label(text="При переходе текущая правка запишется", icon='KEY_HLT')
    current = pose_frame(scene)
    if frames:
        grid = box.grid_flow(columns=4, even_columns=True, align=True)
        for frame in frames:
            grid.operator('workshop_body.action', text=f'{frame:g}', depress=frame==current).operation = f'POSE_{frame}'
        row = box.row()
        row.enabled = round(current, 4) in frames
        label = "Удалить позу и текущую правку" if dirty else "Удалить опорную позу"
        row.operator('workshop_body.action', text=f'{label} · {current:g}', icon='TRASH').operation = 'DELETE_POSE'
        move = box.row()
        move.enabled = current in frames and not dirty
        move.operator('workshop_body.move_waypoint', text="Перенести часть позы…", icon='TIME')
    row = box.row(align=True)
    row.prop(scene, 'workshop_pose_next_frame', text="Кадр")
    row.operator('workshop_body.action', text="Перейти", icon='FORWARD').operation = 'POSE_NEXT_FRAME'


@persistent
def save_pose(_):
    if SESSION:
        if SESSION.dirty or SESSION.signature(bpy.context.scene)!=SESSION.last_signature:
            commit(bpy.context)
        else:
            end(bpy.context)


class BODY_OT_move_waypoint(bpy.types.Operator):
    bl_idname = 'workshop_body.move_waypoint'
    bl_label = 'Перенести часть опорной позы'
    bl_options = {'REGISTER', 'UNDO'}
    scope: EnumProperty(name="Что переносить", items=[
        ('J_Bip_L_Shoulder', 'Левая рука целиком', 'Плечо, локоть, кисть и записанные пальцы'),
        ('J_Bip_R_Shoulder', 'Правая рука целиком', 'Плечо, локоть, кисть и записанные пальцы'),
        ('J_Bip_L_UpperLeg', 'Левая нога', ''), ('J_Bip_R_UpperLeg', 'Правая нога', ''),
        ('TORSO', 'Таз и корпус', 'Таз, позвоночник и грудь'), ('J_Bip_C_Neck', 'Шея и голова', ''),
        ('POINT', 'Выбранная точка и дочерние кости', 'Только записанные каналы этой ветви'),
        ('ALL', 'Вся опорная поза', '')])
    target: IntProperty(name="На кадр")

    def invoke(self, context, event):
        self.target = int(pose_frame(context.scene))
        obj = context.active_object
        if obj:
            point = obj.get('workshop_body_point', '')
            side = obj.get('workshop_elbow_control') or obj.get('workshop_shoulder_control')
            if side in ('L', 'R') or point in ('LHand', 'RHand'):
                self.scope = 'J_Bip_' + (side or point[0]) + '_Shoulder'
        return context.window_manager.invoke_props_dialog(self)

    def execute(self, context):
        scene = context.scene
        try:
            rig = rig_for(scene, check_constraints=False)
            if scene.get('workshop_mount_draft') or (SESSION and
                    (SESSION.dirty or SESSION.signature(scene) != SESSION.last_signature)):
                raise ValueError("Сначала закончи текущую правку и запиши позу.")
            source = pose_frame(scene)
            scope = self.scope
            if scope == 'POINT':
                obj = context.active_object
                scope = TARGETS.get(obj.get('workshop_body_point')) if obj else None
                if obj and obj.get('workshop_shoulder_control'):
                    scope = f"J_Bip_{obj['workshop_shoulder_control']}_Shoulder"
                elif obj and obj.get('workshop_elbow_control'):
                    scope = f"J_Bip_{obj['workshop_elbow_control']}_LowerArm"
                if not scope:
                    raise ValueError("Выбери точку марионетки или укажи часть тела в списке.")
            count = trajectory.move_waypoint(scene, rig, rig.animation_data.action, source, self.target, scope)
            if SESSION:
                visit_pose(context, self.target)
            else:
                set_pose_frame(scene, self.target)
            scene.workshop_body_status = f"Перенос {source:g} → {self.target} · каналов {count}"
        except ValueError as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
        return {'FINISHED'}


class BODY_OT_action(bpy.types.Operator):
    bl_idname='workshop_body.action';bl_label='Правка тела';bl_options={'REGISTER','UNDO'}
    operation:StringProperty()
    def execute(self,context):
        try:
            if self.operation=='BEGIN':begin(context)
            elif self.operation=='COMMIT':commit(context)
            elif self.operation=='CANCEL':cancel(context)
            elif self.operation in ('grip','release','HOLD_GRIP'):edit_contact_pose(context,self.operation)
            elif self.operation=='CURVES':show_pose_curves(context)
            elif self.operation=='DELETE_POSE':
                scene = context.scene
                rig = rig_for(scene)
                frame = pose_frame(scene)
                editing = SESSION is not None
                if scene.get('workshop_mount_draft'):
                    raise ValueError('Сначала закончи правку крепления.')
                if editing and (SESSION.frame != frame or SESSION.action != rig.animation_data.action):
                    raise ValueError('Кадр или клип изменился. Снова выбери опорную позу.')
                trajectory.remove_waypoint(scene, rig, rig.animation_data.action, frame)
                if editing:
                    cancel(context)
                    visit_pose(context, frame)
                else:
                    set_pose_frame(scene, frame)
                scene.workshop_body_status = f'Опорная поза удалена · кадр {frame:g}'
            elif self.operation in ('YAW_PLUS','YAW_MINUS'):
                side = context.object.get('workshop_elbow_control') if context.object else None
                if not SESSION or side not in SESSION.elbows:
                    raise ValueError('Выбери куб локтя.')
                if SESSION.signature(context.scene) != SESSION.last_signature:
                    SESSION.solve(context.scene)
                SESSION.elbow_yaw(context.scene, side, np.deg2rad(5 if self.operation=='YAW_PLUS' else -5))
            elif self.operation in ('ROLL_PLUS', 'ROLL_MINUS'):
                adjust_forearm(context, 5 if self.operation == 'ROLL_PLUS' else -5)
            elif self.operation.startswith('POSE_'):
                frame = context.scene.workshop_pose_next_frame if self.operation == 'POSE_NEXT_FRAME' else float(self.operation[5:])
                visit_pose(context, frame)
            elif self.operation.startswith('PIN_'):
                if not SESSION: raise ValueError("Сначала начни правку позы.")
                SESSION.toggle_pin(context.scene, self.operation[4:])
            elif self.operation=='VIEW':
                for area in context.screen.areas:
                    if area.type=='VIEW_3D':
                        rig = context.scene.workshop_body_rig
                        if not rig or TARGETS['Head'] not in rig.pose.bones:
                            raise ValueError("Выбери скелет персонажа.")
                        view = area.spaces.active.region_3d
                        view.view_perspective = 'ORTHO'
                        view.view_location = rig.matrix_world @ rig.pose.bones[TARGETS['Pelvis']].head
                        view.view_distance = max(1.0, (rig.matrix_world @ rig.pose.bones[TARGETS['Head']].head - view.view_location).length * 4.5)
            return {'FINISHED'}
        except Exception as exc:self.report({'ERROR'},str(exc));return {'CANCELLED'}


class BODY_PT_panel(bpy.types.Panel):
    bl_label='Управление позой';bl_idname='BODY_PT_panel';bl_space_type='VIEW_3D';bl_region_type='UI';bl_category='Тело'
    def draw(self,context):
        l=self.layout;s=context.scene
        l.prop(s,'workshop_body_rig',text='Скелет')
        l.prop(s,'workshop_body_single_frame',text='Только один кадр')
        draw_pose_frames(l, s)
        if not SESSION:
            l.label(text=f'Кадр {s.frame_current}: выбери позу в клипе')
            l.operator('workshop_body.action',text='Марионетка · править кадр',icon='POSE_HLT').operation='BEGIN'
        else:
            l.label(text=f'Правка кадра {SESSION.frame}',icon='EDITMODE_HLT')
            l.label(text='ЛКМ по точке → G; поворот → R')
            l.label(text='X / Y / Z ограничивает ось')
            draw_pose_pins(l)
            if context.object and context.object.get('workshop_body_point') in ('LHand','RHand'):
                l.label(text='R X X · сгиб до ±90°')
                l.label(text='R Y Y · поворот вдоль ладони до ±90°')
                l.label(text='R Z Z · сгиб вбок до ±22°')
            row=l.row(align=True);row.prop(s,'workshop_body_pin_left',text='Опора Л',toggle=True);row.prop(s,'workshop_body_pin_right',text='Опора П',toggle=True)
            l.label(text='Опора держится в положении точки.')
            l.label(text='Для шага перемести точку стопы.')
            l.label(text='Новая точка отпускает предыдущую.')
            l.operator('workshop_body.action',text='Записать позу в копию клипа',icon='KEY_HLT').operation='COMMIT'
            l.operator('workshop_body.action',text='Отменить правку',icon='LOOP_BACK').operation='CANCEL'
        l.separator();l.operator('workshop_body.action',text='Показать всё тело',icon='VIEW_CAMERA').operation='VIEW'
        l.prop(s,'workshop_body_diagnostic',text='Диагностический манекен',toggle=True)
        l.label(text='Запиши позу перед сменой кадра.')
        l.label(text='Ctrl+Shift+S — сохранить свой .blend')
        box=l.box()
        for line in s.workshop_body_status.split(' · '):
            box.label(text=line)


def register():
    for cls in (BODY_OT_action,BODY_OT_move_waypoint,BODY_PT_panel):bpy.utils.register_class(cls)
    bpy.types.Scene.workshop_body_rig=PointerProperty(type=bpy.types.Object)
    bpy.types.Scene.workshop_body_single_frame=BoolProperty(default=False)
    bpy.types.Scene.workshop_pose_next_frame=IntProperty(name='Кадр перехода', default=1)
    bpy.types.Scene.workshop_body_follow_hands=BoolProperty(default=False)
    bpy.types.Scene.workshop_body_pin_left=BoolProperty(default=True)
    bpy.types.Scene.workshop_body_pin_right=BoolProperty(default=True)
    bpy.types.Scene.workshop_body_diagnostic=BoolProperty(default=False,update=diagnostic_update)
    bpy.types.Scene.workshop_body_status=StringProperty(default='Выбери кадр существующего клипа.')
    if not bpy.app.background:bpy.app.timers.register(tick,persistent=True)
    bpy.app.handlers.save_pre.append(save_pose)
    bpy.app.handlers.undo_post.append(restore_pose_history)
    bpy.app.handlers.redo_post.append(restore_pose_history)
