@tool
extends Resource

@export_group("Небо и окружение")
@export var environment: Environment
@export_group("Солнце")
@export var sun_rotation := Vector3(-42.0, -32.0, 0.0)
@export var sun_color := Color("#fff1d8")
@export_range(0.0, 4.0, 0.01) var sun_energy := 1.12
@export var sun_shadows := true
@export_group("Земля и трава")
@export var ground_tint := Color.WHITE
@export var grass_tint := Color("#73964b")
@export var grass_scene: PackedScene
@export_group("Вода")
@export var water_material: ShaderMaterial

func add_lighting(parent: Node3D) -> DirectionalLight3D:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = sun_rotation
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_enabled = sun_shadows
	parent.add_child(sun)
	return sun

func configure_terrain(terrain: Terrain3D, ocean_on: bool, level: float, bounds: Rect2, use_profile_grass: bool) -> void:
	var ground := terrain.assets.get_texture_asset(0)
	if ground != null:
		ground.albedo_color = ground_tint
	var grass := terrain.assets.get_mesh_asset(0)
	if grass != null and grass_scene != null and use_profile_grass:
		var range_m := grass.lod0_range
		var fade_m := grass.fade_margin
		grass.scene_file = grass_scene
		grass.lod0_range = range_m
		grass.fade_margin = fade_m
		var material := ShaderMaterial.new()
		material.shader = preload("res://world_look/grass_mesh.gdshader")
		material.set_shader_parameter("grass_tint", grass_tint)
		grass.material_override = material
	if not ocean_on or water_material == null:
		terrain.ocean_enabled = false
		return
	# Terrain3D also sets private clipmap uniforms on this material per map.
	var water := water_material.duplicate() as ShaderMaterial
	water.set_shader_parameter("sea_level", level)
	water.set_shader_parameter("_water_center", bounds.get_center())
	water.set_shader_parameter("_water_half_size", bounds.size * 0.5)
	terrain.ocean_material = water
	terrain.ocean_mesh_lods = 6
	terrain.ocean_vertex_spacing = 1.0
	terrain.ocean_cull_margin = maxf(6.0, absf(level) + 2.0)
	terrain.ocean_cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	terrain.ocean_enabled = true
