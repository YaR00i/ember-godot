@tool
extends AcceptDialog

const FIELD := preload("res://scripts/ember_field_encounter.gd")
const ENTRY := preload("res://scripts/ember_field_battle_interact.gd")

var _plugin: EditorPlugin
var _root: Node
var _target: Node3D
var _fields: Array[Node3D] = []
var _field := OptionButton.new()
var _mode := OptionButton.new()
var _object := Label.new()
var _details := Label.new()
var _error := Label.new()
var _remove: Button
var _area := SpinBox.new()
var _edit_rules: Button


func setup(plugin: EditorPlugin, theme_style: Theme) -> void:
	_plugin = plugin
	theme = theme_style
	title = "Привязка боя к объекту"
	ok_button_text = "Применить"
	dialog_hide_on_ok = false
	confirmed.connect(_apply)
	add_cancel_button("Отмена")
	_remove = add_button("Снять привязку", true, "remove")
	custom_action.connect(func(_action: StringName) -> void: _commit(null))
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 410
	add_child(column)
	_object.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_object)
	_field.fit_to_longest_item = false
	_field.get_popup().max_size = Vector2i(670, 340)
	_field.item_selected.connect(func(_index: int) -> void: _refresh())
	column.add_child(_field)
	_edit_rules = Button.new()
	_edit_rules.text = "Открыть правила встречи"
	_edit_rules.pressed.connect(_open_rules)
	column.add_child(_edit_rules)
	_mode.add_item("По F у объекта")
	_mode.add_item("При входе в зону объекта")
	column.add_child(_mode)
	var size_label := Label.new()
	size_label.text = "Ширина зоны подхода"
	column.add_child(size_label)
	_area.min_value = 0.5
	_area.max_value = 8.0
	_area.step = 0.1
	_area.suffix = "м"
	column.add_child(_area)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_details)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_error)
	canceled.connect(hide)


func open(root: Node, target: Node3D) -> void:
	_root = root
	_target = target
	_fields.clear()
	_field.clear()
	_field.add_item("Выбрать боевую площадку…")
	for host in root.find_children("*", "Node3D", true, false):
		if host.get_script() != FIELD or host.get("deploy_from_world_positions"):
			continue
		if host.owner != root or host == target or target.is_ancestor_of(host):
			continue
		var encounter := EmberEncounterCatalog.definition(host.get("encounter_id"))
		if encounter == null:
			continue
		_fields.append(host)
		var caption := "%s · %s" % [encounter.display_name, host.name]
		_field.add_item(caption)
		_field.set_item_tooltip(_field.item_count - 1, caption)
	_field.select(0)
	_mode.select(0)
	_area.value = 1.8
	_area.get_line_edit().text = str(_area.value)
	var existing := _binding()
	var missing_existing := false
	if existing != null:
		var index := _fields.find(existing.field_host())
		if index >= 0:
			_field.select(index + 1)
		else:
			missing_existing = true
		_mode.select(1 if existing.activation_mode == "enter" else 0)
		var previous_shape := existing.get_node_or_null("Shape") as CollisionShape3D
		if previous_shape != null and previous_shape.shape is BoxShape3D:
			_area.value = previous_shape.shape.size.x * absf(target.global_basis.get_scale().x)
			_area.get_line_edit().text = str(_area.value)
	_object.text = "Объект · " + str(root.get_path_to(target))
	_remove.visible = existing != null
	_refresh()
	if missing_existing:
		_error.text = "Привязанная площадка или встреча недоступна. Выберите новую или снимите привязку."
	popup_centered(Vector2i(450, 260))
	_size_dialog.call_deferred()


func _refresh() -> void:
	_error.text = ""
	get_ok_button().disabled = _field.selected <= 0
	_edit_rules.disabled = _field.selected <= 0
	_details.text = "Выберите уже собранную площадку на этой карте."
	if _field.selected > 0:
		var host := _fields[_field.selected - 1]
		var encounter := EmberEncounterCatalog.definition(host.get("encounter_id"))
		if encounter == null:
			_error.text = "Встреча отсутствует. Выберите другую площадку."
			get_ok_button().disabled = true
			_edit_rules.disabled = true
			return
		_details.text = "Поле · %s\nУчастников со стороны врагов · %d" % [
			encounter.battlefield.display_name if encounter.battlefield != null else "не задано",
			encounter.enemy_unit_ids.size()]
		var errors := encounter.validation_errors()
		if not errors.is_empty():
			_error.text = errors[0]
			get_ok_button().disabled = true
	_size_dialog.call_deferred()


