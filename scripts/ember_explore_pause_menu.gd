class_name EmberExplorePauseMenu
extends Control
## Shared exploration menu for every map driven by ember_explore_scene.gd.
## It owns presentation and SceneTree pause only; EmberExploreState remains the
## save owner, and modal explore UIs keep first refusal on Escape.

var progress_state: EmberExploreState
var player: EmberPlayer
var map_loader: EmberMapLoader
var map_display_name := "Локация"
var blockers: Array[Control] = []
var reset_mechanisms: Callable

var _overlay: ColorRect
var _shortcut: Button
var _resume_button: Button
var _quit_button: Button
var _save_title: Label
var _feedback: Label
var _party_row: HBoxContainer
var _party_toggles: Array[CheckButton] = []
var _party_heroes: Array[OptionButton] = []
var _slot_labels: Array[Label] = []
var _slot_load_buttons: Array[Button] = []
var _slot_delete_buttons: Array[Button] = []
var _autosave_label: Label
var _autosave_delete_button: Button
var _armed_delete_key := ""
var _armed_delete_until_ms := 0
var _mira_model: OptionButton
var _test_panel: VBoxContainer
var _test_destinations: OptionButton
var _test_note: Label
var _test_camera_comparison: CheckButton
var _return_from_dungeon_button: Button
var _restart_test_button: Button
var _dungeon_leave_confirmation: ConfirmationDialog
var _dungeon_leave_destination := ""
var _visit_button: Button
var _dungeon_actions: VBoxContainer
var _dungeon_note: Label
var _dungeon_seed: LineEdit
var _dungeon_continue: Button
var _dungeon_save: Button
var _dungeon_restart: Button
var _dungeon_discard: Button
var _dungeon_replace_confirmation: ConfirmationDialog
var _dungeon_discard_confirmation: ConfirmationDialog
var _dungeon_start_seed := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_shortcut_button()
	_build_overlay()


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and get_tree() != null and get_tree().paused:
		get_tree().paused = false


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func blocks_movement() -> bool:
	return is_open()


func attach_journey(open_system: Callable) -> void:
	_shortcut.pressed.disconnect(open_menu)
	_shortcut.pressed.connect(open_system)
	set_process_unhandled_input(false)


func journey_location(id := "") -> String:
	var location := map_display_name if id.is_empty() else id
	for group: Dictionary in EmberMapTransition.TEST_DESTINATIONS.values():
		if group.has(location):
			return str(group[location])
	return location.replace("_", " ").capitalize()


func journey_popup_open() -> bool:
	for layer in [self, get_parent()]:
		for child in layer.get_children():
			if child is Window and child.visible:
				return true
	return false


func mount_journey_tools(maps: VBoxContainer, options: VBoxContainer, party: VBoxContainer) -> Control:
	_test_panel.reparent(maps, false)
	_party_row.reparent(party, false)
	_feedback.reparent(party, false)
	for control in [_test_camera_comparison, _restart_test_button, _mira_model.get_parent()]:
		control.reparent(options, false)
	var light := _test_panel.find_child("ExploreTestWorldLight", true, false)
	if is_instance_valid(light):
		light.get_parent().reparent(options, false)
	_test_note.remove_theme_color_override("font_color")
	_test_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dungeon_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_test_destinations.fit_to_longest_item = false
	_test_destinations.clip_text = true
	_feedback.remove_theme_color_override("font_color")
	_feedback.text = ""
	_dungeon_seed.theme_type_variation = &"JournalSeed"
	if reset_mechanisms.is_valid():
		var reset := Button.new()
		reset.text = "Сбросить механизмы локации"
		reset.pressed.connect(_reset_scene_mechanisms)
		options.add_child(reset)
	return _test_destinations


func refresh_journey_tools() -> void:
	var testing := EmberMapTransition.test_mode(_progress())
	var dungeon := _in_dungeon()
	_test_panel.show()
	_feedback.text = ""
	_return_from_dungeon_button.visible = dungeon and EmberMapTransition.has_dungeon_return(get_tree())
	_restart_test_button.visible = testing and not dungeon
	_dungeon_seed.get_parent().visible = not dungeon
	if _test_destinations.item_count == 1:
		_fill_test_destinations()
	if is_instance_valid(player):
		_mira_model.select(0 if player.mira_outfit_selected() and player.mira_outfit_available() else 1)
		_mira_model.set_item_disabled(0, not player.mira_outfit_available())
	_refresh_party()
	_refresh_location_test_note()


