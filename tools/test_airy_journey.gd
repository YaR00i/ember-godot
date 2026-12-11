extends SceneTree
## Native gameplay entry, scene navigation and screenshots with isolated saves.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const KAI := "protagonist"
const MIRA := "mira"
const STAFF := "lamplighter_staff"
const HEROES := [KAI, MIRA, "orik", "sena"]

var _isolation: Dictionary
var _state: EmberExploreState
var _menu: Control
var _report := {}
var _output := ""
var _failure := false
var _frozen_frame_ms := 0.0
var _sample_at := 0
var _video := ""
var _video_frame := 0
var _video_at := 0


func _init() -> void:
	_isolation = Fixture.prepare(self, "user://ember-tests/airy-journey-%d" % OS.get_process_id())
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _isolation.progress_isolated or _isolation.error != OK or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var size := Vector2i(1280, 720) if "--720" in args else (Vector2i(1920, 1080) if "--1080" in args else Vector2i(2560, 1440))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	root.size = size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_factor = 1.25 if "--125" in args else 1.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in args:
		if arg.begins_with("--frames="):
			_output = arg.trim_prefix("--frames=")
		if arg.begins_with("--record="):
			_video = arg.trim_prefix("--record=")
	_report = {"resolution": str(root.size), "scale": root.content_scale_factor,
		"renderer": RenderingServer.get_current_rendering_method(), "video": RenderingServer.get_video_adapter_name()}
	var timeout := create_timer(160.0, true)
	timeout.timeout.connect(func() -> void:
		printerr("FAIL Airy Journey timeout")
		quit(2))
	_state = root.get_node("EmberExploreProgress")
	_state.persistence_enabled = true
	_state.set_active_hero_ids(HEROES, false)
	_state.set_exploration_leader(KAI)
	_state.grant_item(STAFF, 1, false)
	_state.grant_item("herb", 2, false)
	_state.grant_item("river_guard_sword", 1, false)
	if change_scene_to_file(ISLAND) != OK:
		quit(2)
		return
	await scene_changed
	await _settle(16)
	_state.set_exploration_leader(KAI)
	await _settle()
	if _video.is_empty():
		await _frame_sample("island")
	if "--legacy-menu" in args:
		await _legacy_probe()
		return
	_menu = _control("AiryJourney")
	if not _check(_menu != null, "normal island creates Airy Journey"):
		_finish()
		return
	if not _video.is_empty():
		await _record_walkthrough()
		return
	var memory_before := _memory()
	await _key(KEY_U, "first_open")
	if not _check(paused and _menu.current_page == &"party", "U opens the party and pauses the world"):
		_finish()
		return
	_check(root.disable_3d, "opaque Airy Journey suspends world drawing")
	_check(_menu._cards.size() == 4, "four live heroes")
	_fit([_menu._party_row, _menu._tab_row, _menu._back_button])
	await _capture("01-party")
	await _frame_sample("menu")
	for count in [1, 2, 3, 4]:
		_state.set_active_hero_ids(HEROES.slice(0, count), false)
		await _settle()
		_check(_menu._cards.size() == count, "active party size %d" % count)
	var original_focus := root.gui_get_focus_owner()
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() != original_focus and _menu._party_row.is_ancestor_of(root.gui_get_focus_owner()),
		"pad D-pad moves within the party")
	await _joy(JOY_BUTTON_A)
	_check(_menu.current_page == &"hero", "pad A opens the focused hero")
	await _joy(JOY_BUTTON_B)
	await _click(_control("JourneyInspect_mira"), "hero")
	_check(_menu.hero_id == MIRA and _state.exploration_leader_id == KAI and _menu.current_page == &"hero", "click opens Mira while Kai remains leader")
	await _capture("02-hero")
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	_check(_menu.current_page == &"hero" and _menu.hero_id == "orik", "RB switches heroes before top-level tabs")
	await _key(KEY_A)
	_check(_menu.current_page == &"hero" and _menu.hero_id == MIRA, "A switches back inside the personal page")
	await _click(_control("JourneyTab_equipment"))
	await _capture("04a-equipment-before")
	await _click(_control("JourneySlot_weapon"))
	_check(_menu._equipment_list.is_visible_in_tree() and _menu._compatible_buttons.has(STAFF)
		and not _menu._compatible_buttons.has("river_guard_sword"), "weapon slot only lists compatible gear for Mira")
	await _click(_menu._compatible_buttons[STAFF])
	var before_armory := _state.capture_save()
	var swap_started := Time.get_ticks_usec()
	await _joy(JOY_BUTTON_LEFT_SHOULDER)
	_report["gear_switch_hero_ms"] = (Time.get_ticks_usec() - swap_started) / 1000.0
	_check(_menu.hero_id == KAI and _menu.slot_id == "weapon" and _menu._equipment_list.is_visible_in_tree()
		and _menu._compatible_buttons.has("river_guard_sword"), "LB keeps the open weapon slot on Kai")
	await _capture("04b-kai-in-weapon-list")
	await _key(KEY_D)
	_check(_menu.hero_id == MIRA and _menu._equipment_list.is_visible_in_tree()
		and _state.exploration_leader_id == KAI and _state.capture_save().party == before_armory.party,
		"D restores Mira's weapon comparison without changing gameplay data")
	await _capture("04c-mira-in-weapon-list")
	await _joy(JOY_BUTTON_B)
	_check(not _menu._equipment_list.is_visible_in_tree() and root.gui_get_focus_owner() == _control("JourneySlot_weapon"),
		"B closes candidates and restores the slot focus")
	await _click(_control("JourneyTab_bag"))
	await _click_item(STAFF)
	await _capture("03-inventory")
	await _click(_menu._bag_action, "equipment_preview")
	_check(_menu.candidate_id == STAFF and not _menu._equip_button.disabled, "staff preview is valid on Mira")
	_check(_menu._comparison.text.contains("→"), "preview renders a calculated change")
	var comparison := str(_menu._comparison.text)
	for draw in 3:
		_menu._refresh_page()
	_check(_menu._comparison.text == comparison, "refresh keeps one copy of the item's description")
	_fit([_menu._comparison, _menu._equip_button, _menu._remove_button, _menu._equipment_list, _menu._tab_row])
	await _capture("04-equipment")
	await _key(KEY_BACKSPACE)
	await _key(KEY_BACKSPACE)
	_check(_menu.current_page == &"bag" and _menu.item_id == STAFF and _state.inventory.get(STAFF, 0) == 1, "cancel restores the item and makes no equipment change")
	await _click(_menu._bag_action)
	await _click(_menu._equip_button, "equip")
	_check(_state.party_member_view(MIRA).equipment.weapon == STAFF and _state.inventory.get(STAFF, 0) == 0, "equip transaction updates the bag and Mira")
	await _click(_menu._remove_button)
	_check(_state.party_member_view(MIRA).equipment.weapon == null and _state.inventory.get(STAFF, 0) == 1, "take off returns the same staff")
	await _key(KEY_BACKSPACE)
	await _click_item("river_guard_sword")
	await _click(_menu._bag_action)
	_check(_menu._equip_button.disabled and _menu._comparison.text.contains("не подходит"), "incompatible sword shows the reason for Mira")
	await _key(KEY_BACKSPACE)
	await _key(KEY_BACKSPACE)
	_state.apply_damage_to_member(MIRA, 6)
	var hp := int(_state.party_member_view(MIRA).hp)
	await _click_item("herb")
	await _click(_menu._bag_action)
	var popup := _menu._recipient as PopupMenu
	_check(popup.visible and popup.item_count == 4, "use opens the native recipient popup")
	await _capture("05-recipient")
	# Embedded windows in the no-focus test can miss OS events. The mouse opens
	# the live popup, then its native selection signal exercises the same command.
	popup.hide()
	popup.id_pressed.emit(1)
	await _settle()
	_check(int(_state.party_member_view(MIRA).hp) > hp and _state.inventory.get("herb", 0) == 1, "selected recipient is healed and one herb is consumed")
	await _test_bag_filters()
	await _test_equipment_transfer_and_lessons()
	await _key(KEY_Q)
	_check(_menu.current_page == &"journal" and _menu.journal.is_open(), "Q mounts the real journal")
	_check(_journal_text_readable(), "selected quest and objective text reach 4.5:1 on paper")
	await _capture("06-journal")
	await _key(KEY_BACKSPACE)
	_check(_menu.current_page == &"bag" and not _menu.journal.is_open(), "Back pops the journal and restores the bag")
	await _key(KEY_ESCAPE)
	_check(not paused and not _menu.is_open() and not root.disable_3d, "Esc closes the full nested menu and resumes world drawing")
	await _settle()
	await _key(KEY_ESCAPE, "reopen")
	_check(_menu.current_page == &"system" and paused, "Esc opens integrated pause")
	_check_build_label("JourneyBuildVersion")
	await _capture("07-pause")
	for id in ["settings", "controls", "help"]:
		await _click(_control("JourneyGo_" + id))
		_check(_menu.current_page == StringName(id), "pause links to " + id)
		if id == "settings":
			_check_battle_camera_picker()
		await _capture("08-" + id)
		await _key(KEY_BACKSPACE)
	await _click(_control("JourneyGo_save"))
	await _click(_control("JourneySlot_0"))
	_check(_state.slot_metadata(0).exists, "manual save is written from the native slot row")
	var story_path := _state.save_path(0)
	var story := FileAccess.get_file_as_bytes(story_path)
	await _capture("09-save")
	await _click(_control("JourneySlot_0"))
	_check(_menu._dialog.visible, "overwrite requires confirmation")
	await _key(KEY_ESCAPE)
	_check(not _menu._dialog.visible and _menu.current_page == &"save" and FileAccess.get_file_as_bytes(story_path) == story,
		"Esc cancels overwrite before closing the menu")
	await _key(KEY_BACKSPACE)
	await _click(_control("JourneyGo_load"))
	await _capture("10-load")
	if "--route" in args:
		await _click(_control("JourneySlot_0"))
		await _wait_for_menu()
		_check(_state.slot_metadata(0).exists and not paused, "manual slot successfully reloads the story island")
		await _route(story_path, story)
	else:
		await _key(KEY_BACKSPACE)
		await _click(_control("JourneyMaps"))
		_check(_menu.current_page == &"tools", "pause opens developer maps")
		await _choose_dungeon()
		await _capture("11-maps")
		await _joy(JOY_BUTTON_B)
		_check(_menu.current_page == &"system" and root.gui_get_focus_owner() == _control("JourneyMaps"), "pad B restores pause and the Maps focus")
		await _key(KEY_ESCAPE, "resume")
		_check(not paused and _state.exploration_leader_id == KAI, "Escape resumes the same world leader")
	if is_instance_valid(_menu) and is_instance_valid(current_scene) and not _state.combat_party_locked:
		_report["memory_warm"] = _memory()
		for i in 12:
			_menu.open_page(&"party")
			await process_frame
			_menu.close()
			await process_frame
		await _settle(8)
	_report["memory_before"] = memory_before
	_report["memory_after"] = _memory()
	_finish()


