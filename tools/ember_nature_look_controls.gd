extends PanelContainer
## In-game authoring controls for the same water material and map atmosphere.
signal water_applied

const PATH := "user://ember_nature_looks.cfg"
const DayCycle := preload("res://tools/ember_nature_day_cycle.gd")
const WATER := {
	"Солнечный блик": {
		"water_glint_strength": ["Сила блика", 0.0, 3.0, 0.01],
		"ember_glint_coverage": ["Размер блика", 0.0, 1.0, 0.01],
		"water_glint_edge_softness": ["Мягкость края", 0.0, 1.0, 0.01],
		"ember_glint_crest_bias": ["Привязка к гребням", 0.0, 1.0, 0.01],
		"water_glint_tint": ["Оттенок блика"],
		"water_glint_shore_fade": ["Ослабление у берега", 0.0, 1.0, 0.01],
	},
	"Цвет и глубина": {
		"color_shallow": ["Мелководье"],
		"color_deep": ["Глубокая вода"],
		"water_color_start_m": ["Начало перехода, м", 0.0, 15.0, 0.05],
		"max_visible_depth": ["Цвет глубины с, м", 0.1, 45.0, 0.05],
		"water_color_softness": ["Мягкость перехода", 0.0, 1.0, 0.01],
		"transparency": ["Прозрачность у поверхности", 0.0, 1.0, 0.01],
		"water_density": ["Оптическая плотность", 0.0, 6.0, 0.05],
		"refraction_intensity": ["Преломление", 0.0, 0.8, 0.01],
	},
	"Рассеяние света": {
		"water_scatter_color": ["Цвет света в толще"],
		"water_scatter_strength": ["Сила рассеяния", 0.0, 2.0, 0.01],
		"water_scatter_range_m": ["Глубина рассеяния, м", 0.1, 12.0, 0.05],
		"water_caustic_gain": ["Световой рисунок на дне", 0.0, 2.0, 0.01],
	},
	"Отражение и кромка": {
		"water_sky_reflection": ["Отражение неба", 0.0, 1.0, 0.01],
		"water_cloud_reflection": ["Контраст облаков в отражении", 0.0, 1.0, 0.01],
		"ssr_mix_strength": ["Отражение объектов", 0.0, 1.0, 0.01],
		"water_fresnel": ["Усиление отражения под углом", 0.0, 1.0, 0.01],
		"water_reflection_softness": ["Мягкость отражения", 0.0, 1.0, 0.01],
		"border_color": ["Цвет пены"],
		"water_foam_strength": ["Сила пены", 0.0, 2.0, 0.01],
		"water_foam_width": ["Ширина пенной кромки", 0.25, 2.0, 0.01],
		"water_contact_foam": ["Пена вокруг предметов", 0.0, 2.0, 0.01],
	},
}
const ATMOSPHERE := {
	"Дальняя дымка": {
		"fog_enabled": ["Дымка", true],
		"fog_light_color": ["Цвет дымки"],
		"fog_strength": ["Плотность дымки", 0.0, 1.0, 0.01],
		"fog_depth_begin": ["Начало дымки, м", 0.0, 240.0, 1.0],
		"fog_depth_end": ["Полная дымка с, м", 1.0, 800.0, 1.0],
		"fog_sky_affect": ["Затухание неба за дымкой", 0.0, 1.0, 0.01],
		"fog_aerial": ["Цвет неба в дымке", 0.0, 1.0, 0.01],
		"fog_sun_scatter": ["Свет солнца в дымке", 0.0, 1.0, 0.01],
	},
	"Объёмный свет": {
		"volumetric_fog_enabled": ["Объёмный туман", true],
		"volumetric_fog_albedo": ["Цвет объёмного тумана"],
		"volumetric_fog_density_m": ["Плотность, 1/м", 0.0, 0.04, 0.0005],
		"volumetric_fog_range_m": ["Дальность, м", 12.0, 240.0, 1.0],
		"volumetric_anisotropy": ["Свет навстречу камере", -0.9, 0.9, 0.01],
		"volumetric_sky_affect": ["Объёмный свет поверх неба", 0.0, 1.0, 0.01],
		"light_volumetric_fog_energy": ["Сила солнца / луны в тумане", 0.0, 8.0, 0.05],
		"sky_sunbeam_strength": ["Просветы между облаками", 0.0, 2.0, 0.05],
	},
	"Облака": {
		"sky_clouds_enabled": ["Облака", true],
		"sky_cloud_highlight": ["Цвет на свету"],
		"sky_cloud_shade": ["Цвет в тени"],
		"sky_cloud_cover": ["Облачность", 0.1, 0.95, 0.01],
		"sky_cloud_speed_m": ["Скорость, м/с", 0.0, 16.0, 0.25],
		"sky_cloud_shadow_strength": ["Тень от облаков", 0.0, 0.65, 0.01],
	},
}

