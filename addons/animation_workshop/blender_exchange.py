"""Open Animation Workshop exchanges and publish their changes to Ember."""

import sys
import math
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
        return bpy.context.scene.get("workshop_contact_rig") or next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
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


if __name__ == "__main__":
    sys.modules.setdefault("blender_exchange", sys.modules[__name__])

_pose_module = None

def draw_pose_actions(layout):
    space = bpy.context.space_data
    if space and space.type == 'VIEW_3D':
        layout.prop(space.overlay, "show_bones", text="Показать кости скелета")
    session = _pose_module and _pose_module["begin"].__globals__["SESSION"]
    scene = bpy.context.scene
    layout.prop(scene, "workshop_body_single_frame", text="Только один кадр")
    rig = scene.workshop_body_rig
    action = rig.animation_data.action if rig and rig.animation_data else None
    if _pose_module:
        _pose_module["draw_pose_frames"](layout, scene)
    if not session:
        layout.operator("workshop_body.action", text="Марионетка · править позу", icon="POSE_HLT").operation = "BEGIN"
        if action and action.get("workshop_pose_waypoints"):
            layout.operator("workshop_body.action", text="Кривые опорных поз", icon='GRAPH').operation = "CURVES"
        if scene.get("workshop_clip_item_id"):
            from regrip import draw as draw_regrip
            draw_regrip(layout,scene)
            for marker, title in (("grip", "Кисть к рукояти"), ("release", "Кисть к креплению")):
                event = scene.timeline_markers.get(marker)
                if event:
                    layout.operator("workshop_body.action", text=f"{title} · кадр {event.frame}").operation = marker
                    if marker == 'grip' and event.frame > scene.frame_start:
                        label = f"Подхватить из позы {event.frame-1} → {event.frame}"
                        layout.operator("workshop_body.action", text=label, icon='CON_CHILDOF').operation = 'HOLD_GRIP'
    else:
        _pose_module["draw_pose_pins"](layout)
        row = layout.row(align=True)
        layout.label(text="G · сдвинуть локоть, R Z · повернуть предплечье вбок")
        label = "Записать кадр" if scene.workshop_body_single_frame else "Записать опорную позу"
        row.operator("workshop_body.action", text=label).operation = "COMMIT"
        row.operator("workshop_body.action", text="Отменить").operation = "CANCEL"
    if scene.workshop_body_status:
        layout.label(text=scene.workshop_body_status)


def install_clavicle_limits(rig):
    degrees = json.loads(Path(__file__).with_name("humanoid_limits.json").read_text())["clavicle_drop_degrees"]
    drop = math.radians(degrees)
    for side in ("L", "R"):
        bone = rig.pose.bones.get(f"J_Bip_{side}_Shoulder")
        if bone is None:
            continue
        name = "Ключица · нижний предел"
        limit = bone.constraints.get(name)
        if limit is None:
            limit = bone.constraints.new("LIMIT_ROTATION")
            limit.name = name
        limit.owner_space = "LOCAL"
        limit.euler_order = "XYZ"
        limit.use_limit_z = True
        limit.min_z, limit.max_z = (-drop, math.pi) if side == "L" else (-math.pi, drop)


def install_body_controls(path, rig):
    global _pose_module
    if not path.is_file():
        raise RuntimeError("Не найден модуль управления позой Body Follow: " + str(path))
    sys.path.insert(0, str(path.parent))
    try:
        from arm_skin import install as install_arm_skin
        from character_library import apply_body_contour
        install_arm_skin(rig)
        apply_body_contour(bpy.context.scene, rig)
        if _pose_module is None or not hasattr(bpy.types.Scene, 'workshop_body_rig'):
            _pose_module = runpy.run_path(str(path))
            _pose_module["register"]()
        module = _pose_module
        module["begin"].__globals__["SESSION"] = None
    finally:
        sys.path.pop(0)
    install_clavicle_limits(rig)
    bpy.context.scene.workshop_body_rig = rig
    return module


_detail_sessions = {}


def _apply_detail(scene, _context=None):
    session = _detail_sessions.get(scene.as_pointer())
    if session is None:
        return
    level, enabled = session["original"]
    mode = scene.workshop_playback_detail
    if mode != 'FULL' and session["reasons"]:
        level = min(int(mode), level) if enabled else int(mode)
        enabled = True
    scene.render.simplify_subdivision, scene.render.use_simplify = level, enabled


