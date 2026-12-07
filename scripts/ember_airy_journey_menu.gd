extends Control
## Scene-local menu presentation. The exploration state and existing menu
## services continue to own game commands and persistence.

const Art := preload("res://scripts/ember_storybook_ui.gd")
const Actions := preload("res://scripts/prototypes/ember_combat_action_catalog.gd")
const AbilityMenu := preload("res://scripts/ember_ability_menu.gd")
const AbilityIcon := preload("res://assets/ui/compass/command_icons/skills.svg")
const HudTrial := preload("res://scripts/prototypes/ember_combat_hud_trial.gd")
const TABS := [&"party", &"hero", &"bag", &"equipment", &"abilities"]
const TITLES := {
	&"party": "Отряд", &"hero": "Персонаж", &"bag": "Сумка", &"equipment": "Экипировка",
	&"abilities": "Техники",
	&"system": "Пауза", &"save": "Сохранить игру", &"load": "Загрузить игру",
	&"settings": "Настройки", &"controls": "Управление", &"help": "Справка",
	&"tools": "Карты и инструменты проверки", &"journal": "Журнал заданий",
	&"floor_map": "Карта этажа",
}
const FILTERS := ["Все", "Еда", "Расходники", "Оружие", "Броня", "Аксессуары", "Материалы", "Важное"]
const RESOURCE_COLORS := [Color("40795a"), Color("3b809d"), Color("a47541")]
const STAT_LABELS := {
	"str": "Сила", "mag": "Магия", "def": "Защита", "res": "Сопротивление", "speed": "Скорость",
	"acc": "Точность", "eva": "Уклонение", "crit": "Критический удар",
	"moveRange": "MOVE", "jumpHeight": "Прыжок", "pushResistance": "Устойчивость к толчку",
	"maxHp": "Максимум HP", "maxMp": "Максимум MP", "atk": "Сила оружия",
}
const ELEMENTS := {"water": "Вода", "fire": "Огонь", "cold": "Холод", "air": "Воздух", "earth": "Земля", "lightning": "Разряд"}

var progress: EmberExploreState
var pause_owner: EmberExplorePauseMenu
var journal: EmberQuestJournalUi
var can_open: Callable
var drop_item: Callable
var run_options: Callable
var build_floor_map: Callable
signal script_requested(id: String)
signal input_device_changed(device: String)

var current_page: StringName
var hero_id := ""
var item_id := ""
var slot_id := "weapon"
var candidate_id := ""

var _catalog: Dictionary = {}
var _party: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _history: Array[Dictionary] = []
var _pages: Dictionary[StringName, Control] = {}
var _entry_focus: Dictionary[StringName, Control] = {}
var _tabs: Dictionary[StringName, Button] = {}
var _vested_pause := false
var _refresh_pending := false
var _bindings := {}
var _device := "keyboard"
var _shell: VBoxContainer
var _tab_row: HBoxContainer
var _title: Label
var _location: Label
var _hero_picker: OptionButton
var _body: Control
var _legend: HBoxContainer
var _back_button: Button
var _toast: Label
var _toast_motion: Tween
var _page_motion: Tween
var _dialog: ConfirmationDialog
var _pending_confirm: Callable

var _party_row: HBoxContainer
var _cards: Dictionary = {}
var _hero_art: TextureRect
var _hero_resources: HBoxContainer
var _hero_stats: Array[Label] = []
var _hero_notes: Label
var _ability_page: AbilityMenu

var _category: OptionButton
var _sort: OptionButton
var _bag_list: ItemList
var _bag_signature: Array = []
var _bag_title: Label
var _bag_icon: TextureRect
var _bag_detail: Label
var _bag_action: Button
var _bag_drop: Button
var _recipient: PopupMenu

var _equipment_art: TextureRect
var _slots: Dictionary[String, Button] = {}
var _compatible: OptionButton
var _compatible_ids: Array[String] = []
var _worn_art: TextureRect
var _candidate_art: TextureRect
var _worn_name: Label
var _candidate_name: Label
var _comparison: RichTextLabel
var _equip_button: Button
var _remove_button: Button
var _save_rows: Dictionary[StringName, VBoxContainer] = {}
var _save_signature: Dictionary = {}
var _quit: Button
var _hud_preference_picker: OptionButton
var _floor_map_canvas: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	if is_instance_valid(progress):
		progress.progress_changed.connect(_queue_refresh)
		progress.economy_changed.connect(_queue_refresh)


func is_open() -> bool:
	return _vested_pause and visible


func open_page(page: StringName = &"party") -> bool:
	if not _available():
		return false
	if is_open():
		if current_page != page:
			_show_page(page)
		return true
	if get_tree().paused or (can_open.is_valid() and not can_open.call()):
		return false
	if _shell == null:
		_build()
	if _catalog.is_empty():
		_catalog = progress.menu_item_catalog()
	hero_id = progress.exploration_leader_id
	_history.clear()
	_toast.hide()
	_vested_pause = true
	get_tree().paused = true
	_bindings = Art.bind_modal_pad()
	show()
	_show_page(page, false)
	_shell.modulate.a = 0.6
	create_tween().tween_property(_shell, "modulate:a", 1.0, 0.13)
	return true


func close() -> void:
	if not _vested_pause:
		return
	_vested_pause = false
	if is_instance_valid(_recipient):
		_recipient.hide()
	if is_instance_valid(_dialog):
		_dialog.hide()
	if is_instance_valid(journal):
		journal.close()
	_pending_confirm = Callable()
	Art.release_modal_pad(_bindings)
	hide()
	if get_tree() != null:
		get_tree().paused = false


func _exit_tree() -> void:
	close()


func back() -> void:
	if _history.is_empty():
		close()
		return
	var view: Dictionary = _history.pop_back()
	hero_id = view.hero
	item_id = view.item
	slot_id = view.slot
	candidate_id = view.candidate
	_show_page(view.page, false, false)
	if current_page == &"bag":
		_bag_list.get_v_scroll_bar().set_deferred("value", view.scroll)
	var focus := get_node_or_null(view.focus) as Control
	if is_instance_valid(focus) and focus.is_visible_in_tree() and not (focus is BaseButton and focus.disabled):
		focus.grab_focus.call_deferred()
	else:
		_focus_page()


func _available() -> bool:
	return is_instance_valid(progress) and not progress.combat_party_locked


const FishingControls := preload("res://scripts/ember_fishing_input.gd")
var fishing_controls_enabled := false
var keep_fishing_input: Callable
var _rebinding_fishing := &""
var _fishing_key_rows := {}
var _fishing_bind_note: Label


