"""Open Animation Workshop exchanges and publish their changes to Ember."""

import sys
import json
import runpy
from contextlib import contextmanager
from pathlib import Path

import bpy


def export_clip(filepath, *, rig_only=False):
    scene = bpy.context.scene
    adjusted_ranges = {}
    for obj in scene.objects:
        if obj.type != "ARMATURE" or not obj.animation_data:
            continue
        action = obj.animation_data.action
        if action is None or action in adjusted_ranges:
            continue
        start, end = action.frame_range
        # glTF truncates fractional end frames while the workshop displays the nearest frame.
        if round(end) > int(end):
            adjusted_ranges[action] = (action.frame_start, action.frame_end, action.use_frame_range)
            action.use_frame_range = True
            action.frame_range = (start, round(end))
    try:
        result = bpy.ops.export_scene.gltf(
            filepath=str(filepath),
            export_format="GLB",
            export_animation_mode="ACTIVE_ACTIONS",
            export_force_sampling=True,
            use_selection=rig_only,
            use_active_scene=rig_only,
            export_materials="NONE" if rig_only else "EXPORT",
            export_morph=not rig_only,
        )
    finally:
        for action, (start, end, use_range) in adjusted_ranges.items():
            action.frame_range = (start, end)
            action.use_frame_range = use_range
    data = {"format": "animation-workshop-clip", "version": 1,
            "markers": {marker.name: (marker.frame - scene.frame_start) / scene.render.fps for marker in scene.timeline_markers}}
    if "workshop_saved_grip" in scene:
        data["grip"] = json.loads(scene["workshop_saved_grip"])
    if "workshop_saved_holster" in scene:
        data["holster"] = json.loads(scene["workshop_saved_holster"])
    Path(str(filepath) + ".json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    return result


def open_copy(source, project=None, at=None):
    if project is not None and project.is_file():
        bpy.ops.wm.open_mainfile(filepath=str(project))
        return next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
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
        bpy.context.scene["workshop_grip_bone"] = data.get("grip_bone", "J_Bip_R_Hand")
        bpy.context.scene["workshop_holster_bone"] = data.get("holster_bone", "J_Bip_C_Chest")
        for name, seconds in data.get("markers", {}).items():
            bpy.context.scene.timeline_markers.new(name, frame=round(bpy.context.scene.frame_start + seconds * bpy.context.scene.render.fps))
    if at is not None:
        scene = bpy.context.scene
        scene.frame_set(max(scene.frame_start, min(scene.frame_end, scene.frame_start + round(at * scene.render.fps))))
    if project is not None:
        bpy.ops.wm.save_as_mainfile(filepath=str(project))
    return rig


def install_body_controls(path, rig):
    if not path.is_file():
        raise RuntimeError("Не найден модуль управления позой Body Follow: " + str(path))
    module = runpy.run_path(str(path))
    module["register"]()
    bpy.context.scene.workshop_body_rig = rig
    return module


def show_sidebar(category):
    if bpy.app.background:
        return

    def show():
        for window in bpy.context.window_manager.windows:
            for area in window.screen.areas:
                if area.type != "VIEW_3D":
                    continue
                area.spaces.active.show_region_ui = True
                region = next((item for item in area.regions if item.type == "UI"), None)
                if region is not None:
                    region.active_panel_category = category
                area.tag_redraw()
        return None

    bpy.app.timers.register(show, first_interval=0.5)


@contextmanager
def act_hair_for_export(context, rig, scripts):
    """Reuse the ACT strand exporter on the model export's selected hair meshes."""
    sys.path.insert(0, str(scripts))
    copies = []
    materials = {}
    try:
        from export_act_hair import bake_strands, export_material, profile

        descendants = set(rig.children_recursive)
        for obj in context.visible_objects:
            if obj.type != "MESH" or obj.hide_render or (obj.find_armature() != rig and obj not in descendants):
                continue
            slots = [(i, slot.material, profile(slot.material)) for i, slot in enumerate(obj.material_slots)
                     if slot.material is not None]
            slots = [(i, material, data) for i, material, data in slots if data is not None]
            if not slots:
                continue
            old = obj.data
            mesh = old.copy()
            copies.append((obj, old, mesh, obj.get("act_hair_surfaces"), slots))
            bake_strands(obj, mesh, rig)
            obj.data = mesh
            profiles = {}
            for i, material, data in slots:
                if material not in materials:
                    materials[material] = export_material(material)
                translated = materials[material]
                obj.material_slots[i].material = translated
                profiles[translated.name] = data
            obj["act_hair_surfaces"] = json.dumps(profiles)
        yield
    finally:
        for obj, old, mesh, metadata, slots in reversed(copies):
            obj.data = old
            for index, material, _ in slots:
                obj.material_slots[index].material = material
            if metadata is None:
                obj.pop("act_hair_surfaces", None)
            else:
                obj["act_hair_surfaces"] = metadata
            bpy.data.meshes.remove(mesh)
        for material in materials.values():
            bpy.data.materials.remove(material)
        sys.path.remove(str(scripts))


def capture_grip(kind="grip"):
    scene = bpy.context.scene
    rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    bone_key = "workshop_holster_bone" if kind == "holster" else "workshop_grip_bone"
    bone = bpy.context.active_pose_bone if bpy.context.active_object == rig and bpy.context.active_pose_bone else rig.pose.bones.get(scene.get(bone_key, "J_Bip_R_Hand"))
    item = next((obj for obj in scene.objects if obj.name.startswith("WorkshopItem")), None)
    if bone is None or item is None:
        raise RuntimeError("Выбери клип с предметом и сохранённым хватом")
    prefix = "Stow" if kind == "holster" else "Grip"
    primary = next((obj for obj in item.children_recursive if obj.name.startswith("Workshop" + prefix + "Primary")), None)
    if primary is None:
        primary = next((obj for obj in item.children_recursive if prefix in obj.name and "Primary" in obj.name), None)
    if primary is None and kind == "holster":
        legacy = [obj for obj in item.children_recursive if "Stow" in obj.name and "Back" in obj.name]
        if len(legacy) > 1:
            raise RuntimeError("Несколько Stow.Back: оставь одну точку Stow.Primary")
        primary = legacy[0] if legacy else None
    if primary is None:
        primary = next((obj for obj in item.children_recursive if "Grip" in obj.name and "Primary" in obj.name), item)
    data = {"bone": bone.name, "frame_axes": "blender_z_up", "rest": [list(row) for row in rig.matrix_world @ bone.bone.matrix_local],
            "frame": [list(row) for row in (rig.matrix_world @ bone.matrix).inverted() @ primary.matrix_world]}
    scene["workshop_saved_" + kind] = json.dumps(data)


def install_export_button(output, body_controls=None, *, export=export_clip, draw_model=None):
    class WorkshopExportClip(bpy.types.Operator):
        bl_idname = "export_scene.workshop_clip"
        bl_label = "Вернуть клип в Animation Workshop"

        def execute(self, _context):
            try:
                if body_controls and body_controls["commit"].__globals__["SESSION"] is not None:
                    body_controls["commit"](_context)
                # Legacy export includes the whole scene. ACT exports an isolated rig.
                if body_controls and draw_model is None:
                    for point in body_controls["controls"](_context.scene).values():
                        if point is not None:
                            bpy.data.objects.remove(point, do_unlink=True)
                result = export(output)
            except (OSError, RuntimeError, ValueError) as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}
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
        bl_label = "Ember" if draw_model is not None else "Animation Workshop"
        bl_space_type = "VIEW_3D"
        bl_region_type = "UI"
        bl_category = "ACT" if draw_model is not None else "Animation Workshop"
        bl_parent_id = "ACT_PT_character_create" if draw_model is not None else ""

        def draw(self, _context):
            if draw_model is not None:
                draw_model(self.layout)
                layout = self.layout
                if body_controls["commit"].__globals__["SESSION"] is None:
                    layout.operator("workshop_body.action", text="Начать правку кадра").operation = "BEGIN"
                else:
                    row = layout.row(align=True)
                    row.operator("workshop_body.action", text="Записать позу").operation = "COMMIT"
                    row.operator("workshop_body.action", text="Отменить правку").operation = "CANCEL"
            else:
                self.layout.label(text="Выбери кость ладони в Pose Mode")
                self.layout.operator(WorkshopSaveGrip.bl_idname)
                self.layout.operator(WorkshopSaveHolster.bl_idname)
            self.layout.operator(WorkshopExportClip.bl_idname)

    class WorkshopSaveHolster(bpy.types.Operator):
        bl_idname = "pose.workshop_save_holster"
        bl_label = "Запомнить крепление на выбранной кости"

        def execute(self, _context):
            try:
                capture_grip("holster")
                self.report({"INFO"}, "Крепление сохранено для возврата вместе с клипом")
                return {"FINISHED"}
            except RuntimeError as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}

    bpy.utils.register_class(WorkshopExportClip)
    bpy.utils.register_class(WorkshopSaveGrip)
    bpy.utils.register_class(WorkshopSaveHolster)
    bpy.utils.register_class(VIEW3D_PT_workshop_animation)


