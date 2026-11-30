"""Return edits to a rigid prop separately from the animated character."""
from array import array
import hashlib
import json
from math import isfinite
from pathlib import Path
import re

import bpy
from mathutils import Matrix

EPSILON = 1e-5


def _base_name(obj):
    # Blender adds .001 etc. when the transport and working scenes coexist.
    return re.sub(r'(?:\.\d{3,})+$', '', obj.name)


def _path(obj, root):
    saved = obj.get("workshop_source_path")
    if saved:
        return str(saved)
    names = []
    while obj != root:
        names.append(_base_name(obj))
        obj = obj.parent
    return "/".join(reversed(names))


def _rows(matrix):
    return [list(row) for row in matrix]


def _different(a, b):
    return any(abs(x-y) > EPSILON for rx, ry in zip(a, b) for x, y in zip(rx, ry))


def _values(elements, prop, code, size=1):
    values = array(code, [0]) * (len(elements) * size)
    elements.foreach_get(prop, values)
    return values


def _mesh_changed(before, after):
    if len(before.vertices) != len(after.vertices) or len(before.polygons) != len(after.polygons):
        return True
    if _values(before.loops, "vertex_index", "i") != _values(after.loops, "vertex_index", "i"):
        return True
    for prop in ("loop_total", "material_index"):
        if _values(before.polygons, prop, "i") != _values(after.polygons, prop, "i"):
            return True
    a = _values(before.vertices, "co", "f", 3)
    b = _values(after.vertices, "co", "f", 3)
    return a != b and any(abs(x-y) > 1e-6 for x, y in zip(a, b))


def _export_meshes(path, objects):
    window = bpy.context.window
    original = window.scene
    scene = bpy.data.scenes.new("Ember Item Geometry")
    nodes = []
    try:
        window.scene = scene
        for name, mesh in objects:
            obj = bpy.data.objects.new(name, mesh)
            nodes.append(obj)
            scene.collection.objects.link(obj)
            if obj.name != name:
                raise ValueError("Имя для обмена сеткой занято: " + name)
        result = bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB",
                                           use_active_scene=True, export_animations=False,
                                           export_skins=False, export_morph=False,
                                           export_materials="PLACEHOLDER", export_yup=True)
        if result != {'FINISHED'}:
            raise ValueError("Не удалось вернуть форму предмета из Blender.")
    finally:
        window.scene = original
        for obj in nodes:
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(scene)


def resize_template(scene, factor):
    """Scale the reusable geometry around its primary grip, in prop-local space."""
    if not isfinite(factor) or factor <= 0:
        raise ValueError("Укажи положительный размер.")
    item = next((o for o in scene.objects if o.get("workshop_clip_item")), None)
    if item is None:
        raise ValueError("Выбери клип с предметом.")
    contacts = {_base_name(o):o for o in item.children
                if _base_name(o) in ("WorkshopGripPrimary", "WorkshopStowPrimary")}
    if "WorkshopGripPrimary" not in contacts or "WorkshopStowPrimary" not in contacts:
        raise ValueError("Не найдены точки хвата и хранения шаблона.")
    center = contacts["WorkshopGripPrimary"].matrix_local.translation.copy()
    scale = Matrix.Translation(center) @ Matrix.Scale(factor,4) @ Matrix.Translation(-center)
    for key, name in (("grip_bone","WorkshopGripPrimary"), ("holster_bone","WorkshopStowPrimary")):
        anchor = next((o for o in scene.objects if o.get("workshop_mount_edit") == key), None)
        if anchor is not None:
            pos = contacts[name].matrix_local.translation
            # Keep the animated hand or body contact in place as the prop changes size.
            m = anchor.matrix_basis.copy()
            m.translation += m.to_3x3() @ (pos - scale @ pos)
            anchor.matrix_basis = m
    for obj in item.children:
        m = obj.matrix_local.copy()
        if obj in contacts.values():
            m.translation = scale @ m.translation
        else:
            m = scale @ m
        obj.matrix_local = m
    bpy.context.view_layer.update()


