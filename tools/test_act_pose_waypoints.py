"""Run in Blender background mode with a staff_draw ACT working .blend. Edits stay in memory."""
from pathlib import Path
import sys
from math import radians

import bpy
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "addons/animation_workshop"))
import blender_exchange as bridge
from pose_trajectory import action_points

scene = bpy.context.scene
rig = next(obj for obj in scene.objects if obj.type == 'ARMATURE' and "J_Bip_C_UpperChest" in obj.pose.bones)
controls = bridge.install_body_controls(Path(bridge.__file__).with_name("pose_controls.py"), rig)
bridge.install_clip_playback(scene)
scene.workshop_body_single_frame = False
contact = scene.timeline_markers["grip"].frame
start = scene.frame_start
assert contact - start >= 6
waypoint = start + (contact-start)//3
side = scene["workshop_grip_bone"].split("_")[-2]


def arm_reach(side):
    scene.frame_set(start)
    editing = controls["begin"](bpy.context)
    def point(key):
        return rig.matrix_world @ rig.pose.bones[controls['TARGETS'][key]].head
    torso = {key: point(key) for key in ('Neck', 'Chest', 'Pelvis')}
    key = side + 'Hand'
    hand = editing.points[key]
    origin = point(key)
    shoulders = [rig.matrix_world @ rig.pose.bones[f'J_Bip_{s}_UpperArm'].head for s in 'LR']
    across = (shoulders[0]-shoulders[1]).normalized()
    up = (torso['Neck']-torso['Pelvis']).normalized()
    near_chest = torso['Chest'] + across.cross(up)*.14
    # Move through reachable, overextended and tightly folded poses without pinning the torso.
    shoulder = shoulders['LR'.index(side)]
    upper = rig.pose.bones[f'J_Bip_{side}_UpperArm']
    lower = rig.pose.bones[f'J_Bip_{side}_LowerArm']
    collar = rig.pose.bones[f'J_Bip_{side}_Shoulder']
    collar_start = collar.matrix.to_quaternion()
    for goal in (near_chest, origin, origin + across*.07, shoulder, near_chest):
        hand.location = goal
        bpy.context.view_layer.update()
        editing.solve(scene)
        assert all((point(k)-v).length < .00005 for k,v in torso.items())
        if (goal-near_chest).length < .00001:
            assert (point(key)-goal).length < .001
        elbow = rig.matrix_world @ rig.pose.bones[f'J_Bip_{side}_LowerArm'].head
        assert (elbow-(rig.matrix_world @ upper.head)).angle(point(key)-elbow) <= radians(145.1)
    # Follow the belt from the flank towards the middle of the back; the elbow
    # stays outside, the collar participates, and an R turn keeps the palm planted.
    out = across if side=='L' else -across
    back = up.cross(across).normalized()
    waist = torso['Chest'] - up*.03
    for lateral, depth in ((.21,.02),(.15,.095),(.08,.125),(.025,.135)):
        goal = waist + out*lateral + back*depth
        first = hand.location.copy()
        for step in range(1,6):
            hand.location = first.lerp(goal,step/5)
            bpy.context.view_layer.update()
            editing.solve(scene)
        assert (point(key)-goal).length < .001
        if lateral == .21:
            shoulder_at_flank = rig.matrix_world @ upper.head
            _, _, flank_roll = controls['forearm_roll'](editing, key)
    forward = (shoulder_at_flank - (rig.matrix_world @ upper.head)).dot(back)
    assert .003 < forward < .035, (side, forward)
    _, _, back_roll = controls['forearm_roll'](editing, key)
    assert abs(back_roll-flank_roll) < 1., (side, flank_roll, back_roll)
    assert ((rig.matrix_world @ lower.head)-goal).dot(out) > .11
    assert abs(collar_start.dot(collar.matrix.to_quaternion())) < .999
    before = lower.matrix.to_quaternion()
    z = back if side=='R' else -back
    y = (-out-up*.15).normalized()
    x = y.cross(z).normalized()
    goal_rotation = Matrix((x,y,x.cross(y))).transposed().to_quaternion()
    start_rotation = hand.matrix_world.to_quaternion()
    for step in range(1,9):
        hand.matrix_world = Matrix.LocRotScale(goal,start_rotation.slerp(goal_rotation,step/8),hand.matrix_world.to_scale())
        bpy.context.view_layer.update()
        editing.solve(scene)
    actual_rotation = Matrix(editing.control_matrix(key,editing.fk()).tolist()).to_quaternion()
    assert abs(actual_rotation.dot(goal_rotation)) > .9998
    assert abs(before.dot(lower.matrix.to_quaternion())) < .999
    assert (point(key)-goal).length < .001
    assert all((point(k)-v).length < .00005 for k,v in torso.items())
    # Rotate the palm after dragging beyond reach. The residual position goal
    # must not trigger another shoulder solve or move the elbow.
    hand.location += out * 1.0
    bpy.context.view_layer.update()
    editing.solve(scene)
    shoulder_before = upper.matrix.copy()
    elbow_before = (rig.matrix_world @ lower.head).copy()
    hand.matrix_world = hand.matrix_world @ Matrix.Rotation(radians(25), 4, 'Y')
    bpy.context.view_layer.update()
    editing.solve(scene)
    assert (rig.matrix_world @ lower.head - elbow_before).length < .00005
    assert abs(upper.matrix.to_quaternion().dot(shoulder_before.to_quaternion())) > .99999
    controls["cancel"](bpy.context)


