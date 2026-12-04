extends Control
## Read-only HUD over QuestCatalog.projection. The journal and action scripts
## remain the only quest definition/progress path; nothing new is serialized.
var progress_state: EmberExploreState
signal adventure_changed(title: String, objective: String)
signal notice_requested(message: String)
var _card: PanelContainer
var _title: Label
var _objective: Label
var _toast: PanelContainer
var _toast_text: Label
var _tracked_id := ""
var _current_direction := ""
var _signature := ""
var _initialized := false
var _toast_tween: Tween
var _reward_toast: PanelContainer
var _reward_text: Label
var _reward_tween: Tween
var _reward_items: Dictionary = {}
var _storybook_presentation := false
var _adventure_title := ""
var _adventure_objective := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = _panel("QuestTracker")
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_card.offset_left = -360
	_card.offset_right = -16
	_card.offset_top = 112
	var column := VBoxContainer.new()
	_card.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size",18)
	_title.modulate = Color("ffe4a0")
	column.add_child(_title)
	_objective = Label.new()
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.custom_minimum_size.x = 310
	column.add_child(_objective)
	var notifications := VBoxContainer.new()
	notifications.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(notifications)
	notifications.set_anchors_preset(Control.PRESET_CENTER_TOP)
	notifications.offset_left = -240
	notifications.offset_right = 240
	notifications.offset_top = 144
	_reward_toast = _panel("CombatRewardUpdate", notifications)
	_reward_text = _notification_label(_reward_toast)
	_toast = _panel("QuestUpdate", notifications)
	_toast_text = _notification_label(_toast)
	if progress_state != null:
		progress_state.progress_changed.connect(refresh)
		progress_state.exploration_leader_changed.connect(func(_hero_id: String): refresh())
	refresh()

func _panel(node_name: String, parent: Control = null) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045,0.065,0.09,0.87)
	style.border_color = Color(0.9,0.74,0.36,0.6)
	style.border_width_left = 2
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel",style)
	if parent == null:
		parent = self
	parent.add_child(panel)
	return panel


func _notification_label(panel: PanelContainer) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = 448
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	panel.hide()
	return label

func refresh() -> void:
	if not is_inside_tree() or progress_state == null: return
	var entries := EmberQuestCatalog.visible_projections(progress_state.flags, progress_state.inventory)
	var selected: Dictionary = {}
	for entry in entries:
		if entry.status != "active": continue
		if selected.is_empty() or entry.id == _tracked_id: selected = entry
		if entry.id == _tracked_id: break
	var previous_id := _tracked_id
	if selected.is_empty() and not previous_id.is_empty():
		for entry in entries:
			if entry.id == previous_id: selected = entry; break
	var tracking: bool = not selected.is_empty() and selected.status == "active"
	_card.visible = tracking and not _storybook_presentation
	var current: Dictionary = {}
	for objective in selected.get("objectives",[]):
		if objective.get("available",false): current = objective;break
	_current_direction = str(current.get("directionRu", "")).strip_edges() if tracking else ""
	_tracked_id = str(selected.get("id",""))
	var signature := "%s|%s|%s" % [_tracked_id,selected.get("status",""),current.get("id","")]
	var next_title := ""
	var next_objective := ""
	if tracking:
		next_title = str(selected.titleRu)
		var objective_text := str(current.get("textRu", ""))
		if str(current.get("progressMode", "flag")) in ["counter", "purchase", "handover", "world_action"]:
			objective_text += " · %d/%d" % [int(current.get("currentCount", 0)), int(current.get("requiredCount", 1))]
		next_objective = objective_text
		_title.text = next_title
		_objective.text = "Этап %d/%d · %s\nQ — журнал заданий" % [mini(int(selected.completed)+1,int(selected.required)),int(selected.required),objective_text]
		if not _current_direction.is_empty() and "mira" in progress_state.active_hero_ids and progress_state.exploration_leader_id != "mira":
			_objective.text += "\nJ — спросить Миру"
	if next_title != _adventure_title or next_objective != _adventure_objective:
		_adventure_title = next_title
		_adventure_objective = next_objective
		adventure_changed.emit(next_title, next_objective)
	if _initialized and signature != _signature and not selected.is_empty():
		var heading := "Задание выполнено" if selected.status == "done" else ("Новое задание" if previous_id != _tracked_id else "Цель обновлена")
		show_update(heading + " · " + str(selected.titleRu) + ("\n"+str(current.get("textRu","")) if not current.is_empty() else ""))
	_signature = signature
	_initialized = true


func current_direction() -> String:
	return _current_direction


func use_storybook_presentation(enabled: bool) -> void:
	_storybook_presentation = enabled
	if enabled:
		_toast.hide()
		_reward_toast.hide()
	refresh()
	if enabled:
		adventure_changed.emit(_adventure_title, _adventure_objective)


func show_update(message: String) -> void:
	if _storybook_presentation:
		notice_requested.emit(message)
		return
	if _toast_tween != null: _toast_tween.kill()
	_toast_text.text = message
	_toast_tween = _show_notification(_toast, 3.5)


func show_combat_reward(item: Dictionary) -> void:
	show_combat_rewards([item])


func show_combat_rewards(items: Array) -> void:
	if _storybook_presentation:
		if not items.is_empty():
			var captions := PackedStringArray()
			for item in items:
				captions.append("%s ×%d" % [item.nameRu, item.count])
			notice_requested.emit("Награда за бой · " + ", ".join(captions))
		return
	if not _reward_toast.visible:
		_reward_items.clear()
	for item in items:
		var id := str(item.itemId)
		if not _reward_items.has(id):
			_reward_items[id] = {"nameRu": item.nameRu, "count": 0}
		_reward_items[id].count += int(item.count)
	var lines := PackedStringArray(["Награда за бой"])
	for item in _reward_items.values():
		lines.append("%s +%d" % [item.nameRu, item.count])
	_reward_text.text = "\n".join(lines)
	if _reward_tween != null: _reward_tween.kill()
	_reward_tween = _show_notification(_reward_toast, 4.5)


func _show_notification(panel: PanelContainer, seconds: float) -> Tween:
	panel.modulate.a = 1
	panel.show()
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(panel, "modulate:a", 0.0, 0.35)
	tween.tween_callback(panel.hide)
	return tween