func _input(event: InputEvent) -> void:
	if keep_fishing_input.is_valid() and keep_fishing_input.call(event): return
	if _capture_fishing_key(event): return
	if not _available():
		return
	if event is InputEventKey and event.pressed and not event.echo and OS.is_debug_build():
		if pause_owner.world_look_open() and event.keycode in [KEY_ESCAPE, KEY_F9]:
			pause_owner.close_world_look()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F9 and _active_popup() == null and (is_open() or (can_open.is_valid() and can_open.call())):
			_open_world_look()
			get_viewport().set_input_as_handled()
			return
	if pause_owner.world_look_open():
		return
	if build_floor_map.is_valid() and event.is_action_pressed(&"dungeon_map_toggle") and not event.is_echo():
		if _active_popup() != null or (is_open() and get_viewport().gui_get_focus_owner() is LineEdit):
			return
		if is_open() and current_page == &"floor_map":
			close()
			get_viewport().set_input_as_handled()
		else:
			_handle_open_input(&"floor_map")
		return
	if is_open() and current_page == &"floor_map" and is_instance_valid(_floor_map_canvas):
		if bool(_floor_map_canvas.call("handle_navigation", event)):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				_set_device("pad")
			elif event is InputEventKey:
				_set_device("keyboard")
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and event.pressed:
		_set_device("pad")
		if _handle_popup(event.button_index in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_B]):
			return
		match event.button_index:
			JOY_BUTTON_START:
				_toggle_system()
			JOY_BUTTON_BACK:
				_toggle_adventure()
			JOY_BUTTON_X:
				_handle_open_input(&"bag")
			JOY_BUTTON_Y:
				_handle_open_input(&"journal")
			JOY_BUTTON_B:
				if is_open():
					back()
					get_viewport().set_input_as_handled()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				if is_open() and current_page in TABS:
					var direction := 1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1
					_show_page(TABS[posmod(TABS.find(current_page) + direction, TABS.size())])
					get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		_set_device("keyboard")
		if _handle_popup(event.physical_keycode == KEY_ESCAPE):
			return
		if is_open() and get_viewport().gui_get_focus_owner() is LineEdit and event.physical_keycode != KEY_ESCAPE:
			return
		match event.physical_keycode:
			KEY_ESCAPE:
				_toggle_system()
			KEY_U:
				_toggle_adventure()
			KEY_BACKSPACE:
				if is_open() and not _history.is_empty():
					back()
					get_viewport().set_input_as_handled()
			KEY_I:
				_handle_open_input(&"bag")
			KEY_Q:
				_handle_open_input(&"journal")
			KEY_F8:
				_handle_open_input(&"tools")
	elif event is InputEventMouseButton and event.pressed:
		_set_device("mouse")


func _handle_open_input(page: StringName) -> void:
	if open_page(page):
		get_viewport().set_input_as_handled()


func _toggle_system() -> void:
	if is_open():
		close()
		get_viewport().set_input_as_handled()
	else:
		_handle_open_input(&"system")


func _toggle_adventure() -> void:
	if is_open() and (current_page in TABS or current_page == &"journal"):
		close()
		get_viewport().set_input_as_handled()
	else:
		_handle_open_input(&"party")


func _handle_popup(cancel: bool) -> bool:
	var popup := _active_popup()
	if popup == null:
		return false
	if cancel:
		_pending_confirm = Callable()
		popup.hide()
		get_viewport().set_input_as_handled()
	return true


func _active_popup() -> Window:
	if is_instance_valid(_dialog) and _dialog.visible:
		return _dialog
	if is_instance_valid(_recipient) and _recipient.visible:
		return _recipient
	var focused := get_viewport().gui_get_focus_owner()
	if focused is OptionButton and focused.get_popup().visible:
		return focused.get_popup()
	return pause_owner.journey_popup() if is_instance_valid(pause_owner) else null


func _show_page(page: StringName, push := true, focus := true) -> void:
	if not _pages.has(page):
		return
	if push and not current_page.is_empty() and current_page != page:
		var current_focus := get_viewport().gui_get_focus_owner()
		_history.append({
			"page": current_page, "hero": hero_id, "item": item_id, "slot": slot_id, "candidate": candidate_id,
			"scroll": _bag_list.get_v_scroll_bar().value,
			"focus": get_path_to(current_focus) if is_instance_valid(current_focus) and is_ancestor_of(current_focus) else NodePath(),
		})
		if _history.size() > 20:
			_history.pop_front()
	if _page_motion != null:
		_page_motion.kill()
	if current_page == &"journal" and page != current_page:
		journal.close()
	current_page = page
	for id in _pages:
		_pages[id].visible = id == page
	_tab_row.visible = page in TABS or page == &"journal"
	for id in _tabs:
		_tabs[id].set_pressed_no_signal(id == page)
	_hero_picker.visible = page in [&"hero", &"equipment", &"abilities"]
	if page == &"tools":
		pause_owner.refresh_journey_tools()
	if page == &"journal":
		journal.open()
	if page == &"floor_map":
		_floor_map_canvas.call_deferred("center_on_party", true)
	_refresh_page()
	_rebuild_legend()
	_pages[page].modulate.a = 0.65
	_page_motion = create_tween()
	_page_motion.tween_property(_pages[page], "modulate:a", 1.0, 0.12)
	if focus:
		_focus_page()


func _focus_page() -> void:
	var focus := _entry_focus.get(current_page) as Control
	if is_instance_valid(focus):
		focus.grab_focus.call_deferred()
	elif _tabs.has(current_page):
		_tabs[current_page].grab_focus.call_deferred()
	else:
		_back_button.grab_focus.call_deferred()


func _queue_refresh() -> void:
	if is_open() and not _refresh_pending:
		_refresh_pending = true
		_refresh_after_command.call_deferred()


func _refresh_after_command() -> void:
	_refresh_pending = false
	if is_open():
		_refresh_page()


func _refresh_page() -> void:
	_party = progress.party_view()
	if _party.is_empty():
		return
	if hero_id not in progress.active_hero_ids:
		hero_id = progress.active_hero_ids[0]
	_rows = EmberEquipment.inventory_views(progress.inventory, _catalog)
	var member := _hero()
	_title.text = str(member.nameRu) if current_page == &"hero" else str(TITLES[current_page])
	if _hero_picker.visible:
		_refresh_hero_picker()
	match current_page:
		&"party":
			_refresh_party()
		&"hero":
			_refresh_hero(member)
		&"bag":
			_refresh_bag()
		&"equipment":
			_refresh_equipment(member)
		&"abilities":
			_ability_page.refresh(member)
		&"save", &"load":
			_refresh_saves(current_page)
		&"system":
			_quit.text = pause_owner.journey_quit_label()
		&"settings":
			_hud_preference_picker.select(_hud_preference_picker.get_item_index(HudTrial.selected(progress)))


func _hero() -> Dictionary:
	for member in _party:
		if member.heroId == hero_id:
			return member
	return {}


func _select_hero(id: String) -> void:
	if id not in progress.active_hero_ids or hero_id == id:
		return
	hero_id = id
	_refresh_page()
	match current_page:
		&"hero": _appear(_hero_art)
		&"equipment": _appear(_equipment_art)


func _refresh_hero_picker() -> void:
	var ids: Array[String] = []
	for index in _hero_picker.item_count:
		ids.append(str(_hero_picker.get_item_metadata(index)))
	if ids != progress.active_hero_ids:
		_hero_picker.clear()
		for member in _party:
			_hero_picker.add_item(str(member.nameRu))
			_hero_picker.set_item_metadata(_hero_picker.item_count - 1, member.heroId)
	_hero_picker.select(progress.active_hero_ids.find(hero_id))


func _set_device(device: String) -> void:
	if _device != device:
		_device = device
		input_device_changed.emit(device)
		if is_open():
			_rebuild_legend()


