extends PanelContainer
## Live values belong to the selected scene zone. Only the editor commits them.
const Zone = preload("res://scripts/ember_camera_zone.gd")

var _camera: Node
var _shoulder_value: SpinBox
var _zone_controls: VBoxContainer
var _picker: OptionButton
var _mode: OptionButton
var _fields := {}
var _status: Label
var _save: Button
var _zones: Array[Area3D] = []
var _zone: Area3D
var _follow := true
var _saving := false


func setup(camera: Node) -> void:
	_camera = camera
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	camera.add_child(overlay)
	overlay.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -307
	offset_right = -14
	offset_top = 110
	var panel := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		panel.add_theme_constant_override("margin_" + side, 12)
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)
	var title := Label.new()
	title.text = "Настройка камеры"
	layout.add_child(title)
	if _camera.has_exploration_test_presets():
		var row := HBoxContainer.new()
		layout.add_child(row)
		var label := Label.new()
		label.text = "Смещение кадра · 7"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_shoulder_value = SpinBox.new()
		_shoulder_value.custom_minimum_size.x = 92
		_shoulder_value.min_value = -_camera.SHOULDER_OFFSET_LIMIT
		_shoulder_value.max_value = _camera.SHOULDER_OFFSET_LIMIT
		_shoulder_value.step = _camera.SHOULDER_OFFSET_STEP
		_shoulder_value.suffix = "м"
		_shoulder_value.tooltip_text = "Сдвигает камеру влево или вправо в виде от третьего лица."
		_shoulder_value.value_changed.connect(_camera.set_shoulder_offset_metres)
		row.add_child(_shoulder_value)
	_zone_controls = VBoxContainer.new()
	_zone_controls.add_theme_constant_override("separation", 6)
	layout.add_child(_zone_controls)
	_picker = OptionButton.new()
	_zone_controls.add_child(_picker)
	_picker.item_selected.connect(_select_zone)
	_mode = OptionButton.new()
	for name_ru in ["Изометрия", "Сзади", "Сбоку", "Кадр сцены"]:
		_mode.add_item(name_ru)
	_zone_controls.add_child(_mode)
	_mode.item_selected.connect(func(index: int):
		if is_instance_valid(_zone):
			_zone.view_mode = index)
	for field in Zone.TUNING:
		var spec: Array = Zone.TUNING[field]
		var row := HBoxContainer.new()
		_zone_controls.add_child(row)
		var label := Label.new()
		label.text = spec[0]
		if field == "return_seconds":
			label.tooltip_text = "Отрицательное значение повторяет время входа в кадр."
		if field in ["view_distance", "view_fov"]:
			label.tooltip_text = "0 — значение ракурса по умолчанию."
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var input := SpinBox.new()
		input.custom_minimum_size.x = 92
		input.min_value = spec[1]
		input.max_value = spec[2]
		input.step = spec[3]
		input.suffix = spec[4]
		input.value_changed.connect(func(value: float):
			if is_instance_valid(_zone):
				_zone.set(field, value))
		row.add_child(input)
		_fields[field] = input
	var replay := Button.new()
	replay.text = "Повторить переход"
	_zone_controls.add_child(replay)
	replay.pressed.connect(func(): _camera.replay_zone_transition())
	_save = Button.new()
	_save.text = "Сохранить зону"
	_zone_controls.add_child(_save)
	_save.pressed.connect(_save_zone)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_zone_controls.add_child(_status)
	if EngineDebugger.is_active():
		EngineDebugger.register_message_capture("ember_camera", _capture)
	hide()


func _exit_tree() -> void:
	if EngineDebugger.is_active() and EngineDebugger.has_capture("ember_camera"):
		EngineDebugger.unregister_message_capture("ember_camera")


func toggle() -> void:
	visible = not visible
	if not visible:
		if not is_instance_valid(_shoulder_value) or not _follow:
			_camera.set_camera_preview(null)
		return
	_picker.clear()
	_picker.add_item("Текущая зона по триггеру")
	_zones.clear()
	var scene := get_tree().current_scene
	for candidate in get_tree().get_nodes_in_group("ember_camera_zones"):
		if scene != null and scene.is_ancestor_of(candidate):
			_zones.append(candidate)
			_picker.add_item(candidate.camera_label if not candidate.camera_label.is_empty() else candidate.name)
	_picker.select(0)
	_zone_controls.visible = not is_instance_valid(_shoulder_value) or not _zones.is_empty()
	_follow = true
	if is_instance_valid(_shoulder_value):
		_show_zone(_camera.current_camera_zone() as Area3D)
	else:
		_select_zone(0)
	_status.text = ""


func _process(_delta: float) -> void:
	if not visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if is_instance_valid(_shoulder_value) and focus != _shoulder_value.get_line_edit():
		_shoulder_value.set_value_no_signal(_camera.shoulder_offset_metres())
	if not _follow:
		return
	var zone := _camera.current_camera_zone() as Area3D
	if _zone != zone and not focus is LineEdit:
		_show_zone(zone)


func _select_zone(index: int) -> void:
	_follow = index == 0
	var selected := _camera.current_camera_zone() as Area3D if _follow else _zones[index - 1]
	_camera.set_camera_preview(null if _follow else selected)
	_show_zone(selected)


func _show_zone(zone: Area3D) -> void:
	_zone = zone
	var available := is_instance_valid(zone)
	_mode.disabled = not available
	_save.disabled = not available or _saving
	for field in _fields:
		_fields[field].editable = available
	if not available:
		return
	_mode.select(zone.view_mode)
	for field in _fields:
		_fields[field].set_value_no_signal(zone.get(field))


func _save_zone() -> void:
	if not is_instance_valid(_zone) or _saving:
		return
	if not EngineDebugger.is_active():
		_status.text = "Запусти сцену из редактора через F6, чтобы сохранить."
		return
	var scene := get_tree().current_scene
	_saving = true
	_save.disabled = true
	EngineDebugger.send_message("ember_camera:apply", [scene.scene_file_path, scene.get_path_to(_zone), _zone.tuning()])
	_status.text = "Сохранение в редакторе…"


func _capture(message: String, data: Array) -> bool:
	if message != "result" or data.is_empty() or not data[0] is Dictionary:
		return false
	_saving = false
	_save.disabled = not is_instance_valid(_zone)
	_status.text = str(data[0].get("message", ""))
	return true