func journey_save(slot: int) -> String:
	var state := _progress()
	if state != null and not state.combat_party_locked and not EmberMapTransition.test_mode(state):
		_save_game(slot)
		return _feedback.text
	return "В этом режиме нельзя записать сюжетное сохранение."


func journey_load(slot: int) -> String:
	_feedback.text = ""
	_load_game(slot)
	return _feedback.text


func journey_delete(slot: int) -> String:
	var state := _progress()
	if state == null or state.combat_party_locked or not state.persistence_enabled or EmberMapTransition.test_mode(state):
		return "В этом режиме нельзя удалить сюжетное сохранение."
	var result := state.delete_autosave() if slot < 0 else state.delete_slot(slot)
	var message := "Автосейв удалён." if slot < 0 else "Слот %d удалён. Резервная копия сохранена." % (slot + 1)
	_finish_delete(result, message)
	return _feedback.text


func journey_quit_label() -> String:
	if _in_dungeon() and EmberMapTransition.has_dungeon_return(get_tree()):
		return "Сохранить забег и закрыть игру"
	return "Закрыть проверку" if EmberMapTransition.test_mode(_progress()) else "Сохранить и закрыть игру"


func journey_quit() -> String:
	_feedback.text = ""
	_quit_game()
	return _feedback.text


func open_menu() -> void:
	if is_open() or _has_open_blocker():
		return
	_armed_delete_key = ""
	_armed_delete_until_ms = 0
	_overlay.visible = true
	_feedback.text = ""
	_test_panel.visible = EmberMapTransition.test_mode(_progress())
	var in_dungeon := map_loader != null and map_loader.map_id == EmberMapTransition.DUNGEON_MAP_ID
	_return_from_dungeon_button.visible = in_dungeon and EmberMapTransition.has_dungeon_return(get_tree())
	_restart_test_button.visible = not in_dungeon
	_refresh_location_test_note()
	if _test_panel.visible and _test_destinations.item_count == 1:
		_fill_test_destinations()
	if is_instance_valid(player):
		_mira_model.select(0 if player.mira_outfit_selected() and player.mira_outfit_available() else 1)
		_mira_model.set_item_disabled(0, not player.mira_outfit_available())
	_refresh_party()
	_refresh_save_metadata()
	get_tree().paused = true
	_focus_resume.call_deferred()

func _focus_resume() -> void:
	if is_inside_tree() and is_open(): _resume_button.grab_focus()



func close_menu() -> void:
	if _overlay == null:
		return
	_armed_delete_key = ""
	_armed_delete_until_ms = 0
	_overlay.visible = false
	get_tree().paused = false


func _save_game(slot := -1) -> void:
	var state := _progress()
	var target_slot := state.active_slot if state != null and int(slot) < 0 else int(slot)
	_feedback.text = (
		"Игра сохранена в слот %d." % (target_slot + 1)
		if state != null and state.save_slot(target_slot)
		else "Не удалось сохранить игру."
	)
	_refresh_save_metadata()


func _load_game(slot: int) -> void:
	var state := _progress()
	if state == null:
		_feedback.text = "Не удалось загрузить слот %d." % (slot + 1)
		return
	# Validate with the same detached save owner as combat before changing live
	# progress; arm restore before scene removal and roll back on transition error.
	var staged := EmberExploreState.new()
	staged.active_slot = state.active_slot
	staged.storage_root = state.storage_root
	staged.legacy_storage_root = state.legacy_storage_root
	staged.persistence_enabled = state.persistence_enabled
	staged.restore_enabled = state.restore_enabled
	if not staged.load_slot(slot):
		staged.free()
		_feedback.text = "Не удалось загрузить слот %d." % (slot + 1)
		return
	var target_path := staged.resume_scene_path()
	if target_path.is_empty() or not ResourceLoader.exists(target_path):
		staged.free()
		_feedback.text = "Сохранённая локация пока недоступна."
		return
	var target := ResourceLoader.load(target_path) as PackedScene
	if target == null or not target.can_instantiate():
		staged.free()
		_feedback.text = "Не удалось открыть сохранённую локацию."
		return
	var tree := get_tree()
	var previous := EmberExploreState.new()
	previous.adopt_loaded_save(state)
	var previous_leader := state.exploration_leader_id
	# SceneTree removes the outgoing scene during change_scene_to_packed, so
	# arm pending restore first: its exit autosave must not overwrite loaded data.
	state.adopt_loaded_save(staged)
	var error := tree.change_scene_to_packed(target)
	staged.free()
	if error != OK:
		state.adopt_loaded_save(previous)
		state.set_exploration_leader(previous_leader)
		previous.free()
		_feedback.text = "Не удалось открыть сохранённую локацию."
		return
	previous.free()
	tree.paused = false
	_overlay.visible = false