def open_act_source(source=None, *, reset=True):
    import addon_utils

    if source is not None:
        bpy.ops.wm.open_mainfile(filepath=str(source))
    elif reset:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    if not hasattr(bpy.types, "ACT_PT_character_create"):
        addon_utils.enable("anime_character_toolkit", default_set=False)
    if not hasattr(bpy.types, "ACT_PT_character_create"):
        raise RuntimeError("Установленный ACT не удалось подключить.")
    from anime_character_toolkit.character_workspace import _joint_body, _start_editor, editor_body
    if source is not None and editor_body(bpy.context) is not None:
        _start_editor()
    bpy.context.window_manager.act_sidebar_section = 'CHARACTER'
    return _joint_body(bpy.context)


def install_model_publish(source, output, *, standalone=True):
    from anime_character_toolkit.character_workspace import EDITOR_ROOT, _joint_body

    class WorkshopPublishModel(bpy.types.Operator):
        bl_idname = "export_scene.workshop_act_model"
        bl_label = "Обновить модель в Ember"

        def execute(self, context):
            body = _joint_body(context)
            if body is None or context.mode != "OBJECT":
                self.report({"ERROR"}, "Выбери тело ACT в режиме объекта.")
                return {"CANCELLED"}
            if source is not None and Path(bpy.data.filepath).resolve() != source.resolve():
                self.report({"ERROR"}, "Открыт другой исходник ACT.")
                return {"CANCELLED"}
            if bpy.ops.act.character_joint_correctives() != {"FINISHED"}:
                return {"CANCELLED"}
            staged = output.with_name(output.stem + ".pending.glb")
            try:
                with act_hair_for_export(context, body.find_armature(), EDITOR_ROOT / "scripts"):
                    result = bpy.ops.act.export_joint_glb(filepath=str(staged))
                if result != {"FINISHED"}:
                    return {"CANCELLED"}
                staged.replace(output)
            except (OSError, RuntimeError, ValueError) as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}
            self.report({"INFO"}, "В Ember нажми «Обновить модель из Blender». Ctrl+S сохраняет исходник ACT.")
            return {"FINISHED"}

    class VIEW3D_PT_workshop_act_model(bpy.types.Panel):
        bl_label = "Ember"
        bl_space_type = "VIEW_3D"
        bl_region_type = "UI"
        bl_category = "ACT"
        bl_parent_id = "ACT_PT_character_create"

        def draw(self, _context):
            self.layout.operator(WorkshopPublishModel.bl_idname)

    bpy.utils.register_class(WorkshopPublishModel)
    if standalone:
        bpy.utils.register_class(VIEW3D_PT_workshop_act_model)
    return lambda layout: layout.operator(WorkshopPublishModel.bl_idname)


