extends RefCounted
## Render copies of compatible static details within one authored module.
## The editor, module hierarchy and physical bodies retain their source nodes.
const PLOT := &"_ember_construction_plot"
const VERTEX_LIMIT := 4096
const FRAME_BUDGET_US := 1200

var _props: Node
var _pending: Array[WeakRef] = []
var _material_keys: Dictionary = {}
var _meshes: Dictionary = {}
var source_draws := 0
var derived_draws := 0


func bind(props: Node) -> void:
	_props = props
	for body: StaticBody3D in props.find_children("*", "StaticBody3D", true, false):
		admit(body)


func admit(body: StaticBody3D) -> void:
	if not is_instance_valid(_props) or not _props.is_ancestor_of(body): return
	var parent: Node = body
	while parent != _props:
		if parent.get_script() != null: return
		if parent.has_meta(PLOT):
			_pending.append(weakref(body))
			return
		parent = parent.get_parent()


func publish() -> void:
	if _pending.is_empty(): return
	var end := Time.get_ticks_usec() + FRAME_BUDGET_US
	while not _pending.is_empty():
		var body := _pending.pop_back().get_ref() as StaticBody3D
		if is_instance_valid(body) and _props.is_ancestor_of(body):
			_batch_body(body)
		if Time.get_ticks_usec() >= end: return


func _batch_body(body: StaticBody3D) -> void:
	var groups := {}
	for child in body.get_children():
		var source := child as MeshInstance3D
		if source == null or not _static_visual(source): continue
		var material := source.get_active_material(0) as StandardMaterial3D
		if not _static_material(material): continue
		var key := [_material_key(material), source.layers, source.cast_shadow, source.gi_mode,
			source.gi_lightmap_scale, source.lod_bias, source.mesh.surface_get_format(0) if source.mesh is ArrayMesh else Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_INDEX]
		if not groups.has(key): groups[key] = []
		groups[key].append(source)
	for group: Array in groups.values():
		var chunk: Array[MeshInstance3D] = []
		var vertices := 0
		for source: MeshInstance3D in group:
			var count := (source.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if count > VERTEX_LIMIT: continue
			if vertices + count > VERTEX_LIMIT:
				_publish_group(body, chunk)
				chunk.clear()
				vertices = 0
			chunk.append(source)
			vertices += count
		_publish_group(body, chunk)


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


func _publish_group(body: StaticBody3D, sources: Array[MeshInstance3D]) -> void:
	if sources.size() < 2: return
	var first := sources[0]
	var material := first.get_active_material(0)
	var key := [material.get_instance_id()]
	for source in sources: key.append([source.mesh.get_instance_id(), source.transform])
	var combined: ArrayMesh = _meshes.get(key)
	if combined == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for source in sources: tool.append_from(source.mesh, 0, source.transform)
		tool.index()
		tool.set_material(material)
		combined = tool.commit()
		if combined == null or combined.get_surface_count() != 1: return
		_meshes[key] = combined
	var batch := MeshInstance3D.new()
	batch.mesh = combined
	batch.layers = first.layers
	batch.cast_shadow = first.cast_shadow
	batch.gi_mode = first.gi_mode
	batch.lod_bias = first.lod_bias
	batch.gi_lightmap_scale = first.gi_lightmap_scale
	body.add_child(batch, false, Node.INTERNAL_MODE_BACK)
	for source in sources: source.layers = 0
	source_draws += sources.size()
	derived_draws += 1
