@tool
extends RefCounted
## Render copies of compatible static details within one authored module.
## The editor, module hierarchy and physical bodies retain their source nodes.
const PLOT := &"_ember_construction_plot"
const SHARED_HOUSE := &"_ember_shared_house_outline"
const VERTEX_LIMIT := 4096
const CACHE_DIRECTORY := "res://content/world_terrains/prepared_construction"
const CACHE_VERSION := 1

var _material_keys: Dictionary = {}
var _mesh_signatures: Dictionary = {}
var _meshes: Dictionary = {}


static func cache_path(scene_path: String) -> String:
	return CACHE_DIRECTORY.path_join("%s-%s.res" % [
		scene_path.get_file().get_basename(), scene_path.sha256_text().substr(0, 12)])


static func bake_saved(scene_path: String) -> Error:
	var signature := FileAccess.get_sha256(scene_path)
	if signature.is_empty(): return ERR_FILE_NOT_FOUND
	var path := cache_path(scene_path)
	var previous := _read_cache(path)
	if previous != null and previous.get_meta(&"scene_signature", "") == signature and previous.get_meta(&"has_position_only_meshes", false):
		return OK
	var packed := ResourceLoader.load(scene_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null: return ERR_FILE_CORRUPT
	# Bake the saved document off-tree. Authoring previews, Undo and runtime nodes
	# never enter the derivative, even if another scene tab is currently active.
	var scene := packed.instantiate()
	var baker := new()
	var old_maps: Dictionary = previous.get_meta(&"maps", {}) if previous != null else {}
	var maps := {}
	for props in scene.find_children("Props", "Node3D", true, true):
		if not props.get_parent().has_method("native_terrain_node"): continue
		var relative := scene.get_path_to(props)
		var bodies := baker._bake_props(scene, props, old_maps.get(relative, {}))
		if not bodies.is_empty(): maps[relative] = bodies
	scene.free()
	if maps.is_empty() and previous == null: return OK
	if FileAccess.get_sha256(scene_path) != signature: return ERR_BUSY
	var derivative := Resource.new()
	derivative.set_meta(&"version", CACHE_VERSION)
	derivative.set_meta(&"scene_signature", signature)
	derivative.set_meta(&"has_position_only_meshes", true)
	derivative.set_meta(&"maps", maps)
	var error := DirAccess.make_dir_recursive_absolute(CACHE_DIRECTORY)
	if error != OK: return error
	var pending := path.get_basename() + ".%d.%d.pending.res" % [OS.get_process_id(), Time.get_ticks_usec()]
	error = ResourceSaver.save(derivative, pending, ResourceSaver.FLAG_COMPRESS)
	if error == OK:
		if FileAccess.get_sha256(scene_path) == signature:
			error = DirAccess.rename_absolute(pending, path)
		else:
			error = ERR_BUSY
	if error != OK and FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
	return error


static func _read_cache(path: String) -> Resource:
	if not ResourceLoader.exists(path): return null
	var derivative := ResourceLoader.load(path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	return derivative if derivative != null and derivative.get_meta(&"version", 0) == CACHE_VERSION else null


static func apply_saved(props: Node) -> void:
	var scene := props
	while scene != null and scene.scene_file_path.is_empty():
		scene = scene.get_parent()
	if scene == null: return
	var derivative := _read_cache(cache_path(scene.scene_file_path))
	if derivative == null or derivative.get_meta(&"scene_signature", "") != FileAccess.get_sha256(scene.scene_file_path): return
	var maps: Dictionary = derivative.get_meta(&"maps", {})
	var bodies: Dictionary = maps.get(scene.get_path_to(props), {})
	for relative: NodePath in bodies:
		var body := props.get_node_or_null(relative) as StaticBody3D
		if body != null and _construction_body(body, props):
			_apply_body(body, bodies[relative])


static func _construction_body(body: StaticBody3D, props: Node) -> bool:
	var parent: Node = body
	var construction := false
	while parent != props:
		if parent.get_script() != null or parent.has_meta(SHARED_HOUSE): return false
		construction = construction or parent.has_meta(PLOT)
		parent = parent.get_parent()
	return construction


func _bake_props(scene: Node, props: Node, previous: Dictionary) -> Dictionary:
	var bodies := {}
	for body: StaticBody3D in props.find_children("*", "StaticBody3D", true, true):
		if body.owner != scene or not _construction_body(body, props): continue
		var relative := props.get_path_to(body)
		var entries := _bake_body(scene, body, previous.get(relative, []))
		if not entries.is_empty(): bodies[relative] = entries
	return bodies


func _bake_body(scene: Node, body: StaticBody3D, previous: Array) -> Array:
	var groups := {}
	for child in body.get_children():
		var source := child as MeshInstance3D
		if source == null or source.owner != scene or not _static_visual(source): continue
		var material := source.get_active_material(0) as StandardMaterial3D
		if not _static_material(material): continue
		# External assets can change independently of the map. Render them directly.
		if not _stored_in_scene(source.mesh, scene) or not _stored_in_scene(material, scene): continue
		var key := [_material_key(material), source.layers, source.cast_shadow, source.gi_mode,
			source.gi_lightmap_scale, source.lod_bias, source.mesh.surface_get_format(0) if source.mesh is ArrayMesh else Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_INDEX]
		if not groups.has(key): groups[key] = []
		groups[key].append(source)
	var entries := []
	for group: Array in groups.values():
		var chunk: Array[MeshInstance3D] = []
		var vertices := 0
		for source: MeshInstance3D in group:
			var geometry := _mesh_signature(source.mesh)
			var count: int = geometry[0]
			if count > VERTEX_LIMIT: continue
			if vertices + count > VERTEX_LIMIT:
				_bake_group(chunk, previous, entries)
				chunk.clear()
				vertices = 0
			chunk.append(source)
			vertices += count
		_bake_group(chunk, previous, entries)
	return entries


static func _stored_in_scene(resource: Resource, scene: Node) -> bool:
	var path := resource.resource_path
	return path.is_empty() or (path.contains("::") and path.get_slice("::", 0) == scene.scene_file_path)


func _mesh_signature(mesh: Mesh) -> Array:
	var id := mesh.get_instance_id()
	if not _mesh_signatures.has(id):
		var arrays := mesh.surface_get_arrays(0)
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes(arrays))
		_mesh_signatures[id] = [arrays[Mesh.ARRAY_VERTEX].size(), digest.finish().hex_encode()]
	return _mesh_signatures[id]


func _static_visual(source: MeshInstance3D) -> bool:
	if not source.visible or source.layers == 0 or source.get_script() != null or source.get_child_count() != 0: return false
	if source.mesh == null or source.mesh.get_surface_count() != 1 or source.skin != null or source.get_blend_shape_count() != 0: return false
	if not (source.mesh is PrimitiveMesh or source.mesh is ArrayMesh): return false
	if source.mesh is ArrayMesh:
		if source.mesh.shadow_mesh != null or source.mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES: return false
		var format: int = source.mesh.surface_get_format(0)
		if format & (Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3 | Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS): return false
		var surfaces: Array = source.mesh.get("_surfaces")
		if surfaces.is_empty() or surfaces[0].has("lods"): return false
	if source.material_overlay != null or source.transparency != 0.0 or source.visibility_range_begin != 0.0 or source.visibility_range_end != 0.0: return false
	if source.top_level or not source.visibility_parent.is_empty() or source.ignore_occlusion_culling: return false
	if not source.transform.is_finite() or not source.basis.is_conformal() or source.basis.determinant() <= 0.0: return false
	if source.extra_cull_margin != 0.0 or source.custom_aabb != AABB() or source.sorting_offset != 0.0: return false
	return true


func _static_material(material: StandardMaterial3D) -> bool:
	if material == null or material.next_pass != null: return false
	if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or material.blend_mode != BaseMaterial3D.BLEND_MODE_MIX: return false
	if material.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or material.fixed_size: return false
	if material.uv1_triplanar or material.uv2_triplanar or material.grow or material.proximity_fade_enabled: return false
	return material.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED


func _material_key(material: StandardMaterial3D) -> Array:
	var id := material.get_instance_id()
	if not _material_keys.has(id):
		var values := []
		for property in material.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE and property.name != "resource_name":
				values.append([property.name, material.get(property.name)])
		_material_keys[id] = values
	return _material_keys[id]


func _bake_group(sources: Array[MeshInstance3D], previous: Array, entries: Array) -> void:
	if sources.size() < 2: return
	var source_names := PackedStringArray()
	var parts := []
	for source in sources:
		source_names.append(str(source.name))
		parts.append([_mesh_signature(source.mesh)[1], source.transform])
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(parts))
	var signature := digest.finish().hex_encode()
	for entry: Dictionary in previous:
		var prior_mesh := entry.get("mesh") as ArrayMesh
		if entry.get("signature") == signature and entry.get("sources") == source_names and prior_mesh != null and prior_mesh.shadow_mesh != null:
			entries.append(entry)
			return
	var combined: ArrayMesh = _meshes.get(signature)
	if combined == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for source in sources: tool.append_from(source.mesh, 0, source.transform)
		tool.index()
		# The batch uses the current authored material when attached at runtime.
		tool.set_material(null)
		combined = tool.commit()
		if combined == null or combined.get_surface_count() != 1: return
		combined.shadow_mesh = _make_shadow_mesh(combined)
		_meshes[signature] = combined
	entries.append({"signature": signature, "sources": source_names, "mesh": combined})


