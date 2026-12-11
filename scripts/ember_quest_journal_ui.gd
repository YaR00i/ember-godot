class_name EmberQuestJournalUi
extends Control
## EmberExploreState.flags remains the progress owner, including test resets.

var progress_state: EmberExploreState
@export var show_debug_progress := false
var _list: VBoxContainer
var _empty: Label
var _status_filter: OptionButton
var _test_tools: CheckButton
var _feedback: Label
var _margin: MarginContainer
var _dim: ColorRect
var _heading: Label
var _close_hint: Label
var _journey_detail: VBoxContainer
var _quest_buttons: Dictionary[String, Button] = {}
var _selected_id := ""
const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const STATUS_FILTERS := ["", "available", "active", "done"]
const STATUS_TITLES := {"available": "Доступно", "active": "В работе", "done": "Завершено"}


func _ready() -> void:
	if progress_state == null:
		progress_state = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _list == null:
		_build()
	visible = false


func open() -> void:
	if _list == null:
		_build()
	_feedback.text = "Режим проверки · сохранения отключены" if EmberMapTransition.test_mode(progress_state) else ""
	_refresh()
	visible = true


func close() -> void:
	visible = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func blocks_movement() -> bool:
	return visible


func mount_journey(parent: Control) -> Control:
	reparent(parent, false)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.hide()
	_heading.hide()
	_close_hint.hide()
	for side in ["top", "bottom", "left", "right"]:
		_margin.add_theme_constant_override("margin_" + side, 4)
	var scroll := _list.get_parent() as ScrollContainer
	var body := scroll.get_parent()
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	body.add_child(columns)
	scroll.reparent(columns)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 0.72
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var details := ScrollContainer.new()
	details.name = "JourneyQuestDetails"
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	columns.add_child(details)
	_journey_detail = VBoxContainer.new()
	_journey_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(_journey_detail)
	_empty.modulate = Color.WHITE
	_feedback.modulate = Color.WHITE
	set_process_unhandled_input(false)
	return _status_filter


func _build() -> void:
	var dim := ColorRect.new()
	_dim = dim
	dim.color = Color(0.025, 0.022, 0.05, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin := MarginContainer.new()
	_margin = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 70)
	margin.add_theme_constant_override("margin_top", 52)
	margin.add_theme_constant_override("margin_right", 70)
	margin.add_theme_constant_override("margin_bottom", 52)
	add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	margin.add_child(body)
	var title := Label.new()
	_heading = title
	title.text = "ЖУРНАЛ ЗАДАНИЙ"
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.79, 0.31)
	body.add_child(title)
	var hint := Label.new()
	_close_hint = hint
	hint.text = "Q или Esc — закрыть"
	hint.modulate = Color(0.70, 0.70, 0.77)
	body.add_child(hint)
	var filters := HBoxContainer.new()
	body.add_child(filters)
	_status_filter = OptionButton.new()
	_status_filter.name = "QuestStatusFilter"
	for title_text in ["Все задания", "Доступные", "В работе", "Завершённые"]:
		_status_filter.add_item(title_text)
	_status_filter.item_selected.connect(func(_index: int) -> void: _refresh())
	filters.add_child(_status_filter)
	_test_tools = CheckButton.new()
	_test_tools.name = "QuestTestTools"
	_test_tools.text = "Инструменты проверки"
	_test_tools.toggled.connect(func(_enabled: bool) -> void: _refresh())
	filters.add_child(_test_tools)
	_feedback = Label.new()
	_feedback.modulate = Color("9dcdb8")
	body.add_child(_feedback)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "QuestJournalList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_empty = Label.new()
	_empty.name = "QuestJournalEmpty"
	_empty.text = "В этой группе пока нет заданий."
	_empty.modulate = Color(0.72, 0.72, 0.76)
	_list.add_child(_empty)