func _reset_scene_mechanisms() -> void:
	var result: Error = reset_mechanisms.call()
	if result == ERR_CANT_ACQUIRE_RESOURCE:
		_feedback.text = "Освободи место в рюкзаке для предметов из гнёзд."
	elif result != OK:
		_feedback.text = "Не удалось сбросить механизмы."


func _request_delete_slot(slot: int) -> void:
	var key := "manual_%d" % slot
	if not _delete_is_confirmed(key):
		_arm_delete(key, "Слот %d: нажмите «Удалить?» ещё раз." % (slot + 1))
		return
	var state := _progress()
	var result := state.delete_slot(slot) if state != null else {"ok": false}
	_finish_delete(result, "Слот %d удалён; резервная копия сохранена." % (slot + 1))


func _request_delete_autosave() -> void:
	var key := "autosave"
	if not _delete_is_confirmed(key):
		_arm_delete(key, "Автосейв: нажмите «Удалить?» ещё раз.")
		return
	var state := _progress()
	var result := state.delete_autosave() if state != null else {"ok": false}
	_finish_delete(result, "Автосейв удалён; новый появится после следующего автосохранения.")


func _delete_is_confirmed(key: String) -> bool:
	return _armed_delete_key == key and Time.get_ticks_msec() <= _armed_delete_until_ms


func _arm_delete(key: String, message: String) -> void:
	_armed_delete_key = key
	_armed_delete_until_ms = Time.get_ticks_msec() + 5000
	_feedback.text = message
	_refresh_save_metadata()


func _finish_delete(result: Dictionary, success_message: String) -> void:
	_armed_delete_key = ""
	_armed_delete_until_ms = 0
	_feedback.text = success_message if bool(result.get("ok", false)) else "Не удалось удалить сохранение."
	_refresh_save_metadata()


func _quit_game() -> void:
	if _in_dungeon() and EmberMapTransition.has_dungeon_return(get_tree()):
		if not get_tree().current_scene.save_run_checkpoint():
			_feedback.text = "Не удалось записать забег. Игра остаётся открытой."
			return
		get_tree().quit()
		return
	var state := _progress()
	if state != null:
		state.save_autosave()
	get_tree().paused = false
	get_tree().quit()


func _progress() -> EmberExploreState:
	if is_instance_valid(progress_state):
		return progress_state
	return get_node_or_null("/root/EmberExploreProgress") as EmberExploreState


func _has_open_blocker() -> bool:
	for blocker in blockers:
		if is_instance_valid(blocker) and blocker.has_method("is_open") and bool(blocker.call("is_open")):
			return true
	return false


func _build_shortcut_button() -> void:
	var button := Button.new()
	_shortcut = button
	button.name = "ExploreMenuButton"
	button.text = "Меню · Esc"
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -154
	button.offset_top = 18
	button.offset_right = -18
	button.offset_bottom = 60
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.pressed.connect(open_menu)
	add_child(button)


