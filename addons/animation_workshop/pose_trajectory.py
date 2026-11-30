"""Pose waypoints for sampled Blender actions and two-bone item contact."""
import json
import math

import bpy

from bpy_extras.anim_utils import action_get_channelbag_for_slot
from mathutils import Matrix, Quaternion, Vector
from workshop_wrist import FLEXION, DEVIATION, TWIST, clamp_wrist, palm_frame, wrist_angles


MAX_ELBOW_BEND = math.radians(145)


def limit_upper_arm(bone, forearm, rotation, reference=None):
    """Authoring envelope in the neutral upper-arm frame, independent of model orientation."""
    return limit_swing_twist(bone,forearm,rotation,reference,145,95)


def limit_swing_twist(bone, child, rotation, reference, swing_degrees, twist_degrees):
    rest = bone.parent.matrix_local.to_quaternion().inverted() @ bone.matrix_local.to_quaternion()
    axis = bone.matrix_local.inverted() @ child.head_local
    along = Vector((0, 1, 0)).rotation_difference(axis.normalized())
    local = along.inverted() @ rest.inverted() @ rotation @ along
    swing, twist = local.to_swing_twist('Y')
    swing_angle = swing.angle
    if swing_angle > math.pi:
        swing.negate()
        swing_angle = swing.angle
    swing_limit, twist_limit = math.radians(swing_degrees), math.radians(twist_degrees)
    low, high = -twist_limit, twist_limit
    if reference is not None:
        # Legacy poses may start beyond the envelope. Allow them to return smoothly.
        old_swing, old_twist = (along.inverted() @ rest.inverted() @ reference @ along).to_swing_twist('Y')
        swing_limit = max(swing_limit, min(old_swing.angle, math.tau-old_swing.angle))
        low, high = min(low, old_twist), max(high, old_twist)
    if swing_angle <= swing_limit and low <= twist <= high:
        return rotation
    if swing_angle > swing_limit:
        swing = Quaternion(swing.axis, swing_limit)
    twist = max(low, min(high, twist))
    return rest @ along @ swing @ Quaternion((0,1,0), twist) @ along.inverted()


WAYPOINTS = "workshop_pose_waypoints"


NATIVE_CHANNELS = "workshop_curve_channels"


def _bag(action, rig=None):
    if not action or not action.slots:
        return None
    slot = rig.animation_data.action_slot if rig and rig.animation_data.action == action else action.slots[0]
    return action_get_channelbag_for_slot(action, slot)


def action_points(action, rig=None):
    points = json.loads(action.get(WAYPOINTS, "{}"))
    bag = _bag(action, rig)
    if bag:
        for path, (name, kind) in json.loads(action.get(NATIVE_CHANNELS, "{}")).items():
            points.setdefault(name, {})[kind] = sorted({round(k.co.x, 4) for c in bag.fcurves
                if c.data_path == path for k in c.keyframe_points if k.type != 'GENERATED'})
    return points


