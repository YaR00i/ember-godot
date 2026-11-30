"""Clip-local prop animation. Controls rotate about the authored primary contact."""
import json
import bpy
from mathutils import Matrix

FIELD = 'workshop_regrip_keys'
TAG = 'workshop_regrip_helper'
SPACES = {'main':'Ведущая рука', 'hand':'Ведущая рука', 'other':'Другая рука', 'free':'Свободно', 'base':'По клипу'}


def keys(scene):
    return json.loads(scene.get(FIELD, '[]'))


def prop(scene):
    return next(o for o in scene.objects if o.get('workshop_clip_item'))


def contact(item):
    marker = next((o for o in item.children if o.name.split('.')[0] == 'WorkshopGripPrimary'), None)
    return marker.matrix_local.copy() if marker else Matrix.Identity(4)


def held(scene, frame):
    result = bool(scene.get('workshop_starts_held'))
    for at, name in sorted((m.frame,m.name) for m in scene.timeline_markers if m.name in ('grip','release')):
        if at > frame: break
        result = name == 'grip'
    return result


def new_helper(scene, title):
    obj = bpy.data.objects.new(title,None)
    scene.collection.objects.link(obj)
    obj[TAG] = True
    obj.hide_render = True
    obj.empty_display_size = .018
    obj.hide_set(True)
    return obj


def reference(scene, space, primary):
    base = new_helper(scene, 'Основа перехвата')
    rig = scene.get('workshop_contact_rig') or scene.workshop_body_rig
    if space == 'main':
        anchor = next((o for o in scene.objects if o.get('workshop_mount_edit') == 'grip_bone'),None)
        if anchor:
            base.parent = anchor
            base.matrix_basis = primary
            return base
    if space in ('main','hand','other'):
        lead = scene['workshop_grip_bone']
        name = {'J_Bip_R_Hand':'J_Bip_L_Hand','J_Bip_L_Hand':'J_Bip_R_Hand'}[lead] if space=='other' else lead
        follower = new_helper(scene,'Вторая кисть перехвата')
        follow = follower.constraints.new('COPY_TRANSFORMS')
        follow.target, follow.subtarget = rig, name
        base.parent = follower
        base.matrix_basis = (rig.matrix_world @ rig.data.bones[name].matrix_local).to_3x3().inverted().to_4x4()
    else:
        base.parent = rig
        base.matrix_basis = rig.matrix_world.to_3x3().inverted().to_4x4()
    return base


def timeline(scene):
    return (scene.frame_current + scene.frame_subframe-scene.frame_start)/scene.render.fps


