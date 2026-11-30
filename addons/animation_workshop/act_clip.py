"""Put an Ember clip on the editable ACT skeleton and return it on its original bind pose."""

import json
from contextlib import contextmanager
from pathlib import Path

import bpy


@contextmanager
def transport_scene(path, retained=None):
    window = bpy.context.window
    original = window.scene
    existing = set(bpy.data.user_map())
    scene = bpy.data.scenes.new("Ember Clip Exchange")
    try:
        window.scene = scene
        scene.render.fps = 60
        with bpy.context.temp_override(scene=scene, view_layer=scene.view_layers[0]):
            bpy.ops.import_scene.gltf(filepath=str(path))
        rigs = [obj for obj in scene.objects if obj.type == 'ARMATURE']
        if len(rigs) != 1 or not rigs[0].animation_data or not rigs[0].animation_data.action:
            raise ValueError("В клипе Ember нужен один скелет с движением.")
        yield scene, rigs[0]
    finally:
        window.scene = original
        users = bpy.data.user_map()
        created = set(users) - existing
        keep = set(retained or ())
        # Imported meshes, materials, packed images and child actions belong to the prop.
        while True:
            dependencies = {block for block in created - keep if users[block] & keep}
            if not dependencies:
                break
            keep.update(dependencies)
        bpy.data.batch_remove(ids=created - keep)


def _rest_axes(rig, bone):
    return (rig.matrix_world @ bone.bone.matrix_local).to_3x3()


def _sample(scene, source, target, first, last):
    pairs = {}
    for bone in source.pose.bones:
        other = target.pose.bones.get(bone.name)
        if other is None:
            continue
        source_parent = bone.parent.name if bone.parent else None
        target_parent = other.parent.name if other.parent else None
        if source_parent != target_parent:
            if bone.name.startswith("J_Bip_"):
                raise ValueError(f"Разная иерархия костей ACT и Ember у {bone.name}.")
            continue
        axes = _rest_axes(target, other).inverted() @ _rest_axes(source, bone)
        rotation = axes.normalized().to_quaternion()
        pairs[bone.name] = bone, axes, rotation
    if "J_Bip_C_Hips" not in pairs:
        raise ValueError("Клип не совпадает с ригом VRoid.")
    frames = []
    for frame in range(first, last + 1):
        scene.frame_set(frame)
        pose = {}
        for name, (bone, axes, rotation) in pairs.items():
            basis = bone.matrix_basis
            if scene.get("workshop_live_contact") or any(not constraint.mute and constraint.influence for constraint in bone.constraints):
                parent = bone.parent
                options = dict(parent_matrix=parent.matrix, parent_matrix_local=parent.bone.matrix_local) if parent else {}
                basis = bone.bone.convert_local_to_pose(bone.matrix, bone.bone.matrix_local, invert=True, **options)
            position, orientation, scale = basis.decompose()
            pose[name] = axes @ position, rotation @ orientation @ rotation.inverted(), scale
        frames.append(pose)
    return frames


def _manual_waypoints(transport, target, frames, first, mask, points):
    """Detect direct FK edits beyond the mask against the exact exported baseline."""
    candidates = [(name, target.pose.bones[name]) for name in frames[0] if name not in mask]
    changes = {}
    for index, pose in enumerate(frames):
        transport.frame_set(first + index)
        for name, bone in candidates:
            position, rotation, scale = pose[name]
            old_position, old_rotation, old_scale = bone.matrix_basis.decompose()
            differences = {"position": (position-old_position).length > .0001,
                           "rotation": abs(rotation.normalized().dot(old_rotation.normalized())) < .9999995,
                           "scale": (scale-old_scale).length > .0001}
            for kind, changed in differences.items():
                if changed and not points.get(name, {}).get(kind):
                    changes.setdefault((name,kind), []).append(first+index)
    for (name,kind), times in changes.items():
        points.setdefault(name, {})[kind] = times


