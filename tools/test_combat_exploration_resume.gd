extends "res://tools/test_dungeon_live_encounter.gd"
## Reproduce the field-draw/combat-strike overlap through native input.

const MIRA := "mira"
var _selected_view := EmberFollowCamera.View.ISO
var _movement := {}


func _run() -> void:
	create_timer(125.0, true).timeout.connect(func(): _check(false, "time limit"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated party and saves"):
		return
	var origin := Fixture.save_map("combat_resume_origin", _directory)
	if not _check(origin != null and change_scene_to_file(origin.resource_path) == OK, "open source map"):
		return
	await scene_changed
	Dungeon.next_seed = 101
	if not _check(EmberMapTransition.visit_test_location(self, _progress, MAP_ID) == OK, "use the normal dungeon entry"):
		return
	await scene_changed
	if not await _case(101, "enemy"):
		return
	if not _check(EmberMapTransition.return_from_dungeon(self, _progress) == OK, "return from the live dungeon"):
		return
	await scene_changed
	if _check(current_scene.scene_file_path == origin.resource_path and not _progress.combat_party_locked,
			"source map recovers exploration control"):
		print("COMBAT_EXPLORATION_RESUME PASS ", _directory)
		quit()


func _enemy_approach(door: Vector3) -> bool:
	var controller := _player.camera_rig
	for choice in [[KEY_6, EmberFollowCamera.View.ISO], [KEY_7, EmberFollowCamera.View.REAR],
			[KEY_8, EmberFollowCamera.View.SIDE], [KEY_5, EmberFollowCamera.View.AUTO], [KEY_6, _selected_view]]:
		_send_key(choice[0], true)
		_send_key(choice[0], false)
		await process_frame
		if not _check(controller.current_camera_view() == choice[1], "the existing camera keys select " + str(choice[1])):
			return false
	_place_player(door + Vector3.RIGHT * 1.65)
	for frame in 26:
		await physics_frame
	if not await _check_movement("mira before battle"):
		return false
	var facing := _boar._facing
	_boar.set_patrol_route(PackedVector3Array([_boar.global_position]))
	_place_player(_boar.global_position + facing * 2.1)
	await physics_frame
	_click()
	Input.flush_buffered_events()
	if not _check(_player.controlled_hero_id == MIRA and _player._hoshi_visual.staff_action_active(),
			"field input starts drawing before the enemy can strike"):
		return false
	for frame in 140:
		if _host.battle != null:
			return true
		await physics_frame
	return _check(false, "the boar closes the gap and starts the fight")


func _retry_and_restart(hud: Node, _seed: int) -> bool:
	var visual := _player._hoshi_visual
	var controlled_camera := _player.camera_rig.view_camera() as Camera3D
	if not _check(visual._combat_pose_active and visual.can_process() and visual.motion.assigned_animation == &"battle/idle",
			"an interrupted field draw hands off to the real battle pose"):
		return false
	var state: Dictionary = hud._state
	# Stage a decisive staff hit through the real HUD command and return path.
	state.units[ENEMY].hp = 1
	state.units[ENEMY].nextAt = 50.0
	state.units.mira.nextAt = -10.0
	state.units.protagonist.nextAt = 10.0
	hud._refresh()
	var strike := Grid.approach_command_preview(hud.state_snapshot(), "mira_water_shot", ENEMY)
	if not _check(strike.get("ok", false), "the shared HUD resolves Mira's water shot"):
		return false
	hud._current_preview = strike
	await hud._confirm_action()
	await _wait_for_combat_show(hud)
	if not _check(Combat.outcome(hud.state_snapshot()) == "victory", "the staff command wins the encounter"):
		return false
	var finish := hud.find_child("CombatResultContinue", true, false) as Button
	finish.pressed.emit()
	for frame in 120:
		if _host.battle == null and not _progress.combat_party_locked:
			break
		await physics_frame
	if not _check(_host.battle == null and _dungeon.cleared_count == 1, "victory progresses the actual dungeon"):
		return false
	var door: Vector2i = _dungeon.plan.rooms[1].west
	var pad := Vector3(door.x + 2.6, 0.1, door.y + 0.5)
	_place_player(pad)
	if not await _check_movement("mira after victory"):
		return false
	if not _check(visual.can_process() and visual.animation_runtime.can_process() and not visual._battle_staff
			and _progress.party_member_view(MIRA).equipment.get("weapon") == "staff"
			and not _player._ui_blocks_movement(), "weapon and both animation layers return to exploration"):
		return false
	if not _check(root.get_camera_3d() == controlled_camera and _player.camera_rig.current_camera_view() == _selected_view,
			"victory returns to the selected exploration camera"):
		return false
	for frame in 140:
		if not visual.staff_action_active():
			break
		await physics_frame
	_click()
	Input.flush_buffered_events()
	if not _check(visual.staff_action_active(), "Mira can start another weapon action after victory"):
		return false
	_send_key(KEY_TAB, true)
	_send_key(KEY_TAB, false)
	await physics_frame
	if not _check(_player.controlled_hero_id == KAI and _player._hoshi_visual.actor == _player, "Tab hands control and pose ownership to Kai"):
		return false
	_place_player(pad)
	for frame in 30:
		await physics_frame
	if not await _check_movement("kai after Tab"):
		return false
	var base_speed: float = _movement.speed
	_place_player(pad)
	_send_key(KEY_CTRL, true)
	var moved := await _check_movement("kai with Ctrl")
	_send_key(KEY_CTRL, false)
	if not moved or not _check(float(_movement.speed) > base_speed * 1.35, "Kai's Ctrl increases actual ground speed"):
		return false
	_send_key(KEY_TAB, true)
	_send_key(KEY_TAB, false)
	await physics_frame
	_place_player(pad)
	for frame in 70:
		await physics_frame
	if not _check(_player.controlled_hero_id == MIRA and _player._hoshi_visual == visual, "Tab returns to the existing Mira actor"):
		return false
	return await _check_movement("mira after second Tab")


func _check_movement(label: String) -> bool:
	var active := _player._hoshi_visual
	var root_start := _player.global_position
	var start_angle: float = active.rotation.y
	var leg := -1
	for index in active.skeleton.get_bone_count():
		var name := String(active.skeleton.get_bone_name(index)).to_lower()
		if "lowerleg" in name or "calf" in name or "shin" in name:
			leg = index
			break
	if not _check(leg >= 0, "test the actual lower-leg pose on " + _player.controlled_hero_id):
		return false
	var initial_pose: Quaternion = active.skeleton.get_bone_pose_rotation(leg)
	var leg_angle := 0.0
	var body_angle := 0.0
	var speed := 0.0
	var gait := false
	for action: StringName in [&"move_east", &"move_south"]:
		Input.action_press(action)
		for frame in 18:
			await physics_frame
			leg_angle = maxf(leg_angle, initial_pose.angle_to(active.skeleton.get_bone_pose_rotation(leg)))
			body_angle = maxf(body_angle, absf(angle_difference(start_angle, active.rotation.y)))
			speed = maxf(speed, _flat(_player.get_real_velocity()).length() / _player.tile_size)
			gait = gait or active.current_motion.begins_with("jog") or active.current_motion.begins_with("run")
		Input.action_release(action)
	_movement = {"phase":label, "speed":speed, "distance":_flat(_player.global_position-root_start).length(),
		"leg_angle":leg_angle, "yaw":body_angle, "gait":gait, "battle_mode":active._battle_staff}
	print("EXPLORATION_RESUME ", JSON.stringify(_movement))
	return _check(_movement.distance > 0.35 and gait and leg_angle > 0.12 and body_angle > 0.1,
		"ground displacement, gait and actual pose return for " + label)


func _send_key(key: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