const HELP := {
	"water_glint_strength": "Яркость прямого блика на всех водоёмах. 0 выключает блик, 1 даёт исходную силу. Отражения остаются видны.",
	"ember_glint_coverage": "Увеличивает пятно, на которое попадает прямой блик.",
	"water_glint_edge_softness": "Слева край блика резче. Справа яркость плавнее сходит на воду.",
	"ember_glint_crest_bias": "Сдвигает светлые пятна к вершинам волн. Размер блика в ложбинах уменьшается.",
	"water_glint_tint": "Множитель цвета фактического света. Белый сохраняет оттенок солнца или луны.",
	"water_glint_shore_fade": "Убавляет прямой блик в самой мелкой воде у морского берега.",
	"color_shallow": "Собственный оттенок воды ближе к поверхности. Сильнее виден, если прикрыть дно.",
	"color_deep": "Оттенок воды, когда путь света через толщу воды достаточно длинный.",
	"water_color_start_m": "До этой отметки по пути света сохраняется оттенок мелководья.",
	"max_visible_depth": "К этой отметке по пути света цвет достигает глубокого оттенка. При пологом взгляде путь длиннее.",
	"water_color_softness": "Сглаживает края перехода между цветом мелководья и глубины.",
	"transparency": "Видимость дна на мелководье. 0 показывает цвет воды, 1 максимально открывает дно.",
	"water_density": "Как быстро скрывается дно в толще. Увеличь, чтобы вода оставалась прозрачной у края и плотной вдали.",
	"refraction_intensity": "Насколько рябь сдвигает изображение дна под водой. Речная оптика сохраняет свой профиль течения.",
	"water_scatter_color": "Оттенок света внутри воды. Например, зеленоватый отсвет на просвет.",
	"water_scatter_strength": "Сила этого отсвета. Работает отдельно от солнечного пятна и каустики.",
	"water_scatter_range_m": "Через какую толщу воды отсвет набирает силу. При меньшем числе проявится раньше.",
	"water_caustic_gain": "Яркость движущихся светлых прожилок на дне.",
	"water_sky_reflection": "Сколько неба видно в поверхности. Выше — более зеркальная вода.",
	"water_cloud_reflection": "Выразительность облаков внутри отражения неба.",
	"ssr_mix_strength": "Сила отражения видимых камерой героев, берегов, мостов и деревьев.",
	"water_fresnel": "При высоком значении отражение сильнее при взгляде вдаль и слабее при взгляде сверху.",
	"water_reflection_softness": "Уводит мелкие детали из отражения. Прямой блик регулируется отдельно.",
	"border_color": "Оттенок коротких полос пены у линии касания с сушей.",
	"water_foam_strength": "Общая яркость пены у берега, у препятствий и в следе.",
	"water_foam_width": "Как широко пена покрывает мелководье возле суши и неподвижных препятствий.",
	"water_contact_foam": "Насколько заметна пена у опор, ног героев и плывущих предметов.",
	"fog_enabled": "Дальняя дымка отделяет дальние планы от ближних.",
	"fog_light_color": "Оттенок дальней дымки.",
	"fog_strength": "Сколько деталей поглощает дымка вдали.",
	"fog_depth_begin": "Расстояние от камеры, на котором начинается дальняя дымка.",
	"fog_depth_end": "Расстояние, к которому дымка достигает выбранной плотности.",
	"fog_sky_affect": "Насколько дальняя дымка прикрывает небо. Ночная палитра ослабляет этот вклад.",
	"fog_aerial": "Сколько оттенка неба примешивается к цвету дальней дымки.",
	"fog_sun_scatter": "Насколько обычная дымка теплеет по направлению к солнцу.",
	"volumetric_fog_enabled": "Объёмный воздух ловит свет и тени деревьев. Эффект доступен в Forward+.",
	"volumetric_fog_albedo": "Цвет освещённого объёмного воздуха.",
	"volumetric_fog_density_m": "Количество дымки в воздухе. Больше — виднее лучи, но сильнее закрывается фон.",
	"volumetric_fog_range_m": "Дальность объёмного света от камеры.",
	"volumetric_anisotropy": "Насколько ярче лучи при взгляде к источнику света.",
	"volumetric_sky_affect": "Вклад объёмного света поверх неба.",
	"light_volumetric_fog_energy": "Сила света в тумане. 0 гасит вклад солнца или луны в объём.",
	"sky_sunbeam_strength": "Сила просветов по рисунку облаков. Большее значение выделяет освещённые участки воздуха.",
	"sky_clouds_enabled": "Видимость общего рисунка облаков, их теней и вклада в отражение воды.",
	"sky_cloud_highlight": "Цвет освещённой стороны облаков.",
	"sky_cloud_shade": "Цвет затенённых участков облаков.",
	"sky_cloud_cover": "Какая часть неба занята облаками.",
	"sky_cloud_speed_m": "Скорость общего рисунка в небе, отражении и облачных тенях.",
	"sky_cloud_shadow_strength": "Насколько облако затемняет землю под собой.",
}

