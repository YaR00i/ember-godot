extends RefCounted
## Runtime wall finish overrides for the occupied house.

const SHADER := preload("res://shaders/ember_wall_character_cutout.gdshader")
const GLASS_SHADER := preload("res://shaders/ember_wall_glass_cutout.gdshader")
const HeroScale := preload("res://scripts/ember_exploration_hero_scale.gd")
const MAX_ACTORS := 4

var _materials: Dictionary[Material, ShaderMaterial] = {}
var _mesh_overrides: Dictionary[MeshInstance3D, Material] = {}
var _surface_overrides: Dictionary[MeshInstance3D, Dictionary] = {}
var _box_sizes: Dictionary[MeshInstance3D, Variant] = {}


func include(meshes: Array) -> void:
	for node in meshes:
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null: continue
		if mesh.material_override != null:
			var replacement := _material(mesh.material_override)
			if replacement != null and not _mesh_overrides.has(mesh):
				_mesh_overrides[mesh] = mesh.material_override
				mesh.material_override = replacement
				_set_box_size(mesh)
			continue
		for surface in mesh.mesh.get_surface_count():
			var replacement := _material(mesh.get_active_material(surface))
			if replacement == null: continue
			if not _surface_overrides.has(mesh): _surface_overrides[mesh] = {}
			_surface_overrides[mesh][surface] = mesh.get_surface_override_material(surface)
			mesh.set_surface_override_material(surface, replacement)
			_set_box_size(mesh)


func _set_box_size(mesh: MeshInstance3D) -> void:
	var box := mesh.mesh as BoxMesh
	if box == null or _box_sizes.has(mesh): return
	_box_sizes[mesh] = mesh.get_instance_shader_parameter(&"wall_half_size")
	mesh.set_instance_shader_parameter(&"wall_half_size", box.size * 0.5)


func set_actors(actors: Array[Node3D], tile_size: float) -> void:
	var points := PackedVector4Array()
	for actor in actors:
		var hero_id: String = actor.controlled_hero_id if actor is EmberPlayer else str(actor.get_meta("hero_id", ""))
		var center := actor.global_position + Vector3.UP * HeroScale.height(hero_id, tile_size) * 0.55
		points.append(Vector4(center.x, center.y, center.z, tile_size * 0.58))
		if points.size() == MAX_ACTORS: break
	points.resize(MAX_ACTORS)
	for material: ShaderMaterial in _materials.values():
		if material != null: material.set_shader_parameter(&"actors", points)


func restore() -> void:
	for mesh in _box_sizes:
		if is_instance_valid(mesh): mesh.set_instance_shader_parameter(&"wall_half_size", _box_sizes[mesh])
	_box_sizes.clear()
	for mesh in _mesh_overrides:
		if is_instance_valid(mesh): mesh.material_override = _mesh_overrides[mesh]
	for mesh in _surface_overrides:
		if not is_instance_valid(mesh): continue
		for surface in _surface_overrides[mesh]:
			mesh.set_surface_override_material(surface, _surface_overrides[mesh][surface])
	_mesh_overrides.clear()
	_surface_overrides.clear()
	_materials.clear()


func _material(source: Material) -> ShaderMaterial:
	if not source is StandardMaterial3D: return null
	if _materials.has(source): return _materials[source]
	var standard := source as StandardMaterial3D
	var glass := standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	if (not glass and standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED) \
			or standard.cull_mode != BaseMaterial3D.CULL_BACK:
		_materials[source] = null
		return null
	var material := ShaderMaterial.new()
	material.shader = GLASS_SHADER if glass else SHADER
	material.set_shader_parameter(&"wall_color", standard.albedo_color)
	if standard.albedo_texture != null: material.set_shader_parameter(&"wall_texture", standard.albedo_texture)
	material.set_shader_parameter(&"texture_scale", standard.uv1_scale)
	material.set_shader_parameter(&"texture_offset", standard.uv1_offset)
	material.set_shader_parameter(&"world_triplanar", standard.uv1_triplanar and standard.uv1_world_triplanar)
	material.set_shader_parameter(&"triplanar_sharpness", standard.uv1_triplanar_sharpness)
	material.set_shader_parameter(&"vertex_color", standard.vertex_color_use_as_albedo)
	material.set_shader_parameter(&"wall_roughness", standard.roughness)
	material.set_shader_parameter(&"wall_specular", standard.metallic_specular)
	material.set_shader_parameter(&"wall_metallic", standard.metallic)
	_materials[source] = material
	return material
