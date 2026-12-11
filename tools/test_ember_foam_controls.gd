extends "res://tools/test_ember_nature_acceptance.gd"

const SAVED_EDGE := 0.87
const SAVED_WIDTH := 0.090
const SAVED_RETURN := 1.36
const SAVED_LAKE := 0.36
const PRESET := "QA foam edit"

func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().begins_with("acceptance-foam-controls"):
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="): frames = arg.trim_prefix("--frames=")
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
	var journey: Node = current_scene.get("_journey")
	if is_instance_valid(journey): journey.close()
	var player := current_scene.get_node("Player") as EmberPlayer
	player.take_over_companion(Vector3(193.2, 1.15, 151.2), Vector3.RIGHT)
	camera = Camera3D.new()
	current_scene.add_child(camera)
	camera.fov = 49.0
	set_view(Vector3(197.9, 5.7, 161.6), Vector3(194.9, 0.0, 155.5))
	await key(KEY_F9)
	var panel := control("WorldLook") as EmberWorldLookPanel
	if not check(panel != null and not paused, "F9 opens the existing panel over the running game"):
		quit(1)
		return
	panel._tabs.current_tab = panel._water_rows.get_index()
	select_region(panel, "sea")
	open_group(panel, "Пена — кромка воды")
	var host := control("ExploreWorldLookHost")
	var edge := panel._sliders[PREFIX + "foam_edge_strength"] as HSlider
	var width := panel._sliders[PREFIX + "foam_edge_depth_m"] as HSlider
	var return_speed := panel._sliders[PREFIX + "foam_return_speed"] as HSlider
	var sea_id: int = water.nature_region_labels.sea.id
	var lake_id: int = water.nature_region_labels.lakes.id
	if OS.get_cmdline_user_args().has("--reload"):
		check(is_equal_approx(edge.value, SAVED_EDGE) and is_equal_approx(width.value, SAVED_WIDTH),
			"cold restart restored both sea lip sliders")
		check(is_equal_approx(return_speed.value, SAVED_RETURN), "cold restart restored backwash")
		check(is_equal_approx(_profile(sea_id, 0).x, SAVED_EDGE), "restored value is bound to the foam renderer")
		check(is_equal_approx(_profile(lake_id, 0).x, SAVED_LAKE), "cold restart restored separate lake edge")
		var bank := ConfigFile.new()
		check(bank.load(UPSTREAM.USER_PRESETS) == OK and bank.has_section("water/" + PRESET), "saved set survives restart")
		quit(1 if failed else 0)
		return
	var total := 0
	var all_sliders := true
	for group: String in UPSTREAM.FOAM:
		all_sliders = all_sliders and button_with_text(panel, group) != null
		for parameter: String in UPSTREAM.FOAM[group]:
			total += 1
			all_sliders = all_sliders and panel._sliders.has(PREFIX + parameter)
	check(total == 32 and all_sliders, "all 32 shoreline sliders exist in native World Look groups")
	var before := edge.value
	var lake_before := _profile(lake_id, 0).x
	panel._drag_started(PREFIX + "foam_edge_strength")
	edge.value = 0.63
	edge.value = SAVED_EDGE
	check(is_equal_approx(_profile(sea_id, 0).x, SAVED_EDGE), "drag previews the sea line immediately")
	panel._drag_ended(true, PREFIX + "foam_edge_strength")
	check(is_equal_approx(_profile(lake_id, 0).x, lake_before), "sea edit leaves the lake profile independent")
	await click(button_with_text(host, "Отменить"))
	check(is_equal_approx(_profile(sea_id, 0).x, before), "undo covers the entire drag")
	await click(button_with_text(host, "Повторить"))
	check(is_equal_approx(_profile(sea_id, 0).x, SAVED_EDGE), "redo restores the sea lip")
	width.value = SAVED_WIDTH
	return_speed.value = SAVED_RETURN
	check(is_equal_approx(_profile(sea_id, 0).y, SAVED_WIDTH) and is_equal_approx(_profile(sea_id, 4).x, SAVED_RETURN),
		"line width and return speed have independent rendering parameters")
	var transport := runoff.get_node("ShoreFoamTransport")
	var passes: Array = transport.get("_passes")
	for painter: ShaderMaterial in passes:
		var array: PackedVector4Array = painter.get_shader_parameter("ember_foam_profiles")
		check(array[sea_id * 8].is_equal_approx(_profile(sea_id, 0)), "surface and history agree on sea edge")
		check(array[sea_id * 8 + 4].is_equal_approx(_profile(sea_id, 4)), "surface and history agree on backwash")
	select_region(panel, "lakes")
	check(not return_speed.editable and edge.editable, "marine return control is disabled for a lake")
	edge.value = SAVED_LAKE
	check(is_equal_approx(_profile(lake_id, 0).x, SAVED_LAKE), "lake edge can be edited independently")
	select_region(panel, "sea")
	panel._nature_preset_name.text = PRESET
	await click(button_with_text(host, "Сохранить набор"))
	var bank := ConfigFile.new()
	if check(bank.load(UPSTREAM.USER_PRESETS) == OK and bank.has_section("water/" + PRESET), "save through the existing preset library"):
		check(is_equal_approx(float(bank.get_value("water/" + PRESET, "foam_edge_depth_m")), SAVED_WIDTH), "preset stores the new values")
	var selected := false
	for i in panel._nature_picker.item_count:
		var entry: Array = panel._nature_picker.get_item_metadata(i)
		if entry[1] == "water/" + PRESET:
			panel._nature_picker.select(i)
			selected = true
			break
	check(selected, "saved set appears in the existing water picker")
	edge.value = 0.29
	await click(button_with_text(host, "Применить к выбранной воде"))
	check(is_equal_approx(_profile(sea_id, 0).x, SAVED_EDGE), "choosing a saved set applies its foam to sea")
	await click(button_with_text(host, "Сбросить локальные настройки"))
	check(is_equal_approx(_profile(sea_id, 0).x, before), "regional reset inherits the default edge")
	await click(button_with_text(host, "Отменить"))
	check(is_equal_approx(_profile(sea_id, 0).x, SAVED_EDGE), "undo restores regional settings after reset")
	await click(button_with_text(host, "Записать"))
	var settings := ConfigFile.new()
	check(settings.load(UPSTREAM.LOCAL_WORLDS) == OK, "world settings saved through the normal button")
	var sanitized := UPSTREAM.foam_profiles({}, {"sea": {"foam_edge_strength": NAN, "foam_edge_depth_m": 9.0}},
		water.nature_region_labels)
	check(is_equal_approx(sanitized[sea_id * 8].x, 0.58) and is_equal_approx(sanitized[sea_id * 8].y, 0.26),
		"bad imported or saved ranges get safe render values")
	await _snapshot("foam-controls")
	await key(KEY_ESCAPE)
	check(control("WorldLook") == null and not paused, "closing controls returns to gameplay")
	quit(1 if failed else 0)

func _profile(id: int, row: int) -> Vector4:
	var material: ShaderMaterial = runoff.get("_upstream_material")
	var profiles: PackedVector4Array = material.get_shader_parameter("ember_foam_profiles")
	return profiles[id * 8 + row]

func _snapshot(label: String) -> void:
	if frames.is_empty(): return
	var host := control("ExploreWorldLookHost")
	var scroll := host.find_children("*", "ScrollContainer", true, false).front() as ScrollContainer
	var edge := button_with_text(host, "Пена — кромка воды")
	scroll.ensure_control_visible(edge)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(frames.path_join(label + ".png"))
