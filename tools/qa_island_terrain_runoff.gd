extends SceneTree
## Native-only island run. mode=game|runoff|stock|dry, out=<dir>, view keeps the camera open.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const Water = preload("res://world_look/ember_connected_water.gd")
const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const RunoffGrid = preload("res://world_look/ember_runoff_terrain.gd")
const SECTION_SHADER = preload("res://world_look/ember_runoff_section.gdshader")
const SECTION_FROM := Vector2(173.0, 158.0)
const SECTION_TO := Vector2(231.5, 182.0)
const SOURCE := ^"../Map/Props/ВерхнееОзеро"
const REPLACED: Array[NodePath] = [^"../Map/Props/Канал/Вода", ^"../Map/Props/Река_1/Вода", ^"../Map/Props/Река_2/Вода"]

signal bank_surface_read(bytes: PackedByteArray)
signal detail_ground_read(bytes: PackedByteArray)
signal moisture_read(moisture: float, depth: float, visible_depth: float)
signal coast_moisture_read(coarse: PackedByteArray, detail: PackedByteArray)

var mode := "runoff"
var output := "user://island-runoff-qa"
var live := false
var use_scene_settings := false
var check_stale := false
var mature := false
var review_edges := false
var shore_views := false
var grid_views := false
var check_gate := false
var bake_only := false
var check_profile := false
var check_waves := false
var check_water_motion := false
var check_bank := false
var check_bank_ends := false
var check_runup := false
var check_sea := false
var check_shore_contact := false
var check_wet_shore := false
var check_retreat := false
var check_caustics := false
var check_normals := false
var check_optics := false
var check_reflection := false
var check_aeration := false
var check_coastal_shape := false
var check_wave_review := false
var review_wave_height := -1.0
var coast_obstacle := false
var fly_camera_active := false
var scene: Node3D
var rig: Camera3D
var terrain_focus: Node3D
var water: Node
var solver: Node3D
var gate: MeshInstance3D
var evidence: Dictionary = {"frames": [], "river": []}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("mode="): mode = argument.trim_prefix("mode=")
		if argument.begins_with("out="): output = argument.trim_prefix("out=")
		if argument == "view": live = true
		if argument == "scene-settings": use_scene_settings = true
		if argument == "check-stale": check_stale = true
		if argument == "mature": mature = true
		if argument == "review-edges": review_edges = true
		if argument == "shore-views": shore_views = true
		if argument == "grid-views": grid_views = true
		if argument == "check-gate": check_gate = true
		if argument == "bake": bake_only = true
		if argument == "check-profile": check_profile = true
		if argument == "check-waves": check_waves = true
		if argument == "check-water-motion": check_water_motion = true
		if argument == "check-bank": check_bank = true
		if argument == "check-bank-ends": check_bank_ends = true
		if argument == "check-runup": check_runup = true
		if argument == "check-sea": check_sea = true
		if argument == "check-shore-contact": check_shore_contact = true
		if argument == "check-wet-shore": check_wet_shore = true
		if argument == "check-retreat": check_retreat = true
		if argument == "check-caustics": check_caustics = true
		if argument == "check-normals": check_normals = true
		if argument == "check-optics": check_optics = true
		if argument == "check-reflection": check_reflection = true
		if argument == "check-aeration": check_aeration = true
		if argument == "check-coastal-shape": check_coastal_shape = true
		if argument == "check-wave-review": check_wave_review = true
		if argument.begins_with("wave-height="): review_wave_height = argument.trim_prefix("wave-height=").to_float()
		if argument == "coast-obstacle": coast_obstacle = true
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		fail("Native Forward+ is required.")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(2560, 1440)
	root.scaling_3d_scale = 1.0
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var began := Time.get_ticks_usec()
	scene = (load(ISLAND) as PackedScene).instantiate()
	water = scene.get_node("ConnectedWater")
	var start_preview_flow: bool = live and water.runoff_flow_on_start
	if mode == "runoff":
		water.water_mode = Water.WaterMode.GRID
		water.runoff_flow_on_start = false
	if mode == "stock":
		water.water_mode = Water.WaterMode.AUTHORED
		scene.get_node("Map/Terrain3D").ocean_enabled = true
		water.get_node(SOURCE).show()
		for path in REPLACED: water.get_node(path).show()
	if bake_only: water.runoff_prepared_path = ""
	if mode != "game" and (mode != "runoff" or not use_scene_settings):
		water.runoff_source = SOURCE if mode == "runoff" else NodePath()
	if mode == "runoff" and not use_scene_settings:
		water.runoff_bounds = Rect2(40.0, 42.0, 192.0, 152.0)
		water.runoff_replaces = REPLACED
		water.runoff_discharge = 7.0
	var coastal_wall := coast_obstacle or (live and mode == "runoff")
	if check_gate or coastal_wall:
		gate = MeshInstance3D.new()
		gate.name = "RunoffRegressionGate"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.38, 1.10, 1.65) if coastal_wall else Vector3(7.0, 8.0, 0.35)
		gate.mesh = mesh
		gate.position = Vector3(196.0, -0.18, 156.0) if coastal_wall else Vector3(79.0, 5.0, 110.0)
		if coastal_wall:
			var stone := StandardMaterial3D.new()
			stone.albedo_color = Color(0.34, 0.39, 0.44)
			stone.roughness = 0.9
			gate.material_override = stone
		gate.hide()
		scene.add_child(gate)
		water.runoff_barriers.append(^"../RunoffRegressionGate")
	if check_stale:
		var authored_lake := scene.get_node("Map/Props/ВерхнееОзеро") as MeshInstance3D
		authored_lake.position.y += 0.125
	root.add_child(scene)
	current_scene = scene
	for i in 110: await process_frame
	if mode == "game":
		await verify_game_runoff()
		return
	var player: Node = scene.get("_player")
	player.set_physics_process(false)
	var followers: Node = scene.get("_party_followers")
	if is_instance_valid(followers): followers.set_physics_process(false)
	var player_rig: Node = player.get("camera_rig")
	if is_instance_valid(player_rig): player_rig.set_process(false)
	for canvas in scene.find_children("*", "CanvasLayer", true, false): canvas.hide()
	var native_terrain: Terrain3D = scene.get_node("Map/Terrain3D")
	if mode in ["dry", "runoff"] and not verify_previous_water_off(native_terrain): return
	if mode == "runoff" and native_terrain.get_clipmap_target() != player:
		fail("Terrain detail was not centered on the island player before camera handoff.")
		return
	rig = Camera3D.new()
	rig.fov = 48.0
	rig.far = 280.0
	scene.add_child(rig)
	terrain_focus = Node3D.new()
	scene.add_child(terrain_focus)
	camera(0)
	rig.make_current()
	native_terrain.set_camera(rig)
	native_terrain.set_clipmap_target(terrain_focus)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_size() != Vector2(2560, 1440):
		fail("Unexpected render target size.")
		return
	evidence.mode = mode
	evidence.size = str(root.get_texture().get_size())
	evidence.gpu = RenderingServer.get_video_adapter_name()
	evidence.start_ms = (Time.get_ticks_usec() - began) / 1000.0
	if mode == "dry" and (water.water_mode != Water.WaterMode.OFF or is_instance_valid(water.runoff)
			or water.is_in_group(&"ember_terrain_water")):
		fail("The authored island did not open in the saved dry mode.")
		return
	if mode == "dry" and grid_views:
		camera(5)
		for frame in 20: await process_frame
		await snap("saved-dry-island")
		write_report()
		print("ISLAND_TERRAIN_RUNOFF SAVED_DRY PASS")
		quit()
		return
	if mode == "runoff":
		solver = water.runoff
		if not is_instance_valid(solver) or not solver.initialized:
			fail("ConnectedWater did not start the runoff variant.")
			return
		if review_wave_height >= 0.0: water.runoff_wave_height = review_wave_height
		evidence.old_callback = RenderingServer.frame_pre_draw.is_connected(water.update_surface_contact)
		var old_visible: bool = scene.get_node("Map/Props/ВерхнееОзеро").is_visible_in_tree()
		for path in REPLACED: old_visible = old_visible or water.get_node(path).is_visible_in_tree()
		if evidence.old_callback or old_visible:
			fail("A replaced water renderer is still active.")
			return
		if check_stale:
			if solver.seed_loaded:
				fail("A different lake level accepted stale water.")
				return
			print("ISLAND_TERRAIN_RUNOFF STALE_REJECTED")
			scene.queue_free()
			for frame in 8: await process_frame
			quit()
			return
		if mature and solver.seed_loaded:
			await mature_outlet()
		elif solver.seed_loaded or (solver.starts_from_profile and not bake_only):
			evidence.river.append(solver.diagnostics())
		else:
			solver.active = true
			await grow_river()
		if evidence.river.is_empty() or (not solver.starts_from_profile and evidence.river.back().moving_cells_at_sea == 0):
			write_report()
			fail("The source did not reach a sea-connected shore within this test.")
			return
		var overbank := bridge_overtopping()
		evidence.bridge_pavement_depth_m = overbank
		if overbank > 0.018:
			write_report()
			fail("Runoff flooded the bridge pavement. Depth: %.3f m" % overbank)
			return
		if (solver.seed_loaded or solver.starts_from_profile) and not mature and not bake_only and (solver.active or solver.simulated_seconds != 0.0):
			fail("The prepared river warmed up again at startup.")
			return
		if mature or bake_only or (not solver.seed_loaded and not solver.starts_from_profile):
			var saved: Error = await solver.save_seed(output.path_join("runoff-ready.res"))
			if saved != OK:
				fail("Could not save derived initial water.")
				return
		evidence.outlet_discharge_m3_s = solver.seed_outlet_discharge_m3_s
		if not solver.starts_from_profile and evidence.outlet_discharge_m3_s < 0.02:
			write_report()
			fail("The saved state has almost no discharge through the sea boundary.")
			return
		evidence.outlet_wet_spans_m = outlet_wet_spans()
		if check_wave_review:
			var review_ok := await verify_wave_review()
			write_report()
			if review_ok: print("ISLAND TERRAIN RUNOFF WAVE REVIEW PASS")
			quit(0 if review_ok else 1)
			return
		if check_coastal_shape:
			var coast_ok := await verify_coastal_shape()
			write_report()
			if coast_ok: print("ISLAND TERRAIN RUNOFF COASTAL SHAPE PASS")
			quit(0 if coast_ok else 1)
			return
		if check_aeration:
			var aeration_ok := await verify_aeration()
			write_report()
			if aeration_ok: print("ISLAND_TERRAIN_RUNOFF AERATION PASS")
			quit(0 if aeration_ok else 1)
			return
		if check_reflection:
			var reflection_ok := await verify_reflection()
			write_report()
			if reflection_ok: print("ISLAND_TERRAIN_RUNOFF REFLECTION PASS")
			quit(0 if reflection_ok else 1)
			return
		if check_water_motion:
			camera(6)
			solver.active = true
			await advance_gate(16.0)
			solver.active = false
			set_stage(3)
			var motion_ok := await verify_water_motion()
			write_report()
			if motion_ok: print("ISLAND_TERRAIN_RUNOFF WATER_MOTION PASS")
			quit(0 if motion_ok else 1)
			return
		if check_optics:
			var optics_ok := await verify_optics()
			write_report()
			if optics_ok: print("ISLAND_TERRAIN_RUNOFF OPTICS PASS")
			quit(0 if optics_ok else 1)
			return
		if check_normals:
			var normals_ok := await verify_normals()
			write_report()
			if normals_ok: print("ISLAND_TERRAIN_RUNOFF NORMALS PASS")
			quit(0 if normals_ok else 1)
			return
		if check_caustics:
			var caustics_ok := await verify_caustics()
			write_report()
			if caustics_ok: print("ISLAND_TERRAIN_RUNOFF CAUSTICS PASS")
			quit(0 if caustics_ok else 1)
			return
		if check_retreat:
			var retreat_ok := await verify_retreat()
			write_report()
			if retreat_ok: print("ISLAND_TERRAIN_RUNOFF RETREAT PASS")
			quit(0 if retreat_ok else 1)
			return
		if check_wet_shore:
			var wet_ok := await verify_wet_shore()
			write_report()
			if wet_ok:
				print("ISLAND_TERRAIN_RUNOFF WET_SHORE PASS")
				quit()
			return
		if check_shore_contact:
			var contact_ok := await verify_visible_shore_contact()
			write_report()
			if contact_ok:
				print("ISLAND_TERRAIN_RUNOFF VISIBLE_SHORE_CONTACT PASS")
				quit()
			return
		if check_sea:
			var sea_ok := await verify_sea_coverage()
			write_report()
			if sea_ok:
				print("ISLAND_TERRAIN_RUNOFF SEA_AND_CAMERA PASS")
				quit()
			return
		if check_runup:
			var runup_ok := await verify_shore_runup()
			write_report()
			if runup_ok:
				print("ISLAND_TERRAIN_RUNOFF SHORE_RUNUP PASS")
				quit()
			return
		if check_bank_ends:
			var ends_ok := await verify_bank_ends()
			write_report()
			if ends_ok: print("ISLAND_TERRAIN_RUNOFF BANK_ENDS PASS")
			quit(0 if ends_ok else 1)
			return
		if check_bank:
			var bank_ok := await verify_bank_surface()
			write_report()
			if bank_ok:
				print("ISLAND_TERRAIN_RUNOFF BANK_SURFACE PASS")
				quit()
			return
		if check_profile:
			solver.waves_enabled = false
			if not await verify_starting_profile(): return
			for frame in 90: await process_frame
			await measure(5)
			write_report()
			print("ISLAND_TERRAIN_RUNOFF STARTING_PROFILE PASS")
			quit()
			return
		if check_waves:
			var verified := await verify_wind_waves()
			write_report()
			if verified:
				print("ISLAND_TERRAIN_RUNOFF WIND_WAVES PASS")
				quit()
			return
		if check_gate and not await verify_gate(): return
		if bake_only:
			write_report()
			print("ISLAND_TERRAIN_RUNOFF BAKED")
			quit()
			return
	if shore_views:
		await capture_shore()
		write_report()
		print("ISLAND_TERRAIN_RUNOFF SHORE_VIEWS ", mode)
		quit()
		return
	if grid_views and is_instance_valid(solver):
		if not verify_draw_lattice(): return
		if not await capture_grid_steps(): return
		write_report()
		print("ISLAND_TERRAIN_RUNOFF GRID_STEPS PASS")
		quit()
		return
	if live:
		if is_instance_valid(solver): setup_stage_controls(start_preview_flow)
		if mode == "runoff": camera(9)
		setup_fly_camera()
		return
	for view in 4:
		camera(view)
		for frame in 90: await process_frame
		await snap("view-%d" % view)
		await measure(view)
	if review_edges:
		rig.projection = Camera3D.PROJECTION_ORTHOGONAL
		rig.size = 20.0
		rig.position = Vector3(79.0, 34.0, 83.0)
		terrain_focus.position = Vector3(79.0, 8.0, 83.0)
		rig.look_at(terrain_focus.position, Vector3.FORWARD)
		for frame in 20: await process_frame
		await snap("outlet-above")
	write_report()
	print("ISLAND_TERRAIN_RUNOFF PASS ", mode)
	scene.queue_free()
	for frame in 8: await process_frame
	quit()

func verify_previous_water_off(native_terrain: Terrain3D) -> bool:
	var fountain := scene.get_node("Map/Props/ФонтанКруговойЗоны/Basin")
	var pool: MeshInstance3D = fountain.get_node("Water")
	var jet: GPUParticles3D = fountain.get_node("Jet")
	var expected_off: Array[NodePath] = [SOURCE]
	expected_off.append_array(REPLACED)
	for path in expected_off:
		if water.get_node(path).is_visible_in_tree():
			fail("An old island water surface is visible: %s" % path)
			return false
	if native_terrain.ocean_enabled or pool.is_visible_in_tree() or pool.is_in_group(&"ember_water_surface_projection") or jet.emitting:
		fail("The old ocean or fountain is active.")
		return false
	evidence.previous_water_off = true
	return true

