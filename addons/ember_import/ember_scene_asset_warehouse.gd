@tool
extends RefCounted

const Abo = preload("res://addons/ember_import/ember_abo_warehouse.gd")
const Scans = preload("res://addons/ember_import/ember_scanned_objects_warehouse.gd")
const Meshopt = preload("res://addons/ember_import/ember_warehouse_meshopt.gd")
const CATALOG := "res://content/editor/scene_asset_warehouse.json"
const DEFAULT_ROOT := "E:/Склад/Ассеты"
const OLD_DEFAULT_ROOT := "F:/Склад/Ассеты"
const ROOT_SETTING := "ember/assets/warehouse_root"
const CACHE := "res://.godot/ember_warehouse"
const ID_PREFIX := "warehouse:"
const MAX_FILE_BYTES := 32 * 1024 * 1024

static func root_path() -> String:
	if Engine.is_editor_hint():
		var settings := EditorInterface.get_editor_settings()
		if settings.has_setting(ROOT_SETTING):
			return str(settings.get_setting(ROOT_SETTING))
	return DEFAULT_ROOT

static func entries(root: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var records: Array = catalog if catalog is Array else []
	if catalog is Dictionary:
		records = catalog.get("models", []).duplicate()
		for pack: Dictionary in catalog.get("archives", []):
			records.append_array(_archive_models(root, pack))
	records.append_array(Abo.models(root))
	records.append_array(Scans.models(root))
	var seen := {}
	for record: Dictionary in records:
		var entry := record.duplicate()
		if seen.has(entry.key):
			continue
		seen[entry.key] = true
		entry.id = ID_PREFIX + str(entry.key)
		entry.label = "%s\n%s" % [entry.title, entry.pack]
		entry.owner = "warehouse"
		entry.ready = entry.get("meshopt", false) or FileAccess.file_exists(root.path_join(entry.file))
		entry.tooltip = "%s · %s · %s" % [entry.pack, entry.license, entry.get("member", entry.file).get_file()]
		if entry.has("category"):
			entry.tooltip = "%s · %s\n%s" % [entry.category, entry.product_type, entry.tooltip]
		entries.append(entry)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.title).naturalnocasecmp_to(str(b.title)) < 0)
	return entries


static func _archive_models(root: String, pack: Dictionary) -> Array[Dictionary]:
	var models: Array[Dictionary] = []
	var path := root.path_join(str(pack.file))
	if not FileAccess.file_exists(path):
		return models
	var archive := ZIPReader.new()
	if archive.open(path) != OK:
		return models
	var aliases: Dictionary = pack.get("titles", {})
	for member in archive.get_files():
		if member.get_base_dir() != pack.folder or member.get_extension().to_lower() != pack.format:
			continue
		var stem := member.get_file().get_basename()
		var key := "%s_%s" % [pack.key, stem.replace("-", "_").to_lower()]
		if not key.is_valid_identifier():
			continue
		var model := {
			"key": key, "file": pack.file, "member": member, "pack": pack.pack,
			"title": aliases.get(stem, stem.capitalize()),
			"license": pack.license, "source": pack.source, "credit": pack.credit,
		}
		models.append(model)
	archive.close()
	return models

static func configure_editor_setting() -> void:
	var settings := EditorInterface.get_editor_settings()
	var current := str(settings.get_setting(ROOT_SETTING)) if settings.has_setting(ROOT_SETTING) else ""
	if current.is_empty() or (current == OLD_DEFAULT_ROOT and not DirAccess.dir_exists_absolute(current)):
		settings.set_setting(ROOT_SETTING, DEFAULT_ROOT)
	settings.set_initial_value(ROOT_SETTING, DEFAULT_ROOT, false)
	settings.add_property_info({"name": ROOT_SETTING, "type": TYPE_STRING, "hint": PROPERTY_HINT_GLOBAL_DIR})


static func load_model(root: String, entry: Dictionary) -> Dictionary:
	var loaded := _read_gltf(root, entry)
	if loaded.has("error"):
		return loaded
	var document: GLTFDocument = loaded.document
	var model := document.generate_scene(loaded.state) as Node3D
	if model == null:
		return {"error": "В файле нет 3D-сцены."}
	# In the editor, glTF can leave intermediate mesh nodes for the importer.
	# The archive preview is rendered without publishing those resources.
	for source in model.find_children("*", "ImporterMeshInstance3D", true, false):
		var visual := MeshInstance3D.new()
		visual.mesh = source.mesh.get_mesh()
		visual.transform = source.transform
		visual.name = source.name
		source.replace_by(visual)
		source.free()
	return {"model": model}