func _build_overlay() -> void:
	_overlay = ColorRect.new()
	_overlay.name = "ExplorePauseOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.015, 0.025, 0.045, 0.86)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "ExplorePausePanel"
	panel.custom_minimum_size = Vector2(900, 640)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("182234")
	panel_style.border_color = Color("65cfe1")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 30)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	margin.add_child(content)

	var title := Label.new()
	title.text = "МЕНЮ ИГРЫ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("ffc85a"))
	content.add_child(title)
	var location := Label.new()
	location.text = map_display_name
	location.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	location.add_theme_color_override("font_color", Color("91a0b8"))
	content.add_child(location)
	var controls := Label.new()
	controls.text = "WASD — движение   ·   Tab — герой   ·   F — действие\nI — сумка (Q/E герой)   ·   Q — задания   ·   T — строй   ·   RMB — камера"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_color_override("font_color", Color("a9b8d0"))
	content.add_child(controls)
	_build_party_row(content)
	_save_title = Label.new()
	_save_title.text = "РУЧНЫЕ СОХРАНЕНИЯ"
	_save_title.add_theme_color_override("font_color", Color("ffc85a"))
	content.add_child(_save_title)
	for slot in EmberExploreState.MANUAL_SLOT_COUNT:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		content.add_child(row)
		var label := Label.new()
		label.name = "ExploreSaveSlot%dLabel" % (slot + 1)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size = Vector2(0, 42)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		_slot_labels.append(label)
		var save_button := Button.new()
		save_button.name = "ExploreSaveSlot%d" % (slot + 1)
		save_button.text = "Сохранить"
		save_button.pressed.connect(_save_game.bind(slot))
		row.add_child(save_button)
		var load_button := Button.new()
		load_button.name = "ExploreLoadSlot%d" % (slot + 1)
		load_button.text = "Загрузить"
		load_button.pressed.connect(_load_game.bind(slot))
		row.add_child(load_button)
		_slot_load_buttons.append(load_button)
		var delete_button := Button.new()
		delete_button.name = "ExploreDeleteSlot%d" % (slot + 1)
		delete_button.text = "Удалить"
		delete_button.pressed.connect(_request_delete_slot.bind(slot))
		row.add_child(delete_button)
		_slot_delete_buttons.append(delete_button)
	var autosave_row := HBoxContainer.new()
	autosave_row.add_theme_constant_override("separation", 10)
	content.add_child(autosave_row)
	_autosave_label = Label.new()
	_autosave_label.name = "ExploreAutosaveLabel"
	_autosave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_autosave_label.add_theme_color_override("font_color", Color("91a0b8"))
	autosave_row.add_child(_autosave_label)
	_autosave_delete_button = Button.new()
	_autosave_delete_button.name = "ExploreDeleteAutosave"
	_autosave_delete_button.text = "Удалить"
	_autosave_delete_button.pressed.connect(_request_delete_autosave)
	autosave_row.add_child(_autosave_delete_button)
	var appearance := HBoxContainer.new()
	content.add_child(appearance)
	var appearance_label := Label.new()
	appearance_label.text = "Облик Миры на этой карте"
	appearance.add_child(appearance_label)
	_mira_model = OptionButton.new()
	_mira_model.add_item("Мира · основной костюм")
	_mira_model.add_item("Хоши · пробный облик")
	_mira_model.item_selected.connect(func(index: int) -> void:
		if is_instance_valid(player):
			player.set_mira_outfit(index == 0)
	)
	appearance.add_child(_mira_model)
	_build_location_test(content)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)
	_resume_button = Button.new()
	_resume_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resume_button.name = "ExplorePauseResume"
	_resume_button.text = "Продолжить"
	_resume_button.custom_minimum_size = Vector2(0, 50)
	_resume_button.pressed.connect(close_menu)
	actions.add_child(_resume_button)
	if reset_mechanisms.is_valid():
		var reset_button := Button.new()
		reset_button.name = "ExploreResetMechanisms"
		reset_button.text = "Сбросить механизмы"
		reset_button.tooltip_text = "Вернуть механизмы в исходное состояние и начать от входа на карту."
		reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reset_button.pressed.connect(_reset_scene_mechanisms)
		actions.add_child(reset_button)
	_quit_button = Button.new()
	_quit_button.name = "ExplorePauseQuit"
	_quit_button.custom_minimum_size = Vector2(0, 50)
	_quit_button.pressed.connect(_quit_game)
	content.add_child(_quit_button)
	_feedback = Label.new()
	_feedback.name = "ExplorePauseFeedback"
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.add_theme_color_override("font_color", Color("86ddaa"))
	content.add_child(_feedback)
	_refresh_save_metadata()

func _build_party_row(content: VBoxContainer) -> void:
	_party_row = HBoxContainer.new()
	_party_row.add_theme_constant_override("separation", 12)
	content.add_child(_party_row)
	var heading := Label.new()
	heading.text = "Отряд"
	heading.add_theme_color_override("font_color", Color("ffc85a"))
	_party_row.add_child(heading)
	for slot in EmberPartyState.HERO_IDS.size():
		var pair := HBoxContainer.new()
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_party_row.add_child(pair)
		var toggle := CheckButton.new()
		toggle.name = "ExplorePartySlot%dEnabled" % (slot + 1)
		toggle.text = str(slot + 1)
		toggle.tooltip_text = "Участие слота %d в прогулках и боях" % (slot + 1)
		toggle.toggled.connect(_on_party_slot_toggled)
		pair.add_child(toggle)
		_party_toggles.append(toggle)
		var heroes := OptionButton.new()
		heroes.name = "ExplorePartySlot%dHero" % (slot + 1)
		heroes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heroes.tooltip_text = "Выбрать героя для слота %d. Занятые слоты поменяются героями." % (slot + 1)
		heroes.item_selected.connect(_on_party_hero_selected.bind(slot))
		pair.add_child(heroes)
		_party_heroes.append(heroes)