func capture_grid_steps() -> bool:
	for view in [1, 5]:
		camera(view)
		for step in 3:
			set_stage(step)
			for frame in 20: await process_frame
			await snap("step-%d-view-%d" % [step + 1, view])
			if step == 1: await measure(view)
	var simulate := setup_stage_controls()
	await snap("preview-controls")
	var start: float = solver.simulated_seconds
	simulate.button_pressed = true
	for frame in 60: await process_frame
	evidence.preview_advanced_simulated_seconds = solver.simulated_seconds - start
	if not solver.active or evidence.preview_advanced_simulated_seconds <= 0.0:
		fail("The preview control did not resume simulated water.")
		return false
	return true

func verify_draw_lattice() -> bool:
	var count := 0
	for patch in solver.get_children():
		var mesh_part := patch as MeshInstance3D
		if mesh_part == null: continue
		var arrays := mesh_part.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in points.size():
			var p := points[i]
			var grid: Vector2 = (Vector2(p.x, p.z) - solver.bounds.position) / solver.cell
			var end := Vector2(solver.dimensions - Vector2i.ONE)
			var inside := grid == grid.clamp(Vector2(-0.001, -0.001), end + Vector2(0.001, 0.001))
			if inside and grid.distance_squared_to(grid.round()) > 0.00001:
				fail("The draw mesh has a vertex between simulation cells.")
				return false
			if (uv[i] * Vector2(solver.dimensions) - Vector2(0.5, 0.5)).distance_squared_to(grid) > 0.00001:
				fail("The draw vertex does not sample its own simulation cell.")
				return false
		count += points.size()
	if count == 0:
		fail("The draw mesh has no grid vertices.")
		return false
	evidence.draw_mesh_vertices = count
	evidence.grid_spacing_m = solver.cell
	return true

func verify_game_runoff() -> void:
	var terrain := scene.get_node("Map/Terrain3D") as Terrain3D
	solver = water.runoff
	if not is_instance_valid(scene.get("_player")) or not is_instance_valid(solver) or not solver.initialized:
		fail("The saved island did not start its player and runoff.")
		return
	if not solver.active or solver.simulated_seconds <= 0.0 or not solver.draw_enabled:
		fail("The saved island did not start the flow.")
		return
	if not solver.seed_loaded or not verify_previous_water_off(terrain):
		fail("The game did not load its prepared water or is drawing old water too.")
		return
	if not solver.caustics_visible or not solver.shore_bake_loaded:
		fail("The island lost its authored caustics or rebuilt the prepared fine shore.")
		return
	if solver.optics_visible != water.runoff_optics_enabled:
		fail("Game water did not use the authored optics setting.")
		return
	if solver.reflection_visible != water.runoff_reflection_enabled:
		fail("Game water did not use the authored reflection setting.")
		return
	if solver.aeration_visible != water.runoff_aeration_enabled:
		fail("Game water did not use the authored aeration setting.")
		return
	evidence.game_runoff = solver.diagnostics()
	await snap("game-water")
	write_report()
	print("ISLAND_TERRAIN_RUNOFF GAME_START PASS")
	quit()

func bridge_overtopping() -> float:
	var highest := 0.0
	for path in ["Map/Props/Мост/Deck", "Map/Props/Мост2/BridgePlanks"]:
		var deck := scene.get_node(path) as MeshInstance3D
		var bounds := deck.global_transform * deck.get_aabb()
		var origin := Vector2(bounds.position.x, bounds.position.z)
		var step: float = solver.cell * 0.5
		var cells := Vector2i((Vector2(bounds.size.x, bounds.size.z) / step).ceil()) + Vector2i.ONE
		var heights := PackedFloat32Array()
		heights.resize(cells.x * cells.y)
		heights.fill(-INF)
		solver.raster_road_top(deck, heights, origin, step, cells)
		for z in cells.y:
			for x in cells.x:
				var deck_height := heights[z * cells.x + x]
				if not is_finite(deck_height): continue
				var point := origin + Vector2(x, z) * step
				var water_height: float = solver.surface_at(Vector3(point.x, deck_height, point.y))
				highest = maxf(highest, water_height - deck_height)
	return highest

func set_stage(step: int) -> void:
	solver.set_normal_view(4 if step == 5 else 0)
	solver.set_thickness_view(step == 6)
	solver.set_fresnel_debug(step == 7)
	solver.set_aeration_debug(step == 8)
	solver.set_caustic_debug(step == 4)
	solver.set_draw_enabled(step != 0 and step != 4)
	solver.set_grid_visible(step == 2)
	solver.set_crests_visible(step == 3)

func make_section(overlay: CanvasLayer) -> Control:
	var panel := PanelContainer.new()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.position -= Vector2(784, 320)
	panel.custom_minimum_size.x = 756
	var info := VBoxContainer.new()
	panel.add_child(info)
	var caption := Label.new()
	caption.text = "Сечение устья · река → море"
	caption.add_theme_font_size_override("font_size", 23)
	info.add_child(caption)
	var plot := ColorRect.new()
	plot.custom_minimum_size = Vector2(740, 225)
	plot.material = solver.make_section_material(SECTION_SHADER, SECTION_FROM, SECTION_TO)
	info.add_child(plot)
	var scale := Label.new()
	scale.text = "%d м вдоль русла     ·     по высоте: от +1,5 до −3 м от уровня моря" % roundi(SECTION_FROM.distance_to(SECTION_TO))
	scale.add_theme_font_size_override("font_size", 17)
	info.add_child(scale)
	return panel

func setup_stage_controls(start_flow := false) -> CheckButton:
	var overlay := CanvasLayer.new()
	scene.add_child(overlay)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	overlay.add_child(panel)
	var body := VBoxContainer.new()
	panel.add_child(body)
	var row := HBoxContainer.new()
	body.add_child(row)
	var group := ButtonGroup.new()
	var normal_layers := OptionButton.new()
	for label in ["Вместе", "Крупная волна", "Рябь", "Плоская поверхность", "Рельеф ряби"]:
		normal_layers.add_item(label)
	normal_layers.item_selected.connect(func(index: int) -> void: solver.set_normal_view([4, 2, 3, 1, 5][index]))
	normal_layers.hide()
	var labels := ["Рельеф", "Глубина", "Ячейки", "Гребни", "Свет на дне", "Нормали", "Толщина", "Френель", "Карта пузырьков"]
	for i in labels.size():
		var button := Button.new()
		button.text = labels[i]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = i == 1
		button.pressed.connect(func() -> void:
			set_stage(i)
			normal_layers.visible = i == 5
			if i == 5: normal_layers.select(0))
		row.add_child(button)
	row.add_child(normal_layers)
	var simulate := CheckButton.new()
	simulate.text = "Течение"
	simulate.toggled.connect(func(enabled: bool) -> void: solver.active = enabled)
	row.add_child(simulate)
	simulate.button_pressed = start_flow
	var wind := CheckButton.new()
	wind.text = "Ветровые волны"
	wind.tooltip_text = "Высота %.2f м · период %.2f с · ConnectedWater → Сток по рельефу" % [
		water.runoff_wave_height, water.runoff_wave_period]
	wind.button_pressed = solver.waves_enabled
	wind.toggled.connect(func(enabled: bool) -> void: solver.waves_enabled = enabled)
	row.add_child(wind)
	var wet_shore := CheckButton.new()
	wet_shore.text = "Мокрый берег"
	wet_shore.button_pressed = solver.get("_wet_ground") != null
	wet_shore.disabled = not wet_shore.button_pressed
	wet_shore.toggled.connect(solver.set_shore_wetness_visible)
	row.add_child(wet_shore)
	var detailed_shore := CheckButton.new()
	detailed_shore.text = "Точная кромка"
	detailed_shore.button_pressed = solver.get("_shore_detail_enabled")
	detailed_shore.disabled = solver.get("_shore_detail_size") == Vector2i.ONE
	detailed_shore.toggled.connect(solver.set_shore_detail_visible)
	row.add_child(detailed_shore)
	var caustics := CheckButton.new()
	caustics.text = "Каустики"
	caustics.button_pressed = live
	caustics.toggled.connect(solver.set_caustics_visible)
	row.add_child(caustics)
	if live: solver.set_caustics_visible(true)
	var optics := CheckButton.new()
	optics.text = "Оптика"
	optics.button_pressed = solver.optics_visible
	optics.toggled.connect(solver.set_optics_visible)
	row.add_child(optics)
	var reflection := CheckButton.new()
	reflection.text = "Отражение"
	reflection.button_pressed = solver.reflection_visible
	reflection.toggled.connect(solver.set_reflection_visible)
	row.add_child(reflection)
	var aeration := CheckButton.new()
	aeration.text = "Аэрация"
	aeration.button_pressed = solver.aeration_visible
	aeration.toggled.connect(solver.set_aeration_visible)
	row.add_child(aeration)
	var section := make_section(overlay)
	section.hide()
	var show_section := CheckButton.new()
	show_section.text = "Сечение устья"
	show_section.toggled.connect(func(enabled: bool) -> void: section.visible = enabled)
	row.add_child(show_section)
	if live:
		var waves_row := HBoxContainer.new()
		body.add_child(waves_row)
		var wave_label := Label.new()
		wave_label.text = "Высота морских волн, м"
		wave_label.tooltip_text = "Высота волн в открытом море. Набег у берега зависит от глубины и препятствий."
		waves_row.add_child(wave_label)
		var height := SpinBox.new()
		height.max_value = 1.5
		height.step = 0.05
		height.value = water.runoff_wave_height
		height.value_changed.connect(func(value: float) -> void: water.runoff_wave_height = value)
		waves_row.add_child(height)
		if is_instance_valid(gate):
			var test_wall := CheckButton.new()
			test_wall.text = "Пробная стенка в море"
			test_wall.toggled.connect(func(enabled: bool) -> void:
				gate.visible = enabled
				coastal_wave_camera()
				simulate.set_pressed_no_signal(true)
				solver.active = true)
			waves_row.add_child(test_wall)
		var ripple_controls := GridContainer.new()
		ripple_controls.columns = 4
		ripple_controls.hide()
		body.add_child(ripple_controls)
		make_ripple_controls(ripple_controls)
		var tune := CheckButton.new()
		tune.text = "Настройки ряби"
		tune.tooltip_text = "Проба на воде. Параметры игры сохраняются в инспекторе ConnectedWater."
		tune.toggled.connect(func(enabled: bool) -> void: ripple_controls.visible = enabled)
		waves_row.add_child(tune)
	var hint := Label.new()
	hint.text = "Удерживай ПКМ и двигай мышью · WASD полёт · Q/E вниз/вверх · Shift быстрее"
	body.add_child(hint)
	var views := Label.new()
	views.text = "0  С берега на море    2  Русло    3  Мост    6  Устье    7  Море    8  Стенка канала    9  Кромка у песка    B  Деревянный мост"
	body.add_child(views)
	set_stage(1)
	return simulate

func make_ripple_controls(panel: GridContainer) -> void:
	var labels := {
		"ripple_pattern":"Рисунок", "ripple_cell_blend":"Добавить ячейки", "ripples":"Сила",
		"ripple_size":"Размер", "ripple_speed":"Скорость", "ripple_invert":"Перевернуть рельеф",
		"ripple_ridge_width":"Ширина гребней", "ripple_corner_softness":"Скругление стыков",
		"ripple_shape_variation":"Разброс формы", "ripple_height_variation":"Разброс высот",
	}
	for property in water.get_property_list():
		var key: StringName = property.name
		var setting := String(key).trim_prefix("runoff_normal_")
		if setting == String(key) or not labels.has(setting): continue
		var label := Label.new()
		label.text = labels[setting]
		panel.add_child(label)
		var hint_parts: PackedStringArray = property.hint_string.split(",")
		match property.hint:
			PROPERTY_HINT_ENUM:
				var select := OptionButton.new()
				for option in hint_parts: select.add_item(option)
				select.select(water.get(key))
				select.item_selected.connect(func(index: int) -> void: water.set(key, index))
				panel.add_child(select)
			PROPERTY_HINT_RANGE:
				var spin := SpinBox.new()
				spin.min_value = hint_parts[0].to_float()
				spin.max_value = hint_parts[1].to_float()
				spin.step = hint_parts[2].to_float()
				spin.value = water.get(key)
				spin.value_changed.connect(func(value: float) -> void: water.set(key, value))
				panel.add_child(spin)
			_:
				var toggle := CheckButton.new()
				toggle.button_pressed = water.get(key)
				toggle.toggled.connect(func(enabled: bool) -> void: water.set(key, enabled))
				panel.add_child(toggle)

func verify_wind_waves() -> bool:
	var overlay := CanvasLayer.new()
	scene.add_child(overlay)
	var section := make_section(overlay)
	section.hide()
	var probes := [SECTION_TO, Vector2(216.0, 175.5), Vector2(201.0, 169.5), Vector2(195.0, 167.0)]
	var map := scene.get_node("Map") as EmberMapLoader
	var site := Site.new(map)
	var profiles := RunoffGrid.profiles_for(site, water, site.read_plan())
	var series := {}
	var calm_boundary_peak := 0.0
	var calm_interior_peak := 0.0
	var boundary := Vector3(solver.bounds.end.x, 0.0, SECTION_TO.y)
	for label in ["calm", "wind"]:
		solver.waves_enabled = label == "wind"
		solver.preview_profiles(profiles)
		for frame in 8: await process_frame
		var rows: Array[Dictionary] = []
		solver.active = true
		for sample in 24:
			var until := float(sample + 1) * 0.9
			await advance_gate(maxf(0.0, until - solver.simulated_seconds))
			var heights: Array[float] = []
			for probe in probes:
				var elevation: float = solver.surface_at(Vector3(probe.x, 0.0, probe.y))
				heights.append(elevation - solver.sea_level)
			if label == "calm":
				calm_boundary_peak = maxf(calm_boundary_peak, absf(solver.surface_at(boundary) - solver.sea_level))
				calm_interior_peak = maxf(calm_interior_peak, absf(heights[1]))
			rows.append({"time_s": solver.simulated_seconds, "height_m": heights})
		series[label] = rows
		camera(5)
		for frame in 40: await process_frame
		await measure(5, true)
		evidence.frames.back().wind = solver.waves_enabled
		if label == "wind":
			camera(6)
			set_stage(3)
			section.show()
			for frame in 30: await process_frame
			for i in 32:
				var until: float = solver.simulated_seconds + 0.2
				solver.active = true
				while solver.simulated_seconds < until: await process_frame
				solver.active = false
				await snap("waves-%02d" % i, true)
	evidence.waves = {"probes": str(probes), "samples": series, "wave_height_m":water.runoff_wave_height}
	var calm: Array = series.calm
	var wind: Array = series.wind
	var arrival: Array[float] = []
	var heights_peak: Array[float] = []
	for i in probes.size():
		var first := INF
		var peak := 0.0
		for sample in wind.size():
			var row: Dictionary = wind[sample]
			# Subtract the control run: the river levels shift even in calm weather.
			var wave: float = row.height_m[i] - calm[sample].height_m[i]
			if not is_finite(wave):
				fail("A reference wave probe was dry.")
				return false
			peak = maxf(peak, absf(wave))
			if absf(wave) >= 0.02: first = minf(first, row.time_s)
		if not is_finite(first): first = -1.0
		heights_peak.append(peak)
		arrival.append(first)
	evidence.waves.arrival_s = arrival
	evidence.waves.max_abs_wind_delta_m = heights_peak
	evidence.waves.calm_boundary_peak_m = calm_boundary_peak
	evidence.waves.calm_interior_peak_m = calm_interior_peak
	# Calm disables sea input. Cells inside the grid still receive river water
	# and adjust from the authored starting profile.
	if calm_boundary_peak > 0.001 or heights_peak[1] < 0.04:
		fail("Wind must drive the sea boundary while calm leaves it at the datum.")
		return false
	if arrival[0] <= 0 or arrival[1] <= arrival[0] or arrival[2] <= arrival[1] or arrival[3] < arrival[2]:
		fail("The wave did not travel from offshore toward the mouth: %s" % str(arrival))
		return false
	return true

