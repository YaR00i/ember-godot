@tool
class_name EmberWorldLookPanel
extends VBoxContainer

signal terrain_materials_requested

## Scene-owned look controls. The Sun and Environment remain the source of truth.
const VALUES := {
	"sun_azimuth": EmberLights.SUN_LOOK_VALUES.sun_azimuth,
	"sun_elevation": EmberLights.SUN_LOOK_VALUES.sun_elevation,
	"sun_energy": EmberLights.SUN_LOOK_VALUES.sun_energy,
	"shadow_softness": EmberLights.SUN_LOOK_VALUES.shadow_softness,
	"ambient_energy": ["Свет в тени", "ambient_light_energy", 0.0, 2.0, 0.01],
	"ambient_sky_contribution": ["Свет неба в тени", "ambient_light_sky_contribution", 0.0, 1.0, 0.01],
	"exposure": ["Яркость", "tonemap_exposure", 0.25, 3.0, 0.01],
	"contrast": ["Контраст", "adjustment_contrast", 0.5, 1.5, 0.01],
	"saturation": ["Насыщенность", "adjustment_saturation", 0.0, 2.0, 0.01],
}
const ATMOSPHERE_VALUES := {
	"fog_sky_affect": ["Затухание неба за дымкой", "fog_sky_affect", 0.0, 1.0, 0.01],
	"fog_aerial": ["Цвет неба в дымке", "fog_aerial", 0.0, 1.0, 0.01],
	"fog_sun_scatter": ["Свет солнца в дымке", "fog_sun_scatter", 0.0, 1.0, 0.01],
	"volumetric_anisotropy": ["Объёмный свет навстречу камере", "volumetric_anisotropy", -0.9, 0.9, 0.01],
	"sky_cloud_cover": ["Облачность", "sky_cloud_cover", 0.1, 0.95, 0.01],
	"sky_cloud_speed_m": ["Скорость облаков, м/с", "sky_cloud_speed_m", 0.0, 16.0, 0.25],
	"sky_cloud_shadow_strength": ["Сила тени от облаков", "sky_cloud_shadow_strength", 0.0, 0.65, 0.01],
	"fog_strength": ["Сила дымки вдали", "fog_strength", 0.0, 1.0, 0.01],
	"fog_depth_begin": ["Начало дымки, м", "fog_depth_begin", 0.0, 240.0, 1.0],
	"fog_depth_end": ["Полная дымка с, м", "fog_depth_end", 1.0, 800.0, 1.0],
	"volumetric_fog_density_m": ["Плотность объёмного тумана на улице", "volumetric_fog_density_m", 0.0, 0.04, 0.0005],
	"volumetric_fog_range_m": ["Дальность объёмного тумана, м", "volumetric_fog_range_m", 12.0, 240.0, 1.0],
	"sun_volume_energy": ["Сила солнца в тумане", "light_volumetric_fog_energy", 0.0, 8.0, 0.05],
	"volumetric_sky_affect": ["Видимость объёмного света на небе", "volumetric_sky_affect", 0.0, 1.0, 0.01],
	"sky_sunbeam_strength": ["Яркость лучей в воздухе", "sky_sunbeam_strength", 0.0, 2.0, 0.05],
	"exterior_view_distance_m": ["Дальность вида из проёмов, м", "exterior_view_distance_m", 2.0, 14.0, 0.25],
	"exterior_blur_percent": ["Размытие улицы из дома, %", "exterior_blur_percent", 0.0, 100.0, 1.0],
	"exterior_darkness_percent": ["Затемнение улицы из дома, %", "exterior_darkness_percent", 0.0, 100.0, 1.0],
	"interior_door_fill_percent": ["Мягкий свет из открытой двери, %", "interior_door_fill_percent", 0.0, 100.0, 1.0],
	"interior_bounce_strength": ["Сила отражённого света в комнате, %", "interior_bounce_strength", 0.0, 100.0, 1.0],
}
const ATMOSPHERE_SWITCHES := {
	"sky_clouds_enabled": "Облака",
	"fog_enabled": "Дальняя дымка",
	"volumetric_fog_enabled": "Объёмный туман и лучи · Forward+",
	"interior_bounce_shadows": "Тени от отражённого света в комнате",
}
const ATMOSPHERE_COLORS := ["fog_light_color", "volumetric_fog_albedo", "sky_cloud_highlight", "sky_cloud_shade",
	"interior_bounce_color"]
const INTERIOR_VIEW_FIELDS := ["exterior_blur_percent", "exterior_darkness_percent", "exterior_view_distance_m",
	"interior_door_fill_percent", "interior_bounce_strength", "interior_bounce_color", "interior_bounce_shadows"]
const WEATHER_FIELDS := ["fog_enabled", "fog_strength", "fog_depth_begin", "fog_depth_end", "fog_light_color"]
const UpstreamLook := preload("res://world_look/ember_upstream_water_look.gd")
const NATURE_WATER_PREFIX := "nature_water/"
const CLOCK_FIELDS := {
	"day_cycle_hour": ["Час начала", "day_cycle_hour", 0.0, 23.99, 0.01],
	"day_cycle_minutes": ["Длительность суток, мин", "day_cycle_minutes", 0.5, 120.0, 0.1],
	"day_cycle_elevation": ["Высота солнца в полдень, °", "day_cycle_elevation", 5.0, 85.0, 1.0],
	"day_cycle_heading": ["Направление пути солнца, °", "day_cycle_heading", -180.0, 180.0, 1.0],
}
const MEADOW_WIND_FIELDS := {
	"meadow_patch_strength": ["Трава · выраженность пятен", "meadow_patch_strength", 0.0, 1.0, 0.01],
	"meadow_color_warmth": ["Трава · теплота цвета", "meadow_color_warmth", -1.0, 1.0, 0.01],
	"meadow_ground_blend": ["Трава · согласовать цвет с грунтом", "meadow_ground_blend", 0.0, 1.0, 0.01],
	"tree_foliage_detail": ["Деревья · сила текстуры листвы", "tree_foliage_detail", 0.0, 1.0, 0.01],
	"meadow_pigment_strength": ["Трава · различие оттенков", "meadow_pigment_strength", 0.0, 2.0, 0.01],
	"meadow_wind_heading": ["Трава · направление ветра, °", "meadow_wind_heading", -180.0, 180.0, 0.1],
	"meadow_wind_strength": ["Трава · сила ветра", "meadow_wind_strength", 0.0, 1.0, 0.01],
	"meadow_wind_speed": ["Трава · скорость порывов", "meadow_wind_speed", 0.0, 0.8, 0.01],
}
const NATIVE_WATER_REFLECTION := "shadow_reflection_percent"

# UI metadata only: Sun owns its shadow values; Map owns the existing atlas quality.
const SHADOW_VALUES := {
	"sun_shadow_distance": ["Дальность теней, м", "directional_shadow_max_distance", 1, 256, 1],
	"sun_shadow_fade": ["Начало затухания, % дальности", "directional_shadow_fade_start", 0, 100, 1],
	"sun_shadow_mode": ["Распределение детализации", "directional_shadow_mode", 0, 2, 1,
		["Одна зона", "Две зоны · быстрее", "Четыре зоны · подробнее вблизи"]],
	"shadow_resolution": ["Чёткость карты теней", "directional_shadow_size", 1024, 8192, 1,
		["1024", "2048", "4096", "8192"], [1024, 2048, 4096, 8192]],
	"sun_shadow_bias": ["Смещение глубины", "shadow_bias", 0, 1, 0.001],
	"sun_shadow_normal_bias": ["Смещение от поверхности", "shadow_normal_bias", 0, 4, 0.01],
	"sun_shadow_pancake": ["Сжатие глубины тени, м", "directional_shadow_pancake_size", 0, 32, 0.05],
	"sun_shadow_blur": ["Размытие карты тени", "shadow_blur", 0, 4, 0.05],
	"shadow_filter": ["Фильтрация теней", "directional_shadow_filter", 0, 5, 1,
		["Без сглаживания", "Очень низкое", "Низкое", "Среднее", "Высокое", "Очень высокое"]],
}
const SHADOW_ADVANCED := ["sun_shadow_bias", "sun_shadow_normal_bias", "sun_shadow_pancake", "sun_shadow_blur"]
const SHADOW_HELP := {
	"sun_shadow_distance": "Расстояние от камеры. Большая дальность охватывает больше мира, но снижает чёткость при том же разрешении.",
	"sun_shadow_fade": "В этой доле дальности тень начинает исчезать. Например, 80% при 35 м — затухание с 28 до 35 м.",
	"sun_shadow_mode": "Каскады распределяют детализацию по расстоянию от камеры. Четыре зоны сохраняют больше деталей рядом.",
	"shadow_resolution": "Общее разрешение солнечных и лунных теней этой карты. Повышение требует больше видеопамяти и времени отрисовки.",
	"sun_shadow_bias": "Убирает ложные полосы на поверхности. Слишком большое смещение отрывает тень от объекта.",
	"sun_shadow_normal_bias": "Убирает самозатенение. Слишком большое значение съедает тени тонких ветвей и мелких деталей.",
	"sun_shadow_pancake": "Управляет сжатием глубины в теневой камере. При пропаже тени крупного объекта у края кадра сравните меньшее значение или 0. Это не дальность отрисовки.",
	"sun_shadow_blur": "Дополнительное размытие карты тени; размер солнца выше по-прежнему определяет мягкость источника.",
	"shadow_filter": "Более ровный мягкий край требует больше работы видеокарты. Это качество края, а не дальность.",
}
const COLORS := {
	"sun_color": ["Тон солнца", "light_color"],
	"ambient_color": ["Тон тени", "ambient_light_color"],
	"fog_light_color": ["Цвет дальней дымки", "fog_light_color"],
	"volumetric_fog_albedo": ["Цвет объёмного тумана", "volumetric_fog_albedo"],
	"sky_cloud_highlight": ["Цвет облаков на свету", "sky_cloud_highlight"],
	"sky_cloud_shade": ["Цвет теневой стороны облаков", "sky_cloud_shade"],
	"interior_bounce_color": ["Оттенок отражённого света в комнате", "interior_bounce_color"],
}
const WATER_VALUES = preload("res://scripts/prototypes/ember_compact_planar_reflection_study.gd").WATER_VALUES
const WATER_COLORS = preload("res://scripts/prototypes/ember_compact_planar_reflection_study.gd").WATER_COLORS
const COMMON_WATER_PATH := "res://prefabs/items/shared_world_water.tscn"
const MATERIAL_VALUES := {
	"world_look": ["Облик всей локации", "world_look", 0, 2, 1,
		["Детальный мир", "Low poly", "Воксельный мир"]],
	"compact_ground_style": ["Поверхность земли", "compact_ground_style", 0, 1, 1,
		["Воксельная", "Детальная"]],
	"compact_material_light_mode": ["Освещение поверхности", "compact_material_light_mode", 0, 2, 1,
		["Прежний свет", "Естественный мультяшный", "Игрушечный пластик"]],
}
const GRASS_VALUES := {
	"grass_x": ["Положение участка X, м", "_grass_x", -32, 64, 0.25],
	"grass_z": ["Положение участка Z, м", "_grass_z", -32, 64, 0.25],
	"grass_density": ["Плотность травы, пучков/м²", "tufts_per_block", 0, 200, 5],
	"grass_size": ["Размер пучков", "tuft_size", 0.2, 4.0, 0.05],
	"grass_width": ["Ширина участка, м", "_grass_width", 0.5, 32, 0.5],
	"grass_length": ["Длина участка, м", "_grass_length", 0.5, 32, 0.5],
	"grass_seed": ["Вариант расстановки", "scatter_seed", 0, 100000, 1],
}
const VOXEL_LIGHT_VALUES := {
	"voxel_light_cell_m": ["Ячейка воксельного света, м", "voxel_light_cell_m", 0.015625, 0.5, 0.015625],
	"voxel_light_levels": ["Градации воксельного света", "voxel_light_levels", 2, 32, 1],
}
const DEPTH_VALUES := {
	"compact_depth_fade_near_m": ["Полная глубина материалов до, м", "compact_depth_fade_near_m", 0, 64, 1],
	"compact_depth_fade_far_m": ["Глубина исчезает после, м", "compact_depth_fade_far_m", 1, 128, 1],
}
const ANOMALY_VALUES := {
	"anomaly_enabled": ["Сфера аномалии", "enabled", 0, 1, 1, ["Выключена", "Включена"]],
	"anomaly_look": ["Мир внутри сферы", "inner_look", 1, 2, 1, ["Low poly", "Воксельный мир"]],
	"anomaly_x": ["Центр X, м", "_anomaly_x", -32, 64, 0.1],
	"anomaly_y": ["Центр Y, м", "_anomaly_y", -16, 32, 0.1],
	"anomaly_z": ["Центр Z, м", "_anomaly_z", -32, 64, 0.1],
	"anomaly_radius": ["Радиус, м", "radius_m", 0.1, 32, 0.1],
	"anomaly_feather": ["Полоса перехода, м", "feather_m", 0.1, 2, 0.05],
}
var _anomaly_hint: Label
var _grass_choice: OptionButton
var _terrain_materials_button: Button
var _grass_paths: Array[NodePath] = []

