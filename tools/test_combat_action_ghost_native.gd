extends "res://tools/test_dungeon_art.gd"
## Native render and input on the expedition's actual battle host.

func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus",
			"isolated native Forward+"):
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if "--hud-125" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
	process_frame.connect(_record_frame)
	create_timer(160.0, true).timeout.connect(func(): _check(false, "ghost probe timeout"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	var camera_mode := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--camera-mode="):
			camera_mode = int(arg.trim_prefix("--camera-mode="))
	if camera_mode >= 0:
		_progress.set_ui_preference(OrbitCamera.TACTICAL_VIEW_PREFERENCE, camera_mode)
	if not await _open_expedition(4):
		return
	var dungeon := current_scene as Dungeon
	for index in dungeon.hosts.size():
		var host := dungeon.hosts[index]
		if host.encounter_id != "lake_beetle_pass":
			continue
		if "--field-bolt" in OS.get_cmdline_user_args():
			if await _field_bolt_case(dungeon, host):
				print("FIELD BOLT PASS physical contact on a moving field enemy without a locked target")
				quit()
			return
		_place_for_field_contact(dungeon, host)
		if not await _attach(host):
			return
		if camera_mode >= 0:
			if await _test_camera_mode(camera_mode):
				print("TACTICAL VIEW PASS ", camera_mode, " ", ProjectSettings.globalize_path(_directory))
				quit()
			return
		if "--jrpg-ui" in OS.get_cmdline_user_args():
			if await _jrpg_ui_case():
				print("JRPG COMMAND LIST PASS ", ProjectSettings.globalize_path(_directory))
				quit()
			return
		if await _projection_case():
			print("ACTION GHOST NATIVE PASS ", ProjectSettings.globalize_path(_directory))
			quit()
		return
	_check(false, "seed 4 contains the armored passage")


func _jrpg_ui_case() -> bool:
	await _key(KEY_2)
	await create_timer(0.25).timeout
	if not _check(_hud._command_drawer.visible, "skills open a list through the normal hotkey"):
		return false
	var buttons := _hud._command_drawer_list.get_children() as Array[Node]
	if not _check(not buttons.is_empty() and buttons.all(func(button: Button) -> bool:
		var columns := button.get_node("ListColumns") as HBoxContainer
		return (columns != null and columns.get_child(0).custom_minimum_size == Vector2(27, 27)
			and columns.get_child(-1).custom_minimum_size.x == 57.0
			and button.size.y == 44.0)), "skills use fixed rows with independent icon and cost columns"):
		return false
	for button: Button in buttons.slice(0, 3):
		var title := button.get_node("ListColumns").get_child(1) as Label
		var required := title.get_theme_font("font").get_string_size(title.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
		if not _check(title.size.x >= required, "common action name fits beside the shortcut: " + title.text):
			return false
	if not _check(_hud._compass._context.visible and not _hud._command_drawer.get_global_rect().intersects(
		_hud._compass._context.get_global_rect()), "focused skill details open below the list"):
		return false
	await _capture("commands-and-description")
	await _key(KEY_ESCAPE)
	if not _check(not _hud._command_drawer.visible, "Escape returns to the field"):
		return false
	var low: Dictionary = _hud.state_snapshot()
	low.units[Combat.current_unit_id(low)].mp = 0
	_hud._state = low
	_hud._refresh()
	await _key(KEY_2)
	await process_frame
	for button: Button in _hud._command_drawer_list.get_children():
		if not button.tooltip_text.contains("нужно"):
			continue
		button.grab_focus()
		await process_frame
		var focused: bool = root.gui_get_focus_owner() == button and _hud._compass._detail.text.contains("MP")
		await _key(KEY_ENTER)
		return _check(focused and _hud.state_snapshot() == low and _hud._selected_action.is_empty(),
			"focused unavailable ability explains its resource requirement and cannot spend or commit")
	return _check(false, "test hero has a technique with an MP requirement")


func _field_bolt_case(dungeon: Dungeon, host: Node3D) -> bool:
	var enemy := host.get_node("Member0") as EmberFieldEnemy
	var initial := enemy.global_position
	for frame in 40:
		await physics_frame
	if not _check(enemy.field_ready_for_battle() and enemy.global_position.distance_to(initial) > 0.06,
		"field target patrols before the projectile is launched"):
		return false
	var body := enemy.get_node("Shape") as CollisionShape3D
	var aim := body.global_position
	var clear := Vector3.ZERO
	var space := enemy.get_world_3d().direct_space_state
	for offset: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var origin := aim + offset * 1.15
		var ray := PhysicsRayQueryParameters3D.create(origin, aim, 1)
		if space.intersect_ray(ray).is_empty():
			clear = origin
			break
	if not _check(not clear.is_zero_approx(), "clear line to the patrolling body"):
		return false
	var projectile := preload("res://scripts/ember_staff_projectile.gd").new()
	var hit := [null]
	projectile.launch(1.0, dungeon._player.get_rid(), clear.direction_to(aim), null,
		func(other: Node3D, _direction: Vector3): hit[0] = other)
	dungeon.add_child(projectile)
	projectile.global_position = clear
	for frame in 15:
		await physics_frame
	return _check(hit[0] == enemy, "the untracked bolt physically hits the living field body")


func _test_camera_mode(mode: int) -> bool:
	var rig := _world.get_node("CameraRig") as OrbitCamera
	var camera := rig.get_node("CombatCamera3D") as Camera3D
	var perspective := mode == OrbitCamera.TacticalView.HIGH_PERSPECTIVE
	if not _check(rig.tactical_view == mode and camera.projection == (Camera3D.PROJECTION_PERSPECTIVE
		if perspective else Camera3D.PROJECTION_ORTHOGONAL) and rig.smart_view_active(),
		"normal encounter applies the chosen projection and opens overview"):
		return false
	await _capture("camera-mode-%d" % mode)
	var base := rig.view_snapshot()
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	event.relative = Vector2(36, 24)
	event.position = Vector2(root.size) / 2.0
	Input.parse_input_event(event)
	await create_timer(0.35).timeout
	var turned := absf(rig.yaw_degrees - base.yawDegrees) > 3.0 and absf(rig.pitch_degrees - base.pitchDegrees) > 3.0
	if not _check(turned == (mode != OrbitCamera.TacticalView.FIXED_ORTHOGRAPHIC),
		"only free modes allow both manual orbit axes"):
		return false
	await _key(KEY_HOME)
	await create_timer(0.55).timeout
	if not _check(rig.smart_view_active() and camera.is_current(), "Home restores intelligent framing"):
		return false
	if not perspective:
		return true
	var far_point := rig.target + camera.global_basis.x * rig.distance
	return _check(rig.frame_tactical(PackedVector3Array([rig.target, far_point]), Vector2(0.74, 0.72)),
		"perspective smart framing responds to an offscreen point")


func _projection_case() -> bool:
	var before: Dictionary = _hud.state_snapshot()
	var id := Combat.current_unit_id(before)
	var origin: Vector2i = before.units[id].cell
	var stops := Grid.reachable_cells(before, id)
	stops.erase(origin)
	if not _check(stops.size() >= 2, "hero has two distinct planning cells"):
		return false
	var stop: Vector2i = stops[0]
	var second: Vector2i = stops[1]
	var rig := _world.get_node("CameraRig") as OrbitCamera
	var body_origin: Vector3 = _world._presentation_root(id).global_position
	await _sample("without-ghost", 90)
	await _capture("mov-ready")
	await _hover_cell(stop)
	var projected: Vector3i = _hud._compass._mov_signature
	if not _check(projected.x > 0 and projected.y == _hud._action_plan.movementCost and projected.y > 0,
			"MOV tracks the hovered route from ActionPlan"):
		return false
	await _capture("mov-hover")
	if not _check(_world._action_ghost == null and _hud.state_snapshot() == before,
			"hover draws only the prospective route"):
		return false
	var started := Time.get_ticks_usec()
	await _click(_world.screen_position_for_cell(stop))
	var first_us := Time.get_ticks_usec() - started
	await create_timer(0.20).timeout
	var ghost := _world._action_ghost as Node3D
	if not _check(is_instance_valid(ghost) and ghost.visible and _hud._pending_cell == stop
			and _world._presentation_root(id).global_position.is_equal_approx(body_origin)
			and _world.projected_occupant_at(stop).is_empty() and _world.projected_occupant_at(origin) == id
			and ghost.find_children("*", "CollisionObject3D", true, false).is_empty()
			and _hud.state_snapshot() == before, "projection leaves the actor and state at the origin (hero=%s, stop=%s, selected=%s, ghost=%s)" % [
				id, stop, _hud._pending_cell, ghost]):
		return false
	var visual := _world._combat_actor_visual(id) as Node3D
	var source_poses := visual.find_children("*", "Skeleton3D", true, false) if visual != null else []
	var poses := ghost.find_children("*", "Skeleton3D", true, false)
	if not _check(not ghost.find_children("*", "MeshInstance3D", true, false).is_empty()
			and (source_poses.is_empty() or not poses.is_empty() and poses[0] != source_poses[0]),
			"projection retains the meshes and an independent skeleton for a skinned model"):
		return false
	await _capture("ghost-selected")
	await _sample("with-ghost", 90)
	await _click(_world.screen_position_for_cell(second))
	await create_timer(0.20).timeout
	if not _check(_world._action_ghost == ghost and _hud._pending_cell == second
			and ghost.position.is_equal_approx(_world._world_position(second, _world.UNIT_Y_OFFSET)),
			"changing the plan reuses the rendered snapshot"):
		return false
	await _key(KEY_1)
	var target := ""
	for other: Dictionary in before.units.values():
		if other.team == "enemy" and int(other.hp) > 0:
			target = other.id
			await _hover_cell(other.cell)
			break
	if not _check(not target.is_empty() and _hud.state_snapshot() == before and ghost.visible,
			"arming and aiming a basic action has no combat consequences"):
		return false
	await _capture("ghost-aim")
	await _key(KEY_ESCAPE)
	if not _check(ghost.visible and _hud._pending_cell == second, "canceling aim preserves MOVE"):
		return false
	Input.action_press("battle_camera_right")
	await create_timer(0.20).timeout
	Input.action_release("battle_camera_right")
	await _click(_world.screen_position_for_cell(stop))
	if not _check(not rig.smart_view_active() and _hud._pending_cell == stop,
			"selecting a position preserves manual camera control (smart=%s, stop=%s, selected=%s)" % [
				rig.smart_view_active(), stop, _hud._pending_cell]):
		return false
	await _key(KEY_HOME)
	await _key(KEY_ESCAPE)
	await create_timer(0.20).timeout
	if not _check(not ghost.visible and not _hud._manual_move_selected and _hud.state_snapshot() == before, "clearing a plan fades the projection and keeps resources"):
		return false
	await _hover_cell(stop)
	await _joy(JOY_BUTTON_A)
	if not _check(_world._action_ghost == ghost and _hud._pending_cell == stop, "synthetic gamepad accepts the same plan"):
		return false
	await _joy(JOY_BUTTON_B)
	await _hover_cell(second)
	await _key(KEY_ENTER)
	if not _check(_world._action_ghost == ghost and _hud._pending_cell == second, "keyboard stages the same projection"):
		return false
	var path := Grid.movement_path(before, id, second)
	var shown := []
	_world.action_phase.connect(func(phase: StringName, resolved: Dictionary) -> void:
		if phase == &"prepare" and resolved.get("actorId") == id:
			shown.append(resolved.get("movementPath", [])))
	await _key(KEY_G)
	await _settle()
	var after: Dictionary = _hud.state_snapshot()
	print("ACTION GHOST INPUT_TO_FRAME_US ", first_us)
	return _check(after.turn > before.turn and after.units[id].cell == second and _world._action_ghost == null
			and not shown.is_empty() and shown[0] == path,
		"Guard walks the confirmed route and removes the projection")