func verify_water_motion() -> bool:
	var fixed_time: float = solver.simulated_seconds
	rig.position = Vector3(216, 55, 168)
	rig.look_at(Vector3(216, 0, 168), Vector3.FORWARD)
	terrain_focus.position = Vector3(194, 0, 165)
	var sea_probe := Vector2i(rig.unproject_position(Vector3(245.0, solver.sea_level, 168.0)))
	solver.waves_enabled = false
	var calm_frame := await wet_shore_image()
	solver.waves_enabled = true
	var peak_delta := 0.0
	# Vary only phase to exercise the outer wave surface with the grid frozen.
	for frame in 16:
		solver.simulated_seconds = fixed_time + frame * 0.3
		var offshore_frame := await wet_shore_image()
		peak_delta = maxf(peak_delta, absf(wet_luminance(offshore_frame, sea_probe)
			- wet_luminance(calm_frame, sea_probe)))
		if frame % 4 == 0:
			offshore_frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
			offshore_frame.save_png(output.path_join("offshore-%02d.png" % frame))
	solver.simulated_seconds = fixed_time
	camera(5)
	set_stage(5)
	solver.set_normal_view(3)
	await capture_ripple_cycle("sea", fixed_time)
	camera(7)
	set_stage(5)
	solver.configure_waves(0.0, water.runoff_wave_period, water.runoff_wave_edge)
	solver.set_normal_view(1)
	var channel_view := await wet_shore_image()
	var peak_speed := 0.0
	var probe := Vector3.ZERO
	var screen_bounds := Rect2i(Vector2i(20, 20), channel_view.get_size() - Vector2i(40, 40))
	for x in range(208, 246):
		for z in range(242, 278):
			var point := Vector2(x, z) * 0.5
			var state: Vector4 = solver.sample_at(point)
			var speed := Vector2(state.y, state.z).length()
			if state.x <= 0.18 or speed <= peak_speed: continue
			var surface := Vector3(point.x, 0.0, point.y)
			surface.y = solver.surface_at(surface)
			if rig.is_position_behind(surface): continue
			var pixel := Vector2i(rig.unproject_position(surface))
			if not screen_bounds.has_point(pixel): continue
			var color := channel_view.get_pixelv(pixel)
			if absf(color.r - color.g) > 0.03 or color.b - maxf(color.r, color.g) < 0.12: continue
			peak_speed = speed
			probe = surface
	if peak_speed <= 0.01:
		fail("A canal motion probe could not find a wet, moving part of the channel.")
		return false
	rig.position = probe.lerp(rig.position, 0.42)
	rig.look_at(probe)
	terrain_focus.position = probe
	set_stage(5)
	solver.waves_enabled = false
	solver.set_normal_view(1)
	var river_flat := await wet_shore_image()
	solver.set_normal_view(3)
	var river := await wet_shore_image()
	evidence.current_ripples = {"canal": await compare_current_direction(probe, fixed_time)}
	solver.simulated_seconds += 1.5
	var river_later := await wet_shore_image()
	var river_motion := normal_changed_samples(river, river_later, river_flat, Rect2i(120, 160, 2350, 1210), 0.003)
	await capture_ripple_cycle("river", fixed_time)
	solver.set_normal_view(0)
	await capture_ripple_cycle("canal-game", fixed_time)
	river.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	river.save_png(output.path_join("river-normals-in-calm.png"))
	camera(7)
	set_stage(1)
	solver.configure_waves(water.runoff_wave_height, water.runoff_wave_period, water.runoff_wave_edge)
	solver.waves_enabled = true
	await snap("river-flow", true)
	var mouth := Vector3.ZERO
	var mouth_speed := 0.0
	for x in range(356, 373):
		for z in range(312, 342):
			var p := Vector2(x, z) * 0.5
			var state: Vector4 = solver.sample_at(p)
			var speed := Vector2(state.y, state.z).length()
			if state.x < 0.20 or speed <= mouth_speed: continue
			mouth_speed = speed
			mouth = Vector3(p.x, 0.0, p.y)
	if mouth_speed <= 0.01:
		fail("An outlet motion probe could not find flowing water.")
		return false
	mouth.y = solver.surface_at(mouth)
	rig.position = mouth + Vector3(3.7, 8.0, 4.2)
	rig.look_at(mouth)
	terrain_focus.position = mouth
	solver.set_normal_view(3)
	evidence.current_ripples.mouth = await compare_current_direction(mouth, fixed_time)
	solver.set_normal_view(0)
	camera(3)
	await capture_ripple_cycle("mouth-game", fixed_time)
	camera(10)
	await capture_ripple_cycle("bridge-river", fixed_time)
	var lake := scene.get_node("Map/Props/ВерхнееОзеро") as MeshInstance3D
	var target := lake.global_position + Vector3(8, -0.1, 0)
	rig.position = target + Vector3(2, 7, -1.8)
	rig.look_at(target)
	terrain_focus.position = target
	solver.simulated_seconds = fixed_time
	set_stage(5)
	solver.set_normal_view(1)
	var lake_flat := await wet_shore_image()
	solver.set_normal_view(3)
	var lake_ripples := await wet_shore_image()
	solver.simulated_seconds += 1.0
	var lake_later := await wet_shore_image()
	var lake_motion := normal_changed_samples(lake_ripples, lake_later, lake_flat, Rect2i(120, 160, 2350, 1210), 0.003)
	await capture_ripple_cycle("lake", fixed_time)
	set_stage(1)
	solver.simulated_seconds = fixed_time
	await snap("lake", true)
	evidence.water_motion = {"offshore_peak_luminance_delta": peak_delta, "river_changes_in_calm": river_motion,
		"river_peak_speed_m_s": peak_speed, "river_peak_position": str(probe),
		"lake_ripple_changes": lake_motion}
	if peak_delta < 0.05 or river_motion < 30 or lake_motion < 30:
		fail("Sea waves or local ripples did not match their motion source: %s" % str(evidence.water_motion))
		return false
	for region in evidence.current_ripples:
		var movement: Dictionary = evidence.current_ripples[region]
		if movement.samples < 25 or movement.downstream_error >= minf(movement.fixed_error, movement.upstream_error) * 0.6:
			fail("The ripple pattern did not travel downstream at %s: %s" % [region, movement])
			return false
	solver.active = true
	camera(10)
	await measure(10)
	camera(7)
	await measure(7)
	camera(5)
	await measure(5, true)
	return true

func compare_current_direction(probe: Vector3, start: float) -> Dictionary:
	var state: Vector4 = solver.sample_at(Vector2(probe.x, probe.z))
	var velocity := Vector2(state.y, state.z)
	var using_map: bool = water.runoff_normal_ripple_pattern == 4
	var interval := 0.48 if using_map else 0.32
	var distance: float = velocity.length() * interval * water.runoff_normal_ripple_speed if using_map else 0.19
	var times := [start, start + 0.48, start + 0.91, start + 1.40]
	if using_map:
		# Measure each advected sample around its fully visible phase. Test the
		# cyclic blend separately from the transport of the underlying pattern.
		var point := Vector2(probe.x, probe.z) / float(water.runoff_normal_ripple_size)
		var phase_offset := point.dot(Vector2(0.061, -0.043))
		var period := 3.2 / float(water.runoff_normal_ripple_speed)
		times = [period * (1.0 + fposmod(-phase_offset, 1.0)) - interval * 0.5,
			period * (1.0 + fposmod(0.5 - phase_offset, 1.0)) - interval * 0.5]
	var forward := velocity.normalized()
	var along := Vector3(forward.x, 0.0, forward.y)
	var across := Vector3(-forward.y, 0.0, forward.x)
	solver.set_normal_view(1)
	var flat := await wet_shore_image()
	solver.set_normal_view(3)
	var centers: Array[Vector2i] = []
	var downstream: Array[Vector2i] = []
	var upstream: Array[Vector2i] = []
	for x in range(-4, 5):
		for z in range(-4, 5):
			var p := probe + (along * x + across * z) * 0.12
			p.y = solver.surface_at(p)
			var next := p + along * distance
			next.y = solver.surface_at(next)
			var previous := p - along * distance
			previous.y = solver.surface_at(previous)
			var center_pixel := Vector2i(rig.unproject_position(p))
			var next_pixel := Vector2i(rig.unproject_position(next))
			var previous_pixel := Vector2i(rig.unproject_position(previous))
			var clear_water := true
			for pixel in [center_pixel, next_pixel, previous_pixel]:
				if not Rect2i(Vector2i.ZERO, flat.get_size()).has_point(pixel):
					clear_water = false
					break
				var color := flat.get_pixelv(pixel)
				if absf(color.r - color.g) > 0.03 or color.b - maxf(color.r, color.g) < 0.12:
					clear_water = false
					break
			if clear_water:
				centers.append(center_pixel)
				downstream.append(next_pixel)
				upstream.append(previous_pixel)
	var errors := Vector3.ZERO
	for phase in times:
		solver.simulated_seconds = float(phase)
		var before := await wet_shore_image()
		solver.simulated_seconds += interval
		var after := await wet_shore_image()
		for i in centers.size():
			var a := before.get_pixelv(centers[i]) - flat.get_pixelv(centers[i])
			var next := after.get_pixelv(downstream[i]) - flat.get_pixelv(downstream[i])
			var previous := after.get_pixelv(upstream[i]) - flat.get_pixelv(upstream[i])
			var fixed := after.get_pixelv(centers[i]) - flat.get_pixelv(centers[i])
			errors += Vector3(absf(a.r - next.r) + absf(a.g - next.g),
				absf(a.r - fixed.r) + absf(a.g - fixed.g),
				absf(a.r - previous.r) + absf(a.g - previous.g))
	solver.simulated_seconds = start
	errors /= maxf(1.0, centers.size() * times.size())
	return {"speed_m_s":velocity.length(), "travel_m":distance, "point":str(probe), "samples":centers.size(),
		"downstream_error":errors.x, "fixed_error":errors.y, "upstream_error":errors.z}

func capture_ripple_cycle(region: String, from_time: float) -> void:
	for frame in 16:
		solver.simulated_seconds = from_time + 0.16 * frame
		await snap("%s-ripples-%02d" % [region, frame], true)
	solver.simulated_seconds = from_time

