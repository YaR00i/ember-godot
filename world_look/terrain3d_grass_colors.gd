@tool
extends Terrain3D
## Give grass shaders access to the color map of their own Terrain3D node.

const MALIDO_SHADER_PATH := "res://world_look/upstream/malido_grass/island_grass.gdshader"
const LEGACY_COLOR_SHADERS := [
	"res://world_look/quarry_meadow_grass.gdshader",
	"res://world_look/meadow/island_grass.gdshader",
	"res://world_look/meadow/grass_zones.gdshader",
]
@export var grass_color_shader: Shader
@export var nature_meadow_enabled := false
@export_range(-180.0, 180.0, 0.1) var meadow_wind_heading := -26.565051:
	set(value):
		meadow_wind_heading = value
		_refresh_nature_grass()
@export_range(0.0, 1.0, 0.01) var meadow_wind_strength := 0.23:
	set(value):
		meadow_wind_strength = value
		_refresh_nature_grass()
@export_range(0.0, 0.8, 0.01) var meadow_wind_speed := 0.13:
	set(value):
		meadow_wind_speed = value
		_refresh_nature_grass()
@export_range(0.0, 2.0, 0.01) var meadow_pigment_strength := 1.0:
	set(value):
		meadow_pigment_strength = value
		_refresh_nature_grass()
@export_range(0.0, 1.0, 0.01) var meadow_ground_blend := 0.0:
	set(value):
		meadow_ground_blend = value
		_refresh_nature_grass()
@export_range(0.0, 1.0, 0.01) var meadow_patch_strength := 1.0:
	set(value):
		meadow_patch_strength = value
		_refresh_nature_grass()
@export_range(-1.0, 1.0, 0.01) var meadow_color_warmth := 0.0:
	set(value):
		meadow_color_warmth = value
		_refresh_nature_grass()
@export_range(0.0, 1.0, 0.01) var tree_foliage_detail := 0.38:
	set(value):
		tree_foliage_detail = clampf(value, 0.0, 1.0)
		if nature_meadow_enabled and is_inside_tree():
			RenderingServer.global_shader_parameter_set(&"ember_tree_foliage_detail", tree_foliage_detail)
var _nature_grass := {}
var _nature_leader_position := Vector3.INF
var _grass_colors: ColorBinding
var _authored_ground_blend := {}


func _enter_tree() -> void:
	if nature_meadow_enabled:
		RenderingServer.global_shader_parameter_set(&"ember_tree_foliage_detail", tree_foliage_detail)
		_bind_nature_materials()
	_refresh_nature_grass()
	set_process(not Engine.is_editor_hint() and not _nature_grass.is_empty())
	_connect_grass_colors.call_deferred()


func uses_prepared_meadow() -> bool:
	return nature_meadow_enabled


func _bind_nature_materials() -> void:
	for asset: Terrain3DMeshAsset in assets.get_mesh_list():
		if asset == null: continue
		var material := asset.material_override as ShaderMaterial
		if material != null and material.shader != null and material.shader.resource_path == MALIDO_SHADER_PATH:
			_nature_grass[asset.id] = material
			var authored_blend = material.get_shader_parameter("meadow_ground_blend")
			_authored_ground_blend[asset.id] = authored_blend if authored_blend is float else 0.0


func _refresh_nature_grass() -> void:
	var wind := Vector2.from_angle(deg_to_rad(meadow_wind_heading)) * sqrt(1.25)
	for id: int in _nature_grass:
		var material: ShaderMaterial = _nature_grass[id]
		var asset := assets.get_mesh_asset(id)
		var patch_strength := meadow_patch_strength if asset.get_meta(&"ember_meadow_patches", false) else 0.0
		material.set_shader_parameter("meadow_patch_strength", patch_strength)
		material.set_shader_parameter("meadow_color_warmth", meadow_color_warmth)
		material.set_shader_parameter("wind_direction", Vector3(wind.x, -0.7, wind.y))
		material.set_shader_parameter("wind_strength", meadow_wind_strength)
		material.set_shader_parameter("wind_noise_speed", meadow_wind_speed)
		material.set_shader_parameter("meadow_pigment_strength", meadow_pigment_strength)
		material.set_shader_parameter("meadow_ground_blend",
			clampf(_authored_ground_blend[id] + meadow_ground_blend, 0.0, 1.0))


func _process(_delta: float) -> void:
	var leader := get_clipmap_target()
	if not is_instance_valid(leader) or _nature_leader_position == leader.global_position: return
	_nature_leader_position = leader.global_position
	for material: ShaderMaterial in _nature_grass.values():
		material.set_shader_parameter("player_position", _nature_leader_position)


func _exit_tree() -> void:
	_grass_colors = null


func _connect_grass_colors() -> void:
	if is_inside_tree() and _grass_colors == null and data != null:
		_grass_colors = ColorBinding.new(self)


class ColorBinding extends RefCounted:
	var _terrain: WeakRef
	var _assets: Terrain3DAssets

	func _init(terrain: Terrain3D) -> void:
		_terrain = weakref(terrain)
		terrain.data.maps_changed.connect(_refresh_colors)
		terrain.assets_changed.connect(_connect_assets)
		_connect_assets()

	func matches(terrain: Terrain3D) -> bool:
		return _terrain.get_ref() == terrain

	func _connect_assets() -> void:
		var terrain := _terrain.get_ref() as Terrain3D
		if not is_instance_valid(terrain):
			return
		if terrain.assets != _assets:
			if _assets != null:
				_assets.meshes_changed.disconnect(_refresh_colors)
			_assets = terrain.assets
			if _assets != null:
				_assets.meshes_changed.connect(_refresh_colors)
		_refresh_colors()

	func _refresh_colors() -> void:
		var terrain := _terrain.get_ref() as Terrain3D
		if not is_instance_valid(terrain) or not terrain.is_inside_tree() or _assets == null:
			return
		var alternate := terrain.get("grass_color_shader") as Shader
		var colors := terrain.data.get_color_maps_rid()
		var region_map := terrain.data.get_region_map()
		var ready := colors.is_valid() and region_map.size() == 1024 and not terrain.data.get_region_locations().is_empty()
		for asset: Terrain3DMeshAsset in _assets.get_mesh_list():
			if asset == null:
				continue
			var grass := asset.material_override as ShaderMaterial
			if grass == null or grass.shader == null:
				continue
			var shader_path := grass.shader.resource_path
			if grass.shader != alternate and shader_path != MALIDO_SHADER_PATH and shader_path not in LEGACY_COLOR_SHADERS:
				continue
			var material_rid := grass.get_rid()
			# Keep renderer bindings out of the saved material and its Undo history.
			RenderingServer.material_set_param(material_rid, &"_terrain_colors_bound", ready)
			if ready:
				RenderingServer.material_set_param(material_rid, &"_terrain_colors", colors)
				RenderingServer.material_set_param(material_rid, &"_terrain_region_map", region_map)
				RenderingServer.material_set_param(material_rid, &"_terrain_region_size", float(terrain.region_size))
				RenderingServer.material_set_param(material_rid, &"_terrain_vertex_spacing", terrain.vertex_spacing)