def move_waypoint(scene, rig, action, source, target, scope):
    """Retime keyed channels of one articulated chain and their inbetween samples."""
    if source == target or not scene.frame_start <= target <= scene.frame_end:
        raise ValueError("Выбери другой кадр в пределах клипа.")
    points = action_points(action, rig)
    bag = _bag(action, rig)
    selected = None
    if scope == 'TORSO':
        selected = {'J_Bip_C_' + part for part in ('Hips', 'Spine', 'Chest', 'UpperChest')}
    elif scope != 'ALL':
        root = rig.data.bones.get(scope)
        if not root:
            raise ValueError("В скелете нет выбранной части тела.")
        selected = {root.name, *(bone.name for bone in root.children_recursive)}
    managed = json.loads(action.get(NATIVE_CHANNELS, '{}'))
    markers = {m.frame for m in scene.timeline_markers if m.name in ('grip', 'release')}
    jobs = []
    for name, groups in points.items():
        if selected is not None and name not in selected:
            continue
        for kind, frames in groups.items():
            if source not in frames:
                continue
            bone = rig.pose.bones.get(name)
            if not bone or not bag:
                continue
            path = bone.path_from_id('scale' if kind == 'scale' else _property(bone, kind))
            curves = [c for c in bag.fcurves if c.data_path == path]
            if not curves:
                continue
            left = max((f for f in frames if f < source), default=None)
            right = min((f for f in frames if f > source), default=None)
            if (left is not None and target <= left) or (right is not None and target >= right):
                raise ValueError(f"На пути есть другая опора для {name}. Выбери свободный кадр между опорами.")
            jobs.append((name, kind, path, frames, curves, left, right))
    if not jobs:
        raise ValueError("На этом кадре у выбранной части тела нет записанной опоры.")
    edits = json.loads(action.get('workshop_edited_channels', '{}'))
    for name, kind, path, frames, curves, left, right in jobs:
        # Anchor the outer ends of the clip when they are distinct from both poses.
        lo = left if left is not None else min(scene.frame_start, source, target)
        hi = right if right is not None else max(scene.frame_end, source, target)
        def warp(x):
            if lo < x < source:
                return lo + (x-lo)*(target-lo)/(source-lo)
            if source < x < hi:
                return target + (x-source)*(hi-target)/(hi-source)
            return target if x == source else x
        for curve in curves:
            keys = curve.keyframe_points
            # A generated endpoint cannot share the destination with the authored key.
            if target in (lo, hi):
                for i in reversed(range(len(keys))):
                    x = keys[i].co.x
                    if min(source,target) <= x <= max(source,target) and x != source:
                        keys.remove(keys[i], fast=True)
                curve.update()
            for key in keys:
                x = key.co.x
                if path not in managed:
                    key.type = 'BREAKDOWN' if round(x,4) in frames else 'GENERATED'
                hl, hr = key.handle_left.copy(), key.handle_right.copy()
                key.co.x = warp(x)
                key.handle_left.x, key.handle_right.x = warp(hl.x), warp(hr.x)
                # The contact-copy command holds frame N-1 until N. When the
                # animator separates these poses, interpolate the newly opened span.
                opens_hold = ((x == source and target < source and right == source+1 and right in markers) or
                              (x == left and target > source and left == source-1 and source in markers))
                if opens_hold and key.interpolation == 'CONSTANT':
                    key.interpolation = 'BEZIER'
                    key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
            curve.update()
        managed[path] = [name, kind]
        points[name][kind] = sorted(target if f == source else f for f in frames)
        edits[name] = sorted(set(edits.get(name, ())) | {kind})
    action[NATIVE_CHANNELS] = json.dumps(managed)
    action[WAYPOINTS] = json.dumps(points)
    action['workshop_edited_channels'] = json.dumps(edits)
    return len(jobs)