def _apply(rig, frames, first, name):
    action = bpy.data.actions.new(name)
    rig.animation_data_create().action = action
    previous = {}
    for frame, pose in enumerate(frames, first):
        for name, (position, orientation, scale) in pose.items():
            bone = rig.pose.bones[name]
            if name in previous:
                orientation.make_compatible(previous[name])
            previous[name] = orientation
            bone.rotation_mode = 'QUATERNION'
            bone.location = position
            bone.rotation_quaternion = orientation
            bone.scale = scale
            for channel in ("location", "rotation_quaternion", "scale"):
                bone.keyframe_insert(channel, frame=frame, group=name)


@contextmanager
def export_selection(scene, transport, rig):
    view_layer = bpy.context.view_layer
    selected = list(bpy.context.selected_objects)
    active = view_layer.objects.active
    # One skin makes Blender emit glTF joint metadata. It is the only geometry
    # needed by Godot to identify the animation's Skeleton3D.
    skins = [obj for obj in transport.objects if obj.type == 'MESH' and obj.find_armature() == rig]
    if not skins:
        raise ValueError("В клипе отсутствует привязка меша к скелету.")
    skin = min(skins, key=lambda obj: len(obj.data.vertices))
    objects = {}
    for obj in (rig, skin):
        while obj is not None and obj not in objects:
            objects[obj] = None
            obj = obj.parent
    for obj in selected:
        obj.select_set(False)
    try:
        for obj in objects:
            scene.collection.objects.link(obj)
        view_layer.update()
        for obj in objects:
            obj.select_set(True)
        yield
    finally:
        for obj in objects:
            scene.collection.objects.unlink(obj)
        for obj in selected:
            obj.select_set(True)
        view_layer.objects.active = active


def contact_mount(rig, bone, item, key, frames):
    from math import pi
    from mathutils import Matrix
    record = frames.get(key, {})
    if record.get("bone") != bone.name:
        return None
    label = "WorkshopGripPrimary" if key == "grip_bone" else "WorkshopStowPrimary"
    marker = next((o for o in item.children if o.name.split(".")[0] == label), None)
    if marker is None:
        return None
    axis = Matrix.Rotation(-pi / 2, 4, 'X')
    contact = axis.inverted() @ Matrix(record["frame"]) @ axis
    return _rest_axes(rig, bone).inverted().to_4x4() @ contact @ marker.matrix_local.inverted()


def refresh_contact_mounts(scene, rig, path, frames):
    """Refresh inherited sockets on resume. Keep artist-edited mounts and keys."""
    meta = json.loads(Path(str(path) + ".json").read_text(encoding="utf-8"))
    if not meta.get('item_id'):
        return
    item = next((o for o in scene.objects if o.get("workshop_clip_item") == meta['item_id']), None)
    if item is None or not frames:
        return
    from item_shape_exchange import _different
    from mathutils import Matrix
    with transport_scene(path) as (transport, source):
        prop = next(o for o in transport.objects if o.name.split(".")[0] == "WorkshopItem_" + meta["item_id"])
        phases = {scene.frame_start: bool(meta.get("starts_held"))}
        for name, seconds in sorted(meta.get("markers", {}).items(), key=lambda entry: entry[1]):
            if name in ("grip", "release"):
                phases[min(scene.frame_end, scene.frame_start + round(seconds * 60))] = name == "grip"
        seen = set()
        for frame, held in sorted(phases.items()):
            kind = "grip" if held else "holster"
            key = kind + "_bone"
            if key in seen:
                continue
            seen.add(key)
            anchor = next((o for o in scene.objects if o.get("workshop_mount_edit") == key), None)
            if anchor is None or scene.get("workshop_saved_" + kind):
                continue
            target = rig.pose.bones[meta[key]]
            new = contact_mount(rig, target, prop, key, frames)
            if new is None:
                continue
            if "workshop_mount_reference" in anchor:
                old = Matrix(json.loads(anchor["workshop_mount_reference"]))
            else:
                transport.frame_set(frame)
                bone = source.pose.bones[meta[key]]
                axes = _rest_axes(rig, target).inverted() @ _rest_axes(source, bone)
                old = axes.to_4x4() @ (source.matrix_world @ bone.matrix).inverted() @ prop.matrix_world
            if not _different(old, anchor.matrix_basis):
                anchor.matrix_basis = new
                anchor["workshop_mount_reference"] = json.dumps([list(row) for row in new])


