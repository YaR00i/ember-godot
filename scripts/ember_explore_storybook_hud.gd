extends Control
## A common presentation over the existing party, quest and interaction owners.

const Art := preload("res://scripts/ember_storybook_ui.gd")
const LIGHT_INK := Color("fff3db")
const WARM_INK := Color("e6c690")

var progress: EmberExploreState
var player: EmberPlayer
var location_title := ""
var show_arrival := false
var open_party: Callable
var open_bag: Callable
var open_journal: Callable
var open_menu: Callable
var menu_is_open: Callable

var _party_cards: HBoxContainer
var _cards: Array[Dictionary] = []
var _party_skin: StyleBoxFlat
var _active_skin: StyleBoxFlat
var _party_dirty := true
var _adventure_title: Label
var _objective: Label
var _location_detail: Label
var _companion_hint: Button
var _legend: HBoxContainer
var _buttons: Array[Button] = []
var _context_panel: PanelContainer
var _context: Button
var _context_fade: Tween
var _notices: Array[String] = []
var _queued_loot := {}
var _loot_rows: VBoxContainer
var _toast_panel: PanelContainer
var _toast: Label
var _toast_tween: Tween
var _feedback_id := 0
var _loot_feedback_frame := -10
var _device := "keyboard"
var _last_pad := 0
var _items: Dictionary


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Art.theme_resource()
	_party_skin = Art.surface(Color("f3dfc5e8"), Color("bc935d91"), 10, 5)
	_active_skin = Art.surface(Color("f0efe2fa"), Color("8ed7e5"), 10, 5, 2)
	_active_skin.shadow_color = Color("7fd2e268")
	_active_skin.shadow_size = 5
	_build_adventure()
	_build_party()
	_build_commands()
	_build_notices()
	_items = progress.menu_item_catalog()
	progress.progress_changed.connect(_mark_party_dirty)
	progress.exploration_leader_changed.connect(_mark_party_dirty)
	progress.chest_rewards_granted.connect(func(_map: String, _region: String, rewards: Dictionary): _loot(rewards))
	progress.world_items_received.connect(_loot)
	progress.saved.connect(_saved)
	_refresh_party()
	if show_arrival:
		notice("Прибытие · " + location_title)


func set_enabled(enabled: bool) -> void:
	visible = enabled
	set_process(enabled)
	set_process_input(enabled)
	_party_dirty = enabled


func clear_world_transients() -> void:
	_context_panel.hide()
	_toast_panel.hide()
	_notices.clear()
	_queued_loot.clear()
	if _toast_tween != null:
		_toast_tween.kill()
	_feedback_id = int(player.exploration_feedback().get("id", 0))


func set_adventure(title: String, objective: String) -> void:
	_adventure_title.text = title
	_adventure_title.visible = not title.is_empty()
	_objective.text = objective
	_objective.visible = not objective.is_empty()


func set_location_detail(text: String) -> void:
	_location_detail.text = text
	_location_detail.visible = not text.is_empty()


func _build_adventure() -> void:
	var panel := PanelContainer.new()
	panel.name = "ExplorationAdventure"
	add_child(panel)
	panel.position = Vector2(26, 24)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Art.surface(Color("342a3cd5"), Color("bc935d80"), 10, 8))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var sprig := TextureRect.new()
	sprig.texture = load("res://assets/ui/compass/gold-leaf-sprig.png") as Texture2D
	sprig.custom_minimum_size = Vector2(44, 35)
	sprig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sprig)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.custom_minimum_size.x = 230
	copy.add_theme_constant_override("separation", 3)
	row.add_child(copy)
	var location := _label(location_title, 25, LIGHT_INK)
	location.name = "ExplorationLocation"
	location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Art.heading(location, 25, LIGHT_INK)
	copy.add_child(location)
	_location_detail = _label("", 14, WARM_INK)
	_location_detail.hide()
	copy.add_child(_location_detail)
	_adventure_title = _label("", 16, WARM_INK)
	_adventure_title.name = "ExplorationQuest"
	_adventure_title.hide()
	copy.add_child(_adventure_title)
	_objective = _label("", 14, LIGHT_INK)
	_objective.name = "ExplorationObjective"
	_objective.custom_minimum_size.x = 245
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.hide()
	copy.add_child(_objective)
	_companion_hint = Button.new()
	_companion_hint.name = "ExplorationAskMira"
	_companion_hint.theme_type_variation = &"ExplorationCommand"
	_companion_hint.focus_mode = Control.FOCUS_NONE
	_companion_hint.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_companion_hint.add_theme_font_size_override("font_size", 13)
	_companion_hint.pressed.connect(player.ask_mira_direction)
	_companion_hint.hide()
	copy.add_child(_companion_hint)