func _rebuild_legend() -> void:
	_clear(_legend)
	_back_button.text = "←" if not _history.is_empty() else "×"
	_back_button.tooltip_text = "Назад" if not _history.is_empty() else "Продолжить"
	var confirm := "A" if _device == "pad" else ("ЛКМ" if _device == "mouse" else "Enter")
	if current_page == &"floor_map":
		_legend_key("Стик / крестовина" if _device == "pad" else "WASD / ЛКМ", "Панорама")
		_legend_key("LB / RB" if _device == "pad" else "Колесо / − +", "Масштаб")
		_legend_key("Y" if _device == "pad" else "Home", "К отряду")
		_legend_key("L3 / B" if _device == "pad" else "M / Esc", "Закрыть")
		return
	_legend_key(confirm, "Открыть героя" if current_page == &"party" else "Выбрать")
	_legend_key("Menu" if _device == "pad" else "Esc", "Продолжить")
	if not _history.is_empty():
		_legend_key("B" if _device == "pad" else "⌫", "Назад")
	if _device == "pad" and current_page in TABS:
		_legend_key("LB · RB", "Разделы")


func _legend_key(key: String, description: String) -> void:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Art.surface(Color("fff1d7"), Color("cea67a"), 5, 3))
	badge.add_child(_label(key, 13))
	_legend.add_child(badge)
	var title := _label(description, 15, Color("fff0d6"))
	_legend.add_child(title)


func _notify(message: String) -> void:
	if message.is_empty() or not is_open():
		return
	if _toast_motion != null:
		_toast_motion.kill()
	_toast.text = message
	_toast.modulate.a = 0.0
	_toast.show()
	_toast_motion = create_tween()
	_toast_motion.tween_property(_toast, "modulate:a", 1.0, 0.12)
	_toast_motion.tween_interval(2.15)
	_toast_motion.tween_property(_toast, "modulate:a", 0.0, 0.18)
	_toast_motion.tween_callback(_toast.hide)


func _appear(control: Control) -> void:
	if control.has_meta(&"journey_fade"):
		control.get_meta(&"journey_fade").kill()
	control.modulate.a = 0.63
	var motion := control.create_tween()
	control.set_meta(&"journey_fade", motion)
	motion.tween_property(control, "modulate:a", 1.0, 0.12)


func _confirm_action(title: String, text: String, caption: String, action: Callable) -> void:
	_pending_confirm = action
	_dialog.title = title
	_dialog.dialog_text = text
	_dialog.ok_button_text = caption
	_dialog.popup_centered_clamped(Vector2i(420, 160), 0.85)
	_dialog.get_cancel_button().grab_focus.call_deferred()


func _run_confirmation() -> void:
	var action := _pending_confirm
	_pending_confirm = Callable()
	if action.is_valid() and _available() and is_open():
		action.call()


func _build() -> void:
	theme = Art.theme_resource()
	var scenery := _texture(Art.journey_art("background"))
	add_child(scenery)
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scenery.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_bottom", 8)
	_shell = _column(margin, 5)
	var mast := HBoxContainer.new()
	_shell.add_child(mast)
	var logo := _label("E M B E R", 19)
	Art.heading(logo, 19, Art.JOURNEY_INK)
	mast.add_child(logo)
	var messages := CenterContainer.new()
	messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	messages.custom_minimum_size.y = 31
	messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mast.add_child(messages)
	_toast = _label("", 16, Color("fff0d6"))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_stylebox_override("normal", Art.surface(Color("4a3e57f5"), Color("bb935d"), 9, 3))
	messages.add_child(_toast)
	_toast.hide()
	_location = _label(pause_owner.journey_location(), 15)
	mast.add_child(_location)
	_tab_row = HBoxContainer.new()
	_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_row.add_theme_constant_override("separation", 13)
	_shell.add_child(_tab_row)
	for index in TABS.size():
		var id: StringName = TABS[index]
		var tab := _button(_tab_row, str(TITLES[id]), _show_page.bind(id), &"JourneyTab")
		tab.name = "JourneyTab_%s" % id
		tab.toggle_mode = true
		tab.icon = Art.journey_tab_icon(index) if id != &"abilities" else AbilityIcon
		if id == &"abilities":
			for state in ["normal", "pressed", "hover", "focus"]:
				tab.add_theme_color_override("icon_%s_color" % state, Color("a88553"))
		tab.add_theme_constant_override("icon_max_width", 45)
		tab.add_theme_font_size_override("font_size", 21)
		_tabs[id] = tab
	var header := HBoxContainer.new()
	_shell.add_child(header)
	_title = _label("", 34)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Art.heading(_title, 34, Art.JOURNEY_INK)
	header.add_child(_title)
	_hero_picker = OptionButton.new()
	_hero_picker.name = "JourneyHero"
	_hero_picker.tooltip_text = "Герой для просмотра"
	_hero_picker.custom_minimum_size.x = 130
	_hero_picker.item_selected.connect(func(index: int): _select_hero(str(_hero_picker.get_item_metadata(index))))
	header.add_child(_hero_picker)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shell.add_child(_body)
	_build_party()
	_build_hero()
	_build_bag()
	_build_equipment()
	_ability_page = AbilityMenu.new()
	_ability_page.name = "JourneyAbilities"
	_ability_page.progress = progress
	_register_page(&"abilities", _ability_page)
	_entry_focus[&"abilities"] = _ability_page.entries
	_build_system()
	_build_tools()
	_build_journal()
	if build_floor_map.is_valid():
		var map: Dictionary = build_floor_map.call()
		_floor_map_canvas = map.canvas
		_register_page(&"floor_map", map.page)
		_entry_focus[&"floor_map"] = map.focus
	var lower := CenterContainer.new()
	_shell.add_child(lower)
	var footer := _row(lower, 10)
	_back_button = _button(footer, "Продолжить", back)
	_back_button.name = "JourneyBack"
	var legend_plate := PanelContainer.new()
	legend_plate.add_theme_stylebox_override("panel", Art.surface(Color("4a3e57ef"), Color("bb935d"), 16, 5))
	footer.add_child(legend_plate)
	_legend = HBoxContainer.new()
	_legend.add_theme_constant_override("separation", 7)
	legend_plate.add_child(_legend)
	_dialog = ConfirmationDialog.new()
	_dialog.cancel_button_text = "Остаться"
	_dialog.confirmed.connect(_run_confirmation)
	add_child(_dialog)


func _register_page(id: StringName, control: Control) -> void:
	control.name = "JourneyPage_%s" % id
	_body.add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.hide()
	_pages[id] = control


func _column(parent: Node, gap := 8) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box


func _row(parent: Node, gap := 12) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box


