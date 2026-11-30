@tool
extends RefCounted
## Ordinary scenes in the existing object shelf. Native importer owns source
## geometry/animations; an authored wrapper owns overrides and stable identity.
const DIRECTORY := "res://prefabs/imported"
const SOURCE_META := &"ember_import_source"
const EXTERNAL_META := &"ember_import_external"
const PREFIX := "scene:"
const WAREHOUSE_META := &"ember_warehouse_provenance"
const DRAFT_META := &"ember_asset_draft"
const FACADE_META := &"ember_facade_slot"
const FACADE_AUTHOR_META := &"ember_facade_authoring"
const FACADE_LABELS := {"window": "Окно", "door": "Дверь", "decor": "На стену", "furnish": "На пол", "room_surface": "На поверхность мебели", "pendant": "На потолок", "room_decor": "На стену комнаты", "lot_fence": "Секция ограды", "wall": "Секция стены", "roof_ridge": "Деталь конька и рёбер", "roof_eave": "Деталь карниза"}

static func is_scene_id(id: String) -> bool:
	return id.begins_with(PREFIX)

static func path_for(id: String) -> String:
	var key := id.trim_prefix(PREFIX)
	return DIRECTORY.path_join(key + ".tscn") if is_scene_id(id) and key.is_valid_identifier() else ""