func _test_bag_filters() -> void:
	var saved := _state.inventory.duplicate(true)
	_state.inventory.clear()
	_menu._refresh_page()
	_check(_menu._bag_buttons.keys().all(func(id: String) -> bool: return _menu._bag_items[id].count == 0),
		"empty bag still shows only items carried by heroes")
	for id in _state.menu_item_catalog():
		_state.inventory[id] = 1 + str(id).length() % 3
	_menu._refresh_page()
	await _settle()
	_check(_menu._bag_buttons.size() >= 20, "large bag populates from actual item definitions")
	await _capture("03b-large-bag")
	var start := Time.get_ticks_usec()
	var bar: VScrollBar = _menu._bag_scroll.get_v_scroll_bar()
	for offset in [100, 400, 900, 0]:
		bar.value = offset
		await process_frame
	_report["scroll_four_frames_ms"] = (Time.get_ticks_usec() - start) / 1000.0
	for index in _menu._category_tabs.size():
		_menu._select_category(index)
		var matches := true
		for id: String in _menu._bag_buttons:
			var row: Dictionary = _menu._bag_items[id]
			matches = matches and (index == 0 or _menu._category_of(row) == index)
		_check(matches, "category %d contains only matching items" % index)
	_menu._select_category(0)
	for index in _menu._sort.item_count:
		_menu._sort.select(index)
		_menu._sort.item_selected.emit(index)
		_check(_menu._bag_buttons.size() > 20, "sort %d preserves inventory" % index)
	_state.inventory.assign(saved)
	_menu._refresh_page()