def _attach_item(scene, transport, source, target, metadata, first, last, retained):
    item_id = metadata.get("item_id")
    if not item_id:
        return
    item = next((obj for obj in transport.objects if obj.name.split(".")[0] == "WorkshopItem_" + item_id), None)
    if item is None:
        raise ValueError("В обмене отсутствует выбранный предмет: " + item_id)
    scene["workshop_starts_held"] = bool(metadata.get("starts_held",False))
    scene["workshop_clip_item_id"] = item_id
    if metadata.get("support_rest"): scene["workshop_support_rest"] = metadata["support_rest"]
    scene["workshop_support_contact"] = metadata.get("support_contact","off")
    held = bool(metadata.get("starts_held", False))
    phases = {first: held}
    for marker, seconds in sorted(metadata.get("markers", {}).items(), key=lambda entry: entry[1]):
        if marker in ("grip", "release"):
            phases[min(last, first + round(seconds * 60))] = marker == "grip"
    helpers = {}
    switches = []
    for frame, held in sorted(phases.items()):
        key = "grip_bone" if held else "holster_bone"
        name = metadata[key]
        bone = source.pose.bones[name]
        other = target.pose.bones[name]
        if key not in helpers:
            transport.frame_set(frame)
            local = (source.matrix_world @ bone.matrix).inverted() @ item.matrix_world
            axes = _rest_axes(target, other).inverted() @ _rest_axes(source, bone)
            parent = bpy.data.objects.new("Крепление · " + name, None)
            scene.collection.objects.link(parent)
            parent.empty_display_size = .02
            follow = parent.constraints.new("COPY_TRANSFORMS")
            follow.target, follow.subtarget = target, name
            anchor = bpy.data.objects.new("Положение предмета · " + name, None)
            scene.collection.objects.link(anchor)
            anchor.empty_display_size = .02
            anchor["workshop_mount_edit"] = key
            anchor.show_in_front = True
            anchor.parent = parent
            mount = contact_mount(target, other, item, key, metadata.get("contact_frames", {}))
            anchor.matrix_basis = mount if mount is not None else axes.to_4x4() @ local
            anchor["workshop_mount_reference"] = json.dumps([list(row) for row in anchor.matrix_basis])
            helpers[key] = anchor
            retained.update((parent, anchor))
        switches.append((frame, key))
    objects = [item, *item.children_recursive]
    for obj in objects:
        if obj.name not in scene.objects: scene.collection.objects.link(obj)
    retained.update(objects)
    item.parent = None
    item.animation_data_clear()
    from mathutils import Matrix
    item.matrix_basis = Matrix.Identity(4)
    constraints = {}
    for key, anchor in helpers.items():
        constraint = item.constraints.new("COPY_TRANSFORMS")
        constraint.target = anchor
        constraints[key] = constraint
    for frame, active in switches:
        for key, constraint in constraints.items():
            constraint.influence = float(key == active)
            if len(switches) > 1:
                constraint.keyframe_insert("influence", frame=frame)
    if item.animation_data and item.animation_data.action:
        from bpy_extras.anim_utils import action_get_channelbag_for_slot
        curves = action_get_channelbag_for_slot(item.animation_data.action, item.animation_data.action_slot).fcurves
        for curve in curves:
            for point in curve.keyframe_points:
                point.interpolation = "CONSTANT"
    draw = next((o for o in item.children_recursive if o.name.lower().replace("_","").replace(".","").startswith("stringdraw") or o.get("workshop_weapon_role") == "String.Draw"), None)
    if draw is not None:
        from mathutils import Vector
        draw["workshop_draw_rest"] = list(draw.location)
        draw["workshop_clip_draw"] = True
        for seconds,x,y,z in metadata.get("draw_keys",[]):
            draw.location = Vector(draw["workshop_draw_rest"])+Vector((x,-z,y))
            draw.keyframe_insert("location",frame=first+seconds*60)
        if draw.animation_data and draw.animation_data.action:
            from bpy_extras.anim_utils import action_get_channelbag_for_slot
            curves = action_get_channelbag_for_slot(draw.animation_data.action, draw.animation_data.action_slot).fcurves
            for curve in curves:
                if curve.data_path == "location":
                    for point in curve.keyframe_points:
                        point.interpolation = "LINEAR"
    secondary = next((o for o in item.children_recursive if o.name.lower().replace("_","").replace(".","").startswith("gripsecondary") or o.get("workshop_weapon_role")=="Grip.Secondary"), None)
    if secondary is not None:
        secondary["workshop_clip_secondary"] = True
    item["workshop_clip_item"] = item_id
    for key in ("grip_bone", "holster_bone"):
        scene["workshop_" + key] = metadata.get(key, "")