func verify_starting_profile() -> bool:
	var map := scene.get_node("Map") as EmberMapLoader
	var site := Site.new(map)
	var plan: Resource = site.read_plan()
	var index: int = plan.index_of("river_2")
	var profile: Dictionary = plan.regions[index].native_water
	var before := outlet_wet_spans()
	var anchor := Vector3(173, 0, 158)
	var initial_level: float = solver.surface_at(anchor)
	camera(5)
	for frame in 25: await process_frame
	await snap("profile-before")
	profile.point_levels[2] = 1.70
	profile.point_widths[2] = 6.0
	solver.preview_profiles(RunoffGrid.profiles_for(site, water, plan))
	var after := outlet_wet_spans()
	var edited_level: float = solver.surface_at(anchor)
	for frame in 20: await process_frame
	await snap("profile-raised")
	var save_path := output.path_join("island-test-plan.res")
	if ResourceSaver.save(plan, save_path) != OK:
		fail("Could not save the profile fixture.")
		return false
	var saved := ResourceLoader.load(save_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if saved == null:
		fail("Could not reopen the profile fixture.")
		return false
	solver.preview_profiles(RunoffGrid.profiles_for(site, water, saved))
	var from_disk: float = solver.surface_at(anchor)
	evidence.profile = {"initial_level": initial_level, "edited_level": edited_level,
		"reopened_level": from_disk, "width_before_m": before, "width_after_m": after}
	if not is_finite(initial_level) or edited_level < initial_level + 0.15 or not is_equal_approx(from_disk, edited_level) or after["178"] <= before["178"]:
		write_report()
		fail("The changed profile did not move the level and edge or could not reopen.")
		return false
	var cell_data: PackedFloat32Array = solver.get("_bed_data")
	var sample_point := Vector2(182.0, 162.0)
	var grid: Vector2i = Vector2i(((sample_point - solver.bounds.position) / solver.cell).round())
	var cell_kind := cell_data[(grid.y * solver.dimensions.x + grid.x) * 4 + 3]
	var boundary := 0
	for z in solver.dimensions.y:
		for x in solver.dimensions.x:
			var i: int = (z * solver.dimensions.x + x) * 4 + 3
			if cell_data[i] != 2.0: continue
			if x != 0 and z != 0 and x != solver.dimensions.x - 1 and z != solver.dimensions.y - 1:
				fail("Fixed sea level leaked into the interior of the grid.")
				return false
			boundary += 1
	solver.active = true
	await advance_gate(18.0)
	var state: Vector4 = solver.sample_at(sample_point)
	var velocity := Vector2(state.y, state.z).length()
	evidence.mouth = {"fixed_sea_cells": boundary, "mouth_cell_kind": cell_kind,
		"live_speed_m_s": velocity, "simulated_seconds": solver.simulated_seconds}
	await snap("profile-flowing")
	if boundary > 0 and cell_kind == 0.0 and velocity > 0.01: return true
	write_report()
	fail("The open mouth did not carry simulated flow.")
	return false

func read_bank_surface() -> void:
	var levels: Texture2DRD = solver.get("_levels")
	var bytes := RenderingServer.get_rendering_device().texture_get_data(levels.texture_rd_rid, 0)
	bank_surface_read.emit.call_deferred(bytes)

func bank_render_level(values: PackedFloat32Array, point: Vector2) -> Vector2:
	var sample := bank_render_contact(values, point)
	return Vector2(sample.x, sample.y)

func bank_render_contact(values: PackedFloat32Array, point: Vector2) -> Vector3:
	var grid: Vector2 = (point - solver.bounds.position) / solver.cell
	var at := Vector2i(grid.floor())
	var fraction := grid - Vector2(at)
	var step: int = solver.dimensions.x * 4
	var index := at.y * step + at.x * 4
	var a := Vector3(values[index], values[index + 1], float(values[index + 3] >= 1.5))
	var b := Vector3(values[index + 4], values[index + 5], float(values[index + 7] >= 1.5))
	var c := Vector3(values[index + step], values[index + step + 1], float(values[index + step + 3] >= 1.5))
	var d := Vector3(values[index + step + 4], values[index + step + 5], float(values[index + step + 7] >= 1.5))
	if solver.terrain_aligned:
		if fraction.x >= fraction.y:
			return a + (b - a) * fraction.x + (d - b) * fraction.y
		return a + (c - a) * fraction.y + (d - c) * fraction.x
	if fraction.x + fraction.y <= 1.0:
		return a + (b - a) * fraction.x + (c - a) * fraction.y
	return d + (c - d) * (1.0 - fraction.x) + (b - d) * (1.0 - fraction.y)

func masonry_checkpoints() -> Array[Vector4]:
	var site := Site.new(scene.get_node("Map"))
	var canal := scene.get_node("Map/Props/Канал")
	var rim: PackedVector2Array = canal.get_meta(&"_ember_watercourse_footprint")
	var sign_value := -1.0 if Geometry2D.is_polygon_clockwise(rim) else 1.0
	var bridge_side := Rect2(110.0, 126.5, 13.5, 11.0)
	var points: Array[Vector4] = []
	for i in rim.size():
		var a := rim[i - 1] + site.origin
		var b := rim[i] + site.origin
		var forward := a.direction_to(b)
		var inward := Vector2(-forward.y, forward.x) * sign_value
		var steps := maxi(1, ceili(a.distance_to(b) / 0.1))
		for station in steps:
			var point := a.lerp(b, (float(station) + 0.5) / steps)
			if bridge_side.has_point(point):
				points.append(Vector4(point.x, point.y, inward.x, inward.y))
	return points

func verify_bank_surface() -> bool:
	var points := masonry_checkpoints()
	if points.size() < 160:
		fail("The bridge fixture needs continuous samples along both banks.")
		return false
	var samples: Array[Dictionary] = []
	var worst := 0.0
	var total_gaps := 0
	var total_spills := 0
	camera(7)
	set_stage(2)
	solver.waves_enabled = false
	solver.active = true
	for target in [2.0, 10.0, 18.0]:
		await advance_gate(target - solver.simulated_seconds)
		solver.active = false
		RenderingServer.call_on_render_thread(read_bank_surface)
		var data: PackedByteArray = await bank_surface_read
		var values := data.to_float32_array()
		var gaps := 0
		var spills := 0
		var max_delta := 0.0
		var submerged := 0
		for probe in points:
			var point := Vector2(probe.x, probe.y)
			var inward := Vector2(probe.z, probe.w)
			var channel := bank_render_level(values, point + inward * 0.95)
			if channel.y < 0.45: continue
			submerged += 1
			var wall := bank_render_level(values, point + inward * 0.1)
			var difference := absf(wall.x - channel.x)
			max_delta = maxf(max_delta, difference)
			if difference > 0.085 or wall.y <= 0.006: gaps += 1
			if bank_render_level(values, point - inward * 0.12).y > 0.006: spills += 1
		if submerged < 160:
			fail("The reference stretch was not submerged.")
			return false
		total_gaps += gaps
		total_spills += spills
		worst = maxf(worst, max_delta)
		samples.append({"simulated_s": solver.simulated_seconds, "tested": submerged,
			"gaps": gaps, "wet_behind_wall": spills, "maximum_drop_m": max_delta})
		await snap("bank-%02d" % int(target), true)
		if target == 10.0:
			set_stage(1)
			await snap("bank-10-depth", true)
			set_stage(2)
		solver.active = true
	evidence.bank = {"samples": samples, "max_gap_m": worst, "total_gaps": total_gaps, "total_spills": total_spills}
	camera(2)
	for frame in 28: await process_frame
	await measure(2)
	if total_gaps > 0:
		fail("Wall contact failed at %d samples, maximum elevation error %.3f m." % [total_gaps, worst])
		return false
	if total_spills > 0:
		fail("The reconstructed water crossed the dry side at %d samples." % total_spills)
		return false
	return true

func verify_bank_ends() -> bool:
	var bank := scene.get_node("Map/Props/Канал/Берега")
	var wall := bank.get_node("КаменнаяКладка/ПодпорнаяСтена") as MeshInstance3D
	var walls: Array[MeshInstance3D] = [wall]
	var contacts: PackedFloat32Array = solver.build_wall_contact(walls).to_float32_array()
	var contact_bounds: Rect2i = solver.get("_wall_contact_bounds")
	var bed: PackedFloat32Array = solver.get("_bed_data")
	var phases: Array[Dictionary] = []
	var gaps := 0
	for time in [0.0, 8.0, 18.0]:
		if time > 0.0:
			solver.active = true
			await advance_gate(time - solver.simulated_seconds)
		solver.active = false
		RenderingServer.call_on_render_thread(read_bank_surface)
		var surface: PackedByteArray = await bank_surface_read
		var values := surface.to_float32_array()
		for end in [1, 2]:
			var frame: Transform3D = bank.call("_end_frame", end)
			var to_opening := frame.affine_inverse()
			var center: Vector3 = frame * Vector3(0.0, 0.0, 0.5)
			var center_cell := Vector2i(((Vector2(center.x, center.z) - solver.bounds.position) / solver.cell).round())
			var missing: Array[Dictionary] = []
			var wet := 0
			for z in range(center_cell.y - 12, center_cell.y + 13):
				for x in range(center_cell.x - 12, center_cell.x + 13):
					var point: Vector2 = solver.bounds.position + Vector2(x, z) * solver.cell
					var local := to_opening * Vector3(point.x, center.y, point.y)
					if absf(local.x) >= bank.opening_width_m * 0.5 - 0.06 or local.z < -0.8 or local.z > 4.7:
						continue
					var depth: float = solver.sample_at(point).x
					if depth < 0.1: continue
					wet += 1
					var index: int = (z * solver.dimensions.x + x) * 4
					if values[index + 1] > 0.006: continue
					var at := Vector2i(x, z)
					var distance := 0.0
					if contact_bounds.has_point(at):
						var offset := at - contact_bounds.position
						distance = contacts[(offset.y * contact_bounds.size.x + offset.x) * 4 + 2]
					missing.append({"world": str(point), "opening":str(Vector2(local.x, local.z)), "depth_m":depth,
						"bed_m":bed[index], "render_depth_m":values[index + 1], "wall_distance_m":distance})
			if wet < 60:
				push_error("The canal opening fixture could not sample enough submerged cells.")
				return false
			gaps += missing.size()
			phases.append({"seconds":solver.simulated_seconds, "end":end, "wet":wet, "gaps":missing})
			if time == 8.0:
				rig.fov = 44.0
				rig.position = center + Vector3.UP * 7.5
				rig.look_at(center, frame.basis.z)
				terrain_focus.position = center
				set_stage(1)
				await wet_shore_image()
				await snap("canal-opening-%d" % end, true)
	evidence.bank_ends = phases
	if gaps > 0:
		push_error("Wet simulated cells were cut from the open canal ends: %d." % gaps)
		return false
	return true

func verify_shore_runup() -> bool:
	var road_point := Vector2(197.0, 148.0)
	var toe := Vector2(195.5, 156.0)
	var swash := Vector2(194.5, 156.0)
	var dry := Vector2(194.0, 156.0)
	var road_at := Vector2i(((road_point - solver.bounds.position) / solver.cell).round())
	var bed: PackedFloat32Array = solver.get("_bed_data")
	var road_floor: float = bed[(road_at.y * solver.dimensions.x + road_at.x) * 4]
	var starting_depth: float = solver.sample_at(road_point).x
	evidence.runup = {"road_floor_m": road_floor, "road_start_depth_m": starting_depth}
	if road_floor < solver.sea_level + 0.1 or starting_depth > 0.001:
		fail("Terrain below the masonry was used as the water floor.")
		return false
	camera(8)
	solver.waves_enabled = true
	solver.active = true
	var reached_at := -1.0
	var receded_at := -1.0
	var touched_outside := false
	var peak := 0.0
	var paving_peak := 0.0
	var rows: Array[Dictionary] = []
	for sample in range(1, 41):
		await advance_gate(maxf(0.0, float(sample) - solver.simulated_seconds))
		var state: Vector4 = solver.sample_at(swash)
		var time: float = solver.simulated_seconds
		peak = maxf(peak, state.x)
		var paving_depth: float = solver.sample_at(road_point).x
		paving_peak = maxf(paving_peak, paving_depth)
		rows.append({"time_s": time, "toe_m": solver.sample_at(toe).x, "swash_m": state.x,
			"higher_sand_m": solver.sample_at(dry).x, "paving_m": paving_depth})
		if state.x > 0.012 and reached_at < 0.0:
			reached_at = time
			await snap("shore-rising", true)
		if solver.sample_at(dry).x > 0.008: touched_outside = true
		if reached_at > 0.0 and state.x < 0.002:
			receded_at = time
			await snap("shore-receded", true)
			break
	evidence.runup.samples = rows
	evidence.runup.reached_at_s = reached_at
	evidence.runup.receded_at_s = receded_at
	evidence.runup.peak_depth_m = peak
	evidence.runup.paving_peak_depth_m = paving_peak
	evidence.runup.higher_sand_wet = touched_outside
	if reached_at < 0.0 or receded_at <= reached_at or touched_outside:
		fail("The wet front did not wet and dry the swash cell below the upper beach.")
		return false
	solver.active = false
	RenderingServer.call_on_render_thread(read_bank_surface)
	var visual: PackedByteArray = await bank_surface_read
	var contact := verify_dry_contact(visual.to_float32_array(), bed)
	evidence.runup.dry_contact = contact
	if contact.checked < 8 or contact.max_vertical_gap_m > 0.0001:
		fail("The last triangles did not meet the simulated beach at zero depth.")
		return false
	solver.active = true
	camera(5)
	await measure(5, true)
	await capture_shore_runup(reached_at - 2.0)
	return true

func verify_dry_contact(values: PackedFloat32Array, bed: PackedFloat32Array) -> Dictionary:
	var start := Vector2i(((Vector2(192.0, 153.0) - solver.bounds.position) / solver.cell).ceil())
	var end := Vector2i(((Vector2(198.0, 159.5) - solver.bounds.position) / solver.cell).floor())
	var stride: int = solver.dimensions.x * 4
	var maximum := 0.0
	var count := 0
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var i := z * stride + x * 4
			if values[i + 1] >= 0.0: continue
			var wet_neighbor := maxf(maxf(values[i - 3], values[i + 5]),
				maxf(values[i - stride + 1], values[i + stride + 1]))
			if wet_neighbor <= 0.001: continue
			maximum = maxf(maximum, absf(values[i] - bed[i] - values[i + 1]))
			count += 1
	return {"checked": count, "max_vertical_gap_m": maximum}

func read_moisture(point: Vector2) -> void:
	var rd := RenderingServer.get_rendering_device()
	var texture: Texture2DRD = solver.get("_moisture")
	var at := Vector2i(((point - solver.bounds.position) / solver.cell).round())
	var index: int = at.y * solver.dimensions.x + at.x
	var detail_size: Vector2i = solver.get("_shore_detail_size")
	var fine := shore_detail_texel(point)
	var detail_index := fine.y * detail_size.x + fine.x
	var use_detail := fine.x >= 0
	if use_detail: texture = solver.get("_shore_detail_moisture")
	var amount := rd.texture_get_data(texture.texture_rd_rid, 0).decode_float((detail_index if use_detail else index) * 4)
	var depth := rd.texture_get_data(solver.get("_state0"), 0).decode_float(index * 16)
	var surface: Texture2DRD = solver.get("_levels")
	var levels := rd.texture_get_data(surface.texture_rd_rid, 0)
	var visible_depth := levels.decode_float(index * 16 + 4)
	if use_detail:
		var ground: Texture2DRD = solver.get("_shore_detail_ground")
		var ground_bytes := rd.texture_get_data(ground.texture_rd_rid, 0)
		var height := ground_bytes.decode_float(detail_index * 8)
		var deck := ground_bytes.decode_float(detail_index * 8 + 4)
		var water_contact := bank_render_contact(levels.to_float32_array(), point)
		var shore_band := 1.0 - smoothstep(0.32, 0.55, absf(water_contact.x - solver.sea_level))
		var influence := maxf(smoothstep(-0.55, -0.40, water_contact.y), shore_band * smoothstep(0.64, 0.98, water_contact.z))
		influence *= 1.0 - smoothstep(deck - 0.06, deck, water_contact.x)
		var correction := clampf(water_contact.x - height - water_contact.y, -0.04, 0.04)
		visible_depth = lerpf(water_contact.y, lerpf(water_contact.y + correction, water_contact.x - height, shore_band), influence)
	moisture_read.emit.call_deferred(amount, depth, visible_depth)

func wet_shore_image() -> Image:
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func wet_luminance(frame: Image, point: Vector2i) -> float:
	var luminance := 0.0
	for y in range(-2, 3):
		for x in range(-2, 3):
			luminance += frame.get_pixelv(point + Vector2i(x, y)).get_luminance()
	return luminance / 25.0

func verify_wet_shore() -> bool:
	if solver.get("_wet_ground") == null:
		fail("The Terrain3D moisture material was not installed.")
		return false
	var sample := Vector2(194.5, 156.0)
	var land := scene.get_node("Map/Terrain3D") as Terrain3D
	var dry_material: Terrain3DMaterial = solver.get("_dry_ground")
	RenderingServer.call_on_render_thread(read_moisture.bind(sample))
	var starting: Array = await moisture_read
	var touched := false
	var after: Array = []
	solver.waves_enabled = true
	for step in range(1, 57):
		var target := step * 0.5
		solver.active = true
		await advance_gate(maxf(0.0, target - solver.simulated_seconds))
		solver.active = false
		RenderingServer.call_on_render_thread(read_moisture.bind(sample))
		after = await moisture_read
		touched = touched or after[1] > 0.012
		if touched and after[1] < 0.002 and after[2] < -0.004 and after[0] > 0.21: break
	evidence.wet_shore = {"starting_moisture": starting[0], "after_recede_moisture": after[0],
		"after_recede_depth": after[1], "visible_depth": after[2], "recede_simulated_s": solver.simulated_seconds}
	if starting[0] > 0.001 or not touched or after[1] >= 0.002 or after[2] >= -0.004 or after[0] < 0.21:
		fail("The beach did not retain wetness after the water receded.")
		return false
	var height := land.data.get_surface_height(Vector3(sample.x, 0, sample.y))
	sea_shore_view(Vector2(192.4, 155.8), Vector3(196.1, -0.45, 156.05), 1.0)
	var pixel := Vector2i(rig.unproject_position(Vector3(sample.x, height, sample.y)))
	solver.set_shore_wetness_visible(false)
	var off := await wet_shore_image()
	solver.set_shore_wetness_visible(true)
	var on := await wet_shore_image()
	var darkening := wet_luminance(off, pixel) - wet_luminance(on, pixel)
	evidence.wet_shore.darker_by = darkening
	for row in [[off, "shore-trace-off"], [on, "shore-trace-on"]]:
		var img: Image = row[0]
		img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		img.save_png(output.path_join(row[1] + ".png"))
	if darkening < 0.055:
		fail("The exposed wet sand did not visibly darken at the reference pixel.")
		return false
	var drying: Array[Dictionary] = []
	var previous := after
	var faded := 0.0
	var fade_rate := 0.0
	solver.waves_enabled = false
	for attempt in 48:
		var before_time: float = solver.simulated_seconds
		solver.active = true
		await advance_gate(0.25)
		solver.active = false
		RenderingServer.call_on_render_thread(read_moisture.bind(sample))
		var later: Array = await moisture_read
		drying.append({"seconds": solver.simulated_seconds, "moisture": later[0], "depth_m": later[1], "visible_depth": later[2]})
		if previous[2] < 0.0 and later[2] < 0.0:
			var loss := float(previous[0]) - float(later[0])
			var rate: float = loss / (solver.simulated_seconds - before_time)
			if rate > fade_rate:
				faded = loss
				fade_rate = rate
			if fade_rate > 0.08: break
		previous = later
	evidence.wet_shore.moisture_lost_while_exposed = faded
	evidence.wet_shore.moisture_loss_per_second = fade_rate
	evidence.wet_shore.drying = drying
	await snap("shore-trace-fading", true)
	if fade_rate <= 0.08:
		fail("The wet trace did not fade while exposed between waves.")
		return false
	var site := Site.new(scene.get_node("Map") as EmberMapLoader)
	solver.preview_profiles(RunoffGrid.profiles_for(site, water, site.read_plan()))
	for frame in 6: await process_frame
	RenderingServer.call_on_render_thread(read_moisture.bind(sample))
	var reset: Array = await moisture_read
	evidence.wet_shore.after_reset_moisture = reset[0]
	if reset[0] > 0.001:
		fail("Starting over did not clear the wet trace.")
		return false
	solver.waves_enabled = true
	solver.active = true
	camera(5)
	await advance_gate(24.0)
	await measure(5, true)
	water.set_physics_process(false)
	solver.queue_free()
	for frame in 6: await process_frame
	if land.material != dry_material:
		fail("The original terrain material was not restored when leaving runoff.")
		return false
	return true

func verify_retreat() -> bool:
	var site := Site.new(scene.get_node("Map"))
	var land: Terrain3D = site.terrain
	var band := Rect2(189.0, 143.0, 22.0, 25.0)
	var paving := PackedVector3Array()
	for node in site.props.get_children():
		var road := node as MeshInstance3D
		if road == null or road.mesh == null or not road.has_meta(Site.ROAD): continue
		var transform := road.global_transform
		var box := transform * road.get_aabb()
		if not band.intersects(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))): continue
		var faces := road.mesh.get_faces()
		var previous := paving.size()
		for i in range(0, faces.size(), 3):
			var a := transform * faces[i]
			var b := transform * faces[i + 1]
			var c := transform * faces[i + 2]
			var middle := (a + b + c) / 3.0
			if not band.has_point(Vector2(middle.x, middle.z)): continue
			for point in [middle, middle.lerp(a, 0.7), middle.lerp(b, 0.7), middle.lerp(c, 0.7)]:
				paving.append(point)
		print("RETREAT ROAD ", road.name, " ", box, " samples=", paving.size() - previous)
	var phases: Array[Dictionary] = []
	var maximum_corner := 0.0
	var maximum_paving := 0.0
	var bed: PackedFloat32Array = solver.get("_bed_data")
	var seam_frames: Array[Dictionary] = []
	var visible_recovered := 0
	var new_blue_on_road := 0
	var ramp_samples := 0
	var max_missing_depth := 0.0
	RenderingServer.call_on_render_thread(read_detail_ground)
	var detail_bytes: PackedByteArray = await detail_ground_read
	var detail := detail_bytes.to_float32_array()
	camera(8)
	for target in [8.0, 10.0, 12.0, 13.0, 14.0, 15.0, 16.0, 18.0, 20.0, 24.0]:
		solver.active = true
		await advance_gate(maxf(0.0, target - solver.simulated_seconds))
		solver.active = false
		RenderingServer.call_on_render_thread(read_bank_surface)
		var data: PackedByteArray = await bank_surface_read
		var values := data.to_float32_array()
		for point in [Vector2(199.25, 138.0), Vector2(198.75, 140.0), Vector2(197.50, 144.0)]:
			var sample := bank_render_contact(values, point)
			var exact_depth := sample.x - terrain_triangle_height(land, point)
			if sample.y >= -0.55 or exact_depth < 0.1 or absf(sample.x - solver.sea_level) > 0.30: continue
			ramp_samples += 1
			max_missing_depth = maxf(max_missing_depth, exact_depth - detail_depth(sample, point, land, detail))
		var front := PackedFloat32Array()
		for strip in range(1530, 1591):
			var z := strip * 0.1
			var dry := 191.0
			var wet := 200.0
			for iteration in 13:
				var x := (dry + wet) * 0.5
				if bank_render_level(values, Vector2(x, z)).y > 0.0: wet = x
				else: dry = x
			front.append(wet)
		var corner := 0.0
		for i in range(1, front.size() - 1):
			corner = maxf(corner, absf(front[i - 1] - 2.0 * front[i] + front[i + 1]))
		var leakage := 0.0
		var leaks := 0
		var leak_at := Vector3.ZERO
		var wet_floor_nodes := 0
		for point in paving:
			var xz := Vector2(point.x, point.z)
			var sample := bank_render_contact(values, xz)
			if sample.x < point.y + 0.003: continue
			if detail_depth(sample, xz, land, detail) < 0.002: continue
			var at := Vector2i(((xz - solver.bounds.position) / solver.cell).round())
			var floor_height := bed[(at.y * solver.dimensions.x + at.x) * 4]
			if floor_height >= point.y - 0.018 and solver.sample_at(xz).x > 0.008: wet_floor_nodes += 1
			if sample.x - point.y > leakage: leak_at = point
			leakage = maxf(leakage, sample.x - point.y)
			leaks += 1
		maximum_corner = maxf(maximum_corner, corner)
		maximum_paving = maxf(maximum_paving, leakage)
		phases.append({"seconds": solver.simulated_seconds, "corner_m": corner, "leak_m": leakage,
			"wet_paving_samples": leaks, "with_wet_floor_node": wet_floor_nodes, "leak_at": str(leak_at)})
		await snap("retreat-%02d" % int(target), true)
		if target in [13.0, 18.0, 20.0, 24.0]:
			var comparison := await compare_detail_at_road(int(target), values)
			seam_frames.append(comparison)
			visible_recovered += int(comparison.restored_visible_samples)
			new_blue_on_road += int(comparison.new_blue_on_road)
		if target in [15.0, 20.0, 24.0]:
			sea_shore_view(Vector2(191.8, 159.5), Vector3(194.7, 0.1, 153.2), 5.0)
			await snap("retreat-oblique-%02d" % int(target), true)
			camera(8)
	evidence.retreat = {"road_samples": paving.size(), "corner_m": maximum_corner,
		"leak_m": maximum_paving, "phases": phases, "detail_comparison": seam_frames,
		"ramp_samples": ramp_samples, "ramp_max_missing_depth_m": max_missing_depth,
		"detail_size": str(solver.get("_shore_detail_size")),
		"detail_pages": solver.get("_shore_page_count")}
	if maximum_corner > 0.04 or maximum_paving > 0.005 or paving.is_empty() or new_blue_on_road > 0:
		push_error("Retreat edge kinks %.3f m or crosses the road by %.3f m." % [maximum_corner, maximum_paving])
		return false
	if visible_recovered < 4:
		push_error("The detailed waterline did not restore visible water at the road seam.")
		return false
	if ramp_samples < 3 or max_missing_depth > 0.03:
		push_error("The road grid clipped the backed water above the coastal ramp.")
		return false
	solver.active = true
	camera(5)
	await measure(5, true)
	evidence.frames.back().detail = true
	solver.set_shore_detail_visible(false)
	camera(5)
	await measure(5, true)
	evidence.frames.back().detail = false
	solver.set_shore_detail_visible(true)
	return true

