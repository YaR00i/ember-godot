"""Put an Ember clip on the editable ACT skeleton and return it on its original bind pose."""

import json
from contextlib import contextmanager
from pathlib import Path

import bpy


@contextmanager
def transport_scene(path):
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
        bpy.data.batch_remove(ids=set(bpy.data.user_map()) - existing)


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
            position, orientation, scale = bone.matrix_basis.decompose()
            pose[name] = axes @ position, rotation @ orientation @ rotation.inverted(), scale
        frames.append(pose)
    return frames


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


class ActClip:
    def __init__(self, path, rig, write_clip):
        self.path = path
        self.rig = rig
        self.scene = bpy.context.scene
        self.write_clip = write_clip

    def open(self, seconds):
        scene = bpy.context.scene
        metadata = json.loads(Path(str(self.path) + ".json").read_text(encoding="utf-8"))
        with transport_scene(self.path) as (transport, source):
            action = source.animation_data.action
            first, last = (round(frame) for frame in action.frame_range)
            name = action.name
            frames = _sample(transport, source, self.rig, first, last)
        _apply(self.rig, frames, first, name)
        scene.render.fps = 60
        scene.render.fps_base = 1
        scene.frame_start = first
        scene.frame_end = last
        scene.timeline_markers.clear()
        for name, time in metadata.get("markers", {}).items():
            scene.timeline_markers.new(name, frame=first + round(time * 60))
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
        try:
            with transport_scene(self.path) as (transport, target):
                bpy.context.window.scene = scene
                frames = _sample(scene, self.rig, target, first, last)
                name = self.rig.animation_data.action.name
                _apply(target, frames, first, name)
                for track in list(target.animation_data.nla_tracks):
                    target.animation_data.nla_tracks.remove(track)
                staged = output.with_name("return.pending.glb")
                staged_metadata = Path(str(staged) + ".json")
                try:
                    # The glTF exporter evaluates the window's active scene.
                    with export_selection(scene, transport, target):
                        result = self.write_clip(staged, rig_only=True)
                    if result == {'FINISHED'}:
                        staged_metadata.replace(Path(str(output) + ".json"))
                        staged.replace(output)
                    return result
                finally:
                    staged.unlink(missing_ok=True)
                    staged_metadata.unlink(missing_ok=True)
        finally:
            scene.frame_set(active_frame)
            if pose_mode:
                bpy.ops.object.mode_set(mode='POSE')