def install_handoff(scene, rig):
    markers = [m for m in scene.timeline_markers if m.name in ('grip', 'release')]
    lead = scene.get('workshop_grip_bone', '')
    mounts = {o.get('workshop_mount_edit'): o for o in scene.objects if o.get('workshop_mount_edit')}
    if not markers or lead not in ('J_Bip_L_Hand', 'J_Bip_R_Hand') or not {'grip_bone', 'holster_bone'} <= mounts.keys():
        return
    scene['workshop_handoff_rig'] = rig
    for key in ('grip_bone', 'holster_bone'):
        scene['workshop_handoff_' + key] = mounts[key]
    for suffix in ('UpperArm', 'LowerArm', 'Hand'):
        bone = rig.pose.bones[lead[:-4] + suffix]
        if bone.constraints.get('Ember · передача предмета'):
            continue
        target = bpy.data.objects.new('Передача предмета · ' + bone.name, None)
        scene.collection.objects.link(target)
        target.parent = rig
        target.hide_set(True)
        target.empty_display_size = .01
        target.rotation_mode = 'QUATERNION'
        follow = bone.constraints.new('COPY_ROTATION')
        follow.name = 'Ember · передача предмета'
        follow.target = target
        follow.influence = 0
    if update_handoff not in bpy.app.handlers.frame_change_post:
        bpy.app.handlers.frame_change_post.append(update_handoff)
    update_handoff(scene)


def update_handoff(scene, _depsgraph=None):
    """Evaluate the leading arm from its FK keys, as the runtime does near contact."""
    rig = scene.get('workshop_handoff_rig')
    if not rig:
        return
    from math import sqrt
    from mathutils import Vector
    prefix = scene['workshop_grip_bone'][:-4]
    bones = [rig.pose.bones[prefix + suffix] for suffix in ('UpperArm', 'LowerArm', 'Hand')]
    follows = [b.constraints.get('Ember · передача предмета') for b in bones]
    if not all(follows):
        return
    phase = scene.frame_current + scene.frame_subframe
    distance = min((abs(phase - m.frame) for m in scene.timeline_markers if m.name in ('grip', 'release')), default=float('inf'))
    t = min(1., distance / (.18 * scene.render.fps / scene.render.fps_base))
    weight = 1 - t*t*(3-2*t)
    if scene.get('workshop_editing_pose') or scene.get('workshop_mount_draft'):
        weight = 0.
    if weight and scene.get('workshop_regrip_keys'):
        from regrip import keys
        at = (phase - scene.frame_start)*scene.render.fps_base/scene.render.fps
        space = next((row[1] for row in reversed(keys(scene)) if row[0] <= at+1.e-6), 'base')
        if space in ('free','other'):
            weight = 0.
    for follow in follows:
        if follow.influence != float(weight > 0):
            follow.influence = float(weight > 0)
    if not weight:
        return
    grip = scene['workshop_handoff_grip_bone']
    holster = scene['workshop_handoff_holster_bone']
    socket = rig.pose.bones[scene['workshop_holster_bone']]
    goal = socket.matrix @ holster.matrix_local @ grip.matrix_local.inverted()
    fk = []
    parent = bones[0].parent.matrix
    for bone in bones:
        parent = bone.bone.convert_local_to_pose(bone.matrix_basis, bone.bone.matrix_local,
            parent_matrix=parent, parent_matrix_local=bone.parent.bone.matrix_local)
        fk.append(parent)
    shoulder, elbow, wrist = [m.translation for m in fk]
    ray = wrist.lerp(goal.translation, weight) - shoulder
    axis = ray.normalized()
    upper, lower = (elbow-shoulder).length, (wrist-elbow).length
    if min(upper,lower,ray.length) < 1.e-5:
        for follow in follows: follow.influence = 0
        return
    length = max(abs(upper-lower)+1.e-5, min(upper+lower-1.e-5, ray.length))
    along = (upper*upper-lower*lower+length*length)/(2*length)
    bend = elbow-shoulder
    bend -= axis*bend.dot(axis)
    if bend.length < .001:
        bend = Vector((0,0,-1)) - axis*(-axis.z)
        if bend.length < .001: bend = axis.orthogonal()
    target = shoulder + axis*along + bend.normalized()*sqrt(max(0., upper*upper-along*along))
    swing = (elbow-shoulder).rotation_difference(target-shoulder)
    fore = (swing @ (wrist-elbow)).rotation_difference(shoulder+axis*length-target) @ swing
    for follow, rotation in zip(follows, (swing @ fk[0].to_quaternion(), fore @ fk[1].to_quaternion(),
                                          fk[2].to_quaternion().slerp(goal.to_quaternion(), weight))):
        follow.target.rotation_quaternion = rotation