for arm_side in 'LR':
    arm_reach(arm_side)


def elbow_to_flank(side, follow):
    scene.frame_set(21)
    scene.workshop_body_follow_hands = follow
    editing = controls['begin'](bpy.context)
    def joint(name):
        return rig.matrix_world @ rig.pose.bones[name].head
    prefix = f'J_Bip_{side}_'
    hip = joint('J_Bip_C_Hips')
    up = (joint('J_Bip_C_Neck')-hip).normalized()
    across = joint('J_Bip_L_UpperArm')-joint('J_Bip_R_UpperArm')
    outward = (across-up*across.dot(up)).normalized()
    back = up.cross(outward)
    if side == 'R':
        outward.negate()
    shoulder = joint(prefix+'UpperArm')
    length = (joint(prefix+'LowerArm')-shoulder).length
    point = editing.points[side+'Hand']
    gaps = []
    for lateral, depth in ((.60,.05),(.10,.80),(-.15,.94)):
        goal = hip + length*(outward*lateral+back*depth+up*.64)
        previous = point.location.copy()
        for step in range(1,13):
            point.location = previous.lerp(goal,step/12)
            bpy.context.view_layer.update()
            editing.solve(scene)
        assert (joint(prefix+'Hand')-goal).length < .001
        shoulder = joint(prefix+'UpperArm')
        arm = joint(prefix+'LowerArm')-shoulder
        gaps.append(arm.dot(outward))
        if len(gaps) == 1:
            flank_shoulder = shoulder.copy()
    assert gaps[0] > gaps[1] > gaps[2] and abs(gaps[2]) < .18*length, gaps
    assert arm.dot(up) < -.85*length and arm.dot(back) < .48*length, arm
    assert (flank_shoulder-shoulder).dot(back) > .015*length
    editing.toggle_pin(scene, side+'Elbow')
    elbow = joint(prefix+'LowerArm')
    point.location += outward*.01
    bpy.context.view_layer.update()
    editing.solve(scene)
    assert (joint(prefix+'LowerArm')-elbow).length < .0002
    editing.toggle_pin(scene, side+'Elbow')
    controls['cancel'](bpy.context)
    scene.workshop_body_follow_hands = False


elbow_to_flank('R', False)
elbow_to_flank('L', True)


def wrist(frame):
    scene.frame_set(frame)
    return (rig.matrix_world @ rig.pose.bones[scene["workshop_grip_bone"]].matrix).translation.copy()


initial = wrist(start)
scene.frame_set(waypoint)
editing = controls["begin"](bpy.context)
editing.points[side+"Hand"].location.y += .045
bpy.context.view_layer.update()
controls["commit"](bpy.context)
target = wrist(waypoint)
controls["align_item_contact"](bpy.context, "grip")
anchors = {o.get("workshop_mount_edit"): o for o in scene.objects if o.get("workshop_mount_edit")}
a, b = [anchors[k].matrix_world.copy() for k in ("holster_bone","grip_bone")]
assert (a.translation-b.translation).length < .0005
assert abs(a.to_quaternion().dot(b.to_quaternion())) > .99999
assert (wrist(start)-initial).length < .0001
assert (wrist(waypoint)-target).length < .0001
assert (wrist(waypoint-1)-target).length < (initial-target).length
keys = action_points(rig.animation_data.action)[scene["workshop_grip_bone"]]["rotation"]
assert waypoint in keys and contact in keys