static func _make_shadow_mesh(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var welded := PackedVector3Array()
	var position_indices: Dictionary[Vector3, int] = {}
	var remap := PackedInt32Array()
	remap.resize(positions.size())
	for i in positions.size():
		var point := positions[i]
		if not position_indices.has(point):
			position_indices[point] = welded.size()
			welded.append(point)
		remap[i] = position_indices[point]
	for i in indices.size():
		indices[i] = remap[indices[i]]
	var shadow_arrays: Array = []
	shadow_arrays.resize(Mesh.ARRAY_MAX)
	shadow_arrays[Mesh.ARRAY_VERTEX] = welded
	shadow_arrays[Mesh.ARRAY_INDEX] = indices
	var shadow := ArrayMesh.new()
	shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shadow_arrays)
	return shadow


static func _apply_body(body: StaticBody3D, entries: Array) -> void:
	var batches: Node3D
	for entry: Dictionary in entries:
		var mesh := entry.get("mesh") as ArrayMesh
		var sources := _resolve_group(body, entry.get("sources", PackedStringArray()))
		if mesh == null or sources.size() < 2: continue
		var first := sources[0]
		if batches == null:
			batches = Node3D.new()
			batches.name = &"EmberConstructionBatches"
			body.add_child(batches, false, Node.INTERNAL_MODE_BACK)
		var batch := MeshInstance3D.new()
		batch.mesh = mesh
		batch.material_override = first.get_active_material(0)
		batch.layers = first.layers
		batch.cast_shadow = first.cast_shadow
		batch.gi_mode = first.gi_mode
		batch.lod_bias = first.lod_bias
		batch.gi_lightmap_scale = first.gi_lightmap_scale
		batches.add_child(batch)
		for source in sources: RenderingServer.instance_set_layer_mask(source.get_instance(), 0)


static func _resolve_group(body: StaticBody3D, names: PackedStringArray) -> Array[MeshInstance3D]:
	var sources: Array[MeshInstance3D] = []
	for source_name in names:
		var source := body.get_node_or_null(NodePath(source_name)) as MeshInstance3D
		if source == null or not source.visible or source.mesh == null:
			return []
		sources.append(source)
	return sources