def update_support(scene, _depsgraph=None):
    if _depsgraph is None:
        update_handoff(scene)
    if not scene.get("workshop_live_contact"):
        return
    rig = scene.get("workshop_contact_rig")
    mechanism = scene.get("workshop_contact_mechanism")
    if not rig or not mechanism:
        return
    mode = scene.get("workshop_support_contact","off")
    target = scene.get("workshop_regrip_target_"+mode) or scene.get("workshop_target_"+mode)
    phase = scene.frame_current + scene.frame_subframe
    events = sorted((m.frame,m.name) for m in scene.timeline_markers)
    held = bool(scene.get("workshop_starts_held"))
    weight = 1.0
    for frame,name in events:
        if name in ("grip","release") and frame<=phase:
            held = name=="grip"
        if name=="support_on":
            t = min(1,max(0,(phase-frame)/4.8+1))
            weight *= t*t*(3-2*t)
        if name=="support_off":
            t = min(1,max(0,(phase-frame)/4.8))
            weight *= 1-t*t*(3-2*t)
    weight = weight if target and held and not scene.get("workshop_editing_pose") else 0.0
    if scene.get("workshop_regrip_keys"):
        from regrip import keys,timeline
        space = next((row[1] for row in reversed(keys(scene)) if row[0]<=timeline(scene)+1.e-6), 'main')
        if space in ('other','free'): weight = 0.0
    ik = mechanism.pose.bones["Forearm"].constraints.get("Contact")
    if ik.target != target:
        ik.target = target
    hand = rig.pose.bones[scene["workshop_support_prefix"]+"Hand"].constraints.get("Ember · контакт")
    if hand:
        orientation = scene.get("workshop_regrip_orientation_"+mode) or scene.get("workshop_orientation_"+mode)
        if hand.target != orientation:
            hand.target = orientation
        hand.influence = weight if orientation else 0.0
    for name in ("UpperArm","LowerArm"):
        channel = rig.pose.bones[scene["workshop_support_prefix"]+name].constraints["Ember · контакт"]
        if abs(channel.influence-weight)>1.e-6:
            channel.influence = weight