def clip_detail(scene, reason, active):
    if not scene.get("ember_clip_preview"):
        return
    key = scene.as_pointer()
    if active and key not in _detail_sessions:
        _detail_sessions[key] = {"original": (scene.render.simplify_subdivision, scene.render.use_simplify),
                                 "reasons": set()}
    session = _detail_sessions.get(key)
    if session is None:
        return
    if active:
        session["reasons"].add(reason)
    else:
        session["reasons"].discard(reason)
    _apply_detail(scene)
    if not session["reasons"]:
        del _detail_sessions[key]


def _start_clip_playback(scene, *_args):
    clip_detail(scene, 'play', True)


def _restore_clip_detail(scene, *_args):
    clip_detail(scene, 'play', False)


def _before_save_clip(_unused):
    scene = bpy.context.scene
    session = _detail_sessions.get(scene.as_pointer())
    if session:
        scene.render.simplify_subdivision, scene.render.use_simplify = session["original"]


def _after_save_clip(_unused):
    _apply_detail(bpy.context.scene)


def hide_clip_garment_helpers(scene):
    # Fitting proxies must still evaluate as inputs to the garment's Geometry Nodes.
    # hide_set affects viewport drawing only. A real garment stores an Object in
    # the same property where its private proxy carries a boolean marker.
    overlay = bpy.data.collections.get("Контрастная сетка · просмотр")
    for obj in scene.objects:
        proxy = obj.get("act_vroid_fit_proxy")
        if (proxy is True and obj.hide_render) or (overlay and overlay in obj.users_collection):
            for layer in scene.view_layers:
                if obj.name in layer.objects:
                    obj.hide_set(True, view_layer=layer)


def install_clip_playback(scene):
    hide_clip_garment_helpers(scene)
    if not hasattr(bpy.types.Scene, "workshop_playback_detail"):
        bpy.types.Scene.workshop_playback_detail = bpy.props.EnumProperty(
            name="Детализация в движении", items=[
                ('0', 'Быстро', 'Базовая сетка при Play и при настройке позы или предмета'),
                ('1', 'Сглаживание ×1', 'Один уровень подразделения'),
                ('FULL', 'Авторская', 'Полная детализация костюма')], default='0', update=_apply_detail)
    if not scene.get("ember_clip_preview"):
        scene.sync_mode = 'FRAME_DROP'
    scene["ember_clip_preview"] = True
    if scene.get("workshop_mount_draft"):
        clip_detail(scene, 'mount', True)
    for handlers, callback in [(bpy.app.handlers.animation_playback_pre, _start_clip_playback),
                               (bpy.app.handlers.animation_playback_post, _restore_clip_detail),
                               (bpy.app.handlers.save_pre, _before_save_clip),
                               (bpy.app.handlers.save_post, _after_save_clip),
                               (bpy.app.handlers.save_post_fail, _after_save_clip)]:
        if callback not in handlers:
            handlers.append(callback)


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
                    with bpy.context.temp_override(window=window, area=area, region=region):
                        if not region.is_property_readonly("active_panel_category"):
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


def mount_anchor(scene, key):
    return next((obj for obj in scene.objects if obj.get("workshop_mount_edit") == key), None)


def edit_mount(context, key):
    scene = context.scene
    if scene.get("workshop_mount_draft"):
        raise RuntimeError("Сначала сохрани или отмени текущее крепление.")
    if _pose_module and _pose_module["begin"].__globals__.get("SESSION"):
        raise RuntimeError("Сначала запиши или отмени правку позы.")
    anchor = mount_anchor(scene, key)
    item = next((obj for obj in scene.objects if obj.get("workshop_clip_item")), None)
    if not anchor or not item:
        raise RuntimeError("В этом клипе отсутствует выбранная фаза предмета.")
    constraint = next((c for c in item.constraints if c.type == 'COPY_TRANSFORMS' and c.target == anchor), None)
    if not constraint:
        raise RuntimeError("Предмет не связан с этим креплением.")
    if constraint.influence < .5:
        from bpy_extras.anim_utils import action_get_channelbag_for_slot
        animation = item.animation_data
        bag = action_get_channelbag_for_slot(animation.action, animation.action_slot) if animation and animation.action else None
        curve = bag.fcurves.find(constraint.path_from_id("influence")) if bag else None
        frames = [round(p.co.x) for p in curve.keyframe_points if p.co.y > .5] if curve else []
        if not frames:
            raise RuntimeError("Нет кадра с активным креплением.")
        scene.frame_set(frames[0])
    if context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in context.selected_objects:
        obj.select_set(False)
    anchor.hide_set(False)
    anchor.show_in_front = True
    anchor.empty_display_type = 'ARROWS'
    anchor.empty_display_size = .08
    anchor.select_set(True)
    context.view_layer.objects.active = anchor
    scene["workshop_mount_draft"] = key
    scene["workshop_mount_start"] = json.dumps([list(row) for row in anchor.matrix_basis])
    clip_detail(scene, 'mount', True)


