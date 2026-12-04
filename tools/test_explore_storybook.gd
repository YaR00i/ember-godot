extends SceneTree
## Native input and matched screenshots from the actual island. Use an isolated
## project profile. The temporary chest exercises the real EmberRegion route.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const STAFF := "lamplighter_staff"

var _isolation: Dictionary
var _output := ""
var _scale := "100"
var _failed := false
var _state: EmberExploreState
var _inventory: EmberInventoryUi
var _pause: EmberExplorePauseMenu
var _hud: Control
var _player: EmberPlayer


func _init() -> void:
	var profile := str(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""))
	if profile.is_empty() or not bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)):
		printerr("Storybook check requires an isolated, named project profile.")
		quit.call_deferred(2)
		return
	_isolation = Fixture.prepare(self, "user://ember-tests/explore-storybook-%d" % OS.get_process_id())
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or _isolation.error != OK or not _isolation.progress_isolated:
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	root.size = Vector2i(1280, 720) if "--compact" in OS.get_cmdline_user_args() else Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if "--hud-125" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
		_scale = "125"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--frames="):
			_output = argument.trim_prefix("--frames=")
	create_timer(180).timeout.connect(func() -> void:
		printerr("FAIL Storybook test timed out")
		quit(2))
	_state = root.get_node("EmberExploreProgress")
	_state.persistence_enabled = true
	_state.set_active_hero_ids(["protagonist", "mira", "orik", "sena"], false)
	_state.set_exploration_leader("protagonist")
	_state.grant_item(STAFF, 1, false)
	_state.grant_item("herb", 2, false)
	if change_scene_to_file(ISLAND) != OK:
		quit(2)
		return
	await scene_changed
	await _settle(16)
	_player = current_scene.get_node("Player")
	_inventory = current_scene.get_node("CanvasLayer/InventoryUI")
	_pause = current_scene.get_node("CanvasLayer/ExplorePauseUI")
	# The authored island opens with Mira. Cycle through the normal Tab path.
	for step in _state.active_hero_ids.size():
		if _leader_is_kai():
			break
		await _key(KEY_TAB)
	_check(_leader_is_kai(), "Tab selects Kai in the actual island runtime")
	var manual_saved := _state.save_slot(0)
	var story_path := _state.save_path(0)
	var story_before := FileAccess.get_file_as_bytes(story_path)
	_check(manual_saved and story_path.begins_with("user://ember-tests/") and not story_before.is_empty(), "isolated story slot seeded")
	await _capture("01-baseline-field")
	await _key(KEY_ESCAPE)
	_check(_pause.is_open(), "Esc opens the real island pause")
	await _capture("02-baseline-pause")
	await _click(_control("ExploreStorybookToggle"))
	_hud = current_scene.get_node("CanvasLayer/ExploreStorybookHUD")
	_check(_hud.visible and _pause.is_open(), "opt-in changes only presentation")
	var slot := _control("ExploreSaveSlot1") as Button
	_check(slot.is_visible_in_tree() and not slot.disabled, "manual save remains available on the story island")
	_check(_pause._panel.get_global_rect().encloses(_pause._quit_button.get_global_rect())
		and root.get_visible_rect().encloses(_pause._panel.get_global_rect())
		and _pause._scroll.get_global_rect().encloses(_control("ExplorePauseResume").get_global_rect()),
		"pause frame, Resume and fixed footer fit")
	await _capture("03-storybook-pause")
	await _click(_control("ExploreMaps"))
	_check(_pause._test_panel.is_visible_in_tree() and not slot.is_visible_in_tree(), "Maps opens as a nested page")
	_check(root.gui_get_focus_owner() == _control("ExploreTestLocations"), "Maps focuses the location selector")
	await _capture("04-storybook-maps")
	var destinations := _control("ExploreTestLocations") as OptionButton
	var dungeon_index := -1
	for index in destinations.item_count:
		if destinations.get_item_metadata(index) == EmberMapTransition.DUNGEON_MAP_ID:
			dungeon_index = index
			break
	if not _check(dungeon_index > 0, "native map catalog includes the dungeon"):
		quit(1)
		return
	var opened := []
	var map_popup := destinations.get_popup()
	map_popup.about_to_popup.connect(func() -> void: opened.append(true))
	await _click(destinations)
	_check(not opened.is_empty(), "mouse opens the native destination picker (hover=%s)" % root.gui_get_hovered_control())
	# Large popups can lose OS focus in the isolated no-focus window.
	# The native selection signal exercises the same destination handler.
	map_popup.index_pressed.emit(dungeon_index)
	map_popup.hide()
	await _settle(8)
	var seed := _control("ExploreDungeonSeed") as LineEdit
	var back := _control("ExploreMapsBack")
	var visit := _control("ExploreVisitTestLocation") as Button
	_check(seed.is_visible_in_tree() and visit.text == "Новый забег" and not visit.disabled
		and _control("ExploreDungeonContinue").is_visible_in_tree(),
		"the selected dungeon keeps the live seed, new run and resume controls")
	_check(root.get_visible_rect().encloses(_pause._panel.get_global_rect())
		and _pause._panel.get_global_rect().encloses(back.get_global_rect())
		and _pause._scroll.get_global_rect().encloses(seed.get_global_rect()),
		"the map frame, seed and fixed Back button fit")
	await _capture("04a-storybook-dungeon")
	await _click(back)
	_check(_pause.is_open() and slot.is_visible_in_tree() and root.gui_get_focus_owner() == _control("ExploreMaps"),
		"mouse Back returns to the story saves and Maps focus")
	await _click(_control("ExploreMaps"))
	await _key(KEY_TAB)
	_check(root.gui_get_focus_owner() != destinations and _visible_focus_style(root.gui_get_focus_owner()),
		"keyboard Tab moves to another visibly focused Maps control")
	await _joy(JOY_BUTTON_B)
	_check(_pause.is_open() and not _pause._test_panel.visible and root.gui_get_focus_owner() == _control("ExploreMaps"),
		"controller B restores pause and the Maps focus")
	await _key(KEY_ESCAPE)
	_check(not paused and not _pause.is_open(), "Esc returns control to the island")
	if "--pause-only" in OS.get_cmdline_user_args():
		await _key(KEY_ESCAPE)
		await _click(_control("ExploreStorybookToggle"))
		_check(_pause.is_open() and not _pause._journal.visible and slot.is_visible_in_tree(),
			"opt-out restores the original pause controls")
		await _key(KEY_ESCAPE)
		_check(not paused and FileAccess.get_file_as_bytes(story_path) == story_before,
			"menu navigation leaves the isolated story save intact")
		if "--launch-dungeon" in OS.get_cmdline_user_args():
			await _key(KEY_ESCAPE)
			await _click(_control("ExploreStorybookToggle"))
			await _click(_control("ExploreMaps"))
			seed.text = "4"
			await _click(_control("ExploreDungeonStartSeed"))
			if current_scene.scene_file_path == ISLAND:
				await scene_changed
			_check(current_scene.get("run_seed") == 4 and EmberMapTransition.has_dungeon_return(self)
				and FileAccess.get_file_as_bytes(story_path) == story_before,
				"the styled Maps page starts the real isolated dungeon at seed 4")
		print("PAUSE JOURNAL ", "FAIL" if _failed else "PASS", " native=", DisplayServer.window_get_size(),
			" scale=", root.content_scale_factor, " renderer=", RenderingServer.get_current_rendering_method())
		quit(1 if _failed else 0)
		return
	await _capture("05-storybook-field")
	await _click(_control("StorybookOpenBag"))
	_check(_inventory.is_open() and _player._ui_blocks_movement(), "mouse opens the bag and it owns input")
	await _click(_inventory._hero_buttons[1])
	_check(_inventory.view_state().heroId == "mira" and _leader_is_kai(), "mouse selects Mira without changing the world leader")
	var list := _control("StorybookItems") as ItemList
	await _click_item(list, STAFF)
	var comparison := _control("StorybookComparison") as Label
	_check(comparison.text.contains("Макс. MP +5") and comparison.text.contains("сейчас:"), "staff compares canonical stats and the worn item")
	var hero_name := _control("SatchelHeroName") as Label
	var portrait := _control("SatchelHeroPortrait") as TextureRect
	var illustration := _control("SatchelItemIllustration") as TextureRect
	var portrait_atlas := portrait.texture as AtlasTexture
	_check(hero_name.text == "Мира" and portrait.is_visible_in_tree() and portrait_atlas != null
		and Rect2(Vector2.ZERO, portrait_atlas.atlas.get_size()).encloses(portrait_atlas.region),
		"Mira's approved portrait and name appear in the satchel")
	_check(_control("SatchelLining").is_visible_in_tree() and illustration.is_visible_in_tree()
		and illustration.texture != null and illustration.texture.get_width() == 700,
		"the decorative satchel and the real selected staff art are separate visible layers")
	var inventory_scroll := _control("InventoryContentScroll")
	var action := _control("StorybookItemAction")
	_check(action.get_global_rect().end.y <= inventory_scroll.get_global_rect().end.y
		and comparison.get_global_rect().end.y <= inventory_scroll.get_global_rect().end.y,
		"selected item's comparison and primary action fit on first view")
	_check(_control("StorybookInventoryClose").get_global_rect().end.y <= _inventory._backdrop.get_global_rect().end.y
		and _control("StorybookSlot_accessory2").get_global_rect().end.y <= inventory_scroll.get_global_rect().end.y,
		"bag commands fit on first view")
	await _capture("06-storybook-comparison")
	var mouse_focus := root.gui_get_focus_owner()
	await _key(KEY_TAB)
	var keyboard_focus := root.gui_get_focus_owner()
	_check(keyboard_focus != null and keyboard_focus != mouse_focus and _inventory.is_ancestor_of(keyboard_focus)
		and _visible_focus_style(keyboard_focus), "Tab advances to a visibly outlined inventory control")
	await _click(_control("StorybookItemAction"))
	_check(_state.inventory_view_for_member("mira").equipment.weapon == STAFF and _state.inventory.get(STAFF, 0) == 0 and _leader_is_kai(),
		"equipping/replacing changes Mira and the shared bag")
	await _click(_control("StorybookSlot_weapon"))
	await _capture("07-storybook-equipped")
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	var focus := root.gui_get_focus_owner()
	_check(focus != null and focus != _control("StorybookSlot_weapon") and _inventory.is_ancestor_of(focus)
		and _visible_focus_style(focus),
		"controller D-pad moves focus within the inventory")
	await _capture("10-storybook-controller-focus")
	await _click(_control("StorybookItemAction"))
	_check(_state.inventory_view_for_member("mira").equipment.weapon == null and _state.inventory.get(STAFF, 0) == 1, "unequip returns the item to the shared bag")
	await _key(KEY_Q)
	_check(_inventory.view_state().heroId == "protagonist", "keyboard can change the viewed hero")
	await _key(KEY_E)
	_check(_inventory.view_state().heroId == "mira" and _leader_is_kai(), "keyboard uses the same view-only selection")
	var category := _control("StorybookCategory") as OptionButton
	await _click(category)
	await _choose_popup(category, 4)
	_check(category.selected == 4 and _item_index(list, STAFF) == -1, "native category picker filters the bag")
	var sort := _control("StorybookSort") as OptionButton
	await _click(sort)
	await _choose_popup(sort, 2)
	_check(sort.selected == 2, "native sort picker accepts quantity ordering")
	_state.apply_damage_to_member("mira", 5)
	var hp: float = _state.party_member_view("mira").hp
	await _click_item(list, "herb")
	_check(illustration.texture != null and illustration.texture.get_width() == 94,
		"selecting an item without a full illustration shows its own catalog icon")
	(_control("StorybookItemAction") as Button).grab_focus()
	await _joy(JOY_BUTTON_A)
	_check(float(_state.party_member_view("mira").hp) > hp and _state.inventory.get("herb", 0) == 1 and _leader_is_kai(),
		"controller A uses the selected consumable on Mira")
	await _joy(JOY_BUTTON_B)
	_check(not _inventory.is_open() and not _player._ui_blocks_movement() and _leader_is_kai(), "controller B closes the bag and returns world input")
	await _click(_control("StorybookOpenBag"))
	await _key(KEY_ESCAPE)
	_check(not _inventory.is_open() and not _pause.is_open() and not _player._ui_blocks_movement() and _leader_is_kai(),
		"Esc closes the satchel and returns control directly to Kai")
	await _test_chest()
	var player_position := _player.global_position
	Input.action_press("move_south")
	for step in 12:
		await physics_frame
	Input.action_release("move_south")
	_check(_player.global_position.distance_to(player_position) > 0.1 and _leader_is_kai(), "movement after the menus still drives Kai")
	_check(FileAccess.get_file_as_bytes(story_path) == story_before, "original manual save bytes in the isolated profile are unchanged")
	_check(FileAccess.file_exists(_state.autosave_path()), "normal autosave writes only to the isolated root")
	await _key(KEY_ESCAPE)
	await _click(_control("ExploreStorybookToggle"))
	_check(not _hud.visible and not _inventory._storybook and _pause._shortcut.visible, "switch restores the previous presentation")
	await _key(KEY_ESCAPE)
	print("STORYBOOK scale=%s resolution=%s rendering=%s" % [_scale, root.size, RenderingServer.get_current_rendering_method()])
	quit(1 if _failed else 0)


