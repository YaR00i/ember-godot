extends "res://tools/test_dungeon_live_encounter.gd"
## Native entry and resolver; fixture HP makes the decisive attacks repeatable.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const HEROES := ["protagonist", "mira", "orik", "sena"]
var _output := ""
var _record := ""
var _record_at := 0
var _frames := 0
var _started := 0
var _commit_ms := -1.0
var _ready_ms := -1.0
var _positions := {}
var _camera_blended := false
var _phase := ""


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var count := 4
	var reopen := ""
	for option in args:
		if option.begins_with("--frames="):
			_output = option.trim_prefix("--frames=")
		if option.begins_with("--record="):
			_record = option.trim_prefix("--record=")
		if option.begins_with("--heroes="):
			count = int(option.trim_prefix("--heroes="))
		if option.begins_with("--restore-victory="):
			reopen = option.trim_prefix("--restore-victory=")
	root.size = Vector2i(1920, 1080) if "--1080" in args else Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_factor = 1.25 if "--125" in args else 1.0
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	create_timer(180.0, true).timeout.connect(func(): _check(false, "victory test timed out"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK and RenderingServer.get_current_rendering_method() == "forward_plus", "isolated Forward+"):
		return
	print("VICTORY_CONFIG ", root.size, " scale=", root.content_scale_factor, " roster=", count)
	_progress.persistence_enabled = true
	_progress.restore_enabled = true
	if not reopen.is_empty():
		await _restore_after_exit(reopen)
		return
	_progress.set_active_hero_ids(HEROES.slice(0, count), false)
	if not _check(change_scene_to_file(ISLAND) == OK, "normal island scene"):
		return
	await scene_changed
	await _settle(16)
	_player = current_scene.get("_player")
	await _key_or_pad(KEY_6)
	_host = current_scene.get_node("Map/Props/Enemy_13a4a812")
	_boar = _host.get_node("Actor")
	var zone := _host.get_node("SpawnZone") as Area3D
	_player.global_position = zone.global_position
	_player.reset_physics_interpolation()
	for frame in 15:
		await physics_frame
	if not _check(_host.field_spawn_is_open(), "island player enters the authored spawn zone"):
		return
	var hud := await _engage(_host, _boar)
	if hud == null or not await _win_native(hud, "island", false, "--island-video" in args):
		return
	var story_path := _progress.autosave_path()
	var story_hash := FileAccess.get_sha256(story_path)
	if not _check(not story_hash.is_empty(), "the story victory already has an autosave"):
		return
	var saved := EmberExploreState.new()
	saved.storage_root = _progress.storage_root
	saved.legacy_storage_root = _progress.legacy_storage_root
	var loaded := saved.load_autosave()
	var story_matches: bool = loaded and saved.party_member_view(KAI).xp == _progress.party_member_view(KAI).xp
	saved.free()
	if not _check(story_matches, "a fresh save owner sees island XP before the panel closes"):
		return
	if "--island-only" in args:
		print("VICTORY_RECEIPT_ISLAND PASS ", _directory)
		quit()
		return
	await _enter_dungeon(false)
	_dungeon = current_scene as Dungeon
	if not _check(_dungeon != null and _dungeon.run_seed == 4, "Esc → Карты → Подземелье, seed 4"):
		return
	_player = _dungeon._player
	for id in _progress.active_hero_ids:
		_progress.party[id].xp = 24
	_host = _dungeon.hosts[0]
	if "--multi-level" in args:
		var card := _host.encounter_definition().duplicate() as EmberEncounterResource
		card.victory_xp = 80
		_host.encounter_override = card
	_boar = _host.get_node("Member0")
	hud = await _engage(_host, _boar)
	if hud == null or not _retry(hud):
		return
	if not await _win_native(hud, "dungeon", true, "--island-video" not in args):
		return
	if not _check(_dungeon.cleared_count == 1 and _progress.read_dungeon_run().data.victories.size() == 1,
			"run checkpoint includes the victory while the panel is open"):
		return
	var panel: Control = _dungeon.get("_victory_receipt_ui")
	if "--quit-on-receipt" in args:
		if _check(panel.visible, "quit while the reward panel is showing"):
			print("VICTORY_EXIT_FIXTURE ", _directory)
			quit()
		return
	panel.present(_host.victory_receipt)
	if not _check(panel._skip_button.visible, "presentation can be replayed independently of the checkpoint"):
		return
	await _key_or_pad(KEY_UNKNOWN, JOY_BUTTON_LEFT_STICK)
	var journey = _dungeon.get("_journey")
	if not _check(not panel._skip_button.visible and not journey.is_open(), "L3 accelerates only the presentation"):
		return
	await _key_or_pad(KEY_UNKNOWN, JOY_BUTTON_LEFT_STICK)
	if not _check(journey.current_page == &"floor_map" and not panel.visible, "once XP is revealed L3 opens the floor map"):
		return
	await _key_or_pad(KEY_UNKNOWN, JOY_BUTTON_LEFT_STICK)
	if not _check(not journey.is_open() and panel.visible, "L3 closes the map and restores the receipt"):
		return
	await _key_or_pad(KEY_I)
	if not _check(_dungeon.get("_journey").is_open() and not panel.visible, "bag opens above the receipt"):
		return
	await _key_or_pad(KEY_ESCAPE)
	if not _check(panel.visible and _player.can_process(), "Esc closes bag and restores gameplay plus receipt"):
		return
	await _press_button(panel._box.find_children("*", "Button", true, false).back())
	if not _check(not panel.visible, "mouse dismisses the receipt"):
		return
	var next := _dungeon.hosts[_dungeon._fight_slots.find(3)]
	var next_enemy := next.get_node("Member0") as FieldEnemy
	hud = await _engage(next, next_enemy)
	if hud == null or not _check(not panel._has_receipt, "next encounter starts with a clear receipt layer"):
		return
	if not await _win_native(hud, "second", false, false):
		return
	if not await _open_branch_reward_while_showing():
		return
	var run := _progress.combat_party_snapshot()
	var bag := _progress.inventory.duplicate()
	if not _check(_progress.read_dungeon_run().data.victories.size() == 2, "second victory is independently checkpointed"):
		return
	if not _check(EmberMapTransition.return_from_dungeon(self, _progress) == OK, "return to source while a receipt is open"):
		return
	await scene_changed
	await _settle(10)
	if not _check(current_scene.scene_file_path == ISLAND and FileAccess.get_sha256(story_path) == story_hash, "story autosave stays byte-identical across the run"):
		return
	await _enter_dungeon(true)
	if _check(current_scene.get("cleared_count") == 2 and _progress.combat_party_snapshot() == run
			and _progress.inventory == bag and not current_scene.has_node("CanvasLayer/VictoryReceipt"), "Continue restores XP, bag and encounter progress without replaying presentation"):
		print("VICTORY_RECEIPT PASS ", _directory)
		quit()


func _open_branch_reward_while_showing() -> bool:
	var chest := _dungeon.get_node_or_null("Map/Regions/BranchReward") as EmberRegion
	var panel: Control = _dungeon.get("_victory_receipt_ui")
	if not _check(chest != null and not chest.loot_ids.is_empty() and panel.visible, "branch reward is available during the receipt"):
		return false
	var item := chest.loot_ids[0]
	var before := int(_progress.inventory.get(item, 0))
	_player.global_position = chest.global_position + Vector3.FORWARD * 0.8
	_player.global_position.y = 0.08
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	for frame in 4:
		await physics_frame
	Input.action_press("interact")
	await physics_frame
	await process_frame
	Input.action_release("interact")
	await physics_frame
	return _check(int(_progress.inventory.get(item, 0)) == before + 1 and panel.visible,
		"the F interaction opens a real branch chest under the victory overlay")


func _restore_after_exit(directory: String) -> void:
	if not _check(directory.get_base_dir() == "user://ember-tests" and directory.get_file().begins_with("dungeon-field-"),
			"reopen only an isolated victory fixture"):
		return
	_progress.storage_root = directory.path_join("save-v2")
	_progress.legacy_storage_root = directory.path_join("save-v1")
	var story := _progress.autosave_path()
	var story_hash := FileAccess.get_sha256(story)
	if not _check(not story_hash.is_empty() and _progress.load_autosave(), "load the isolated story save in a new process"):
		return
	var checkpoint := _progress.read_dungeon_run()
	if not _check(checkpoint.present and checkpoint.data.victories.size() == 1, "cold load finds a committed victory"):
		return
	if not _check(change_scene_to_file(ISLAND) == OK, "reopen normally on the island"):
		return
	await scene_changed
	await _settle(16)
	await _enter_dungeon(true)
	var captured := _progress.capture_save()
	var expected: Dictionary = checkpoint.data.explore
	if not _check(current_scene.get("cleared_count") == 1, "cold Continue restores the completed room"):
		return
	for field in ["inventory", "party"]:
		var actual_data: Dictionary = JSON.parse_string(JSON.stringify(captured[field]))
		var expected_data: Dictionary = JSON.parse_string(JSON.stringify(expected[field]))
		if not _check(actual_data == expected_data, "cold Continue restores " + field):
			return
	if _check(FileAccess.get_sha256(story) == story_hash and not current_scene.has_node("CanvasLayer/VictoryReceipt"),
			"cold Continue preserves story bytes and does not replay the receipt"):
		print("VICTORY_COLD_CONTINUE PASS")
		quit()


func _engage(host: Field, enemy: FieldEnemy) -> Node:
	_host = host
	enemy.set_patrol_route(PackedVector3Array([enemy.global_position]))
	var offset := -enemy._facing * host.cell_size * 1.4
	_player.global_position = enemy.global_position + offset + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	current_scene.get("_party_followers").reset_to_leader()
	if not _check(host.engage("rear", "", null, enemy) == OK, "live field entry: " + host.encounter_id + " " + host.last_error):
		return null
	for frame in 300:
		if host.presentation_complete:
			return host.battle.get_node("CombatHUDLayer/CombatHUD")
		await process_frame
	_check(false, "field combat is ready")
	return null


func _retry(hud: Node) -> bool:
	var state: Dictionary = hud.state_snapshot()
	var saved := _progress.combat_party_snapshot()
	_finish_as(hud, "hero")
	var retry := hud.find_child("CombatResultRetry", true, false) as Button
	if not _check(retry.is_visible_in_tree() and _progress.combat_party_snapshot() == saved, "defeat retains its modal Retry and commits nothing"):
		return false
	retry.pressed.emit()
	return _check(hud.state_snapshot().units == state.units, "Retry restores the original projected roster")


func _win_native(hud: Node, label: String, expect_level: bool, video: bool) -> bool:
	_phase = label
	var baseline := label == "dungeon" and "--baseline-window" in OS.get_cmdline_user_args()
	if baseline:
		hud.in_place_context.erase("continuousVictory")
	var before := _progress.combat_party_snapshot()
	var bag := _progress.inventory.duplicate()
	_camera_blended = false
	_commit_ms = -1.0
	_positions.clear()
	_host.battle_returned.connect(_on_commit, CONNECT_ONE_SHOT)
	var camera := _player.camera_rig.view_camera() as Camera3D
	var view := _player.camera_rig.current_camera_view()
	var combat_camera := root.get_camera_3d()
	# Stage only health and turn order; every enemy is finished by a real
	# approach/attack command through the live HUD and arena presentation.
	var targets: Array[String] = []
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "enemy":
			targets.append(unit.id)
	for id in targets:
		var snapshot: Dictionary = hud._state
		for unit: Dictionary in snapshot.units.values():
			unit.nextAt = 50.0
		snapshot.units[id].hp = 1
		var strike := {}
		for actor_id: String in _progress.active_hero_ids:
			var actor: Dictionary = snapshot.units[actor_id]
			actor.nextAt = -10.0
			strike = _finishing_command(hud, actor, id)
			if not strike.is_empty():
				break
			actor.nextAt = 50.0
		if not _check(not strike.is_empty(), "a real finishing command can reach " + id):
			return false
		var final_target: bool = id == targets.back()
		if final_target:
			_started = Time.get_ticks_usec()
			await _capture_frame(label + "-01-battle")
			if video and not _record.is_empty():
				RenderingServer.frame_post_draw.connect(_record_frame)
				await _settle(10)
			_started = Time.get_ticks_usec()
		hud._current_preview = strike
		hud._confirm_action()
		if final_target:
			var arena := _host.battle.get_node("Arena") as EmberCombatGrid3DWorld
			for hero_id in _progress.active_hero_ids:
				_positions[hero_id] = arena.to_global(arena._world_position(hud.state_snapshot().units[hero_id].cell, 0.06))
			if not _check(hud._action_presenting() and _progress.combat_party_snapshot() == before, "final VFX precede the transaction"):
				return false
		else:
			await _wait_for_combat_show(hud)
	var finish := hud.find_child("CombatResultContinue", true, false) as Button
	if baseline:
		await _wait_for_combat_show(hud)
		if _check(finish.is_visible_in_tree() and _progress.combat_party_snapshot() == before,
				"baseline waits for Continue after the very same field result"):
			await _capture_frame("dungeon-baseline-window")
			print("VICTORY_BASELINE PASS")
			quit()
		return false
	var last_span := 0.0
	var focus := _player.global_position
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var current := root.get_camera_3d()
		if current != null and current != combat_camera and current != camera:
			_camera_blended = true
			focus = _player.global_position + Vector3.UP * 0.75 * _host.cell_size
			last_span = _focal_span(current, focus)
		var receipt_ui: Control = current_scene.get("_victory_receipt_ui")
		if _player.can_process() and _host.battle == null and is_instance_valid(receipt_ui) and receipt_ui.visible:
			break
	_ready_ms = (Time.get_ticks_usec() - _started) / 1000.0
	var panel: Control = current_scene.get("_victory_receipt_ui")
	print("VICTORY_HANDOFF ", label, " continue_gone=", not is_instance_valid(finish),
		" blended=", _camera_blended, " camera_restored=", root.get_camera_3d() == camera,
		" view=", _player.camera_rig.current_camera_view(), " wanted=", view,
		" panel=", is_instance_valid(panel) and panel.visible)
	if not _check(not is_instance_valid(finish) and _camera_blended and root.get_camera_3d() == camera
			and _player.camera_rig.current_camera_view() == view and is_instance_valid(panel) and panel.visible,
			"no Continue; intermediate camera, then the original view and nonmodal receipt"):
		return false
	var final_span := _focal_span(camera, focus)
	if last_span > 0.0 and not _check(absf(last_span - final_span) / maxf(last_span, final_span) < 0.24,
			"the final projection handoff preserves framing at the active hero"):
		return false
	var receipt := _host.victory_receipt
	var levels_up := false
	for row: Dictionary in receipt.xpRows:
		var member := _progress.party_member_view(row.heroId)
		if not _check(row.levelAfter == member.level and row.xpAfter == member.xp, "receipt matches committed XP/level for " + row.heroId):
			return false
		levels_up = levels_up or int(row.levelAfter) > int(row.levelBefore)
	if not _check(receipt.xpRows.size() == _progress.active_hero_ids.size() and (levels_up == expect_level or label == "second"), "receipt includes the exact active roster and expected level state"):
		return false
	var total := {}
	for item: Dictionary in receipt.loot:
		total[item.itemId] = int(total.get(item.itemId, 0)) + int(item.count)
	for id in total:
		if not _check(int(_progress.inventory.get(id, 0)) - int(bag.get(id, 0)) == int(total[id]), "receipt matches actual bag delta for " + id):
			return false
	var committed := _progress.combat_party_snapshot()
	var inventory := _progress.inventory.duplicate()
	var error := EmberCombatTransition.finish(self, "victory", _progress)
	if not _check(error == ERR_ALREADY_IN_USE and committed == _progress.combat_party_snapshot() and inventory == _progress.inventory, "duplicate finish grants nothing"):
		return false
	var at := _player.global_position
	var motion := &"move_west"
	Input.action_press(motion)
	for frame in 12:
		await physics_frame
	Input.action_release(motion)
	if not _check(_flat(at - _player.global_position).length() > 0.06 and panel.visible, "player moves while the reward panel is showing"):
		return false
	await create_timer(0.85).timeout
	await _capture_frame(label + "-03-receipt")
	if RenderingServer.frame_post_draw.is_connected(_record_frame):
		await create_timer(0.8).timeout
		RenderingServer.frame_post_draw.disconnect(_record_frame)
	var box: Rect2 = panel._box.get_global_rect()
	if not _check(Rect2(Vector2.ZERO, panel.size).encloses(box), "result and controls fit at this scale"):
		return false
	print("VICTORY_RESULT ", JSON.stringify({"scene": label, "commit_ms": _commit_ms, "control_ms": _ready_ms,
		"xp": receipt.xpRows, "loot": receipt.loot, "camera": view, "bounds": str(box), "frame_count": _frames}))
	return true


func _finishing_command(hud: Node, actor: Dictionary, target_id: String) -> Dictionary:
	for roll in range(1, 25):
		hud._state.rngSeed = roll
		for action: String in actor.actions:
			if action == "defend":
				continue
			var preview := Grid.approach_command_preview(hud.state_snapshot(), action, target_id)
			if int(preview.get("damage", {}).get(target_id, 0)) > 0:
				return preview
	return {}


func _focal_span(camera: Camera3D, focus: Vector3) -> float:
	var mark := focus + camera.global_basis.y.normalized() * 0.25 * _host.cell_size
	return camera.unproject_position(focus).distance_to(camera.unproject_position(mark))


func _on_commit(_victory: bool) -> void:
	_commit_ms = (Time.get_ticks_usec() - _started) / 1000.0
	var camera := root.get_camera_3d()
	_camera_blended = is_instance_valid(camera) and camera.name == &"BattleExitCamera"
	var party := current_scene.get("_party_followers").combat_world_actors() as Dictionary
	party[_player.controlled_hero_id] = _player
	for id in _positions:
		var actor := party[id] as Node3D
		_check(_flat(actor.global_position - _positions[id]).length() < 0.08, "preserved final XZ for " + id)
	_check(not _player.can_process(), "progress commits before control returns")
	_capture_frame(_phase + "-02-camera")


func _enter_dungeon(resume: bool) -> void:
	await _key_or_pad(KEY_ESCAPE)
	await _press_button(current_scene.find_child("JourneyMaps", true, false))
	var picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for i in picker.item_count:
		if picker.get_item_metadata(i) == MAP_ID:
			picker.get_popup().index_pressed.emit(i)
			break
	await _settle()
	if not resume:
		var seed := current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit
		if seed != null:
			seed.text = "4"
	await _press_button(current_scene.find_child("ExploreDungeonContinue" if resume else "ExploreDungeonStartSeed", true, false))
	for frame in 550:
		if current_scene is Dungeon and current_scene.get("_player") != null:
			return
		await process_frame


func _press_button(button: Button) -> void:
	if not _check(is_instance_valid(button) and button.is_visible_in_tree(), "visible action " + str(button)):
		return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	await _settle()


func _key_or_pad(code: Key, pad := JOY_BUTTON_INVALID) -> void:
	var event: InputEvent
	if pad != JOY_BUTTON_INVALID:
		event = InputEventJoypadButton.new()
		event.button_index = pad
	else:
		event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	await _settle()


func _settle(frames := 5) -> void:
	for frame in frames:
		await process_frame


func _capture_frame(label: String) -> void:
	if _output.is_empty():
		return
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(_output.path_join(label + ".png"))
	_check(error == OK, "native frame " + label)


func _record_frame() -> void:
	var now := Time.get_ticks_usec()
	if now < _record_at:
		return
	_record_at = now + 50000
	root.get_texture().get_image().save_jpg(_record.path_join("%05d.jpg" % _frames), 0.9)
	_frames += 1