def install_support(scene, rig):
    if not scene.get("workshop_clip_item_id"):
        return
    scene["workshop_editing_pose"] = False
    install_handoff(scene, rig)
    if scene.get("workshop_live_contact"):
        update_support(scene)
    else:
        from mathutils import Vector
        lead = scene.get("workshop_grip_bone","")
        if lead not in ("J_Bip_L_Hand","J_Bip_R_Hand"):
            return
        prefix = "J_Bip_R_" if lead=="J_Bip_L_Hand" else "J_Bip_L_"
        targets = {}
        for role in ("draw","secondary"):
            marker = next((obj for obj in scene.objects if obj.get("workshop_clip_"+role)),None)
            if marker is not None:
                targets[role] = next((c for c in marker.children if c.name.startswith("WorkshopWrist")),marker)
        if not targets:
            return
        # VRoid display tails can miss the actual wrist by a full forearm.
        # Build the IK chain through the real joint heads in this clip copy.
        bones = rig.data.bones
        upper, lower, hand = (bones[prefix+n] for n in ("UpperArm","LowerArm","Hand"))
        armature = bpy.data.armatures.new("IK второй руки")
        helper = bpy.data.objects.new("IK второй руки",armature)
        scene.collection.objects.link(helper)
        helper.matrix_world = rig.matrix_world.copy()
        helper.hide_render = True
        view = bpy.context.view_layer
        for obj in bpy.context.selected_objects:
            obj.select_set(False)
        view.objects.active = helper
        helper.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        edits = armature.edit_bones
        def oriented(name, bone, parent=None):
            edit = edits.new(name)
            edit.head, edit.tail = bone.head_local, bone.tail_local
            edit.align_roll(bone.matrix_local.to_3x3().col[2])
            edit.parent = parent
            edit.use_deform = False
            return edit
        base = oriented("Base",upper.parent)
        arm = edits.new("Arm")
        arm.head,arm.tail,arm.parent = upper.head_local,lower.head_local,base
        fore = edits.new("Forearm")
        fore.head,fore.tail,fore.parent = lower.head_local,hand.head_local,arm
        fore.use_connect = True
        oriented("Upper output",upper,arm)
        oriented("Lower output",lower,fore)
        bpy.ops.object.mode_set(mode="OBJECT")
        upper, lower, hand = (rig.data.bones[prefix+n] for n in ("UpperArm","LowerArm","Hand"))
        follow = helper.pose.bones["Base"].constraints.new("COPY_TRANSFORMS")
        follow.target,follow.subtarget = rig,upper.parent.name
        ik = helper.pose.bones["Forearm"].constraints.new("IK")
        ik.name,ik.target,ik.chain_count,ik.use_stretch = "Contact",next(iter(targets.values())),2,False
        pole = bpy.data.objects.new("Локоть · вторая рука",None)
        scene.collection.objects.link(pole)
        pole.parent,pole.parent_type,pole.parent_bone = rig,"BONE",upper.parent.name
        pole.empty_display_size = .035
        pole.show_in_front = True
        view.update()
        a,e,w = (rig.matrix_world @ rig.pose.bones[b.name].head for b in (upper,lower,hand))
        bend = e - a.lerp(w,.5)
        if bend.length < .025:
            bend = Vector((0,.1,-.15))
        matrix = pole.matrix_world.copy()
        matrix.translation = e+bend.normalized()*max(.12,(e-a).length)
        pole.matrix_world = matrix
        pole["workshop_start_location"] = list(pole.location)
        scene["workshop_elbow_target"] = pole
        ik.pole_target = pole
        for name, output in (("UpperArm","Upper output"),("LowerArm","Lower output")):
            constraint = rig.pose.bones[prefix+name].constraints.new("COPY_ROTATION")
            constraint.name, constraint.target, constraint.subtarget = "Ember · контакт",helper,output
            constraint.influence = 0
        if "workshop_support_rest" in scene:
            from math import pi
            from mathutils import Quaternion
            axes = Quaternion((1,0,0),pi/2)
            source = axes @ Quaternion(scene["workshop_support_rest"]) @ axes.inverted()
            rotation = source.inverted() @ (rig.matrix_world @ hand.matrix_local).to_quaternion()
            constraint = rig.pose.bones[prefix+"Hand"].constraints.new("COPY_ROTATION")
            constraint.name = "Ember · контакт"
            constraint.influence = 0
            for role,target in targets.items():
                orientation = bpy.data.objects.new("Поворот ладони · "+role,None)
                scene.collection.objects.link(orientation)
                orientation.parent = target
                orientation.empty_display_size = .01
                orientation.rotation_mode = 'QUATERNION'
                orientation.rotation_quaternion = rotation
                scene["workshop_orientation_"+role] = orientation
        helper.hide_set(True)
        scene["workshop_contact_rig"],scene["workshop_contact_mechanism"] = rig,helper
        scene["workshop_support_prefix"] = prefix
        for role,target in targets.items():
            scene["workshop_target_"+role] = target
        scene["workshop_live_contact"] = True
        view.objects.active = rig
        rig.select_set(True)
        update_support(scene)
        view.update()
    if update_support not in bpy.app.handlers.frame_change_pre:
        bpy.app.handlers.frame_change_pre.append(update_support)


