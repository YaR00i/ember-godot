@tool
extends RefCounted
## Writes the starting Terrain3D regions for the existing map creation dialog.

const Exploration := preload("res://scripts/ember_explore_scene.gd")
const Region := preload("res://scripts/ember_region.gd")
const ConnectedWater := preload("res://world_look/ember_connected_water.gd")
const GrassBinding := preload("res://world_look/terrain3d_grass_colors.gd")
const MEADOW_LIBRARY := "res://world_look/meadow/nature_terrain_assets.tres"
const MeadowShader := preload("res://world_look/upstream/malido_grass/island_grass.gdshader")
const MeadowCollider := preload("res://prefabs/nature/scatter_collision.tscn")
const MEADOW_PRESET := "res://world_look/meadow/scatter_profiles/meadow.tres"
const Daylight := preload("res://world_look/daylight.tscn")
const WaterShader := preload("res://world_look/water.gdshader")
const REGION_SIZE := 256
const CONTROL_HOLE := 4
const CELLS_PER_METRE := EmberTerrainPilotResource.CELLS_PER_BLOCK


static func create(source: EmberTerrainPilotResource, id: String, path: String, directory: String) -> Error:
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(directory): return ERR_ALREADY_EXISTS
	if DirAccess.make_dir_recursive_absolute(directory) != OK: return ERR_CANT_CREATE
	var tree := Engine.get_main_loop() as SceneTree
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.vertex_spacing = 1.0
	terrain.region_size = REGION_SIZE
	terrain.free_editor_textures = false
	terrain.top_level = true
	terrain.material = Terrain3DMaterial.new()
	terrain.material.world_background = 0
	terrain.assets = load(MEADOW_LIBRARY) as Terrain3DAssets
	terrain.set_script(GrassBinding)
	terrain.set("grass_color_shader", MeadowShader)
	terrain.set("nature_meadow_enabled", true)
	tree.root.add_child(terrain)
	var water_height := 0
	for level: int in source.water_levels: water_height = maxi(water_height, level)
	var size := Vector2i(source.width / float(CELLS_PER_METRE), source.depth / float(CELLS_PER_METRE))
	var count := await _fill_regions(terrain, source, size, tree)
	terrain.data.save_directory(directory)
	if count != _saved_regions(directory):
		terrain.free()
		_remove_created_regions(directory)
		return ERR_CANT_CREATE
	tree.root.remove_child(terrain)
	terrain.data_directory = directory
	var ocean := ShaderMaterial.new()
	ocean.shader = WaterShader
	ocean.set_shader_parameter("terrain_clipmap", true)
	ocean.set_shader_parameter("sea_level", float(water_height) / CELLS_PER_METRE)
	var half := Vector2(size) * 0.5
	ocean.set_shader_parameter("_water_center", half)
	ocean.set_shader_parameter("_water_half_size", half)
	terrain.ocean_material = ocean
	terrain.ocean_enabled = water_height > 0
	terrain.ocean_mesh_lods = 6

	var center_sample := floori(source.width * 0.5) + floori(source.depth * 0.5) * source.width
	var height_at_start := float(source.heights[center_sample]) / CELLS_PER_METRE
	var root := _scene(id, terrain, size, height_at_start, float(water_height) / CELLS_PER_METRE)
	var packed := PackedScene.new()
	var result := packed.pack(root)
	root.free()
	if result == OK and FileAccess.file_exists(path): result = ERR_ALREADY_EXISTS
	if result == OK: result = ResourceSaver.save(packed, path)
	if result != OK: _remove_created_regions(directory)
	return result


static func _fill_regions(terrain: Terrain3D, source: EmberTerrainPilotResource, size: Vector2i, tree: SceneTree) -> int:
	var regions := Vector2i(ceili(float(size.x + 1) / REGION_SIZE), ceili(float(size.y + 1) / REGION_SIZE))
	var heights_source := source.heights
	var materials := source.top_materials
	for rz in regions.y:
		for rx in regions.x:
			var height_data := PackedByteArray()
			height_data.resize(REGION_SIZE * REGION_SIZE * 4)
			var control_data := height_data.duplicate()
			var begin := Vector2i(rx, rz) * REGION_SIZE
			for z in REGION_SIZE:
				for x in REGION_SIZE:
					var world := begin + Vector2i(x, z)
					var data_index := (x + z * REGION_SIZE) * 4
					if world.x > size.x or world.y > size.y:
						control_data.encode_u32(data_index, CONTROL_HOLE)
						continue
					var source_x := mini(world.x * CELLS_PER_METRE, source.width - 1)
					var source_z := mini(world.y * CELLS_PER_METRE, source.depth - 1)
					var index := source_x + source_z * source.width
					height_data.encode_float(data_index, float(heights_source[index]) / CELLS_PER_METRE)
					var texture := 1 if materials[index] == 3 else 0
					control_data.encode_u32(data_index, texture << 27)
			var maps: Array[Image] = [
				Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, height_data),
				Image.create_from_data(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF, control_data), null]
			terrain.data.import_images(maps, Vector3(begin.x, 0.0, begin.y))
			await tree.process_frame
	return regions.x * regions.y