func _refresh() -> void:
	for child in _list.get_children():
		if child != _empty:
			_list.remove_child(child)
			child.queue_free()
	var flags := progress_state.flags if progress_state != null else {}
	var entries := EmberQuestCatalog.visible_projections(flags, progress_state.inventory if progress_state != null else {}, true)
	var status_filter: String = STATUS_FILTERS[_status_filter.selected]
	if is_instance_valid(_journey_detail):
		_test_tools.visible = show_debug_progress or EmberMapTransition.test_mode(progress_state)
		_refresh_journey(entries.filter(func(entry: Dictionary) -> bool: return status_filter.is_empty() or entry.get("status") == status_filter))
		return
	_empty.visible = true
	for entry in entries:
		if not status_filter.is_empty() and entry.get("status") != status_filter:
			continue
		_list.add_child(_quest_card(entry))
		_empty.visible = false


func _refresh_journey(entries: Array[Dictionary]) -> void:
	_quest_buttons.clear()
	_empty.visible = entries.is_empty()
	if entries.all(func(entry: Dictionary) -> bool: return entry.id != _selected_id):
		_selected_id = "" if entries.is_empty() else str(entries.front().id)
	for entry: Dictionary in entries:
		var button := Button.new()
		var id := str(entry.id)
		button.name = "JourneyQuest_" + id
		button.theme_type_variation = &"JourneyQuiet"
		button.toggle_mode = true
		button.text = "%s  %s" % [EmberQuestState.glyph(entry.status), entry.titleRu]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_show_journey_quest.bind(entry))
		_list.add_child(button)
		_quest_buttons[id] = button
	for entry: Dictionary in entries:
		if entry.id == _selected_id:
			_show_journey_quest(entry)
			return
	_clear_journey_detail()


func _clear_journey_detail() -> void:
	for child in _journey_detail.get_children():
		_journey_detail.remove_child(child)
		child.queue_free()


func _show_journey_quest(entry: Dictionary) -> void:
	_selected_id = str(entry.id)
	for id in _quest_buttons:
		_quest_buttons[id].set_pressed_no_signal(id == _selected_id)
	_clear_journey_detail()
	_journey_detail.add_child(_quest_card(entry))