def remove_waypoint(scene, rig, action, frame):
    """Remove one authored stop across its channels, leaving unrelated curves alone."""
    frame = round(frame, 4)
    points = action_points(action, rig)
    affected = [(name, kind) for name, kinds in points.items()
                for kind, frames in kinds.items() if frame in frames]
    if not affected:
        raise ValueError('На этом кадре нет опорной позы.')
    managed = json.loads(action.get(NATIVE_CHANNELS, '{}'))
    edits = json.loads(action.get('workshop_edited_channels', '{}'))
    bag = _bag(action, rig)
    original = bpy.data.actions.get(action.get('workshop_body_source', ''))
    original_slot = (original.slots.get(rig.animation_data.action_slot.identifier)
                     if original and original != action and rig.animation_data.action_slot else None)
    base = action_get_channelbag_for_slot(original, original_slot) if original_slot else None
    barriers = {scene.frame_start, scene.frame_end, *(m.frame for m in scene.timeline_markers)}
    for name, kind in affected:
        remaining = [f for f in points[name][kind] if f != frame]
        points[name][kind] = remaining
        path = next((p for p, channel in managed.items() if channel == [name, kind]), None)
        native = path is not None
        if not native:
            bone = rig.pose.bones.get(name)
            if bone is None:
                continue
            path = bone.path_from_id(_property(bone, kind))
        curves = [c for c in bag.fcurves if c.data_path == path] if bag else []
        if not remaining and base and curves:
            # The last author edit on this channel gives way to the exact original
            # keys, including baked motion and hand-edited handles.
            refs = [c for c in base.fcurves if c.data_path == path]
            if refs:
                for curve in curves:
                    bag.fcurves.remove(curve)
                for ref in refs:
                    restored = bag.fcurves.new_from_fcurve(ref)
                    if ref.group:
                        restored.group = bag.groups.get(ref.group.name) or bag.groups.new(ref.group.name)
                managed.pop(path, None)
                if kind in edits.get(name, []):
                    edits[name].remove(kind)
                continue
        stops = barriers | set(remaining)
        left = max((f for f in stops if f < frame), default=frame)
        right = min((f for f in stops if f > frame), default=frame)
        for curve in curves:
            keys = curve.keyframe_points
            ref = base.fcurves.find(path, index=curve.array_index) if base else None
            for i in reversed(range(len(keys))):
                x = round(keys[i].co.x, 4)
                if x == frame or (left < x < right and (not native or keys[i].type == 'GENERATED')):
                    keys.remove(keys[i], fast=True)
                elif not native:
                    keys[i].type = 'BREAKDOWN' if x in remaining else 'GENERATED'
            curve.update()
            if frame in barriers and ref:
                key = keys.insert(frame, ref.evaluate(frame))
                key.type = 'GENERATED'
                key.interpolation = 'BEZIER'
                key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
                curve.update()
        if curves:
            managed[path] = [name, kind]
    action[NATIVE_CHANNELS] = json.dumps(managed)
    action[WAYPOINTS] = json.dumps({name: {k:v for k,v in kinds.items() if v}
                                    for name,kinds in points.items() if any(kinds.values())})
    action['workshop_edited_channels'] = json.dumps({name:v for name,v in edits.items() if v})


def _legacy_points(rig, action):
    """Identify poses written by the previous one-frame tool on its preserved source action."""
    edited = json.loads(action.get("workshop_edited_channels", "{}"))
    original = bpy.data.actions.get(action.get("workshop_body_source", ""))
    if not original or not edited:
        return {}
    slot = rig.animation_data.action_slot
    other_slot = next((s for s in original.slots if s.identifier == slot.identifier), None)
    if not other_slot:
        return {}
    base = action_get_channelbag_for_slot(original, other_slot)
    work = action_get_channelbag_for_slot(action, slot)
    if not base or not work:
        return {}
    points = {}
    for name, kinds in edited.items():
        bone = rig.pose.bones.get(name)
        if not bone:
            continue
        for kind in kinds:
            prop = _property(bone, kind)
            path = bone.path_from_id(prop)
            curves = sorted((c for c in work.fcurves if c.data_path == path), key=lambda c:c.array_index)
            refs = [base.fcurves.find(path, index=c.array_index) for c in curves]
            if not curves or not all(refs):
                continue
            frames = {round(p.co.x) for c in curves for p in c.keyframe_points}
            changed = []
            for f in sorted(frames):
                a = Vector([c.evaluate(f) for c in curves])
                b = Vector([c.evaluate(f) for c in refs])
                if prop == "rotation_quaternion" and a.dot(b) < 0:
                    b.negate()
                if (a-b).length > .0001:
                    changed.append(f)
            if changed:
                points.setdefault(name, {})[kind] = changed
    return points


def _property(bone, kind):
    if kind == "position":
        return "location"
    return {"QUATERNION":"rotation_quaternion", "AXIS_ANGLE":"rotation_axis_angle"}.get(bone.rotation_mode, "rotation_euler")