static func metadata(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null: return {}
	var state := packed.get_state()
	var result := {}
	for index in state.get_node_property_count(0):
		var name := String(state.get_node_property_name(0, index))
		if name == "metadata/" + String(SOURCE_META): result.source = state.get_node_property_value(0, index)
		if name == "metadata/" + String(EXTERNAL_META): result.external = state.get_node_property_value(0, index)
		if name == "metadata/" + String(WAREHOUSE_META): result.warehouse = state.get_node_property_value(0, index)
		if name == "metadata/" + String(FACADE_META): result.facade_slot = state.get_node_property_value(0, index)
		if name == "metadata/" + String(FACADE_AUTHOR_META): result.authoring = state.get_node_property_value(0, index)
	return result

static func entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(DIRECTORY): return result
	for file in DirAccess.get_files_at(DIRECTORY):
		if file.get_extension() != "tscn": continue
		var path := DIRECTORY.path_join(file)
		var info := metadata(path)
		if not info.has("source"): continue
		var id := PREFIX + file.get_basename()
		var slot := str(info.get("facade_slot", ""))
		var category: String = FACADE_LABELS.get(slot, "3D-сцена")
		var authoring: Dictionary = info.get("authoring", {})
		var title: String = authoring.get("title", file.get_basename())
		result.append({"id": id, "title": title, "label": title + "\n" + category,
			"tooltip": category + " · " + str(info.source), "owner": "godot", "ready": true,
			"tags": ["3D", "импорт", category], "scale": "метры исходника", "previewPath": path,
			"facade_slot": slot, "authoring": authoring})
	return result

static func register_scene(source: String, key: String, external := "", directory := DIRECTORY, warehouse := {},
		facade_slot := "", authoring := {}) -> Dictionary:
	if not facade_slot.is_empty() and not FACADE_LABELS.has(facade_slot):
		return {"ok": false, "error": "Неизвестное назначение для застройки."}
	if not key.is_valid_identifier(): return {"ok": false, "error": "Имя: латинские буквы, цифры и подчёркивание."}
	if not source.begins_with("res://") or source.get_extension().to_lower() not in ["glb", "gltf", "blend", "tscn"]:
		return {"ok": false, "error": "Выбери импортированную 3D-сцену внутри проекта."}
	var path := directory.path_join(key + ".tscn")
	if source == path: return {"ok": false, "error": "Источник не может быть самим шаблоном."}
	if FileAccess.file_exists(path):
		var info := metadata(path)
		if info.get("source", "") == source:
			if not facade_slot.is_empty() and info.get("facade_slot", "") != facade_slot:
				return {"ok": false, "error": "Шаблон уже добавлен с другим назначением. Используй новое имя."}
			return {"ok": true, "id": PREFIX + key, "path": path, "existing": true}
		return {"ok": false, "error": "Это имя уже занято. Существующий шаблон сохранён."}
	var packed := ResourceLoader.load(source) as PackedScene
	if packed == null: return {"ok": false, "error": "Дождись штатного импорта Godot и повтори добавление."}
	var source_node := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	if not source_node is Node3D:
		source_node.free()
		return {"ok": false, "error": "Нужна сцена с корнем Node3D."}
	var model := source_node as Node3D
	var wrapper := Node3D.new()
	wrapper.name = key
	wrapper.set_meta(SOURCE_META, source)
	if not external.is_empty(): wrapper.set_meta(EXTERNAL_META, external)
	model.name = "Source"
	wrapper.add_child(model)
	model.owner = wrapper
	wrapper.set_editable_instance(model, true)
	if not facade_slot.is_empty():
		var size := mesh_bounds(wrapper).size
		if not size.is_finite() or size.x <= 0.0 or size.y <= 0.0 \
				or (facade_slot in ["furnish", "pendant", "room_decor", "room_surface"] and size.z <= 0.0):
			wrapper.free()
			return {"ok": false, "error": "Нужна модель с ненулевой шириной и высотой в метрах."}
		wrapper.set_meta(FACADE_META, facade_slot)
		if facade_slot == "furnish":
			var support := furniture_surface(wrapper)
			if support.has("error"):
				wrapper.free()
				return {"ok": false, "error": support.error}
			if not support.is_empty(): authoring = authoring.merged({"surface": support}, true)
	if not warehouse.is_empty():
		wrapper.set_meta(WAREHOUSE_META, warehouse)
		_add_static_collision(wrapper)
	if not authoring.is_empty(): wrapper.set_meta(FACADE_AUTHOR_META, authoring)
	var authored := PackedScene.new()
	var error := authored.pack(wrapper)
	wrapper.free()
	if error == OK: error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if error == OK: error = ResourceSaver.save(authored, path)
	return {"ok": error == OK, "error": error_string(error), "id": PREFIX + key, "path": path}

static func mesh_bounds(root: Node3D) -> AABB:
	var bounds: AABB = root.get_aabb() if root is MeshInstance3D and root.mesh != null else AABB()
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var box: AABB = _relative_transform(mesh, root) * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	return bounds


static func furniture_surface(root: Node3D) -> Dictionary:
	var first := root.find_child("EmberSurfaceMin", true, false) as Node3D
	var last := root.find_child("EmberSurfaceMax", true, false) as Node3D
	if first == null and last == null: return {}
	if first == null or last == null: return {"error": "Для столешницы нужны обе точки EmberSurfaceMin и EmberSurfaceMax."}
	var a := _relative_transform(first, root).origin
	var b := _relative_transform(last, root).origin
	var box := mesh_bounds(root)
	var center := box.get_center()
	var area := Rect2(Vector2(a.x - center.x, a.z - center.z), Vector2(b.x - a.x, b.z - a.z)).abs()
	var inside := Rect2(Vector2(-box.size.x, -box.size.z) * 0.5, Vector2(box.size.x, box.size.z)).grow(0.01)
	if not a.is_finite() or not b.is_finite() or absf(a.y - b.y) > 0.01 \
			or minf(area.size.x, area.size.y) < 0.10 or not inside.encloses(area) \
			or a.y <= box.position.y or a.y > box.end.y + 0.01:
		return {"error": "Точки столешницы должны задавать прямоугольник внутри модели на одной высоте."}
	return {"bounds": area, "y": a.y - box.position.y}


static func roof_detail_mesh_path(source: String, slot: String) -> String:
	return source.get_base_dir().path_join("eave_mesh.res" if slot == "roof_eave" else "ridge_mesh.res")


static func save_roof_detail_mesh(source: String, slot: String) -> Error:
	var packed := ResourceLoader.load(source, "PackedScene") as PackedScene
	if packed == null: return ERR_CANT_OPEN
	var root := packed.instantiate() as Node3D
	var section := section_mesh(root)
	if section.is_empty():
		root.free()
		return ERR_INVALID_DATA
	var mesh: Mesh = section.node.mesh.duplicate()
	mesh.set_meta(&"ridge_pose", section.pose)
	root.free()
	var path := roof_detail_mesh_path(source, slot)
	var staged := path.get_basename() + ".stage.res"
	var written := ResourceSaver.save(mesh, staged)
	if written == OK: written = DirAccess.rename_absolute(ProjectSettings.globalize_path(staged), ProjectSettings.globalize_path(path))
	if written != OK and FileAccess.file_exists(staged): DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
	return written


static func roof_detail(path: String, slot: String) -> Dictionary:
	var info := metadata(path)
	var profile: Dictionary = info.get("authoring", {})
	if info.get("facade_slot") != slot or not profile.has("pitch"): return {}
	var mesh_path := roof_detail_mesh_path(info.source, slot)
	if not ResourceLoader.exists(mesh_path, "Mesh"): return {}
	var mesh := ResourceLoader.load(mesh_path, "Mesh") as Mesh
	return {"mesh": mesh, "pose": mesh.get_meta(&"ridge_pose", Transform3D.IDENTITY), "profile": profile} if mesh != null else {}


static func section_mesh(root: Node3D) -> Dictionary:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D: meshes.push_front(root)
	if meshes.size() != 1 or meshes[0].mesh == null: return {}
	var visual := meshes[0] as MeshInstance3D
	return {"node": visual, "pose": _relative_transform(visual, root)}


static func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var current: Node = node
	while current != root:
		if current is Node3D:
			pose = current.transform * pose
		current = current.get_parent()
	return pose


static func _add_static_collision(root: Node3D) -> void:
	if not root.find_children("*", "CollisionShape3D", true, false).is_empty():
		return
	var collider := StaticBody3D.new()
	collider.name = "Collision"
	collider.collision_mask = 0
	root.add_child(collider)
	collider.owner = root
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var shape := CollisionShape3D.new()
		shape.shape = mesh.mesh.create_trimesh_shape()
		shape.transform = _relative_transform(mesh, root)
		collider.add_child(shape, true)
		shape.owner = root


static func authored_facade_profile(slot: String, raw: Dictionary) -> Dictionary:
	if slot == "lot_fence": return _authored_fence_profile(raw)
	if slot == "wall": return _authored_wall_profile(raw)
	if slot in ["roof_ridge", "roof_eave"]: return _authored_roof_detail_profile(raw, slot == "roof_eave")
	var points: Variant = raw.get("outline")
	if not points is Array or points.size() < 3 or points.size() > 96:
		return {"error": "Нужен замкнутый контур проёма из 3–96 точек."}
	var contour := PackedVector2Array()
	for point in points:
		if not point is Array or point.size() != 2: return {"error": "Не удалось прочитать точки выреза."}
		var at := Vector2(float(point[0]), float(point[1]))
		if not at.is_finite() or contour.has(at): return {"error": "Вырез содержит совпадающие или неверные точки."}
		contour.append(at)
	var rect := Rect2(contour[0], Vector2.ZERO)
	for i in contour.size():
		var a := contour[i]
		var b := contour[(i + 1) % contour.size()]
		rect = rect.expand(a)
		for j in range(i + 2, contour.size()):
			if i == 0 and j == contour.size() - 1: continue
			var c := contour[j]
			var d := contour[(j + 1) % contour.size()]
			if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
				return {"error": "Рёбра выреза пересекаются."}
	if Geometry2D.triangulate_polygon(contour).is_empty():
		return {"error": "Вырез должен образовывать площадь."}
	var minimum := Vector2(0.7, 1.85) if slot == "door" else Vector2(0.5, 0.5)
	if rect.size.x < minimum.x - 0.0001 or rect.size.y < minimum.y - 0.0001 or rect.size.x > 8.0 or rect.size.y > 8.0:
		return {"error": "Габариты выреза не подходят для выбранной категории."}
	var origin := Vector2(rect.get_center().x, rect.position.y)
	var profile := {"size": rect.size, "origin": origin, "outline": Transform2D(0, -origin) * contour}
	if slot == "door":
		var door_error := {"error": "Для открывающейся двери нужен прямоугольный проём от пола."}
		if contour.size() != 4: return door_error
		for point in contour:
			var corner_x := minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x))
			var corner_y := minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
			if maxf(corner_x, corner_y) > 0.002: return door_error
		var hinge: Variant = raw.get("hinge")
		if not hinge is Array or hinge.size() != 3: return {"error": "У двери отсутствует точка петли."}
		var pivot := Vector3(float(hinge[0]) - origin.x, float(hinge[1]) - origin.y, float(hinge[2]))
		if not pivot.is_finite() or absf(absf(pivot.x) - rect.size.x * 0.5) > 0.10 or absf(pivot.z) > 0.35:
			return {"error": "Поставь петлю у правой или левой стороны полотна."}
		profile.hinge = pivot
	return profile


