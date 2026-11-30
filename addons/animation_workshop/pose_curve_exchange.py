"""Keep Blender's editable handles beside the sampled game animation."""
import json
import math

import bpy
from mathutils import Quaternion

from pose_trajectory import _bag, NATIVE_CHANNELS


def pack(action, first):
    channels = json.loads(action.get(NATIVE_CHANNELS, "{}"))
    bag = _bag(action)
    curves = []
    if bag:
        for c in bag.fcurves:
            if c.data_path not in channels or c.modifiers:
                continue
            keys = [[k.co.x-first, k.co.y, k.handle_left.x-first, k.handle_left.y,
                     k.handle_right.x-first, k.handle_right.y, k.interpolation, k.handle_left_type,
                     k.handle_right_type, k.type, k.easing, k.amplitude, k.back, k.period]
                    for k in c.keyframe_points]
            curves.append([c.data_path, c.array_index, c.extrapolation, keys])
    return {"channels":channels, "curves":curves} if curves else {}


def restore(rig, payload, first, last):
    if not payload or not payload.get("curves"):
        return
    original = rig.animation_data.action
    source = _bag(original, rig)
    candidate = original.copy()
    bag = _bag(candidate)
    channels = payload["channels"]
    accepted = {}
    try:
        for path, (bone_name, kind) in channels.items():
            saved = [entry for entry in payload["curves"] if entry[0] == path]
            old = sorted((c for c in source.fcurves if c.data_path == path), key=lambda c:c.array_index)
            if not old or {c.array_index for c in old} != {e[1] for e in saved}:
                continue
            for _, index, extrapolation, keys in saved:
                c = bag.fcurves.find(path, index=int(index))
                c.keyframe_points.clear()
                c.keyframe_points.add(len(keys))
                c.keyframe_points.foreach_set("co", [v for row in keys for v in (row[0]+first,row[1])])
                c.update()
                c.extrapolation = extrapolation
                for k, row in zip(c.keyframe_points, keys):
                    x,y,lx,ly,rx,ry,interp,lt,rt,tag,ease,amp,back,period = row
                    k.interpolation, k.type, k.easing = interp, tag, ease
                    k.amplitude, k.back, k.period = amp, back, period
                    k.handle_left_type, k.handle_right_type = lt, rt
                    k.handle_left, k.handle_right = (lx+first,ly), (rx+first,ry)
                c.update()
            new = [bag.fcurves.find(path, index=c.array_index) for c in old]
            # A later edit in Godot or a different bind pose owns the new motion.
            compatible = True
            for frame in range(first,last+1):
                a = [c.evaluate(frame) for c in old]
                b = [c.evaluate(frame) for c in new]
                if path.endswith("rotation_quaternion"):
                    error = 2*math.acos(min(1,abs(Quaternion(a).normalized().dot(Quaternion(b).normalized()))))
                    compatible = error < .002
                else:
                    compatible = max(abs(x-y) for x,y in zip(a,b)) < .0002
                if not compatible:
                    break
            if compatible:
                accepted[path] = [bone_name, kind]
            else:
                # The fallback must retain the freshly imported samples on this channel.
                for c, baseline in zip(new,old):
                    c.keyframe_points.clear()
                    c.keyframe_points.add(len(baseline.keyframe_points))
                    c.keyframe_points.foreach_set("co", [v for ref in baseline.keyframe_points for v in ref.co])
                    c.update()
                    for k, ref in zip(c.keyframe_points,baseline.keyframe_points):
                        k.interpolation = ref.interpolation
                        k.handle_left_type, k.handle_right_type = ref.handle_left_type, ref.handle_right_type
                        k.handle_left, k.handle_right = ref.handle_left.copy(), ref.handle_right.copy()
                    c.update()
        if accepted:
            candidate[NATIVE_CHANNELS] = json.dumps(accepted)
            slot = rig.animation_data.action_slot_handle
            name = original.name
            rig.animation_data.action = candidate
            rig.animation_data.action_slot_handle = slot
            if original.users == 0:
                bpy.data.actions.remove(original)
            candidate.name = name
    finally:
        if rig.animation_data.action != candidate:
            bpy.data.actions.remove(candidate)