# Only the authored poses and phase boundaries should remain on this channel.
from bpy_extras.anim_utils import action_get_channelbag_for_slot
animation = rig.animation_data
bag = action_get_channelbag_for_slot(animation.action, animation.action_slot)
path = rig.pose.bones[f"J_Bip_{side}_UpperArm"].path_from_id("rotation_quaternion")
curve = bag.fcurves.find(path, index=0)
assert [round(k.co.x) for k in curve.keyframe_points] == [start, waypoint, contact, scene.frame_end]
handle = curve.keyframe_points[1].handle_right.copy()
mid = (waypoint + contact) / 2
previous = curve.evaluate(mid)
curve.keyframe_points[1].handle_left_type = 'FREE'
curve.keyframe_points[1].handle_right_type = 'FREE'
curve.keyframe_points[1].handle_right = (handle.x, handle.y + .1)
curve.update()
assert abs(curve.evaluate(mid)-previous) > .001

scene.frame_set(contact)
editing = controls["begin"](bpy.context)
palm = (rig.matrix_world @ rig.pose.bones[scene["workshop_grip_bone"]].matrix).copy()
elbow = rig.pose.bones[f"J_Bip_{side}_LowerArm"]
original_elbow = elbow.head.copy()
editing.elbows[side].location.x += .04
bpy.context.view_layer.update()
editing.solve(scene)
assert (elbow.head-original_elbow).length > .002
assert ((rig.matrix_world @ rig.pose.bones[scene["workshop_grip_bone"]].matrix).translation-palm.translation).length < .0005
controls["cancel"](bpy.context)

scene.workshop_body_single_frame = True
before, after = wrist(waypoint-1), wrist(waypoint+1)
scene.frame_set(waypoint)
editing = controls["begin"](bpy.context)
editing.points[side+"Hand"].location.z += .015
bpy.context.view_layer.update()
controls["commit"](bpy.context)
assert (wrist(waypoint-1)-before).length < .0001 and (wrist(waypoint+1)-after).length < .0001
scene.workshop_body_single_frame = False
# Use the panel operators to write three poses and revisit them out of order.
stages = [waypoint+2, waypoint+4.5, waypoint+8]
poses = {}
def go(frame):
    assert bpy.ops.workshop_body.action(operation=f"POSE_{frame}") == {'FINISHED'}
    assert controls['pose_frame'](scene) == frame
for index, frame in enumerate(stages):
    go(frame)
    hand = rig.pose.bones['J_Bip_R_Hand']
    arm = hand.parent
    before_roll = arm.matrix.to_quaternion()
    elbow, wrist_pos = arm.head.copy(), hand.head.copy()
    assert bpy.ops.workshop_body.action(operation="ROLL_PLUS") == {'FINISHED'}
    assert abs(before_roll.rotation_difference(arm.matrix.to_quaternion()).angle-radians(5)) < .001
    assert (arm.head-elbow).length < .00001 and (hand.head-wrist_pos).length < .00001
    point = bpy.context.view_layer.objects.active
    point.location.y += (index+1)*.006
    bpy.context.view_layer.update()
    controls['begin'].__globals__['SESSION'].solve(scene)
    poses[frame] = hand.matrix.copy()
for frame in reversed(stages[:-1]):
    go(frame)
    assert (hand.matrix.translation-poses[frame].translation).length < .0001
    assert abs(hand.matrix.to_quaternion().dot(poses[frame].to_quaternion())) > .99999
go(stages[-1])
assert (hand.matrix.translation-poses[stages[-1]].translation).length < .0001
assert set(stages) <= set(action_points(rig.animation_data.action)[hand.name]['rotation'])
go(stages[1])
assert bpy.ops.workshop_body.action(operation='DELETE_POSE') == {'FINISHED'}
remaining = action_points(rig.animation_data.action, rig)
assert all(stages[1] not in frames for kinds in remaining.values() for frames in kinds.values())
assert {stages[0], stages[2]} <= set(remaining[hand.name]['rotation'])
assert controls['pose_frame'](scene) == stages[1]
assert controls['begin'].__globals__['SESSION'] is not None
for frame in (stages[0], stages[2]):
    go(frame)
    assert (hand.matrix.translation-poses[frame].translation).length < .0001