func _label(words: String, font_size := 17, color := Art.JOURNEY_INK) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _prose(parent: Node, words: String, font_size := 16) -> Label:
	var label := _label(words, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _texture(texture: Texture2D = null) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


func _button(parent: Node, caption: String, command: Callable, type := &"JourneyQuiet") -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = type
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(command)
	parent.add_child(button)
	return button


func _scroll(parent: Node) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	return scroll


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _build_party() -> void:
	_party_row = HBoxContainer.new()
	_party_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_party_row.add_theme_constant_override("separation", 20)
	_register_page(&"party", _party_row)


func _refresh_party() -> void:
	var rebuilt := _cards.keys() != progress.active_hero_ids
	var current_focus := get_viewport().gui_get_focus_owner()
	var restore_focus := current_focus == null or _party_row.is_ancestor_of(current_focus)
	if rebuilt:
		_clear(_party_row)
		_cards.clear()
		for member in _party:
			_add_party_card(member)
	for member in _party:
		var card: Dictionary = _cards[member.heroId]
		card.title.text = str(member.nameRu)
		card.level.text = "Уровень %d" % int(member.level)
		_update_resources(card.resources, member)
		var weapon := _item_name(str(member.equipment.get("weapon", "")))
		card.weapon.text = weapon if not weapon.is_empty() else "Без оружия"
		var is_down := int(member.hp) <= 0
		card.portrait.modulate = Color(0.61, 0.59, 0.66) if is_down else Color.WHITE
		card.status.text = "Без сознания" if is_down else ""
	_entry_focus[&"party"] = _cards[hero_id].button
	if rebuilt and restore_focus:
		_focus_page()


func _add_party_card(member: Dictionary) -> void:
	var id := str(member.heroId)
	var button := _button(_party_row, "", _open_hero.bind(id))
	button.name = "JourneyInspect_%s" % id
	button.tooltip_text = "Открыть персонажа · " + str(member.nameRu)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if _party.size() == 1:
		button.custom_minimum_size.x = 420
	else:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := _column(button, 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 4)
	var portrait := _texture(Art.journey_portrait(id))
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(portrait)
	var plaque := PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := Art.surface(Color("fff3dbce"), Color("a97d4a75"), 8, 8)
	var focus := Art.surface(Color("edf6e9"), Art.FOCUS, 8, 8, 2)
	var hover := Art.surface(Color("fff6dfed"), Art.GOLD, 8, 8)
	plaque.add_theme_stylebox_override("panel", paper)
	var update_plaque := func() -> void:
		plaque.add_theme_stylebox_override("panel", focus if button.has_focus() else (hover if button.is_hovered() else paper))
	button.focus_entered.connect(update_plaque)
	button.focus_exited.connect(update_plaque)
	button.mouse_entered.connect(update_plaque)
	button.mouse_exited.connect(update_plaque)
	column.add_child(plaque)
	var info := _column(plaque, 4)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var heading := _row(info, 4)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("", 26)
	Art.heading(title, 26, Art.JOURNEY_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var level := _label("", 14)
	heading.add_child(level)
	var resources := _make_resources(info)
	var line := _row(info, 4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var weapon := _label("", 14)
	weapon.clip_text = true
	weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(weapon)
	var status := _label("", 14, Color("934851"))
	line.add_child(status)
	var note := _label("Временный силуэт" if id in ["orik", "sena"] else "", 12, Color("685463"))
	info.add_child(note)
	_cards[id] = {"button": button, "title": title, "level": level, "resources": resources,
		"weapon": weapon, "status": status, "portrait": portrait}


func _open_hero(id: String) -> void:
	_show_page(&"hero")
	_select_hero(id)


func _make_resources(parent: Node) -> HBoxContainer:
	var row := _row(parent, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in RESOURCE_COLORS.size():
		var stat := _column(row, 2)
		stat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stat.add_child(_label("", 14))
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 5
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("fill", Art.surface(RESOURCE_COLORS[index], Color.TRANSPARENT, 3))
		stat.add_child(bar)
	return row


func _update_resources(row: HBoxContainer, member: Dictionary) -> void:
	var limits := [int(member.maxHp), int(member.maxMp), EmberPartyState.xp_to_next(int(member.level))]
	var values := [int(member.hp), int(member.mp), int(member.xp)]
	for index in limits.size():
		var column := row.get_child(index)
		var title := column.get_child(0) as Label
		title.text = "%s %s" % [["HP", "MP", "XP"][index], "%d / %d" % [values[index], limits[index]] if limits[index] > 0 else "—"]
		var bar := column.get_child(1) as ProgressBar
		bar.max_value = maxi(1, limits[index])
		if int(bar.get_meta(&"journey_value", -1)) == values[index]:
			continue
		if bar.has_meta(&"journey_motion"):
			bar.get_meta(&"journey_motion").kill()
		if bar.has_meta(&"journey_value") and bar.is_visible_in_tree():
			var motion := bar.create_tween()
			bar.set_meta(&"journey_motion", motion)
			motion.tween_property(bar, "value", float(values[index]), 0.16)
		else:
			bar.value = values[index]
		bar.set_meta(&"journey_value", values[index])


func _build_hero() -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 22)
	_register_page(&"hero", line)
	_hero_art = _texture()
	_hero_art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_hero_art)
	var scroll := _scroll(line)
	scroll.size_flags_stretch_ratio = 1.38
	var details := _column(scroll, 8)
	_hero_resources = _make_resources(details)
	for title in ["Основные", "Боевые", "Пространство"]:
		var group := _label(title, 23)
		Art.heading(group, 23, Art.JOURNEY_INK)
		details.add_child(group)
		_hero_stats.append(_prose(details, "", 17))
	_hero_notes = _prose(details, "", 15)
	var actions := _row(details)
	_entry_focus[&"hero"] = _button(actions, "Экипировка", _show_page.bind(&"equipment"))
	_button(actions, "Сумка", _show_page.bind(&"bag"))


func _refresh_hero(member: Dictionary) -> void:
	_hero_art.texture = Art.journey_portrait(hero_id)
	_update_resources(_hero_resources, member)
	var groups := [
		["str", "mag", "def", "res", "speed", "luck"], ["atk", "acc", "eva", "crit"],
		["moveRange", "jumpHeight", "pushResistance"],
	]
	for index in groups.size():
		var parts: Array[String] = []
		for stat in groups[index]:
			if member.has(stat):
				var caption := str(STAT_LABELS.get(stat, "Удача"))
				var unit := "%" if stat in ["acc", "eva", "crit"] else ""
				parts.append("%s %d%s" % [caption, int(member[stat]), unit])
		_hero_stats[index].text = "   ·   ".join(parts)
	var elements: Array[String] = []
	for element in member.get("resistances", {}):
		var amount := int(member.resistances[element])
		if amount != 0:
			elements.append("%s %+d%%" % [ELEMENTS.get(element, element), amount])
	var skills: Array[String] = []
	var unit := EmberPartyState.unit_definition(hero_id)
	for id in unit.get("actions", []):
		var definition := Actions.resource(str(id))
		if definition != null:
			skills.append(definition.display_name)
	var notes: Array[String] = ["Уровень %d" % int(member.level)]
	if not elements.is_empty():
		notes.append("Стихии · " + ", ".join(elements))
	if not skills.is_empty():
		notes.append("Способности · " + ", ".join(skills))
	var equipped: Array[String] = []
	for slot in EmberEquipment.SLOTS:
		var caption := _item_name(str(member.equipment.get(slot, "")))
		if not caption.is_empty():
			equipped.append(caption)
	if not equipped.is_empty():
		notes.append("Надето · " + ", ".join(equipped))
	if int(member.hp) <= 0:
		notes.append("Без сознания")
	if hero_id in ["orik", "sena"]:
		notes.append("Временный силуэт")
	_hero_notes.text = "\n".join(notes)


func _item_name(id: String) -> String:
	if id.is_empty() or id == "<null>":
		return ""
	return str(_catalog.get(id, {}).get("nameRu", id))


func _build_bag() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	_register_page(&"bag", columns)
	var left := _column(columns)
	left.size_flags_stretch_ratio = 1.65
	var toolbar := _row(left)
	_category = _picker(toolbar, "JourneyCategory", FILTERS)
	_sort = _picker(toolbar, "JourneySort", ["По названию", "По количеству", "По типу"])
	_category.item_selected.connect(func(_value: int): _refresh_bag())
	_sort.item_selected.connect(func(_value: int): _refresh_bag())
	_bag_list = ItemList.new()
	_bag_list.name = "JourneyItems"
	_bag_list.theme_type_variation = &"JourneyGrid"
	_bag_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bag_list.fixed_icon_size = Vector2i(79, 79)
	_bag_list.icon_mode = ItemList.ICON_MODE_TOP
	_bag_list.fixed_column_width = 165
	_bag_list.max_columns = 4
	_bag_list.max_text_lines = 2
	_bag_list.item_selected.connect(_select_bag_item)
	_bag_list.item_activated.connect(func(index: int):
		_select_bag_item(index)
		if not _bag_action.disabled:
			_activate_bag_item())
	left.add_child(_bag_list)
	_entry_focus[&"bag"] = _bag_list
	var right := _column(columns)
	var detail_scroll := _scroll(right)
	var detail := _column(detail_scroll, 8)
	_bag_icon = _texture()
	_bag_icon.custom_minimum_size.y = 153
	detail.add_child(_bag_icon)
	_bag_title = _prose(detail, "", 26)
	Art.heading(_bag_title, 26, Art.JOURNEY_INK)
	_bag_detail = _prose(detail, "", 16)
	var actions := _row(right, 7)
	_bag_action = _button(actions, "Выбрать предмет", _activate_bag_item, &"JourneyPrimary")
	_bag_action.name = "JourneyItemAction"
	_bag_drop = _button(actions, "Положить рядом", _confirm_drop)
	_recipient = PopupMenu.new()
	_recipient.name = "JourneyRecipients"
	_recipient.id_pressed.connect(_use_on_recipient)
	add_child(_recipient)


func _picker(parent: Node, id: String, choices: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = id
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice in choices:
		picker.add_item(str(choice))
	parent.add_child(picker)
	return picker


func _category_of(row: Dictionary) -> int:
	var detail: Dictionary = _catalog.get(row.itemId, {})
	var tags: Array = detail.get("tags", [])
	if "food" in tags or "fruit" in tags or str(row.itemId) == "nut_flatbread":
		return 1
	match str(row.kind):
		"consumable": return 2
		"weapon_jrpg", "weapon_arena": return 3
		"armor", "shoes": return 4
		"accessory": return 5
		"key", "quest": return 7
	return 6


func _refresh_bag() -> void:
	var filtered := _rows.filter(func(row: Dictionary) -> bool:
		return _category.selected <= 0 or _category.selected == _category_of(row))
	match _sort.selected:
		1: filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.count > b.count if a.count != b.count else a.nameRu.naturalnocasecmp_to(b.nameRu) < 0)
		2: filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _category_of(a) < _category_of(b) if _category_of(a) != _category_of(b) else a.nameRu.naturalnocasecmp_to(b.nameRu) < 0)
	var signature := filtered.map(func(row: Dictionary): return [row.itemId, row.count])
	if signature != _bag_signature:
		var scroll := _bag_list.get_v_scroll_bar().value
		_bag_signature = signature
		_bag_list.clear()
		for row in filtered:
			var index := _bag_list.add_item("%s ×%d" % [row.nameRu, row.count], Art.journey_item_icon(row.itemId, row.kind))
			_bag_list.set_item_metadata(index, row.itemId)
			_bag_list.set_item_tooltip(index, "%s · %d" % [row.nameRu, row.count])
		_bag_list.get_v_scroll_bar().set_deferred("value", scroll)
	var selected := -1
	for index in _bag_list.item_count:
		if str(_bag_list.get_item_metadata(index)) == item_id:
			selected = index
			break
	if selected < 0 and _bag_list.item_count > 0:
		selected = 0
	if selected >= 0:
		_bag_list.select(selected)
		item_id = str(_bag_list.get_item_metadata(selected))
	else:
		item_id = ""
	_update_item_detail()


func _select_bag_item(index: int) -> void:
	item_id = str(_bag_list.get_item_metadata(index))
	_update_item_detail()
	_appear(_bag_icon)
	_appear(_bag_detail)


func _selected_bag_row() -> Dictionary:
	for row in _rows:
		if row.itemId == item_id:
			return row
	return {}


func _update_item_detail() -> void:
	var row := _selected_bag_row()
	_bag_action.disabled = true
	_bag_drop.visible = false
	if row.is_empty():
		_bag_title.text = "Здесь пока пусто"
		_bag_icon.texture = null
		_bag_detail.text = ""
		_bag_action.text = "Выбрать предмет"
		return
	var item: Dictionary = _catalog.get(item_id, {})
	_bag_title.text = str(row.nameRu)
	_bag_icon.texture = Art.journey_item_icon(item_id, row.kind)
	var lines: Array[String] = ["%s · В сумке %d" % [FILTERS[_category_of(row)], int(row.count)]]
	if not str(item.get("notesRu", "")).is_empty():
		lines.append(str(item.notesRu))
	for key in ["hpRestore", "mpRestore", "reviveHp"]:
		var amount := int(item.get(key, 0))
		if amount > 0:
			var label := "HP" if key == "hpRestore" else ("MP" if key == "mpRestore" else "HP при возрождении")
			lines.append("+%d %s" % [amount, label])
	var caption := "Нет действия"
	if bool(row.canEquip):
		caption = "Сравнить с надетым"
		if not EmberPartyState.equipment_allowed(item, hero_id):
			lines.append("Этому герою предмет не подходит. В сравнении можно сменить героя.")
	elif bool(row.canUse):
		caption = "Выбрать получателя"
	elif not item.get("openContents", {}).is_empty():
		caption = "Открыть"
	elif not str(item.get("useScriptId", "")).is_empty():
		caption = "Использовать"
	elif item.get("useIn", "") == "combat":
		lines.append("Можно использовать в бою.")
	else:
		lines.append("У предмета нет прямого действия в исследовании.")
	_bag_action.text = caption
	_bag_action.disabled = caption == "Нет действия"
	_bag_drop.visible = drop_item.is_valid() and not str(item.get("worldScene", "")).is_empty()
	_bag_detail.text = "\n\n".join(lines)


func _activate_bag_item() -> void:
	if not _available():
		return
	var row := _selected_bag_row()
	if row.is_empty() or int(progress.inventory.get(item_id, 0)) <= 0:
		return
	var item: Dictionary = _catalog.get(item_id, {})
	if bool(row.canEquip):
		var slot := EmberEquipment.slot_for_item(item)
		_show_page(&"equipment")
		slot_id = slot
		candidate_id = item_id
		_refresh_equipment(_hero())
	elif bool(row.canUse):
		_open_recipients(item)
	elif not item.get("openContents", {}).is_empty():
		var result := progress.open_container(item_id)
		_notify("Содержимое перенесено в сумку" if result.ok else "Не удалось открыть. Предмет остался в сумке.")
	elif not str(item.get("useScriptId", "")).is_empty():
		var script_id := str(item.useScriptId)
		close()
		script_requested.emit(script_id)


func _open_recipients(item: Dictionary) -> void:
	_recipient.clear()
	var useful_target := -1
	var lesson: Dictionary = item.get("teachesAbility", {})
	for member in _party:
		var revive := int(item.get("reviveHp", 0))
		var hp_gain := mini(int(member.maxHp) - int(member.hp), int(item.get("hpRestore", 0)))
		var mp_gain := mini(int(member.maxMp) - int(member.mp), int(item.get("mpRestore", 0)))
		var alive := int(member.hp) > 0
		var caption := "%s · %d/%d HP · %d/%d MP" % [member.nameRu, member.hp, member.maxHp, member.mp, member.maxMp]
		if revive > 0:
			caption += " · " + ("Уже в сознании" if alive else "Восстановить сознание")
		else:
			caption += " · " + ("+%d HP, +%d MP" % [hp_gain, mp_gain] if hp_gain > 0 or mp_gain > 0 else "Нет эффекта")
		var index := _recipient.item_count
		if not lesson.is_empty():
			var reason := progress.ability_learning_reason(member.heroId, str(lesson.kind), str(lesson.id))
			caption = "%s · %s" % [member.nameRu, "Изучить технику" if reason.is_empty() else reason]
			if useful_target < 0 and reason.is_empty():
				useful_target = index
			_recipient.add_item(caption, index)
			_recipient.set_item_metadata(index, {"hero": member.heroId, "item": item_id})
			_recipient.set_item_disabled(index, not reason.is_empty())
			continue
		if useful_target < 0 and ((not alive if revive > 0 else hp_gain > 0 or mp_gain > 0)):
			useful_target = index
		_recipient.add_item(caption, index)
		_recipient.set_item_metadata(index, {"hero": member.heroId, "item": item_id})
		_recipient.set_item_disabled(index, revive > 0 and alive)
	_recipient.popup_centered_clamped(Vector2i(440, 0), 0.9)
	_recipient.set_focused_item(maxi(0, useful_target))


func _use_on_recipient(index: int) -> void:
	if not _available() or not is_open() or index < 0 or index >= _recipient.item_count:
		return
	var target: Dictionary = _recipient.get_item_metadata(index)
	var result := progress.use_item_on_member(str(target.hero), str(target.item))
	var gained: Array[String] = []
	if int(result.get("gained", 0)) > 0:
		gained.append("+%d HP" % int(result.gained))
	if int(result.get("gainedMp", 0)) > 0:
		gained.append("+%d MP" % int(result.gainedMp))
	var message := "Нет эффекта" if gained.is_empty() else " · ".join(gained)
	if result.has("learned"):
		var definition := Actions.definition(str(result.learned)) if result.kind == "active" else AbilityMenu.Abilities.passive(str(result.learned))
		message = "Изучено · " + str(definition.get("name", result.learned))
	if not result.ok:
		message = str(result.get("message", EmberEquipment.failure_ru(str(result.reason))))
	_notify(message)
	_refresh_page()
	_bag_list.grab_focus.call_deferred()


func _confirm_drop() -> void:
	if drop_item.is_valid() and not item_id.is_empty():
		_confirm_action("Положить предмет рядом?", _item_name(item_id), "Положить", _drop_now.bind(item_id))


func _drop_now(id: String) -> void:
	_notify(str(drop_item.call(id)))
	_refresh_page()


func _build_equipment() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 13)
	_register_page(&"equipment", columns)
	var left := _column(columns, 6)
	left.size_flags_stretch_ratio = 0.79
	var slot_title := _label("Снаряжение", 23)
	Art.heading(slot_title, 23, Art.JOURNEY_INK)
	left.add_child(slot_title)
	for slot in EmberEquipment.SLOTS:
		var button := _button(left, "", _select_slot.bind(slot))
		button.name = "JourneySlot_%s" % slot
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		_slots[slot] = button
	_entry_focus[&"equipment"] = _slots["weapon"]
	_equipment_art = _texture()
	_equipment_art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equipment_art.custom_minimum_size.x = 130
	columns.add_child(_equipment_art)
	var right := _column(columns, 7)
	right.size_flags_stretch_ratio = 1.32
	var compare_title := _label("Сравнение снаряжения", 24)
	Art.heading(compare_title, 24, Art.JOURNEY_INK)
	right.add_child(compare_title)
	_compatible = _picker(right, "JourneyCompatible", [])
	_compatible.item_selected.connect(func(index: int):
		candidate_id = str(_compatible.get_item_metadata(index))
		_refresh_equipment(_hero()))
	var items := _row(right, 15)
	var worn := _column(items, 2)
	var next := _column(items, 2)
	_prose(worn, "Надето", 15)
	_prose(next, "Из сумки", 15)
	_worn_art = _texture()
	_candidate_art = _texture()
	_worn_art.custom_minimum_size.y = 95
	_candidate_art.custom_minimum_size.y = 95
	worn.add_child(_worn_art)
	next.add_child(_candidate_art)
	_worn_name = _prose(worn, "", 16)
	_candidate_name = _prose(next, "", 16)
	_comparison = RichTextLabel.new()
	_comparison.name = "JourneyComparison"
	_comparison.bbcode_enabled = true
	_comparison.add_theme_color_override("default_color", Art.JOURNEY_INK)
	_comparison.add_theme_font_size_override("normal_font_size", 16)
	_comparison.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comparison.mouse_filter = Control.MOUSE_FILTER_PASS
	right.add_child(_comparison)
	var buttons := _row(right, 6)
	_equip_button = _button(buttons, "Надеть", _apply_equipment, &"JourneyPrimary")
	_equip_button.name = "JourneyEquip"
	_remove_button = _button(buttons, "Снять", _take_off)
	_remove_button.name = "JourneyUnequip"


