"""Open one Animation Workshop work copy and expose its return export in Blender."""

import sys
import json
from pathlib import Path

import bpy


def export_clip(filepath):
    result = bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        export_animation_mode="ACTIVE_ACTIONS",
        export_force_sampling=True,
    )
    scene = bpy.context.scene
    data = {"format": "animation-workshop-clip", "version": 1,
            "markers": {marker.name: (marker.frame - scene.frame_start) / scene.render.fps for marker in scene.timeline_markers}}
    if "workshop_saved_grip" in scene:
        data["grip"] = json.loads(scene["workshop_saved_grip"])
    Path(str(filepath) + ".json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    return result


def open_copy(source, project):
    if project.is_file():
        bpy.ops.wm.open_mainfile(filepath=str(project))
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60
    bpy.ops.import_scene.gltf(filepath=str(source))
    armatures = [obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE"]
    if len(armatures) != 1:
        raise RuntimeError("Expected one character armature")
    rig = armatures[0]
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    if rig.animation_data and rig.animation_data.action:
        start, end = rig.animation_data.action.frame_range
        bpy.context.scene.frame_start = int(start)
        bpy.context.scene.frame_end = max(int(start) + 1, round(end))
        bpy.context.scene.frame_set(int(start))
    sidecar = Path(str(source) + ".json")
    if sidecar.is_file():
        data = json.loads(sidecar.read_text(encoding="utf-8"))
        for name, seconds in data.get("markers", {}).items():
            bpy.context.scene.timeline_markers.new(name, frame=round(bpy.context.scene.frame_start + seconds * bpy.context.scene.render.fps))
    bpy.ops.wm.save_as_mainfile(filepath=str(project))


def capture_grip():
    scene = bpy.context.scene
    rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    bone = bpy.context.active_pose_bone if bpy.context.active_object == rig and bpy.context.active_pose_bone else rig.pose.bones.get(scene.get("workshop_grip_bone", "J_Bip_R_Hand"))
    item = next((obj for obj in scene.objects if obj.name.startswith("WorkshopItem")), None)
    if bone is None or item is None:
        raise RuntimeError("Выбери клип с предметом и сохранённым хватом")
    primary = next((obj for obj in item.children_recursive if "Grip" in obj.name and "Primary" in obj.name), item)
    data = {"bone": bone.name, "rest": [list(row) for row in rig.matrix_world @ bone.bone.matrix_local],
            "frame": [list(row) for row in (rig.matrix_world @ bone.matrix).inverted() @ primary.matrix_world]}
    scene["workshop_saved_grip"] = json.dumps(data)


def install_export_button(output):
    class WorkshopExportClip(bpy.types.Operator):
        bl_idname = "export_scene.workshop_clip"
        bl_label = "Вернуть клип в Animation Workshop"

        def execute(self, _context):
            result = export_clip(output)
            if "FINISHED" in result:
                self.report({"INFO"}, "Клип готов. В Godot нажми «Вернуть из Blender».")
            return result

    class WorkshopSaveGrip(bpy.types.Operator):
        bl_idname = "pose.workshop_save_grip"
        bl_label = "Запомнить хват предмета в этой позе"
        def execute(self, _context):
            try:
                capture_grip()
                self.report({"INFO"}, "Хват сохранён для возврата вместе с клипом")
                return {"FINISHED"}
            except RuntimeError as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}

    class VIEW3D_PT_workshop_animation(bpy.types.Panel):
        bl_label = "Animation Workshop"
        bl_space_type = "VIEW_3D"
        bl_region_type = "UI"
        bl_category = "Animation Workshop"

        def draw(self, _context):
            self.layout.label(text="Выбери кость ладони в Pose Mode")
            self.layout.operator(WorkshopSaveGrip.bl_idname)
            self.layout.operator(WorkshopExportClip.bl_idname)

    bpy.utils.register_class(WorkshopExportClip)
    bpy.utils.register_class(WorkshopSaveGrip)
    bpy.utils.register_class(VIEW3D_PT_workshop_animation)


if __name__ == "__main__":
    source, project, output = map(Path, sys.argv[sys.argv.index("--") + 1:])
    open_copy(source, project)
    install_export_button(output)