def changed_channels(before, after, pelvis):
    channels = {}
    for name, matrix in after.items():
        a, b = before[name], matrix
        if min((a.to_quaternion() - b.to_quaternion()).magnitude,
                                          (a.to_quaternion() + b.to_quaternion()).magnitude) > .00005:
            channels.setdefault(name, set()).add("rotation")
        if name == pelvis and (a.translation - b.translation).length > 1.e-6:
            channels.setdefault(name, set()).add("position")
    return channels


def arm_channels(channels, hand):
    side = hand.split("_")[-2]
    for part in ("Shoulder", "UpperArm", "LowerArm", "Hand"):
        channels.setdefault(f"J_Bip_{side}_{part}", set()).add("rotation")


def _write(rig, name, kind, frame, value):
    bone = rig.pose.bones[name]
    if kind == "position":
        prop = "location"
    elif bone.rotation_mode == "QUATERNION":
        prop = "rotation_quaternion"
    elif bone.rotation_mode == "AXIS_ANGLE":
        prop = "rotation_axis_angle"
        axis, angle = value.to_axis_angle()
        value = (angle, *axis)
    else:
        prop = "rotation_euler"
        value = value.to_euler(bone.rotation_mode, bone.rotation_euler)
    setattr(bone, prop, value)
    bone.keyframe_insert(prop, frame=frame, group=name)


def record(scene, rig, action, frame, authored, channels, isolated):
    """Replace the sampled motion on each edited channel between its nearest waypoints."""
    migrating = WAYPOINTS not in action
    points = _legacy_points(rig, action) if migrating else action_points(action)
    barriers = {scene.frame_start, scene.frame_end, *(m.frame for m in scene.timeline_markers)}
    intervals = {}
    for name, kinds in channels.items():
        for kind in kinds:
            old = set(points.get(name, {}).get(kind, []))
            keys = old | {frame}
            if isolated:
                keys.update({max(scene.frame_start, frame-1), min(scene.frame_end, frame+1)})
            bounds = sorted(barriers | keys)
            native = json.loads(action.get(NATIVE_CHANNELS, "{}"))
            path = rig.pose.bones[name].path_from_id(_property(rig.pose.bones[name], kind))
            rebuild = keys if path not in native and not isolated else {frame}
            spans = [(lo, hi) for lo, hi in zip(bounds, bounds[1:]) if lo in rebuild or hi in rebuild]
            intervals[name, kind] = spans or [(frame, frame)]
            points.setdefault(name, {})[kind] = sorted(keys)

    poses = {frame: authored}
    edges = {f for spans in intervals.values() for span in spans for f in span}
    for edge in sorted(edges - {frame}):
        whole = math.floor(edge)
        scene.frame_set(whole, subframe=edge-whole)
        poses[edge] = {name: rig.pose.bones[name].matrix_basis.copy() for name in channels}

    managed = json.loads(action.get(NATIVE_CHANNELS, "{}"))
    for (name, kind), spans in intervals.items():
        bone = rig.pose.bones[name]
        prop = _property(bone, kind)
        path = bone.path_from_id(prop)
        bag = _bag(action, rig)
        curves = [c for c in bag.fcurves if c.data_path == path] if bag else []
        old_keys = points[name][kind]
        was_managed = path in managed
        if not was_managed:
            # Previous versions baked the interpolated samples. Preserve authored stops.
            for curve in curves:
                for key in curve.keyframe_points:
                    key.type = 'BREAKDOWN' if key.co.x in old_keys else 'GENERATED'
            managed[path] = [name, kind]
        for curve in curves:
            keys = curve.keyframe_points
            for i in reversed(range(len(keys))):
                x = keys[i].co.x
                if keys[i].type == 'GENERATED' and any(lo < x < hi for lo, hi in spans):
                    keys.remove(keys[i], fast=True)
            curve.update()
        previous = None
        for f in sorted({f for span in spans for f in span}):
            basis = poses[f][name]
            value = basis.translation if kind == 'position' else basis.to_quaternion()
            if kind == 'rotation':
                if previous is None and prop == 'rotation_quaternion' and len(curves) == 4:
                    reference = Quaternion([c.evaluate(f) for c in sorted(curves,key=lambda c:c.array_index)])
                    value.make_compatible(reference)
                elif previous is not None:
                    value.make_compatible(previous)
                previous = value
            present = {c.array_index:next((k.type for k in c.keyframe_points if abs(k.co.x-f)<.0001),None) for c in curves}
            _write(rig, name, kind, f, value)
            curves = [c for c in _bag(action, rig).fcurves if c.data_path == path]
            for c in curves:
                key = next(k for k in c.keyframe_points if abs(k.co.x-f)<.0001)
                if present.get(c.array_index) in (None, 'GENERATED') or not was_managed:
                    key.interpolation = 'BEZIER'
                    key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
                key.type = 'BREAKDOWN' if f in old_keys else 'GENERATED'
                c.update()
    action[NATIVE_CHANNELS] = json.dumps(managed)
    action[WAYPOINTS] = json.dumps(points)
    edits = json.loads(action.get("workshop_edited_channels", "{}"))
    for name, kinds in channels.items():
        edits[name] = sorted(set(edits.get(name, ())).union(kinds))
    action["workshop_edited_channels"] = json.dumps(edits)
    whole = math.floor(frame)
    scene.frame_set(whole, subframe=frame-whole)


