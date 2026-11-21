@tool
extends AcceptDialog

const ConditionEditor := preload("res://addons/ember_import/ember_actor_spawn_condition_editor.gd")
const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")

const CIVILIAN_FIELDS := {
	"activity_text": "Занятие до перехода",
	"next_activity_text": "Занятие после перехода",
	"walk_speed": "Скорость ходьбы",
	"stop_seconds": "Пауза в точке",
}
const PATROL_FIELDS := {
	"patrol_speed": "Скорость патруля",
	"pursuit_speed": "Скорость погони",
	"sight_distance": "Дальность обнаружения",
	"pursuit_radius": "Радиус погони от места спавна",
	"lose_sight_seconds": "Время до возврата при потере цели",
}

signal applied(actor: CharacterBody3D, changes: Dictionary)

var _actor: CharacterBody3D
var _values := VBoxContainer.new()
var _condition_box := VBoxContainer.new()
var _condition := ConditionEditor.new()
var _error := Label.new()
var _fields: Dictionary = {}


func setup(theme_style: Theme) -> void:
	theme = theme_style
	ok_button_text = "Применить"
	dialog_hide_on_ok = false
	add_cancel_button("Отмена")
	confirmed.connect(_submit)
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 460
	add_child(form)
	form.add_child(_values)
	form.add_child(_condition_box)
	var caption := Label.new()
	caption.text = "Когда перейти на второй маршрут"
	_condition_box.add_child(caption)
	_condition_box.add_child(_condition)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_error)


func open(actor: CharacterBody3D, caption: String) -> void:
	_actor = actor
	var civilian: bool = actor.get_script() == Placement.CIVILIAN_ACTIVITY
	title = "Поведение · " + caption
	for child in _values.get_children():
		_values.remove_child(child)
		child.queue_free()
	_fields.clear()
	var captions := CIVILIAN_FIELDS if civilian else PATROL_FIELDS
	for field: Dictionary in actor.get_property_list():
		var key: String = field.name
		if captions.has(key):
			_add_field(key, captions[key], actor.get(key), field.hint_string)
	_condition_box.visible = civilian
	if civilian:
		_condition.load_rule(actor.activity_condition())
	_error.hide()
	popup_centered(Vector2i(490, 0))


func _add_field(key: String, caption: String, value: Variant, hint: String) -> void:
	var row := HBoxContainer.new()
	_values.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if value is String:
		var text := LineEdit.new()
		text.text = value
		text.custom_minimum_size.x = 210
		row.add_child(text)
		_fields[key] = text
	else:
		var spin := SpinBox.new()
		var spec := hint.split(",")
		spin.min_value = float(spec[0])
		spin.max_value = float(spec[1])
		spin.step = minf(float(spec[2]), 0.01)
		spin.custom_arrow_step = float(spec[2])
		if spec.size() > 3:
			spin.suffix = spec[3].trim_prefix("suffix:").replace("m/s", "м/с").replace("s", "с")
		spin.custom_minimum_size.x = 130
		spin.value = value
		row.add_child(spin)
		_fields[key] = spin


func _submit() -> void:
	if not is_instance_valid(_actor) or not _actor.is_inside_tree():
		hide()
		return
	var changes := {}
	for key: String in _fields:
		var field: Control = _fields[key]
		if field is SpinBox:
			var spin := field as SpinBox
			var entered := spin.get_line_edit().text.trim_suffix(spin.suffix).strip_edges()
			if not entered.is_valid_float() or not is_finite(entered.to_float()) or entered.to_float() < spin.min_value or entered.to_float() > spin.max_value:
				_error.text = "Допустимый диапазон: %s–%s." % [spin.min_value, spin.max_value]
				_error.show()
				spin.get_line_edit().grab_focus()
				return
			changes[key] = entered.to_float()
		else:
			changes[key] = field.text.strip_edges()
	if _condition_box.visible:
		var result := _condition.read_rule()
		if not result.get("ok", false):
			_error.text = result.error
			_error.show()
			return
		if result.rule != _actor.activity_condition():
			changes["next_activity_condition"] = result.rule
			changes["next_activity_flag"] = ""
	applied.emit(_actor, changes)
	hide()