def finish_mount(scene, cancel=False):
    key = scene.get("workshop_mount_draft")
    if not key:
        return
    if cancel:
        from mathutils import Matrix
        anchor = mount_anchor(scene, key)
        if anchor:
            anchor.matrix_basis = Matrix(json.loads(scene["workshop_mount_start"]))
    del scene["workshop_mount_draft"]
    del scene["workshop_mount_start"]
    clip_detail(scene, 'mount', False)


def capture_grip(kind="grip"):
    scene = bpy.context.scene
    rig = getattr(scene, "workshop_body_rig", None) or next(obj for obj in scene.objects if obj.type == "ARMATURE")
    bone_key = "workshop_holster_bone" if kind == "holster" else "workshop_grip_bone"
    anchor = mount_anchor(scene, "holster_bone" if kind == "holster" else "grip_bone")
    bone = rig.pose.bones.get(scene.get(bone_key, "J_Bip_R_Hand"))
    if anchor is None and bpy.context.active_object == rig and bpy.context.active_pose_bone:
        bone = bpy.context.active_pose_bone
    draft = scene.get("workshop_mount_draft")
    if draft and draft != ("holster_bone" if kind == "holster" else "grip_bone"):
        raise RuntimeError("Сохрани положение выбранного крепления.")
    item = next((obj for obj in scene.objects if obj.get("workshop_clip_item")), None) or next((obj for obj in scene.objects if obj.name.startswith("WorkshopItem")), None)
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
    bpy.context.view_layer.update()
    contact = primary.matrix_world
    if anchor is not None:
        contact = anchor.matrix_world @ (item.matrix_world.inverted() @ contact)
    data = {"bone": bone.name, "frame_axes": "blender_z_up", "rest": [list(row) for row in rig.matrix_world @ bone.bone.matrix_local],
            "frame": [list(row) for row in (rig.matrix_world @ bone.matrix).inverted() @ contact]}
    scene["workshop_saved_" + kind] = json.dumps(data)


