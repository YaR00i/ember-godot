extends "res://tools/test_airy_journey.gd"
## Native exploration → Compass → exploration test using isolated progress.

const HudTrial := preload("res://scripts/prototypes/ember_combat_hud_trial.gd")
const WorldItem := preload("res://scripts/ember_world_item_3d.gd")
var _hud: Control
var _read_profile := false
var _store_profile := false


func _run() -> void:
	if not _isolation.progress_isolated or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	root.size = Vector2i(1920, 1080) if "--1080" in args else Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_factor = 1.25 if "--125" in args else 1.0
	_state = root.get_node("EmberExploreProgress")
	_state.persistence_enabled = true
	_state.ui_preferences_path = _state.storage_root.get_base_dir().path_join("preferences.cfg")
	for arg in args:
		if arg.begins_with("--frames="):
			_output = arg.trim_prefix("--frames=")
		elif arg.begins_with("--prefs="):
			_state.ui_preferences_path = arg.trim_prefix("--prefs=")
	_read_profile = "--read-profile" in args
	_store_profile = "--store-profile" in args
	create_timer(160.0, true).timeout.connect(func(): printerr("FAIL Exploration HUD timeout"); quit(2))
	_state.set_active_hero_ids(HEROES, false)
	if change_scene_to_file(ISLAND) != OK:
		quit(2)
		return
	await scene_changed
	await _settle(16)
	_state.set_exploration_leader(KAI)
	_hud = _control("ExploreStorybookHUD")
	_menu = _control("AiryJourney")
	if not _check(_hud != null and _menu != null, "normal island creates both HUD and Airy Journey"):
		_finish()
		return
	_report = {"resolution": str(root.size), "scale": root.content_scale_factor,
		"renderer": RenderingServer.get_current_rendering_method()}
	if _read_profile:
		await _profile_probe()
	else:
		await _check_exploration()
		if "--field-probe" not in args:
			await _check_navigation()
			await _check_save_and_battle()
			if _store_profile:
				await _choose_profile()
	_finish()


func _check_exploration() -> void:
	for count in [1, 2, 3, 4]:
		_state.set_active_hero_ids(HEROES.slice(0, count), false)
		await _settle()
		var number := 0
		for card in _hud._cards:
			number += int(card.panel.visible)
		_check(number == count, "real roster with %d hero(es)" % count)
	var party := _control("ExplorationParty")
	var commands := _control("ExplorationCommands")
	_fit([party, commands, _control("ExplorationAdventure")])
	_check(not party.get_global_rect().intersects(commands.get_global_rect()), "four cards and commands fit without overlap")
	var camera_layer: CanvasLayer = current_scene._player.camera_rig.camera_test_overlay()
	_check(not current_scene._hud.visible and (camera_layer == null or not camera_layer.visible)
		and not current_scene._player._status_label.visible, "technical world and camera labels are hidden")
	await _capture("01-island-party")
	var card_id: String = _hud._cards[1].id
	var card_position: Vector2 = _hud._cards[1].panel.global_position
	await _key(KEY_TAB)
	_check(_state.exploration_leader_id != KAI and _hud._cards[1].id == card_id
		and _hud._cards[1].panel.global_position == card_position, "Tab changes leader without moving cards")
	_state.set_exploration_leader(KAI)
	_state.apply_combat_result({"units": {MIRA: {"hp": 11, "mp": 13}}}, false)
	await _settle()
	_check(_hud._cards[1].hp.value.text.contains("11/") and _hud._cards[1].mp.value.text.contains("13/"),
		"party HUD reads actual HP and MP")
	_state.set_flags_batch({"story_tea_status": "active", "story_tea_meet": true}, false)
	await _settle()
	_check(_hud._adventure_title.visible and not _hud._objective.text.is_empty(), "quest and current objective come from the tracker")
	await _capture("02-quest-resources")
	var player := current_scene._player as EmberPlayer
	var chest := EmberRegion.new()
	chest.region_id = "exploration_hud_fixture_chest"
	chest.map_id = EmberMapTransition.DEFAULT_MAP_ID
	chest.kind = "chest"
	chest.loot_ids = ["field_dressing", "herb"]
	current_scene.add_child(chest)
	chest.global_position = player.global_position + player.interaction_forward() * (player.tile_size * 0.45)
	await _settle(12)
	var context := _control("ExplorationInteract") as Button
	_check(context.visible and context.text.contains("сундук") and not current_scene._interaction_focus._badge.visible,
		"nearest chest presents one actionable prompt")
	await _capture("03-context")
	await _click(context)
	for i in 12:
		await physics_frame
	_check(int(_state.inventory.get("field_dressing", 0)) == 1, "mouse prompt uses the original chest transaction")
	_check(_hud._toast.text == "Получено" or _hud._queued_loot.has("field_dressing"),
		"real chest reward enters reusable notices")
	for step in 6:
		if _hud._toast_panel.visible and _hud._toast.text.contains("Получено"):
			break
		await _hold(0.7)
	_check(_hud._loot_rows.get_child_count() == 2 and _hud._loot_rows.get_child(0).get_child_count() == 3,
		"chest shows two separate rows with icon, label and count")
	await _capture("04-loot")
	chest.queue_free()
	await process_frame
	var apple := WorldItem.new()
	apple.pickup_id = "exploration_hud_fixture_apple"
	apple.item_id = "apple"
	apple.map_id = EmberMapTransition.DEFAULT_MAP_ID
	apple.visual_size = player.tile_size
	apple.position = current_scene.to_local(player.global_position + player.interaction_forward() * (player.tile_size * 0.34) - Vector3.UP * player.tile_size * 0.27)
	current_scene.add_child(apple)
	apple.register_authored_item()
	apple.restore_progress()
	for tick in 60:
		if context.visible and context.text.contains("Яблоко"):
			break
		await physics_frame
	var before := int(_state.inventory.get("apple", 0))
	if _check(context.visible and context.text.contains("Подобрать") and context.text.contains("Яблоко"), "native world pickup exposes the actual item"):
		await _click(context)
	else:
		var probe := apple.get_node_or_null("Pickup")
		print("PICKUP DETAIL ", apple.global_position, " player=", player.global_position,
			" group=", probe != null and probe.is_in_group("ember_interact"),
			" nearest=", player._nearest(), " prompt=", player.exploration_prompt(),
			" item=", _state.world_items.get(apple.pickup_id))
	for i in 12:
		await physics_frame
	_check(int(_state.inventory.get("apple", 0)) == before + 1, "pickup transfers the item using the world-item owner")
	var coins := int(_state.inventory.get("coin", 0))
	if _check(_state.exchange_items({"apple": 1}, {"coin": 3}, false).ok, "native exchange commits"):
		_check(int(_state.inventory.get("coin", 0)) == coins + 3 and _hud._queued_loot.has("coin"),
			"currency receipt comes from the actual transaction")