var _scene: Node
var _map: EmberMapLoader
var _sun: DirectionalLight3D
var _environment: Environment
var _history: Object
var _sliders: Dictionary = {}
var _choices: Dictionary = {}
var _readouts: Dictionary = {}
var _pickers: Dictionary = {}
var _dragging := ""
var _color_editing := ""
var _before: Variant
var _enabled_before := false
var _sky_before := 1.0
var _syncing := false
var _restoring_runtime_look := false
var _shadow_switch: CheckBox
var _taa_switch: CheckBox
var _editor_quality_before: Array[Dictionary] = []
var _shadow_hint: Label
var _shadow_advanced: VBoxContainer
var _shadow_advanced_toggle: Button
var _hint: Label
var _water_hint: Label
var _publish_water: Button
var _water_publish_status: Label
var _water: Node
var _light_rows: VBoxContainer
var _atmosphere_switches: Dictionary[String, CheckBox] = {}
var _connected_water: Node
var _nature_water_rows: VBoxContainer
var _surf_button: Button
var _surf_rows: VBoxContainer
var _old_water_rows: VBoxContainer
var _nature_picker: OptionButton
var _nature_preset_name: LineEdit
var _nature_status: Label
var _water_values_before := {}
var _region_picker: OptionButton
var _region := UpstreamLook.COMMON_REGION
var _water_rows: VBoxContainer
var _tabs: TabContainer
var _world_preset_choices: Dictionary = {}
var _world_light_choice: OptionButton
var _rim_switch: CheckBox
var _gray_switch: CheckBox
var _contact_switch: CheckBox
var _material_light_buttons: Array[Button]=[]
var _map_audio_button: Button


func _ready() -> void:
	var title := Label.new()
	title.text = "ВИД МИРА · ЭТА КАРТА"
	add_child(title)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.text = "Свет, тень и цвет сохраняются в сцене карты."
	add_child(_hint)
	_tabs = TabContainer.new()
	_tabs.use_hidden_tabs_for_min_size = false
	add_child(_tabs)
	_light_rows = VBoxContainer.new()
	_light_rows.name = "Свет и цвет"
	_tabs.add_child(_light_rows)
	_add_atmosphere_tab()
	if Engine.is_editor_hint(): _add_map_audio_tab()
	var preset_title:=Label.new();preset_title.text="Проверка материалов · свет";_light_rows.add_child(preset_title)
	var presets:=HBoxContainer.new();_light_rows.add_child(presets)
	for i: int in EmberLights.WORLD_LIGHT_ORDER:
		var button:=Button.new();button.text=EmberLights.MATERIAL_LIGHT_PRESETS[i].name;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.pressed.connect(apply_material_light_preset.bind(i));presets.add_child(button);_material_light_buttons.append(button)
	_water_rows = VBoxContainer.new()
	_water_rows.name = "Вода"
	_tabs.add_child(_water_rows)
	var material_rows := VBoxContainer.new()
	material_rows.name = "Материалы"
	_tabs.add_child(material_rows)
	var anomaly_rows := VBoxContainer.new()
	anomaly_rows.name = "Аномалия"
	_tabs.add_child(anomaly_rows)
	var preview := Button.new()
	preview.text = "Предпросмотр аномалии"
	preview.pressed.connect(_preview_anomaly)
	anomaly_rows.add_child(preview)
	var stop := Button.new()
	stop.text = "Вернуться к редактированию земли"
	stop.pressed.connect(_stop_anomaly_preview)
	anomaly_rows.add_child(stop)
	_anomaly_hint = Label.new()
	_anomaly_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	anomaly_rows.add_child(_anomaly_hint)
	for key in ANOMALY_VALUES: _add_slider(key, anomaly_rows)
	for key in MATERIAL_VALUES:
		_add_slider(key, material_rows)
	for key in DEPTH_VALUES: _add_slider(key, material_rows)
	for key in VOXEL_LIGHT_VALUES: _add_slider(key, material_rows)
	_terrain_materials_button = Button.new()
	_terrain_materials_button.text = "Размер рисунка земли…"
	_terrain_materials_button.pressed.connect(func(): terrain_materials_requested.emit())
	material_rows.add_child(_terrain_materials_button)
	var grass_title := Label.new();grass_title.text="Травяной покров";material_rows.add_child(grass_title)
	_grass_choice = OptionButton.new();material_rows.add_child(_grass_choice)
	_grass_choice.item_selected.connect(func(_index): refresh())
	for key in GRASS_VALUES: _add_slider(key, material_rows)
	for key in MEADOW_WIND_FIELDS: _add_slider(key, material_rows)
	_rim_switch = CheckBox.new()
	_rim_switch.text = "Световая кромка · вся карта"
	_rim_switch.toggled.connect(func(value: bool):
		if not _syncing and is_instance_valid(_map):
			_commit("compact_style_rim_enabled", _map.compact_style_rim_enabled, value, false))
	material_rows.add_child(_rim_switch)
	_gray_switch = CheckBox.new()
	_gray_switch.text = "Сравнить в одном сером цвете"
	_gray_switch.toggled.connect(func(value: bool):
		if not _syncing and is_instance_valid(_map):
			_commit("compact_material_gray_preview", _map.compact_material_gray_preview, value, false))
	material_rows.add_child(_gray_switch)
	_contact_switch = CheckBox.new()
	_contact_switch.text = "Мягкое затемнение в стыках"
	_contact_switch.toggled.connect(func(value: bool):
		if not _syncing and _environment != null:
			_commit("ssao_enabled", _environment.ssao_enabled, value, false))
	material_rows.add_child(_contact_switch)
	var material_hint := Label.new()
	material_hint.text = "Сравнивайте при одинаковом свете. Поверните солнце и камеру: блик должен перемещаться по поверхности. Настройки сохраняются в сцене и работают в 3D и F6."
	material_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	material_rows.add_child(material_hint)
	for key in VALUES:
		if key != "shadow_softness": _add_slider(key, _light_rows)
	_shadow_switch = CheckBox.new()
	_shadow_switch.text = "Тени от солнца"
	_shadow_switch.toggled.connect(_shadow_toggled)
	_light_rows.add_child(_shadow_switch)
	_shadow_hint = Label.new()
	_shadow_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_light_rows.add_child(_shadow_hint)
	_add_slider("shadow_softness", _light_rows)
	_add_slider("shadow_filter", _light_rows)
	_taa_switch = CheckBox.new()
	_taa_switch.text = "Сглаживать зерно теней · TAA"
	_taa_switch.tooltip_text = "Сглаживает точки света и теней по нескольким кадрам. Кадр становится немного мягче; можно выключить. Работает в 3D-окне редактора и в игре."
	_taa_switch.toggled.connect(func(value: bool):
		if not _syncing and is_instance_valid(_map): _commit("use_taa", _map.use_taa, value, false))
	_light_rows.add_child(_taa_switch)
	for key in SHADOW_VALUES:
		if key not in SHADOW_ADVANCED and key != "shadow_filter": _add_slider(key, _light_rows)
	_shadow_advanced_toggle = Button.new()
	_shadow_advanced_toggle.text = "Дополнительно · солнечные тени ▸"
	_shadow_advanced_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_shadow_advanced_toggle.toggle_mode = true
	_light_rows.add_child(_shadow_advanced_toggle)
	_shadow_advanced = VBoxContainer.new()
	_shadow_advanced.visible = false
	_light_rows.add_child(_shadow_advanced)
	_shadow_advanced_toggle.toggled.connect(func(open: bool):
		_shadow_advanced.visible = open
		_shadow_advanced_toggle.text = "Дополнительно · солнечные тени" + (" ▾" if open else " ▸"))
	for key in SHADOW_ADVANCED: _add_slider(key, _shadow_advanced)
	for key in COLORS:
		if key not in ATMOSPHERE_COLORS: _add_color(key)
	_water_hint = Label.new()
	_water_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_water_rows.add_child(_water_hint)
	_add_nature_water_controls()
	_old_water_rows = VBoxContainer.new()
	_water_rows.add_child(_old_water_rows)
	_add_slider(NATIVE_WATER_REFLECTION, _old_water_rows)
	_publish_water = Button.new()
	_publish_water.text = "Сохранить как общий пресет воды"
	_publish_water.pressed.connect(func(): publish_common_water())
	_old_water_rows.add_child(_publish_water)
	_water_publish_status = Label.new()
	_water_publish_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_old_water_rows.add_child(_water_publish_status)
	var groups: Dictionary = {}
	for key in WATER_VALUES:
		var group: String = WATER_VALUES[key][4]
		if not groups.has(group):
			var toggle := Button.new()
			toggle.text = group + " ▾"
			toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
			toggle.toggle_mode = true
			toggle.button_pressed = group in ["Цвет и прозрачность", "Поверхность и течение", "Пена и кромка"]
			toggle.text = group + (" ▾" if toggle.button_pressed else " ▸")
			_old_water_rows.add_child(toggle)
			var rows := VBoxContainer.new()
			rows.visible = toggle.button_pressed
			_old_water_rows.add_child(rows)
			toggle.toggled.connect(func(open: bool): rows.visible = open; toggle.text = group + (" ▾" if open else " ▸"))
			groups[group] = rows
			if group == "Цвет и прозрачность":
				for color_key in WATER_COLORS: _add_color(color_key, rows)
		_add_slider(key, groups[group])
	_add_world_presets()
	refresh()