var _map: EmberMapLoader
var _material: ShaderMaterial
var _defaults: Dictionary
var _fields: Dictionary
var _controls := {"water": {}, "atmosphere": {}}
var _presets: Dictionary
var _names: Dictionary
var _messages: Dictionary
var _hints: Dictionary
var day_cycle: DayCycle


func setup(map: EmberMapLoader, material: ShaderMaterial) -> void:
	_map = map
	_material = material
	_fields = {"water": {}, "atmosphere": {}}
	for scope: String in ["water", "atmosphere"]:
		var groups := WATER if scope == "water" else ATMOSPHERE
		for group: Dictionary in groups.values():
			_fields[scope].merge(group)
		_defaults[scope] = _snapshot(scope)
	name = "NatureLookPanel"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -24.0
	offset_top = 121.0
	custom_minimum_size.x = 475.0
	day_cycle = DayCycle.new()
	add_child(day_cycle)
	day_cycle.setup(map)
	var tabs := TabContainer.new()
	add_child(tabs)
	_build_page(tabs, "water", "Вода", WATER)
	_build_page(tabs, "atmosphere", "Атмосфера", ATMOSPHERE)
	var config := _read_config()
	_build_clock_page(tabs, config)
	for scope: String in _fields:
		var selected := str(config.get_value("active", scope, ""))
		if config.has_section(_section(scope, selected)):
			_apply(scope, config, selected)
		_refresh_presets(scope, config, selected)
	hide()


