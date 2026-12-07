extends "res://tools/test_ember_nature_acceptance.gd"
## Runtime look parity gate. Startup and the mode switch use the ordinary island.

const DEEP := Color(0.39988273, 0.5595509, 0.5677918, 1)
const MALIDO := "res://world_look/upstream/malido_grass/island_grass.gdshader"
const MEADOW_SLOTS := [0, 2, 3, 4, 9]


func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().begins_with("acceptance-"):
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			frames = arg.trim_prefix("--frames=")
	if not frames.is_empty(): DirAccess.make_dir_recursive_absolute(frames)
	create_timer(95.0).timeout.connect(func(): quit(3))
	change_scene_to_file(ISLAND)
	await scene_changed
	var map := current_scene.get_node("Map") as EmberMapLoader
	terrain = map.authored_terrain3d
	water = current_scene.get_node("ConnectedWater")
	for i in 550:
		runoff = water.runoff
		if is_instance_valid(runoff) and runoff.initialized: break
		await process_frame
	if not check(is_instance_valid(runoff) and runoff.initialized, "ordinary island initialized the solver"):
		quit(1)
		return
	await create_timer(0.25).timeout
	var legacy := OS.get_cmdline_user_args().has("--expect-shelf")
	var canopy := map.get_node_or_null("EmberCanopyLight")
	check(canopy != null and canopy.get_child_count() == 3, "the three original canopy volumes exist in runtime")
	var environment := map.world_environment_node().environment
	check(environment.volumetric_fog_enabled and is_equal_approx(environment.volumetric_fog_density, 0.0035)
		and is_equal_approx(environment.volumetric_fog_length, 95.0)
		and is_equal_approx(map.world_sun_node().light_volumetric_fog_energy, 2.0),
		"runtime atmosphere uses the approved trial values")
	var slots := true
	for id: int in MEADOW_SLOTS:
		var asset := terrain.assets.get_mesh_asset(id)
		var shader := (asset.material_override as ShaderMaterial).shader
		slots = slots and ((shader.resource_path == MALIDO) != legacy)
	check(slots, "the actual Terrain3D slots use the selected grass")
	if legacy:
		check(not runoff.uses_upstream_surface() and runoff.get("_material") != null
			and terrain.get("_nature_grass").is_empty(), "the shelf launch uses the older water and grass")
		quit(1 if failed else 0)
		return
	check(runoff.uses_upstream_surface() and runoff.get("_material") == null and water.field == null
		and water.flow == null, "normal game does not build the retired water presentation")
	check(not ResourceLoader.has_cached("res://world_look/meadow/terrain_assets.tres"), "the old island meadow asset list was not loaded")
	check(not ResourceLoader.has_cached("res://world_look/ember_runoff_grid.gdshader")
		and not ResourceLoader.has_cached("res://art/water/runoff_ripple_slopes.res"),
		"the retired grid shader and ripple map were not loaded")
	var material: ShaderMaterial = runoff.get("_upstream_material")
	check(material.get_shader_parameter("color_deep").is_equal_approx(DEEP)
		and is_equal_approx(float(material.get_shader_parameter("max_visible_depth")), 20.0)
		and is_equal_approx(float(material.get_shader_parameter("refraction_intensity")), 0.16)
		and is_zero_approx(float(material.get_shader_parameter("water_color_softness"))),
		"only the author-selected deep-water color changed")
	await key(KEY_F9)
	var panel := control("WorldLook") as EmberWorldLookPanel
	if not check(panel != null and not paused, "nature settings overlay the normal game"):
		quit(1)
		return
	var player := current_scene.get_node("Player") as EmberPlayer
	var rig := player.camera_rig
	var view_before := rig.movement_yaw()
	var orbit := InputEventMouseMotion.new()
	orbit.position = Vector2(220, 380)
	orbit.relative = Vector2(80, 0)
	orbit.button_mask = MOUSE_BUTTON_MASK_RIGHT
	await process_frame
	root.push_input(orbit, true)
	await process_frame
	check(not is_equal_approx(rig.movement_yaw(), view_before) and player._ui_blocks_movement(),
		"right drag turns the existing camera while the player stays in editing mode")
	var pick := panel._world_light_choice
	panel._tabs.current_tab = pick.get_parent().get_index()
	if OS.get_cmdline_user_args().has("--reload"):
		check(map.world_light_profile == 0 and map.world_environment_node().environment.sky == EmberLights.world_light_sky(0),
			"evening selection and active sky survived cold start")
		quit(1 if failed else 0)
		return
	select_light(pick, 1)
	await process_frame
	var noon: Color = material.get_shader_parameter("runoff_sky_horizon")
	check(map.world_environment_node().environment.sky == EmberLights.world_light_sky(1)
		and panel._environment == map.world_environment_node().environment, "day applies immediately in World Look")
	await key(KEY_ESCAPE)
	camera = Camera3D.new()
	current_scene.add_child(camera)
	camera.fov = 49.0
	set_view(Vector3(199.0, 5.2, 161.0), Vector3(232.0, 0.2, 185.0))
	await capture_still("coast-day")
	await record(16)
	await key(KEY_F9)
	select_light(pick, 0)
	await process_frame
	var evening: Color = material.get_shader_parameter("runoff_sky_horizon")
	check(map.world_environment_node().environment.sky == EmberLights.world_light_sky(0)
		and evening != noon, "evening updates the sky and the same water material")
	var host := control("ExploreWorldLookHost")
	await click(button_with_text(host, "Отменить"))
	check(map.world_environment_node().environment.sky == EmberLights.world_light_sky(1), "undo restores applied day sky")
	await click(button_with_text(host, "Повторить"))
	check(map.world_environment_node().environment.sky == EmberLights.world_light_sky(0), "redo restores applied evening sky")
	await click(button_with_text(host, "Записать"))
	await key(KEY_ESCAPE)
	camera.make_current()
	await capture_still("coast-evening")
	await record(18)
	set_view(Vector3(174, 5.8, 102), Vector3(162, 3.4, 86))
	await capture_still("meadow-evening")
	await record(18)
	print("NATURE_PARITY_", "FAIL" if failed else "PASS", " water day=", noon, " evening=", evening)
	quit(1 if failed else 0)


func select_light(picker: OptionButton, value: int) -> void:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			picker.item_selected.emit(i)
			return


func capture_still(label: String) -> void:
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	if not frames.is_empty():
		root.get_texture().get_image().save_png(frames.path_join(label + ".png"))