func _check_navigation() -> void:
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyGo_settings"))
	await _key(KEY_BACKSPACE)
	_check(_menu.current_page == &"system" and root.gui_get_focus_owner() == _control("JourneyGo_settings"),
		"Back restores pause and its previous focus")
	await _click(_control("JourneyGo_settings"))
	await _key(KEY_ESCAPE)
	_check(not _menu.is_open() and not paused, "Esc closes the entire nested menu")
	await _joy(JOY_BUTTON_START)
	await _click(_control("JourneyGo_help"))
	await _joy(JOY_BUTTON_B)
	_check(_menu.current_page == &"system", "pad B backs out of the nested page")
	await _joy(JOY_BUTTON_START)
	_check(not paused, "pad Menu closes the entire menu")
	await _joy(JOY_BUTTON_BACK)
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	_check(_menu.current_page == &"hero", "pad RB changes adventure tab")
	await _joy(JOY_BUTTON_BACK)
	_check(not paused, "pad View closes the adventure menu")
	await _joy(JOY_BUTTON_X)
	_check(_menu.is_open() and _menu.current_page == &"bag", "pad X opens the bag")
	await _key(KEY_ESCAPE)
	await _key(KEY_Q)
	_check(_menu.current_page == &"journal" and _menu.journal.is_open(), "Q opens the quest journal")
	await _key(KEY_ESCAPE)
	await _key(KEY_I)
	_check(_menu.is_open() and _menu.current_page == &"bag", "I opens the bag")
	await _key(KEY_ESCAPE)
	await _key(KEY_U)
	await _key(KEY_U)
	_check(not paused, "U toggles the adventure menu")