func _refresh_party() -> void:
	var state := _progress()
	_party_row.visible = state != null
	if state == null:
		return
	var can_change := not state.combat_party_locked and state.can_interrupt_companion_hold()
	var hero_ids := EmberPartyState.HERO_IDS
	var names := PackedStringArray()
	for hero_id in hero_ids:
		names.append(str(state.party_member_view(hero_id).get("nameRu", hero_id)))
	for slot in state.party_slot_order.size():
		var hero_id := state.party_slot_order[slot]
		var toggle := _party_toggles[slot]
		var active := hero_id in state.active_hero_ids
		toggle.set_pressed_no_signal(active)
		toggle.disabled = not can_change or (active and state.active_hero_ids.size() == 1)
		var heroes := _party_heroes[slot]
		if heroes.item_count == 0:
			for hero_name in names:
				heroes.add_item(hero_name)
		heroes.select(hero_ids.find(hero_id))
		heroes.disabled = not can_change


func _on_party_slot_toggled(_enabled: bool) -> void:
	var state := _progress()
	if state != null:
		_apply_party_slots(state, state.party_slot_order)


func _on_party_hero_selected(index: int, slot: int) -> void:
	var state := _progress()
	if state == null:
		return
	var order := state.party_slot_order.duplicate()
	var hero_id := EmberPartyState.HERO_IDS[index]
	var other := order.find(hero_id)
	order[other] = order[slot]
	order[slot] = hero_id
	_apply_party_slots(state, order)


func _apply_party_slots(state: EmberExploreState, order: Array[String]) -> void:
	var roster: Array[String] = []
	for slot in order.size():
		if _party_toggles[slot].button_pressed:
			roster.append(order[slot])
	if not state.set_party_slots(order, roster, false):
		_feedback.text = "Сейчас состав отряда изменить нельзя."
	elif not state.save_autosave():
		_feedback.text = "Состав изменён. Не удалось записать автосейв."
	else:
		_feedback.text = ""
		_refresh_save_metadata()
	_refresh_party()