def _plane(first, second):
    x = first.normalized()
    z = first.cross(second).normalized()
    return Matrix((x, z.cross(x), z)).transposed().to_quaternion()


def hold_grip_pose(scene, rig, hand, frame):
    """Hold the full animated rig through contact, preserving the incoming pose curves."""
    action = rig.animation_data.action
    bag = _bag(action, rig)
    start = frame - 1
    points = action_points(action, rig)
    managed = json.loads(action.get(NATIVE_CHANNELS, '{}'))
    edits = json.loads(action.get('workshop_edited_channels', '{}'))
    if not any(start in frames for kinds in points.values() for frames in kinds.values()):
        raise ValueError(f'Сначала запиши опорную позу на кадре {start}.')
    by_path = {}
    for curve in bag.fcurves:
        by_path.setdefault(curve.data_path, []).append(curve)
    channels = [(bone.name, kind, bone.path_from_id(prop))
                for bone in rig.pose.bones
                for kind, prop in (('position', 'location'), ('rotation', _property(bone, 'rotation')), ('scale', 'scale'))]
    barriers = {scene.frame_end, *(m.frame for m in scene.timeline_markers)}
    for name, kind, path in channels:
        curves = by_path.get(path)
        if not curves or all(abs(c.evaluate(start + dt) - c.evaluate(start)) < 1.e-7
                             for c in curves for dt in (.25, .5, .75, 1.)):
            continue
        saved = set(points.get(name, {}).get(kind, []))
        following = min((f for f in barriers | saved if f > frame), default=frame) if saved else frame
        for curve in curves:
            keys = curve.keyframe_points
            value = curve.evaluate(start)
            if path not in managed:
                for key in keys:
                    key.type = 'BREAKDOWN' if round(key.co.x,4) in saved else 'GENERATED'
            # Inserting into a sparse curve uses Blender's native Bezier subdivision.
            if not any(abs(k.co.x-start)<.0001 for k in keys):
                keys.insert(start, value)
                curve.update()
            incoming = [(k.co.x, k.handle_left.copy(), k.handle_right.copy()) for k in keys if k.co.x <= start]
            for i in reversed(range(len(keys))):
                x = keys[i].co.x
                if start < x < frame or (frame < x < following and keys[i].type == 'GENERATED'):
                    keys.remove(keys[i], fast=True)
            key = keys.insert(frame, value)
            key.type = 'BREAKDOWN'
            key.interpolation = 'BEZIER'
            key.handle_left_type = key.handle_right_type = 'AUTO_CLAMPED'
            prev = next(k for k in keys if abs(k.co.x-start)<.0001)
            prev.type = 'BREAKDOWN'
            prev.interpolation = 'CONSTANT'
            curve.update()
            # Auto handles respond to the new flat segment. Retain the approach
            # exactly, including its speed, by fixing only handles that changed.
            for key, (x, left, right) in zip(keys, incoming):
                if (key.handle_left-left).length > .000001:
                    key.handle_left_type = 'FREE'
                    key.handle_left = left
                if x < start and (key.handle_right-right).length > .000001:
                    key.handle_right_type = 'FREE'
                    key.handle_right = right
            curve.update()
        managed[path] = [name,kind]
        points.setdefault(name,{})[kind] = sorted(saved | {start,frame})
        edits[name] = sorted(set(edits.get(name,())) | {kind})
    action[NATIVE_CHANNELS] = json.dumps(managed)
    action[WAYPOINTS] = json.dumps(points)
    action['workshop_edited_channels'] = json.dumps(edits)