func _route(story_path: String, story: PackedByteArray) -> void:
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyMaps"))
	await _choose_dungeon()
	await _capture("11-maps")
	(_control("ExploreDungeonSeed") as LineEdit).text = "4"
	await _click(_control("ExploreDungeonStartSeed"))
	await _wait_for_menu()
	_check(current_scene.get("run_seed") == 4 and EmberMapTransition.has_dungeon_return(self), "Esc → Maps starts seed 4")
	await _key(KEY_I)
	_check(paused and _menu.current_page == &"bag", "the dungeon shares the bag")
	await _capture("12-dungeon-bag")
	await _key(KEY_ESCAPE)
	await _key(KEY_F8)
	_check(_menu.current_page == &"tools", "seed tools are accessible in the dungeon")
	if current_scene.has_method("_set_test_hud_variant"):
		_check(_control("DungeonTestHud") != null, "available HUD variants are shown")
	await _capture("13-dungeon-tools")
	var save_run := _control("ExploreDungeonSave")
	await _click(save_run)
	_check(_state.read_dungeon_run().present, "checkpoint is written by the run owner")
	var leave := _control("ExploreReturnFromDungeon")
	await _click(leave)
	var confirm := current_scene.find_child("ExploreDungeonLeaveConfirmation", true, false) as ConfirmationDialog
	if confirm != null and confirm.visible:
		confirm.hide()
		confirm.confirmed.emit()
	await _wait_for_menu()
	_check(current_scene.scene_file_path == ISLAND and FileAccess.get_file_as_bytes(story_path) == story, "return leaves the manual story save untouched")
	await _key(KEY_ESCAPE)
	await _click(_control("JourneyMaps"))
	await _choose_dungeon()
	await _click(_control("ExploreDungeonContinue"))
	await _wait_for_menu()
	_check(current_scene.get("run_seed") == 4 and not paused, "saved seed-4 run continues through Maps")
	await _enter_battle()