func _build_clock_page(tabs: TabContainer, config: ConfigFile) -> void:
	var page := VBoxContainer.new()
	page.name = "Сутки"
	tabs.add_child(page)
	day_cycle.hour = _clock_value(config, "hour", 12.0, 0.0, 23.99)
	day_cycle.minutes_per_day = _clock_value(config, "minutes", 6.0, 0.5, 60.0)
	day_cycle.path_rotation = _clock_value(config, "rotation", -32.0, -180.0, 180.0)
	day_cycle.noon_elevation = _clock_value(config, "height", 64.0, 10.0, 85.0)

	var description := Label.new()
	description.text = "Перетащи часы для выбора времени. Запусти ход суток, чтобы солнце и тени двигались сами."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(description)
	var clock := Label.new()
	clock.name = "ClockReadout"
	page.add_child(clock)
	var hours := HSlider.new()
	hours.name = "ClockHour"
	hours.max_value = 23.99
	hours.step = 0.01
	hours.tooltip_text = "0 — полночь, 6 — восход, 12 — полдень, 18 — закат."
	hours.value_changed.connect(day_cycle.seek)
	page.add_child(hours)

	var options := [
		["Длительность суток, мин", "minutes_per_day", 0.5, 60.0, 0.5,
			"Сколько реальных минут длится полный ход суток."],
		["Высота солнца в полдень, °", "noon_elevation", 10.0, 85.0, 1.0,
			"Больше — солнце днём выше и тени короче. Меньше — ход по низкой дуге."],
		["Поворот небесного пути, °", "path_rotation", -180.0, 180.0, 1.0,
			"Поворачивает восход, полдень и закат относительно острова."],
	]
	for field: Array in options:
		var row := HBoxContainer.new()
		page.add_child(row)
		var label := Label.new()
		label.text = field[0]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.tooltip_text = field[5]
		row.add_child(label)
		var number := SpinBox.new()
		number.name = field[1]
		number.min_value = field[2]
		number.max_value = field[3]
		number.step = field[4]
		number.value = day_cycle.get(field[1])
		number.tooltip_text = field[5]
		number.value_changed.connect(_change_clock_setting.bind(field[1]))
		row.add_child(number)

	var buttons := HBoxContainer.new()
	page.add_child(buttons)
	var run := CheckButton.new()
	run.name = "RunClock"
	run.text = "Ход суток"
	run.toggled.connect(day_cycle.play)
	buttons.add_child(run)
	var stop := Button.new()
	stop.name = "LeaveClock"
	stop.text = "Вернуться к пресету"
	stop.pressed.connect(day_cycle.stop)
	buttons.add_child(stop)
	var save := Button.new()
	save.name = "SaveClock"
	save.text = "Сохранить цикл"
	buttons.add_child(save)
	var status := Label.new()
	page.add_child(status)
	_messages["cycle"] = status
	save.pressed.connect(_save_clock)
	day_cycle.updated.connect(func() -> void:
		var time := floori(day_cycle.hour * 60.0)
		clock.text = "%02d:%02d · %s" % [time / 60, time % 60,
			"Солнце %.1f°" % day_cycle.solar_elevation if day_cycle.active else "Свет из пресета"]
		hours.set_value_no_signal(day_cycle.hour)
		run.set_pressed_no_signal(day_cycle.running)
		stop.disabled = not day_cycle.active)
	if config.get_value("cycle", "active", false) == true:
		day_cycle.seek(day_cycle.hour)
	else:
		day_cycle.updated.emit()


func _clock_value(config: ConfigFile, key: String, fallback: float, lower: float, upper: float) -> float:
	var value: Variant = config.get_value("cycle", key, fallback)
	return clampf(float(value), lower, upper) if (value is float or value is int) and is_finite(float(value)) else fallback


func _change_clock_setting(value: float, field: String) -> void:
	day_cycle.set(field, value)
	day_cycle.seek(day_cycle.hour)


func _save_clock() -> void:
	var config := _read_config()
	config.set_value("cycle", "hour", day_cycle.hour)
	config.set_value("cycle", "minutes", day_cycle.minutes_per_day)
	config.set_value("cycle", "rotation", day_cycle.path_rotation)
	config.set_value("cycle", "height", day_cycle.noon_elevation)
	config.set_value("cycle", "active", day_cycle.active)
	if _write_config(config, "cycle"):
		_messages["cycle"].text = "Время и параметры суток сохранены."


func _build_page(tabs: TabContainer, scope: String, caption: String, groups: Dictionary) -> void:
	var page := VBoxContainer.new()
	page.name = caption
	tabs.add_child(page)
	if scope == "atmosphere":
		var profiles := OptionButton.new()
		profiles.name = "WorldLight"
		profiles.add_item("Свет карты", EmberLights.MAP_LIGHT)
		for preset: int in EmberLights.WORLD_LIGHT_ORDER:
			profiles.add_item(EmberLights.MATERIAL_LIGHT_PRESETS[preset].name, preset)
		profiles.item_selected.connect(func(index: int) -> void:
			_map.apply_world_light(EmberLights.MAP_LIGHT if index == 0 else profiles.get_item_id(index)))
		profiles.add_item("Суточный цикл", 4)
		profiles.set_item_disabled(profiles.item_count - 1, true)
		page.add_child(profiles)
		_map.world_light_changed.connect(_refresh_light_choice.bind(profiles))
		_refresh_light_choice(profiles)
	var hint := Label.new()
	hint.text = "Наведи на параметр, чтобы узнать, что он меняет."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 42.0
	_hints[scope] = hint
	page.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = minf(340.0, get_viewport_rect().size.y * 0.44)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	for group: String in groups:
		var heading := Label.new()
		heading.text = group
		fields.add_child(heading)
		for key: String in groups[group]:
			_add_field(fields, scope, key, groups[group][key])
	var row := HBoxContainer.new()
	page.add_child(row)
	var presets := OptionButton.new()
	presets.name = "SavedLooks"
	presets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_presets[scope] = presets
	row.add_child(presets)
	var load_button := Button.new()
	load_button.text = "Применить"
	load_button.pressed.connect(_load_selected.bind(scope))
	row.add_child(load_button)
	var save_row := HBoxContainer.new()
	page.add_child(save_row)
	var set_name := LineEdit.new()
	set_name.name = "LookName"
	set_name.max_length = 40
	set_name.placeholder_text = "Имя набора"
	set_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_names[scope] = set_name
	save_row.add_child(set_name)
	var save_button := Button.new()
	save_button.name = "SaveLook"
	save_button.text = "Сохранить"
	save_button.pressed.connect(_save_set.bind(scope))
	save_row.add_child(save_button)
	set_name.text_changed.connect(func(value: String) -> void:
		save_button.text = "Обновить" if _has_name(scope, value.strip_edges()) else "Сохранить")
	presets.item_selected.connect(func(_index: int) -> void:
		set_name.text = _selected(scope)
		save_button.text = "Обновить" if not set_name.text.is_empty() else "Сохранить")
	var message := Label.new()
	_messages[scope] = message
	page.add_child(message)


