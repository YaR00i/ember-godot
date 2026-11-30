extends SceneTree
## Native regression for the floating, centre-height battle rectangles.
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const BattleView := preload("res://scenes/prototypes/combat_grid_3d_world.tscn")
const SurfaceGrid := preload("res://scripts/prototypes/ember_combat_surface_grid.gd")
var failures := 0

class Support extends Node3D:
	func surface_floor_sample(_point: Vector3) -> Dictionary:
		return {"solid": false}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	check_overlapping_river_water()
	root.size = Vector2i(1024, 768)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.look_at_from_position(Vector3(30, 48, 58), Vector3(20, 8, 16))
	camera.make_current()
	var map := EmberMapLoader.new()
	map.compact_ground_style = 1
	map.compact_terrain = terrain()
	scene.add_child(map)
	var projection := map._visual_surface_projection
	var deadline := Time.get_ticks_msec() + 30000
	while projection.pending_tile_count() > 0 and Time.get_ticks_msec() < deadline: await process_frame
	check(projection.pending_tile_count() == 0, "terrain prepared")
	if projection._tiles.is_empty():
		quit(1)
		return
	var key := Vector2i.ZERO
	var ground := projection._tiles[key].get_node("Ground") as MeshInstance3D
	var original_mesh := ground.mesh
	var original_lod := ground.lod_bias
	var source_heights := map.compact_terrain.heights.duplicate()
	var editor_material := ShaderMaterial.new()
	editor_material.shader = preload("res://shaders/ember_terrain_hover_grid.gdshader")
	var hover_keys: Array[Vector2i] = [key]
	var no_keys: Array[Vector2i] = []
	projection.set_editor_hover_overlay(editor_material, hover_keys)
	var editor_lod := ground.lod_bias
	var view := BattleView.instantiate() as EmberCombatGrid3DWorld
	view.existing_world_surface = true
	view.world_surface_floor = Callable(map, "surface_floor_sample")
	view.scale = Vector3.ONE * (4.0 / 1.2)
	view.position = Vector3(8, 0, 8)
	scene.add_child(view)
	var state := Grid.initial_state()
	state.units.clear()
	view.configure(state, "", "", Vector2i(-1, -1), false)
	camera.make_current()
	var overlay := view.get_node("CombatOverlays3D/WorldCellEdges")
	check(ground.material_overlay == overlay.material, "grid is drawn on actual ground")
	check(ground.mesh == original_mesh and ground.lod_bias == editor_lod, "overlay keeps the mesh and LOD")
	var far_ground := projection._tiles[Vector2i(1, 0)].get_node("Ground") as MeshInstance3D
	check(far_ground.material_overlay == null, "no extra grid pass outside the field")
	# A late solid support inherits the grid and restores an existing overlay.
	var prop := Support.new()
	var visual := MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = BoxMesh.new()
	visual.position = Vector3(18, 12, 18)
	var previous := StandardMaterial3D.new()
	visual.material_overlay = previous
	prop.add_child(visual)
	prop.add_to_group(&"ember_solid_surface")
	map.add_child(prop)
	await process_frame
	await process_frame
	check(visual.material_overlay != previous and visual.material_overlay.next_pass == previous, "late support preserves its prior overlay")
	# Exercise actual tile republication with the same fixture column values.
	projection.apply_heights(PackedInt32Array([0]), PackedInt32Array([source_heights[0]]))
	deadline = Time.get_ticks_msec() + 30000
	while projection.pending_tile_count() > 0 and Time.get_ticks_msec() < deadline: await process_frame
	ground = projection._tiles[key].get_node("Ground") as MeshInstance3D
	check(ground.material_overlay == overlay.material, "republished terrain keeps battle grid")
	for frame in 6: await process_frame
	await RenderingServer.frame_post_draw
	var with_grid := root.get_texture().get_image()
	with_grid.save_png("user://combat_grid_test_with.png")
	projection.set_battle_grid_overlay(null, Rect2())
	projection.set_editor_hover_overlay(null, no_keys)
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	var without_grid := root.get_texture().get_image()
	without_grid.save_png("user://combat_grid_test_without.png")
	print("GRID_TEST viewport=", root.get_visible_rect(), " image=", with_grid.get_size(), " origin=", overlay.grid_origin, " transform=", overlay.arena_transform)
	# X=12/16/20 are true boundaries, z crosses a smooth slope and a tile seam.
	for point in [Vector3(12, 0, 10), Vector3(16, 0, 14), Vector3(20, 0, 22), Vector3(24, 0, 18)]:
		var floor_sample: Dictionary = map.surface_floor_sample(point)
		check(floor_sample.get("solid", false), "floor at " + str(point))
		var pixel := Vector2i(camera.unproject_position(floor_sample.get("position", point)) * Vector2(with_grid.get_size()) / root.get_visible_rect().size)
		var difference := 0.0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var at := pixel + Vector2i(dx, dy)
				if at.x < 0 or at.y < 0 or at.x >= with_grid.get_width() or at.y >= with_grid.get_height(): continue
				var a := with_grid.get_pixelv(at)
				var b := without_grid.get_pixelv(at)
				difference = maxf(difference, Vector3(a.r-b.r, a.g-b.g, a.b-b.b).length())
		check(difference > 0.08, "grid follows real slope at " + str(point) + " difference=" + str(difference))
	for x in [15.8, 16.2]:
		var support: Dictionary = map.surface_floor_sample(Vector3(x, 0, 14))
		var picked := view.editor_pick_cell(camera, camera.unproject_position(support.position))
		check(picked == Vector2i(1 if x < 16.0 else 2, 1), "physics picking agrees with the visible grid boundary")
	projection.set_editor_hover_overlay(editor_material, hover_keys)
	projection.set_battle_grid_overlay(overlay.material, overlay._bounds)
	view.update_action_preview({"castCells": [Vector2i(1, 1)]}, "", Vector2i(-1, -1), Vector2i(-1, -1))
	check(overlay.material.get_shader_parameter("cell_colors").get_image().get_pixel(1, 1).a > 0.1, "preview uses the conforming surface overlay")
	check(not view.has_node("CombatOverlays3D/CombatOverlay_1_1"), "preview creates no floating cell plane")
	view.update_action_preview({}, "", Vector2i(-1, -1), Vector2i(-1, -1))
	check(overlay.material.get_shader_parameter("cell_colors").get_image().get_pixel(1, 1).a == 0.0, "cancelling preview clears surface colour")
	# The displayed obstacles are read from the same physical geometry as movement.
	var blocked := Vector2i(1, 1)
	var west := Vector2i(2, 1)
	var east := Vector2i(3, 1)
	var terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
	state["fieldGeometry"] = {
		"blocked": {blocked: true},
		"edges": {terrain.world_edge_key(west, east): true, terrain.world_edge_key(east, east + Vector2i.DOWN): true},
	}
	view.configure(state, "", "", Vector2i(-1, -1), false)
	var rebuilt := view.get_node("CombatOverlays3D/WorldCellEdges")
	check(ground.material_overlay == rebuilt.material, "reconfiguration installs one current grid")
	var obstacle_texture := rebuilt.material.get_shader_parameter("obstacle_cells") as ImageTexture
	check(obstacle_texture != null, "field obstacles are supplied to the projected grid")
	if obstacle_texture != null:
		var obstacle_image := obstacle_texture.get_image()
		check(Grid.is_blocked(state, blocked) and obstacle_image.get_pixelv(blocked).r == 1.0, "blocked slope cell receives a hatch")
		check(not Grid.is_blocked(state, west) and not Grid.is_blocked(state, east)
			and terrain.world_edge_blocked(state, west, east) and obstacle_image.get_pixelv(west).g == 1.0,
			"an impassable edge is marked without blocking either cell")
		check(obstacle_image.get_pixelv(east).b == 1.0 and obstacle_image.get_pixelv(Vector2i.ZERO) == Color.BLACK,
			"south edge is marked and unobstructed cells have no obstruction ink")
	view.free()
	check(ground.material_overlay == editor_material, "combat exit restores editor overlay")
	check(visual.material_overlay == previous, "combat exit restores solid support overlay")
	projection.set_editor_hover_overlay(null, no_keys)
	check(ground.material_overlay == null and ground.lod_bias == original_lod, "editor exit restores terrain state")
	check(source_heights == map.compact_terrain.heights, "authored terrain unchanged")
	scene.free()
	await check_submerged_grid()
	print("COMBAT_SURFACE_GRID ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func check_overlapping_river_water() -> void:
	var flow := preload("res://world_look/ember_water_flow_field.gd").new()
	var axis := Curve2D.new()
	axis.add_point(Vector2(1, 3))
	axis.add_point(Vector2(5, 3))
	flow.targets = [{
		"id": "fixture_river",
		"axis": axis,
		"levels": PackedFloat32Array([4.5, 3.5]),
		"shore": PackedVector2Array([Vector2(1, 2), Vector2(5, 2), Vector2(5, 4), Vector2(1, 4)]),
	}]
	flow.terrain_lake = {"bounds": Rect2(0, 0, 6, 6), "level": 3.25}
	var floor := Vector3(3, 3, 3)
	check(is_equal_approx(flow.surface_at(floor, floor.y), 3.25), "contact can choose the nearer lake")
	check(is_equal_approx(flow.top_surface_at(floor, floor.y), 4.0), "battle depth and ice use the visible river at an overlap")
	check(is_equal_approx(flow.top_surface_at(Vector3(3, 3, 1), floor.y), 3.25), "battle falls back to lake outside the river outline")
	check(not is_finite(flow.top_surface_at(Vector3(7, 3, 1), floor.y)), "no battle water outside both surfaces")
	flow.marine_outlets["fixture_river"] = true
	check(is_equal_approx(flow.top_surface_at(floor, floor.y), 3.25), "battle respects sea ownership at a marine outlet")


func check_submerged_grid() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.look_at_from_position(Vector3(0, 6, 0), Vector3.ZERO, Vector3.FORWARD)
	camera.make_current()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4, 4)
	var floor := MeshInstance3D.new()
	floor.mesh = plane
	scene.add_child(floor)
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.position.y = 0.5
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, depth_draw_always; void fragment() { ALBEDO = vec3(0.04,0.20,0.37); ALPHA = 1.0; }"
	var water_material := ShaderMaterial.new()
	water_material.shader = shader
	water.material_override = water_material
	scene.add_child(water)
	var source := EmberMapLoader.new()
	var overlay := SurfaceGrid.new()
	overlay.surface_root = source
	overlay.grid_origin = Vector2(-2, -2)
	overlay.grid_size = Vector2(4, 4)
	overlay.cell_size = 1.0
	scene.add_child(overlay)
	var patch := MeshInstance3D.new()
	patch.mesh = plane
	patch.position.y = 0.025
	scene.add_child(patch)
	patch.hide()
	var hidden := await center_pixel()
	patch.material_override = overlay.material
	patch.show()
	check(hidden.is_equal_approx(await center_pixel()), "the water depth hides a regular floor grid")
	patch.material_override = overlay._make_water_grid_material()
	var visible := await center_pixel()
	check(visible.r > hidden.r + 0.2, "the submerged grid is rendered through water")
	var cover := MeshInstance3D.new()
	cover.mesh = BoxMesh.new()
	cover.position.y = 1.3
	scene.add_child(cover)
	var covered := await center_pixel()
	patch.hide()
	check(covered.is_equal_approx(await center_pixel()), "a solid object still hides the submerged grid")
	scene.free()
	source.free()


func center_pixel() -> Color:
	for i in 4: await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	return frame.get_pixelv(frame.get_size() / 2)


func terrain() -> EmberTerrainPilotResource:
	var resource := EmberTerrainPilotResource.new()
	resource.width = 128
	resource.depth = 64
	resource.palette = PackedColorArray([Color.TRANSPARENT, Color("6c963b")])
	resource.palette_surface_roles = PackedStringArray(["", "grass"])
	resource.palette_material_ids = PackedStringArray(["", "cartoon_grass"])
	resource.heights.resize(8192)
	resource.top_materials.resize(8192)
	resource.top_materials.fill(1)
	resource.base_materials = resource.top_materials.duplicate()
	resource.cap_depths.resize(8192)
	resource.cap_depths.fill(1)
	resource.water_levels.resize(8192)
	resource.water_materials.resize(8192)
	for z in 64:
		for x in 128: resource.heights[x + z * 128] = 5 + maxi(0, x - 10) / 3 + (3 if z > 20 else 0)
	return resource
