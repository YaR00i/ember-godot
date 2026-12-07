@tool
extends RefCounted

const MEADOW_LIBRARY := "res://world_look/meadow/terrain_assets.tres"
const WaterShader := preload("res://world_look/water.gdshader")


static func apply_plants(terrain: Terrain3D) -> void:
	if not is_instance_valid(terrain) or terrain.assets == null: return
	if terrain.has_method("uses_prepared_meadow") and terrain.uses_prepared_meadow(): return
	var plants: Array[Terrain3DMeshAsset] = terrain.assets.get_mesh_list()
	var names := {}
	for plant in plants:
		if plant != null: names[plant.name] = true
	var meadow := load(MEADOW_LIBRARY) as Terrain3DAssets
	var library := meadow.get_mesh_list()
	var added := false
	for plant in library:
		if plant == null or names.has(plant.name): continue
		var copy := plant.duplicate(true) as Terrain3DMeshAsset
		copy.id = plants.size()
		plants.append(copy)
		names[copy.name] = true
		added = true
	if added:
		var assets := terrain.assets.duplicate() as Terrain3DAssets
		assets.resource_local_to_scene = true
		assets.set_mesh_list(plants)
		terrain.assets = assets


static func make_water(region_bounds: Rect2, level: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WaterShader
	material.set_shader_parameter("terrain_clipmap", true)
	material.set_shader_parameter("sea_level", level)
	material.set_shader_parameter("_water_center", region_bounds.get_center())
	material.set_shader_parameter("_water_half_size", region_bounds.size * 0.5)
	return material