def install_export_button(output, body_controls=None, *, export=export_clip, draw_model=None, bindings=True):
    class WorkshopExportClip(bpy.types.Operator):
        bl_idname = "export_scene.workshop_clip"
        bl_label = "Вернуть клип в Animation Workshop"

        def execute(self, _context):
            try:
                if _context.scene.get("workshop_mount_draft"):
                    raise RuntimeError("Сначала сохрани или отмени положение предмета.")
                if body_controls and body_controls["commit"].__globals__["SESSION"] is not None:
                    body_controls["commit"](_context)
                # Legacy export includes the whole scene. ACT exports an isolated rig.
                if body_controls and export is export_clip:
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
                finish_mount(_context.scene)
                self.report({"INFO"}, "Хват сохранён для возврата вместе с клипом")
                return {"FINISHED"}
            except RuntimeError as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}

    class WorkshopSelectMount(bpy.types.Operator):
        bl_idname = "object.workshop_select_mount"
        bl_label = "Настроить положение предмета"
        key: bpy.props.StringProperty()

        def execute(self, context):
            try:
                if self.key == "cancel":
                    finish_mount(context.scene, cancel=True)
                else:
                    edit_mount(context, self.key)
            except RuntimeError as error:
                self.report({'WARNING'}, str(error))
                return {'CANCELLED'}
            return {'FINISHED'}

    class WorkshopResizeTemplate(bpy.types.Operator):
        bl_idname = "object.workshop_resize_template"
        bl_label = "Размер всей заготовки"
        bl_description = "Равномерно изменить размер предмета вокруг точки хвата для руки и хранения"
        bl_options = {'REGISTER', 'UNDO'}
        percent: bpy.props.FloatProperty(name="Процент от текущего размера", default=100.0,
                                         min=0.01, soft_max=200.0, subtype='PERCENTAGE')

        def invoke(self, context, _event):
            return context.window_manager.invoke_props_dialog(self)

        def execute(self, context):
            from item_shape_exchange import resize_template
            try:
                resize_template(context.scene, self.percent / 100.0)
            except ValueError as error:
                self.report({'WARNING'}, str(error))
                return {'CANCELLED'}
            return {'FINISHED'}

    class WorkshopSetSupport(bpy.types.Operator):
        bl_idname = "pose.workshop_set_support"
        bl_label = "Выбрать контакт второй руки"
        bl_options = {'UNDO'}
        contact: bpy.props.StringProperty()

        def execute(self, context):
            from act_clip import update_support
            context.scene["workshop_support_contact"] = self.contact
            update_support(context.scene)
            context.view_layer.update()
            return {"FINISHED"}

    class WorkshopSelectString(bpy.types.Operator):
        bl_idname = "object.workshop_select_string"
        bl_label = "Выбрать точку тетивы"

        def execute(self, context):
            draw = next((obj for obj in context.scene.objects if obj.get("workshop_clip_draw")), None)
            if draw is None:
                return {"CANCELLED"}
            if context.mode != "OBJECT":
                bpy.ops.object.mode_set(mode="OBJECT")
            for obj in context.selected_objects:
                obj.select_set(False)
            draw.hide_set(False)
            draw.show_in_front = True
            draw.empty_display_size = .025
            draw.select_set(True)
            context.view_layer.objects.active = draw
            return {"FINISHED"}

    class VIEW3D_PT_workshop_animation(bpy.types.Panel):
        bl_label = "Ember" if draw_model is not None else "Animation Workshop"
        bl_space_type = "VIEW_3D"
        bl_region_type = "UI"
        bl_category = "ACT" if draw_model is not None else "Animation Workshop"
        bl_parent_id = "ACT_PT_character_create" if draw_model is not None else ""

        def draw(self, _context):
            if _context.scene.get("ember_clip_preview"):
                self.layout.prop(_context.scene, "workshop_playback_detail")
            if draw_model is not None:
                draw_model(self.layout)
                draw_pose_actions(self.layout)
            elif body_controls and not _context.scene.get('workshop_editing_pose'):
                from regrip import draw as draw_regrip
                draw_regrip(self.layout,_context.scene)
            if bindings and any(obj.get("workshop_clip_item") or (draw_model is None and obj.name.startswith("WorkshopItem")) for obj in _context.scene.objects):
                scene = _context.scene
                box = self.layout.box()
                box.label(text="Предмет · " + str(scene.get("workshop_clip_item_id", "")))
                draft = scene.get("workshop_mount_draft")
                if scene.get("ember_clip_preview") and scene.get("workshop_clip_item_id") and not draft:
                    box.operator(WorkshopResizeTemplate.bl_idname, text="Размер всей заготовки…")
                for key, title, operator in (("holster_bone", "На теле · место хранения", WorkshopSaveHolster),
                                             ("grip_bone", "В руке · хват", WorkshopSaveGrip)):
                    anchor = mount_anchor(scene, key)
                    if anchor is None:
                        if not scene.get("ember_clip_preview"):
                            box.operator(operator.bl_idname)
                        continue
                    if not draft:
                        box.operator(WorkshopSelectMount.bl_idname, text=title, icon='EMPTY_AXIS').key = key
                    elif draft == key:
                        box.label(text=title)
                        box.label(text="Кость: " + scene.get("workshop_" + key, ""))
                        box.label(text="G — переместить, R — повернуть")
                        box.prop(anchor, "location", text="Смещение")
                        box.prop(anchor, "rotation_euler", text="Поворот")
                        box.operator(operator.bl_idname, text="Сохранить положение для возврата", icon='CHECKMARK')
                        box.operator(WorkshopSelectMount.bl_idname, text="Отменить перемещение").key = "cancel"
                if not draft:
                    if scene.get("workshop_saved_holster") or scene.get("workshop_saved_grip"):
                        box.label(text="Крепление готово к возврату в Godot", icon='CHECKMARK')
            if _context.scene.get("workshop_clip_item_id"):
                row = self.layout.row(align=True)
                row.label(text="Вторая рука")
                active = _context.scene.get("workshop_support_contact", "off")
                for key, title in (("off","По клипу"),("secondary","Хват"),("draw","Тетива")):
                    if key == "off" or any(obj.get("workshop_clip_" + key) for obj in _context.scene.objects):
                        row.operator(WorkshopSetSupport.bl_idname, text=title, depress=key==active).contact = key
            if any(obj.get("workshop_clip_draw") for obj in _context.scene.objects):
                self.layout.operator(WorkshopSelectString.bl_idname)
                self.layout.label(text="G — переместить, I — записать ключ тетивы")
            self.layout.operator(WorkshopExportClip.bl_idname)

    class WorkshopSaveHolster(bpy.types.Operator):
        bl_idname = "pose.workshop_save_holster"
        bl_label = "Запомнить крепление на выбранной кости"

        def execute(self, _context):
            try:
                capture_grip("holster")
                finish_mount(_context.scene)
                self.report({"INFO"}, "Крепление сохранено для возврата вместе с клипом")
                return {"FINISHED"}
            except RuntimeError as error:
                self.report({"ERROR"}, str(error))
                return {"CANCELLED"}

    from regrip import WORKSHOP_OT_regrip
    if not WORKSHOP_OT_regrip.is_registered:
        bpy.utils.register_class(WORKSHOP_OT_regrip)
    bpy.utils.register_class(WorkshopExportClip)
    bpy.utils.register_class(WorkshopSaveGrip)
    bpy.utils.register_class(WorkshopSaveHolster)
    bpy.utils.register_class(WorkshopSelectMount)
    bpy.utils.register_class(WorkshopResizeTemplate)
    bpy.utils.register_class(WorkshopSetSupport)
    bpy.utils.register_class(WorkshopSelectString)
    bpy.utils.register_class(VIEW3D_PT_workshop_animation)