func _add_field(fields: VBoxContainer, scope: String, key: String, definition: Array) -> void:
	var row := HBoxContainer.new()
	fields.add_child(row)
	var caption := Label.new()
	caption.text = definition[0]
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var value: Variant = _current(scope, key)
	var control: Control
	if definition.size() == 1:
		var picker := ColorPickerButton.new()
		picker.color = value
		picker.edit_alpha = false
		picker.custom_minimum_size.x = 110.0
		picker.color_changed.connect(_change_value.bind(scope, key))
		control = picker
	elif definition.size() == 2:
		var toggle := CheckButton.new()
		toggle.button_pressed = value
		toggle.toggled.connect(_change_value.bind(scope, key))
		control = toggle
	else:
		var slider := SpinBox.new()
		slider.min_value = definition[1]
		slider.max_value = definition[2]
		slider.step = definition[3]
		slider.value = value
		slider.custom_minimum_size.x = 110.0
		slider.update_on_text_changed = false
		slider.value_changed.connect(_change_value.bind(scope, key))
		control = slider
	control.name = key
	_controls[scope][key] = control
	row.add_child(control)
	var note: String = HELP[key]
	caption.tooltip_text = note
	caption.mouse_filter = Control.MOUSE_FILTER_PASS
	control.tooltip_text = note
	if control is SpinBox:
		control.get_line_edit().tooltip_text = note
		control.get_line_edit().focus_entered.connect(_describe.bind(scope, note))
	caption.mouse_entered.connect(_describe.bind(scope, note))
	control.mouse_entered.connect(_describe.bind(scope, note))
	control.focus_entered.connect(_describe.bind(scope, note))


func _describe(scope: String, note: String) -> void:
	_hints[scope].text = note


func _refresh_light_choice(profiles: OptionButton) -> void:
	if day_cycle.active:
		profiles.select(profiles.get_item_index(4))
		return
	var sky := _map.world_environment_node().environment.sky
	var profile := EmberLights.WORLD_LIGHT_SKIES.find(sky)
	var index := profiles.get_item_index(profile) if _map.uses_world_light_profile() and profile >= 0 else 0
	profiles.select(maxi(0, index))


func _change_value(value: Variant, scope: String, key: String) -> void:
	_write_value(scope, key, value)
	if scope == "atmosphere":
		_map.fog_depth_end = maxf(_map.fog_depth_end, _map.fog_depth_begin + 1.0)
		_map.apply_authored_atmosphere()
		day_cycle.refresh()
	else:
		var minimum := float(_current(scope, "water_color_start_m")) + 0.1
		if _current(scope, "max_visible_depth") < minimum:
			_write_value(scope, "max_visible_depth", minimum)
	_refresh_fields(scope)
	if key in ["ember_glint_coverage", "ember_glint_crest_bias"]:
		water_applied.emit()


func refresh_water_fields() -> void:
	_refresh_fields("water")