func read_detail_ground() -> void:
	var texture: Texture2DRD = solver.get("_shore_detail_ground")
	var bytes := RenderingServer.get_rendering_device().texture_get_data(texture.texture_rd_rid, 0)
	detail_ground_read.emit.call_deferred(bytes)

func shore_detail_texel(point: Vector2) -> Vector2i:
	var tile_length: float = RunoffGrid.SHORE_TILE_CELLS * solver.cell
	var grid: Vector2 = (point - solver.bounds.position) / tile_length
	var tile := Vector2i(grid.floor())
	var extent: Vector2i = solver.get("_shore_detail_grid")
	if not Rect2i(Vector2i.ZERO, extent).has_point(tile): return -Vector2i.ONE
	var table: PackedFloat32Array = solver.get("_shore_page_table")
	var lookup: Vector2i = solver.get("_shore_lookup_size")
	var slot := int(table[(tile.y * lookup.x + tile.x) * 2]) - 1
	if slot < 0: return -Vector2i.ONE
	var columns: int = solver.get("_shore_atlas_columns")
	var page_extent: int = solver.get("_shore_page_extent")
	var origin := Vector2i(slot % columns, floori(float(slot) / columns)) * page_extent
	var step: float = solver.get("_shore_detail_step")
	return origin + Vector2i(((grid - Vector2(tile)) * (tile_length / step)).round()) + Vector2i.ONE * RunoffGrid.SHORE_TILE_HALO

func detail_depth(surface: Vector3, point: Vector2, land: Terrain3D, detail: PackedFloat32Array) -> float:
	var size: Vector2i = solver.get("_shore_detail_size")
	var pixel := shore_detail_texel(point)
	if pixel.x < 0: return surface.y
	var deck := detail[(pixel.y * size.x + pixel.x) * 2 + 1]
	var marine := 1.0 - smoothstep(0.32, 0.55, absf(surface.x - solver.sea_level))
	var blend := maxf(smoothstep(-0.55, -0.40, surface.y), marine * smoothstep(0.64, 0.98, surface.z))
	blend *= 1.0 - smoothstep(deck - 0.06, deck, surface.x)
	var depth := surface.x - terrain_triangle_height(land, point)
	return lerpf(surface.y, lerpf(surface.y + clampf(depth - surface.y, -0.04, 0.04), depth, marine), blend)

func compare_detail_at_road(phase: int, levels: PackedFloat32Array) -> Dictionary:
	var land := scene.get_node("Map/Terrain3D") as Terrain3D
	var probes := PackedVector2Array()
	for z in range(2980, 2997):
		for x in range(3935, 3988):
			var point := Vector2(x, z) * 0.05
			var water_top := bank_render_level(levels, point)
			if water_top.y >= 0 or water_top.x - terrain_triangle_height(land, point) < 0.02: continue
			var pixel := rig.unproject_position(Vector3(point.x, water_top.x, point.y))
			if Rect2(Vector2.ONE, root.get_visible_rect().size - Vector2.ONE * 2.0).has_point(pixel):
				probes.append(pixel)
	solver.set_shore_detail_visible(false)
	var before := await wet_shore_image()
	solver.set_shore_detail_visible(true)
	var after := await wet_shore_image()
	var water_pixels := 0
	for pixel in probes:
		var old := before.get_pixelv(Vector2i(pixel))
		var new := after.get_pixelv(Vector2i(pixel))
		if new.b - new.r > 0.13 and new.b - old.b > 0.06: water_pixels += 1
	var blue_on_road := 0
	# This screen rectangle contains the upper paving in the locked low view.
	for y in range(250, 391, 4):
		for x in range(50, 321, 4):
			var old := before.get_pixel(x, y)
			var new := after.get_pixel(x, y)
			if old.r > old.b and new.b - new.r > 0.11 and new.b - old.b > 0.05:
				blue_on_road += 1
	for pair in [[before, "previous"], [after, "detail"]]:
		var screenshot: Image = pair[0]
		screenshot.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		screenshot.save_png(output.path_join("contact-%02d-%s.png" % [phase, pair[1]]))
	return {"phase": phase, "projected_candidates": probes.size(), "restored_visible_samples": water_pixels,
		"new_blue_on_road": blue_on_road}

func verify_normals() -> bool:
	camera(5)
	solver.active = true
	await advance_gate(22.0)
	solver.active = false
	var shots: Array[Image] = []
	var labels := ["flat", "swell", "ripples", "combined"]
	for i in labels.size():
		solver.set_normal_view(i + 1)
		var frame := await wet_shore_image()
		shots.append(frame)
		var preview := frame.duplicate()
		preview.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		preview.save_png(output.path_join("normals-" + labels[i] + ".png"))
	var saved_time: float = solver.simulated_seconds
	solver.set_normal_view(3)
	solver.simulated_seconds += 0.37
	var ripples_later := await wet_shore_image()
	solver.simulated_seconds = saved_time
	solver.set_normal_view(0)
	await snap("stage07-water", true)
	var changes := {
		"swell": normal_changed_samples(shots[0], shots[1], shots[0]),
		"ripples": normal_changed_samples(shots[0], shots[2], shots[0]),
		"combined_vs_swell": normal_changed_samples(shots[1], shots[3], shots[0]),
		"combined_vs_ripples": normal_changed_samples(shots[2], shots[3], shots[0]),
		"ripples_over_time": normal_changed_samples(shots[2], ripples_later, shots[0])
	}
	evidence.normals_changed_samples = changes
	var authored := Vector2(water.runoff_normal_swell, water.runoff_normal_ripples)
	solver.set_normal_view(3)
	solver.waves_enabled = false
	var calm := await wet_shore_image()
	solver.set_normal_view(1)
	var calm_flat := await wet_shore_image()
	# The river can keep its own ruffles when the marine wind is off.
	evidence.calm_difference = normal_changed_samples(calm_flat, calm, calm_flat, Rect2i(350, 1160, 1800, 190))
	solver.waves_enabled = true
	solver.set_normal_view(0)
	if changes.values().min() < 40 or evidence.calm_difference > 15:
		push_error("Both water normals must render independently. Ripple motion and calm view must follow the wind.")
		return false
	rig.fov = 43.0
	rig.position = Vector3(202.0, 10.0, 158.0)
	rig.look_at(Vector3(199.0, 0.0, 158.0))
	terrain_focus.position = Vector3(197.0, 0.0, 158.0)
	solver.set_normal_view(5)
	var relief := await wet_shore_image()
	relief.save_png(output.path_join("ripple-heights.png"))
	solver.set_normal_view(3)
	await wet_shore_image()
	await snap("ripple-normals-close")
	solver.set_caustics_visible(true)
	solver.set_normal_view(0)
	await wet_shore_image()
	await snap("ripple-water-close")
	if not await verify_ripple_controls(): return false
	var site := Site.new(scene.get_node("Map"))
	var profiles := RunoffGrid.profiles_for(site, water, site.read_plan())
	for enabled in [false, true, true, false]:
		water.runoff_normal_swell = authored.x if enabled else 0.0
		water.runoff_normal_ripples = authored.y if enabled else 0.0
		camera(5)
		solver.preview_profiles(profiles)
		solver.active = true
		await advance_gate(22.0)
		await measure(5, true)
		evidence.frames.back().normals = enabled
	water.runoff_normal_swell = authored.x
	water.runoff_normal_ripples = authored.y
	var original_pattern: int = water.runoff_normal_ripple_pattern
	var original_mix: float = water.runoff_normal_ripple_cell_blend
	water.runoff_normal_ripple_pattern = 1
	water.runoff_normal_ripple_cell_blend = 0.5
	solver.preview_profiles(profiles)
	solver.active = true
	await advance_gate(22.0)
	await measure(5, true)
	evidence.frames.back().ripple_mix = 0.5
	water.runoff_normal_ripple_pattern = original_pattern
	water.runoff_normal_ripple_cell_blend = original_mix
	return true

func verify_ripple_controls() -> bool:
	var profile := {
		&"runoff_normal_ripple_pattern": 1,
		&"runoff_normal_ripple_cell_blend": 0.65,
		&"runoff_normal_ripple_invert": true,
		&"runoff_normal_ripple_speed": 0.33,
		&"runoff_normal_ripple_ridge_width": 1.6,
		&"runoff_normal_ripple_corner_softness": 0.83,
		&"runoff_normal_ripple_shape_variation": 0.41,
		&"runoff_normal_ripple_height_variation": 0.24,
		&"runoff_normal_ripples": 0.65,
		&"runoff_normal_ripple_size": 1.25,
	}
	var stored := Water.new()
	var undo := UndoRedo.new()
	undo.create_action("Tune wind ripples")
	for property in profile:
		undo.add_do_property(water, property, profile[property])
		undo.add_undo_property(water, property, water.get(property))
		stored.set(property, profile[property])
	undo.commit_action()
	var packed := PackedScene.new()
	var path := "user://runoff-ripple-settings-%d.tscn" % OS.get_process_id()
	var saved_ok := packed.pack(stored) == OK and ResourceSaver.save(packed, path) == OK
	stored.free()
	var reopened := (load(path) as PackedScene).instantiate() if saved_ok else null
	var round_trip := reopened != null
	if reopened != null:
		for property in profile:
			var value: Variant = reopened.get(property)
			var expected: Variant = profile[property]
			round_trip = round_trip and (is_equal_approx(value, expected) if expected is float else value == expected)
		reopened.free()
	if saved_ok: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	solver.update_caustic_light()
	var material: ShaderMaterial = solver.get("_material")
	var authored_mix: Vector2 = material.get_shader_parameter("runoff_ripple_mix_sign")
	var authored_shape: Vector4 = material.get_shader_parameter("runoff_ripple_cell_shape")
	var optics: bool = solver.optics_visible
	solver.set_optics_visible(false)
	solver.set_caustics_visible(false)
	var switched_mix: Vector2 = material.get_shader_parameter("runoff_ripple_mix_sign")
	var switched_shape: Vector4 = material.get_shader_parameter("runoff_ripple_cell_shape")
	var survives_shader_change: bool = material.get_shader_parameter("runoff_ripple_pattern") == 1 \
		and switched_mix.is_equal_approx(Vector2(0.65, -1.0)) \
		and switched_shape.is_equal_approx(authored_shape) and authored_shape.is_equal_approx(Vector4(1.6, 0.83, 0.41, 0.24))
	solver.set_optics_visible(optics)
	solver.set_caustics_visible(true)
	solver.set_normal_view(5)
	var tuned := await wet_shore_image()
	var changed := {}
	var probes := {
		&"runoff_normal_ripple_cell_blend": 0.0, &"runoff_normal_ripple_invert": false,
		&"runoff_normal_ripple_speed": 0.0, &"runoff_normal_ripple_ridge_width": 0.5,
		&"runoff_normal_ripple_corner_softness": 0.0, &"runoff_normal_ripple_shape_variation": 0.0,
		&"runoff_normal_ripple_height_variation": 0.0, &"runoff_normal_ripple_size": 0.5,
	}
	for property in probes:
		water.set(property, probes[property])
		solver.update_caustic_light()
		changed[property] = caustic_changed_pixels(tuned, await wet_shore_image(), 0.006)
		water.set(property, profile[property])
	undo.undo()
	solver.update_caustic_light()
	var reverted := not authored_mix.is_equal_approx(material.get_shader_parameter("runoff_ripple_mix_sign"))
	undo.redo()
	solver.update_caustic_light()
	var redone := authored_mix.is_equal_approx(material.get_shader_parameter("runoff_ripple_mix_sign"))
	undo.undo()
	var original: int = water.runoff_normal_ripple_pattern
	var prior: Image
	var pattern_changes := []
	for pattern in 4:
		water.runoff_normal_ripple_pattern = pattern
		solver.update_caustic_light()
		var frame := await wet_shore_image()
		if prior != null: pattern_changes.append(caustic_changed_pixels(prior, frame, 0.008))
		prior = frame.duplicate()
		frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		frame.save_png(output.path_join("ripple-pattern-%d.png" % pattern))
	water.runoff_normal_ripple_pattern = original
	solver.update_caustic_light()
	solver.set_normal_view(0)
	evidence.ripple_controls = {"round_trip":round_trip, "undo":reverted, "redo":redone,
		"shader_switch":survives_shader_change, "pattern_changes":pattern_changes, "control_changes":changed}
	if round_trip and reverted and redone and survives_shader_change and pattern_changes.min() > 30 and changed.values().min() > 8:
		return true
	push_error("Ripple control regression: %s" % str(evidence.ripple_controls))
	return false