def fit_contact(context, rig, hand_name, target_world, elbow_world=None, *, keep_palm=True):
    if elbow_world is not None:
        return _fit_arm_contact(context, rig, hand_name, target_world, elbow_world, keep_palm=keep_palm)
    try:
        return _fit_arm_contact(context, rig, hand_name, target_world)
    except ValueError:
        pass
    # The holster is fixed. Let the collar retract/protract and roll before
    # declaring its grip unreachable. Try the smallest shoulder motion first.
    side = hand_name.split("_")[-2]
    clav = rig.pose.bones[f"J_Bip_{side}_Shoulder"]
    upper = rig.pose.bones[f"J_Bip_{side}_UpperArm"]
    base, origin = clav.matrix_basis.copy(), clav.matrix.copy()
    up = (rig.pose.bones["J_Bip_C_Neck"].head-rig.pose.bones["J_Bip_C_Hips"].head).normalized()
    collar = (upper.head-clav.head).normalized()
    parent = clav.parent.matrix.to_quaternion()
    initial = parent.inverted() @ origin.to_quaternion()
    sign = 1 if side == "L" else -1
    offsets = ((yaw,tilt) for yaw in (0,10,-10,20,-20,28) for tilt in (0,12,-12,24,-24) if yaw or tilt)
    accepted = False
    try:
        for yaw, tilt in sorted(offsets, key=lambda pair: pair[0]**2+pair[1]**2):
            turn = Quaternion(up,sign*math.radians(yaw)) @ Quaternion(collar,sign*math.radians(tilt))
            proposal = parent.inverted() @ turn @ origin.to_quaternion()
            bounded = limit_swing_twist(clav.bone,upper.bone,proposal,initial,35,28)
            clav.matrix = Matrix.LocRotScale(origin.translation,parent @ bounded,origin.to_scale())
            context.view_layer.update()
            try:
                _fit_arm_contact(context, rig, hand_name, target_world)
            except ValueError:
                continue
            accepted = True
            return
    finally:
        if not accepted:
            clav.matrix_basis = base
            context.view_layer.update()
    raise ValueError("Не удалось совместить хват в пределах движения ключицы, плеча и кисти. Подправь позу корпуса или угол крепления.")