static func _section_points(raw: Dictionary) -> PackedVector3Array:
	var mounts: Variant = raw.get("mounts")
	if not mounts is Array or mounts.size() != 2: return PackedVector3Array()
	var points := PackedVector3Array()
	for values in [mounts[0], mounts[1], raw.get("minimum"), raw.get("maximum")]:
		if not values is Array or values.size() != 3: return PackedVector3Array()
		var point := Vector3(float(values[0]), float(values[1]), float(values[2]))
		if not point.is_finite(): return PackedVector3Array()
		points.append(point)
	if absf(points[0].y) > 0.002 or absf(points[1].y) > 0.002 or absf(points[0].z) > 0.002 or absf(points[1].z) > 0.002:
		return PackedVector3Array()
	return points


static func _authored_fence_profile(raw: Dictionary) -> Dictionary:
	var points := _section_points(raw)
	var length := points[1].x - points[0].x if not points.is_empty() else 0.0
	if length < 0.45 or length > 6.0:
		return {"error": "Поставь SpanStart и SpanEnd на ось X на уровне земли. Длина секции от 0,45 до 6 м."}
	var minimum := points[2]
	var maximum := points[3]
	if minimum.x < points[0].x - 0.025 or maximum.x > points[1].x + 0.025 or \
			minimum.x > points[0].x + 0.08 or maximum.x < points[1].x - 0.08:
		return {"error": "Видимый меш должен доходить до обеих опор секции."}
	if minimum.y < -0.15 or minimum.y > 0.15 or maximum.y < 0.30 or maximum.y > 3.0 or \
			minimum.z < -0.50 or maximum.z > 0.50 or maximum.z - minimum.z < 0.02:
		return {"error": "Проверь основание, высоту и толщину секции. Модель должна стоять на опорах."}
	return {"start": points[0].x, "size": Vector2(length, maximum.y),
		"ground": minimum.y, "depth": Vector2(minimum.z, maximum.z)}


