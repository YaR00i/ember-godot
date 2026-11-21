@tool
extends Terrain3D
## Give grass shaders access to the color map of their own Terrain3D node.

const GRASS_SHADER := preload("res://world_look/quarry_meadow_grass.gdshader")
const ISLAND_SHADER := preload("res://world_look/meadow/island_grass.gdshader")
const MEADOW_SHADER := preload("res://world_look/meadow/grass_zones.gdshader")

@export var grass_color_shader: Shader
var _grass_colors: ColorBinding


func _enter_tree() -> void:
	_connect_grass_colors.call_deferred()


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
			if grass.shader not in [GRASS_SHADER, ISLAND_SHADER, MEADOW_SHADER, alternate]:
				continue
			var material_rid := grass.get_rid()
			# Keep renderer bindings out of the saved material and its Undo history.
			RenderingServer.material_set_param(material_rid, &"_terrain_colors_bound", ready)
			if ready:
				RenderingServer.material_set_param(material_rid, &"_terrain_colors", colors)
				RenderingServer.material_set_param(material_rid, &"_terrain_region_map", region_map)
				RenderingServer.material_set_param(material_rid, &"_terrain_region_size", float(terrain.region_size))
				RenderingServer.material_set_param(material_rid, &"_terrain_vertex_spacing", terrain.vertex_spacing)