func normal_changed_samples(before: Image, after: Image, flat: Image,
		area := Rect2i(120, 160, 2350, 1210), threshold := 0.015) -> int:
	var changed := 0
	for y in range(area.position.y, area.end.y, 12):
		for x in range(area.position.x, area.end.x, 12):
			var base := flat.get_pixel(x, y)
			if absf(base.r - base.g) > 0.03 or base.b - maxf(base.r, base.g) < 0.12: continue
			var delta := before.get_pixel(x, y) - after.get_pixel(x, y)
			if maxf(absf(delta.r), absf(delta.g)) > threshold: changed += 1
	return changed

func read_coastal_moisture() -> void:
	var rd := RenderingServer.get_rendering_device()
	var coarse: Texture2DRD = solver.get("_moisture")
	var detail: Texture2DRD = solver.get("_shore_detail_moisture")
	coast_moisture_read.emit.call_deferred(rd.texture_get_data(coarse.texture_rd_rid, 0),
		rd.texture_get_data(detail.texture_rd_rid, 0))

func wet_page_pairs() -> Array[Dictionary]:
	var pairs: Array[Dictionary] = []
	var terrain := scene.get_node("Map/Terrain3D") as Terrain3D
	var span: float = solver.cell * RunoffGrid.SHORE_TILE_CELLS
	var origin: Vector2 = solver.bounds.position
	for axis in 2:
		var across := 1 - axis
		var first := Vector2(48, 46)
		var last := Vector2(212, 188)
		for border in range(ceili((first[axis] - origin[axis]) / span), floori((last[axis] - origin[axis]) / span) + 1):
			for along in range(ceili(first[across] * 5.0), floori(last[across] * 5.0)):
				var point := Vector2.ZERO
				point[axis] = origin[axis] + float(border) * span
				point[across] = float(along) * 0.2
				var offset := Vector2.ZERO
				offset[axis] = 0.045
				var a := point - offset
				var b := point + offset
				var texel_a := shore_detail_texel(a)
				var texel_b := shore_detail_texel(b)
				if (texel_a.x >= 0) == (texel_b.x >= 0): continue
				var ground_a := terrain.data.get_surface_height(Vector3(a.x, 0.0, a.y))
				var ground_b := terrain.data.get_surface_height(Vector3(b.x, 0.0, b.y))
				if ground_a < 0.035 or ground_b < 0.035 or absf(ground_a - ground_b) > 0.04: continue
				pairs.append({"a":Vector3(a.x, ground_a, a.y), "b":Vector3(b.x, ground_b, b.y),
					"texel":texel_a if texel_a.x >= 0 else texel_b})
	return pairs

func coastal_wave_camera() -> void:
	var target := Vector3(195.7, 0.0, 156.0)
	rig.fov = 45.0
	rig.position = Vector3(201.0, 7.0, 156.0)
	rig.look_at(target)
	terrain_focus.position = target

func verify_wave_review() -> bool:
	var height: float = water.runoff_wave_height
	# Exercise the same property path as the preview control without warming up again.
	water.runoff_wave_height = 0.0
	var material: ShaderMaterial = solver.get("_material")
	var calm_amplitudes: PackedFloat32Array = material.get_shader_parameter("runoff_wave_amplitudes")
	water.runoff_wave_height = height
	var live_amplitudes: PackedFloat32Array = material.get_shader_parameter("runoff_wave_amplitudes")
	if calm_amplitudes[2] != 0.0 or live_amplitudes[2] <= 0.0:
		fail("The wave height control did not update the live surface material.")
		return false
	solver.waves_enabled = true
	if coast_obstacle:
		gate.show()
		RenderingServer.call_on_render_thread(solver._refresh_barriers.bind(solver.build_barriers().to_byte_array()))
	coastal_wave_camera()
	var phases: Array[Dictionary] = []
	var probes := [Vector2(196.5, 156.0), Vector2(195.5, 156.0), Vector2(196.0, 155.0), Vector2(196.0, 157.0)]
	for frame in 40:
		# Step exactly the same production GPU solver in both paired captures.
		# The preview's real-time accumulator is paused during readback.
		var pairs := 496 if frame == 0 else 6
		while pairs > 0:
			var batch := mini(pairs, 16)
			RenderingServer.call_on_render_thread(solver._advance.bind(batch, Vector3.ZERO, false,
				solver.simulated_seconds, true, true))
			solver.simulated_seconds += RunoffGrid.TIME_STEP * 2.0 * batch
			pairs -= batch
			await process_frame
		if frame % 4 == 0:
			solver.sample_now()
			for wait_frame in 8: await process_frame
			var vectors := []
			for x in range(389, 404):
				for z in range(304, 321):
					var point := Vector2(x, z) * 0.5
					var state: Vector4 = solver.sample_at(point)
					var velocity := Vector2(state.y, state.z)
					if state.x < 0.025 or velocity.length() < 0.035: continue
					var start := Vector3(point.x, 0.0, point.y)
					start.y = solver.surface_at(start) + 0.02
					var finish := start + Vector3(velocity.x, 0.0, velocity.y).limit_length(0.7) * 1.25
					var a := rig.unproject_position(start) * 0.5
					var b := rig.unproject_position(finish) * 0.5
					vectors.append([a.x, a.y, b.x, b.y, velocity.length()])
			var states := []
			for point in probes:
				var state: Vector4 = solver.sample_at(point)
				states.append([state.x, state.y, state.z])
			phases.append({"frame":frame, "seconds":solver.simulated_seconds, "vectors":vectors, "probes":states})
		await snap("wave-%02d" % frame, true)
	evidence.wave_review = {"wave_height_m":height, "wall":coast_obstacle, "phases":phases}
	if not coast_obstacle:
		sea_shore_view(Vector2(193.0, 156.0), Vector3(197.0, -0.15, 156.0), 1.2)
		solver.set_optics_visible(true)
		await wet_shore_image()
		await snap("sand-wet")
		solver.set_shore_wetness_visible(false)
		await wet_shore_image()
		await snap("sand-wetness-off")
		solver.set_shore_wetness_visible(true)
		solver.set_draw_enabled(false)
		await wet_shore_image()
		await snap("sand-ground-only")
		solver.set_draw_enabled(true)
		camera(5)
		set_stage(5)
		solver.set_normal_view(3)
		await wet_shore_image()
		await snap("ripples-sea")
		set_stage(1)
		solver.set_optics_visible(true)
		solver.active = true
		await measure(5, true)
	return not phases.is_empty() and phases[0].vectors.size() > 10

func verify_coastal_shape() -> bool:
	camera(5)
	var pairs := wet_page_pairs()
	var phases: Array[Dictionary] = []
	var greatest := 0.0
	var direction: Vector2
	var center := Vector3.ZERO
	var extent: Vector2i = solver.get("_shore_detail_size")
	if coast_obstacle:
		gate.show()
		await create_timer(0.15).timeout
	for target in [16.0, 18.0, 20.0, 23.0, 26.0, 30.0]:
		solver.active = true
		await advance_gate(target - solver.simulated_seconds)
		solver.active = false
		var row := []
		for z in range(146, 172):
			var state: Vector4 = solver.sample_at(Vector2(198.0, z))
			row.append([state.x, state.y, state.z])
		var near_wall := []
		for sample_at in [Vector2(196.5, 156.0), Vector2(195.5, 156.0),
				Vector2(196.0, 155.0), Vector2(196.0, 157.0),
				Vector2(195.5, 154.5), Vector2(195.5, 157.5)]:
			var sample: Vector4 = solver.sample_at(sample_at)
			near_wall.append([sample.x, sample.y, sample.z])
		phases.append({"seconds":solver.simulated_seconds, "shore_flow":row, "around_wall":near_wall})
		if target == 18.0 or target == 23.0:
			if coast_obstacle:
				rig.position = Vector3(199.5, 4.8, 158.5)
				rig.look_at(Vector3(195.0, 0.0, 156.0))
				terrain_focus.position = Vector3(195.0, 0.0, 156.0)
			else:
				camera(3)
			await wet_shore_image()
			await snap("coastal-front-%02d" % int(target), true)
			if coast_obstacle and target == 18.0:
				set_stage(3)
				for frame in 8:
					if frame > 0:
						solver.active = true
						await advance_gate(0.15)
					solver.active = false
					await snap("coastal-wall-%02d" % frame, true)
				set_stage(1)
		RenderingServer.call_on_render_thread(read_coastal_moisture)
		var fields: Array = await coast_moisture_read
		var coarse: PackedFloat32Array = fields[0].to_float32_array()
		var detail: PackedFloat32Array = fields[1].to_float32_array()
		var best: Dictionary = {}
		for pair in pairs:
			var a: Vector3 = pair.a
			var b: Vector3 = pair.b
			var point := a.lerp(b, 0.5)
			var flat := Vector2(point.x, point.z)
			var contact: Vector4 = solver.sample_at(flat)
			if contact.x > 0.10: continue
			var cell_at := Vector2i(((flat - solver.bounds.position) / solver.cell).round())
			var texel: Vector2i = pair.texel
			var low := coarse[cell_at.y * solver.dimensions.x + cell_at.x]
			var high := detail[texel.y * extent.x + texel.x]
			var delta := absf(smoothstep(0.16, 0.52, low) - smoothstep(0.16, 0.52, high))
			if delta <= greatest: continue
			greatest = delta
			center = point
			best = pair
			direction = Vector2(b.x - a.x, b.z - a.z).normalized()
		if best.is_empty(): continue
		rig.fov = 42.0
		rig.position = center + Vector3.UP * 3.8
		rig.look_at(center, Vector3.FORWARD)
		terrain_focus.position = center
		solver.set_draw_enabled(false)
		var wet := await wet_shore_image()
		wet.save_png(output.path_join("wet-seam.png"))
		solver.set_shore_wetness_visible(false)
		var dry := await wet_shore_image()
		dry.save_png(output.path_join("wet-seam-off.png"))
		solver.set_shore_wetness_visible(true)
		solver.set_draw_enabled(true)
	evidence.coastal_phases = phases
	evidence.wet_atlas_edge = {"samples":pairs.size(), "field_delta":greatest,
		"world":[center.x, center.y, center.z], "across":[direction.x, direction.y]}
	camera(5)
	solver.active = true
	await measure(5, true)
	return pairs.size() > 0

func sample_surf_bubbles() -> Dictionary:
	var coast_cells := 0
	var charged_cells := 0
	var peak := 0.0
	var deep_peak := 0.0
	var mass := 0.0
	var location := Vector2.ZERO
	var terrain := scene.get_node("Map/Terrain3D") as Terrain3D
	for z in range(288, 343):
		for x in range(386, 417):
			var point := Vector2(x, z) * 0.5
			var bottom := terrain.data.get_surface_height(Vector3(point.x, 0.0, point.y))
			var still_depth: float = solver.sea_level - bottom
			if still_depth > 2.5:
				var offshore: Vector4 = solver.sample_at(point)
				deep_peak = maxf(deep_peak, offshore.w)
			if still_depth < 0.03 or still_depth > 1.1: continue
			var state: Vector4 = solver.sample_at(point)
			if state.x < 0.045: continue
			coast_cells += 1
			if state.w > 0.12: charged_cells += 1
			mass += state.x * state.w
			if state.w > peak:
				peak = state.w
				location = point
	return {"coast_cells": coast_cells, "charged_cells": charged_cells, "peak": peak, "deep_peak":deep_peak,
		"depth_weighted_sum": mass, "point": [location.x, location.y], "seconds":solver.simulated_seconds}

func verify_aeration() -> bool:
	camera(5)
	var phases: Array[Dictionary] = []
	var strongest := 0.0
	var changed := 0
	var clip_captured := false
	for phase in [18.0, 20.0, 22.0, 24.0, 26.0, 28.0, 30.0]:
		solver.active = true
		await advance_gate(phase - solver.simulated_seconds)
		solver.active = false
		var sample := sample_surf_bubbles()
		phases.append(sample)
		if sample.depth_weighted_sum <= strongest or sample.charged_cells < 5: continue
		strongest = sample.depth_weighted_sum
		var center := Vector3(sample.point[0], solver.sea_level, sample.point[1])
		rig.position = center + Vector3(-0.5, 5.0, 5.9)
		rig.look_at(center)
		terrain_focus.position = center
		solver.set_aeration_visible(false)
		var before := await wet_shore_image()
		solver.set_aeration_visible(true)
		var after := await wet_shore_image()
		changed = caustic_changed_pixels(before, after, 0.025)
		before.save_png(output.path_join("surf-clear.png"))
		after.save_png(output.path_join("surf-aerated.png"))
		set_stage(8)
		var mask := await wet_shore_image()
		mask.save_png(output.path_join("surf-bubble-density.png"))
		set_stage(1)
		if not clip_captured:
			for frame in 10:
				if frame > 0:
					solver.active = true
					await advance_gate(0.12)
				solver.active = false
				await snap("surf-motion-%02d" % frame, true)
			clip_captured = true
	evidence.bubble_phases = phases
	evidence.aeration_changed_samples = changed
	var recent_crest := 0.0
	var decay := {}
	for phase in phases:
		if phase.deep_peak > 0.12:
			push_error("The sampled open water became aerated away from the breaker.")
			return false
		if recent_crest > strongest * 0.5 and phase.depth_weighted_sum < recent_crest * 0.45:
			decay = {"previous_crest": recent_crest, "remaining": phase.depth_weighted_sum,
				"seconds": phase.seconds}
		recent_crest = phase.depth_weighted_sum
	evidence.aeration_decay = decay
	if strongest <= 0.0 or changed < 35 or decay.is_empty():
		push_error("Surf aeration must appear in the rendered breaker and recede between waves.")
		return false
	camera(5)
	solver.active = true
	await measure(5, true)
	return true