func _select_slot(slot: String) -> void:
	slot_id = slot
	candidate_id = ""
	_refresh_equipment(_hero())


func _refresh_equipment(member: Dictionary) -> void:
	_equipment_art.texture = Art.journey_portrait(hero_id)
	_entry_focus[&"equipment"] = _slots[slot_id]
	for slot in _slots:
		var button := _slots[slot]
		var worn_name := _item_name(str(member.equipment.get(slot, "")))
		button.text = "%s · %s" % [EmberEquipment.SLOT_LABELS[slot], worn_name if not worn_name.is_empty() else "Пусто"]
		button.tooltip_text = button.text
		button.set_pressed_no_signal(slot == slot_id)
	var ids: Array[String] = []
	for row in _rows:
		var item: Dictionary = _catalog.get(row.itemId, {})
		if slot_id in EmberEquipment.slots_for_item(item) and EmberPartyState.equipment_allowed(item, hero_id):
			ids.append(str(row.itemId))
	if candidate_id.is_empty() and not ids.is_empty():
		candidate_id = ids[0]
	if not candidate_id.is_empty() and candidate_id not in ids:
		var requested: Dictionary = _catalog.get(candidate_id, {})
		if slot_id in EmberEquipment.slots_for_item(requested):
			ids.push_front(candidate_id)
		else:
			candidate_id = ids[0] if not ids.is_empty() else ""
	if ids != _compatible_ids or _compatible.item_count == 0:
		_compatible_ids = ids
		_compatible.clear()
		for id in ids:
			var allowed := EmberPartyState.equipment_allowed(_catalog[id], hero_id)
			_compatible.add_item(_item_name(id) + ("" if allowed else " · не подходит"))
			_compatible.set_item_metadata(_compatible.item_count - 1, id)
		if ids.is_empty():
			_compatible.add_item("В сумке нет подходящих вещей")
	else:
		for index in ids.size():
			var id := ids[index]
			var allowed := EmberPartyState.equipment_allowed(_catalog[id], hero_id)
			_compatible.set_item_text(index, _item_name(id) + ("" if allowed else " · не подходит"))
	_compatible.disabled = ids.is_empty()
	_compatible.select(maxi(0, ids.find(candidate_id)))
	var worn := str(member.equipment.get(slot_id, "")) if member.equipment.get(slot_id) != null else ""
	_worn_name.text = "Пусто" if worn.is_empty() else _item_name(worn)
	_candidate_name.text = _item_name(candidate_id)
	_worn_art.texture = _equipment_icon(worn)
	_candidate_art.texture = _equipment_icon(candidate_id)
	var preview := _equipment_preview(member)
	_comparison.text = _equipment_delta(member, preview.after) if preview.ok else preview.reason
	_equip_button.text = "Надеть" if worn.is_empty() else "Заменить"
	_equip_button.disabled = not preview.ok
	_equip_button.tooltip_text = "" if preview.ok else preview.reason
	_remove_button.disabled = worn.is_empty()