def rebuild(scene, rows):
    item = prop(scene)
    for c in list(item.constraints):
        if c.name.startswith('Ember Regrip '):
            if item.animation_data:
                from bpy_extras.anim_utils import action_get_channelbag_for_slot
                animation = item.animation_data
                bag = action_get_channelbag_for_slot(animation.action, animation.action_slot) if animation.action else None
                if bag:
                    curve = bag.fcurves.find(c.path_from_id('influence'))
                    if curve: bag.fcurves.remove(curve)
            item.constraints.remove(c)
    actions = set()
    for o in list(scene.objects):
        if o.get(TAG):
            if o.animation_data and o.animation_data.action and o.animation_data.action.get(TAG):
                actions.add(o.animation_data.action)
            bpy.data.objects.remove(o, do_unlink=True)
    for action in actions:
        if action.users==0: bpy.data.actions.remove(action)
    scene[FIELD] = json.dumps(rows)
    primary = contact(item)
    starts = [i for i,r in enumerate(rows) if i==0 or r[1]!=rows[i-1][1]]
    fps = scene.render.fps
    support_root = None
    if any(row[1]=='other' for row in rows) and scene.get('workshop_live_contact'):
        # The original target chain is parented to the displayed prop. Reading
        # it to solve the arm that also carries the prop would close an IK cycle.
        support_root = new_helper(scene,'Опора вспомогательной руки')
        support_root.parent = next((o for o in scene.objects if o.get('workshop_mount_edit')=='grip_bone'),None)
        copies = {item:support_root}
        def local_copy(obj):
            if obj not in copies:
                node = new_helper(scene,'Опора · '+obj.name)
                node.parent = local_copy(obj.parent)
                node.matrix_parent_inverse = obj.matrix_parent_inverse
                node.matrix_basis = obj.matrix_basis
                if obj.animation_data and obj.animation_data.action:
                    animation = node.animation_data_create()
                    animation.action = obj.animation_data.action
                    animation.action_slot_handle = obj.animation_data.action_slot_handle
                copies[obj] = node
            return copies[obj]
        for role in ('draw','secondary'):
            for prefix in ('target_','orientation_'):
                key = prefix+role
                source = scene.get('workshop_'+key)
                if source: scene['workshop_regrip_'+key] = local_copy(source)
        from act_clip import update_support
        update_support(scene)
    for start,end in zip(starts, starts[1:]+[len(rows)]):
        row = rows[start]
        if row[1]=='base': continue
        base = reference(scene,row[1],primary)
        target = new_helper(scene,'Перехват · '+SPACES[row[1]])
        target.parent = base
        target['workshop_regrip_start'] = row[0]
        target.show_in_front = True
        target.empty_display_type = 'ARROWS'
        target.empty_display_size = .075
        target.lock_scale = (True,True,True)
        output = new_helper(scene,'Положение предмета от рукояти')
        output.parent = target
        output.matrix_basis = primary.inverted()
        constraint = item.constraints.new('COPY_TRANSFORMS')
        constraint.name = f'Ember Regrip {start}'
        constraint.target = output
        support_follow = None
        if support_root and row[1]=='main':
            support_follow = support_root.constraints.new('COPY_TRANSFORMS')
            support_follow.target = output
        begin = scene.frame_start+row[0]*fps
        stop = scene.frame_start+rows[end][0]*fps if end<len(rows) else scene.frame_end+1
        for frame in sorted({scene.frame_start,begin,stop,*(m.frame for m in scene.timeline_markers if m.name in ('grip','release'))}):
            constraint.influence = float(begin-1.e-5 <= frame < stop-1.e-5)
            constraint.keyframe_insert('influence',frame=frame)
            if support_follow:
                support_follow.influence = constraint.influence
                support_follow.keyframe_insert('influence',frame=frame)
        for at,_,x,y,z,rx,ry,rz,scale in rows[start:end]:
            target.location = (x,y,z)
            target.rotation_euler = (rx,ry,rz)
            target.scale = (scale,)*3
            for path in ('location','rotation_euler','scale'):
                target.keyframe_insert(path,frame=scene.frame_start+at*fps)
        from bpy_extras.anim_utils import action_get_channelbag_for_slot
        curves_to_set = [(target,'LINEAR'),(item,'CONSTANT')]
        if support_follow: curves_to_set.append((support_root,'CONSTANT'))
        for obj,interp in curves_to_set:
            anim = obj.animation_data
            if obj != item: anim.action[TAG] = True
            for curve in action_get_channelbag_for_slot(anim.action,anim.action_slot).fcurves:
                if obj == item and curve.data_path != constraint.path_from_id('influence'): continue
                for k in curve.keyframe_points: k.interpolation = interp
    scene.frame_set(scene.frame_current,subframe=scene.frame_subframe)
    from act_clip import update_support
    update_support(scene)
    bpy.context.view_layer.update()


def current_control(scene, rows, at):
    index = next((i for i in reversed(range(len(rows))) if rows[i][0]<=at+1.e-6),None)
    if index is None or rows[index][1]=='base': return None
    while index and rows[index-1][1]==rows[index][1]: index-=1
    return next(o for o in scene.objects if o.get('workshop_regrip_start')==rows[index][0])


