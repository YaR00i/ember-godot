extends Control
## Storybook presentation. All input and rewards are owned by the session.

const Art := preload("res://scripts/ember_storybook_ui.gd")
const Controls := preload("res://scripts/ember_fishing_input.gd")
const Session := preload("res://scripts/ember_fishing_session.gd")
const Rules := preload("res://scripts/ember_fishing_rules.gd")
const PLUM := Color("3b3042ed")
const CREAM := Color("fff0d6")
const SEA := Color("8ac0b5")
const RED := Color("df8e83")
const RARITY := {"common": "Обычная", "uncommon": "Необычная", "rare": "Редкая"}

var session: Session
var _ready_card: PanelContainer
var _prepare_row: HBoxContainer
var _fight_card: PanelContainer
var _result_card: PanelContainer
var _cue: Meter
var _track: Meter
var _icon: Meter
var _result_title: Label
var _result_stats: Label
var _result_note: Label
var _result_button: Button
var _help: Label
var _fish_name: Label
var _bait: OptionButton
var _fatigue: ProgressBar
var _line: ProgressBar
var _line_label: Label
var _fish_label: Label
var _last_bait := ""
var _bait_counts := []
var _fade: Tween


func _ready() -> void:
	theme = Art.theme_resource()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_prepare()
	_build_fight()
	_build_result()
	_cue = Meter.new()
	_cue.name = "FishingHookPrompt"
	_cue.cue = true
	_cue.size = Vector2(70, 70)
	_cue.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_cue)
	session.phase_changed.connect(_phase_changed)
	session.result_ready.connect(_show_result)
	_phase_changed("")


func _bottom(panel: PanelContainer, width: float, height: float) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -width * 0.5
	panel.offset_right = width * 0.5
	panel.offset_top = -height - 24
	panel.offset_bottom = -24


func _card(parent: Node, light: bool, border := 1) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Art.surface(Art.PANEL if light else PLUM, Art.GOLD, 12, 12, border))
	parent.add_child(panel)
	return panel