func _build_location_test(content: VBoxContainer) -> void:
	var toggle := Button.new()
	toggle.name = "ExploreMaps"
	toggle.text = "Карты"
	content.add_child(toggle)
	_test_panel = VBoxContainer.new()
	_test_panel.visible = false
	content.add_child(_test_panel)
	toggle.pressed.connect(func() -> void:
		if not _test_panel.visible and _test_destinations.item_count == 1:
			_fill_test_destinations()
		_test_panel.visible = not _test_panel.visible)
	_test_note = Label.new()
	_test_note.add_theme_color_override("font_color", Color("a9b8d0"))
	_test_panel.add_child(_test_note)
	var row := HBoxContainer.new()
	_test_panel.add_child(row)
	_test_destinations = OptionButton.new()
	_test_destinations.name = "ExploreTestLocations"
	_test_destinations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_test_destinations)
	_test_destinations.add_item("Выбери локацию")
	var visit := Button.new()
	_visit_button = visit
	visit.name = "ExploreVisitTestLocation"
	visit.text = "Перейти"
	visit.disabled = true
	_test_destinations.item_selected.connect(func(index: int) -> void:
		visit.disabled = index <= 0 or _test_destinations.is_item_disabled(index)
		_refresh_location_test_note())
	visit.pressed.connect(_visit_test_location)
	row.add_child(visit)
	_return_from_dungeon_button = Button.new()
	_return_from_dungeon_button.name = "ExploreReturnFromDungeon"
	_return_from_dungeon_button.text = "Сохранить и выйти"
	_return_from_dungeon_button.hide()
	_return_from_dungeon_button.pressed.connect(_confirm_dungeon_leave)
	_test_panel.add_child(_return_from_dungeon_button)
	_dungeon_leave_confirmation = ConfirmationDialog.new()
	_dungeon_leave_confirmation.name = "ExploreDungeonLeaveConfirmation"
	_dungeon_leave_confirmation.title = "Выйти из забега?"
	_dungeon_leave_confirmation.dialog_text = "Записать текущий прогресс забега и покинуть подземелье?"
	_dungeon_leave_confirmation.ok_button_text = "Сохранить и выйти"
	_dungeon_leave_confirmation.cancel_button_text = "Остаться"
	_dungeon_leave_confirmation.confirmed.connect(_return_from_dungeon)
	_dungeon_leave_confirmation.add_button("Выйти без записи", false, "leave_without_saving")
	_dungeon_leave_confirmation.custom_action.connect(func(action: StringName) -> void:
		if action == &"leave_without_saving":
			_leave_dungeon_without_saving())
	add_child(_dungeon_leave_confirmation)
	_build_dungeon_actions()
	var compare := CheckButton.new()
	_test_camera_comparison = compare
	compare.text = "Камера сравнения из общего пресета"
	compare.button_pressed = EmberFollowCamera.comparison_enabled
	compare.toggled.connect(func(enabled: bool):
		EmberFollowCamera.comparison_enabled = enabled
		if is_instance_valid(player) and is_instance_valid(player.camera_rig) and is_instance_valid(map_loader):
			player.camera_rig.apply_exploration_framing(map_loader.camera_fov, map_loader.camera_distance, map_loader.camera_polar, map_loader.imported_tile_size))
	_test_panel.add_child(compare)
	if is_instance_valid(map_loader) and map_loader.supports_world_light():
		var light_row := HBoxContainer.new()
		_test_panel.add_child(light_row)
		var label := Label.new()
		label.text = "Освещение"
		light_row.add_child(label)
		var light := OptionButton.new()
		light.name = "ExploreTestWorldLight"
		light.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		light_row.add_child(light)
		light.add_item("Свет карты")
		light.set_item_metadata(0, EmberLights.MAP_LIGHT)
		for preset: int in EmberLights.WORLD_LIGHT_ORDER:
			var index := light.item_count
			light.add_item(EmberLights.MATERIAL_LIGHT_PRESETS[preset].name)
			light.set_item_metadata(index, preset)
			if preset == EmberMapTransition.test_world_light:
				light.select(index)
		light.item_selected.connect(func(index: int) -> void:
			EmberMapTransition.test_world_light = light.get_item_metadata(index)
			map_loader.apply_world_light(EmberMapTransition.test_world_light))
	var reset := Button.new()
	reset.name = "ExploreResetNotSave"
	reset.text = "Reset · начать заново без сохранения"
	_test_panel.add_child(reset)
	_restart_test_button = reset
	var confirmation := ConfirmationDialog.new()
	confirmation.title = "Начать тест заново"
	confirmation.dialog_text = "Сбросить задания, сумку и состояние мира и вернуться ко входу в текущую локацию? Обычные сохранения останутся на диске."
	confirmation.ok_button_text = "Начать заново"
	add_child(confirmation)
	reset.pressed.connect(func() -> void: confirmation.popup_centered())
	confirmation.confirmed.connect(_restart_test_session)

func _refresh_location_test_note() -> void:
	var in_dungeon := _in_dungeon()
	var selected := _test_destinations.selected
	var dungeon_selected: bool = selected > 0 and _test_destinations.get_item_metadata(selected) == EmberMapTransition.DUNGEON_MAP_ID
	_visit_button.text = ("Перезапустить забег" if in_dungeon else "Новый забег") if dungeon_selected else "Перейти"
	_test_note.text = "" if in_dungeon or dungeon_selected else "После перехода сохранения отключены до выхода из игры."
	_test_note.visible = not _test_note.text.is_empty()
	_dungeon_actions.visible = in_dungeon or dungeon_selected
	if not _dungeon_actions.visible:
		return
	var slot := _progress().read_dungeon_run()
	_dungeon_continue.visible = not in_dungeon
	_dungeon_continue.disabled = not slot.present
	_dungeon_save.visible = in_dungeon
	_dungeon_restart.visible = in_dungeon
	_dungeon_discard.disabled = not slot.present
	var state := "В слоте нет забега."
	if slot.present:
		state = str(slot.get("error", "Сохранённый сид %s." % str(slot.get("data", {}).get("seed", "—"))))
	_dungeon_note.text = state + "\nВо время боя сохранение недоступно. После закрытия игры загрузится последняя безопасная точка."


func _in_dungeon() -> bool:
	return map_loader != null and map_loader.map_id == EmberMapTransition.DUNGEON_MAP_ID