def _fit_arm_contact(context, rig, hand_name, target_world, elbow_world=None, *, keep_palm=True):
    """Fit the palm to its rigid contact while keeping arm lengths and elbow bend."""
    target = rig.matrix_world.inverted() @ target_world
    side = hand_name.split("_")[-2]
    upper, lower, hand = [rig.pose.bones[f"J_Bip_{side}_{part}"] for part in ("UpperArm","LowerArm","Hand")]
    u, l, h = [b.matrix.copy() for b in (upper, lower, hand)]
    a, b, c = u.translation, l.translation, h.translation
    goal = target.translation
    first, second = (b-a).length, (c-b).length
    distance = (goal-a).length
    if not abs(first-second) + 1e-5 < distance < first+second - 1e-6:
        if elbow_world is not None:
            raise ValueError("Рука на пределе сгиба. Слегка сдвинь кисть, чтобы задать направление локтя.")
        raise ValueError("Рукоять вне досягаемости. Подвинь плечо или торс на кадре контакта.")
    if elbow_world is None and distance**2 < first**2 + second**2 + 2*first*second*math.cos(MAX_ELBOW_BEND):
        raise ValueError("Для этого хвата локтю не хватает сгиба. Подвинь плечо или крепление.")
    axis = (goal-a).normalized()
    along = (first*first - second*second + distance*distance) / (2*distance)
    radius = math.sqrt(max(0.0, first*first - along*along))
    center = a + axis*along
    preferred = rig.matrix_world.inverted() @ elbow_world if elbow_world is not None else b
    pole = (preferred-center) - axis*(preferred-center).dot(axis)
    if pole.length < .00001:
        pole = (b-center) if elbow_world is not None else axis.orthogonal()
        if pole.length < .00001: pole = axis.orthogonal()
    pole.normalize()
    cross = axis.cross(pole)
    old_first, old_second = b-a, c-b
    if old_first.cross(old_second).length < 1.e-7:
        old_second = old_second + (l.to_quaternion() @ Vector((1,0,0))) * .0001
    previous_plane = _plane(old_first, old_second)
    wrist_turn = target.to_quaternion() @ h.to_quaternion().inverted()
    best = None
    opposite = "L" if side == "R" else "R"
    outward = (a - rig.pose.bones[f"J_Bip_{opposite}_UpperArm"].head).normalized()
    up = (rig.pose.bones["J_Bip_C_Chest"].head - rig.pose.bones["J_Bip_C_Hips"].head).normalized()
    palm = palm_frame(rig.data.bones, hand.bone).to_quaternion()
    wrist_rest = lower.bone.matrix_local.to_quaternion().inverted() @ hand.bone.matrix_local.to_quaternion()
    upper_parent = upper.parent.matrix.to_quaternion()
    clav = upper.parent
    collars = [upper_parent]
    forearm_rest = upper.bone.matrix_local.to_quaternion().inverted() @ lower.bone.matrix_local.to_quaternion()
    along_forearm = (lower.bone.matrix_local.inverted() @ hand.bone.head_local).normalized()
    forearm_frame = Vector((0,1,0)).rotation_difference(along_forearm)
    wrist_bounds = [(-v,v) for v in (FLEXION,DEVIATION,TWIST)]
    original_upper = None
    roll_min, roll_max = -math.radians(80), math.radians(80)
    if elbow_world is not None:
        original_upper = upper_parent.inverted() @ u.to_quaternion()
        # Axial collar roll shares the swivel without translating the shoulder joint.
        collar_axis = (a-clav.head).normalized()
        parent = clav.parent.matrix.to_quaternion()
        current = parent.inverted() @ upper_parent
        for degrees in range(4,57,4):
            for sign in (1,-1):
                q = Quaternion(collar_axis,math.radians(sign*degrees)) @ upper_parent
                candidate = parent.inverted() @ q
                allowed = limit_swing_twist(clav.bone, upper.bone, candidate, current, 35, 28)
                if abs(allowed.dot(candidate)) > .9999999: collars.append(q)
        initial = wrist_rest.inverted() @ l.to_quaternion().inverted() @ h.to_quaternion()
        existing_angles = wrist_angles((palm.inverted() @ initial @ palm).to_matrix())
        wrist_bounds = [(min(lo,v),max(hi,v)) for (lo,hi),v in zip(wrist_bounds,existing_angles)]
        _, roll = (forearm_frame.inverted() @ forearm_rest.inverted() @ u.to_quaternion().inverted()
                   @ l.to_quaternion() @ forearm_frame).to_swing_twist('Y')
        roll_min, roll_max = min(roll_min,roll), max(roll_max,roll)
    for step in range(72):
        if elbow_world is not None:
            # Search either side of the requested pole in order of angular distance.
            step = ((step+1)//2) * (1 if step % 2 else -1)
        t = math.tau*step/72
        elbow = center + (pole*math.cos(t) + cross*math.sin(t))*radius
        first_dir, second_dir = elbow-a, goal-elbow
        swing = _plane(first_dir, second_dir) @ previous_plane.inverted()
        bend = (swing @ old_second).rotation_difference(second_dir) @ swing
        upper_pose = swing @ u.to_quaternion()
        for collar in collars:
            upper_local = collar.inverted() @ upper_pose
            bounded = limit_upper_arm(upper.bone, lower.bone, upper_local, original_upper)
            if abs(bounded.dot(upper_local)) >= .99999: break
        else:
            continue
        shoulder_angle = 2*math.acos(min(1, abs(swing.w)))
        inward = max(0., -(elbow-a).dot(outward)/first)
        raised = max(0., ((elbow-a).dot(up)-max(0.,(goal-a).dot(up)))/first)
        upper_pose = swing @ u.to_quaternion()
        # Pronation rotates the forearm about elbow-to-palm without moving either
        # joint. Find a bounded share of the grip rotation for forearm and wrist.
        relative = forearm_rest.inverted() @ upper_pose.inverted() @ bend @ l.to_quaternion()
        _, initial_roll = (forearm_frame.inverted() @ relative @ forearm_frame).to_swing_twist('Y')
        for degrees in (None, *range(-80,81,10)):
            roll = 0 if degrees is None else math.radians(degrees)-initial_roll
            if degrees is None and not roll_min-.0001 <= initial_roll <= roll_max+.0001: continue
            adjusted = Quaternion(second_dir.normalized(),roll) @ bend
            wrist = wrist_rest.inverted() @ (adjusted @ l.to_quaternion()).inverted() @ target.to_quaternion()
            local_wrist = (palm.inverted() @ wrist @ palm).to_matrix()
            angles = wrist_angles(local_wrist)
            orientation = target.to_quaternion()
            miss = 0.
            if any(v<lo-.0001 or v>hi+.0001 for v,(lo,hi) in zip(angles,wrist_bounds)):
                if keep_palm: continue
                allowed = clamp_wrist(local_wrist).to_quaternion()
                orientation = adjusted @ l.to_quaternion() @ wrist_rest @ palm @ allowed @ palm.inverted()
                miss = 2*math.acos(min(1.,abs(orientation.dot(target.to_quaternion()))))
            wrist_angle = 2*math.acos(min(1, abs(adjusted.dot(wrist_turn))))
            cost = wrist_angle*wrist_angle + .55*shoulder_angle**2 + 20*(inward**2+raised**2) + roll**2
            if elbow_world is not None:
                cost = (abs(step), miss, abs(roll))
            if best is None or cost < best[0]:
                best = cost, swing, adjusted, collar, orientation
            if elbow_world is not None and step == 0 and degrees is None and miss == 0.: break
        if elbow_world is not None and best and (step == 0 or step < 0): break
    if best is None:
        raise ValueError("Хват выходит за предел поворота плеча или кисти. Измени угол рукояти или позу корпуса.")
    _, swing, bend, collar, orientation = best
    rotations = [(upper,swing @ u.to_quaternion()), (lower,bend @ l.to_quaternion()), (hand,orientation)]
    if abs(collar.dot(upper_parent)) < .9999999: rotations.insert(0,(clav,collar))
    before = [(bone,bone.matrix_basis.copy()) for bone,_ in rotations]
    for bone, rotation in rotations:
        matrix = bone.matrix.copy()
        bone.matrix = Matrix.LocRotScale(matrix.translation, rotation, matrix.to_scale())
        context.view_layer.update()
    actual = rig.matrix_world @ hand.matrix
    distance = (actual.translation - target_world.translation).length
    angle = 2 * math.acos(min(1, abs(hand.matrix.to_quaternion().dot(orientation))))
    if distance > .0005 or angle > math.radians(.25):
        for bone, basis in before:
            bone.matrix_basis = basis
        context.view_layer.update()
        raise ValueError(f"Кисть не достигла цели: {distance*1000:.1f} мм, {math.degrees(angle):.1f}°. Подправь торс или крепление.")

