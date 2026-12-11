extends "res://tools/test_dungeon_expedition_native.gd"
## Real map controls, discovery, checkpoint and reload in the normal dungeon.


func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus",
		"isolated native Forward+"):
		return
	root.size = Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	create_timer(175.0, true).timeout.connect(func(): _check(false, "cartography probe timeout"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	var continuing := "--atlas-resume" in OS.get_cmdline_user_args()
	var secret := "--atlas-secret" in OS.get_cmdline_user_args()
	var seed := 39 if secret else 4
	var previous: Dictionary = _progress.read_dungeon_run().get("data", {}) if continuing else {}
	if continuing and not _check(not previous.is_empty(), "existing run slot available before cold restore"):
		return
	if not await _open_expedition(seed, continuing):
		return
	var dungeon := current_scene as Dungeon
	if "--atlas-125" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
	if continuing:
		var entry: Dictionary = previous.floors.back()
		var saved_cells: Array = entry.get("survey", [])
		var atlas_rows := dungeon._atlas.records()
		if not _check(dungeon.floor_number == int(previous.floor) and atlas_rows.size() >= saved_cells.size()
			and entry.discovered.all(func(slot: Variant) -> bool: return dungeon._discovered_rooms.has(int(slot)))
			and saved_cells.all(func(row: Array) -> bool: return dungeon._atlas.ink.has(Vector2i(int(row[0]), int(row[1])))),
			"cold restore preserves the saved chart"):
			return
		if not await _chart_controls(dungeon, "atlas-resume"):
			return
		print("CARTOGRAPHY COLD PASS", " floor=", dungeon.floor_number, " seed=", seed)
		quit()
		return
	var start_view: Dictionary = dungeon._atlas.ink.duplicate()
	if not _check(dungeon._minimap.is_visible_in_tree() and dungeon._discovered_rooms.keys() == [0]
		and start_view.size() < dungeon.plan.floor.size(), "new chart only shows the entry and nearby passage"):
		return
	await _capture("atlas-minimap")
	if secret:
		if not await _chart_secret(dungeon):
			return
	else:
		var entry_passage: Dictionary = dungeon.plan.passages.filter(func(passage: Dictionary) -> bool: return passage.edge.x == 0).front()
		var at := Floor._door(dungeon.plan.rooms[0], entry_passage.axis) + (entry_passage.axis as Vector2i) * 2
		if not await _walk_plan(dungeon, at):
			_check(false, "physical steps from the entry into a corridor")
			return
		await create_timer(0.13).timeout
		if not _check(dungeon._atlas.ink.size() > start_view.size() and dungeon._atlas.records().size() > 5,
			"corridor is charted by walking"):
			return
	if not await _chart_controls(dungeon, "atlas-full"):
		return
	var observed: Array = dungeon._atlas.records()
	if not _check(dungeon.save_run_checkpoint(), "normal run checkpoint stores the chart"):
		return
	var saved: Dictionary = _progress.read_dungeon_run().get("data", {})
	if not _check(not saved.is_empty() and saved.floors.back().survey == JSON.parse_string(JSON.stringify(observed)),
		"slot contains the observed cell set"):
		return
	if not secret:
		if not await _checkpoint_fixture(dungeon):
			return
		var next := current_scene as Dungeon
		if not _check(next.floor_number == 2 and next._discovered_rooms.keys() == [0] and
			next._floor_records.front().survey.size() >= observed.size(), "descent preserves floor one while floor two starts undiscovered"):
			return
		if not next.save_run_checkpoint():
			_check(false, "checkpoint the second floor")
			return
	if not _check(FileAccess.get_sha256(_progress.autosave_path()) == _story_hash, "story save is unchanged"):
		return
	print("CARTOGRAPHY NATIVE PASS seed=", seed, " surveyed=", observed.size(), " ", ProjectSettings.globalize_path(_directory))
	quit()


func _chart_secret(dungeon: Dungeon) -> bool:
	var passage: Dictionary = dungeon.plan.passages.filter(
		func(row: Dictionary) -> bool: return dungeon.plan.rooms[row.edge.y].role == "secret").front()
	var room: Dictionary = dungeon.plan.rooms[passage.edge.y]
	var threshold := Floor.secret_entry(dungeon.plan, passage)
	if not await _walk_plan(dungeon, threshold - Vector2i(passage.axis)):
		return _check(false, "physical path to the secret seam")
	await create_timer(0.13).timeout
	if not _check(not dungeon._atlas.ink.has(room.center) and not dungeon._atlas.ink.has(threshold),
		"standing at the seam leaks neither the hidden door nor the chamber"):
		return false
	await _capture("atlas-secret-closed")
	await _interact()
	if not _check(dungeon._opened_secrets.has(room.id) and not dungeon._atlas.ink.has(room.center),
		"opening the seam does not map the hidden chest from a distance"):
		return false
	for frame in range(4):
		await physics_frame
	# The chest occupies the exact center of this room.
	var approach: Vector2i = room.center - passage.axis
	if not await _walk_plan(dungeon, approach, 1):
		return _check(false, "walk into the opened secret")
	await create_timer(0.13).timeout
	return _check(dungeon._atlas.ink.has(room.center) and dungeon._atlas.markers.any(
		func(row: Dictionary) -> bool: return row.cell == room.center and row.kind == &"chest"), "only the discovered chest appears")


func _chart_controls(dungeon: Dungeon, name: String) -> bool:
	var opening := Time.get_ticks_usec()
	await _key(KEY_M)
	await process_frame
	var first := await _rendered_at()
	var chart := dungeon.find_child("DungeonAtlasCanvas", true, false) as Control
	if not _check(is_instance_valid(chart) and chart.is_visible_in_tree() and paused and not dungeon._minimap.visible,
		"M opens the full map without leaving exploration"):
		return false
	var start: Vector2 = chart.get("_center")
	var zoom: float = chart.get("_zoom")
	await _key(KEY_RIGHT)
	if not _check(chart.get("_center").x > start.x, "keyboard pans the chart"):
		return false
	var position := chart.get_global_rect().get_center()
	await _map_mouse(position, MOUSE_BUTTON_WHEEL_UP, true)
	if not _check(chart.get("_zoom") > zoom, "wheel zooms the chart"):
		return false
	var prior: Vector2 = chart.get("_center")
	await _map_mouse(position, MOUSE_BUTTON_LEFT, true)
	var drag := InputEventMouseMotion.new()
	drag.position = position + Vector2(32, 18)
	drag.global_position = drag.position
	drag.relative = Vector2(32, 18)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	await process_frame
	await _map_mouse(drag.position, MOUSE_BUTTON_LEFT, false)
	if not _check(chart.get("_center").distance_to(prior) > 0.1, "mouse drags the full map"):
		return false
	await _key(KEY_HOME)
	if not _check(chart.get("_center").is_equal_approx(dungeon._atlas.party), "Home recenters on the current leader"):
		return false
	await _capture(name)
	await _key(KEY_ESCAPE)
	if not _check(not paused and dungeon._minimap.visible, "Escape closes the map and returns to exploration"):
		return false
	var reopening := Time.get_ticks_usec()
	await _joy(JOY_BUTTON_LEFT_STICK)
	await process_frame
	var warm := await _rendered_at()
	if not _check(chart.is_visible_in_tree() and paused, "L3 opens the map on a controller"):
		return false
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_LEFT_X
	axis.axis_value = 0.88
	root.push_input(axis, true)
	await create_timer(0.18).timeout
	axis.axis_value = 0.0
	root.push_input(axis, true)
	var pad_zoom: float = chart.get("_zoom")
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	if not _check(chart.get("_center").x > start.x and chart.get("_zoom") > pad_zoom, "controller pans and changes zoom"):
		return false
	await _joy(JOY_BUTTON_Y)
	if not _check(chart.get("_center").is_equal_approx(dungeon._atlas.party), "Y recenters with a controller"):
		return false
	await _joy(JOY_BUTTON_B)
	print("CARTOGRAPHY_UI ", JSON.stringify({"inputToRenderedUs": first - opening, "scale": root.content_scale_factor,
		"reopenToRenderedUs": warm - reopening, "floor": dungeon.floor_number, "chartCells": dungeon._atlas.ink.size()}))
	return _check(not paused and dungeon._minimap.visible, "B closes the controller map")


func _map_mouse(at: Vector2, index: MouseButton, pressed: bool) -> void:
	var button := InputEventMouseButton.new()
	button.position = at
	button.global_position = at
	button.button_index = index
	button.pressed = pressed
	root.push_input(button, true)
	await process_frame