func _build_dungeon_actions() -> void:
	_dungeon_actions = VBoxContainer.new()
	_dungeon_actions.name = "ExploreDungeonActions"
	_test_panel.add_child(_dungeon_actions)
	_dungeon_actions.hide()
	_dungeon_note = Label.new()
	_dungeon_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dungeon_actions.add_child(_dungeon_note)
	_dungeon_continue = _dungeon_button("ExploreDungeonContinue", "Продолжить сохранённый забег", _continue_dungeon)
	var seed_row := HBoxContainer.new()
	_dungeon_actions.add_child(seed_row)
	_dungeon_seed = LineEdit.new()
	_dungeon_seed.name = "ExploreDungeonSeed"
	_dungeon_seed.max_length = 10
	_dungeon_seed.placeholder_text = "Сид"
	_dungeon_seed.custom_minimum_size.x = 135
	_dungeon_seed.text_submitted.connect(func(_value: String) -> void: _start_dungeon_seed())
	seed_row.add_child(_dungeon_seed)
	var seed_button := Button.new()
	seed_button.name = "ExploreDungeonStartSeed"
	seed_button.text = "Запустить по сиду"
	seed_button.pressed.connect(_start_dungeon_seed)
	seed_row.add_child(seed_button)
	_dungeon_save = _dungeon_button("ExploreDungeonSave", "Сохранить забег", _save_dungeon)
	_dungeon_restart = _dungeon_button("ExploreDungeonRestart", "Перезапустить текущий забег", _restart_dungeon)
	_dungeon_discard_confirmation = _dungeon_confirm("ExploreDungeonDiscardConfirm", "Отказаться от забега?",
		"Сохранённый забег будет убран из активного слота. Сюжетный прогресс сохранится.", "Отказаться", _discard_dungeon)
	_dungeon_discard = _dungeon_button("ExploreDungeonDiscard", "Отказаться от сохранённого забега",
		func() -> void: _dungeon_discard_confirmation.popup_centered())
	_dungeon_replace_confirmation = _dungeon_confirm("ExploreDungeonReplaceConfirm", "Начать новый забег?",
		"Новый забег заменит запись в отдельном слоте подземелья.", "Начать новый", _start_replacement_dungeon)