func _add_map_audio_tab() -> void:
	var rows := VBoxContainer.new()
	rows.name = "Звук"
	_tabs.add_child(rows)
	var guide := Label.new()
	guide.text = "Источники и зоны хранятся в ресурсе острова. Чтобы подобрать место и послушать игру, запусти карту и открой звуковую мастерскую через F8."
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(guide)
	_map_audio_button = Button.new()
	_map_audio_button.text = "Открыть источники и зоны карты"
	_map_audio_button.pressed.connect(func():
		var audio := _scene.get_node_or_null("IslandAudio") if is_instance_valid(_scene) else null
		if audio != null and audio.get("soundscape") != null:
			var editor := Engine.get_singleton("EditorInterface")
			if editor != null: editor.call("edit_resource", audio.get("soundscape")))
	rows.add_child(_map_audio_button)


func _has_nature_water() -> bool:
	return is_instance_valid(_connected_water) and _connected_water.get("nature_water_enabled") == true


func _water_dictionary(target: Object, property: StringName, fallback: Dictionary = {}) -> Dictionary:
	# Runtime-only properties are absent before the water node runs in the game.
	var value: Variant = target.get(property)
	return value if value is Dictionary else fallback


func _nature_water_fields() -> Dictionary:
	return UpstreamLook.fields(true)


func _nature_water_field(key: String) -> Array:
	for group: Dictionary in _nature_water_fields().values():
		if group.has(key): return group[key]
	return []


func _water_default(key: String) -> Variant:
	var field := _nature_water_field(key)
	if _has_nature_water():
		if key == "sea_wind_height": return _connected_water.get("runoff_wave_height")
		if key == "sea_wind_period": return _connected_water.get("runoff_wave_period")
	if field.size() > 4: return field[4]
	if _has_nature_water():
		var defaults := _water_dictionary(_connected_water, &"nature_material_defaults")
		if defaults.has(key): return defaults[key]
	var shader := UpstreamLook.ISLAND_SSR
	var value: Variant = RenderingServer.shader_get_parameter_default(shader.get_rid(), key)
	if _nature_water_field(key).size() == 1:
		if value is Vector3: return Color(value.x, value.y, value.z)
		return value if value is Color else Color.WHITE
	return 1.0 if value == null else value


func _add_nature_water_controls() -> void:
	_nature_water_rows = VBoxContainer.new()
	_water_rows.add_child(_nature_water_rows)
	_region_picker = OptionButton.new()
	_region_picker.name = "NatureWaterRegion"
	_region_picker.fit_to_longest_item = false
	_region_picker.tooltip_text = "Настройки типа наследуют регионы этой воды. Можно переопределить их для одного места."
	_region_picker.item_selected.connect(_select_water_region)
	_nature_water_rows.add_child(_region_picker)
	var inherit := Button.new()
	inherit.text = "Сбросить локальные настройки"
	inherit.pressed.connect(_clear_water_region)
	_nature_water_rows.add_child(inherit)
	_nature_picker = OptionButton.new()
	_nature_water_rows.add_child(_nature_picker)
	var buttons := HBoxContainer.new()
	_nature_water_rows.add_child(buttons)
	var apply := Button.new()
	apply.text = "Применить к выбранной воде"
	apply.pressed.connect(_apply_nature_preset)
	buttons.add_child(apply)
	var import := Button.new()
	import.text = "Импорт наборов…"
	import.pressed.connect(_choose_nature_preset_file)
	buttons.add_child(import)
	var names := HBoxContainer.new()
	_nature_water_rows.add_child(names)
	_nature_preset_name = LineEdit.new()
	_nature_preset_name.placeholder_text = "Имя набора воды"
	_nature_preset_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_nature_preset_name)
	var save := Button.new()
	save.text = "Сохранить набор"
	save.pressed.connect(_save_nature_preset)
	names.add_child(save)
	var duplicate := Button.new()
	duplicate.text = "Дублировать набор"
	duplicate.tooltip_text = "Скопировать выделенный набор под введённым именем."
	duplicate.pressed.connect(_save_nature_preset.bind(true))
	names.add_child(duplicate)
	_nature_status = Label.new()
	_nature_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nature_water_rows.add_child(_nature_status)
	var fields := _nature_water_fields()
	for group: String in fields:
		var toggle := Button.new()
		toggle.text = group
		toggle.toggle_mode = true
		_nature_water_rows.add_child(toggle)
		var rows := VBoxContainer.new()
		rows.hide()
		_nature_water_rows.add_child(rows)
		toggle.toggled.connect(func(open: bool): rows.visible = open)
		if group == "Прибой":
			_surf_button = toggle
			_surf_rows = rows
		for key: String in fields[group]:
			if _nature_water_field(key).size() == 1: _add_color(NATURE_WATER_PREFIX + key, rows)
			else: _add_slider(NATURE_WATER_PREFIX + key, rows)
	_refresh_nature_presets()


func _refresh_water_regions() -> void:
	if not _has_nature_water(): return
	var labels := _water_dictionary(_connected_water, &"nature_region_labels", UpstreamLook.REGION_LIST)
	if _region_picker.item_count == labels.size() and _region_picker.get_item_metadata(0) == UpstreamLook.COMMON_REGION: return
	_region_picker.clear()
	for key: String in labels:
		_region_picker.add_item(labels[key].label)
		_region_picker.set_item_metadata(_region_picker.item_count - 1, key)
		if _region == key: _region_picker.select(_region_picker.item_count - 1)


func _select_water_region(index: int) -> void:
	_region = str(_region_picker.get_item_metadata(index))
	refresh()


func _water_region_state(target: Object) -> Dictionary:
	return {
		"nature_water_values": _water_dictionary(target, &"nature_water_values").duplicate(),
		"nature_region_overrides": _water_dictionary(target, &"nature_region_overrides").duplicate(true),
	}


func _with_water_value(state: Dictionary, key: String, value: Variant) -> Dictionary:
	var updated := state.duplicate(true)
	if _region == UpstreamLook.COMMON_REGION and _nature_water_field(key).size() < 5:
		updated.nature_water_values[key] = value
	else:
		var regions: Dictionary = updated.nature_region_overrides
		var local: Dictionary = regions.get(_region, {})
		local[key] = value
		regions[_region] = local
	return updated


func _clear_water_region() -> void:
	if not _has_nature_water() or _region == UpstreamLook.COMMON_REGION: return
	var before := _water_region_state(_connected_water)
	var after := before.duplicate(true)
	after.nature_region_overrides.erase(_region)
	_commit_nature_properties(_connected_water, after, before, "Наследовать настройки воды")


func _refresh_nature_presets() -> void:
	_nature_picker.clear()
	_add_nature_preset_entries("res://tools/fixtures/ember_nature_author_look.cfg", " · авторский")
	_add_nature_preset_entries(UpstreamLook.USER_PRESETS, "")


func _add_nature_preset_entries(path: String, suffix: String) -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK: return
	for section: String in config.get_sections():
		if not section.begins_with("water/") and not section.begins_with("atmosphere/") and not section.begins_with("cycle"): continue
		var text := ("Вода · " + section.trim_prefix("water/") if section.begins_with("water/")
			else "Атмосфера · " + section.trim_prefix("atmosphere/") if section.begins_with("atmosphere/") else "Ход суток " + section.trim_prefix("cycle"))
		_nature_picker.add_item(text + suffix)
		_nature_picker.set_item_metadata(_nature_picker.item_count - 1, [path, section])


func _choose_nature_preset_file() -> void:
	var dialog := FileDialog.new()
	dialog.title = "Импорт наборов воды, атмосферы и суток"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.cfg ; Наборы Ember Nature"])
	dialog.file_selected.connect(_import_nature_presets)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(_path: String): dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


func _import_nature_presets(path: String) -> void:
	var source := ConfigFile.new()
	if source.load(path) != OK:
		_nature_status.text = "Не удалось открыть выбранный файл."
		return
	var bank := ConfigFile.new()
	if not _load_nature_bank(bank): return
	for section: String in source.get_sections():
		if not section.begins_with("water/") and not section.begins_with("atmosphere/") and not section.begins_with("cycle"): continue
		var name := section
		var suffix := 2
		while bank.has_section(name):
			if _config_values(bank, name) == _config_values(source, section): break
			name = "%s (%d)" % [section, suffix]
			suffix += 1
		for field: String in source.get_section_keys(section):
			bank.set_value(name, field, source.get_value(section, field))
	if UpstreamLook.save_presets(bank) == OK:
		_refresh_nature_presets()
		_nature_status.text = "Наборы добавлены. Выбери нужный и примени к карте."
	else:
		_nature_status.text = "Не удалось записать библиотеку наборов."


func _load_nature_bank(config: ConfigFile) -> bool:
	var status := config.load(UpstreamLook.USER_PRESETS)
	if status == OK or status == ERR_FILE_NOT_FOUND: return true
	_nature_status.text = "Файл библиотеки не читается. Его сохранённые значения оставлены на месте."
	return false


func _config_values(config: ConfigFile, section: String) -> Dictionary:
	var values := {}
	for key: String in config.get_section_keys(section): values[key] = config.get_value(section, key)
	return values


func _save_nature_preset(duplicate := false) -> void:
	if not _has_nature_water(): return
	var name := _nature_preset_name.text.strip_edges()
	if name.is_empty() or "/" in name or "[" in name or "]" in name:
		_nature_status.text = "Введи имя без слеша и квадратных скобок."
		return
	var config := ConfigFile.new()
	if not _load_nature_bank(config): return
	var section := "water/" + name
	if name == "123" or config.has_section(section):
		_nature_status.text = "Имя уже занято. Введи новое имя для набора."
		return
	if duplicate:
		if _nature_picker.selected < 0: return
		var entry: Array = _nature_picker.get_item_metadata(_nature_picker.selected)
		var source := ConfigFile.new()
		if not str(entry[1]).begins_with("water/") or source.load(entry[0]) != OK: return
		for key: String in source.get_section_keys(entry[1]):
			config.set_value(section, key, source.get_value(entry[1], key))
	else:
		for group: Dictionary in _nature_water_fields().values():
			for key: String in group:
				if UpstreamLook.is_sea_field(key) and _region not in ["all", "sea"]: continue
				config.set_value(section, key, _value(_connected_water, NATURE_WATER_PREFIX + key))
	if UpstreamLook.save_presets(config) == OK:
		_refresh_nature_presets()
		_nature_status.text = "Набор воды сохранён."
	else:
		_nature_status.text = "Не удалось записать библиотеку наборов."


