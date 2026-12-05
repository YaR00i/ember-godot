@tool
extends VBoxContainer
## Same timing rows in the status draft and the item editor.

signal rules_changed(rules: Array[Dictionary])

const Spec := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")
var _rows: Array[Dictionary] = []
var _editable := true


func setup(rows: Variant, editable := true) -> void:
	_rows.clear()
	if rows is Array:
		for row in rows:
			if row is Dictionary:
				_rows.append(row.duplicate(true))
	_editable = editable
	_rebuild()


func rules() -> Array[Dictionary]:
	return _rows.duplicate(true)


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for index in _rows.size():
		var line := HBoxContainer.new()
		add_child(line)
		var row := _rows[index]
		line.add_child(_option(Spec.PARAMETERS, str(row.get("parameter", "speed")), func(key: String) -> void:
			_rows[index]["parameter"] = key
			if key == "speed":
				_rows[index]["filter"] = "all"
			_rebuild()
			rules_changed.emit(rules())
		))
		var filter := _option(Spec.FILTERS, str(row.get("filter", "all")), func(key: String) -> void:
			_rows[index]["filter"] = key
			rules_changed.emit(rules())
		)
		filter.disabled = not _editable or row.get("parameter", "") == "speed"
		line.add_child(filter)
		for key in ["flat", "percent"]:
			var value := SpinBox.new()
			value.name = "Timing" + str(key).capitalize()
			value.min_value = -9999
			value.max_value = 9999
			value.step = 1
			value.suffix = "%" if key == "percent" else "ед."
			value.tooltip_text = "Сумма процентов" if key == "percent" else "Фиксированная поправка"
			value.value = float(row.get(key, 0))
			value.editable = _editable
			value.value_changed.connect(func(number: float) -> void:
				_rows[index][key] = int(number)
				rules_changed.emit(rules())
			)
			line.add_child(value)
		var remove := Button.new()
		remove.text = "Удалить"
		remove.disabled = not _editable
		remove.pressed.connect(func() -> void:
			_rows.remove_at(index)
			_rebuild()
			rules_changed.emit(rules())
		)
		line.add_child(remove)
	var add := Button.new()
	add.name = "TimingAddModifier"
	add.text = "Добавить поправку времени"
	add.disabled = not _editable
	add.pressed.connect(func() -> void:
		_rows.append({"parameter": "recovery", "filter": "all", "flat": 0, "percent": 0})
		_rebuild()
		rules_changed.emit(rules())
	)
	add_child(add)


func _option(labels: Dictionary, selected: String, changed: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.disabled = not _editable
	for key in labels:
		var index := option.item_count
		option.add_item(labels[key])
		option.set_item_metadata(index, key)
		if selected == key:
			option.select(index)
	option.item_selected.connect(func(index: int) -> void: changed.call(str(option.get_item_metadata(index))))
	return option
