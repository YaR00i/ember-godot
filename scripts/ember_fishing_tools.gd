extends RefCounted

const Controls := preload("res://scripts/ember_fishing_input.gd")
const Rules := preload("res://scripts/ember_fishing_rules.gd")
const Art := preload("res://scripts/ember_storybook_ui.gd")

const NUMBERS := [
	["wait_min", "Ожидание от, с", 0.1, 45, 0.1],
	["wait_max", "Ожидание до, с", 0.1, 90, 0.1],
	["hook_window", "Окно подсечки, с", 0.2, 4, 0.05],
	["fish_speed", "Скорость рыбы ×", 0.2, 3, 0.05],
	["fish_run_gain", "Размах бокового рывка ×", 1.0, 2.4, 0.05],
	["burst_force", "Сила рывков ×", 0, 3, 0.05],
	["burst_rate", "Частота рывков ×", 0.2, 3, 0.05],
	["effort_speed", "Скорость усилия", 0.2, 8, 0.05],
	["control_half_width", "Полуширина зоны", 0.08, 0.9, 0.01],
	["fatigue_rate", "Накопление усталости", 0.01, 0.5, 0.005],
	["damage_rate", "Повреждение лески", 0, 1, 0.01],
	["error_grace", "Допуск ошибки, с", 0, 3, 0.05],
	["rod_length", "Длина удочки, м", 0.5, 5, 0.05],
	["rod_flex", "Гибкость удочки", 0, 1, 0.01],
	["rod_fish_pull", "Отклик удочки на тягу рыбы", 0, 1, 0.01],
	["float_pull_response", "Отклик поплавка на тягу рыбы", 0, 24, 0.5],
	["line_slack", "Слабина лески, м", 0, 1, 0.01],
	["drift_limit", "Допуск сноса, м", 0.05, 2, 0.01],
	["float_radius", "Радиус поплавка, м", 0.02, 0.3, 0.005],
	["float_density", "Относительная плотность поплавка", 0.05, 0.95, 0.01],
	["float_current_drag", "Влияние течения", 0.2, 4, 0.05],
	["cast_range", "Дальность заброса, м", 1, 14, 0.25],
]


static func mount(parent: VBoxContainer, session: Node) -> void:
	var toggle := Button.new()
	toggle.text = "Рыбалка"
	toggle.toggle_mode = true
	parent.add_child(toggle)
	var section := VBoxContainer.new()
	section.hide()
	parent.add_child(section)
	toggle.toggled.connect(func(open: bool) -> void:
		if open and section.get_child_count() == 0: _build(section, session)
		section.visible = open)


static func _build(parent: VBoxContainer, session: Node) -> void:
	if session.profiles.is_empty(): session.profiles = Rules.catalog()
	var fish := OptionButton.new()
	fish.add_item("По наживке и месту")
	for profile: Dictionary in session.profiles:
		fish.add_item(profile.nameRu)
		fish.set_item_metadata(fish.item_count - 1, profile.id)
	fish.item_selected.connect(func(index: int) -> void:
		session.forced_species = "" if index == 0 else str(fish.get_item_metadata(index)))
	parent.add_child(fish)
	var signal_bite := CheckButton.new()
	signal_bite.text = "Поклёвка сразу после следующего заброса"
	signal_bite.toggled.connect(func(on: bool) -> void: session.bite_on_cast = on)
	session.phase_changed.connect(func(phase: String): if phase == "bite" and not session.bite_on_cast: signal_bite.set_pressed_no_signal(false))
	parent.add_child(signal_bite)
	for spec: Array in NUMBERS:
		var row := _number(parent, spec[1], session.tuning.get(spec[0]), spec[2], spec[3], spec[4])
		var key: String = spec[0]
		row.value_changed.connect(func(value: float) -> void: session.tuning.set(key, value))
	for profile: Dictionary in session.profiles:
		var id: String = profile.id
		var row := _number(parent, "%s · вероятность ×" % profile.nameRu, session.weights.get(id, 1.0), 0.0, 8.0, 0.05)
		row.value_changed.connect(func(value: float) -> void: session.weights[id] = value)


static func _number(parent: Node, title: String, value: float, lower: float, upper: float, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	var name := Label.new()
	name.text = title
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	var field := SpinBox.new()
	field.min_value = lower
	field.max_value = upper
	field.step = step
	field.value = value
	field.custom_minimum_size.x = 94
	row.add_child(field)
	parent.add_child(row)
	return field