static func _authored_roof_detail_profile(raw: Dictionary, eave: bool) -> Dictionary:
	var points := _section_points(raw)
	if points.is_empty():
		return {"error": "Поставь SpanStart и SpanEnd на ось X по линии крепления."}
	var length := points[1].x - points[0].x
	if length < 0.20 or length > 2.0:
		return {"error": "Шаг детали кровли должен быть от 0,2 до 2 м."}
	var low := points[2]
	var high := points[3]
	if low.x < points[0].x - 0.002 or high.x > points[1].x + 0.002 \
			or high.x - low.x < length * 0.25:
		return {"error": "Меш должен лежать между опорами и занимать хотя бы четверть шага."}
	var below := -0.65 if eave else -0.18
	var above := 0.18 if eave else 0.65
	if low.y < below or low.y > 0.025 or high.y < (-0.025 if eave else 0.025) or high.y > above \
			or low.z < -0.25 or high.z > 0.25 or high.z - low.z < 0.015:
		return {"error": "Проверь положение и высоту меша относительно линии крепления."}
	# Persist marker measurements at a tenth of a millimetre so GLB export and
	# text scene round-trips agree when the same Blender draft is republished.
	return {"start": roundi(points[0].x * 10000) / 10000.0, "pitch": roundi(length * 10000) / 10000.0,
		"width": roundi(maxf(absf(low.z), absf(high.z)) * 20000) / 10000.0,
		"size": Vector2(length, high.y - low.y)}


static func _authored_wall_profile(raw: Dictionary) -> Dictionary:
	var points := _section_points(raw)
	if points.is_empty():
		return {"error": "Поставь SpanStart и SpanEnd на ось X у пола."}
	var width := points[1].x - points[0].x
	var height := float(raw.get("height", 0.0))
	var half_depth := float(raw.get("half_depth", 0.0))
	if width < 1.0 or width > 24.0 or not is_finite(height) or height < 1.0 or height > 12.0 \
			or not is_finite(half_depth) or half_depth < 0.04 or half_depth > 1.0:
		return {"error": "Проверь расстояние между опорами, высоту WallTop и положение WallFace."}
	var minimum := points[2]
	var maximum := points[3]
	if absf(minimum.x - points[0].x) > 0.06 or absf(maximum.x - points[1].x) > 0.06 \
			or absf(minimum.y) > 0.06 or absf(maximum.y - height) > 0.06:
		return {"error": "Меш стены должен доходить до обеих опор, пола и верха."}
	var profile := {"start": points[0].x, "size": Vector2(width, height), "half_depth": half_depth}
	if not raw.has("outline"): return profile
	var cut := authored_facade_profile("window", raw)
	if cut.has("error"): return cut
	var center := float(cut.origin.x) - points[0].x
	var size: Vector2 = cut.size
	if absf(cut.origin.y) > 0.002 or center - size.x * 0.5 < 0.25 or center + size.x * 0.5 > width - 0.25 \
			or size.y > height - 0.125:
		return {"error": "Проход должен начинаться от пола и оставлять простенки и перемычку."}
	profile.cutout = cut.outline
	profile.cutout_center = center
	profile.cutout_size = size
	return profile


