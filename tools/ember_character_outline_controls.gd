extends VBoxContainer

const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Profile = preload("res://scripts/ember_character_outline.gd")

var _visual: Visual
var _fields: Dictionary = {}
var _body: VBoxContainer
var _view: OptionButton
var _status: Label
var _save_button: Button
var _camera: Camera3D
var _previous_camera: Camera3D
var _loading := false


func setup(visual: Visual) -> void:
	_visual = visual
	set_process(false)
	var toggle := Button.new()
	toggle.name = "OpenCharacterShader"
	toggle.text = "Шейдер персонажа"
	toggle.toggle_mode = true
	add_child(toggle)
	toggle.toggled.connect(_show_settings)
	_body = VBoxContainer.new()
	_body.custom_minimum_size.x = 290.0
	add_child(_body)
	_body.hide()

	_view = OptionButton.new()
	_view.add_item("Лицо и волосы")
	_view.add_item("Весь персонаж")
	_view.item_selected.connect(_frame_preview)
	_body.add_child(_view)
	var title := Label.new()
	title.text = "Обводка"
	_body.add_child(title)
	_add_percent(&"width", "Толщина, %")
	_add_color(&"skin", "Лицо и кожа")
	_add_color(&"hair", "Волосы")
	_add_color(&"cloth", "Одежда")
	_add_percent(&"light_response", "Отклик на свет, %")
	_add_color(&"light_color", "Оттенок на свету")
	var lighting_title := Label.new()
	lighting_title.text = "Свет в игре"
	_body.add_child(lighting_title)
	if _visual.can_edit_hair_lighting():
		_add_percent(&"strand_glint_strength", "Сила бликов волос, %")
		_add_percent(&"local_band_strength", "Цветовое пятно ламп на волосах, %")
	_add_percent(&"skin_cast_shadow_mix", "Контраст падающих теней на коже, %")
	var buttons := HBoxContainer.new()
	_body.add_child(buttons)
	_save_button = Button.new()
	_save_button.name = "SaveCharacterShader"
	_save_button.text = "Сохранить"
	_save_button.pressed.connect(_save)
	buttons.add_child(_save_button)
	var reset := Button.new()
	reset.name = "ResetCharacterShader"
	reset.text = "По умолчанию"
	reset.pressed.connect(func():
		_fill(Profile.DEFAULTS)
		_preview())
	buttons.add_child(reset)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_status)
	_fill(_visual.character_outline_values())
	_save_button.disabled = true


func _row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var text := Label.new()
	text.text = caption
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	_body.add_child(row)
	return row


func _add_percent(key: StringName, caption: String) -> void:
	var field := SpinBox.new()
	field.name = key
	field.max_value = Profile.maximum(key) * 100.0
	field.step = 1.0
	field.custom_minimum_size.x = 76.0
	_row(caption).add_child(field)
	_fields[key] = field
	field.value_changed.connect(func(_value): _preview())


func _add_color(key: StringName, caption: String) -> void:
	var field := ColorPickerButton.new()
	field.name = key
	field.edit_alpha = false
	field.custom_minimum_size.x = 76.0
	field.tooltip_text = "Оттенок смешивается с цветом материала и света"
	_row(caption).add_child(field)
	_fields[key] = field
	field.color_changed.connect(func(_color): _preview())


func _fill(values: Dictionary) -> void:
	_loading = true
	for key in _fields:
		var field: Control = _fields[key]
		if field is SpinBox:
			field.value = float(values[key]) * 100.0
		else:
			field.color = values[key]
	_loading = false


func _preview() -> void:
	if _loading:
		return
	var values := {}
	for key in _fields:
		var field: Control = _fields[key]
		values[key] = field.value / 100.0 if field is SpinBox else field.color
	_visual.preview_character_outline(values)
	_status.text = "Изменения в предпросмотре"
	_save_button.disabled = false


func _save() -> void:
	var error := _visual.save_character_outline()
	_save_button.disabled = error == OK
	_status.text = "Сохранено для этого облика" if error == OK else error_string(error)


func _show_settings(opened: bool) -> void:
	_body.visible = opened
	set_process(opened)
	if opened:
		_previous_camera = get_viewport().get_camera_3d()
		if not is_instance_valid(_camera):
			_camera = Camera3D.new()
			_camera.fov = 32.0
			_camera.far = 4000.0
			_visual.avatar.add_child(_camera)
		_frame_preview(_view.selected)
		_camera.make_current()
	elif is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	elif is_instance_valid(_camera):
		_camera.clear_current()


func _process(_delta: float) -> void:
	if is_instance_valid(_visual):
		_frame_preview(_view.selected)


func _frame_preview(mode: int) -> void:
	if not is_instance_valid(_camera):
		return
	var axes := _visual.avatar.global_basis.orthonormalized()
	var unit := _visual.avatar.global_basis.y.length()
	var center := _visual.global_position + axes.y * _visual.height_m * unit * 0.53
	var offset := Vector3(0.75, 0.35, 3.0)
	var head := _visual.skeleton.find_bone(&"J_Bip_C_Head")
	if mode == 0 and head >= 0:
		center = _visual.skeleton.to_global(_visual.skeleton.get_bone_global_pose(head).origin) + axes.y * unit * 0.054
		offset = Vector3(0.22, 0.07, 0.76)
	_camera.look_at_from_position(center + axes * offset * unit, center, axes.y)