func _apply_nature_preset() -> void:
	if _nature_picker.selected < 0: return
	var entry: Array = _nature_picker.get_item_metadata(_nature_picker.selected)
	var config := ConfigFile.new()
	if config.load(entry[0]) != OK: return
	var section: String = entry[1]
	var values := _config_values(config, section)
	if section.begins_with("water/") and _has_nature_water():
		var before := _water_region_state(_connected_water)
		var after := before
		for key: String in values:
			if UpstreamLook.is_sea_field(key) and _region not in ["all", "sea"]: continue
			if not _nature_water_field(key).is_empty() and _valid_nature_value(values[key], _value(_connected_water, NATURE_WATER_PREFIX + key)):
				after = _with_water_value(after, key, values[key])
		_commit_nature_properties(_connected_water, after, before, _nature_picker.get_item_text(_nature_picker.selected))
	elif is_instance_valid(_map) and section.begins_with("cycle"):
		_apply_map_nature_preset(_map, values, {
			"hour": "day_cycle_hour", "minutes": "day_cycle_minutes", "rotation": "day_cycle_heading",
			"height": "day_cycle_elevation", "active": "day_cycle_enabled",
		})
	elif is_instance_valid(_map) and section.begins_with("atmosphere/"):
		var keys := {}
		for group: Dictionary in UpstreamLook.ATMOSPHERE.values():
			for key: String in group:
				if key != "light_volumetric_fog_energy": keys[key] = key
		if is_instance_valid(_sun):
			keys["light_volumetric_fog_energy"] = "sun:light_volumetric_fog_energy"
		_apply_map_nature_preset(_map, values, keys)
	_nature_status.text = "Набор применён. Для следующего запуска запиши вид мира."


func _apply_map_nature_preset(target: Object, values: Dictionary, keys: Dictionary) -> void:
	var before := {}
	var after := {}
	for key: String in values:
		if not keys.has(key): continue
		var property: String = keys[key]
		var current: Variant = _sun.get(property.trim_prefix("sun:")) if property.begins_with("sun:") else target.get(property)
		if not _valid_nature_value(values[key], current): continue
		before[property] = current
		after[property] = values[key]
	_commit_nature_properties(target, after, before, _nature_picker.get_item_text(_nature_picker.selected))


func _valid_nature_value(value: Variant, expected: Variant) -> bool:
	if value is float or value is int:
		return (expected is float or expected is int) and is_finite(float(value))
	return typeof(value) == typeof(expected)


func _commit_nature_properties(target: Object, after: Dictionary, before: Dictionary, caption: String) -> void:
	if after == before: return
	var action := "Вид мира: " + caption
	if _history is EditorUndoRedoManager:
		_history.create_action(action, UndoRedo.MERGE_DISABLE, _scene)
		_history.add_do_method(self, "_apply_nature_properties", target, after)
		_history.add_undo_method(self, "_apply_nature_properties", target, before)
		_history.commit_action()
	elif _history is UndoRedo:
		_history.create_action(action)
		_history.add_do_method(_apply_nature_properties.bind(target, after))
		_history.add_undo_method(_apply_nature_properties.bind(target, before))
		_history.commit_action()
	else:
		_apply_nature_properties(target, after)


func _apply_nature_properties(target: Object, values: Dictionary) -> void:
	if not is_instance_valid(target): return
	for field: String in values:
		if field.begins_with("sun:") and target is EmberMapLoader:
			var sun: DirectionalLight3D = target.world_sun_node()
			if is_instance_valid(sun): sun.set(field.trim_prefix("sun:"), values[field])
		else:
			target.set(field, values[field])
	if target is EmberMapLoader and target.is_inside_tree():
		if values.has("world_light_profile"):
			if is_instance_valid(target._world_clock):
				target._world_clock.stop()
			target.apply_world_light()
		target.apply_authored_atmosphere()
		target.apply_world_clock()
		_sync_world_environment()
	refresh()

func _add_atmosphere_tab() -> void:
	var rows := VBoxContainer.new()
	rows.name = "Атмосфера"
	_tabs.add_child(rows)
	var clock := CheckBox.new()
	clock.text = "Ход суток на этой карте"
	clock.tooltip_text = "В редакторе виден выбранный час. В игре от него начинается движение солнца."
	clock.toggled.connect(func(enabled: bool):
		if not _syncing and is_instance_valid(_map):
			_commit("day_cycle_enabled", _map.day_cycle_enabled, enabled, false))
	_atmosphere_switches["day_cycle_enabled"] = clock
	rows.add_child(clock)
	for key in CLOCK_FIELDS: _add_slider(key, rows)
	rows.add_child(HSeparator.new())
	_add_atmosphere_controls(rows, ["fog_enabled", "fog_light_color", "fog_strength", "fog_depth_begin", "fog_depth_end", "fog_sky_affect", "fog_aerial", "fog_sun_scatter"])
	rows.add_child(HSeparator.new())
	_add_atmosphere_controls(rows, ["volumetric_fog_enabled", "volumetric_fog_albedo", "volumetric_fog_density_m",
		"volumetric_fog_range_m", "sun_volume_energy", "volumetric_sky_affect", "volumetric_anisotropy", "sky_sunbeam_strength"])
	rows.add_child(HSeparator.new())
	_add_atmosphere_controls(rows, ["sky_clouds_enabled", "sky_cloud_highlight", "sky_cloud_shade",
		"sky_cloud_cover", "sky_cloud_speed_m", "sky_cloud_shadow_strength"])
	rows.add_child(HSeparator.new())
	_add_atmosphere_controls(rows, ["exterior_blur_percent", "exterior_darkness_percent", "exterior_view_distance_m"])
	_add_atmosphere_controls(rows, ["interior_door_fill_percent",
		"interior_bounce_strength", "interior_bounce_color", "interior_bounce_shadows"])


func _add_atmosphere_controls(rows: VBoxContainer, keys: Array[String]) -> void:
	for key: String in keys:
		if ATMOSPHERE_SWITCHES.has(key):
			var toggle := CheckBox.new()
			toggle.text = ATMOSPHERE_SWITCHES[key]
			toggle.toggled.connect(_atmosphere_toggled.bind(key))
			_atmosphere_switches[key] = toggle
			rows.add_child(toggle)
		elif key in ATMOSPHERE_COLORS:
			_add_color(key, rows)
		else:
			_add_slider(key, rows)


func _atmosphere_toggled(value: bool, key: String) -> void:
	if not _syncing and _target(key) != null:
		_commit(key, _map.get(key), value, false)


func _add_world_presets() -> void:
	var page := VBoxContainer.new()
	page.name = "Пресеты"
	_tabs.add_child(page)
	var light_label := Label.new()
	light_label.text = "Освещение мира"
	page.add_child(light_label)
	_world_light_choice = OptionButton.new()
	_world_light_choice.add_item("Свет карты")
	_world_light_choice.set_item_metadata(0, EmberLights.MAP_LIGHT)
	for preset: int in EmberLights.WORLD_LIGHT_ORDER:
		var index := _world_light_choice.item_count
		_world_light_choice.add_item(EmberLights.MATERIAL_LIGHT_PRESETS[preset].name)
		_world_light_choice.set_item_metadata(index, preset)
	_world_light_choice.item_selected.connect(_select_world_light)
	page.add_child(_world_light_choice)
	var library = EmberMapLoader.WorldPresets
	var rows := [
		["sky_preset", "Небо", library.skies],
		["weather_preset", "Погода", library.weather],
		["default_npc_model", "Модель для новых квестовых NPC", library.npc_models],
	]
	for row in rows:
		var label := Label.new()
		label.text = row[1]
		page.add_child(label)
		var choice := OptionButton.new()
		page.add_child(choice)
		var key: String = row[0]
		choice.add_item("Из общих настроек" if key == "default_npc_model" else "Настройка карты")
		choice.set_item_metadata(0, null)
		choice.set_item_disabled(0, key == "sky_preset")
		for preset: Resource in row[2]:
			var title := preset.resource_name
			if title.is_empty(): title = preset.resource_path.get_file().get_basename()
			choice.add_item(title)
			choice.set_item_metadata(choice.item_count - 1, preset)
		_world_preset_choices[key] = choice
		choice.item_selected.connect(_select_world_preset.bind(key, choice))


func _select_world_light(index: int) -> void:
	if not is_instance_valid(_map) or not _map.supports_world_light(): return
	var preset: int = _world_light_choice.get_item_metadata(index)
	_commit_nature_properties(_map, {"world_light_profile": preset, "day_cycle_enabled": false},
		{"world_light_profile": _map.world_light_profile, "day_cycle_enabled": _map.day_cycle_enabled},
		"Освещение карты")


func _refresh_world_light_choice() -> void:
	if not is_instance_valid(_world_light_choice):
		return
	_world_light_choice.disabled = not is_instance_valid(_map) or not _map.supports_world_light()
	var selected := 0
	if not _world_light_choice.disabled:
		for index in range(1, _world_light_choice.item_count):
			if _world_light_choice.get_item_metadata(index) == _map.world_light_profile:
				selected = index
				break
	_world_light_choice.select(selected)


func _select_world_preset(index: int, key: String, choice: OptionButton) -> void:
	if not is_instance_valid(_map) or not is_instance_valid(_history):
		return
	var preset: Resource = choice.get_item_metadata(index)
	var old: Resource = _map.get(key)
	if old == preset: return
	if _history is EditorUndoRedoManager:
		_history.create_action("Выбрать общий пресет", UndoRedo.MERGE_DISABLE, _scene)
	else:
		_history.create_action("Выбрать общий пресет")
	_history.add_do_property(_map, key, preset)
	_history.add_undo_property(_map, key, old)
	if old == null and _environment != null:
		if key == "sky_preset":
			_history.add_undo_property(_environment, "sky", _environment.sky)
			_history.add_undo_property(_environment, "background_mode", _environment.background_mode)
	_history.commit_action()


func _refresh_world_preset_choices() -> void:
	for key: String in _world_preset_choices:
		var choice := _world_preset_choices[key] as OptionButton
		choice.disabled = not is_instance_valid(_map)
		var selected := 0
		if not choice.disabled:
			for index in range(1, choice.item_count):
				if _map.get(key) == choice.get_item_metadata(index):
					selected = index
					break
		choice.select(selected)


