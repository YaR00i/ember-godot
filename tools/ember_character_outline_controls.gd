extends VBoxContainer

const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Profile = preload("res://scripts/ember_character_outline.gd")

var _visual: Visual
var _fields: Dictionary = {}
var _body: VBoxContainer
var _finishes := {}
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
	var clothing := Button.new()
	clothing.text = "Одежда и фурнитура…"
	clothing.pressed.connect(_edit_clothing)
	_body.add_child(clothing)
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


func _edit_clothing() -> void:
	var slots := _visual.clothing_slots()
	if slots.is_empty():
		_status.text = "В этом облике нет материалов одежды."
		return
	_view.select(1)
	_frame_preview(1)
	var dialog := AcceptDialog.new()
	dialog.title = "Одежда и фурнитура"
	dialog.ok_button_text = "Готово"
	dialog.exclusive = false
	var panel := VBoxContainer.new()
	dialog.add_child(panel)
	var select := OptionButton.new()
	var ids := slots.keys()
	ids.sort()
	for id in ids: select.add_item(id)
	panel.add_child(select)
	var options := HBoxContainer.new()
	panel.add_child(options)
	var fields := {}
	var labels := ["Шероховатость","Металличность","Блеск волокон"]
	var state := {"loading":false}
	var auto_fibre := CheckBox.new()
	auto_fibre.text = "Авто"
	for i in Profile.FINISH_KEYS.size():
		var key: String = Profile.FINISH_KEYS[i]
		var row := HBoxContainer.new()
		var caption := Label.new()
		caption.text = labels[i]
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spin := SpinBox.new()
		spin.min_value = 0.0
		spin.max_value = 1.0
		spin.step = 0.01
		if key == "fabric_sheen":
			auto_fibre.tooltip_text = "Подбирать блеск волокон по шероховатости."
			row.add_child(auto_fibre)
			auto_fibre.toggled.connect(func(enabled):
				spin.editable = not enabled
				if state.loading: return
				var id: String = ids[select.selected]
				if not _finishes.has(id): _finishes[id] = {}
				_finishes[id][key] = -1.0 if enabled else spin.value
				_preview())
		row.add_child(caption)
		row.add_child(spin)
		panel.add_child(row)
		fields[key] = spin
		spin.value_changed.connect(func(value):
			if state.loading: return
			var id: String = ids[select.selected]
			if not _finishes.has(id): _finishes[id] = {}
			_finishes[id][key] = value
			_preview())
	var fill := func(_index: int):
		state.loading = true
		var id: String = ids[select.selected]
		for key in fields:
			var value: float = _finishes.get(id,{}).get(key,slots[id][key])
			if key == "fabric_sheen":
				auto_fibre.button_pressed = value < 0.0
				fields[key].editable = value >= 0.0
				if value < 0.0: value = smoothstep(0.64,0.86,_finishes.get(id,{}).get("finish_roughness",slots[id].finish_roughness))
			fields[key].value = value
		state.loading = false
	select.item_selected.connect(fill)
	for preset in Profile.FINISH_PRESETS:
		var button := Button.new()
		button.text = preset
		button.pressed.connect(func():
			var values := {}
			for i in Profile.FINISH_KEYS.size():
				values[Profile.FINISH_KEYS[i]] = Profile.FINISH_PRESETS[preset][i]
			_finishes[ids[select.selected]] = values
			fill.call(select.selected)
			_preview())
		options.add_child(button)
	var restore := Button.new()
	restore.text = "Вернуть материал модели"
	restore.pressed.connect(func():
		_finishes.erase(ids[select.selected])
		fill.call(select.selected)
		_preview())
	panel.add_child(restore)
	fill.call(0)
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free())
	dialog.popup_centered(Vector2i(415,245))
	# Leave the character visible while adjusting a surface.
	dialog.position.x = 16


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
	_finishes = values.get("finishes",{}).duplicate(true)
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
	var values := {"finishes": _finishes}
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