func _enter_battle() -> void:
	var host: Node = current_scene.hosts[current_scene._fight_slots.find(1)]
	var player := current_scene.get_node("Player") as EmberPlayer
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
	current_scene._party_followers.reset_to_leader()
	for i in 420:
		if host.battle != null and host.presentation_complete:
			break
		await physics_frame
	if _check(host.battle != null and host.presentation_complete, "the native encounter launches combat"):
		if current_scene.has_method("_set_test_hud_variant"):
			_check(host.battle.find_child("CombatHudTrialPicker", true, false) != null, "shared combat still exposes Compass and HUD choices")
		var before := bool(paused)
		await _key(KEY_I)
		_check(_state.combat_party_locked and not _menu.is_open() and paused == before, "combat rejects exploration inventory")
		await _capture("14-combat")


func _choose_dungeon() -> void:
	var picker := _control("ExploreTestLocations") as OptionButton
	await _click(picker)
	for i in picker.item_count:
		if picker.get_item_metadata(i) == EmberMapTransition.DUNGEON_MAP_ID:
			picker.get_popup().hide()
			picker.get_popup().index_pressed.emit(i)
			break
	await _settle(4)


func _check_battle_camera_picker() -> void:
	var picker := _control("JourneyBattleCamera") as OptionButton
	var preference := OrbitCamera.TACTICAL_VIEW_PREFERENCE
	if picker == null or picker.item_count != OrbitCamera.TACTICAL_VIEW_NAMES.size():
		_check(false, "battle camera selector has all three modes")
		return
	var previous: int = _state.ui_preference(preference, 0)
	picker.select(OrbitCamera.TacticalView.HIGH_PERSPECTIVE)
	picker.item_selected.emit(picker.selected)
	_check(_state.ui_preference(preference, 0) == OrbitCamera.TacticalView.HIGH_PERSPECTIVE,
		"selecting perspective saves the camera for the next battle")
	picker.select(previous)
	picker.item_selected.emit(previous)


