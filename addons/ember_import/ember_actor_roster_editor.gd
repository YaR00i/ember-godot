@tool
extends AcceptDialog

const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")
const Store := preload("res://addons/ember_import/ember_game_systems_store.gd")

signal placement_requested(host: Node3D, rows: Array[Dictionary], encounter: EmberEncounterResource, signature: String)

var _host: Node3D
var _encounter: EmberEncounterResource
var _signature := ""
var _rows: Array[Dictionary] = []
var _units := {}
var _list := VBoxContainer.new()
var _choices := OptionButton.new()
var _summary := Label.new()
var _error := Label.new()
var _placement_summary := Label.new()


func _ready() -> void:
	title = "Состав отряда"
	ok_button_text = "Применить состав"
	dialog_hide_on_ok = false
	add_cancel_button("Отмена")
	canceled.connect(discard)
	confirmed.connect(_submit)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 490
	add_child(column)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_summary)
	_placement_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_placement_summary)
	_button(column, "Подтянуть сохранённый состав", _sync_saved)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 180
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var add := HBoxContainer.new()
	column.add_child(add)
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices.fit_to_longest_item = false
	add.add_child(_choices)
	_button(add, "Добавить врага", _add)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_error)


func open(host: Node3D) -> void:
	_host = host
	_encounter = EmberEncounterCatalog.definition(host.encounter_id)
	if _encounter == null:
		return
	_signature = Store.signature(_encounter.resource_path)
	_placement_summary.text = "Встреча · %s\nМест для врагов на поле · %d" % [
		_encounter.display_name, _encounter.battlefield.enemy_deployment_cells.size() if _encounter.battlefield != null else 0]
	_units.clear()
	_choices.clear()
	for unit in EmberCombatUnitCatalog.resources("enemy"):
		_units[unit.unit_id] = unit
		if unit.field_profile != null and unit.field_profile.validation_errors().is_empty():
			_choices.add_item(unit.display_name)
			_choices.set_item_metadata(_choices.item_count - 1, unit.unit_id)
	_rows.clear()
	for body in Placement.members(host):
		_rows.append({"unit_id": body.get("combat_unit_id"), "actor": body})
	for index in _encounter.enemy_unit_ids.size():
		if index in _encounter.field_reinforcement_indices:
			_rows.insert(mini(index, _rows.size()), {"unit_id": _encounter.enemy_unit_ids[index], "actor": null, "reserve": true})
	_refresh()
	popup_centered(Vector2i(530, 380))
	_fit_window.call_deferred()


func _fit_window() -> void:
	if visible:
		size = Vector2i(530, 420)


func _sync_saved() -> void:
	_rows.clear()
	var pool := Placement.members(_host)
	for index in _encounter.enemy_unit_ids.size():
		var id := _encounter.enemy_unit_ids[index]
		if index in _encounter.field_reinforcement_indices:
			_rows.append({"unit_id": id, "actor": null, "reserve": true})
			continue
		var match_index := pool.find_custom(func(body: CharacterBody3D) -> bool: return body.get("combat_unit_id") == id)
		var body: CharacterBody3D = pool.pop_at(match_index) if match_index >= 0 else null
		_rows.append({"unit_id": id, "actor": body})
	_refresh()


func discard() -> void:
	_rows.clear()
	_host = null
	_encounter = null
	hide()


func _add() -> void:
	if _choices.selected >= 0:
		_rows.append({"unit_id": _choices.get_selected_metadata(), "actor": null})
		_refresh()


func _move(index: int, step: int) -> void:
	var row: Dictionary = _rows.pop_at(index)
	_rows.insert(index + step, row)
	_refresh()


func _remove(index: int) -> void:
	_rows.remove_at(index)
	_refresh()


func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var additions := 0
	var kept := 0
	for index in _rows.size():
		var row := _rows[index]
		var line := HBoxContainer.new()
		_list.add_child(line)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var unit := _units.get(row.unit_id) as EmberCombatUnitResource
		var body := row.actor as Node3D
		var status := "новое место"
		if row.get("reserve", false):
			status = "подкрепление при входе в бой"
		elif body != null:
			status = "место сохранится"
			kept += 1
		else:
			additions += 1
		label.text = "%d · %s" % [index + 1, unit.display_name if unit != null else row.unit_id]
		label.tooltip_text = status
		if body != null:
			var coords := body.global_position
			label.tooltip_text += " · X %.1f, Z %.1f" % [coords.x, coords.z]
		line.add_child(label)
		var tag := Label.new()
		tag.text = "Подкрепление" if row.get("reserve", false) else ("Сохранится" if body != null else "Новый")
		line.add_child(tag)
		_button(line, "↑", _move.bind(index, -1)).disabled = index == 0
		_button(line, "↓", _move.bind(index, 1)).disabled = index == _rows.size() - 1
		_button(line, "Убрать", _remove.bind(index))
	var removed := Placement.members(_host).size() - kept
	_summary.text = "Сохранятся · %d   Новые места · %d   Будут сняты с карты · %d" % [kept, additions, removed]
	var ids := PackedStringArray()
	for row in _rows:
		ids.append(row.unit_id)
	if ids != _encounter.enemy_unit_ids or _reserve_indices() != _encounter.field_reinforcement_indices:
		_summary.text += "\nДля этого отряда будет сохранён отдельный вариант встречи."
	get_ok_button().text = "Указать новые места" if additions > 0 else "Применить состав"
	get_ok_button().disabled = _rows.is_empty()
	_error.text = ""


func _submit() -> void:
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		hide()
		return
	if Store.signature(_encounter.resource_path) != _signature:
		_error.text = "Встреча изменилась. Закройте и снова откройте состав."
		return
	var draft := Store.clone(_encounter) as EmberEncounterResource
	var ids := PackedStringArray()
	for row in _rows:
		ids.append(row.unit_id)
	draft.enemy_unit_ids = ids
	draft.field_reinforcement_indices = _reserve_indices()
	var errors := draft.validation_errors()
	if not errors.is_empty():
		_error.text = errors[0]
		return
	placement_requested.emit(_host, _rows.duplicate(true), draft, _signature)
	discard()


func _reserve_indices() -> PackedInt32Array:
	var result := PackedInt32Array()
	for index in _rows.size():
		if _rows[index].get("reserve", false):
			result.append(index)
	return result


func _button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