static func imported_source_path(key: String) -> String:
	return "res://content/mesh_models/".path_join(key).path_join("source.glb") if key.is_valid_identifier() else ""

static func copy_glb(source: String, target: String, replacing := false) -> Dictionary:
	if not target.begins_with("res://") or target.get_extension() != "glb":
		return {"ok": false, "error": "Некорректный путь источника."}
	if FileAccess.file_exists(target) and not replacing:
		return {"ok": false, "error": "Источник уже существует. Используй «Обновить источник» у его шаблона."}
	# Validate before touching the working source; never write the authored wrapper.
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty(): return {"ok": false, "error": "Пустой источник."}
	if bytes.size() < 20 or bytes.decode_u32(0) != 0x46546C67 or bytes.decode_u32(16) != 0x4E4F534A:
		return {"ok": false, "error": "Нужен бинарный GLB с вложенными ресурсами."}
	var json: Variant = JSON.parse_string(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8())
	if not json is Dictionary: return {"ok": false, "error": "Некорректный GLB."}
	for group in ["buffers", "images"]:
		for resource in json.get(group, []):
			if resource.has("uri") and not str(resource.uri).begins_with("data:"):
				return {"ok": false, "error": "Экспортируй самодостаточный GLB: внешние текстуры и буферы не переносятся."}
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var error := document.append_from_file(source, state)
	if error != OK: return {"ok": false, "error": "GLB не читается: " + error_string(error)}
	if replacing and FileAccess.file_exists(target):
		var old_document := GLTFDocument.new()
		var old_state := GLTFState.new()
		old_state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
		if old_document.append_from_file(target, old_state) != OK:
			return {"ok": false, "error": "Прежний источник не читается; обновление остановлено."}
		var old_model := old_document.generate_scene(old_state)
		var new_model := document.generate_scene(state)
		var compatibility := compatible_update(old_model, new_model)
		if old_model != null: old_model.free()
		if new_model != null: new_model.free()
		if not compatibility.is_empty(): return {"ok": false, "error": compatibility}
	error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir()))
	if error != OK: return {"ok": false, "error": error_string(error)}
	var temporary := target + ".import-stage"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return {"ok": false, "error": "Не удалось подготовить источник."}
	file.store_buffer(bytes)
	error = file.get_error()
	file.close()
	if error == OK: error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(target))
	if error != OK: DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	return {"ok": error == OK, "error": error_string(error), "path": target}

static func compatible_update(previous: Node, incoming: Node) -> String:
	if previous == null or incoming == null: return "Не удалось проверить структуру GLB."
	# Native instance overrides address node paths and surface slots. Refuse a
	# destructive rename/removal instead of silently losing authored overrides.
	var nodes: Array[Node] = [previous]
	nodes.append_array(previous.find_children("*", "", true, false))
	for node in nodes:
		var path := previous.get_path_to(node)
		var next := incoming.get_node_or_null(path)
		if next == null or next.get_class() != node.get_class():
			return "Изменён или удалён узел «%s». Сохрани имена и структуру для обновления существующего объекта." % path
		if node is MeshInstance3D and node.mesh != null:
			if next.mesh == null or next.mesh.get_surface_count() != node.mesh.get_surface_count():
				return "Изменены слоты материалов «%s». Обновление остановлено для сохранения локальных назначений." % path
		if node is Skeleton3D:
			if node.get_bone_count() != next.get_bone_count(): return "Изменён скелет. Импортируй отдельный объект."
			for bone in node.get_bone_count():
				if node.get_bone_name(bone) != next.get_bone_name(bone) or node.get_bone_parent(bone) != next.get_bone_parent(bone):
					return "Изменён скелет. Импортируй отдельный объект."
		if node is AnimationPlayer:
			for clip in node.get_animation_list():
				if not next.has_animation(clip): return "В источнике удалён клип «%s». Существующий объект сохранён." % clip
	return ""

static func restore_source(target: String, bytes: PackedByteArray) -> bool:
	if not target.begins_with("res://content/mesh_models/") or not target.ends_with("/source.glb") or bytes.is_empty(): return false
	var temporary := target + ".restore-stage"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	var error := file.get_error()
	file.close()
	if error == OK: error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(target))
	if error != OK: DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	return error == OK

