extends "res://tools/test_dungeon_art.gd"
## Native input/camera regression on ordinary island and expedition encounters.

var _capture_index := 0
var _expected_explore_view := EmberFollowCamera.View.REAR


func _run() -> void:
	if "--camera-island" not in OS.get_cmdline_user_args():
		await super._run()
		return
	root.size = Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	process_frame.connect(_record_frame)
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and change_scene_to_file(START) == OK, "open isolated island"):
		return
	await scene_changed
	await _key(KEY_7)
	if await _island() and _check(current_scene._player.camera_rig.current_camera_view() == EmberFollowCamera.View.REAR,
		"island victory restores the third-person camera"):
		print("TACTICAL CAMERA ISLAND PASS")
		quit()


func _attach(host: Node) -> bool:
	if not await super._attach(host):
		return false
	_capture_index += 1
	return await _camera_case(host, "camera-%d" % _capture_index)


func _angle_photos(dungeon: Dungeon, prefix: String) -> bool:
	if not await super._angle_photos(dungeon, prefix):
		return false
	_expected_explore_view = EmberFollowCamera.View.ISO if dungeon.floor_number == 2 else EmberFollowCamera.View.REAR
	await _key(KEY_6 if _expected_explore_view == EmberFollowCamera.View.ISO else KEY_7)
	for frame in range(20):
		await physics_frame
	return _check(dungeon._player.camera_rig.current_camera_view() == _expected_explore_view, "field entry begins in the chosen exploration view")


func _capture_floor(dungeon: Dungeon) -> bool:
	if not await super._capture_floor(dungeon):
		return false
	return not _art_views or _check(dungeon._player.camera_rig.current_camera_view() == _expected_explore_view,
		"victory restores the selected exploration view")