func _equipment_icon(id: String) -> Texture2D:
	if id.is_empty():
		return null
	return Art.journey_item_icon(id, str(_catalog.get(id, {}).get("kind", "")))


func _equipment_preview(member: Dictionary) -> Dictionary:
	if candidate_id.is_empty():
		return {"ok": false, "reason": "Выбери вещь для сравнения."}
	var item: Dictionary = _catalog.get(candidate_id, {})
	if not EmberPartyState.equipment_allowed(item, hero_id):
		return {"ok": false, "reason": "Этот предмет не подходит выбранному герою."}
	var result := EmberEquipment.equip(progress.inventory, member.equipment, candidate_id, _catalog, slot_id)
	if not result.ok:
		return {"ok": false, "reason": EmberEquipment.failure_ru(str(result.reason))}
	var next := member.duplicate(true)
	next["equipment"] = result.equipment
	return {"ok": true, "after": EmberPartyState.derived_stats(hero_id, next, _catalog)}


func _equipment_delta(before: Dictionary, after: Dictionary) -> String:
	var lines: Array[String] = []
	for stat in STAT_LABELS:
		if not before.has(stat) or not after.has(stat):
			continue
		var delta := int(after[stat]) - int(before[stat])
		if not delta == 0:
			var color := "#2d6948" if delta > 0 else "#993f49"
			lines.append("%s   %d → %d   [color=%s](%+d)[/color]" % [STAT_LABELS[stat], before[stat], after[stat], color, delta])
	return "Характеристики не меняются." if lines.is_empty() else "\n".join(lines)