func verify_reflection() -> bool:
	solver.set_aeration_visible(false)
	camera(9)
	solver.active = true
	await advance_gate(22.0)
	solver.active = false
	solver.set_reflection_visible(false)
	var shore_before := await wet_shore_image()
	shore_before.save_png(output.path_join("shore-off.png"))
	solver.set_reflection_visible(true)
	var shore_after := await wet_shore_image()
	shore_after.save_png(output.path_join("shore-on.png"))

	var target := Vector3(206.0, solver.sea_level, 155.0)
	var center := Vector2i(1280, 720)
	set_stage(7)
	rig.position = target + Vector3(-10.4, 1.2, 1.6)
	rig.look_at(target)
	terrain_focus.position = target
	var low := await wet_shore_image()
	low.save_png(output.path_join("fresnel-low.png"))
	rig.position = target + Vector3(-0.2, 17.0, 2.0)
	rig.look_at(target)
	var top := await wet_shore_image()
	top.save_png(output.path_join("fresnel-top.png"))
	set_stage(1)
	solver.set_reflection_visible(false)
	var top_before := await wet_shore_image()
	solver.set_reflection_visible(true)
	var top_after := await wet_shore_image()
	top_after.save_png(output.path_join("water-top.png"))
	var sun: DirectionalLight3D = solver.get("_caustic_sun")
	var direction := sun.global_basis.z.normalized()
	rig.position = target + Vector3(-direction.x, direction.y, -direction.z) * 17.0
	rig.look_at(target)
	var glint_strength: float = water.runoff_reflection_glint
	water.runoff_reflection_glint = 0.0
	solver.update_reflection_light()
	var sky_only := await wet_shore_image()
	water.runoff_reflection_glint = glint_strength
	solver.update_reflection_light()
	var sun_glint := await wet_shore_image()
	sun_glint.save_png(output.path_join("sun-glint.png"))

	var canal_target := Vector3(115.0, 2.1, 129.5)
	canal_target.y = solver.surface_at(canal_target)
	rig.position = canal_target + Vector3(-direction.x, direction.y, -direction.z) * 9.0
	rig.look_at(canal_target)
	terrain_focus.position = canal_target
	water.runoff_reflection_glint = 0.0
	solver.update_reflection_light()
	var canal_sky := await wet_shore_image()
	canal_sky.save_png(output.path_join("canal-sky.png"))
	water.runoff_reflection_glint = glint_strength
	solver.update_reflection_light()
	var canal_glint := await wet_shore_image()
	canal_glint.save_png(output.path_join("canal-sun.png"))
	var lit_samples := caustic_changed_pixels(canal_sky, canal_glint, 0.035)
	var bright_samples := caustic_changed_pixels(canal_sky, canal_glint, 0.19)
	evidence.canal_sun = {"lit_samples": lit_samples, "bright_samples": bright_samples}
	if lit_samples > 680 or bright_samples < 12:
		push_error("The canal glint must stay localized while retaining a bright core. " + str(evidence.canal_sun))
		return false

	var dry_pixel := Vector2i(290, 1370)
	var counters := {"shore_changed":caustic_changed_pixels(shore_before, shore_after, 0.012),
		"dry_delta":absf(wet_luminance(shore_before, dry_pixel) - wet_luminance(shore_after, dry_pixel)),
		"fresnel_low":wet_luminance(low, center), "fresnel_top":wet_luminance(top, center),
		"top_reflection_delta":absf(wet_luminance(top_before, center) - wet_luminance(top_after, center)),
		"glint_changed":caustic_changed_pixels(sky_only, sun_glint, 0.025)}
	evidence.reflection = counters
	if (
		counters.shore_changed < 300 or counters.dry_delta > 0.012
		or counters.fresnel_low < counters.fresnel_top + 0.20
		or counters.top_reflection_delta > 0.035 or counters.glint_changed < 35
	):
		push_error("Reflection must preserve the dry bank and the top view and show the sun and grazing reflection. " + str(counters))
		return false
	var site := Site.new(scene.get_node("Map"))
	var profiles := RunoffGrid.profiles_for(site, water, site.read_plan())
	for enabled in [false, true, true, false]:
		solver.set_reflection_visible(enabled)
		camera(5)
		solver.preview_profiles(profiles)
		solver.active = true
		await advance_gate(22.0)
		await measure(5, true)
		evidence.frames.back().reflection = enabled
	return true

func verify_optics() -> bool:
	solver.set_aeration_visible(false)
	solver.set_reflection_visible(false)
	camera(9)
	solver.active = true
	await advance_gate(22.0)
	solver.active = false
	await snap("08-устье-с-песка")
	camera(4)
	await snap("08-устье-и-русло")
	# An oblique view from the bank keeps the exposed sand, submerged sand and deep water in frame.
	sea_shore_view(Vector2(192.6, 156.2), Vector3(198.2, -1.6, 155.0), 1.05)
	solver.set_optics_visible(false)
	var baseline := await wet_shore_image()
	baseline.save_png(output.path_join("07-прежний-материал.png"))
	solver.set_optics_visible(true)
	var material: ShaderMaterial = solver.get("_material")
	var strength: float = water.runoff_optics_refraction
	water.runoff_optics_refraction = 0.0
	solver.update_caustic_light()
	var absorption := await wet_shore_image()
	absorption.save_png(output.path_join("08-только-поглощение.png"))
	water.runoff_optics_refraction = strength
	solver.update_caustic_light()
	var refracted := await wet_shore_image()
	refracted.save_png(output.path_join("08-с-берега.png"))
	set_stage(6)
	var thickness := await wet_shore_image()
	thickness.save_png(output.path_join("08-толщина.png"))
	set_stage(1)
	var dry_pixel := Vector2i(290, 1310)
	var dry_delta := absf(wet_luminance(refracted, dry_pixel) - wet_luminance(baseline, dry_pixel))
	var optics_changes := caustic_changed_pixels(baseline, refracted)
	var refraction_changes := caustic_changed_pixels(absorption, refracted, 0.009)
	var near_thickness := wet_luminance(thickness, Vector2i(900, 830))
	var far_thickness := wet_luminance(thickness, Vector2i(900, 420))
	evidence.optics = {"dry_pixel": str(dry_pixel), "dry_sand_delta": dry_delta,
		"optics_changed_samples": optics_changes, "refraction_changed_samples": refraction_changes,
		"near_thickness_brightness": near_thickness, "far_thickness_brightness": far_thickness}
	if dry_delta > 0.012 or optics_changes < 300 or refraction_changes < 15 or far_thickness < near_thickness + 0.2:
		push_error("The bank view must show optical depth and refraction while preserving dry sand. " + str(evidence.optics))
		return false
	var authored_swell: float = water.runoff_normal_swell
	water.runoff_normal_swell = 0.0
	solver.update_caustic_light()
	var ripples_refracted := await wet_shore_image()
	water.runoff_optics_refraction = 0.0
	solver.update_caustic_light()
	var ripples_absorbed := await wet_shore_image()
	var ripple_refraction := caustic_changed_pixels(ripples_refracted, ripples_absorbed, 0.003)
	water.runoff_optics_refraction = strength
	water.runoff_normal_swell = authored_swell
	solver.update_caustic_light()
	evidence.optics.ripple_only_refraction_samples = ripple_refraction
	if ripple_refraction < 15:
		push_error("Ripple normals alone must visibly refract the submerged ground.")
		return false
	var site := Site.new(scene.get_node("Map"))
	var profiles := RunoffGrid.profiles_for(site, water, site.read_plan())
	for enabled in [false, true, true, false]:
		solver.set_optics_visible(enabled)
		camera(5)
		solver.preview_profiles(profiles)
		solver.active = true
		await advance_gate(22.0)
		await measure(5, true)
		evidence.frames.back().optics = enabled
	return true

func verify_caustics() -> bool:
	solver.set_aeration_visible(false)
	solver.set_reflection_visible(false)
	solver.set_optics_visible(false)
	var covered := []
	for point in [Vector2(194.5, 156.0), Vector2(195.5, 168.0), Vector2(180.0, 179.0), Vector2(112.0, 135.0)]:
		covered.append({"position": str(point), "atlas": str(shore_detail_texel(point))})
	evidence.shore_pages = {"pages": solver.get("_shore_page_count"), "size": str(solver.get("_shore_detail_size")),
		"step_m": solver.get("_shore_detail_step"), "probes": covered}
	rig.position = Vector3(199.2, 5.2, 158.0)
	rig.look_at(Vector3(195.6, -0.5, 158.0))
	rig.fov = 44.0
	terrain_focus.position = Vector3(195.6, 0.0, 158.0)
	solver.active = true
	await advance_gate(10.0)
	solver.active = false
	RenderingServer.call_on_render_thread(read_bank_surface)
	var packed: PackedByteArray = await bank_surface_read
	var coverage := shore_atlas_coverage(packed.to_float32_array())
	evidence.shore_pages.edges = coverage
	solver.set_caustics_visible(false)
	var base := await wet_shore_image()
	solver.set_caustics_visible(true)
	var material: ShaderMaterial = solver.get("_material")
	material.set_shader_parameter("runoff_caustic_strength", 0.0)
	var unlit := await wet_shore_image()
	material.set_shader_parameter("runoff_caustic_strength", 1.0)
	var lit := await wet_shore_image()
	set_stage(4)
	var raw := await wet_shore_image()
	var water_hidden: bool = not solver.draw_enabled
	set_stage(1)
	var shore := scene.get_node("Map/Terrain3D") as Terrain3D
	var sand := Vector3(193.7, 0.0, 158.0)
	sand.y = shore.data.get_surface_height(sand)
	var dry_pixel := Vector2i(rig.unproject_position(sand))
	var dry_delta := absf(wet_luminance(lit, dry_pixel) - wet_luminance(base, dry_pixel))
	var changes := 0
	var faint := 0
	var bright := 0
	var gray_samples := 0
	var gray_highlights := 0
	var dark_centers := 0
	for y in range(250, 1200, 8):
		for x in range(300, 2300, 8):
			var light := lit.get_pixel(x, y).get_luminance() - unlit.get_pixel(x, y).get_luminance()
			if light <= 0.009: continue
			changes += 1
			if light < 0.025: faint += 1
			if light > 0.045: bright += 1
			var diagnostic := raw.get_pixel(x, y)
			if absf(diagnostic.r - diagnostic.b) < 0.012: gray_samples += 1
			if diagnostic.get_luminance() > 0.60: gray_highlights += 1
			if diagnostic.get_luminance() < 0.58: dark_centers += 1
	for pair in [[base, "caustics-off"], [lit, "caustics-on"], [raw, "caustics-bottom-view"]]:
		var frame: Image = pair[0].duplicate()
		frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		frame.save_png(output.path_join(pair[1] + ".png"))
	evidence.caustics = {"changed_samples": changes, "faint_samples": faint, "bright_samples": bright,
		"dry_sand_delta": dry_delta, "gray_samples": gray_samples, "gray_highlights": gray_highlights,
		"water_hidden": water_hidden, "dark_centers": dark_centers}
	if changes < 120 or dry_delta > 0.009 or coverage.sea < 60 or coverage.inland < 60:
		push_error("Caustics must change the submerged bottom and leave the exposed sand unchanged.")
		return false
	if min(faint, bright) < 25:
		push_error("Caustics must have both faint and bright highlights in the shallow water.")
		return false
	if not water_hidden or gray_samples < changes * 0.9 or gray_highlights < 100:
		push_error("The bottom-only view did not show neutral caustic highlights with the water hidden.")
		return false
	if dark_centers > changes * 0.05:
		push_error("The caustic bottom still contains too many dark cell interiors.")
		return false
	if not await verify_caustic_controls(lit, raw):
		return false
	var site := Site.new(scene.get_node("Map"))
	var profiles := RunoffGrid.profiles_for(site, water, site.read_plan())
	var saved_blend: float = water.runoff_caustic_grid_blend
	for blend in [-1.0, 0.0, 0.65, 1.0]:
		var enabled: bool = blend >= 0.0
		water.runoff_caustic_grid_blend = maxf(blend, 0.0)
		solver.set_caustics_visible(enabled)
		solver.preview_profiles(profiles)
		solver.active = true
		camera(5)
		await advance_gate(20.0)
		await measure(5, true)
		evidence.frames.back().caustics = enabled
		evidence.frames.back().grid_blend = blend
	water.runoff_caustic_grid_blend = saved_blend
	return true

func verify_caustic_controls(lit: Image, raw: Image) -> bool:
	var values := {
		&"runoff_caustic_line_width": 1.10,
		&"runoff_caustic_edge_softness": 0.87,
		&"runoff_caustic_roundness": 0.98,
		&"runoff_caustic_pattern_size": 1.06,
		&"runoff_caustic_contrast": 1.15,
		&"runoff_caustic_grid_blend": 0.65,
		&"runoff_caustic_corner_softness": 0.62,
		&"runoff_caustic_cell_shape_variation": 0.88,
		&"runoff_caustic_cell_brightness_variation": 0.75,
	}
	var saved := Water.new()
	var undo := UndoRedo.new()
	undo.create_action("Tune bottom caustics")
	for property in RunoffGrid.CAUSTIC_PARAMETERS:
		undo.add_do_property(water, property, values[property])
		undo.add_undo_property(water, property, water.get(property))
		saved.set(property, values[property])
	undo.commit_action()
	await create_timer(0.18).timeout
	var edited_water := await wet_shore_image()
	set_stage(4)
	var edited_ground := await wet_shore_image()
	var surface: ShaderMaterial = solver.get("_material")
	var ground: Terrain3DMaterial = solver.get("_wet_ground")
	var path := "user://runoff-caustic-settings-%d.tscn" % OS.get_process_id()
	var packed := PackedScene.new()
	var saved_ok := packed.pack(saved) == OK and ResourceSaver.save(packed, path) == OK
	saved.free()
	var reopened := (load(path) as PackedScene).instantiate() if saved_ok else null
	var checked := true
	for property in RunoffGrid.CAUSTIC_PARAMETERS:
		checked = (checked and is_equal_approx(surface.get_shader_parameter(property), values[property])
			and is_equal_approx(ground.get_shader_param(property), values[property])
			and reopened != null and is_equal_approx(reopened.get(property), values[property]))
	if reopened != null: reopened.free()
	if saved_ok: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	water.runoff_caustic_grid_blend = 1.0
	await create_timer(0.18).timeout
	var grid_ground := await wet_shore_image()
	var grid_changes := {}
	for property in [&"runoff_caustic_corner_softness", &"runoff_caustic_cell_shape_variation",
			&"runoff_caustic_cell_brightness_variation"]:
		water.set(property, 0.0)
		await create_timer(0.18).timeout
		grid_changes[property] = caustic_changed_pixels(grid_ground, await wet_shore_image(), 0.005)
		water.set(property, values[property])
	set_stage(1)
	await create_timer(0.18).timeout
	var grid_water := await wet_shore_image()
	set_stage(4)
	undo.undo()
	await create_timer(0.18).timeout
	var rolled_back := true
	for property in RunoffGrid.CAUSTIC_PARAMETERS:
		rolled_back = (rolled_back and is_equal_approx(surface.get_shader_parameter(property), water.get(property))
			and is_equal_approx(ground.get_shader_param(property), water.get(property)))
	undo.redo()
	await create_timer(0.18).timeout
	var reapplied := is_equal_approx(surface.get_shader_parameter(&"runoff_caustic_grid_blend"), 0.65)
	undo.undo()
	set_stage(1)
	var changed_water := caustic_changed_pixels(lit, edited_water)
	var changed_ground := caustic_changed_pixels(raw, edited_ground)
	var changed_grid := caustic_changed_pixels(edited_ground, grid_ground)
	for pair in [[edited_water, "caustics-tuned-water"], [edited_ground, "caustics-tuned-bottom"],
			[grid_water, "caustics-grid-water"], [grid_ground, "caustics-grid-bottom"]]:
		var frame: Image = pair[0]
		frame.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		frame.save_png(output.path_join(pair[1] + ".png"))
	evidence.caustic_controls = {"saved_and_applied": checked, "undo": rolled_back, "redo": reapplied,
		"changed_water": changed_water, "changed_ground": changed_ground,
		"changed_grid": changed_grid, "grid_controls": grid_changes}
	if (checked and rolled_back and reapplied and min(changed_water, changed_ground, changed_grid) > 100
			and grid_changes.values().min() > 10):
		return true
	push_error("Caustic controls did not update both renders, round-trip, and undo/redo. " + str(evidence.caustic_controls))
	return false

func caustic_changed_pixels(before: Image, after: Image, threshold := 0.018) -> int:
	var changed := 0
	for y in range(520, 1270, 12):
		for x in range(350, 2210, 12):
			if absf(before.get_pixel(x, y).get_luminance() - after.get_pixel(x, y).get_luminance()) > threshold:
				changed += 1
	return changed