def _socket_edits(scene, rig, transport, source_rig, source_prop, edited, meta):
    from act_clip import _rest_axes
    phases = {scene.frame_start: bool(meta.get("starts_held", False))}
    for marker, time in sorted(meta.get("markers", {}).items(), key=lambda pair: pair[1]):
        if marker in ("grip", "release"):
            phases[min(scene.frame_end, scene.frame_start + round(time * 60))] = marker == "grip"
    seen = set()
    ratios = {}
    bindings = {}
    for frame, held in sorted(phases.items()):
        kind = "grip" if held else "holster"
        if kind in seen:
            continue
        seen.add(kind)
        key = kind + "_bone"
        anchor = next((o for o in scene.objects if o.get("workshop_mount_edit") == key), None)
        if anchor is None:
            continue
        transport.frame_set(frame)
        bone = source_rig.pose.bones[meta[key]]
        target = rig.pose.bones[bone.name]
        axes = _rest_axes(rig,target).inverted() @ _rest_axes(source_rig,bone)
        before = axes.to_4x4() @ (source_rig.matrix_world @ bone.matrix).inverted() @ source_prop.matrix_world
        if "workshop_mount_reference" in anchor:
            before = Matrix(json.loads(anchor["workshop_mount_reference"]))
        current = anchor.matrix_basis
        if not _different(before, current):
            continue
        scale = [y/x for x,y in zip(before.to_scale(), current.to_scale())]
        if not all(isfinite(x) and x > 0 for x in scale) or max(scale)-min(scale) > EPSILON:
            raise ValueError("Для крепления нужен равномерный масштаб. Пропорции меняются на сетке шаблона.")
        ratio = sum(scale)/3.
        if abs(ratio-1.) > EPSILON:
            ratios[kind] = ratio
        marker = next((o for o in edited.children if _base_name(o) == ("WorkshopGripPrimary" if held else "WorkshopStowPrimary")), None)
        if marker is not None:
            bindings[kind] = {"bone":bone.name, "frame_axes":"blender_z_up",
                              "rest":_rows(rig.matrix_world @ target.bone.matrix_local),
                              "frame":_rows(current @ marker.matrix_local)}
    if ratios and max(ratios.values()) - min(ratios.values()) > EPSILON:
        raise ValueError("Размеры предмета на двух креплениях отличаются. Задай один размер шаблона.")
    return bindings, ratios


def collect(scene, rig, transport, source_rig, source_path, output):
    item_id = scene.get("workshop_clip_item_id", "")
    if not item_id:
        return {}
    meta = json.loads(Path(str(source_path)+".json").read_text(encoding="utf-8"))
    source = next((o for o in transport.objects if _base_name(o) == "WorkshopItem_"+item_id), None)
    edited = next((o for o in scene.objects if o.get("workshop_clip_item")), None)
    if source is None or edited is None:
        raise ValueError("Не найден шаблон предмета для возврата: " + item_id)
    with open(source_path, "rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    result = {"item_fit_source_hash":digest, "item_fit_source_scene":meta.get("item_scene", "")}
    first = scene.frame_start
    scene.frame_set(first)
    transport.frame_set(first)
    bindings, ratios = _socket_edits(scene, rig, transport, source_rig, source, edited, meta)
    result.update(bindings)
    ratio = next(iter(ratios.values()), 1.)
    transport.frame_set(first)
    originals = {_path(o,source):o for o in source.children_recursive}
    matches = {}
    for obj in edited.children_recursive:
        key = _path(obj,edited)
        if key in originals:
            if key in matches:
                raise ValueError("Неоднозначный путь детали шаблона: "+key)
            matches[key] = obj
        elif obj.type == 'MESH':
            raise ValueError("Для новой детали сначала добавь её в шаблон предмета: "+key)
    transforms = {}
    meshes = []
    objects = []
    contacts = {}
    contacts_changed = False
    for key, original in originals.items():
        obj = matches.get(key)
        if obj is None:
            if original.type == 'MESH':
                raise ValueError("В сцене отсутствует деталь шаблона: "+key)
            continue
        if key in ("WorkshopGripPrimary", "WorkshopStowPrimary"):
            m = obj.matrix_local.copy()
            contacts_changed |= _different(original.matrix_local,m)
            m.translation *= ratio
            contacts["primary" if key == "WorkshopGripPrimary" else "stow"] = _rows(m)
            continue
        if _base_name(original) == "WorkshopWristSecondary" or obj.get("workshop_clip_draw"):
            continue
        if _different(original.matrix_local,obj.matrix_local):
            transforms[key] = _rows(obj.matrix_local)
        if obj.type == 'MESH' and _mesh_changed(original.data, obj.data):
            node = "FitMesh"+str(len(meshes))
            meshes.append({"path":key, "node":node})
            objects.append((node,obj.data))
    if not (meshes or transforms or ratios or contacts_changed):
        return result
    fit = {"version":1, "source_hash":digest, "source_scene":meta.get("item_scene",""),
           "scale":ratio, "socket_scale":ratios, "meshes":meshes,"transforms":transforms, **contacts}
    if objects:
        path = Path(output).with_suffix(".item.glb")
        staging = path.with_name(path.stem+".pending.glb")
        try:
            _export_meshes(staging,objects)
            with staging.open("rb") as file:
                fit["mesh_sha256"] = hashlib.file_digest(file, "sha256").hexdigest()
            staging.replace(path)
        finally:
            staging.unlink(missing_ok=True)
    result["item_fit"] = fit
    return result