func _dungeon_button(id: String, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.pressed.connect(callback)
	_dungeon_actions.add_child(button)
	return button


func _dungeon_confirm(id: String, title: String, description: String, caption: String, callback: Callable) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.name = id
	dialog.title = title
	dialog.dialog_text = description
	dialog.ok_button_text = caption
	dialog.cancel_button_text = "Отмена"
	dialog.confirmed.connect(callback)
	add_child(dialog)
	return dialog


func _start_dungeon_seed() -> void:
	var value := _dungeon_seed.text.strip_edges()
	if not value.is_valid_int() or int(value) < 1 or int(value) > 2147483647:
		_feedback.text = "Сид должен быть числом от 1 до 2147483647."
		return
	_request_dungeon_start(int(value))


func _request_dungeon_start(seed: int) -> void:
	if _in_dungeon():
		if seed > 0:
			get_tree().current_scene.request_run_restart(seed)
		else:
			_restart_dungeon()
		return
	_dungeon_start_seed = seed
	if _progress().read_dungeon_run().present:
		_dungeon_replace_confirmation.popup_centered()
	else:
		_open_dungeon(seed, false, false)


func _start_replacement_dungeon() -> void:
	_open_dungeon(_dungeon_start_seed, true, false)


func _continue_dungeon() -> void:
	_open_dungeon(0, false, true)


func _open_dungeon(seed: int, replace: bool, resume: bool) -> void:
	var tree := get_tree()
	var result := EmberMapTransition.start_dungeon(tree, _progress(), seed, replace, resume)
	if result.code == OK:
		tree.paused = false
	else:
		_feedback.text = str(result.message)


func _save_dungeon() -> void:
	_feedback.text = "Забег сохранён." if get_tree().current_scene.save_run_checkpoint() \
		else "Не удалось записать безопасную точку. Предыдущая запись сохранена."
	_refresh_location_test_note()


func _restart_dungeon() -> void:
	get_tree().current_scene.request_run_restart()


func _discard_dungeon() -> void:
	var tree := get_tree()
	if _in_dungeon():
		if tree.current_scene.discard_run_and_leave() == OK:
			tree.paused = false
		else:
			_feedback.text = "Не удалось убрать забег из слота или вернуться."
	elif _progress().archive_dungeon_run():
		_feedback.text = "Активный слот подземелья освобождён."
		_refresh_location_test_note()
	else:
		_feedback.text = "Не удалось убрать сохранённый забег."


func _fill_test_destinations() -> void:
	var groups := EmberMapTransition.test_destinations()
	for category: String in groups:
		_test_destinations.add_separator(category)
		var locations: Dictionary = groups[category]
		for map_id: String in locations:
			_test_destinations.add_item(locations[map_id])
			var index := _test_destinations.item_count - 1
			_test_destinations.set_item_metadata(index, map_id)
			_test_destinations.set_item_disabled(index, not ResourceLoader.exists(EmberMapTransition.scene_path(map_id)))


func _visit_test_location() -> void:
	var index := _test_destinations.selected
	if index <= 0 or _test_destinations.is_item_disabled(index):
		return
	var tree := get_tree()
	var map_id := str(_test_destinations.get_item_metadata(index))
	if map_id == EmberMapTransition.DUNGEON_MAP_ID:
		_request_dungeon_start(0)
		return
	if EmberMapTransition.has_dungeon_return(tree):
		_confirm_dungeon_leave(map_id)
		return
	if EmberMapTransition.visit_test_location(tree, _progress(), map_id) == OK:
		tree.paused = false
	else:
		_feedback.text = "Не удалось открыть тестовую локацию."

func _confirm_dungeon_leave(destination := "") -> void:
	_dungeon_leave_destination = destination
	_dungeon_leave_confirmation.popup_centered()


func _return_from_dungeon() -> void:
	var tree := get_tree()
	var result: Error = tree.current_scene.save_run_and_leave(_dungeon_leave_destination)
	if result == OK:
		tree.paused = false
	else:
		_feedback.text = "Не удалось сохранить забег или вернуться. Ты остаёшься в подземелье."


func _leave_dungeon_without_saving() -> void:
	var tree := get_tree()
	if EmberMapTransition.return_from_dungeon(tree, _progress(), _dungeon_leave_destination) == OK:
		tree.paused = false
	else:
		_feedback.text = "Не удалось вернуться. Ты остаёшься в подземелье."


func _restart_test_session() -> void:
	var tree := get_tree()
	if EmberMapTransition.restart_test_session(tree, _progress()) == OK:
		tree.paused = false
	else:
		_feedback.text = "Не удалось начать тест заново."

func _refresh_save_metadata() -> void:
	var state := _progress()
	if state == null or _slot_labels.is_empty():
		return
	var testing := EmberMapTransition.test_mode(state)
	_save_title.visible = not testing
	_quit_button.text = "Закрыть проверку" if testing else "Сохранить и закрыть игру"
	if _in_dungeon() and EmberMapTransition.has_dungeon_return(get_tree()):
		_quit_button.text = "Сохранить забег и закрыть игру"
	for slot in mini(_slot_labels.size(), EmberExploreState.MANUAL_SLOT_COUNT):
		_slot_labels[slot].get_parent().visible = not testing
		if testing:
			continue
		var meta := state.slot_metadata(slot)
		_slot_labels[slot].text = "Слот %d · %s" % [slot + 1, _metadata_text(meta)]
		_slot_load_buttons[slot].disabled = not bool(meta.get("exists", false))
		_slot_delete_buttons[slot].disabled = not bool(meta.get("exists", false))
		_slot_delete_buttons[slot].text = "Удалить?" if _armed_delete_key == "manual_%d" % slot else "Удалить"
	if _autosave_label != null:
		_autosave_label.get_parent().visible = not testing
		if testing:
			return
		var auto_meta := state.autosave_metadata()
		_autosave_label.text = "Автосейв · %s" % _metadata_text(auto_meta)
		_autosave_delete_button.disabled = not bool(auto_meta.get("exists", false))
		_autosave_delete_button.text = "Удалить?" if _armed_delete_key == "autosave" else "Удалить"


func _metadata_text(meta: Dictionary) -> String:
	if not bool(meta.get("exists", false)):
		return "пусто"
	var seconds := maxi(0, roundi(float(meta.get("playtimeSeconds", 0.0))))
	var hours := floori(float(seconds) / 3600.0)
	var minutes := floori(float(seconds % 3600) / 60.0)
	var migration := " · будет обновлён с v1" if bool(meta.get("migrationPending", false)) else ""
	var saved_at := str(meta.get("savedAtText", "")).replace("T", " ")
	if saved_at.length() > 16:
		saved_at = saved_at.left(16)
	return "%s · %02d:%02d · герои %d/%d · %s%s" % [
		str(meta.get("mapId", "локация")),
		hours,
		minutes,
		int(meta.get("aliveCount", 0)),
		int(meta.get("partyCount", 0)),
		saved_at,
		migration,
	]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.physical_keycode != KEY_ESCAPE:
		return
	if is_open():
		close_menu()
		get_viewport().set_input_as_handled()
		return
	if _has_open_blocker():
		return
	open_menu()
	get_viewport().set_input_as_handled()
