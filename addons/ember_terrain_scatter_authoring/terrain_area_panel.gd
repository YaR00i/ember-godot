@tool
extends VBoxContainer

const PRESETS_META := &"ember_scatter_presets"

var _area: Node
var _scatter: Node
var _history: EditorUndoRedoManager
var _draft: Resource
var _form := VBoxContainer.new()
var _status := Label.new()
var _active_profile := Label.new()
var _apply: Button
var _rebuild: Button
var _seed: SpinBox


func configure(area: Node, history: EditorUndoRedoManager) -> void:
	_area = area
	_history = history
	_scatter = area.get_node_or_null(area.get("scatter_node"))
	if not is_instance_valid(_scatter) or not _scatter.is_class("TerrainScatter"):
		_scatter = area.get_parent()
	while _scatter != null and not _scatter.is_class("TerrainScatter"):
		_scatter = _scatter.get_parent()

	var title := Label.new()
	title.text = "Участок природы"
	title.add_theme_font_size_override("font_size", 17)
	add_child(title)
	add_child(_active_profile)
	var presets := _available_presets()
	if not presets.is_empty():
		var picker := OptionButton.new()
		picker.add_item("Выбрать заготовку…")
		for preset: Resource in presets:
			picker.add_item(preset.resource_name)
		picker.item_selected.connect(_choose_preset.bind(presets))
		add_child(picker)

	_seed = _number(self, "Вариант расстановки", 0.0, 2147483647.0, 1.0)
	_seed.tooltip_text = "Одинаковое число воспроизводит ту же расстановку при тех же настройках."
	_seed.value_changed.connect(func(value: float): _draft.set("global_seed", int(value)); _mark_draft())
	_button(self, "Другой вариант", func(): _seed.value = randi_range(0, 2147483647))
	add_child(_form)
	var actions := HFlowContainer.new()
	add_child(actions)
	_apply = _button(actions, "Применить профиль", _apply_profile)
	_rebuild = _button(actions, "Пересчитать расстановку", _rescat)
	_rebuild.tooltip_text = "Пересчитывает области текущего TerrainScatter. Операцию можно отменить."
	_button(actions, "Вернуть сохранённый", _reset_draft)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_reset_draft()


func _reset_draft() -> void:
	if is_instance_valid(_area) and _area.get("profile") is Resource:
		var profile: Resource = _area.get("profile")
		_load_draft(profile)
		_update_active_profile(profile)
		_apply.disabled = true
		_status.text = ""



func _available_presets() -> Array:
	var presets: Array = _area.get_meta(PRESETS_META, [])
	if not presets.is_empty() or not is_instance_valid(_scatter):
		return presets
	var terrain := _scatter.get_node_or_null(_scatter.get("terrain_path")) as Terrain3D
	if terrain == null or terrain.assets == null:
		return []
	if not terrain.assets.get_meta(&"ember_nature_scatter_assets", false):
		return []
	var directory := "res://world_look/meadow/scatter_profiles/"
	return [load(directory + "open_meadow.tres"), load(directory + "meadow.tres"),
		load(directory + "rocky_meadow.tres")]

func _choose_preset(index: int, presets: Array) -> void:
	if index > 0 and index <= presets.size():
		_load_draft(presets[index - 1])
		if _area.has_meta(&"ember_scatter_min_height"):
			for layer: Resource in _draft.get("layers"):
				layer.set("height_min", _area.get_meta(&"ember_scatter_min_height"))
		_mark_draft()


func _load_draft(profile: Resource) -> void:
	_draft = profile.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_seed.set_value_no_signal(int(_draft.get("global_seed")))
	for old in _form.get_children():
		_form.remove_child(old)
		old.queue_free()
	for layer: Resource in _draft.get("layers"):
		_add_layer(layer)