func _apply_equipment() -> void:
	if not _available():
		return
	var live := progress.party_member_view(hero_id)
	if live.is_empty():
		return
	var preview := _equipment_preview(live)
	if not preview.ok:
		_notify(preview.reason)
		return
	var result := progress.equip_item_for_member(hero_id, candidate_id, slot_id)
	if result.ok:
		_notify("Экипировка обновлена")
		candidate_id = ""
	else:
		_notify(EmberEquipment.failure_ru(str(result.reason)))
	_refresh_page()


func _take_off() -> void:
	if _available():
		var result := progress.unequip_slot_for_member(hero_id, slot_id)
		_notify("Предмет возвращён в сумку" if result.ok else EmberEquipment.failure_ru(str(result.reason)))
		_refresh_page()


func _build_system() -> void:
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 25)
	_register_page(&"system", page)
	var left := _column(page, 11)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	var resume := _button(left, "Продолжить путешествие", close, &"JourneyPrimary")
	_entry_focus[&"system"] = resume
	var choices := GridContainer.new()
	choices.columns = 2
	choices.add_theme_constant_override("h_separation", 10)
	choices.add_theme_constant_override("v_separation", 9)
	left.add_child(choices)
	for id in [&"save", &"load", &"settings", &"controls", &"help", &"party"]:
		var button := _button(choices, TITLES[id], _show_page.bind(id))
		button.name = "JourneyGo_%s" % id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(left, "Карты · инструменты проверки", _show_page.bind(&"tools")).name = "JourneyMaps"
	if build_floor_map.is_valid():
		_button(left, "Карта этажа", _show_page.bind(&"floor_map")).name = "JourneyFloorMap"
	_quit = _button(left, "Закрыть игру", _confirm_quit)
	var island_art := load("res://assets/ui/storybook/island-journal.png") as Texture2D
	var island := _texture(island_art)
	island.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	island.size_flags_stretch_ratio = 1.35
	page.add_child(island)
	for id in [&"save", &"load"]:
		var wrapper := VBoxContainer.new()
		_register_page(id, wrapper)
		_save_rows[id] = _column(_scroll(wrapper), 10)
	_build_settings()
	_build_reference(&"controls", [
		["Исследование", "WASD — движение · Tab — смена лидера · F — взаимодействие · ПКМ — камера"],
		["Игровые меню", "U — отряд · I — сумка · Q — журнал · Esc — пауза · F8 — инструменты проверки"],
		["Клавиатура и мышь", "Стрелки и Tab — фокус · Enter или ЛКМ — выбор · Backspace — назад · Esc — вернуться в игру"],
		["Геймпад", "Menu — пауза / игра · View — отряд · крестовина — фокус · A — выбрать · B — назад · LB/RB — вкладки"],
	])
	if fishing_controls_enabled: _add_fishing_controls()
	_build_reference(&"help", [
		["Отряд", "Выбранный здесь герой открывает свои характеристики и экипировку. Лидер в мире остаётся прежним."],
		["Сумка", "Расходник предложит выбрать получателя. Вещи с указанием слота можно сравнить с надетыми."],
		["Продолжение игры", "Сюжетные сохранения и слот подземелья доступны отдельно. Действия с забегом находятся в разделе «Карты»."],
	])


func _confirm_quit() -> void:
	var caption := pause_owner.journey_quit_label()
	_confirm_action("Закрыть Ember?", caption + "?", "Закрыть", func() -> void:
		_notify(pause_owner.journey_quit()))


func _build_reference(id: StringName, sections: Array) -> void:
	var wrapper := VBoxContainer.new()
	_register_page(id, wrapper)
	var copy := _column(_scroll(wrapper), 11)
	for section: Array in sections:
		Art.heading(_prose(copy, section[0], 24), 24, Art.JOURNEY_INK)
		_prose(copy, section[1], 17)


func _add_fishing_controls() -> void:
	var wrapper: Control = _pages[&"controls"]
	var copy := wrapper.get_child(0).get_child(0) as VBoxContainer
	Art.heading(_prose(copy, "Рыбалка", 24), 24, Art.JOURNEY_INK)
	_prose(copy, "Стрелки и левый стик управляют усилием. На геймпаде крестовина вверх берёт удочку, A забрасывает и подсекает, B отменяет.", 16)
	_fishing_bind_note = _prose(copy, "", 14)
	for id: StringName in FishingControls.DEFAULTS:
		var button := Button.new()
		button.text = FishingControls.key_name(id)
		button.pressed.connect(func() -> void:
			_rebinding_fishing = id
			_fishing_bind_note.text = "Нажмите новую клавишу. Esc отменяет назначение.")
		_fishing_key_rows[id] = button
		_setting_row(copy, FishingControls.LABELS[id], button)


func _capture_fishing_key(event: InputEvent) -> bool:
	if not is_open() or current_page != &"controls":
		_rebinding_fishing = &""
		return false
	if _rebinding_fishing == &"" or not event is InputEventKey or not event.pressed or event.echo: return false
	var action := _rebinding_fishing
	_rebinding_fishing = &""
	if event.physical_keycode != KEY_ESCAPE:
		_fishing_bind_note.text = FishingControls.set_key(action, event.physical_keycode)
		_fishing_key_rows[action].text = FishingControls.key_name(action)
	else:
		_fishing_bind_note.text = ""
	get_viewport().set_input_as_handled()
	return true