class ActClip:
    def __init__(self, path, rig, write_clip):
        self.path = path
        self.rig = rig
        self.scene = bpy.context.scene
        self.write_clip = write_clip

    def open(self, seconds):
        scene = bpy.context.scene
        metadata = json.loads(Path(str(self.path) + ".json").read_text(encoding="utf-8"))
        retained = set()
        with transport_scene(self.path, retained) as (transport, source):
            action = source.animation_data.action
            first, last = (round(frame) for frame in action.frame_range)
            name = action.name
            frames = _sample(transport, source, self.rig, first, last)
            _attach_item(scene, transport, source, self.rig, metadata, first, last, retained)
        _apply(self.rig, frames, first, name)
        if metadata.get("pose_waypoints"):
            from pose_trajectory import WAYPOINTS
            keys = {bone: {kind: sorted({first + round(t * 60) for t in times if 0 <= t <= (last-first)/60 + .001})
                           for kind, times in groups.items()} for bone, groups in metadata["pose_waypoints"].items()}
            self.rig.animation_data.action[WAYPOINTS] = json.dumps(keys)
        if metadata.get("pose_curves"):
            from pose_curve_exchange import restore
            restore(self.rig, metadata["pose_curves"], first, last)
        scene.render.fps = 60
        scene.render.fps_base = 1
        scene.frame_start = first
        scene.frame_end = last
        scene.timeline_markers.clear()
        for name, time in metadata.get("markers", {}).items():
            scene.timeline_markers.new(name, frame=first + round(time * 60))
        if metadata.get("regrip_keys"):
            scene["workshop_regrip_keys"] = json.dumps(metadata["regrip_keys"])
        for obj in bpy.context.selected_objects:
            obj.select_set(False)
        self.rig.hide_viewport = False
        self.rig.hide_set(False)
        self.rig.select_set(True)
        bpy.context.view_layer.objects.active = self.rig
        scene.frame_set(min(last, max(first, first + round(seconds * 60))))

    def export(self, output):
        scene = bpy.context.scene
        if scene != self.scene or not self.rig.animation_data or not self.rig.animation_data.action:
            raise ValueError("Открой сцену ACT с выбранным клипом Ember.")
        if bpy.context.mode not in {'OBJECT', 'POSE'}:
            raise ValueError("Закончи редактирование меша или скелета перед возвратом клипа.")
        pose_mode = bpy.context.mode == 'POSE'
        if pose_mode:
            bpy.ops.object.mode_set(mode='OBJECT')
        active_frame = scene.frame_current
        first, last = scene.frame_start, scene.frame_end
        draw = next((o for o in scene.objects if o.get("workshop_clip_draw")), None)
        staged = output.with_name(output.stem + ".pending.glb")
        staged_shape = staged.with_suffix(".item.glb")
        try:
            with transport_scene(self.path) as (transport, target):
                bpy.context.window.scene = scene
                # Compare with the original imported bones before baking edited poses onto them.
                from item_shape_exchange import collect
                item_fit = collect(scene, self.rig, transport, target, self.path, staged)
                scene.frame_set(active_frame)
                # An explicitly placed elbow is an authored bend plane. Store that pose
                # on the original arm bones so the game solver keeps the same bend.
                pole = scene.get("workshop_elbow_target")
                edited_arm = {}
                if pole and scene.get("workshop_support_contact","off") != "off":
                    from mathutils import Vector
                    if pole.animation_data or (pole.location-Vector(pole["workshop_start_location"])).length>1.e-5:
                        names = [scene["workshop_support_prefix"]+n for n in ("UpperArm","LowerArm")]
                        samples = _sample(scene,self.rig,target,first,last)
                        edited_arm = {name:[pose[name][1] for pose in samples] for name in names}
                # Return FK channels. The receiving runtime applies the contact once from its item data.
                if scene.get("workshop_live_contact") or scene.get("workshop_handoff_rig"):
                    scene["workshop_editing_pose"] = True
                    update_support(scene)
                    bpy.context.view_layer.update()
                try:
                    frames = _sample(scene, self.rig, target, first, last)
                    for name,rotations in edited_arm.items():
                        for frame,rotation in zip(frames,rotations):
                            position,_,scale = frame[name]
                            frame[name] = position,rotation,scale
                finally:
                    if scene.get("workshop_live_contact") or scene.get("workshop_handoff_rig"):
                        scene["workshop_editing_pose"] = False
                        update_support(scene)
                name = self.rig.animation_data.action.name
                from pose_trajectory import action_points
                points = action_points(self.rig.animation_data.action)
                source_meta = json.loads(Path(str(self.path)+".json").read_text(encoding="utf-8"))
                if source_meta.get("action_bones") or source_meta.get("item_id"):
                    mask = set(source_meta.get("action_bones", ()))
                    _manual_waypoints(transport, target, frames, first, mask, points)
                _apply(target, frames, first, name)
                for track in list(target.animation_data.nla_tracks):
                    target.animation_data.nla_tracks.remove(track)
                staged_metadata = Path(str(staged) + ".json")
                try:
                    # The glTF exporter evaluates the window's active scene.
                    with export_selection(scene, transport, target):
                        result = self.write_clip(staged, rig_only=True)
                    if result == {'FINISHED'}:
                        data = json.loads(staged_metadata.read_text(encoding="utf-8"))
                        if bpy.data.filepath:
                            import hashlib
                            with open(bpy.data.filepath, 'rb') as working:
                                data["working_revision"] = hashlib.file_digest(working, 'sha256').hexdigest()
                        if scene.get("workshop_clip_item_id"):
                            data["item_id"] = scene["workshop_clip_item_id"]
                            data["support_contact"] = scene.get("workshop_support_contact","off")
                        if draw is not None:
                            from mathutils import Vector
                            rest = Vector(draw["workshop_draw_rest"])
                            keys = []
                            for frame in range(first,last+1):
                                scene.frame_set(frame)
                                x,y,z = draw.location-rest
                                keys.append([(frame-first)/60,x,z,-y])
                            data["draw_keys"] = keys if any(max(map(abs,k[1:]))>1.e-6 for k in keys) else []
                        data.update(item_fit)
                        from regrip import keys as regrip_keys
                        data["regrip_keys"] = regrip_keys(scene)
                        from pose_curve_exchange import pack
                        data["pose_curves"] = pack(self.rig.animation_data.action, first)
                        data["pose_waypoints"] = {bone: {kind: [(f-first)/60 for f in frames if first <= f <= last]
                                                        for kind, frames in groups.items()} for bone, groups in points.items()}
                        data["pose_channels"] = json.loads(self.rig.animation_data.action.get("workshop_edited_channels","{}"))
                        for name in edited_arm:
                            edits = data["pose_channels"].setdefault(name,[])
                            if "rotation" not in edits: edits.append("rotation")
                        staged_metadata.write_text(json.dumps(data), encoding="utf-8")
                        if item_fit.get("item_fit", {}).get("meshes"):
                            staged_shape.replace(output.with_suffix(".item.glb"))
                        staged_metadata.replace(Path(str(output) + ".json"))
                        staged.replace(output)
                    return result
                finally:
                    staged.unlink(missing_ok=True)
                    staged_metadata.unlink(missing_ok=True)
        finally:
            staged_shape.unlink(missing_ok=True)
            scene.frame_set(active_frame)
            if pose_mode:
                bpy.ops.object.mode_set(mode='POSE')
