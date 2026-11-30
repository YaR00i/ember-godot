extends SceneTree
## Explicit, repeatable asset publication; never rewrites authored maps/Source.
## All supported maps consume the same external prefab/mesh paths afterwards.
const Storage = preload("res://scripts/ember_shared_texture_storage.gd")
const Bark = preload("res://scripts/ember_tree_bark_surface.gd")
var errors: Array[String] = []
var rows: Array = []
var apply := false
var directory := "res://prefabs/voxels"
var output := "user://shared-texture-preparation"
func _initialize() -> void: run.call_deferred()
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "apply": apply = true
		elif arg.begins_with("directory="): directory = arg.trim_prefix("directory=")
		elif arg.begins_with("output="): output = arg.trim_prefix("output=")
	if DisplayServer.get_name() == "headless" or not directory.begins_with("res://prefabs/"):
		push_error("Use graphical Godot and a prefab directory."); quit(2); return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var files: Array[String] = []; collect(directory, files); files.sort()
	# Binary meshes first: scenes retain their external mesh references.
	files.sort_custom(func(a: String, b: String) -> bool: return a.get_extension() == "res" and b.get_extension() != "res")
	for path in files:
		if path.get_extension() in ["tscn", "tres"] and not '[sub_resource type="Image"' in FileAccess.get_file_as_string(path): continue
		# Read identity before loading/repacking; staged user:// set_uid cannot
		# rename through the engine's ACCESS_RESOURCES directory implementation.
		var uid := EmberVoxelPrefab.resource_uid_from_header(path) if path.get_extension() in ["tscn", "tres"] else ResourceLoader.get_resource_uid(path)
		var resource := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		if resource == null: errors.append("load " + path); continue
		var before := fingerprint(resource)
		# Audit mode is read-only: no hidden preparation writes.
		if not apply:
			rows.append({"path": path, "bytes": FileAccess.get_file_as_bytes(path).size(), "contract": before}); continue
		var prepared := Storage.prepare(resource, path, Bark.STATIC_SAMPLERS)
		if prepared.error != OK: errors.append("prepare " + path + ": " + error_string(prepared.error)); continue
		if prepared.changed == 0: continue
		if fingerprint(resource) != before: errors.append("in-memory contract changed " + path); continue
		var original := FileAccess.get_file_as_bytes(path)
		var backup := output.path_join("before").path_join(path.trim_prefix("res://"))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(backup.get_base_dir()))
		var backup_file := FileAccess.open(backup, FileAccess.WRITE); backup_file.store_buffer(original); backup_file.close()
		var staged := output.path_join("staging").path_join(path.trim_prefix("res://"))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(staged.get_base_dir()))
		var result := ResourceSaver.save(resource, staged, ResourceSaver.FLAG_COMPRESS if path.get_extension() == "res" else 0)
		if result == OK and uid != ResourceUID.INVALID_ID and path.get_extension() in ["tscn", "tres"]:
			result = EmberVoxelModelStore._set_staged_uid(staged, uid)
			if result == OK and EmberVoxelPrefab.resource_uid_from_header(staged) != uid: result = ERR_INVALID_DATA
		if result == OK:
			var restored := ResourceLoader.load(staged, "", ResourceLoader.CACHE_MODE_IGNORE)
			if restored == null or fingerprint(restored) != before: result = ERR_INVALID_DATA
		if result != OK: errors.append("roundtrip " + path + ": " + error_string(result)); continue
		var temporary := path + ".texture-stage.tmp"
		result = DirAccess.copy_absolute(ProjectSettings.globalize_path(staged), ProjectSettings.globalize_path(temporary))
		# Binary UID rewrite uses a res:// sibling, where engine rename works.
		if result == OK and uid != ResourceUID.INVALID_ID and path.get_extension() == "res": result = ResourceSaver.set_uid(temporary, uid)
		if result == OK: result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(temporary): DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		if result != OK: errors.append("publish " + path); continue
		var row := {"path": path, "before_bytes": original.size(), "after_bytes": FileAccess.get_file_as_bytes(path).size(), "contract": before, "textures": prepared.textures, "shared": prepared.shared, "created": prepared.created}
		rows.append(row); print("SHARED_TEXTURE_ASSET ", JSON.stringify(row))
	var report := {"apply": apply, "directory": directory, "rows": rows, "errors": errors, "passed": errors.is_empty()}
	FileAccess.open(output.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("SHARED_TEXTURE_PREPARATION ", JSON.stringify({"files": rows.size(), "errors": errors, "output": ProjectSettings.globalize_path(output)}))
	quit(0 if errors.is_empty() else 1)
func collect(path: String, files: Array[String]) -> void:
	for name in DirAccess.get_directories_at(path): collect(path.path_join(name), files)
	for name in DirAccess.get_files_at(path):
		if name.get_extension() in ["res", "tscn", "tres"]: files.append(path.path_join(name))
func fingerprint(resource: Resource) -> String:
	var digest := HashingContext.new(); digest.start(HashingContext.HASH_SHA256)
	if resource is PackedScene:
		var node: Node = resource.instantiate(); hash_node(node, digest); node.free()
	else: hash_value(resource, digest, {})
	return digest.finish().hex_encode()
func hash_node(node: Node, digest: HashingContext) -> void:
	digest.update(var_to_bytes([node.get_class(), node.name]))
	for property: Dictionary in node.get_property_list():
		var name: String = property.name
		if not int(property.usage) & PROPERTY_USAGE_STORAGE or name in ["owner", "scene_file_path"]: continue
		digest.update(name.to_utf8_buffer()); hash_value(node.get(name), digest, {})
	for child in node.get_children(): hash_node(child, digest)
func hash_value(value: Variant, digest: HashingContext, stack: Dictionary) -> void:
	if value is ImageTexture:
		var image: Image = value.get_image()
		digest.update(var_to_bytes(["ImageTexture", image.get_width(), image.get_height(), image.get_format(), image.has_mipmaps(), value.resource_name, value.resource_local_to_scene]))
		digest.update(image.get_data()); return
	if value is Script or value is Shader:
		digest.update(var_to_bytes([value.get_class(), value.resource_path])); return
	if value is Resource:
		digest.update(value.get_class().to_utf8_buffer())
		if stack.has(value.get_instance_id()): return
		stack[value.get_instance_id()] = true
		for property: Dictionary in value.get_property_list():
			var name: String = property.name
			if not int(property.usage) & PROPERTY_USAGE_STORAGE or name in ["resource_path", "resource_scene_unique_id"]: continue
			digest.update(name.to_utf8_buffer())
			var child: Variant = value.get(name)
			# Shader defaults come back as float32; text stores the shortest
			# decimal. Compare the actual GPU value, not double parser rounding.
			if value is ShaderMaterial and name.begins_with("shader_parameter/") and typeof(child) == TYPE_FLOAT:
				digest.update(PackedFloat32Array([child]).to_byte_array())
			else: hash_value(child, digest, stack)
		stack.erase(value.get_instance_id()); return
	if value is Array:
		digest.update(var_to_bytes(value.size()))
		for child: Variant in value: hash_value(child, digest, stack)
		return
	if value is Dictionary:
		var keys: Array = value.keys(); keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for key: Variant in keys: hash_value(key, digest, stack); hash_value(value[key], digest, stack)
		return
	digest.update(var_to_bytes(value))
