@tool
extends RefCounted

const CATALOG := "res://content/editor/scene_asset_warehouse.json"
const DEFAULT_ROOT := "F:/Склад/Ассеты"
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
	if not catalog is Array:
		return entries
	for record: Dictionary in catalog:
		var entry := record.duplicate()
		entry.id = ID_PREFIX + str(entry.key)
		entry.label = "%s\n%s" % [entry.title, entry.pack]
		entry.owner = "warehouse"
		entry.ready = FileAccess.file_exists(root.path_join(entry.file))
		entry.tags = [entry.pack, entry.license]
		entries.append(entry)
	return entries

static func configure_editor_setting() -> void:
	var settings := EditorInterface.get_editor_settings()
	if not settings.has_setting(ROOT_SETTING):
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
	if not entry.has("member"):
		return {"path": path, "temporary": false}
	var loaded := _read_gltf(root, entry)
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
		return {"error": "Файл на складе недоступен. Проверь путь к диску F:."}
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var member := str(entry.get("member", ""))
	var staged: Array[String] = []
	if not member.is_empty():
		var extracted := _stage_gltf(path, member, str(entry.key))
		if extracted.has("error"):
			return extracted
		path = extracted.path
		staged.assign(extracted.files)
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
		"credit": entry.credit,
	}

static func _stage_gltf(archive_path: String, member: String, key: String) -> Dictionary:
	var archive := ZIPReader.new()
	if archive.open(archive_path) != OK or not archive.file_exists(member):
		return {"error": "В ZIP не найден выбранный glTF."}
	var source := archive.read_file(member)
	var json: Variant = JSON.parse_string(source.get_string_from_utf8())
	if not json is Dictionary:
		return {"error": "В ZIP повреждён glTF."}
	var files := {member.get_file(): source}
	for group in ["buffers", "images"]:
		for dependency: Dictionary in json.get(group, []):
			var name := str(dependency.get("uri", ""))
			if name.is_empty() or name.begins_with("data:"):
				continue
			# The pilot pack stores dependencies beside each glTF.
			if not name.is_valid_filename() or name in [".", ".."] or name != name.get_file():
				return {"error": "В этой модели нестандартный путь к зависимому файлу."}
			var sibling := member.get_base_dir().path_join(name)
			if not archive.file_exists(sibling):
				return {"error": "В ZIP нет зависимого файла «%s»." % name}
			if not files.has(name):
				files[name] = archive.read_file(sibling)
	archive.close()
	var folder := CACHE.path_join(key)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return {"error": "Не удалось подготовить временную папку Ember."}
	var written: Array[String] = []
	for filename: String in files:
		var bytes: PackedByteArray = files[filename]
		var target := folder.path_join(filename)
		var file := FileAccess.open(target, FileAccess.WRITE) if not bytes.is_empty() and bytes.size() <= MAX_FILE_BYTES else null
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