func set_target(scene: Node, map: EmberMapLoader, history: Object) -> void:
	if not _dragging.is_empty(): _drag_ended(true, _dragging)
	if not _color_editing.is_empty(): _color_closed(_color_editing)
	if is_instance_valid(_history) and _history.has_signal("version_changed") and _history.is_connected("version_changed", refresh):
		_history.disconnect("version_changed", refresh)
	if _map != map:
		_disconnect_quality()
		_restore_editor_quality()
	_scene = scene
	_map = map
	if is_instance_valid(_map):
		if not _map.quality_changed.is_connected(_map_quality_changed): _map.quality_changed.connect(_map_quality_changed)
		if not _map.world_light_changed.is_connected(_sync_world_environment):
			_map.world_light_changed.connect(_sync_world_environment)
		_map.apply_quality()
		_apply_editor_quality()
	_refresh_grass_choices()
	_region = UpstreamLook.COMMON_REGION
	if _region_picker != null: _region_picker.clear()
	if is_instance_valid(_map): _map.refresh_compact_material_light()
	_sun = map.world_sun_node() if is_instance_valid(map) else null
	_sync_world_environment()
	_history = history
	if is_instance_valid(_history) and _history.has_signal("version_changed"):
		_history.connect("version_changed", refresh)
	_water = null
	_connected_water = null
	if is_instance_valid(scene):
		_connected_water = scene.get_node_or_null("ConnectedWater")
		if is_instance_valid(_connected_water) and _connected_water.get("map") != map: _connected_water = null
		for node in scene.find_children("*", "Node", true, false):
			if node.has_method("water_settings_map") and node.call("water_settings_map") == map:
				_water = node
				break
	_dragging = ""
	_color_editing = ""
	refresh()


func _disconnect_quality() -> void:
	if not is_instance_valid(_map): return
	if _map.quality_changed.is_connected(_map_quality_changed):
		_map.quality_changed.disconnect(_map_quality_changed)
	if _map.world_light_changed.is_connected(_sync_world_environment):
		_map.world_light_changed.disconnect(_sync_world_environment)


func _sync_world_environment() -> void:
	var world := _map.world_environment_node() if is_instance_valid(_map) else null
	_environment = world.environment if world != null else null


func _map_quality_changed() -> void:
	_apply_editor_quality()
	if is_instance_valid(_tabs): refresh()


func _apply_editor_quality() -> void:
	if not Engine.is_editor_hint() or not is_instance_valid(_map): return
	# Resolve the editor-only service dynamically: this panel also runs in F6/export.
	var editor := Engine.get_singleton("EditorInterface")
	if editor == null: return
	# Map.get_viewport() is the editor Window, not its four 3D SubViewports.
	for index in 4:
		var viewport := editor.call("get_editor_viewport_3d", index) as SubViewport
		if viewport == null: continue
		var known := false
		for previous in _editor_quality_before:
			if previous.viewport.get_ref() == viewport: known = true; break
		if not known:
			_editor_quality_before.append({"viewport": weakref(viewport), "taa": viewport.use_taa,
				"msaa": viewport.msaa_3d, "debanding": viewport.use_debanding, "atlas": viewport.positional_shadow_atlas_size})
		_map.apply_viewport_quality(viewport)


func _restore_editor_quality() -> void:
	for previous in _editor_quality_before:
		var viewport := previous.viewport.get_ref() as Viewport
		if not is_instance_valid(viewport): continue
		viewport.use_taa = previous.taa
		viewport.msaa_3d = previous.msaa
		viewport.use_debanding = previous.debanding
		viewport.positional_shadow_atlas_size = previous.atlas
	_editor_quality_before.clear()


func _exit_tree() -> void:
	_disconnect_quality()
	_restore_editor_quality()


func apply_runtime_water(scene_path: String, node_path: NodePath, values: Dictionary, sun_values := {}) -> Dictionary:
	if not is_instance_valid(_scene) or not is_instance_valid(_water) or _scene.scene_file_path != scene_path or _scene.get_path_to(_water) != node_path:
		return {"ok": false, "message": "Откройте исходную сцену воды в редакторе."}
	if not _dragging.is_empty() or not _color_editing.is_empty():
		return {"ok": false, "message": "Завершите изменение ползунка в редакторе и повторите."}
	# Reject both allowlists before touching the scene. Arbitrary transforms,
	# camera state, paths and unknown properties are never imported.
	if values.size() != WATER_VALUES.size() + WATER_COLORS.size():
		return {"ok": false, "message": "Состав настроек изменился. Перезапустите F6."}
	var before: Dictionary = {}
	var after: Dictionary = {}
	var sun_before: Dictionary = {}
	var sun_after: Dictionary = {}
	if not sun_values.is_empty():
		if not is_instance_valid(_sun) or sun_values.size() != EmberLights.SUN_LOOK_VALUES.size():
			return {"ok": false, "message": "Состав настроек света изменился. Перезапустите F6."}
		for key in EmberLights.SUN_LOOK_VALUES:
			var value: Variant = sun_values.get(key)
			var spec: Array = EmberLights.SUN_LOOK_VALUES[key]
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) < float(spec[2]) or float(value) > float(spec[3]):
				return {"ok": false, "message": "Получены некорректные настройки солнца."}
			var previous := EmberLights.sun_look_value(_sun, spec[1])
			if not is_equal_approx(previous, float(value)):
				sun_before[spec[1]] = previous
				sun_after[spec[1]] = float(value)
	for key in WATER_VALUES:
		var value: Variant = values.get(key)
		if not (value is float or value is int) or not is_finite(float(value)):
			return {"ok": false, "message": "Получены некорректные настройки воды."}
		var spec: Array = WATER_VALUES[key]
		if float(value) < float(spec[1]) or float(value) > float(spec[2]):
			return {"ok": false, "message": "Настройки воды выходят за допустимые границы."}
		if spec.size() > 5 and float(value) != roundf(float(value)):
			return {"ok": false, "message": "Выберите один из способов обтекания."}
		if not is_equal_approx(float(_water.get(key)), float(value)):
			before[key] = _water.get(key)
			after[key] = float(value)
	for key in WATER_COLORS:
		var value: Variant = values.get(key)
		if not value is Color:
			return {"ok": false, "message": "Получен некорректный цвет воды."}
		for component in [value.r, value.g, value.b, value.a]:
			if not is_finite(component) or component < 0.0 or component > 1.0:
				return {"ok": false, "message": "Цвет воды выходит за допустимые границы."}
		if value.a != 1.0:
			return {"ok": false, "message": "Для прозрачности используйте отдельный регулятор воды."}
		if _water.get(key) != value:
			before[key] = _water.get(key)
			after[key] = value
	if float(values.water_color_end_m) < float(values.water_color_start_m) + 0.009:
		return {"ok": false, "message": "Конец цветового перехода должен быть глубже начала."}
	if after.is_empty() and sun_after.is_empty():
		return {"ok": true, "message": "Редактор уже содержит эти настройки."}
	if _history is EditorUndoRedoManager:
		(_history as EditorUndoRedoManager).create_action("Вода: применить настройки F6", UndoRedo.MERGE_DISABLE, _scene)
		for property in sun_after:
			Callable(_history, "add_do_method").callv([self, "_apply_value", _sun, property, sun_after[property], false, -1.0])
			Callable(_history, "add_undo_method").callv([self, "_apply_value", _sun, property, sun_before[property], false, -1.0])
		for key in after:
			(_history as EditorUndoRedoManager).add_do_property(_water, key, after[key])
			(_history as EditorUndoRedoManager).add_undo_property(_water, key, before[key])
		Callable(_history, "add_do_method").callv([_water, "refresh_water_settings"])
		Callable(_history, "add_undo_method").callv([_water, "refresh_water_settings"])
		(_history as EditorUndoRedoManager).commit_action()
	elif _history is UndoRedo:
		(_history as UndoRedo).create_action("Вода: применить настройки F6")
		for property in sun_after:
			(_history as UndoRedo).add_do_method(Callable(self, "_apply_value").bind(_sun, property, sun_after[property], false, -1.0))
			(_history as UndoRedo).add_undo_method(Callable(self, "_apply_value").bind(_sun, property, sun_before[property], false, -1.0))
		for key in after:
			(_history as UndoRedo).add_do_property(_water, key, after[key])
			(_history as UndoRedo).add_undo_property(_water, key, before[key])
		(_history as UndoRedo).add_do_method(Callable(_water, "refresh_water_settings"))
		(_history as UndoRedo).add_undo_method(Callable(_water, "refresh_water_settings"))
		(_history as UndoRedo).commit_action()
	else:
		return {"ok": false, "message": "История редактора недоступна. Повторите после открытия сцены."}
	refresh()
	return {"ok": true, "message": "Перенесено. В редакторе: Ctrl+S — сохранить, Ctrl+Z — отменить."}


func publish_common_water(path := COMMON_WATER_PATH) -> bool:
	if not is_instance_valid(_water) or _water.scene_file_path != path:
		return _common_water_status("У этой карты другой источник настроек воды.", false)
	if not _dragging.is_empty() or not _color_editing.is_empty():
		return _common_water_status("Завершите настройку цвета или ползунка.", false)
	if not (_history is EditorUndoRedoManager or _history is UndoRedo):
		return _common_water_status("История редактора недоступна.", false)
	var preset := _load_common_water(path)
	if preset == null:
		return _common_water_status("Не удалось открыть общий пресет воды.", false)
	var before: Dictionary = preset.water_settings_snapshot()
	preset.free()
	var after: Dictionary = _water.water_settings_snapshot()
	if before == after:
		return _common_water_status("Общий пресет уже содержит эти настройки.", true)
	if not _write_common_water(path, before, after):
		return false
	var title := "Вода: сохранить общий пресет"
	if _history is EditorUndoRedoManager:
		var history := _history as EditorUndoRedoManager
		history.create_action(title, UndoRedo.MERGE_DISABLE, _scene)
		history.add_do_method(self, "_write_common_water", path, before, after)
		history.add_undo_method(self, "_write_common_water", path, after, before)
		history.commit_action(false)
	else:
		var history := _history as UndoRedo
		history.create_action(title)
		history.add_do_method(_write_common_water.bind(path, before, after))
		history.add_undo_method(_write_common_water.bind(path, after, before))
		history.commit_action(false)
	return true


func _load_common_water(path: String) -> Node:
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		return null
	var preset := scene.instantiate()
	if preset.has_method("water_settings_snapshot"):
		return preset
	preset.free()
	return null


func _write_common_water(path: String, expected: Dictionary, values: Dictionary) -> bool:
	var preset := _load_common_water(path)
	if preset == null:
		return _common_water_status("Не удалось открыть общий пресет воды.", false)
	if preset.water_settings_snapshot() != expected:
		preset.free()
		return _common_water_status("Общий пресет уже изменён. Текущая версия сохранена.", false)
	for key in values:
		preset.set(key, values[key])
	var scene := PackedScene.new()
	var error := scene.pack(preset)
	preset.free()
	if error == OK:
		error = ResourceSaver.save(scene, path)
	if error != OK:
		return _common_water_status("Не удалось сохранить общий пресет: %s" % error_string(error), false)
	ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE)
	return _common_water_status("Общий пресет сохранён. Переоткройте другие карты, чтобы увидеть изменения.", true)


