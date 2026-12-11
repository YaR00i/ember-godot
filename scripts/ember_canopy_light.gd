extends Node3D
## Local densities at authored oak canopies. Forward+ lights and shadows them.
const SHAFTS := preload("res://shaders/ember_canopy_light.gdshader")

var _map: EmberMapLoader
var _sun: DirectionalLight3D
var _volumes: Array[FogVolume] = []
var _light_direction := Vector3.ZERO
var _fog_tint := Color.TRANSPARENT
var _density := -1.0


func setup(map: EmberMapLoader, sources: Array[NodePath]) -> void:
	_map = map
	_sun = map.world_sun_node()
	for path: NodePath in sources:
		var visual := map.get_node_or_null(path) as MeshInstance3D
		if visual == null or visual.mesh == null: continue
		var bounds := visual.global_transform * visual.mesh.get_aabb()
		var height := bounds.size.y
		var center := bounds.get_center()
		var haze := FogVolume.new()
		haze.name = str(visual.get_parent().name) + "_Light"
		haze.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		haze.size = Vector3(bounds.size.x + 30.0, height + 1.5, bounds.size.z + 30.0)
		var material := ShaderMaterial.new()
		material.shader = SHAFTS
		material.set_shader_parameter("canopy_center", Vector3(center.x, bounds.position.y + height * 0.73, center.z))
		material.set_shader_parameter("canopy_ground", bounds.position.y)
		material.set_shader_parameter("shaft_span", minf(bounds.size.x, bounds.size.z) * 0.48)
		material.set_shader_parameter("shaft_reach", clampf(height * 2.75, 8.0, 18.0))
		haze.material = material
		add_child(haze)
		haze.global_position = center
		_volumes.append(haze)
	_process(0.0)


func _process(_delta: float) -> void:
	if not is_instance_valid(_sun) or not is_instance_valid(_map): return
	var world := _map.world_environment_node()
	if world == null or world.environment == null: return
	var direction := _sun.global_basis.z.normalized()
	var tint := _map.volumetric_fog_albedo
	var environment := world.environment
	var weight := smoothstep(0.055, 0.16, direction.y) * smoothstep(0.19, 0.45, _sun.light_energy)
	var density := minf(0.22, _map.volumetric_fog_density_m * 56.0) * weight if environment.volumetric_fog_enabled else 0.0
	if direction.is_equal_approx(_light_direction) and tint == _fog_tint and is_equal_approx(density, _density): return
	_light_direction = direction
	_fog_tint = tint
	_density = density
	for volume in _volumes:
		volume.visible = density > 0.001
		if not volume.visible: continue
		var material := volume.material as ShaderMaterial
		material.set_shader_parameter("sun_direction", direction)
		material.set_shader_parameter("fog_tint", tint)
		material.set_shader_parameter("shaft_density", density)