func _test_chest() -> void:
	var chest := EmberRegion.new()
	chest.region_id = "storybook_fixture_chest"
	chest.map_id = EmberMapTransition.DEFAULT_MAP_ID
	chest.kind = "chest"
	chest.loot_ids = ["field_dressing"]
	current_scene.add_child(chest)
	chest.global_position = _player.global_position + _player.interaction_forward() * (_player.tile_size * 0.45)
	await _settle(8)
	var context := _control("StorybookWorldPrompt").get_child(0) as Label
	_check(context.is_visible_in_tree() and context.text.contains("Открыть сундук"), "field HUD shows the real nearest-region prompt")
	var focus := current_scene.get_node("InteractionFocus")
	_check(focus.focused == chest and not focus._badge.visible, "the world tracks the same interaction and presents only one prompt")
	await _capture("08-storybook-context")
	_player._try_interact()
	await _settle(5)
	var toast := _control("StorybookLoot").get_child(0) as Label
	_check(toast.is_visible_in_tree() and toast.text.contains("×1") and _state.inventory.get("field_dressing", 0) == 1,
		"chest transaction emits the native loot toast")
	await _capture("09-storybook-loot")


func _leader_is_kai() -> bool:
	return _state.exploration_leader_id == "protagonist" and _player.controlled_hero_id == "protagonist"