func _column(parent: Node, separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _text(parent: Node, words: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _build_prepare() -> void:
	_ready_card = _card(self, false)
	_ready_card.name = "FishingPreparation"
	_bottom(_ready_card, 342.0, 94.0)
	var contents := _column(_ready_card, 7)
	var row := HBoxContainer.new()
	_prepare_row = row
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	contents.add_child(row)
	_text(row, "Наживка", 16, CREAM)
	_bait = OptionButton.new()
	_bait.name = "FishingBait"
	_bait.custom_minimum_size.x = 143
	_bait.fit_to_longest_item = false
	_bait.item_selected.connect(func(index: int) -> void: session.select_bait(str(_bait.get_item_metadata(index))))
	row.add_child(_bait)
	var cast := Button.new()
	cast.name = "FishingCast"
	cast.text = "Заброс"
	cast.theme_type_variation = &"JournalButton"
	cast.focus_mode = FOCUS_NONE
	cast.pressed.connect(session.confirm)
	row.add_child(cast)
	_help = _text(contents, "", 14, CREAM)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_fight() -> void:
	_fight_card = _card(self, false)
	_fight_card.name = "FishingFight"
	_bottom(_fight_card, 426.0, 123.0)
	var column := _column(_fight_card, 5)
	_fish_name = _text(column, "Вываживание", 15, CREAM)
	_track = Meter.new()
	_track.custom_minimum_size.y = 40
	_track.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(_track)
	var gauges := HBoxContainer.new()
	gauges.add_theme_constant_override("separation", 17)
	column.add_child(gauges)
	var tired := _column(gauges, 4)
	tired.size_flags_horizontal = SIZE_EXPAND_FILL
	_fish_label = _text(tired, "Усталость", 13, CREAM)
	_fatigue = _progress(tired, SEA)
	var line := _column(gauges, 4)
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	_line_label = _text(line, "Леска", 13, CREAM)
	_line = _progress(line, RED)


func _progress(parent: Node, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 7
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("background", Art.surface(Color("201824"), Color("87694d"), 4, 0))
	bar.add_theme_stylebox_override("fill", Art.surface(color, color, 3, 0, 0))
	parent.add_child(bar)
	return bar


func _build_result() -> void:
	_result_card = _card(self, true, 2)
	_result_card.name = "FishingCatchCard"
	_result_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_result_card.offset_left = -318
	_result_card.offset_right = -24
	_result_card.offset_top = -116
	_result_card.offset_bottom = 116
	var column := _column(_result_card, 6)
	_result_title = _text(column, "", 23, Art.INK)
	Art.heading(_result_title, 25, Art.INK)
	_icon = Meter.new()
	_icon.illustration = true
	_icon.custom_minimum_size.y = 58
	_icon.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(_icon)
	_result_stats = _text(column, "", 15, Art.MUTED)
	_result_note = _text(column, "", 14, Color("285e47"))
	_result_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_button = Button.new()
	_result_button.text = "Продолжить"
	_result_button.theme_type_variation = &"JournalButton"
	_result_button.focus_mode = FOCUS_NONE
	_result_button.pressed.connect(session.confirm)
	column.add_child(_result_button)


func _phase_changed(phase: String) -> void:
	visible = not phase.is_empty()
	_ready_card.visible = phase in ["ready", "missed", "broken"]
	_ready_card.mouse_filter = MOUSE_FILTER_PASS if phase == "ready" else MOUSE_FILTER_IGNORE
	_bait.visible = phase == "ready"
	_prepare_row.visible = phase == "ready"
	_fight_card.visible = phase == "fight"
	_result_card.visible = phase == "result"
	_cue.visible = phase == "bite"
	if phase == "ready": _last_bait = ""
	if phase in ["ready", "fight", "result"]:
		var panel := {"ready": _ready_card, "fight": _fight_card, "result": _result_card}[phase] as Control
		if _fade != null: _fade.kill()
		panel.modulate.a = 0.0
		_fade = create_tween()
		_fade.tween_property(panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE)


func _show_result(report: Dictionary) -> void:
	_result_title.text = report.nameRu
	_result_stats.text = "%s  ·  %.2f кг  ·  %.0f см" % [RARITY.get(report.rarity, "Обычная"), report.kg, report.m * 100.0]
	_result_note.text = "Новый вид" if report.get("new", false) else "Личный рекорд" if report.get("record", false) else "Улов в сумке"
	if not report.ok:
		_result_note.text = "В стопке нет места. Рыбу отпустили."
	_icon.fish_color = report.color
	_icon.breadth = float(report.shape.y)
	_icon.pattern = report.get("pattern", "plain")
	_icon.queue_redraw()
	_result_button.text = "Продолжить   %s" % _confirm_label()


func _confirm_label() -> String:
	return "A" if session.using_pad else Controls.key_name(Controls.CAST)


func _process(_dt: float) -> void:
	match session.phase:
		"ready":
			_update_baits()
			_help.text = session.status if not session.status.is_empty() else "%s · заброс   ·   ←/→ · наживка" % _confirm_label()
		"missed", "broken": _help.text = session.status
		"bite":
			var camera := get_viewport().get_camera_3d()
			if camera == null: return
			var screen := camera.unproject_position(session.touch + Vector3.UP * 0.45) - _cue.size * 0.5
			_cue.position = screen.clamp(Vector2(15, 15), size - _cue.size - Vector2(15, 15))
			_cue.time = clampf(1.0 - session.age / session.hook_seconds, 0.0, 1.0)
			_cue.key = _confirm_label()
			_cue.queue_redraw()
		"fight":
			var fight := session.fight
			_track.effort = fight.effort
			_track.target = fight.desired
			_track.half_width = session.tuning.control_half_width
			_track.fish_color = session.profile.color
			_track.queue_redraw()
			var names := str(session.profile.nameRu)
			if session.pull_screen < -0.15: names = "←   " + names
			if session.pull_screen > 0.15: names += "   →"
			_fish_name.text = names
			_fatigue.value = fight.fatigue
			_line.value = fight.integrity
			_fish_label.text = "Усталость  %d%%" % roundi(fight.fatigue * 100.0)
			_line_label.text = "Леска  %d%%" % roundi(fight.integrity * 100.0)


func _update_baits() -> void:
	var counts := []
	for id: String in Rules.BAITS:
		counts.append(int(session.progress.inventory.get(id, 0)))
	if _last_bait == session.bait and counts == _bait_counts: return
	_last_bait = session.bait
	_bait_counts = counts
	_bait.clear()
	for i in Rules.BAITS.size():
		if counts[i] < 1: continue
		var id: String = Rules.BAITS[i]
		var item := EmberItemCatalog.definition(id)
		_bait.add_item("%s × %d" % [item.nameRu, counts[i]])
		var option := _bait.item_count - 1
		_bait.set_item_metadata(option, id)
		if id == session.bait: _bait.select(option)
	_bait.disabled = _bait.item_count == 0
	if _bait.disabled: _bait.text = "Нет наживки"


class Meter extends Control:
	var cue := false
	var illustration := false
	var time := 0.0
	var key := "F"
	var effort := 0.0
	var target := 0.0
	var half_width := 0.26
	var fish_color := Color("b8d7b6")
	var breadth := 0.22
	var pattern := "plain"

	func _draw() -> void:
		if cue:
			_draw_cue()
		elif illustration:
			_draw_fish(size * 0.5, 85.0, fish_color, breadth, pattern)
		else:
			var width := size.x - 31.0
			var center := Vector2(size.x * 0.5, size.y * 0.52)
			var marker := center + Vector2(target * width * 0.5, 0)
			var zone := center + Vector2(effort * width * 0.5, 0)
			var on_target := absf(target - effort) <= half_width
			draw_rect(Rect2(center - Vector2(width * 0.5, 8), Vector2(width, 16)), Color("231b29"))
			draw_line(center - Vector2(0, 9), center + Vector2(0, 9), Color("817166"), 1.0)
			var control := Rect2(zone - Vector2(width * half_width * 0.5, 13), Vector2(width * half_width, 26))
			draw_rect(control, Color("6faea259") if on_target else Color("ad805d50"))
			draw_rect(control, SEA if on_target else Art.GOLD, false, 1.4)
			_draw_fish(marker, 25.0, fish_color.lerp(CREAM, 0.39), 0.23, "plain")

	func _draw_cue() -> void:
		var center := size * 0.5
		var radius := 25.0 + 1.7 * sin((1.0 - time) * TAU * 2.0)
		draw_circle(center, radius + 3.5, PLUM)
		draw_arc(center, radius, 0, TAU, 48, Art.GOLD, 1.4, true)
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * time, 56, CREAM, 3.0, true)
		var font := get_theme_default_font()
		var width := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 23).x
		draw_string(font, center + Vector2(-width * 0.5, 8), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, CREAM)

	func _draw_fish(center: Vector2, width: float, color: Color, body: float, marks: String) -> void:
		var half := width * 0.43
		var height := width * body
		var points := PackedVector2Array()
		for i in 25:
			var angle := TAU * float(i) / 24.0
			points.append(center + Vector2(cos(angle) * half, sin(angle) * height * (0.82 + cos(angle) * 0.18)))
		draw_colored_polygon(points, color)
		draw_polyline(points, color.darkened(0.35), 1.2, true)
		draw_colored_polygon(PackedVector2Array([center - Vector2(half * 0.77, 0),
			center - Vector2(width * 0.61, height * 0.81), center - Vector2(width * 0.55, 0),
			center + Vector2(-width * 0.61, height * 0.81)]), color.darkened(0.19))
		if width > 40.0:
			if marks == "bars":
				for at in [-0.20, -0.02, 0.16]:
					var stripe := center + Vector2(width * at, 0)
					draw_line(stripe - Vector2(2, height * 0.79), stripe + Vector2(2, height * 0.52), color.darkened(0.36), 3.0, true)
			elif marks == "spots":
				for dot in [Vector2(-0.2, -0.25), Vector2(0.03, -0.61), Vector2(0.1, 0.11), Vector2(-0.16, 0.48)]:
					draw_circle(center + dot * Vector2(width, height), 2.0, color.darkened(0.40))
		draw_circle(center + Vector2(width * 0.26, -height * 0.22), width * 0.033, Art.INK)