func _build_party() -> void:
	_party_cards = HBoxContainer.new()
	_party_cards.name = "ExplorationParty"
	_party_cards.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_party_cards.offset_left = 26
	_party_cards.offset_top = -89
	_party_cards.offset_bottom = -18
	_party_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_cards.add_theme_constant_override("separation", 7)
	add_child(_party_cards)


const FishingControls := preload("res://scripts/ember_fishing_input.gd")
var fishing: Node
var _fishing_command: Button


func _build_commands() -> void:
	var column := VBoxContainer.new()
	column.name = "ExplorationCommands"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	column.offset_left = -448
	column.offset_right = -24
	column.offset_top = -121
	column.offset_bottom = -19
	_context_panel = PanelContainer.new()
	_context_panel.name = "StorybookWorldPrompt"
	_context_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_context_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_panel.hide()
	column.add_child(_context_panel)
	_context = Button.new()
	_context.name = "ExplorationInteract"
	_context.theme_type_variation = &"ExplorationCommand"
	_context.focus_mode = Control.FOCUS_NONE
	_context.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_context.pressed.connect(player.request_world_interaction)
	_context.add_theme_font_size_override("font_size", 17)
	_context_panel.add_child(_context)
	_context_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if is_instance_valid(fishing):
		_fishing_command = Button.new()
		_fishing_command.name = "ExplorationFishing"
		_fishing_command.theme_type_variation = &"ExplorationCommand"
		_fishing_command.size_flags_horizontal = SIZE_SHRINK_END
		_fishing_command.focus_mode = FOCUS_NONE
		_fishing_command.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_fishing_command.pressed.connect(fishing.toggle)
		_fishing_command.icon = _fishing_icon()
		_fishing_command.add_theme_constant_override("icon_max_width", 18)
		_fishing_command.hide()
		column.add_child(_fishing_command)
	_legend = HBoxContainer.new()
	_legend.alignment = BoxContainer.ALIGNMENT_END
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.add_theme_constant_override("separation", 6)
	column.add_child(_legend)
	_shortcut("StorybookOpenParty", open_party)
	_shortcut("StorybookOpenBag", open_bag)
	_shortcut("StorybookOpenJournal", open_journal)
	_shortcut("StorybookOpenPause", open_menu)
	_update_legend()


func _fishing_icon() -> Texture2D:
	var icon := Image.new()
	icon.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">