func _add_layer(layer: Resource) -> void:
	var name := String(layer.get("layer_name"))
	var section := FoldableContainer.new()
	section.title = name
	section.folded = _form.get_child_count() > 0
	_form.add_child(section)
	var fields := VBoxContainer.new()
	section.add_child(fields)
	var enabled := CheckButton.new()
	enabled.text = "Расставлять"
	enabled.button_pressed = layer.get("enabled")
	enabled.toggled.connect(func(value: bool): layer.set("enabled", value); _mark_draft())
	fields.add_child(enabled)

	_field(fields, layer, "density", "Густота, шт/м²", 0.0, 60.0, 0.001)
	_field(fields, layer, "min_spacing", "Расстояние, м", 0.0, 25.0, 0.05)
	_field(fields, layer, "scale_min", "Размер от", 0.01, 5.0, 0.01)
	_field(fields, layer, "scale_max", "Размер до", 0.01, 5.0, 0.01)
	if layer.get("noise_enabled"):
		var field := _field(fields, layer, "noise_threshold", "Просветы между пятнами", 0.0, 1.0, 0.01)
		field.tooltip_text = "Чем выше порог, тем больше открытой земли между пятнами."
	_field(fields, layer, "clump_amount", "Доля объектов в группах", 0.0, 1.0, 0.01)
	_field(fields, layer, "clump_radius", "Радиус групп, м", 0.1, 50.0, 0.1)

	var variants := HFlowContainer.new()
	fields.add_child(variants)
	var ids: PackedInt32Array = layer.get("mesh_ids")
	var weights: PackedFloat32Array = layer.get("variant_weights")
	for i in ids.size():
		var toggle := CheckBox.new()
		toggle.text = _variant_name(ids[i])
		toggle.button_pressed = i >= weights.size() or weights[i] > 0.0
		toggle.tooltip_text = "Удельный вес варианта можно точно настроить в обычном инспекторе слоя."
		var active_weight := weights[i] if i < weights.size() and weights[i] > 0.0 else 1.0
		toggle.toggled.connect(_toggle_variant.bind(layer, i, active_weight))
		variants.add_child(toggle)


func _variant_name(id: int) -> String:
	if is_instance_valid(_scatter):
		var terrain := _scatter.get_node_or_null(_scatter.get("terrain_path"))
		if is_instance_valid(terrain) and terrain.get("assets"):
			var asset: Resource = terrain.get("assets").call("get_mesh_asset", id)
			if asset:
				return String(asset.get("name")).trim_prefix("Scatter · ")
	return "Меш %d" % id


func _toggle_variant(active: bool, layer: Resource, index: int, active_weight: float) -> void:
	var weights: PackedFloat32Array = layer.get("variant_weights")
	while weights.size() <= index:
		weights.append(1.0)
	weights[index] = active_weight if active else 0.0
	layer.set("variant_weights", weights)
	_mark_draft()


func _mark_draft() -> void:
	_apply.disabled = false
	_status.text = "Есть изменения профиля."


func _apply_profile() -> void:
	if not is_instance_valid(_area):
		return
	for layer: Resource in _draft.get("layers"):
		var min_size: float = layer.get("scale_min")
		var max_size: float = layer.get("scale_max")
		if min_size > max_size:
			_status.text = "У слоя «%s» нижняя граница размера больше верхней." % layer.get("layer_name")
			return
		var ids: PackedInt32Array = layer.get("mesh_ids")
		var weights: PackedFloat32Array = layer.get("variant_weights")
		if layer.get("enabled") and weights.size() >= ids.size() and not Array(weights).any(func(weight: float): return weight > 0.0):
			_status.text = "Выбери хотя бы один вариант в слое «%s» или выключи слой." % layer.get("layer_name")
			return

	var current: Resource = _area.get("profile")
	var next := _draft.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_history.create_action("Ember · Применить профиль природы", UndoRedo.MERGE_DISABLE, _area)
	_history.add_do_property(_area, "profile", next)
	_history.add_undo_property(_area, "profile", current)
	_history.commit_action()
	_update_active_profile(next)
	_apply.disabled = true
	_status.text = "Профиль применён. Пересчитай расстановку, чтобы увидеть изменения."

func _update_active_profile(profile: Resource) -> void:
	_active_profile.text = "Профиль: " + (profile.resource_name if not profile.resource_name.is_empty() else "Свой")


func _rescat() -> void:
	if not is_instance_valid(_area) or not is_instance_valid(_scatter):
		return
	if not _apply.disabled:
		_status.text = "Сначала примени текущие правки профиля."
		return
	if _scatter.call("is_busy"):
		_status.text = "Scatter ещё считает предыдущую операцию."
		return

	_rebuild.disabled = true
	_status.text = "Расстановка…"
	_scatter.call("scatter_all")
	await get_tree().process_frame
	while is_inside_tree() and is_instance_valid(_scatter) and _scatter.call("is_busy"):
		await get_tree().process_frame
	if is_inside_tree():
		_rebuild.disabled = false
		_status.text = "Расстановка обновлена. Ctrl+S сохраняет карту."


func _field(parent: Container, layer: Resource, key: String, label: String, low: float, high: float, step: float) -> SpinBox:
	var control := _number(parent, label, low, high, step)
	control.set_value_no_signal(layer.get(key))
	control.value_changed.connect(func(value: float): layer.set(key, value); _mark_draft())
	return control


func _number(parent: Container, label_text: String, low: float, high: float, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var value := SpinBox.new()
	value.min_value = low
	value.max_value = high
	value.step = step
	row.add_child(value)
	return value


func _button(parent: Container, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