func _check_build_label(node_name: String) -> void:
	var label := _control(node_name) as Label
	var available := FileAccess.file_exists("res://.git") or DirAccess.dir_exists_absolute("res://.git")
	_check(label != null and label.is_visible_in_tree() and label.text == _state.build_description,
		"pause identifies the snapshot captured at launch")
	if available:
		_check(_state.build_description.split(" · ").size() == 3, "Git checkout reports branch, SHA and local changes")


func _legacy_probe() -> void:
	await _key(KEY_ESCAPE, "legacy_open")
	var pause := _control("ExplorePauseUI") as EmberExplorePauseMenu
	_check(pause.is_open() and _control("AiryJourney") == null, "legacy launch retains the previous pause")
	_check_build_label("ExploreBuildVersion")
	await _capture("00-legacy-pause")
	await _frame_sample("legacy_pause")
	await _key(KEY_ESCAPE, "legacy_return")
	var started := Time.get_ticks_usec()
	Input.action_press("inventory")
	await physics_frame
	await process_frame
	Input.action_release("inventory")
	await RenderingServer.frame_post_draw
	_report["legacy_bag"] = {"first_draw_ms": (Time.get_ticks_usec() - started) / 1000.0}
	_check((_control("InventoryUI") as EmberInventoryUi).is_open(), "legacy launch retains the old inventory")
	await _capture("00-legacy-bag")
	_finish()


func _wait_for_menu() -> void:
	var prior := _menu
	for i in 920:
		await process_frame
		if is_instance_valid(current_scene):
			var next := _control("AiryJourney")
			if next != null and next != prior:
				_menu = next
				await _settle(12)
				return
	_check(false, "scene transition reaches a fresh menu")


func _control(id: String) -> Control:
	if not is_instance_valid(current_scene):
		return null
	var controls := current_scene.find_children(id, "Control", true, false)
	for control in controls:
		if control.is_visible_in_tree():
			return control
	return controls[0] if not controls.is_empty() else null


func _fit(controls: Array) -> void:
	for control: Control in controls:
		_check(root.get_visible_rect().grow(1.0).encloses(control.get_global_rect()), "in bounds " + str(control.name))


func _click_item(id: String) -> void:
	if not _check(_menu._bag_buttons.has(id), "item is available: " + id):
		return
	await _click(_menu._bag_buttons[id])
	_check(_menu.item_id == id, "mouse selects " + id)


func _click(control: Control, tag := "") -> void:
	if not _check(control != null and control.is_visible_in_tree(), "control is visible: " + str(control)):
		return
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(control)
			await process_frame
		parent = parent.get_parent()
	await _click_at(control.get_global_rect().get_center(), tag)


func _click_at(at: Vector2, tag := "") -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	await _press(event, tag)


func _key(code: Key, tag := "") -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	await _press(event, tag)