def load_act_workspace(path, ready):
    """Opening a file invalidates the operator context of the previous window."""
    bpy.ops.wm.open_mainfile(filepath=str(path))
    if bpy.app.background:
        return ready()

    def in_new_window():
        for window in bpy.context.window_manager.windows:
            for area in window.screen.areas:
                if area.type != "VIEW_3D":
                    continue
                region = next((r for r in area.regions if r.type == "WINDOW"), None)
                if region is None:
                    continue
                with bpy.context.temp_override(window=window, area=area, region=region):
                    try:
                        ready()
                    except Exception as error:
                        import traceback
                        traceback.print_exc()
                        message = str(error)
                        bpy.context.window_manager.popup_menu(
                            lambda panel, _ctx: panel.layout.label(text=message),
                            title="Не удалось открыть сцену Ember", icon='ERROR')
                return None
        return 0.1

    bpy.app.timers.register(in_new_window, first_interval=0.05)


def open_act_source(source=None, *, reset=True, loaded=False):
    import addon_utils

    if source is not None and not loaded:
        bpy.ops.wm.open_mainfile(filepath=str(source))
    elif source is None and reset:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    if not hasattr(bpy.types, "ACT_PT_character_create"):
        addon_utils.enable("anime_character_toolkit", default_set=False)
    if not hasattr(bpy.types, "ACT_PT_character_create"):
        raise RuntimeError("Установленный ACT не удалось подключить.")
    from anime_character_toolkit.character_workspace import _joint_body, _start_editor, editor_body
    if source is not None and editor_body(bpy.context) is not None:
        _start_editor()
    bpy.context.window_manager.act_sidebar_section = 'CHARACTER'
    body = _joint_body(bpy.context)
    if body is not None and body.find_armature():
        install_body_controls(Path(__file__).with_name("pose_controls.py"), body.find_armature())
    return body


def install_model_publish(source, output, *, standalone=True):
    from anime_character_toolkit.character_workspace import _joint_body
    from character_library import export_vroid_appearance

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
                result = export_vroid_appearance(context, body.find_armature(), staged)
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