static func stage_glb(root: String, entry: Dictionary) -> Dictionary:
	var path := root.path_join(str(entry.file))
	if not FileAccess.file_exists(path):
		return {"error": "Файл на складе недоступен."}
	if entry.get("meshopt", false):
		return Meshopt.prepare_glb(root, path.simplify_path(), str(entry.key), ProjectSettings.globalize_path(CACHE))
	var member := str(entry.get("member", ""))
	if member.is_empty():
		return {"path": path, "temporary": false}
	var extracted := _stage_gltf(path, member, str(entry.key))
	if extracted.has("error"):
		return extracted
	if member.get_extension().to_lower() == "glb" and extracted.files.size() == 1:
		return {"path": extracted.path, "temporary": true}
	var loaded := _parse_staged_gltf(extracted.path, extracted.files)
	if loaded.has("error"):
		return loaded
	var document: GLTFDocument = loaded.document
	var target := CACHE.path_join(str(entry.key) + ".glb")
	var error := document.write_to_filesystem(loaded.state, target)
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
		return {"error": "Не удалось сохранить временный GLB: %s" % error_string(error)}
	return {"path": target, "temporary": true}


static func _read_gltf(root: String, entry: Dictionary) -> Dictionary:
	var path := root.path_join(str(entry.file))
	if not FileAccess.file_exists(path):
		return {"error": "Файл на складе недоступен. Проверь путь к складу в настройках редактора."}
	if entry.get("meshopt", false):
		var prepared := stage_glb(root, entry)
		if prepared.has("error"):
			return prepared
		return _parse_staged_gltf(prepared.path, [str(prepared.path)])
	var member := str(entry.get("member", ""))
	if member.is_empty():
		return _parse_staged_gltf(path, [])
	var extracted := _stage_gltf(path, member, str(entry.key))
	if extracted.has("error"):
		return extracted
	return _parse_staged_gltf(extracted.path, extracted.files)


static func _parse_staged_gltf(path: String, staged: Array[String]) -> Dictionary:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var error := document.append_from_file(path, state)
	for file in staged:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	if error != OK:
		return {"error": "Godot не прочитал модель: %s" % error_string(error)}
	return {"document": document, "state": state}


static func provenance(entry: Dictionary) -> Dictionary:
	return {
		"key": entry.key, "file": entry.file, "member": entry.get("member", ""),
		"pack": entry.pack, "license": entry.license, "source": entry.source,
		"credit": entry.credit, "product_type": str(entry.get("product_type", "")),
	}

static func _model_json(source: PackedByteArray, is_binary: bool) -> Variant:
	if not is_binary:
		return JSON.parse_string(source.get_string_from_utf8())
	# The first GLB chunk is the JSON manifest and can refer to external textures.
	if source.size() < 20 or source.decode_u32(0) != 0x46546c67 or source.decode_u32(16) != 0x4e4f534a:
		return null
	var json_size := source.decode_u32(12)
	if json_size > source.size() - 20:
		return null
	return JSON.parse_string(source.slice(20, 20 + json_size).get_string_from_utf8())


static func _stage_gltf(archive_path: String, member: String, key: String) -> Dictionary:
	var archive := ZIPReader.new()
	if archive.open(archive_path) != OK or not archive.file_exists(member):
		return {"error": "В ZIP не найден выбранный glTF."}
	var source := archive.read_file(member)
	var json: Variant = _model_json(source, member.get_extension().to_lower() == "glb")
	if not json is Dictionary:
		return {"error": "В ZIP повреждён glTF."}
	var files := {member.get_file(): source}
	for group in ["buffers", "images"]:
		for dependency: Dictionary in json.get(group, []):
			var name := str(dependency.get("uri", ""))
			if name.is_empty() or name.begins_with("data:") or files.has(name):
				continue
			for part in name.split("/"):
				if not part.is_valid_filename() or part in [".", ".."]:
					return {"error": "В этой модели нестандартный путь к зависимому файлу."}
			var sibling := member.get_base_dir().path_join(name)
			if not archive.file_exists(sibling):
				return {"error": "В ZIP нет зависимого файла «%s»." % name}
			files[name] = archive.read_file(sibling)
	archive.close()
	var folder := CACHE.path_join(key)
	var written: Array[String] = []
	for filename: String in files:
		var bytes: PackedByteArray = files[filename]
		var target := folder.path_join(filename)
		var can_write := not bytes.is_empty() and bytes.size() <= MAX_FILE_BYTES
		if can_write:
			can_write = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir())) == OK
		var file := FileAccess.open(target, FileAccess.WRITE) if can_write else null
		if file == null:
			for output in written:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(output))
			return {"error": "Не удалось извлечь «%s»." % filename}
		file.store_buffer(bytes)
		var error := file.get_error()
		file.close()
		written.append(target)
		if error != OK:
			for output in written:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(output))
			return {"error": "Не удалось записать «%s»." % filename}
	return {"path": folder.path_join(member.get_file()), "files": written}