func _common_water_status(message: String, ok: bool) -> bool:
	_water_publish_status.text = message
	return ok


func _target(key: String) -> Object:
	if not is_instance_valid(_scene): return null
	if key.begins_with(NATURE_WATER_PREFIX):
		return _connected_water if _has_nature_water() else null
	if key == "day_cycle_enabled" or CLOCK_FIELDS.has(key): return _map if is_instance_valid(_map) else null
	if key == "world_light_profile": return _map
	if MEADOW_WIND_FIELDS.has(key) and is_instance_valid(_map):
		var terrain := _map.native_terrain_node()
		return terrain if terrain != null and terrain.get("nature_meadow_enabled") == true else null
	if key == NATIVE_WATER_REFLECTION:
		return _connected_water if is_instance_valid(_connected_water) else null
	if key == "sun_volume_energy":
		return _sun if is_instance_valid(_sun) else null
	if ATMOSPHERE_VALUES.has(key) or ATMOSPHERE_SWITCHES.has(key) or key in ATMOSPHERE_COLORS:
		if not is_instance_valid(_map) or _environment == null: return null
		if key in WEATHER_FIELDS and _map.weather_preset != null: return null
		return _map
	if ANOMALY_VALUES.has(key):
		return _map.get_node_or_null("WorldAnomaly") if is_instance_valid(_map) else null
	if GRASS_VALUES.has(key):
		return _map.get_node_or_null(_grass_paths[_grass_choice.selected]) if is_instance_valid(_map) and _grass_choice.selected >= 0 and _grass_choice.selected < _grass_paths.size() else null
	if key == "compact_style_rim_enabled": return _map if is_instance_valid(_map) else null
	if MATERIAL_VALUES.has(key) or DEPTH_VALUES.has(key) or VOXEL_LIGHT_VALUES.has(key) or key == "compact_material_gray_preview":
		return _map if is_instance_valid(_map) and _map.compact_terrain != null else null
	if WATER_VALUES.has(key) or WATER_COLORS.has(key): return _water if is_instance_valid(_water) else null
	if key in ["shadow_resolution", "shadow_filter", "use_taa"]: return _map if is_instance_valid(_map) else null
	if key.begins_with("sun_") or key == "shadow_softness" or key == "shadows":
		return _sun if is_instance_valid(_sun) else null
	return _environment if is_instance_valid(_environment) else null


func _property(key: String) -> String:
	if key.begins_with(NATURE_WATER_PREFIX) or key in ["day_cycle_enabled", "world_light_profile"] or CLOCK_FIELDS.has(key) or MEADOW_WIND_FIELDS.has(key):
		return key
	if ATMOSPHERE_VALUES.has(key): return ATMOSPHERE_VALUES[key][1]
	if ATMOSPHERE_SWITCHES.has(key) or key == NATIVE_WATER_REFLECTION: return key
	if SHADOW_VALUES.has(key): return SHADOW_VALUES[key][1]
	if ANOMALY_VALUES.has(key): return ANOMALY_VALUES[key][1]
	if DEPTH_VALUES.has(key) or VOXEL_LIGHT_VALUES.has(key): return key
	if GRASS_VALUES.has(key): return GRASS_VALUES[key][1]
	if MATERIAL_VALUES.has(key) or key in ["compact_material_gray_preview", "compact_style_rim_enabled", "ssao_enabled"]: return key
	if WATER_VALUES.has(key) or WATER_COLORS.has(key): return key
	if key == "shadows": return "shadow_enabled"
	if key == "use_taa": return "use_taa"
	return str(VALUES[key][1]) if VALUES.has(key) else str(COLORS[key][1])

func _shadow_world_unit(target: Object) -> float:
	# Read the target's map, so undoing after switching maps keeps the right scale.
	var node := target as Node
	while node != null:
		if node is EmberMapLoader: return maxf(node.imported_tile_size, 0.001)
		node = node.get_parent()
	return 1.0


func _value(target: Object, property: String) -> Variant:
	if property.begins_with(NATURE_WATER_PREFIX):
		var key := property.trim_prefix(NATURE_WATER_PREFIX)
		var values := _water_dictionary(target, &"nature_water_values")
		return UpstreamLook.resolve_field(_region, key, values.get(key, _water_default(key)),
			_water_dictionary(target, &"nature_region_overrides"),
			_water_dictionary(target, &"nature_region_labels", UpstreamLook.REGION_LIST))
	if property in ["directional_shadow_max_distance", "directional_shadow_pancake_size"]:
		return float(target.get(property)) / _shadow_world_unit(target)
	if property == "directional_shadow_fade_start": return float(target.get(property)) * 100.0
	if property.begins_with("_anomaly_"):
		return target.position["xyz".find(property.right(1))]/_map.imported_tile_size
	if property in ["_grass_x", "_grass_z"]:
		var map: EmberMapLoader = target._map()
		var unit: float = map.imported_tile_size if map != null else 1.0
		return (target.position.x if property == "_grass_x" else target.position.z)/unit
	if property in ["_grass_width", "_grass_length"]: return target.size_blocks.x if property == "_grass_width" else target.size_blocks.y
	if property.begins_with("_sun_"):
		return EmberLights.sun_look_value(target as DirectionalLight3D, property)
	return target.get(property)


func _slider_spec(key: String) -> Array:
	if key.begins_with(NATURE_WATER_PREFIX):
		var field := _nature_water_field(key.trim_prefix(NATURE_WATER_PREFIX))
		return [field[0], key, field[1], field[2], field[3]]
	if CLOCK_FIELDS.has(key): return CLOCK_FIELDS[key]
	if MEADOW_WIND_FIELDS.has(key): return MEADOW_WIND_FIELDS[key]
	if ATMOSPHERE_VALUES.has(key): return ATMOSPHERE_VALUES[key]
	if key == NATIVE_WATER_REFLECTION: return ["Блеск воды в тени, %", key, 0.0, 100.0, 1.0]
	if SHADOW_VALUES.has(key): return SHADOW_VALUES[key]
	if ANOMALY_VALUES.has(key): return ANOMALY_VALUES[key]
	if DEPTH_VALUES.has(key): return DEPTH_VALUES[key]
	if VOXEL_LIGHT_VALUES.has(key): return VOXEL_LIGHT_VALUES[key]
	if GRASS_VALUES.has(key): return GRASS_VALUES[key]
	if MATERIAL_VALUES.has(key): return MATERIAL_VALUES[key]
	if WATER_VALUES.has(key):
		var water: Array = WATER_VALUES[key]
		return [water[0], key, water[1], water[2], water[3]]
	return VALUES[key]


func _add_slider(key: String, parent: VBoxContainer) -> void:
	var spec: Array = _slider_spec(key)
	var row := VBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = str(spec[0])
	if SHADOW_HELP.has(key): row.tooltip_text = SHADOW_HELP[key]
	if key in ["water_detail_begin_m", "water_detail_end_m"]:
		row.tooltip_text = "Расстояние от камеры: рядом полная рябь и разводы, вдали меньше мелких деталей. Второй порог должен быть больше первого; иначе переход занимает 1 м."
	if key == "water_density": row.tooltip_text = "Как быстро с глубиной скрывается дно. 0 — без поглощения; 1 — прежняя вода. Пена и отражения сохраняются."
	if key == "water_transparency": row.tooltip_text = "Общая видимость дна: 0 — только цвет воды; 1 — прежняя прозрачность с учётом плотности и глубины."
	if key == "water_color_softness": row.tooltip_text = "0 — резкая граница оттенков, 1 — плавное смешивание между заданными глубинами."
	if key == "tree_foliage_detail": row.tooltip_text = "0 — ровный цвет листа, 1 — полный рисунок атласа. Силуэт и светотень сохраняются."
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	if (SHADOW_VALUES.has(key) and spec.size() > 5) or (ANOMALY_VALUES.has(key) and spec.size() > 5) or MATERIAL_VALUES.has(key) or (WATER_VALUES.has(key) and WATER_VALUES[key].size() > 5):
		var choice := OptionButton.new()
		choice.name = key
		var items: Array = spec[5] if SHADOW_VALUES.has(key) or ANOMALY_VALUES.has(key) or MATERIAL_VALUES.has(key) else WATER_VALUES[key][5]
		for i in items.size(): choice.add_item(str(items[i]), int(spec[6][i]) if SHADOW_VALUES.has(key) and spec.size()>6 else i)
		row.add_child(choice)
		_choices[key] = choice
		choice.item_selected.connect(func(index: int):
			if _syncing or _target(key) == null: return
			var value: Variant = choice.get_item_id(index) if SHADOW_VALUES.has(key) else bool(index) if key == "anomaly_enabled" else index+(1 if key == "anomaly_look" else 0)
			_commit(key, _value(_target(key), _property(key)), value, false, -1.0))
		return
	var controls := HBoxContainer.new()
	row.add_child(controls)
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = float(spec[2])
	slider.max_value = float(spec[3])
	slider.step = float(spec[4])
	controls.add_child(slider)
	var readout := Label.new()
	readout.custom_minimum_size.x = 38
	controls.add_child(readout)
	_sliders[key] = slider
	_readouts[key] = readout
	slider.drag_started.connect(_drag_started.bind(key))
	slider.drag_ended.connect(_drag_ended.bind(key))
	slider.value_changed.connect(_slider_changed.bind(key))


func _add_color(key: String, parent: VBoxContainer = null) -> void:
	var row := HBoxContainer.new()
	(parent if parent != null else _light_rows).add_child(row)
	var label := Label.new()
	if key.begins_with(NATURE_WATER_PREFIX):
		label.text = _nature_water_field(key.trim_prefix(NATURE_WATER_PREFIX))[0]
	else:
		label.text = str(WATER_COLORS[key]) if WATER_COLORS.has(key) else str(COLORS[key][0])
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(68, 26)
	picker.edit_alpha = false
	row.add_child(picker)
	_pickers[key] = picker
	picker.pressed.connect(_color_started.bind(key))
	picker.color_changed.connect(_color_changed.bind(key))
	picker.popup_closed.connect(_color_closed.bind(key))