<path d="M25 5c-8 1-13 5-17 11l-4 8M23 7l1 10v5c0 3-2 5-5 5s-4-2-4-4l1-3 2 2" fill="none" stroke="#fff0d6" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="24" cy="17" r="2" fill="#d7a860"/>
</svg>""")
	return ImageTexture.create_from_image(icon)


func _build_notices() -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	center.offset_left = -220
	center.offset_right = 220
	center.offset_top = 125
	center.offset_bottom = 165
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "StorybookLoot"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", Art.surface(Color("3a3042ec"), Color("ccab78"), 14, 8))
	center.add_child(_toast_panel)
	_toast = _label("", 16, LIGHT_INK)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(column)
	column.add_child(_toast)
	_loot_rows = VBoxContainer.new()
	_loot_rows.name = "StorybookLootRows"
	_loot_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_loot_rows)
	_toast_panel.hide()


func _input(event: InputEvent) -> void:
	var next := _device
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.6):
		next = "pad"
		_last_pad = event.device
	elif event is InputEventKey and event.pressed:
		next = "keyboard"
	elif (event is InputEventMouseButton and event.pressed) or (event is InputEventMouseMotion and event.relative.length_squared() > 25.0):
		next = "mouse"
	set_input_device(next)


func set_input_device(device: String) -> void:
	if device != _device:
		_device = device
		_update_legend()


func _process(_delta: float) -> void:
	if _party_dirty:
		_refresh_party()
	var blocked: bool = progress.combat_party_locked or (menu_is_open.is_valid() and menu_is_open.call())
	blocked = blocked or (is_instance_valid(player.interaction_ui) and player.interaction_ui.is_open())
	if is_instance_valid(_fishing_command):
		_fishing_command.visible = not blocked and fishing.available and not fishing.is_active()
		if _fishing_command.visible:
			var key := "↑" if _device == "pad" else FishingControls.key_name(FishingControls.START)
			_fishing_command.text = "%s   Рыбалка" % key
	_party_cards.visible = not blocked
	_legend.visible = not blocked and not player._ui_blocks_movement()
	_companion_hint.visible = not blocked and player.can_ask_mira_direction()
	var prompt := player.exploration_prompt()
	var content := str(prompt.text) if not blocked else ""
	_update_context(content, bool(prompt.enabled))
	if not blocked:
		var feedback := player.exploration_feedback()
		var id := int(feedback.get("id", 0))
		if id != 0 and _feedback_id != id:
			_feedback_id = id
			if Engine.get_physics_frames() > _loot_feedback_frame + 1:
				notice(str(feedback.text))
		if not _toast_panel.visible and (not _notices.is_empty() or not _queued_loot.is_empty()):
			_next_notice()
	elif _toast_panel.visible:
		_toast_panel.hide()
		if _toast_tween != null:
			_toast_tween.kill()


func _update_context(caption: String, enabled: bool) -> void:
	if caption.is_empty():
		_context_panel.hide()
		return
	var key := "F"
	if _device == "pad":
		key = "×" if _is_playstation() else "A"
	elif _device == "mouse":
		key = "ЛКМ · F"
	var text := "%s   %s" % [key, caption] if enabled else caption
	if not _context_panel.visible or _context.text != text:
		_context.text = text
		_context.tooltip_text = caption
		var font := _context.get_theme_font("font")
		var font_size := _context.get_theme_font_size("font_size")
		_context_panel.custom_minimum_size.x = minf(420, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 20)
		_context_panel.modulate.a = 0.42
		_context_panel.show()
		if _context_fade != null:
			_context_fade.kill()
		_context_fade = create_tween()
		_context_fade.tween_property(_context_panel, "modulate:a", 1.0, 0.13)
	_context.disabled = not enabled


func _shortcut(id: String, callback: Callable) -> void:
	var button := Button.new()
	button.name = id
	button.theme_type_variation = &"ExplorationCommand"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if callback.is_valid():
		button.pressed.connect(callback)
	else:
		button.hide()
	_legend.add_child(button)
	_buttons.append(button)


func _update_legend() -> void:
	var keys := ["U", "I", "Q", "Esc"]
	if _device == "pad":
		keys = ["Create", "□", "△", "Options"] if _is_playstation() else ["View", "X", "Y", "Menu"]
	var titles := ["Отряд", "Сумка", "Журнал", "Пауза"]
	var companion_key := ("R3" if _is_playstation() else "RS") if _device == "pad" else "J"
	_companion_hint.text = "%s  Спросить Миру" % companion_key
	for index in _buttons.size():
		_buttons[index].text = "%s  %s" % [keys[index], titles[index]]


func _is_playstation() -> bool:
	var name := Input.get_joy_name(_last_pad).to_lower()
	return "playstation" in name or "dualsense" in name or "dualshock" in name


func _mark_party_dirty(_leader := "") -> void:
	_party_dirty = true


func _refresh_party() -> void:
	_party_dirty = false
	var members := progress.party_view()
	for index in members.size():
		if index == _cards.size():
			_cards.append(_make_party_card())
		var card := _cards[index]
		var member := members[index]
		var active: bool = member.heroId == progress.exploration_leader_id
		card.panel.add_theme_stylebox_override("panel", _active_skin if active else _party_skin)
		if card.id != member.heroId:
			card.id = member.heroId
			var portrait := Art.portrait(member.heroId)
			card.portrait.texture = portrait if portrait != null else Art.journey_portrait(member.heroId)
			card.down = null
		card.title.text = "%s · ур. %d" % [member.nameRu, member.level]
		_update_gauge(card.hp, "HP", int(member.hp), int(member.maxHp))
		_update_gauge(card.mp, "MP", int(member.mp), int(member.maxMp))
		var down := int(member.hp) <= 0
		if card.down != null and card.down != down:
			notice("%s · %s" % [member.nameRu, "Без сознания" if down else "В сознании"])
		card.down = down
		card.state.visible = down
		card.portrait.modulate = Color("89828d") if down else Color.WHITE
		card.panel.show()
	for index in range(members.size(), _cards.size()):
		_cards[index].panel.hide()
		_cards[index].down = null


func _make_party_card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(150, 66)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_cards.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(47, 49)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait)
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation", 1)
	row.add_child(stats)
	var title := _label("", 15, Art.INK)
	Art.heading(title, 15, Art.INK)
	stats.add_child(title)
	var hp := _make_gauge(stats, Color("4b876c"))
	var mp := _make_gauge(stats, Color("4b89ae"))
	var state := _label("Без сознания", 11, Color("8b3e50"))
	stats.add_child(state)
	state.hide()
	return {"id": "", "down": null, "panel": panel, "portrait": portrait, "title": title, "hp": hp, "mp": mp, "state": state}


func _make_gauge(parent: Control, color: Color) -> Dictionary:
	var value := _label("", 11, Art.INK)
	parent.add_child(value)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 3
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", Art.surface(color, Color.TRANSPARENT, 2))
	parent.add_child(bar)
	return {"value": value, "bar": bar}


func _update_gauge(gauge: Dictionary, label: String, value: int, maximum: int) -> void:
	gauge.value.text = "%s  %d/%d" % [label, value, maximum]
	gauge.bar.max_value = maxi(1, maximum)
	gauge.bar.value = value


func _label(words: String, point_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _loot(rewards: Dictionary) -> void:
	for id: String in rewards:
		if int(rewards[id]) > 0:
			_queued_loot[id] = int(_queued_loot.get(id, 0)) + int(rewards[id])
	if not rewards.is_empty():
		_loot_feedback_frame = Engine.get_physics_frames()


func _add_loot_row(id: String, count: int) -> void:
	var item: Dictionary = _items.get(id, {})
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 280
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loot_rows.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Art.journey_item_icon(id, str(item.get("kind", "")))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(26, 26)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var title := _label(str(item.get("nameRu", id)), 16, LIGHT_INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(_label("×%d" % count, 16, WARM_INK))


func _saved(path: String) -> void:
	if path != progress.autosave_path():
		notice("Игра сохранена")


func notice(message: String) -> void:
	if message.is_empty() or message in _notices or (_toast_panel.visible and _toast.text == message):
		return
	if _notices.size() >= 4:
		_notices.pop_front()
	_notices.append(message)


func _next_notice() -> void:
	for child in _loot_rows.get_children():
		_loot_rows.remove_child(child)
		child.queue_free()
	if not _queued_loot.is_empty():
		_toast.text = "Получено"
		# Keep long reward streams out of the play area and show remaining rows in the next toast.
		for id: String in _queued_loot.keys().slice(0, 5):
			_add_loot_row(id, int(_queued_loot[id]))
			_queued_loot.erase(id)
	else:
		_toast.text = _notices.pop_front()
	_toast_panel.modulate.a = 0.0
	_toast_panel.show()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.22)
	_toast_tween.tween_callback(_toast_panel.hide)