func _quest_card(entry: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Quest_%s" % str(entry.get("id", ""))
	var style := StyleBoxFlat.new()
	var paper := is_instance_valid(_journey_detail)
	style.bg_color = Storybook.PANEL if paper else Color(0.085, 0.08, 0.14, 0.96)
	style.border_color = Storybook.GOLD if paper else EmberQuestState.color(str(entry.get("status", "available")))
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14.0
	style.content_margin_top = 10.0
	style.content_margin_right = 14.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	panel.add_child(body)
	var status := str(entry.get("status", "available"))
	var heading := Label.new()
	heading.name = "QuestJournalTitle"
	heading.text = "%s  %s" % [EmberQuestState.glyph(status), str(entry.get("titleRu", entry.get("id", "")))]
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Storybook.JOURNEY_INK if paper else EmberQuestState.color(status))
	if paper:
		Storybook.heading(heading, 26, Storybook.JOURNEY_INK)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(heading)
	var state_label := Label.new()
	state_label.text = STATUS_TITLES.get(status, status)
	state_label.add_theme_color_override("font_color", Storybook.JOURNEY_GOOD if paper else EmberQuestState.color(status))
	body.add_child(state_label)
	var summary := str(entry.get("summaryRu", "")).strip_edges()
	if not summary.is_empty():
		var summary_label := Label.new()
		summary_label.text = summary
		summary_label.add_theme_color_override("font_color", Storybook.INK if paper else Storybook.PANEL)
		summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(summary_label)
	var objectives: Array = entry.get("objectives", [])
	for raw_objective in objectives:
		var objective: Dictionary = raw_objective
		if bool(objective.get("locked",false)) and not (show_debug_progress or _test_tools.button_pressed or EmberMapTransition.test_mode(progress_state)): continue
		var line := Label.new()
		line.name = "QuestObjective_%s" % str(objective.get("id", ""))
		var done := bool(objective.get("done", false))
		var locked := bool(objective.get("locked", false))
		var missing: Array = objective.get("missingPrerequisiteTexts", [])
		var suffix := "  (необязательно)" if bool(objective.get("optional", false)) else ""
		if str(objective.get("progressMode", "flag")) in ["counter", "purchase", "handover", "world_action"]:
			suffix = "  (%d/%d)%s" % [
				int(objective.get("currentCount", 0)),
				int(objective.get("requiredCount", 1)),
				suffix,
			]
		if locked:
			suffix += "  · сначала: %s" % ", ".join(missing)
		line.text = "%s %s%s" % [
			"✓" if done else "◇" if locked else "◆",
			str(objective.get("textRu", "")),
			suffix,
		]
		line.add_theme_color_override("font_color", (
			Color(0.56, 0.88, 0.62)
			if done
			else Color("a7b3c7")
			if locked
			else Color(0.46, 0.76, 1.0)
		))
		if paper:
			line.add_theme_color_override("font_color", Storybook.JOURNEY_MUTED if locked else (Storybook.JOURNEY_GOOD if done else Color("28564d")))
		line.tooltip_text = (
			"Цель откроется после выполнения указанных предыдущих целей."
			if locked
			else "Текущая доступная цель."
		)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(line)
		var direction := str(objective.get("directionRu", "")).strip_edges()
		if status == "active" and bool(objective.get("available", false)) and not direction.is_empty():
			var note := Label.new()
			note.name = "QuestDirection_%s" % str(objective.get("id", ""))
			note.text = direction
			note.add_theme_color_override("font_color", Storybook.JOURNEY_MUTED if paper else Color("e2d9be"))
			note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(note)
	var flag_ids := EmberQuestCatalog.progress_flag_ids(EmberQuestCatalog.definition(str(entry.get("id", ""))))
	var stored: Array[String] = []
	var flags := progress_state.flags if progress_state != null else {}
	for flag_id in flag_ids:
		if flags.has(flag_id):
			stored.append("%s = %s" % [flag_id, str(flags[flag_id])])
	var source := Label.new()
	source.name = "QuestProgressSource"
	source.text = (
		"Слот %d: %s" % [progress_state.active_slot, ", ".join(stored)]
		if progress_state != null and not stored.is_empty()
		else "Сохранение: флаги этого задания ещё не записаны"
	)
	source.tooltip_text = "Именно эти typed flags определяют статус и галочки целей."
	source.add_theme_color_override("font_color", Storybook.JOURNEY_MUTED if paper else Color("a7b3c7"))
	source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if show_debug_progress:
		body.add_child(source)
	else:
		source.free()
	if (show_debug_progress or _test_tools.button_pressed or EmberMapTransition.test_mode(progress_state)) and progress_state != null and not stored.is_empty():
		var reset := Button.new()
		reset.name = "ResetQuestProgress_%s" % str(entry.get("id", ""))
		reset.text = "Начать задание заново"
		reset.tooltip_text = "Сбрасывает статус и цели задания в тестовом режиме. Предметы и награды остаются."
		reset.pressed.connect(_reset_quest_progress.bind(flag_ids))
		body.add_child(reset)
	return panel


func _reset_quest_progress(flag_ids: Array[String]) -> void:
	if progress_state == null or progress_state.combat_party_locked:
		return
	EmberMapTransition.enable_test_mode(progress_state)
	progress_state.clear_flags(flag_ids, false)
	_status_filter.select(0)
	_feedback.text = "Задание снова доступно для проверки. В сюжетную игру можно вернуться через Карты → Островная деревня."
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode in [KEY_Q, KEY_ESCAPE]:
		close()
		get_viewport().set_input_as_handled()