go(contact-1)
draft = controls['begin'].__globals__['SESSION']
draft.points[side+'Hand'].location.z += .02
bpy.context.view_layer.update()
controls['commit'](bpy.context)
draft = controls['begin'](bpy.context)
chest = draft.points['Chest']
goal = Matrix.Rotation(radians(25), 4, 'Z') @ chest.matrix_world
goal.translation = chest.matrix_world.translation
chest.matrix_world = goal
bpy.context.view_layer.update()
draft.solve(scene)
chest_world = rig.matrix_world @ rig.pose.bones['J_Bip_C_Chest'].matrix
assert abs(chest_world.to_quaternion().dot(goal.to_quaternion())) > .9999
controls['commit'](bpy.context)
before_pose = {b.name:b.matrix.copy() for b in rig.pose.bones if b.name.startswith('J_Bip_')}
before_hand = rig.matrix_world @ rig.pose.bones[scene['workshop_grip_bone']].matrix
item = next(obj for obj in scene.objects if obj.get('workshop_clip_item'))
before_item = item.matrix_world.copy()
assert bpy.ops.workshop_body.action(operation='HOLD_GRIP') == {'FINISHED'}
assert scene.frame_current == contact and scene.get('workshop_saved_grip')
for frame in (contact-1, contact-.5, contact):
    controls['set_pose_frame'](scene, frame)
    for name, previous in before_pose.items():
        current = rig.pose.bones[name].matrix
        assert max(abs(a-b) for row, ref in zip(current,previous) for a,b in zip(row,ref)) < .0001, (frame,name)
    current_hand = rig.matrix_world @ rig.pose.bones[scene['workshop_grip_bone']].matrix
    assert (current_hand.translation-before_hand.translation).length < .0001
    assert abs(current_hand.to_quaternion().dot(before_hand.to_quaternion())) > .99999
    assert (item.matrix_world.translation-before_item.translation).length < .0001
    assert abs(item.matrix_world.to_quaternion().dot(before_item.to_quaternion())) > .99999
# Two authored poses can straddle the handoff. Retime only the free arm,
# including a keyed finger, without carrying the marker or the other wrist.
from pose_trajectory import WAYPOINTS, move_waypoint
import json
action = bpy.data.actions.new("Partial retime fixture")
rig.animation_data.action = action
free_side = 'L' if side == 'R' else 'R'
names = [f"J_Bip_{free_side}_LowerArm", f"J_Bip_{free_side}_Index2", scene["workshop_grip_bone"]]
for name in names:
    bone = rig.pose.bones[name]
    for frame, value in ((contact-1, 0.), (contact, .25)):
        bone.rotation_quaternion = (1., value, 0., 0.)
        bone.keyframe_insert("rotation_quaternion", frame=frame)
action[WAYPOINTS] = json.dumps({name: {"rotation": [contact-1, contact]} for name in names})
bag = action_get_channelbag_for_slot(action, rig.animation_data.action_slot)
for curve in bag.fcurves:
    curve.keyframe_points[0].interpolation = 'CONSTANT'
scope = f"J_Bip_{free_side}_Shoulder"
move_waypoint(scene, rig, action, contact-1, contact-8, scope)
for name in names[:2]:
    path = rig.pose.bones[name].path_from_id("rotation_quaternion")
    c = bag.fcurves.find(path, index=1)
    assert [k.co.x for k in c.keyframe_points] == [contact-8, contact]
    assert 0. < c.evaluate(contact-4) < .25
assert action_points(action,rig)[names[2]]["rotation"] == [contact-1, contact]
assert scene.timeline_markers["grip"].frame == contact
try:
    move_waypoint(scene, rig, action, contact-8, contact, scope)
except ValueError:
    pass
else:
    raise AssertionError("Retiming must preserve a distinct authored pose at the destination")
print("ACT_POSE_WAYPOINTS_PASS", flush=True)