func _joy(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	await _press(event)


func _press(event: InputEvent, tag := "") -> void:
	event.pressed = true
	var started := Time.get_ticks_usec()
	root.push_input(event, true)
	var sync_ms := (Time.get_ticks_usec() - started) / 1000.0
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	if not tag.is_empty():
		await RenderingServer.frame_post_draw
		_report[tag] = {"sync_ms": sync_ms, "first_draw_ms": (Time.get_ticks_usec() - started) / 1000.0}
	await _settle()


func _memory() -> Dictionary:
	return {"static_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"video_mib": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT)}


func _frame_sample(tag: String) -> void:
	_sample_at = Time.get_ticks_usec()
	_frozen_frame_ms = 0.0
	var start := _sample_at
	for i in 120:
		await process_frame
		var now := Time.get_ticks_usec()
		_frozen_frame_ms = maxf(_frozen_frame_ms, (now - _sample_at) / 1000.0)
		_sample_at = now
	_report[tag] = {"fps_120_frames": 120000000.0 / float(Time.get_ticks_usec() - start), "max_gap_ms": _frozen_frame_ms}


func _test_equipment_transfer_and_lessons() -> void:
	for id in ["sentry_seal", "time_defender_charm", "scout_laces", "cold_current_manual", "frost_line_manual",
			"overflow_ward_manual", "second_wave_manual"]:
		_state.grant_item(id, 1, false)
	_check(_state.equip_item_for_member(KAI, "sentry_seal", "accessory2").ok, "test accessory is equipped on Kai")
	_check(_state.equip_item_for_member("orik", "time_defender_charm", "accessory1").ok, "test artifact is equipped on Orik")
	_menu._refresh_page()
	await _click(_control("JourneyCategory_6"))
	await _click_item("sentry_seal")
	_check("Экипировано" in _menu._bag_detail.text and _menu._bag_items.sentry_seal.count == 0, "inventory shows the equipped owner with zero free copies")
	await _click(_control("JourneyTab_equipment"))
	_menu._select_hero("orik")
	await _click(_control("JourneySlot_accessory1"))
	var source := "sentry_seal/protagonist/accessory2"
	_check(_menu._compatible_buttons.has(source), "equipped items offer an explicit holder")
	if not _menu._compatible_buttons.has(source):
		return
	var before := _state.capture_save()
	var stamp := Time.get_ticks_usec()
	await _click(_menu._compatible_buttons[source], "accessory_compare")
	_report["equipment_comparison_visible_ms"] = (Time.get_ticks_usec() - stamp) / 1000.0
	_check("Потеряешь" in _menu._comparison.text and "Получишь" in _menu._comparison.text
		and _state.capture_save().party == before.party, "both effects preview without changing either owner")
	await _capture("04d-sigil-comparison")
	await _click(_menu._equip_button)
	_check(_menu._dialog.visible and _state.capture_save().party == before.party, "transfer asks before moving either accessory")
	_menu._dialog.hide()
	_menu._run_confirmation()
	await _settle()
	_check(_state.party_member_view(KAI).equipment.accessory2 == null and _state.party_member_view("orik").equipment.accessory1 == "sentry_seal"
		and _state.inventory.get("time_defender_charm", 0) == 1, "transfer updates both owners and returns the displaced item in one command")
	await _click(_control("JourneySlot_shoes"))
	var forecast: Dictionary = _menu._equipment_preview()
	_check(forecast.ok and forecast.after.moveRange != _state.party_member_view("orik").moveRange, "boots preview actual MOV")
	await _click(_control("JourneyTab_bag"))
	await _click(_control("JourneyCategory_2"))
	for id in ["cold_current_manual", "frost_line_manual", "overflow_ward_manual", "second_wave_manual"]:
		_check(_menu._bag_buttons.has(id), "training category includes " + id)
	await _click_item("overflow_ward_manual")
	_check(_menu._bag_action.text == "Изучить" and "Мастерство" in _menu._bag_detail.text, "lesson shows the real passive and learning action")
	await _capture("05b-lessons")
	var bag_before := int(_state.inventory.get("overflow_ward_manual", 0))
	await _click(_menu._bag_action)
	var lesson_menu := _menu._recipient as PopupMenu
	var student := -1
	for index in lesson_menu.item_count:
		if not lesson_menu.is_item_disabled(index):
			student = index
			break
	if _check(lesson_menu.visible and student >= 0, "the lesson offers a compatible recipient"):
		var recipient: String = lesson_menu.get_item_metadata(student).hero
		lesson_menu.hide()
		lesson_menu.id_pressed.emit(student)
		await _settle()
		_check(_state.inventory.get("overflow_ward_manual", 0) == bag_before - 1
			and "overflow_ward" in _state.party_member_view(recipient).abilities.known_passive,
			"learning updates the canonical build and consumes exactly one manual")
	await _click(_control("JourneyTab_abilities"))
	await _capture("05c-techniques")
	await _click(_control("JourneyAbility_passive"))
	await _capture("05d-mastery")
	await _click(_control("JourneyTab_bag"))
	_menu._select_category(0)


func _journal_text_readable() -> bool:
	var checked := 0
	for panel in _menu.journal._journey_detail.get_children():
		if not panel is PanelContainer or not panel.visible:
			continue
		var surface_bg := panel.get_theme_stylebox(&"panel") as StyleBoxFlat
		var bg := Color.WHITE.lerp(surface_bg.bg_color, surface_bg.bg_color.a).srgb_to_linear().get_luminance()
		for node in panel.get_child(0).get_children():
			if node is Label and node.visible:
				var fg: float = (node.get_theme_color(&"font_color") * node.modulate).srgb_to_linear().get_luminance()
				if (maxf(fg, bg) + 0.05) / (minf(fg, bg) + 0.05) < 4.5:
					return false
				checked += 1
	return checked >= 3


func _settle(frames := 5) -> void:
	for i in frames:
		await process_frame


func _capture(name: String) -> void:
	if _output.is_empty():
		return
	await create_timer(0.17, true).timeout
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(frame.save_png(_output.path_join(name + ".png")) == OK, "native frame " + name)


func _record_walkthrough() -> void:
	_state.apply_damage_to_member(MIRA, 6)
	RenderingServer.frame_post_draw.connect(_video_tick)
	await _hold(0.8)
	await _key(KEY_U)
	await _hold(1.7)
	await _click(_control("JourneyInspect_mira"))
	await _hold(1.7)
	await _click(_control("JourneyTab_bag"))
	await _click_item("herb")
	await _hold(1.3)
	await _click(_menu._bag_action)
	await _hold(1.8)
	_menu._recipient.hide()
	_menu._recipient.id_pressed.emit(1)
	await _hold(1.2)
	await _click_item(STAFF)
	await _click(_menu._bag_action)
	await _hold(2.4)
	await _click(_menu._equip_button)
	await _hold(1.3)
	while _menu.is_open():
		await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _hold(1.4)
	await _click(_control("JourneyGo_save"))
	await _click(_control("JourneySlot_0"))
	await _hold(2.4)
	await _key(KEY_ESCAPE)
	Input.action_press("move_south")
	await _hold(1.3)
	Input.action_release("move_south")
	await _hold(0.5)
	RenderingServer.frame_post_draw.disconnect(_video_tick)
	_check(_state.slot_metadata(0).exists and _state.exploration_leader_id == KAI and not paused, "video completes save and returns to Kai")
	print("RECORDED ", _video_frame, " native frames")
	_finish()


func _hold(seconds: float) -> void:
	await create_timer(seconds, true).timeout


func _video_tick() -> void:
	var now := Time.get_ticks_usec()
	if now < _video_at:
		return
	_video_at = now + 50000
	var frame := root.get_texture().get_image()
	frame.save_jpg(_video.path_join("%05d.jpg" % _video_frame), 0.88)
	_video_frame += 1


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS ", message)
	else:
		printerr("FAIL ", message)
		_failure = true
	return condition


func _finish() -> void:
	print("AIRY JOURNEY ", "FAIL" if _failure else "PASS", " ", JSON.stringify(_report))
	quit(1 if _failure else 0)