func _current(scope: String, key: String) -> Variant:
	if scope == "water":
		var value: Variant = _material.get_shader_parameter(key)
		if value == null:
			value = RenderingServer.shader_get_parameter_default(_material.shader.get_rid(), key)
		if value is Vector3:
			return Color(value.x, value.y, value.z)
		return value
	if key == "light_volumetric_fog_energy":
		return _map.world_sun_node().light_volumetric_fog_energy
	return _map.get(key)


func _write_value(scope: String, key: String, value: Variant) -> void:
	if scope == "water":
		_material.set_shader_parameter(key, value)
	elif key == "light_volumetric_fog_energy":
		_map.world_sun_node().light_volumetric_fog_energy = value
	else:
		_map.set(key, value)


func _snapshot(scope: String) -> Dictionary:
	var values := {}
	for key: String in _fields[scope]:
		values[key] = _current(scope, key)
	return values


func _refresh_fields(scope: String) -> void:
	for key: String in _controls[scope]:
		var control: Control = _controls[scope][key]
		var value: Variant = _current(scope, key)
		if control is ColorPickerButton: control.color = value
		elif control is CheckButton: control.set_pressed_no_signal(value)
		else: (control as SpinBox).set_value_no_signal(value)


func _section(scope: String, set_name: String) -> String:
	return scope + "/" + set_name


func _selected(scope: String) -> String:
	var list: OptionButton = _presets[scope]
	return str(list.get_item_metadata(list.selected)) if list.selected > 0 else ""


func _has_name(scope: String, set_name: String) -> bool:
	var list: OptionButton = _presets[scope]
	for i in range(1, list.item_count):
		if list.get_item_metadata(i) == set_name: return true
	return false


func _read_config() -> ConfigFile:
	var config := ConfigFile.new()
	var result := config.load(PATH)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		push_warning("Ember Nature looks: %s" % error_string(result))
	return config


func _refresh_presets(scope: String, config: ConfigFile, selected: String) -> void:
	var list: OptionButton = _presets[scope]
	list.clear()
	list.add_item("Параметры пробы")
	var prefix := scope + "/"
	for section in config.get_sections():
		if not section.begins_with(prefix): continue
		var set_name := section.trim_prefix(prefix)
		list.add_item(set_name)
		list.set_item_metadata(list.item_count - 1, set_name)
		if set_name == selected:
			list.select(list.item_count - 1)
	list.item_selected.emit(list.selected)


func _save_set(scope: String) -> void:
	var set_name: String = _names[scope].text.strip_edges()
	if set_name.is_empty() or "/" in set_name or "[" in set_name or "]" in set_name:
		_messages[scope].text = "Введи имя без / и квадратных скобок."
		return
	var config := _read_config()
	for key: String in _fields[scope]:
		config.set_value(_section(scope, set_name), key, _current(scope, key))
	config.set_value("active", scope, set_name)
	if _write_config(config, scope):
		_refresh_presets(scope, config, set_name)
		_messages[scope].text = "Сохранён набор «%s»" % set_name


func _load_selected(scope: String) -> void:
	var config := _read_config()
	var set_name := _selected(scope)
	_apply(scope, config, set_name)
	config.set_value("active", scope, set_name)
	if _write_config(config, scope):
		_messages[scope].text = "Применён набор «%s»" % (set_name if not set_name.is_empty() else "Параметры пробы")


func _apply(scope: String, config: ConfigFile, set_name: String) -> void:
	for key: String in _fields[scope]:
		var base: Variant = _defaults[scope][key]
		var value: Variant = config.get_value(_section(scope, set_name), key, base) if not set_name.is_empty() else base
		var range_spec: Array = _fields[scope][key]
		if range_spec.size() == 4:
			value = clampf(float(value), range_spec[1], range_spec[2]) if (value is float or value is int) and is_finite(float(value)) else base
		elif typeof(value) != typeof(base):
			value = base
		_write_value(scope, key, value)
	_change_value(_current(scope, "fog_enabled" if scope == "atmosphere" else "transparency"),
		scope, "fog_enabled" if scope == "atmosphere" else "transparency")
	if scope == "water": water_applied.emit()


func _write_config(config: ConfigFile, scope: String) -> bool:
	var temporary := PATH + ".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(PATH))
	if error != OK:
		_messages[scope].text = "Файл наборов недоступен. Настройки остаются в игре."
	return error == OK