static func _scene(id: String, terrain: Terrain3D, size: Vector2i, height_at_start: float, sea_level: float) -> Node3D:
	var root := Node3D.new()
	root.name = "EmberLocation"
	root.set_script(Exploration)
	root.set("map_id", id)
	root.set("starting_controlled_hero", "mira")
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.map_id = id
	map.imported_tile_size = 1.0
	map.hydrate_legacy_regions = false
	map.camera_look_height = 0.75
	_owned(root, map, root)
	var props := Node3D.new()
	props.name = "Props"
	_owned(map, props, root)
	_owned(map, terrain, root)
	map.authored_terrain3d = terrain
	_add_meadow(map, root, size, height_at_start, sea_level)
	var regions := Node3D.new()
	regions.name = "Regions"
	_owned(map, regions, root)
	var marker := Area3D.new()
	marker.name = "Spawn"
	marker.set_script(Region)
	marker.set("region_id", id + "_start")
	marker.set("map_id", id)
	marker.set("kind", "player_start")
	var center := Vector2(size) * 0.5
	marker.position = Vector3(center.x, height_at_start + 0.2, center.y)
	_owned(regions, marker, root)
	var lighting := Daylight.instantiate()
	_owned(root, lighting, root)
	terrain.light_target = lighting.get_node("Sun")
	var water := ConnectedWater.new()
	water.name = "ConnectedWater"
	water.map = map
	water.sea_wave_wrap_coast = terrain.ocean_enabled
	water.prepared_water_path = terrain.data_directory.path_join("prepared_water.res")
	_owned(root, water, root)
	var canvas := CanvasLayer.new()
	canvas.name = "CanvasLayer"
	_owned(root, canvas, root)
	var hud := Label.new()
	hud.name = "Gate"
	hud.position = Vector2(14, 14)
	_owned(canvas, hud, root)
	return root


static func _add_meadow(map: Node3D, root: Node3D, size: Vector2i, height: float, sea_level: float) -> void:
	var scatter := TerrainScatter.new()
	scatter.name = "TerrainScatter"
	scatter.terrain_path = NodePath("../Terrain3D")
	scatter.auto_update = false
	scatter.scatter_on_ready = false
	_owned(map, scatter, root)
	var area := TerrainArea.new()
	area.name = "Луг, рощи и камни"
	area.edge_falloff = 1.25
	var minimum := sea_level + 0.18 if sea_level > 0.0 else -100.0
	area.set_meta(&"ember_scatter_min_height", minimum)
	var profile := (load(MEADOW_PRESET) as ScatterProfile).duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as ScatterProfile
	for layer: ScatterLayer in profile.layers:
		layer.height_min = minimum
	area.profile = profile
	var outline := Curve3D.new()
	outline.add_point(Vector3(0, height, 0))
	outline.add_point(Vector3(size.x, height, 0))
	outline.add_point(Vector3(size.x, height, size.y))
	outline.add_point(Vector3(0, height, size.y))
	outline.closed = true
	area.curve = outline
	_owned(scatter, area, root)
	var collision := MeadowCollider.instantiate()
	_owned(scatter, collision, root)


static func _owned(parent: Node, child: Node, root: Node) -> void:
	parent.add_child(child)
	child.owner = root


static func _saved_regions(directory: String) -> int:
	return Array(DirAccess.get_files_at(directory)).filter(func(name: String): return name.begins_with("terrain3d_") and name.ends_with(".res")).size()


static func _remove_created_regions(directory: String) -> void:
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("terrain3d_") and name.ends_with(".res"):
			DirAccess.remove_absolute(directory.path_join(name))
	DirAccess.remove_absolute(directory)