func _size_dialog() -> void:
	if visible:
		size = Vector2i(450, 380)


func _open_rules() -> void:
	if _field.selected <= 0:
		return
	var encounter := EmberEncounterCatalog.definition(_fields[_field.selected - 1].get("encounter_id"))
	if encounter != null:
		hide()
		_plugin._open_game_system_record("encounter", encounter.encounter_id, encounter.resource_path)


func _binding() -> EmberInteract:
	var node := _target.get_node_or_null("FieldBattleBinding") as EmberInteract if is_instance_valid(_target) else null
	return node if node != null and node.get_script() == ENTRY else null


func _apply() -> void:
	if not is_instance_valid(_target) or _field.selected <= 0:
		return
	var host := _fields[_field.selected - 1]
	if not is_instance_valid(host) or not _root.is_ancestor_of(host):
		_error.text = "Площадка больше не находится на карте."
		return
	var existing := _binding()
	if existing == null and _target.has_node("FieldBattleBinding"):
		_error.text = "У объекта уже занят узел FieldBattleBinding."
		return
	for binding in _root.find_children("FieldBattleBinding", "Area3D", true, false):
		if binding != existing and binding.get_script() == ENTRY and binding.field_host() == host:
			_error.text = "Площадка уже привязана к объекту «%s»." % binding.get_parent().name
			return
	var encounter := EmberEncounterCatalog.definition(host.get("encounter_id"))
	if encounter == null or not encounter.validation_errors().is_empty():
		_error.text = "Встреча содержит ошибки. Проверьте её в «Игровых системах»."
		return
	var entered := _area.get_line_edit().text.trim_suffix(_area.suffix).strip_edges()
	if not entered.is_valid_float() or float(entered) < _area.min_value or float(entered) > _area.max_value:
		_error.text = "Введите ширину от 0,5 до 8 метров."
		return
	var width := float(entered)
	var next := ENTRY.new()
	next.name = "FieldBattleBinding"
	next.kind = "custom"
	next.note = "Начать бой · " + encounter.display_name
	next.activation_mode = "enter" if _mode.selected == 1 else "press"
	next.collision_layer = 0
	next.collision_mask = 0
	next.monitoring = false
	next.monitorable = false
	next.field_path = NodePath("../" + str(_target.get_path_to(host)))
	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	var target_scale := _target.global_basis.get_scale().abs()
	bounds.size = Vector3(width, 2.0, width) / target_scale.max(Vector3.ONE * 0.001)
	shape.name = "Shape"
	shape.shape = bounds
	var map := _root.get_node_or_null("Map") as EmberMapLoader if not _root is EmberMapLoader else _root as EmberMapLoader
	var at := _target.global_position
	var height: float = map.authored_terrain3d.data.get_surface_height(at) if map != null and map.authored_terrain3d != null and map.authored_terrain3d.data != null else at.y
	if is_finite(height):
		at.y = height
	shape.position = _target.to_local(at + Vector3.UP * 0.9)
	next.add_child(shape)
	_commit(next)


func _commit(next: EmberInteract) -> void:
	if not is_instance_valid(_target) or not is_instance_valid(_root):
		return
	var previous := _binding()
	if next == null and previous == null:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("Привязка боя к объекту", UndoRedo.MERGE_DISABLE, _root)
	undo.add_do_method(self, "_swap", _root, _target, previous, next)
	undo.add_undo_method(self, "_swap", _root, _target, next, previous)
	if next != null:
		undo.add_do_reference(next)
	if previous != null:
		undo.add_undo_reference(previous)
	undo.commit_action()
	hide()


func _swap(root: Node, target: Node, previous: EmberInteract, next: EmberInteract) -> void:
	if previous != null:
		target.remove_child(previous)
	if next != null:
		target.add_child(next)
		next.owner = root
		next.get_node("Shape").owner = root
	_plugin.update_overlays()