func _build_settings() -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	_register_page(&"settings", page)
	var scale := OptionButton.new()
	scale.name = "JourneyUiScale"
	scale.add_item("100%")
	scale.add_item("125%")
	scale.select(1 if get_tree().root.content_scale_factor > 1.1 else 0)
	scale.item_selected.connect(func(index: int) -> void:
		var factor := 1.25 if index == 1 else 1.0
		if progress.set_ui_preference("scale", factor) == OK:
			get_tree().root.content_scale_factor = factor
		else:
			scale.select(1 if get_tree().root.content_scale_factor > 1.1 else 0)
			_notify("Не удалось сохранить масштаб."))
	_setting_row(page, "Масштаб интерфейса", scale)
	_entry_focus[&"settings"] = scale
	var window := OptionButton.new()
	window.add_item("В окне")
	window.add_item("На весь экран")
	window.select(1 if get_tree().root.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else 0)
	window.item_selected.connect(func(index: int) -> void:
		get_tree().root.mode = Window.MODE_FULLSCREEN if index == 1 else Window.MODE_WINDOWED)
	_setting_row(page, "Режим экрана", window)
	var volume := HSlider.new()
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	volume.value_changed.connect(func(value: float) -> void:
		AudioServer.set_bus_mute(0, is_zero_approx(value))
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value, 0.001))))
	_setting_row(page, "Общая громкость", volume)
	var hud := OptionButton.new()
	_hud_preference_picker = hud
	hud.name = "JourneyCombatHud"
	HudTrial.fill_picker(hud, HudTrial.selected(progress))
	hud.item_selected.connect(func(index: int) -> void:
		if HudTrial.store(progress, hud.get_item_id(index)) != OK:
			hud.select(hud.get_item_index(HudTrial.selected(progress)))
			_notify("Не удалось сохранить оформление боя."))
	_setting_row(page, "Оформление боя", hud)
	_prose(page, "Режим экрана и громкость действуют в текущем сеансе.")


func _setting_row(page: VBoxContainer, title: String, control: Control) -> void:
	var row := _row(page)
	var label := _label(title)
	label.custom_minimum_size.x = 235
	row.add_child(label)
	control.custom_minimum_size.x = 170
	row.add_child(control)


func _refresh_saves(page: StringName) -> void:
	var metadata := progress.all_slot_metadata()
	var testing := EmberMapTransition.test_mode(progress)
	var writable := progress.persistence_enabled and not testing
	var signature := [metadata, writable, testing]
	if _save_signature.get(page) == signature:
		return
	_save_signature[page] = signature
	var rows := _save_rows[page]
	var existing_focus := get_viewport().gui_get_focus_owner()
	var focus_name := existing_focus.name if is_instance_valid(existing_focus) and rows.is_ancestor_of(existing_focus) else &""
	_clear(rows)
	_entry_focus.erase(page)
	if testing:
		_prose(rows, "Запись сюжета доступна в сюжетной игре. Забег сохраняется в разделе «Карты»." if page == &"save" else
			"Загрузка откроет сюжетную игру. Текущий забег сначала сохранится в своём слоте.")
	for i in metadata.manual.size():
		_add_save_row(page, i, metadata.manual[i], writable)
	if page == &"load":
		_add_save_row(page, -1, metadata.autosave, writable)
	if not focus_name.is_empty():
		var restored := rows.find_child(str(focus_name), true, false) as Button
		if is_instance_valid(restored) and not restored.disabled:
			restored.grab_focus.call_deferred()
		else:
			_focus_page()


func _add_save_row(page: StringName, slot: int, meta: Dictionary, writable: bool) -> void:
	var rows := _save_rows[page]
	var line := _row(rows)
	var copy := _column(line, 1)
	var caption := "Автосейв" if slot < 0 else "Слот %d" % (slot + 1)
	var exists := bool(meta.get("exists", false))
	Art.heading(_prose(copy, caption, 23), 23, Art.JOURNEY_INK)
	if exists:
		var moment := str(meta.get("savedAtText", "")).replace("T", " ").left(16)
		var location := pause_owner.journey_location(str(meta.get("mapId", "")))
		var clock := maxi(0, roundi(float(meta.get("playtimeSeconds", 0.0))))
		_prose(copy, "%s · %s · %02d:%02d · герои %d/%d%s" % [
			location, moment, floori(clock / 3600.0), floori((clock % 3600) / 60.0),
			int(meta.get("aliveCount", 0)), int(meta.get("partyCount", 0)),
			" · обновление формата при загрузке" if meta.get("migrationPending", false) else "",
		])
	else:
		_prose(copy, "Пусто")
	var saving := page == &"save"
	var verb := "Перезаписать" if saving and exists else ("Сохранить" if saving else "Загрузить")
	var action := _button(line, verb, _choose_save_action.bind(page, slot, exists), &"JourneyPrimary")
	action.name = "JourneySlot_%d" % slot
	action.disabled = not (writable if saving else exists)
	if not action.disabled and not _entry_focus.has(page):
		_entry_focus[page] = action
	# Delete also covers autosaves; the save owner carries out the deletion.
	var delete := _button(line, "Удалить", _confirm_delete.bind(slot, caption))
	delete.name = "JourneyDelete_%d" % slot
	delete.disabled = not exists or not writable


func _choose_save_action(page: StringName, slot: int, exists: bool) -> void:
	if page == &"load":
		_notify(pause_owner.journey_load(slot))
	elif exists:
		_confirm_action("Перезаписать сохранение?", "Слот %d будет заменён текущей игрой." % (slot + 1), "Перезаписать", _write_save.bind(slot))
	else:
		_write_save(slot)


func _write_save(slot: int) -> void:
	_notify(pause_owner.journey_save(slot))
	_refresh_saves(current_page)


func _confirm_delete(slot: int, caption: String) -> void:
	_confirm_action("Удалить сохранение?", caption + " исчезнет из списка сохранений.", "Удалить", func() -> void:
		_notify(pause_owner.journey_delete(slot))
		_refresh_saves(current_page))


func _build_tools() -> void:
	var wrapper := VBoxContainer.new()
	_register_page(&"tools", wrapper)
	var content := _column(_scroll(wrapper), 12)
	_prose(content, "Сюжетная игра и забег хранятся отдельно.")
	var columns := _row(content, 22)
	var maps := _column(columns, 9)
	var options := _column(columns, 9)
	Art.heading(_prose(maps, "Карты и забег"), 24, Art.JOURNEY_INK)
	Art.heading(_prose(options, "Просмотр и диагностика"), 24, Art.JOURNEY_INK)
	var party := VBoxContainer.new()
	_entry_focus[&"tools"] = pause_owner.mount_journey_tools(maps, options, party)
	var look := options.get_node_or_null("ExploreWorldLook") as Button
	if look != null:
		look.pressed.disconnect(pause_owner.open_world_look)
		look.pressed.connect(_open_world_look)
	if run_options.is_valid():
		run_options.call(options)
	content.add_child(party)


func _open_world_look() -> void:
	close()
	pause_owner.open_world_look()


func _build_journal() -> void:
	var page := Control.new()
	_register_page(&"journal", page)
	_entry_focus[&"journal"] = journal.mount_journey(page)