def edit(context, operation):
    scene = context.scene
    if scene.get('workshop_mount_draft') or scene.get('workshop_editing_pose'):
        raise ValueError('Сначала заверши правку марионетки или крепления.')
    frame = scene.frame_current+scene.frame_subframe
    if operation=='main' and not any(o.get('workshop_mount_edit')=='grip_bone' for o in scene.objects):
        operation = 'hand'
    at = timeline(scene)
    rows = keys(scene)
    active = current_control(scene,rows,at)
    if operation == 'remove':
        filtered = [r for r in rows if abs(r[0]-at)>1.e-6]
        if len(filtered)==len(rows): raise ValueError('На этом кадре нет ключа перехвата.')
        rebuild(scene,filtered)
        return
    if operation == 'key':
        if not active: raise ValueError('Сначала выбери руку для перехвата.')
        if context.view_layer.objects.active != active:
            raise ValueError('Выбери текущую точку кнопкой руки или «Открепить», затем запиши её положение.')
        space = next(r[1] for r in reversed(rows) if r[0]<=at+1.e-6)
        row = [at,space,*active.location,*active.rotation_euler,active.scale.x]
    elif operation == 'base':
        row = [at,'base',0,0,0,0,0,0,1]
    elif operation in SPACES:
        if active and active.parent and next(r[1] for r in reversed(rows) if r[0]<=at+1.e-6) == operation:
            select(context,active)
            return
        item = prop(scene)
        primary = contact(item)
        world = item.matrix_world @ primary
        base = reference(scene,operation,primary)
        context.view_layer.update()
        local = base.matrix_world.inverted() @ world
        row = [at,operation,*local.translation,*local.to_euler(),local.to_scale().x]
        if not rows and operation == 'main' and held(scene,frame):
            begin = max([scene.frame_start]+[m.frame for m in scene.timeline_markers if m.name=='grip' and m.frame<=frame])
            t = (begin-scene.frame_start)/scene.render.fps
            if t < at-1.e-6: rows.append([t,'main',0,0,0,0,0,0,1])
    else:
        raise ValueError('Неизвестная операция перехвата.')
    rows = sorted([r for r in rows if abs(r[0]-at)>1.e-6]+[row])
    rebuild(scene,rows)
    control = current_control(scene,rows,at)
    if control: select(context,control)


def select(context, target):
    if context.mode != 'OBJECT': bpy.ops.object.mode_set(mode='OBJECT')
    for obj in context.selected_objects: obj.select_set(False)
    target.hide_set(False)
    target.select_set(True)
    context.view_layer.objects.active = target


class WORKSHOP_OT_regrip(bpy.types.Operator):
    bl_idname = 'pose.workshop_regrip'
    bl_label = 'Перехват в клипе'
    bl_options = {'REGISTER','UNDO'}
    operation: bpy.props.StringProperty()

    def execute(self,context):
        try:
            edit(context,self.operation)
        except (ValueError,RuntimeError) as error:
            self.report({'WARNING'},str(error))
            return {'CANCELLED'}
        return {'FINISHED'}


def draw(layout, scene):
    if not scene.get('workshop_clip_item_id') or not scene.get('workshop_grip_bone'): return
    box = layout.box()
    box.label(text='Крепление предмета · этот кадр')
    row = box.row(align=True)
    right = scene.get('workshop_grip_bone')=='J_Bip_R_Hand'
    for key,title in [('main' if right else 'other','К правой'),('other' if right else 'main','К левой'),('free','Открепить')]:
        row.operator('pose.workshop_regrip',text=title).operation = key
    if keys(scene):
        at = timeline(scene)
        current = next((r for r in reversed(keys(scene)) if r[0]<=at+1.e-6),None)
        label = 'по клипу'
        if current:
            mode = current[1]
            if mode=='free': label = 'свободно'
            elif mode!='base': label = 'правая кисть' if (mode!='other')==right else 'левая кисть'
        box.label(text='Привязка: '+label)
        box.label(text='G — сместить, R — повернуть вокруг рукояти')
        row = box.row(align=True)
        row.operator('pose.workshop_regrip',text='Записать ключ').operation = 'key'
        row.operator('pose.workshop_regrip',text='Удалить ключ').operation = 'remove'
        box.operator('pose.workshop_regrip',text='Вернуться к креплению клипа').operation = 'base'