func refresh() -> void:
	if _restoring_runtime_look: return
	_refresh_water_regions()
	_refresh_world_preset_choices()
	_refresh_world_light_choice()
	if not is_node_ready(): return
	_syncing = true
	if _map_audio_button != null:
		var audio := _scene.get_node_or_null("IslandAudio") if is_instance_valid(_scene) else null
		_map_audio_button.disabled = audio == null or audio.get("soundscape") == null
	_nature_water_rows.visible = _has_nature_water()
	_old_water_rows.visible = not _nature_water_rows.visible
	var surf_region := _region in [UpstreamLook.COMMON_REGION, "sea", "lakes"] or _region.begins_with("lake:")
	var coastal: bool = _has_nature_water() and _connected_water.get("nature_scatter_island_look") == true
	_surf_button.visible = (coastal and surf_region) or UpstreamLook.STYLIZED_STUDY in OS.get_cmdline_user_args()
	_surf_rows.visible = _surf_button.visible and _surf_button.button_pressed
	var available := is_instance_valid(_scene) and is_instance_valid(_sun) and _environment != null
	_terrain_materials_button.disabled = not is_instance_valid(_map) or _map.compact_terrain == null
	for button in _material_light_buttons:button.disabled=not available
	if not available:
		_hint.text = "На карте нужны Look/Sun и Look/WorldEnvironment."
	else:
		_hint.text = "Настройки сохраняются в сцене карты." if Engine.is_editor_hint() else "Изменения видны сразу. «Записать» сохранит их для следующего запуска."
	if _has_nature_water():
		_water_hint.text = "Выбери общие параметры, тип воды или конкретный участок."
	elif is_instance_valid(_water):
		_water_hint.text = "Вода этой карты."
	else:
		_water_hint.text = "На карте не найден контроллер воды."
	for key: String in _atmosphere_switches:
		var toggle := _atmosphere_switches[key]
		toggle.disabled = _target(key) == null
		if not toggle.disabled: toggle.set_pressed_no_signal(bool(_map.get(key)))
	_publish_water.visible = is_instance_valid(_water) and _water.scene_file_path == COMMON_WATER_PATH
	_water_publish_status.visible = _publish_water.visible
	for key in _choices:
		var choice := _choices[key] as OptionButton
		var target := _target(key)
		choice.disabled = target == null
		if key == "world_look" and is_instance_valid(_map):
			choice.disabled = _map.compact_terrain == null or _map.compact_ground_style != 1
			choice.tooltip_text = "Общий облик земли, камней, деревьев и травы. Требуется детальная исходная поверхность земли."
			if _map.native_terrain!=null:
				var bridge:Node=_map._native_terrain_bridge
				choice.tooltip_text="Детальный Terrain3D — источник. Остальные облики вычисляются из его высот и материалов."
				if bridge!=null and bridge.presentation!=null and bridge.presentation.busy:choice.tooltip_text=bridge.presentation.state
		if key == "compact_ground_style" and is_instance_valid(_map):
			var terrain := _map.compact_terrain
			choice.disabled = _map.world_look >= 0 or terrain == null or terrain.width*terrain.depth > _map.smooth_column_limit()
			choice.tooltip_text = "Для общей локации используйте «Облик всей локации»." if _map.world_look >= 0 else "Форма исходной физической поверхности."
		if target != null:
			var value := int(_value(target, _property(key)))
			choice.select(choice.get_item_index(value) if SHADOW_VALUES.has(key) else value-(1 if key == "anomaly_look" else 0))
	_rim_switch.disabled = not is_instance_valid(_map)
	if is_instance_valid(_map): _rim_switch.set_pressed_no_signal(_map.compact_style_rim_enabled)
	_gray_switch.disabled = _target("compact_material_gray_preview") == null
	if not _gray_switch.disabled: _gray_switch.set_pressed_no_signal(_map.compact_material_gray_preview)
	_contact_switch.disabled = not available
	if _environment != null: _contact_switch.set_pressed_no_signal(_environment.ssao_enabled)
	for key in _sliders:
		var slider := _sliders[key] as HSlider
		var target := _target(key)
		slider.editable = is_instance_valid(_scene) and target != null
		if key.begins_with(NATURE_WATER_PREFIX):
			var field: String = key.trim_prefix(NATURE_WATER_PREFIX)
			if UpstreamLook.is_sea_field(field):
				slider.editable = slider.editable and _region in ["all", "sea"]
				if field.begins_with("sea_wind_"):
					slider.tooltip_text = "Задаёт граничную волну физического решателя на открытой кромке моря."
				else:
					slider.tooltip_text = "Действует на морском мелководье. Выбери «Море» для отдельной настройки."
		if key == NATIVE_WATER_REFLECTION or WATER_VALUES.has(key):
			slider.get_parent().get_parent().visible = target != null
		if key in ["reaction_spread_speed", "reaction_opening", "reaction_birth_seconds"]:
			var analytic: bool = not is_instance_valid(_water) or _water.obstacle_wave_mode == 0
			slider.editable = slider.editable and analytic
			slider.tooltip_text = "Параметр отдельных дуг. В живом взаимодействии след распространяется общим полем волн." if not analytic else ""
		if target != null and key != _dragging:
			var current: Variant = _value(target, _property(key))
			if current is int or current is float:
				slider.set_value_no_signal(float(current))
			else:
				slider.editable = false
		(_readouts[key] as Label).text = _readout_text(key, slider.value)
	_taa_switch.disabled = not is_instance_valid(_map)
	if is_instance_valid(_map): _taa_switch.set_pressed_no_signal(_map.use_taa)
	_shadow_switch.disabled = not available
	if is_instance_valid(_sun):
		_shadow_switch.set_pressed_no_signal(_sun.shadow_enabled)
		var distance := _sun.directional_shadow_max_distance / _shadow_world_unit(_sun)
		if _shadow_hint != null: _shadow_hint.text = "Солнце · затухание с %.1f до %.1f м от камеры. Пропажу вблизи проверяйте отдельно: «Дополнительно»." % [distance*_sun.directional_shadow_fade_start, distance]
	elif _shadow_hint != null: _shadow_hint.text = "На карте нужен источник Look/Sun."
	for key in _pickers:
		var picker := _pickers[key] as ColorPickerButton
		var target := _target(key)
		picker.disabled = target == null if WATER_COLORS.has(key) or key in ATMOSPHERE_COLORS else not available
		if target != null and key != _color_editing:
			var current: Variant = _value(target, _property(key))
			if current is Color:
				picker.color = current
			else:
				picker.disabled = true
		if key == "fog_light_color":
			var preset_is_active := is_instance_valid(_map) and _map.weather_preset != null
			picker.tooltip_text = "Выберите «Пресеты → Погода → Настройка карты», чтобы задать свой цвет." if preset_is_active else ""
			if preset_is_active: picker.color = _map.weather_preset.fog_light_color
	var anomaly := _target("anomaly_radius") as Node
	_anomaly_hint.text = "На этой карте нет сферы WorldAnomaly." if anomaly == null else "Снаружи — детальный мир. " + str(anomaly.preparation_state) + (". Для сферы выберите детальный облик всей локации." if _map.world_look != 0 else "")
	if anomaly!=null and _map.native_terrain!=null:_anomaly_hint.text="Детальный Terrain3D — источник сферы. "+str(anomaly.preparation_state)+(". Для сферы выберите детальный облик всей локации." if _map.world_look!=0 else "")
	_syncing = false


func _process(_delta: float) -> void:
	if visible and Engine.get_process_frames() % 15 == 0 and _dragging.is_empty() and _color_editing.is_empty():
		refresh()


func _preview_anomaly() -> void:
	if not is_instance_valid(_map): return
	var anomaly := _map.get_node_or_null("WorldAnomaly")
	if anomaly != null: anomaly.request_preview()
	refresh()


func _stop_anomaly_preview() -> void:
	if not is_instance_valid(_map): return
	var anomaly := _map.get_node_or_null("WorldAnomaly")
	if anomaly != null: anomaly.stop_preview()
	refresh()


func _drag_started(key: String) -> void:
	var target := _target(key)
	if target == null: return
	_dragging = key
	_before = _value(target, _property(key))
	if key.begins_with(NATURE_WATER_PREFIX): _water_values_before = _water_region_state(target)
	_enabled_before = _environment.adjustment_enabled if _environment != null else false
	_sky_before = _environment.ambient_light_sky_contribution if _environment != null else 1.0


func _slider_changed(value: float, key: String) -> void:
	if _syncing: return
	if WATER_VALUES.has(key) and is_instance_valid(_water):
		value = _water.water_color_depth_value(key, value)
		(_sliders[key] as HSlider).set_value_no_signal(value)
	(_readouts[key] as Label).text = _readout_text(key, value)
	var target := _target(key)
	if target == null: return
	if _dragging == key:
		_apply_value(target, _property(key), value, true, _active_sky_share(key, _sky_before))
	else:
		_commit(key, _value(target, _property(key)), value, _environment.adjustment_enabled if _environment != null else false)


func _readout_text(key: String, value: float) -> String:
	var step := float(_slider_spec(key)[4])
	return ("%.4f" if step < 0.001 else "%.3f" if step < 0.01 else "%.2f") % value


func _drag_ended(_changed: bool, key: String) -> void:
	if _dragging != key: return
	_dragging = ""
	_commit(key, _before, (_sliders[key] as HSlider).value, _enabled_before, _sky_before)


func _shadow_toggled(value: bool) -> void:
	if _syncing or not is_instance_valid(_sun): return
	_commit("shadows", _sun.shadow_enabled, value, _environment.adjustment_enabled if _environment != null else false)


func _color_started(key: String) -> void:
	var target := _target(key)
	if target == null: return
	_color_editing = key
	_before = _value(target, _property(key))
	if key.begins_with(NATURE_WATER_PREFIX): _water_values_before = _water_region_state(target)
	_enabled_before = _environment.adjustment_enabled if _environment != null else false
	_sky_before = _environment.ambient_light_sky_contribution if _environment != null else 1.0


func _color_changed(value: Color, key: String) -> void:
	if _syncing: return
	var target := _target(key)
	if target == null: return
	if _color_editing == key:
		_apply_value(target, _property(key), value, true, _active_sky_share(key, _sky_before))
	else:
		_commit(key, _value(target, _property(key)), value, _environment.adjustment_enabled if _environment != null else false)


func _color_closed(key: String) -> void:
	if _color_editing != key: return
	_color_editing = ""
	_commit(key, _before, (_pickers[key] as ColorPickerButton).color, _enabled_before, _sky_before)


func _active_sky_share(key: String, before: float) -> float:
	if key != "ambient_color" and key != "ambient_energy":
		return -1.0
	return 0.25 if before >= 0.999 else before


