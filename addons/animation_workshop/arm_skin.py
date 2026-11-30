"""Distribute longitudinal arm rotation across the surface of a VRoid limb."""
import bpy

SEGMENTS = (("UpperArm", "LowerArm"), ("LowerArm", "Hand"))
TWIST_STEPS = 3
CAP_SWING = .45


def skin_bones(source, stable):
    yield stable
    for step in range(1, TWIST_STEPS):
        yield f"{stable}_{step}"
    if source.endswith("_UpperArm"):
        yield stable + "_Cap"


def distribute_surface(obj, rig, transform, source, tip, stable):
    """Subdivide the existing twist weights, retaining artist-painted joint blends."""
    groups = obj.vertex_groups
    start, end = groups.get(stable), groups.get(source)
    if start is None or end is None:
        return
    names = list(skin_bones(source, stable))[1:]
    if all(name in groups for name in names):
        return
    if obj.data.users > 1 or obj.data.library:
        obj.data = obj.data.copy()
    # Existing group names distinguish fresh weights from migrated weights.
    add_twist = f"{stable}_1" not in groups
    cap_name = stable + "_Cap"
    add_cap = source.endswith("_UpperArm") and cap_name not in groups
    for name in names:
        if name not in groups:
            groups.new(name=name)
    samples = [start, *(groups[f"{stable}_{i}"] for i in range(1, TWIST_STEPS)), end]
    pivot = rig.data.bones[source].head_local
    axis = rig.data.bones[tip].head_local - pivot
    for vertex in obj.data.vertices:
        weights = {g.group: g.weight for g in vertex.groups}
        base, distal = weights.get(start.index, 0.), weights.get(end.index, 0.)
        if base <= 0:
            continue
        index = [vertex.index]
        if add_twist and distal > 0:
            total = base + distal
            position = TWIST_STEPS * distal / total
            for i, group in enumerate(samples):
                weight = total * max(0., 1. - abs(position - i))
                if weight > 0:
                    group.add(index, weight, "REPLACE")
                elif group.index in weights:
                    group.remove(index)
            base = total * max(0., 1. - position)
        if add_cap and base > 0:
            along = (transform @ vertex.co - pivot).dot(axis) / axis.length_squared
            t = max(0., min(1., (.45 - along) / .55))
            weight = base * .9 * t * t * (3. - 2. * t)
            if weight > 0:
                groups[cap_name].add(index, weight, "REPLACE")
                start.add(index, base - weight, "REPLACE")


def install(rig):
    if bpy.context.mode != "OBJECT" or rig.library or rig.data.library:
        return
    layer = bpy.context.view_layer
    segments = []
    for side in ("L", "R"):
        prefix = f"J_Bip_{side}_"
        for start, end in SEGMENTS:
            source, tip = prefix + start, prefix + end
            if source in rig.data.bones and tip in rig.data.bones:
                segments.append((source, tip, f"EmberSkin_{side}_{start}"))
    if not segments:
        return
    missing = [(source, tip, stable, name) for source, tip, stable in segments
               for name in skin_bones(source, stable) if name not in rig.data.bones]
    if missing:
        active, selected = layer.objects.active, list(bpy.context.selected_objects)
        hidden, disabled, locked = rig.hide_get(), rig.hide_viewport, rig.hide_select
        try:
            rig.hide_viewport = False
            rig.hide_select = False
            rig.hide_set(False)
            for obj in selected:
                obj.select_set(False)
            layer.objects.active = rig
            rig.select_set(True)
            if rig.data.users > 1:
                rig.data = rig.data.copy()
            bpy.ops.object.mode_set(mode="EDIT")
            bones = rig.data.edit_bones
            for source, tip, stable, name in missing:
                base = bones[source]
                helper = bones.new(name)
                if name == stable or name.endswith("_Cap"):
                    helper.head, helper.tail = base.head, bones[tip].head
                    helper.align_roll(base.z_axis)
                    helper.parent = base.parent
                else:
                    helper.head, helper.tail, helper.roll = base.head, base.tail, base.roll
                    helper.parent = bones[stable]
        finally:
            if rig.mode == "EDIT":
                bpy.ops.object.mode_set(mode="OBJECT")
            rig.select_set(False)
            for obj in selected:
                obj.select_set(True)
            layer.objects.active = active
            rig.hide_set(hidden)
            rig.hide_select = locked
            rig.hide_viewport = disabled
    for source, tip, stable in segments:
        for name in skin_bones(source, stable):
            helper = rig.pose.bones[name]
            helper.bone.hide = True
            if name == stable or name.endswith("_Cap"):
                rule = helper.constraints.get("Ember · ось руки")
                if rule is None:
                    rule = helper.constraints.new("DAMPED_TRACK")
                    rule.name = "Ember · ось руки"
                rule.target, rule.subtarget, rule.track_axis = rig, tip, "TRACK_Y"
                rule.influence = 1. if name == stable else CAP_SWING
            else:
                rule = helper.constraints.get("Ember · доля поворота")
                if rule is None:
                    rule = helper.constraints.new("COPY_ROTATION")
                    rule.name = "Ember · доля поворота"
                rule.target, rule.subtarget = rig, source
                rule.owner_space = rule.target_space = "POSE"
                rule.influence = int(name.rsplit("_", 1)[1]) / TWIST_STEPS
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or obj.library or obj.find_armature() != rig:
            continue
        transform = rig.matrix_world.inverted_safe() @ obj.matrix_world
        for source, tip, name in segments:
            original = obj.vertex_groups.get(source)
            if original is None or name in obj.vertex_groups:
                continue
            group_id = original.index
            weights = [(vertex.index, assignment.weight) for vertex in obj.data.vertices
                       for assignment in vertex.groups if assignment.group == group_id and assignment.weight > 0]
            if not weights:
                continue
            if obj.data.users > 1 or obj.data.library:
                obj.data = obj.data.copy()
            stable = obj.vertex_groups.new(name=name)
            start = rig.data.bones[source].head_local
            axis = rig.data.bones[tip].head_local - start
            for index, weight in weights:
                point = transform @ obj.data.vertices[index].co
                t = max(0., min(1., (point - start).dot(axis) / axis.length_squared))
                distal = t * t * (3. - 2. * t)
                if distal < 1.:
                    stable.add([index], weight * (1. - distal), "REPLACE")
                    if distal > 0.:
                        original.add([index], weight * distal, "REPLACE")
                    else:
                        original.remove([index])
        for source, tip, stable in segments:
            distribute_surface(obj, rig, transform, source, tip, stable)
    layer.update()
