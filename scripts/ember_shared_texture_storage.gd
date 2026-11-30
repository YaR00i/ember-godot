@tool
extends RefCounted
## Publication-time storage only. Runtime uses the ordinary ResourceLoader.
## Static sampler declarations permit sharing; other large textures retain
## their owning asset's identity, including live-editable lookup tables.
const DIRECTORY := "res://content/generated/textures"
const MIN_PRIVATE_BYTES := 65536
const STATIC_META := "ember_static_texture"

static func prepare(resource: Resource, owner_path: String, static_samplers: Dictionary = {}, directory := "") -> Dictionary:
	if resource == null or owner_path.is_empty(): return {"error": ERR_INVALID_PARAMETER, "textures": 0, "shared": 0, "created": 0, "changed": 0}
	if directory.is_empty():
		directory = owner_path.get_base_dir().path_join("_textures") if owner_path.begins_with("user://") else DIRECTORY
	var state := {"error": OK, "textures": 0, "shared": 0, "created": 0, "changed": 0, "owner": owner_path,
		"directory": directory, "samplers": static_samplers, "seen": {}, "replacements": {}, "permissions": {}, "collecting": true}
	# A texture may alias both a declared artwork sampler and an editable field.
	# Sharing is allowed only when every binding agrees that it is immutable.
	_visit(resource, state, "root", true)
	state.seen.clear(); state.collecting = false
	_visit(resource, state, "root", true)
	return {"error": state.error, "textures": state.textures, "shared": state.shared, "created": state.created, "changed": state.changed}

static func _visit(value: Variant, state: Dictionary, trail: String, is_root := false, static_sampler := false) -> Variant:
	if state.error != OK: return value
	if value is ImageTexture:
		return _texture(value, state, trail, static_sampler)
	if value is Resource:
		var path: String = value.resource_path
		# External dependencies are published by their own save transaction.
		if not is_root and not path.is_empty() and not "::" in path: return value
		if state.seen.has(value.get_instance_id()): return value
		state.seen[value.get_instance_id()] = true
		for property: Dictionary in value.get_property_list():
			if not int(property.usage) & PROPERTY_USAGE_STORAGE: continue
			var name: String = property.name
			if name in ["resource_path", "script"]: continue
			var child: Variant = value.get(name)
			if not child is Resource and not child is Array and not child is Dictionary: continue
			var immutable := false
			if value is ShaderMaterial and value.shader != null:
				immutable = name.trim_prefix("shader_parameter/") in state.samplers.get(value.shader.resource_path, [])
			var prepared: Variant = _visit(child, state, trail + "/" + name, false, immutable)
			if not state.collecting: value.set(name, prepared)
		return value
	if value is Array:
		var result: Array = value.duplicate()
		for index in result.size(): result[index] = _visit(result[index], state, trail + "/" + str(index))
		return result
	if value is Dictionary:
		var result: Dictionary = value.duplicate()
		for key: Variant in result: result[key] = _visit(result[key], state, trail + "/" + str(key))
		return result
	return value

static func _texture(texture: ImageTexture, state: Dictionary, trail: String, static_sampler: bool) -> ImageTexture:
	var managed := texture.resource_path.begins_with(state.directory + "/")
	if not texture.resource_path.is_empty() and not "::" in texture.resource_path and not managed: return texture
	var identity := texture.get_instance_id()
	var declared_static := (static_sampler or bool(texture.get_meta(STATIC_META, false)) or (managed and texture.resource_path.get_file().begins_with("shared-"))) and not texture.resource_local_to_scene
	if state.collecting:
		state.permissions[identity] = bool(state.permissions.get(identity, true)) and declared_static
		return texture
	if state.replacements.has(identity): return state.replacements[identity]
	var image := texture.get_image()
	if image == null or image.is_empty():
		state.error = ERR_INVALID_DATA
		return texture
	var shared := bool(state.permissions.get(identity, false))
	if not shared and image.get_data_size() < MIN_PRIVATE_BYTES: return texture
	var metadata := {}
	for key: StringName in texture.get_meta_list():
		if str(key) != STATIC_META: metadata[key] = texture.get_meta(key)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([image.get_width(), image.get_height(), image.get_format(), image.has_mipmaps(),
		texture.resource_name, texture.resource_local_to_scene, metadata]))
	digest.update(image.get_data())
	# Private payloads are versioned too, but never merged across owners/bindings.
	if not shared: digest.update((state.owner + ":" + trail).to_utf8_buffer())
	var path: String = state.directory.path_join(("shared-" if shared else "owned-") + digest.finish().hex_encode() + ".res")
	if not FileAccess.file_exists(path):
		var copy := texture.duplicate() as ImageTexture
		copy.resource_path = ""
		if copy.has_meta(STATIC_META): copy.remove_meta(STATIC_META)
		state.error = _publish(copy, path)
		if state.error != OK: return texture
		state.created += 1
	var saved := ResourceLoader.load(path, "ImageTexture") as ImageTexture
	if saved == null:
		state.error = ERR_FILE_CORRUPT
		return texture
	state.replacements[identity] = saved
	if texture.resource_path != path: state.changed += 1
	state.textures += 1
	if shared: state.shared += 1
	return saved

static func _publish(texture: ImageTexture, path: String) -> Error:
	var staging := "user://ember-texture-staging/%d-%d.res" % [OS.get_process_id(), Time.get_ticks_usec()]
	var result := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(staging.get_base_dir()))
	if result != OK: return result
	result = ResourceSaver.save(texture, staging, ResourceSaver.FLAG_COMPRESS)
	if result == OK: result = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var temporary := path + ".%d.tmp" % Time.get_ticks_usec()
	if result == OK: result = DirAccess.copy_absolute(ProjectSettings.globalize_path(staging), ProjectSettings.globalize_path(temporary))
	if result == OK and path.begins_with("res://"): result = ResourceSaver.set_uid(temporary, ResourceUID.create_id())
	if result == OK: result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if FileAccess.file_exists(temporary): DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	if not Engine.is_editor_hint(): DirAccess.remove_absolute(ProjectSettings.globalize_path(staging))
	return result