def open_act_clip(source, _model_output, clip, output, controls, at):
    sys.path.insert(0, str(Path(__file__).parent))
    from act_clip import ActClip
    import character_library

    body = open_act_source(source)
    if body is None:
        raise RuntimeError("Не найдено редактируемое тело ACT.")
    rig = body.find_armature()
    exchange = ActClip(clip, rig, export_clip)
    exchange.open(at)
    character_library.CLIP_SESSION = True
    install_export_button(output, install_body_controls(controls, rig),
                          export=exchange.export,
                          draw_model=lambda layout: layout.label(text="Внешность редактируется в карточке персонажа."))
    show_sidebar("ACT")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    if args[0] == "act-model":
        source = Path(args[1])
        open_act_source(source)
        install_model_publish(source, Path(args[2]))
        show_sidebar("ACT")
    elif args[0] == "act-create":
        open_act_source()
        show_sidebar("ACT")
    elif args[0] in {"act-library-create", "act-library-open", "act-library-native"}:
        sys.path.insert(0, str(Path(__file__).parent))
        import character_library

        if args[0] == "act-library-open":
            character_library.open_character(args[1])
        elif args[0] == "act-library-native":
            character_library.open_native_actor(args[1])
        else:
            open_act_source(reset=False)
            character_library.register()
            if len(args) == 3:
                # The same operator can receive an already filled form.
                bpy.ops.act.ember_create_character(character_name=args[1], base=args[2])
            else:
                def show_create():
                    bpy.ops.act.ember_create_character('INVOKE_DEFAULT')
                    return None
                bpy.app.timers.register(show_create, first_interval=0.2)
        show_sidebar("ACT")
    elif args[0] == "act-clip":
        open_act_clip(*(Path(arg) for arg in args[1:6]), float(args[6]))
    elif args[0] == "live-clip":
        rig = open_copy(Path(args[1]), at=float(args[4]))
        controls = install_body_controls(Path(args[3]), rig) if args[3] else None
        install_export_button(Path(args[2]), controls)
        show_sidebar("Тело" if controls else "Animation Workshop")
    else:
        source, project, output = map(Path, args)
        open_copy(source, project)
        install_export_button(output)