def open_act_clip(source, _model_output, clip, output, controls, at, bindings=True, saved_scene=None, contacts=None):
    sys.path.insert(0, str(Path(__file__).parent))
    from act_clip import ActClip, install_support
    import character_library

    import hashlib
    identity = hashlib.sha256(clip.read_bytes() + Path(str(clip) + ".json").read_bytes()
                              + str((str(source.resolve()), source.stat().st_mtime_ns)).encode()).hexdigest()[:16]
    working = saved_scene or output.with_name("pose-" + identity + ".blend")
    resume = working.is_file()
    def prepare():
        body = open_act_source(working if resume else source, loaded=True)
        if body is None:
            raise RuntimeError("Не найдено редактируемое тело ACT.")
        rig = body.find_armature()
        exchange = ActClip(clip, rig, export_clip)
        if not resume:
            exchange.open(at)
        elif contacts:
            from act_clip import refresh_contact_mounts
            refresh_contact_mounts(bpy.context.scene, rig, clip, json.loads(contacts.read_text(encoding="utf-8")))
        install_support(bpy.context.scene, rig)
        if not resume and bpy.context.scene.get("workshop_regrip_keys"):
            from regrip import rebuild,keys
            rebuild(bpy.context.scene,keys(bpy.context.scene))
        install_clip_playback(bpy.context.scene)
        if not resume:
            if bpy.ops.wm.save_as_mainfile(filepath=str(working), compress=True) != {"FINISHED"}:
                raise RuntimeError("Не удалось сохранить рабочую копию позы.")
        character_library.CLIP_SESSION = True
        install_export_button(output, install_body_controls(controls, rig),
                              export=exchange.export, bindings=bindings,
                              draw_model=lambda layout: layout.label(text="Внешность редактируется в карточке персонажа."))
        show_sidebar("ACT")

    load_act_workspace(working if resume else source, prepare)


def open_model_copy(source, project, output, controls=None, at=None, bindings=True):
    from act_clip import ActClip, _attach_item, install_support
    rig = open_copy(source, project, at)
    if "J_Bip_C_Hips" not in rig.pose.bones:
        install_export_button(output, bindings=bindings)
        show_sidebar("Animation Workshop")
        return
    scene = bpy.context.scene
    sidecar = Path(str(source)+".json")
    metadata = {}
    if sidecar.is_file() and not scene.get("workshop_clip_item_id"):
        metadata = json.loads(sidecar.read_text(encoding="utf-8"))
        current = scene.frame_current
        _attach_item(scene,scene,rig,rig,metadata,scene.frame_start,scene.frame_end,set())
        scene.frame_set(current)
    install_support(scene,rig)
    body_controls = install_body_controls(controls or Path(__file__).with_name("pose_controls.py"),rig)
    if metadata.get("regrip_keys"):
        from regrip import rebuild
        rebuild(scene,metadata["regrip_keys"])
    exchange = ActClip(source,rig,export_clip)
    install_export_button(output,body_controls,export=exchange.export,bindings=bindings)
    show_sidebar("Тело")


def main():
    sys.path.insert(0,str(Path(__file__).parent))
    args = sys.argv[sys.argv.index("--") + 1:]
    if args[0] == "saved-act-return":
        from act_clip import ActClip
        source, output = map(Path, args[1:3])
        scene = bpy.context.scene
        rig = scene.get("workshop_body_rig")
        if rig is None:
            rigs = [o for o in scene.objects if o.type == 'ARMATURE' and o.animation_data and o.animation_data.action
                    and 'J_Bip_C_Hips' in o.pose.bones]
            if len(rigs) != 1:
                raise ValueError("В сохранённой сцене не удалось определить скелет клипа.")
            rig = rigs[0]
        if ActClip(source, rig, export_clip).export(output) != {'FINISHED'}:
            raise RuntimeError("Blender не завершил экспорт сохранённого клипа.")
    elif args[0] == "act-model":
        source = Path(args[1])
        def prepare_model():
            open_act_source(source, loaded=True)
            install_model_publish(source, Path(args[2]))
            show_sidebar("ACT")
        load_act_workspace(source, prepare_model)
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
        saved_scene = Path(args[args.index("--resume") + 1]) if "--resume" in args[7:] else None
        contacts = Path(args[args.index("--contacts") + 1]) if "--contacts" in args[7:] else None
        open_act_clip(*(Path(arg) for arg in args[1:6]), float(args[6]), "clip-only" not in args[7:], saved_scene, contacts)
    elif args[0] == "model-clip":
        open_model_copy(*(Path(arg) for arg in args[1:4]),bindings=False)
    elif args[0] == "live-clip":
        open_model_copy(Path(args[1]),None,Path(args[2]),Path(args[3]) if args[3] else None,float(args[4]))
    else:
        source, project, output = map(Path, args)
        open_model_copy(source,project,output)

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).parent))
    import blender_exchange
    blender_exchange.main()