func _visible_focus_style(control: Control) -> bool:
	if control == null:
		return false
	var outline := control.get_theme_stylebox("focus") as StyleBoxFlat
	return outline != null and outline.border_width_top >= 2 and outline.border_color.a > 0.9


func _control(path: String) -> Control:
	return current_scene.find_child(path, true, false) as Control


func _item_index(list: ItemList, id: String) -> int:
	for index in list.item_count:
		if list.get_item_metadata(index) == id:
			return index
	return -1


func _click_item(list: ItemList, id: String) -> void:
	var index := _item_index(list, id)
	if not _check(index >= 0, "visible item %s" % id):
		return
	var location := list.get_global_rect().position + list.get_item_rect(index).get_center()
	location.y -= list.get_v_scroll_bar().value
	await _click_at(location)


func _click(control: Control) -> void:
	if not _check(control != null and control.is_visible_in_tree(), "clickable %s" % str(control)):
		return
	await _click_at(control.get_global_rect().get_center())


func _click_at(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	await _press(event)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	await _press(event)


func _choose_popup(button: OptionButton, index: int) -> void:
	var popup := button.get_popup()
	if not _check(popup.visible, "visible native popup %s" % button.name):
		return
	# The no-focus test window cannot receive OS input in embedded popups.
	# Dispatch the normal PopupMenu selection signal after opening with a mouse.
	popup.index_pressed.emit(index)
	popup.hide()
	await _settle(3)


func _joy(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	await _press(event)


func _press(event: InputEvent) -> void:
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	var release := event.duplicate() as InputEvent
	release.pressed = false
	root.push_input(release, true)
	await _settle(3)


func _settle(frames: int) -> void:
	for frame in frames:
		await process_frame


func _capture(id: String) -> void:
	if _output.is_empty():
		return
	await _settle(4)
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var path := _output.path_join(_scale + "-" + id + ".png")
	_check(frame.save_png(path) == OK, "saved %s" % path.get_file())


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS ", message)
	else:
		printerr("FAIL ", message)
		_failed = true
	return condition
