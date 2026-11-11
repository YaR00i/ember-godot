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
const FACADE_LABELS := {"window": "Окно", "decor": "На стену"}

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
		result.append({"id": id, "title": file.get_basename(), "label": file.get_basename() + "\n" + category,
			"tooltip": category + " · " + str(info.source), "owner": "godot", "ready": true,
			"tags": ["3D", "импорт", category], "scale": "метры исходника", "previewPath": path, "facade_slot": slot})
	return result

static func register_scene(source: String, key: String, external := "", directory := DIRECTORY, warehouse := {}, facade_slot := "") -> Dictionary:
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
		if not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
			wrapper.free()
			return {"ok": false, "error": "Нужна модель с ненулевой шириной и высотой в метрах."}
		wrapper.set_meta(FACADE_META, facade_slot)
	if not warehouse.is_empty():
		wrapper.set_meta(WAREHOUSE_META, warehouse)
		_add_static_collision(wrapper)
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