func shore_atlas_coverage(levels: PackedFloat32Array) -> Dictionary:
	var width: int = solver.dimensions.x
	var coverage := {"sea": 0, "inland": 0, "outside": 0}
	for z in range(1, solver.dimensions.y - 1):
		for x in range(1, width - 1):
			var index := (z * width + x) * 4
			if levels[index + 1] <= 0.006: continue
			var east := levels[index + 5]
			var south := levels[index + width * 4 + 1]
			if east > 0.0 and south > 0.0: continue
			var pos: Vector2 = solver.bounds.position + Vector2(x, z) * solver.cell
			if shore_detail_texel(pos).x < 0:
				coverage.outside += 1
			elif absf(levels[index] - solver.sea_level) < 0.55:
				coverage.sea += 1
			else:
				coverage.inland += 1
	return coverage

func verify_visible_shore_contact() -> bool:
	var land := scene.get_node("Map/Terrain3D") as Terrain3D
	var reports: Array[Dictionary] = []
	var total := 0
	var lifted := 0
	var maximum := 0.0
	var max_point := Vector2.ZERO
	camera(8)
	for target in [0.0, 8.0, 13.0, 15.0, 20.0, 24.0]:
		if target > 0.0:
			solver.active = true
			await advance_gate(maxf(0.0, target - solver.simulated_seconds))
		solver.active = false
		RenderingServer.call_on_render_thread(read_bank_surface)
		var surface: PackedByteArray = await bank_surface_read
		var values := surface.to_float32_array()
		var count := 0
		var lifted_now := 0
		for z in range(600, 728):
			var strip := float(z) * 0.25
			var wet_x := 201.0
			for step in range(1, 176):
				var x := 201.0 - float(step) * 0.125
				var at := bank_render_level(values, Vector2(x, strip))
				if at.y > 0.0:
					wet_x = x
					continue
				if wet_x == 201.0: break
				var low := x
				var high := wet_x
				for search in 10:
					var middle := (low + high) * 0.5
					if bank_render_level(values, Vector2(middle, strip)).y > 0.0: high = middle
					else: low = middle
				var point := Vector2(high, strip)
				var ground := terrain_triangle_height(land, point)
				if not is_finite(ground): break
				var gap := bank_render_level(values, point).x - ground
				count += 1
				if gap > 0.025: lifted_now += 1
				if gap > maximum:
					maximum = gap
					max_point = point
				break
		total += count
		lifted += lifted_now
		reports.append({"time_s": solver.simulated_seconds, "samples": count, "lifted": lifted_now})
		await snap("beach-contact-%02d" % int(target), true)
	evidence.shore_contact = {"samples": total, "lifted": lifted, "max_lift_m": maximum,
		"max_lift_point": str(max_point), "phases": reports}
	if total < 600 or lifted > 0:
		fail("Water lifted over actual sand at %d of %d probes, max %.3f m." % [lifted, total, maximum])
		return false
	solver.active = true
	camera(5)
	await measure(5, true)
	return true

func terrain_triangle_height(land: Terrain3D, point: Vector2) -> float:
	var spacing := land.vertex_spacing
	var native: Vector2 = point / spacing
	var quad := native.floor()
	var fraction := native - quad
	var base := Vector3(quad.x * spacing, 0.0, quad.y * spacing)
	var a := land.data.get_surface_height(base)
	var d := land.data.get_surface_height(base + Vector3(spacing, 0.0, spacing))
	if fraction.x >= fraction.y:
		var b := land.data.get_surface_height(base + Vector3(spacing, 0.0, 0.0))
		return a + (b - a) * fraction.x + (d - b) * fraction.y
	var c := land.data.get_surface_height(base + Vector3(0.0, 0.0, spacing))
	return a + (c - a) * fraction.y + (d - c) * fraction.x

func capture_shore_runup(start: float) -> void:
	var site := Site.new(scene.get_node("Map"))
	solver.preview_profiles(RunoffGrid.profiles_for(site, water, site.read_plan()))
	camera(8)
	for frame in 32: await process_frame
	solver.active = true
	await advance_gate(start)
	for i in 32:
		var next_time: float = solver.simulated_seconds + 0.125
		solver.active = true
		while solver.simulated_seconds < next_time: await process_frame
		solver.active = false
		await snap("runup-%02d" % i, true)

func grow_river() -> void:
	await snap("source-before-runoff")
	solver.warmup_speed = 24
	var target_time := 40.0
	var reached_sea_at := INF
	var begin := Time.get_ticks_msec()
	while Time.get_ticks_msec() < begin + 240000:
		await process_frame
		if solver.simulated_seconds < target_time: continue
		var data: Dictionary = solver.diagnostics()
		for point in [Vector2(79, 110), Vector2(107, 130), Vector2(170, 156), Vector2(61, 59)]:
			data[str(point)] = str(solver.sample_at(point))
		evidence.river.append(data)
		print("RUNOFF_PROGRESS ", JSON.stringify(data))
		write_report()
		if data.moving_cells_at_sea >= 3: reached_sea_at = minf(reached_sea_at, solver.simulated_seconds)
		if solver.simulated_seconds - reached_sea_at >= 120.0: break
		if target_time >= 1680.0: break
		target_time += 40.0
	solver.warmup_speed = 1

func mature_outlet() -> void:
	await snap("source-before-runoff")
	solver.active = true
	solver.warmup_speed = 24
	var started := Time.get_ticks_msec()
	var target := 120.0
	while Time.get_ticks_msec() < started + 90000:
		await process_frame
		if solver.simulated_seconds < target: continue
		var data: Dictionary = solver.diagnostics()
		evidence.river.append(data)
		print("RUNOFF_MATURATION ", JSON.stringify(data))
		write_report()
		if target >= 480.0: break
		target += 120.0
	solver.warmup_speed = 1

func verify_gate() -> bool:
	var point := Vector2(79.0, 112.0)
	var before: Vector4 = solver.sample_at(point)
	gate.show()
	await advance_gate(12.0)
	var closed: Vector4 = solver.sample_at(point)
	gate.position.x += 12.0
	await advance_gate(18.0)
	var opened: Vector4 = solver.sample_at(point)
	evidence.gate = {"before_m": before.x, "closed_m": closed.x, "opened_m": opened.x}
	if closed.x < before.x - 0.03 and opened.x > closed.x + 0.03: return true
	write_report()
	fail("Moving the gate did not interrupt and restore the flow: %s" % str(evidence.gate))
	return false

func advance_gate(seconds: float) -> void:
	var end: float = solver.simulated_seconds + seconds
	var timeout := Time.get_ticks_msec() + 15000
	solver.warmup_speed = 10
	while solver.simulated_seconds < end and Time.get_ticks_msec() < timeout:
		await process_frame
	solver.warmup_speed = 1
	for i in 6: await process_frame
	solver.sample_now()
	for i in 6: await process_frame

func camera(view: int) -> void:
	if view == 10:
		rig.fov = 52.0
		rig.position = Vector3(146.2, 5.18, 143.65)
		var target := Vector3(155.0, 1.92, 148.9)
		rig.look_at(target)
		terrain_focus.position = target
		return
	if view == 8:
		sea_shore_view(Vector2(194.3, 152.7), Vector3(198.1, -0.35, 149.2), 0.28)
		return
	if view == 9:
		sea_shore_view(Vector2(193.0, 156.0), Vector3(215, -5.4, 155))
		return
	var shots := [
		[Vector3(108, 52, 96), Vector3(79, 8, 75)],
		[Vector3(87, 14, 115), Vector3(79, 4.6, 113)],
		[Vector3(121, 10, 140), Vector3(111, 2, 130)],
		[Vector3(208, 16, 173), Vector3(185, 0, 161)],
		[Vector3(196.0, 3.3, 158.5), Vector3(184.0, 0.1, 163.8)],
		[Vector3(192.0, 24.0, 169.0), Vector3(187.0, 0.0, 164.0)],
		[Vector3(213.0, 31.0, 174.5), Vector3(200.0, 0.0, 167.5)],
		[Vector3(119.5, 5.9, 136.5), Vector3(115.0, 2.1, 129.5)],
	]
	rig.fov = 40.0 if view == 6 else 48.0
	rig.position = shots[view][0]
	rig.look_at(shots[view][1])
	terrain_focus.position = shots[view][1]

func sea_shore_view(spot: Vector2, aim: Vector3, eye_height := 0.64) -> void:
	var land := scene.get_node("Map/Terrain3D") as Terrain3D
	var height := land.data.get_height(Vector3(spot.x, 0.0, spot.y))
	rig.fov = 48.0
	rig.position = Vector3(spot.x, height + eye_height, spot.y)
	rig.look_at(aim)
	terrain_focus.position = rig.position

func verify_sea_coverage() -> bool:
	setup_stage_controls()
	setup_fly_camera()
	camera(9)
	var started := rig.position
	var forward := rig.basis.z
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	handle_view_input(mouse)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(90, 18)
	handle_view_input(motion)
	var move := InputEventKey.new()
	move.keycode = KEY_W
	move.physical_keycode = KEY_W
	move.pressed = true
	Input.parse_input_event(move)
	for frame in 20: await process_frame
	move = move.duplicate()
	move.pressed = false
	Input.parse_input_event(move)
	mouse.pressed = false
	handle_view_input(mouse)
	var travelled := started.distance_to(rig.position)
	var angle := forward.angle_to(rig.basis.z)
	evidence.fly_camera = {"moved_m": travelled, "turned_deg": rad_to_deg(angle),
		"released": Input.mouse_mode == Input.MOUSE_MODE_VISIBLE}
	if travelled < 0.02 or angle < 0.05 or fly_camera_active:
		fail("The free camera could not turn, move, or release the pointer.")
		return false
	var checks: Array[Dictionary] = []
	var holes := 0
	var deep_gaps := 0
	var deep_checks := 0
	var bed: PackedFloat32Array = solver.get("_bed_data")
	var shots := [[Vector2(193.0, 156.0), Vector3(215, -5.4, 155),
		[Vector2(223, 155), Vector2(232, 155), Vector2(244, 155), Vector2(263, 155)]],
		[Vector2(190.0, 167.8), Vector3(245, 0, 192),
		[Vector2(218, 182), Vector2(236, 189), Vector2(252, 196), Vector2(270, 204)]],
		[Vector2(180.4, 176.1), Vector3(220, 0, 210),
		[Vector2(195, 191), Vector2(203, 198), Vector2(222, 213), Vector2(240, 228)]]]
	for target in [0.0, 16.0, 24.0]:
		if target > 0.0:
			solver.active = true
			await advance_gate(maxf(0.0, target - solver.simulated_seconds))
			solver.active = false
		RenderingServer.call_on_render_thread(read_bank_surface)
		var raw: PackedByteArray = await bank_surface_read
		var levels := raw.to_float32_array()
		for i in range(0, bed.size(), 4):
			if bed[i + 1] < 0.75 or bed[i + 2] > 0.0: continue
			deep_checks += 1
			if levels[i + 1] <= 0.0: deep_gaps += 1
		for view in shots.size():
			var shot: Array = shots[view]
			sea_shore_view(shot[0], shot[1])
			for frame in 10: await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			for point in shot[2]:
				var world := Vector3(point.x, solver.sea_level - 0.02, point.y)
				var pixel := Vector2i(rig.unproject_position(world))
				var tint := image.get_pixelv(pixel)
				var filled := tint.b - tint.g > 0.045 and tint.b - tint.r > 0.025
				if not filled: holes += 1
				checks.append({"view": view, "time_s": solver.simulated_seconds, "point": str(point),
					"water_visible": filled})
			image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
			image.save_png(output.path_join("sea-%d-%02d.png" % [view, int(target)]))
	evidence.sea = {"samples": checks, "holes": holes, "deep_cells_checked": deep_checks,
		"dry_deep_cells": deep_gaps}
	if holes > 0 or deep_gaps > 0:
		fail("Water coverage failed at %d offshore render samples and %d deep cells." % [holes, deep_gaps])
		return false
	solver.active = true
	camera(5)
	await measure(5, true)
	return true

func capture_shore() -> void:
	for view in [4, 5, 2]:
		camera(view)
		for frame in 30: await process_frame
		await snap("shore-%d-a" % view)
		await measure(view)
		await snap("shore-%d-b" % view)
	if is_instance_valid(solver) and not solver.active:
		solver.active = true
		camera(4)
		for frame in 90: await process_frame
		await measure(4)
		evidence.frames.back()["live_runoff"] = true

func outlet_wet_spans() -> Dictionary:
	var result := {}
	for x in [178, 182, 186]:
		var meters := 0.0
		for i in range(312, 342):
			if solver.sample_at(Vector2(x, i * 0.5)).x >= 0.06: meters += 0.5
		result[str(x)] = meters
	return result

func measure(view: int, follow_shore := false) -> void:
	var frame_ms: Array[float] = []
	var cpu_ms: Array[float] = []
	var gpu_ms: Array[float] = []
	var calls: Array[float] = []
	var start := Time.get_ticks_usec()
	var before := start
	var viewport := root.get_viewport_rid()
	var simulation_start: float = solver.simulated_seconds if is_instance_valid(solver) else 0.0
	var duration := 5400000 if follow_shore else 2600000
	while before < start + duration or frame_ms.size() < 160:
		if follow_shore:
			var elapsed := clampf(float(before - start) / duration, 0.0, 1.0)
			var weight := sin(elapsed * PI)
			rig.position = Vector3(192, 24, 169).lerp(Vector3(196, 3.3, 158.5), weight)
			var target := Vector3(187, 0, 164).lerp(Vector3(184, 0.1, 163.8), weight)
			rig.look_at(target)
			terrain_focus.position = target
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - before) / 1000.0)
		before = now
		cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		calls.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
	var row := {"view":view, "frames":frame_ms.size(), "mean_fps":1000000.0 * frame_ms.size() / (before - start),
		"frame_ms":stats(frame_ms), "cpu_ms":stats(cpu_ms), "gpu_ms":stats(gpu_ms),
		"calls":stats(calls).p50, "over_8_33_ms": frame_ms.filter(func(ms: float) -> bool: return ms > 1000.0 / 120.0).size()}
	if is_instance_valid(solver):
		row.simulated_s = solver.simulated_seconds - simulation_start
	evidence.frames.append(row)
	print("RUNOFF_FRAME ", JSON.stringify(row))

func stats(values: Array[float]) -> Dictionary:
	values.sort()
	var count := values.size() - 1
	return {"p50":values[roundi(count * 0.5)], "p95":values[roundi(count * 0.95)], "p99":values[roundi(count * 0.99)], "max":values[count]}

func snap(label: String, half_size := false) -> void:
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if half_size: shot.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	shot.save_png(output.path_join(label + ".png"))

func write_report() -> void:
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(evidence, "\t"))

func setup_fly_camera() -> void:
	root.window_input.connect(handle_view_input)
	root.focus_exited.connect(set_fly_camera_capture.bind(false))
	process_frame.connect(move_fly_camera)

func set_fly_camera_capture(value: bool) -> void:
	fly_camera_active = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE

func move_fly_camera() -> void:
	if not fly_camera_active: return
	var right := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var forward := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var climb := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var heading := rig.basis.x * right - rig.basis.z * forward + Vector3.UP * climb
	var speed := 16.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.0
	rig.position += heading.limit_length() * speed * rig.get_process_delta_time()
	terrain_focus.position = rig.position

func handle_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		set_fly_camera_capture(event.pressed)
		root.set_input_as_handled()
		return
	if event is InputEventMouseMotion and fly_camera_active:
		rig.rotation.y -= event.relative.x * 0.0025
		rig.rotation.x = clampf(rig.rotation.x - event.relative.y * 0.0025, -1.55, 1.55)
		root.set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_0: camera(9)
		KEY_1: camera(0)
		KEY_2: camera(1)
		KEY_3: camera(2)
		KEY_4: camera(3)
		KEY_5: camera(4)
		KEY_6: camera(5)
		KEY_7: camera(6)
		KEY_8: camera(7)
		KEY_9: camera(8)
		KEY_B: camera(10)
		KEY_ESCAPE:
			if fly_camera_active: set_fly_camera_capture(false)
			else: quit()

func fail(reason: String) -> void:
	push_error(reason)
	quit(2)