func _check_save_and_battle() -> void:
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyGo_save"))
	await _click(_control("JourneySlot_0"))
	var story_path := _state.save_path(0)
	var story := FileAccess.get_file_as_bytes(story_path)
	await _click(_control("JourneySlot_0"))
	_check(_menu._dialog.visible, "occupied slot asks confirmation")
	await _key(KEY_ESCAPE)
	_check(_menu.is_open() and not _menu._dialog.visible and FileAccess.get_file_as_bytes(story_path) == story,
		"first Esc cancels the top confirmation and preserves the slot")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyGo_load"))
	await _click(_control("JourneySlot_0"))
	await _wait_for_menu()
	_check(current_scene.scene_file_path == ISLAND and not paused, "story slot loads through visible menu")
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyMaps"))
	await _choose_dungeon()
	(_control("ExploreDungeonSeed") as LineEdit).text = "4"
	await _click(_control("ExploreDungeonStartSeed"))
	await _wait_for_menu()
	if not _check(current_scene.get("run_seed") == 4, "normal Maps entry starts seed 4"):
		return
	var dungeon := current_scene
	var world_hud := _control("ExploreStorybookHUD")
	_check(not dungeon._run_plate.visible and world_hud._location_detail.text.contains("0/3"),
		"dungeon consolidates status in the Exploration HUD")
	await _capture("05-dungeon")
	for stage in [1, 2]:
		var index: int = dungeon._fight_slots.find(stage)
		var host: Node = dungeon.hosts[index]
		if not await _enter_live_encounter(dungeon, host, stage):
			return
		var battle_hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
		_check(battle_hud._hud_trial == HudTrial.DEFAULT and not world_hud.is_visible_in_tree(),
			"encounter %d uses refined Compass and hides exploration HUD" % stage)
		await _capture("06-compass-%d" % stage)
		if battle_hud.deployment_snapshot().active:
			battle_hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
		for unit: Dictionary in battle_hud._state.units.values():
			if unit.team == "enemy":
				unit.hp = 0
		battle_hud._state.units.mira.hp = maxi(1, int(battle_hud._state.units.mira.hp) - 2)
		battle_hud._state.units.mira.mp = maxi(0, int(battle_hud._state.units.mira.mp) - 1)
		battle_hud._refresh()
		var result := _control("CombatResultContinue") as Button
		if not _check(result != null and not result.is_visible_in_tree(), "ordinary field victory needs no confirmation"):
			return
		for i in 300:
			if host.battle == null and dungeon._player.can_process() and world_hud.is_visible_in_tree():
				break
			await physics_frame
		_check(host.battle == null and world_hud.is_visible_in_tree() and not _state.combat_party_locked,
			"victory %d restores exploration HUD and world control" % stage)
		_check(not world_hud._toast_panel.visible or not world_hud._toast.text.begins_with("Прибытие"),
			"previous arrival notice does not return after combat")
		await _capture("07-resumed-%d" % stage)
	await _check_resumed_movement(dungeon._player)
	_check(FileAccess.get_file_as_bytes(story_path) == story, "dungeon keeps manual story save identical")


func _enter_live_encounter(dungeon: Node, host: Node, stage: int) -> bool:
	var player := dungeon._player as EmberPlayer
	var enemy := host.get_node("Member0") as EmberFieldEnemy
	var point := enemy.global_position + Vector3.LEFT * 0.75
	var eye := Vector3.UP * 0.55
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		point = enemy.global_position + direction * 0.75
		var ray := PhysicsRayQueryParameters3D.create(enemy.global_position + eye, point + eye, 1)
		if enemy.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			break
	player.global_position = Vector3(point.x, 0.12, point.z)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	dungeon._party_followers.reset_to_leader()
	var transition_captured := false
	for i in 470:
		if host.battle != null and host.presentation_complete:
			return true
		if host.battle != null and not transition_captured and not _output.is_empty():
			transition_captured = true
			await RenderingServer.frame_post_draw
			var path := _output.path_join("05-entry-%d.png" % stage)
			_check(root.get_texture().get_image().save_png(path) == OK, "native frame during field-to-combat transition")
		await physics_frame
	return _check(false, "live field contact created combat")


func _check_resumed_movement(player: EmberPlayer) -> void:
	var before := player.global_position
	for action in [&"move_south", &"move_east"]:
		Input.action_press(action)
		for i in 12:
			await physics_frame
		Input.action_release(action)
		if Vector2(player.global_position.x - before.x, player.global_position.z - before.z).length() > 0.03:
			_check(true, "exploration input moves the player after the second victory")
			return
	_check(false, "exploration input moves the player after the second victory")


func _choose_profile() -> void:
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyGo_settings"))
	var picker := _control("JourneyCombatHud") as OptionButton
	var index := picker.get_item_index(HudTrial.Layout.FAITHFUL)
	picker.select(index)
	picker.item_selected.emit(index)
	var scale := _control("JourneyUiScale") as OptionButton
	scale.select(1)
	scale.item_selected.emit(1)
	_check(HudTrial.selected(_state) == HudTrial.Layout.FAITHFUL, "settings apply a saved Compass preference")


func _profile_probe() -> void:
	_check(HudTrial.selected(_state) == HudTrial.Layout.FAITHFUL, "a fresh game process reads the saved HUD choice")
	_check(is_equal_approx(root.content_scale_factor, 1.25), "a fresh game process reads the saved UI scale")
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyGo_settings"))
	var picker := _control("JourneyCombatHud") as OptionButton
	_check(picker.get_selected_id() == HudTrial.Layout.FAITHFUL, "fresh settings show the saved Compass choice")
	await _capture("08-saved-preference")


func _finish() -> void:
	print("EXPLORATION HUD ", "FAIL" if _failure else "PASS", " ", JSON.stringify(_report))
	quit(1 if _failure else 0)