func _camera_case(host: Node, prefix: String) -> bool:
	var rig := _world.get_node("CameraRig") as OrbitCamera
	var camera := rig.get_node("CombatCamera3D") as Camera3D
	var field_center := Vector2(root.size) * Vector2(0.52, 0.47)
	var state: Dictionary = _hud.state_snapshot()
	if not _check(rig.smart_view_active() and rig._has_focus_bounds and camera.is_current()
		and camera.projection == Camera3D.PROJECTION_ORTHOGONAL and rig.pitch_degrees >= 54.0,
		"ordinary encounter opens in the adaptive orthographic overview"):
		return false
	if not await _smart_composition(rig, state, prefix):
		return false
	await _key(KEY_HOME)
	await create_timer(0.54).timeout
	var home := rig.view_snapshot()
	await _key(KEY_END)
	await create_timer(0.54).timeout
	if not _check(rig.following, "End follows the active fighter"):
		return false
	var follow_at := rig.target
	_start_frames()
	Input.action_press("battle_camera_right")
	for frame in range(90):
		await process_frame
	Input.action_release("battle_camera_right")
	_stop_frames(prefix + "-pan")
	await create_timer(0.12).timeout
	if not _check(not rig.following and not rig.smart_view_active() and rig.target.distance_to(follow_at) > 0.12,
		"WASD disengages follow, holds the manual mode and pans at current zoom"):
		return false
	var yaw := rig.yaw_degrees
	var pan_at := rig.target
	_start_frames()
	for frame in range(120):
		_motion(field_center, Vector2(6.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
		await process_frame
	_stop_frames(prefix + "-orbit-360")
	await create_timer(0.20).timeout
	if not _check(absf(absf(rig.yaw_degrees - yaw) - 360.0) < 1.0, "RMB completes a full independent orbit"):
		return false
	_motion(field_center, Vector2.ZERO, 0)
	await create_timer(0.13).timeout
	_start_frames()
	_motion(field_center, Vector2(180.0, 27.0 if rig.pitch_degrees > 42.0 else -27.0), MOUSE_BUTTON_MASK_RIGHT)
	await _key(KEY_PAGEUP)
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_UP, false)
	for frame in range(110):
		await process_frame
	_stop_frames(prefix + "-pitch-height-zoom")
	var zoom_key := "distance" if rig.projection_mode == 1 else "orthographicSize"
	if not _check(rig.target.y > pan_at.y and not is_equal_approx(rig.pitch_degrees, home.pitchDegrees)
		and float(rig.view_snapshot()[zoom_key]) < float(home[zoom_key]), "height, pitch and zoom are independent: y %.2f→%.2f, pitch %.2f→%.2f, zoom %.2f→%.2f" % [
			pan_at.y, rig.target.y, home.pitchDegrees, rig.pitch_degrees, home[zoom_key], rig.view_snapshot()[zoom_key]]):
		return false
	await _capture(prefix + "-free")
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_UP, true)
	var reversing_from := float(rig.view_snapshot()[zoom_key])
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_DOWN, true)
	await _mouse_button(field_center, MOUSE_BUTTON_WHEEL_DOWN, false)
	if not _check(float(rig.view_snapshot()[zoom_key]) > reversing_from, "wheel reversal responds before the previous zoom settles"):
		return false
	var before_drag := rig.target
	await _mouse_button(field_center, MOUSE_BUTTON_MIDDLE, true)
	_motion(field_center, Vector2(150.0, 32.0), MOUSE_BUTTON_MASK_MIDDLE)
	await _mouse_button(field_center, MOUSE_BUTTON_LEFT, true)
	await _mouse_button(field_center, MOUSE_BUTTON_LEFT, false)
	await _mouse_button(field_center, MOUSE_BUTTON_MIDDLE, false)
	await create_timer(0.20).timeout
	if not _check(rig.target.distance_to(before_drag) > 0.10 and _hud.state_snapshot() == state, "middle drag pans and blocks left confirmation"):
		return false
	await _key(KEY_HOME)
	await create_timer(0.54).timeout
	var origin := rig.target
	_motion(field_center, Vector2(180.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
	await create_timer(0.20).timeout
	var world_right := camera.global_basis.x
	Input.action_press("battle_camera_right")
	await create_timer(0.24).timeout
	Input.action_release("battle_camera_right")
	await create_timer(0.12).timeout
	if not _check((rig.target - origin).dot(world_right) > 0.1, "WASD stays screen-relative after a 90 degree turn"):
		return false
	if not await _pad_camera(rig, field_center, zoom_key):
		return false
	if not _check(not rig.following and rig._focus_bounds.grow(0.01).has_point(rig.target), "gamepad pan stays in the arena bounds"):
		return false
	await _key(KEY_HOME)
	await create_timer(0.54).timeout
	var active := Combat.current_unit_id(state)
	for team in ["hero", "enemy"]:
		for unit: Dictionary in state.units.values():
			if unit.team != team or unit.id == active or int(unit.hp) <= 0:
				continue
			_hud._compass_inspected = unit.id
			await _key(KEY_V)
			await create_timer(0.53).timeout
			if not _check(rig.target.distance_to(_world.to_global(_world._world_position(unit.cell))) < 0.09, "V focuses an inspected " + team):
				return false
			break
	_hud._compass_inspected = ""
	await _key(KEY_HOME)
	await create_timer(0.54).timeout
	await _key(KEY_M)
	var possible := Grid.reachable_cells(state, active)
	if not possible.is_empty():
		var destination: Vector2i = possible.back()
		await _hover_cell(destination)
		await _click(_world.screen_position_for_cell(destination))
		if not _check(_hud._manual_move_selected, "normal field click stages MOVE"):
			return false
		var planned: Vector2i = _hud._pending_cell
		await _key(KEY_F)
		await create_timer(0.53).timeout
		if not _check(rig.target.distance_to(_world.to_global(_world._world_position(planned))) < 0.09, "F focuses the existing staged MOVE"):
			return false
		await _key(KEY_2)
		if not _check(_hud._pending_cell == planned and not rig.following, "skill drawer preserves free camera and staged movement"):
			return false
		await _key(KEY_ESCAPE)
		if _hud._manual_move_selected:
			await _key(KEY_ESCAPE)
		if _hud._pause_overlay.visible:
			await _key(KEY_ESCAPE)
	await _key(KEY_HOME)
	await create_timer(0.54).timeout
	var now := rig.view_snapshot()
	if not _check(now.target.distance_to(home.target) < 0.03 and is_equal_approx(now[zoom_key], home[zoom_key])
		and rig.smart_view_active() and not rig.following and _hud.state_snapshot() == state,
		"Home restores smart overview without committing any action"):
		return false
	print("TACTICAL CAMERA PASS ", prefix, " ", host.encounter_id)
	return true


func _smart_composition(rig: OrbitCamera, state: Dictionary, prefix: String) -> bool:
	var view := root.get_visible_rect().grow(-30.0)
	var living: Array[Vector2i] = []
	for unit: Dictionary in state.units.values():
		if int(unit.hp) <= 0:
			continue
		living.append(unit.cell)
		if not _check(view.has_point(_world.screen_position_for_cell(unit.cell)), "whole party and enemy group start in-frame"):
			return false
	if not _check(living.size() >= 2, "real overview includes both teams"):
		return false
	await _capture(prefix + "-smart-overview")
	var home := rig.view_snapshot()
	var hovered: Vector2i = living.back()
	_motion(_world.screen_position_for_cell(hovered), Vector2.ZERO, 0)
	await create_timer(0.24).timeout
	if not _check(rig.view_snapshot() == home, "hover alone cannot pull the smart camera"):
		return false
	rig.orthographic_size = rig.min_orthographic_size
	rig.apply_settings()
	var far := Vector2i(int(state.grid.width) - 1, int(state.grid.height) - 1)
	_world.frame_tactical_plan({"movementPath": [Vector2i.ZERO, far], "footprint": living}, far)
	await create_timer(0.53).timeout
	if not _check(rig.orthographic_size > rig.min_orthographic_size and living.all(
		func(cell: Vector2i) -> bool: return view.has_point(_world.screen_position_for_cell(cell))),
		"smart framing fits the route, active fighter and affected area"):
		return false
	return true


func _motion(at: Vector2, relative: Vector2, buttons: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = relative
	event.button_mask = buttons
	root.push_input(event, true)


func _mouse_button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame


func _pad_camera(rig: OrbitCamera, at: Vector2, zoom_key: String) -> bool:
	_motion(at, Vector2.ZERO, 0)
	var yaw := rig.yaw_degrees
	_pad_axis_event(JOY_AXIS_RIGHT_X, 0.92)
	await create_timer(0.22).timeout
	_pad_axis_event(JOY_AXIS_RIGHT_X, 0.0)
	await create_timer(0.12).timeout
	if not _check(absf(rig.yaw_degrees - yaw) > 4.0, "right stick rotates around the current point"):
		return false
	var modifier := InputEventJoypadButton.new()
	modifier.button_index = JOY_BUTTON_LEFT_STICK
	modifier.pressed = true
	root.push_input(modifier, true)
	var from := rig.target
	_pad_axis_event(JOY_AXIS_RIGHT_X, 0.95)
	await create_timer(0.24).timeout
	_pad_axis_event(JOY_AXIS_RIGHT_X, 0.0)
	var old_zoom := float(rig.view_snapshot()[zoom_key])
	await _joy(JOY_BUTTON_DPAD_UP)
	await create_timer(0.17).timeout
	if not _check(rig.target.distance_to(from) > 0.1 and float(rig.view_snapshot()[zoom_key]) < old_zoom,
		"L3 changes the stick to pan and the d-pad to zoom"):
		return false
	await _joy(JOY_BUTTON_A)
	if not _check(rig.following, "L3 + A follows without confirming a cell"):
		return false
	await _joy(JOY_BUTTON_Y)
	if not _check(not rig.following, "L3 + Y returns to overview"):
		return false
	modifier.pressed = false
	root.push_input(modifier, true)
	return true


func _pad_axis_event(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)


func _cast_gallery_action(prefix: String) -> bool:
	var rig := _world.get_node("CameraRig") as OrbitCamera
	rig.action_camera_enabled = true
	_motion(Vector2(root.size) * 0.5, Vector2(72.0, 9.0), MOUSE_BUTTON_MASK_MIDDLE)
	await create_timer(0.20).timeout
	var user_view := rig.view_snapshot()
	var action_views: Array[Vector3] = []
	var record := func(phase: StringName, solved: Dictionary):
		if phase == &"prepare" and solved.get("actionId") == "mira_water_shot":
			action_views.append(rig._action_target)
	_world.action_phase.connect(record)
	if not await super._cast_gallery_action(prefix):
		return false
	_world.action_phase.disconnect(record)
	await create_timer(0.56).timeout
	var returned := rig.view_snapshot()
	return _check(not action_views.is_empty() and not action_views[0].is_finite() and not rig.smart_view_active()
		and returned.target.distance_to(user_view.target) < 0.04
		and returned.pitchDegrees == user_view.pitchDegrees and returned.distance == user_view.distance
		and returned.orthographicSize == user_view.orthographicSize, "actual elemental action preserves the manual camera and lens")