func _apply_value(target: Object, property: String, value: Variant,
		adjustments_enabled: bool, sky_share := -1.0) -> void:
	if not is_instance_valid(target): return
	if property.begins_with(NATURE_WATER_PREFIX):
		var changes := _with_water_value(_water_region_state(target), property.trim_prefix(NATURE_WATER_PREFIX), value)
		_apply_nature_properties(target, changes)
		return
	if property in ["directional_shadow_max_distance", "directional_shadow_pancake_size"]:
		target.set(property, float(value)*_shadow_world_unit(target))
	elif property == "directional_shadow_fade_start": target.set(property, float(value)/100.0)
	elif property.begins_with("_anomaly_"):
		var point: Vector3 = target.position
		point["xyz".find(property.right(1))] = float(value)*_map.imported_tile_size
		target.position = point
	elif property in ["_grass_x", "_grass_z"]:
		var map: EmberMapLoader = target._map()
		var unit: float = map.imported_tile_size if map != null else 1.0
		var point: Vector3 = target.position
		if property == "_grass_x": point.x = value*unit
		else: point.z = value*unit
		target.position = point
	elif property in ["_grass_width", "_grass_length"]:
		var dimensions: Vector2 = target.size_blocks
		if property == "_grass_width": dimensions.x = value
		else: dimensions.y = value
		target.size_blocks = dimensions
	elif property.begins_with("_sun_"):
		EmberLights.apply_sun_look_value(target as DirectionalLight3D, property, float(value))
	else: target.set(property, value)
	if target is EmberMapLoader and property == "world_light_profile":
		target.apply_world_light()
	if target is EmberMapLoader and (property == "day_cycle_enabled" or CLOCK_FIELDS.has(property)):
		target.apply_world_clock()
	if target is EmberMapLoader and (ATMOSPHERE_VALUES.has(property) or ATMOSPHERE_SWITCHES.has(property) or property in ATMOSPHERE_COLORS):
		if property not in INTERIOR_VIEW_FIELDS:
			target.apply_authored_atmosphere()
	if target is EmberMapLoader and property in ["directional_shadow_size", "directional_shadow_filter"]: target.apply_quality()
	if target is EmberMapLoader and target != _map and is_instance_valid(_map) and property in ["use_taa", "directional_shadow_size", "directional_shadow_filter"]:
		_map.apply_quality()
	if target.has_method("refresh_water_settings"):
		target.call("refresh_water_settings")
	if target is Environment and sky_share >= 0.0:
		(target as Environment).ambient_light_sky_contribution = sky_share
	if target is Environment and property.begins_with("adjustment_"):
		(target as Environment).adjustment_enabled = adjustments_enabled
	refresh()


func _refresh_grass_choices() -> void:
	if _grass_choice == null: return
	var previous := _grass_paths[_grass_choice.selected] if _grass_choice.selected >= 0 and _grass_choice.selected < _grass_paths.size() else NodePath()
	_grass_paths.clear();_grass_choice.clear()
	if is_instance_valid(_map):
		for node in _map.find_children("*", "Node3D", true, false):
			if node.get_script() == null or node.get_script().resource_path != "res://scripts/ember_grass_patch.gd": continue
			var path: NodePath = _map.get_path_to(node)
			_grass_paths.append(path);_grass_choice.add_item(str(path))
	_grass_choice.disabled = _grass_paths.is_empty()
	if not _grass_paths.is_empty(): _grass_choice.select(maxi(0,_grass_paths.find(previous)))


func apply_material_light_preset(index: int) -> void:
	if not is_instance_valid(_scene) or not is_instance_valid(_sun) or _environment==null or index<0 or index>=EmberLights.MATERIAL_LIGHT_PRESETS.size():return
	if not _dragging.is_empty():_drag_ended(true,_dragging)
	if not _color_editing.is_empty():_color_closed(_color_editing)
	var before: Dictionary={"sun_rotation":_sun.rotation_degrees,"sun_color":_sun.light_color,"sun_energy":_sun.light_energy,"ambient_color":_environment.ambient_light_color,"ambient_energy":_environment.ambient_light_energy,"ambient_source":_environment.ambient_light_source,"background_color":_environment.background_color,
		"sky": _environment.sky, "background_mode": _environment.background_mode}
	var p: Dictionary=EmberLights.MATERIAL_LIGHT_PRESETS[index]
	var rotation:=_sun.rotation_degrees;rotation.x=-p.elevation
	var preview_sky := EmberLights.world_light_sky(index) if _environment.background_mode == Environment.BG_SKY else _environment.sky
	var after: Dictionary={"sun_rotation":rotation,"sun_color":p.sun_color,"sun_energy":p.sun_energy,"ambient_color":p.ambient_color,"ambient_energy":p.ambient_energy,"ambient_source":Environment.AMBIENT_SOURCE_COLOR,"background_color":p.background_color,
		"sky": preview_sky, "background_mode": _environment.background_mode}
	if before==after:return
	var action:="Вид мира: "+str(p.name)
	if _history is EditorUndoRedoManager:
		(_history as EditorUndoRedoManager).create_action(action,UndoRedo.MERGE_DISABLE,_scene)
		Callable(_history,"add_do_method").callv([self,"_apply_material_light_values",after])
		Callable(_history,"add_undo_method").callv([self,"_apply_material_light_values",before])
		(_history as EditorUndoRedoManager).commit_action()
	elif _history is UndoRedo:
		(_history as UndoRedo).create_action(action)
		(_history as UndoRedo).add_do_method(_apply_material_light_values.bind(after))
		(_history as UndoRedo).add_undo_method(_apply_material_light_values.bind(before))
		(_history as UndoRedo).commit_action()
	else:_apply_material_light_values(after)

func _apply_material_light_values(values: Dictionary) -> void:
	if not is_instance_valid(_sun) or _environment==null:return
	_sun.rotation_degrees=values.sun_rotation;_sun.light_color=values.sun_color;_sun.light_energy=values.sun_energy
	_environment.ambient_light_color=values.ambient_color;_environment.ambient_light_energy=values.ambient_energy
	_environment.ambient_light_source=values.ambient_source
	_environment.background_color=values.background_color
	_environment.sky = values.sky
	_environment.background_mode = values.background_mode
	if is_instance_valid(_map): _map.apply_authored_atmosphere()
	refresh()

func _commit(key: String, previous: Variant, next: Variant, enabled_before: bool,
		sky_before := -1.0) -> void:
	var target := _target(key)
	if target == null or not is_instance_valid(_scene): return
	if key.begins_with(NATURE_WATER_PREFIX):
		var before := _water_values_before if not _water_values_before.is_empty() else _water_region_state(target)
		_water_values_before = {}
		var field := key.trim_prefix(NATURE_WATER_PREFIX)
		var after := _with_water_value(before, field, next) if previous != next else before
		_commit_nature_properties(target, after, before, _nature_water_field(field)[0])
		return
	if sky_before < 0.0 and _environment != null:
		sky_before = _environment.ambient_light_sky_contribution
	var sky_after := _active_sky_share(key, sky_before)
	var restore_sky := sky_before if sky_after >= 0.0 else -1.0
	var property := _property(key)
	var enabled_after := true if property.begins_with("adjustment_") else enabled_before
	_apply_value(target, property, previous, enabled_before, restore_sky)
	if previous == next: return
	var caption := "Ход суток" if key == "day_cycle_enabled" else str(ATMOSPHERE_SWITCHES[key]) if ATMOSPHERE_SWITCHES.has(key) else "Световая кромка" if key == "compact_style_rim_enabled" else "Сглаживание зерна теней" if key == "use_taa" else "Тени от солнца" if key == "shadows" else "Сравнить материалы в сером" if key == "compact_material_gray_preview" else "Мягкое затемнение в стыках" if key == "ssao_enabled" else str(_slider_spec(key)[0]) if _sliders.has(key) or _choices.has(key) else str(WATER_COLORS[key]) if WATER_COLORS.has(key) else str(COLORS[key][0])
	var action := "Вид мира: %s" % caption
	if _history is EditorUndoRedoManager:
		(_history as EditorUndoRedoManager).create_action(action, UndoRedo.MERGE_DISABLE, _scene)
		Callable(_history, "add_do_method").callv([self, "_apply_value", target, property, next, enabled_after, sky_after])
		Callable(_history, "add_undo_method").callv([self, "_apply_value", target, property, previous, enabled_before, restore_sky])
		(_history as EditorUndoRedoManager).commit_action()
	elif _history is UndoRedo:
		(_history as UndoRedo).create_action(action)
		(_history as UndoRedo).add_do_method(Callable(self, "_apply_value").bind(target, property, next, enabled_after, sky_after))
		(_history as UndoRedo).add_undo_method(Callable(self, "_apply_value").bind(target, property, previous, enabled_before, restore_sky))
		(_history as UndoRedo).commit_action()
	else:
		_apply_value(target, property, next, enabled_after, sky_after)


func finish_runtime_edit() -> void:
	if not _dragging.is_empty(): _drag_ended(true, _dragging)
	if not _color_editing.is_empty(): _color_closed(_color_editing)


func save_runtime_look() -> Error:
	finish_runtime_edit()
	var config := ConfigFile.new()
	var path := UpstreamLook.LOCAL_WORLDS
	var error := config.load(path)
	if error != OK and error != ERR_FILE_NOT_FOUND: return error
	var section := _scene.scene_file_path
	if section.is_empty(): return ERR_INVALID_PARAMETER
	for key: String in _runtime_keys():
		var target := _target(key)
		if is_instance_valid(target):
			var value: Variant = _value(target, _property(key))
			if value != null: config.set_value(section, key, value)
	if _has_nature_water():
		config.set_value(section, "water", _water_region_state(_connected_water))
	return UpstreamLook.save_presets(config, path)


func restore_runtime_look() -> void:
	var config := ConfigFile.new()
	if config.load(UpstreamLook.LOCAL_WORLDS) != OK: return
	var section := _scene.scene_file_path
	if not config.has_section(section): return
	_restoring_runtime_look = true
	if config.has_section_key(section, "world_light_profile") and is_instance_valid(_map):
		var profile: Variant = config.get_value(section, "world_light_profile")
		if profile is int and profile >= -1 and profile < EmberLights.MATERIAL_LIGHT_PRESETS.size():
			_map.world_light_profile = profile
			_map.apply_world_light()
			_sync_world_environment()
	for key: String in _runtime_keys():
		if key == "world_light_profile" or not config.has_section_key(section, key): continue
		var target := _target(key)
		if not is_instance_valid(target): continue
		var property := _property(key)
		var value: Variant = config.get_value(section, key)
		if _valid_nature_value(value, _value(target, property)):
			_apply_value(target, property, value, _environment.adjustment_enabled if _environment != null else false)
	var water: Variant = config.get_value(section, "water", {})
	if _has_nature_water() and water is Dictionary:
		for key: String in ["nature_water_values", "nature_region_overrides"]:
			if water.get(key) is Dictionary:
				_connected_water.set(key, water[key])
	_restoring_runtime_look = false
	refresh()


func _runtime_keys() -> Array[String]:
	var keys: Array[String] = [
		"day_cycle_enabled", "shadows", "use_taa", "compact_style_rim_enabled", "ssao_enabled", "world_light_profile",
	]
	for group: Dictionary in [VALUES, ATMOSPHERE_VALUES, ATMOSPHERE_SWITCHES, CLOCK_FIELDS,
			MEADOW_WIND_FIELDS, SHADOW_VALUES, COLORS]:
		keys.append_array(group.keys())
	return keys
