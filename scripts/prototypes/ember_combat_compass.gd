extends Control
## Canvas-only presentation for the shared tactical HUD. The Lab owns all
## targeting, input phases, and mutations, including actions from this view.

signal unit_browsed(unit_id: String)
signal unit_activated(unit_id: String)
signal unit_departed(unit_id: String)
signal move_requested
signal unstage_requested
signal details_requested

enum Art { ORIGINAL, FAITHFUL, AIRY, POLISHED, REFINED }

const Story := preload("res://scripts/ember_storybook_ui.gd")

const GOLD := Color("dfbd83")
const CREAM := Color("fff0d6")
const BLUE := Color("a6e2eb")
const CORAL := Color("ffc5a6")
const INK := Color("231e31")
const PANEL := Color(0.13, 0.105, 0.18, 0.88)
const ICON_PATHS := {
	"skills": "M12 2Q13 10 21 12Q13 13 12 22Q11 13 3 12Q11 10 12 2ZM19 3V7M17 5H21M5 17V21M3 19H7",
	"attack": "M3 3L8 4L20 16L17 19L4 7ZM14 20L20 14M17 17L21 21M21 3L16 4L11 9M9 13L4 18M3 16L8 21M6 19L3 22",
	"items": "M8 3H16L14 8Q21 13 21 17Q21 21 12 21Q3 21 3 17Q3 13 10 8ZM9 8H15M9 15H15M12 12V18",
	"guard": "M12 3L20 6V12Q19 18 12 22Q5 18 4 12V6ZM12 7V17M8 11H16",
	"unit": "M12 3L21 12L12 21L3 12ZM12 8L16 12L12 16L8 12Z",
	"rose": "M12 0.8L14.2 9.8L23.2 12L14.2 14.2L12 23.2L9.8 14.2L0.8 12L9.8 9.8ZM5.4 5.4L8.7 9M18.5 5.4L15.3 9M18.5 18.5L15.3 15M5.4 18.5L8.7 15M12 10.1L13.9 12L12 13.9L10.1 12Z",
	"rose_art": "M12 0.5Q12.5 8 15 9L23.5 12Q16 12.5 15 15L12 23.5Q11.5 16 9 15L0.5 12Q8 11.5 9 9ZM12 3.4V20.6M3.3 12H20.7M4.6 4.6L9.2 9.2M19.4 4.6L14.8 9.2M19.4 19.4L14.8 14.8M4.6 19.4L9.2 14.8M12 9.1L14.9 12L12 14.9L9.1 12Z",
	"bow": "M5 3Q19 4 21 19L5 3ZM7 17L19 5M14 5H19V10M4 20L8 16M5 16L8 19",
	"sprig": "M3 22Q14 15 21 3M6 19Q3 14 5 10Q11 12 10 16M10 15Q17 16 21 11Q16 10 13 12M14 11Q10 7 12 3Q17 5 16 8M18 7Q23 6 22 1Q18 2 18 7",
}
const ETCHED_ICONS := {
	"attack": "M2 2L8 4L19 15L21 13L23 15L20 18L23 21L21 23L18 20L15 23L13 21L15 19L4 8ZM22 2L20 8L14 14L10 10L16 4ZM10 15L6 19L7 21L5 23L2 20L0 21L1 18L4 15L5 16L7 13Z",
	"skills": "M12 1L14.2 9.8L23 12L14.2 14.2L12 23L9.8 14.2L1 12L9.8 9.8ZM5 2L6 4L8 5L6 6L5 8L4 6L2 5L4 4ZM19 16L20 18L22 19L20 20L19 22L18 20L16 19L18 18Z",
	"items": "M6 3Q9 1 12 3Q15 1 18 3L15 8H9ZM9 10H15Q21 12 22 17Q23 22 12 22Q1 22 2 17Q3 12 9 10ZM10 14V16H8V18H10V20H12V18H14V16H12V14Z",
	"guard": "M12 2L21 5V12Q21 19 12 23Q3 19 3 12V5ZM12 5L6 7V12Q6 17 12 20ZM14 6V19Q18 17 18 12V7Z",
	"hp": "M12 21C9 18 2 14 2 8C2 3 9 2 12 7C15 2 22 3 22 8C22 14 15 18 12 21Z",
	"mp": "M12 2C10 6 5 11 5 15C5 19 8 22 12 22C16 22 19 19 19 15C19 11 14 6 12 2Z",
}
const ART_PORTRAITS := {
	"protagonist": {"bust": "kai-storybook.png", "face": "kai-storybook-face.tres"},
	"mira": {"bust": "mira-storybook.png", "face": "mira-storybook-face.tres"},
}
const PORTRAIT_DIR := "res://assets/ui/compass/"
const PORTRAITS := {
	"protagonist": "kai", "mira": "mira",
	"lake_armored_beetle": "beetle", "shore_boar": "boar",
}

var art: Art = Art.ORIGINAL
var _frame_wash: TextureRect
var _ornament: TextureRect
var _other_sprig: TextureRect
var _heading_art: Wash
var _goal_art: Wash
var _goal_title: Label
var _queue_rail: Wash
var _legend: HBoxContainer
var _art_footer: HBoxContainer
var _legend_key := ""
var _inspector_motion: Tween
var _party_tweens := {}
var _active_party_id := ""
var _heading: Label
var _turn: Label
var _goal: Label
var _queue: HBoxContainer
var _queue_note: Label
var _party: HBoxContainer
var _inspector: PanelContainer
var _inspection: VBoxContainer
var _inspect_icon: TextureRect
var _inspect_title: Label
var _inspect_text: Label
var _inspect_hp: ProgressBar
var _inspect_health: Label
var _context: PanelContainer
var _command_top := INF
var _command_title: Label
var _command_icon: TextureRect
var _details: Button
var _plan: Label
var _detail: Label
var _reaction_panel: PanelContainer
var _reaction: Label
var _move: Button
var _mov_meter: HBoxContainer
var _mov_signature := Vector3i(-1, -1, -1)
var _unstage: Button
var _prompt: Label
var _toast: Label
var _toast_tween: Tween
var _queue_keys: Array[String] = []
var _party_buttons := {}
var _portraits := {}
var _icons := {}
var _serif: SystemFont
var _compact_theme: Theme


func _ready() -> void:
	name = "CombatCompass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_serif = SystemFont.new()
	_serif.font_names = PackedStringArray(["Georgia", "DejaVu Serif", "Liberation Serif"])
	_compact_theme = Theme.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_compact_theme.set_stylebox(state, "Button", button_style(state))
	_compact_theme.set_font_size("font_size", "Button", 15)
	for property in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_compact_theme.set_color(property, "Button", CREAM)
	_compact_theme.set_color("font_disabled_color", "Button", Color("c2b6b1"))
	theme = _compact_theme
	_frame_wash = _image(self, Vector2.ZERO)
	_frame_wash.name = "CompassFrameWash"
	_frame_wash.stretch_mode = TextureRect.STRETCH_SCALE
	var shadow := Gradient.new()
	shadow.offsets = PackedFloat32Array([0.0, 0.53, 0.84, 1.0])
	shadow.colors = PackedColorArray([Color("29224000"), Color("29224000"), Color("29224021"), Color("24193245")])
	var vignette := GradientTexture2D.new()
	vignette.gradient = shadow
	vignette.fill = GradientTexture2D.FILL_RADIAL
	vignette.fill_from = Vector2(0.5, 0.48)
	vignette.fill_to = Vector2(0.5, 1.06)
	vignette.width = 256
	vignette.height = 144
	_frame_wash.texture = vignette
	_heading_art = _art_wash(self, false)
	_goal_art = _art_wash(self, false)
	_ornament = _image(self, Vector2(32, 32))
	_ornament.position = Vector2(20, 17)
	_ornament.texture = icon("sprig")
	_ornament.modulate.a = 0.85
	_heading = _label(self, 24, CREAM, true)
	_turn = _label(self, 15, BLUE)
	_goal_title = _label(self, 14, GOLD, true)
	_goal_title.text = "✧  Условия боя"
	_goal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goal = _label(self, 13, GOLD)
	_queue_rail = _art_wash(self, false)
	_queue = HBoxContainer.new()
	_queue.name = "CompassTimeline"
	_queue.add_theme_constant_override("separation", 6)
	add_child(_queue)
	_queue_note = _label(self, 12, GOLD)
	_queue_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_party = HBoxContainer.new()
	_party.name = "CompassParty"
	_party.add_theme_constant_override("separation", 8)
	add_child(_party)
	_inspector = PanelContainer.new()
	_inspector.name = "CompassInspector"
	_inspector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector.add_theme_stylebox_override("panel", panel_style())
	add_child(_inspector)
	_inspection = VBoxContainer.new()
	_inspection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector.add_child(_inspection)
	var identity := HBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.add_theme_constant_override("separation", 9)
	_inspection.add_child(identity)
	_inspect_icon = _image(identity, Vector2(36, 36))
	_inspect_title = _label(identity, 18, CREAM, true)
	_inspect_title.custom_minimum_size.x = 168
	_inspect_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspect_health = _label(_inspection, 13, CREAM)
	_inspect_hp = _bar(_inspection, Color("d48177"), 7)
	_inspect_text = _label(_inspection, 14, CREAM)
	_inspect_text.custom_minimum_size.x = 244
	_inspect_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.hide()
	_context = PanelContainer.new()
	_context.name = "CompassActionContext"
	_context.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context.add_theme_stylebox_override("panel", panel_style())
	add_child(_context)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context.add_child(copy)
	var command := HBoxContainer.new()
	command.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(command)
	_command_icon = _image(command, Vector2(23, 23))
	_command_title = _label(command, 18, CREAM, true)
	_command_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details = Button.new()
	_details.name = "CompassDetails"
	_details.focus_mode = Control.FOCUS_NONE
	_details.text = "Детали"
	_details.add_theme_font_size_override("font_size", 12)
	_details.pressed.connect(details_requested.emit)
	command.add_child(_details)
	_plan = _label(copy, 14, BLUE)
	_detail = _label(copy, 14, CREAM)
	for label in [_plan, _detail]:
		label.custom_minimum_size.x = 283
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reaction_panel = PanelContainer.new()
	_reaction_panel.name = "CompassReaction"
	_reaction_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reaction_panel.add_theme_stylebox_override("panel", panel_style(Color("655376b0"), Color("d7b4e970"), 5))
	copy.add_child(_reaction_panel)
	_reaction = _label(_reaction_panel, 13, Color("f5dffd"))
	_reaction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reaction.custom_minimum_size.x = 244
	_reaction_panel.hide()
	_context.hide()
	_move = _utility("CompassMove", move_requested.emit)
	_move.focus_mode = Control.FOCUS_NONE
	_unstage = _utility("CompassUnstage", unstage_requested.emit)
	_prompt = _label(self, 13, CREAM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_art_footer = HBoxContainer.new()
	_art_footer.name = "CompassFooter"
	_art_footer.alignment = BoxContainer.ALIGNMENT_END
	_art_footer.add_theme_constant_override("separation", 6)
	add_child(_art_footer)
	_legend = HBoxContainer.new()
	_legend.name = "CompassLegend"
	_legend.alignment = BoxContainer.ALIGNMENT_END
	_legend.add_theme_constant_override("separation", 6)
	_art_footer.add_child(_legend)
	var movement := PanelContainer.new()
	movement.name = "CompassMovement"
	movement.add_theme_stylebox_override("panel", _legend_plate("normal"))
	_art_footer.add_child(movement)
	_mov_meter = HBoxContainer.new()
	_mov_meter.add_theme_constant_override("separation", 3)
	movement.add_child(_mov_meter)
	_other_sprig = _image(self, Vector2(85, 61))
	_other_sprig.flip_h = true
	_toast = _label(self, 16, GOLD, true)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.hide()
	resized.connect(fit)
	_style_art()


func set_art(profile: Art) -> void:
	if art == profile:
		return
	art = profile
	_queue_keys.clear()
	_legend_key = ""
	_clear(_party)
	_party_buttons.clear()
	_party_tweens.clear()
	_active_party_id = ""
	_style_art()
	fit()


func _style_art() -> void:
	var painted := art != Art.ORIGINAL
	var polished := art >= Art.POLISHED
	var refined := art == Art.REFINED
	_frame_wash.visible = refined
	var footer_parent: Control = _art_footer if painted else self
	for button in [_move, _unstage]:
		if button.get_parent() != footer_parent:
			button.reparent(footer_parent, false)
		button.custom_minimum_size = Vector2(0, 27) if painted else Vector2(126, 28)
		button.theme = _compact_theme
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			if polished:
				button.add_theme_stylebox_override(state, _legend_plate(state))
			else:
				button.remove_theme_stylebox_override(state)
	_art_footer.visible = painted
	for decoration in [_heading_art, _goal_art, _queue_rail, _other_sprig, _goal_title, _legend, _inspect_hp, _inspect_health]:
		decoration.visible = painted
	for wash in [_heading_art, _goal_art, _queue_rail]:
		wash.opacity = 0.78 if art == Art.FAITHFUL else 0.46
		wash.polished = polished
		wash.refined = refined
		wash.rail = wash == _queue_rail
		wash.queue_redraw()
	for label in [_heading, _turn, _goal, _goal_title, _queue_note, _inspect_title, _inspect_text, _command_title]:
		label.add_theme_constant_override("shadow_outline_size", 0 if polished else 1)
	_ornament.texture = _sprig() if painted else icon("sprig")
	_other_sprig.texture = _sprig() if painted else null
	_other_sprig.modulate.a = 0.18 if refined else 0.60 if art == Art.FAITHFUL else 0.30
	_heading.add_theme_font_size_override("font_size", 25 if art == Art.FAITHFUL else 23 if painted else 24)
	for panel in [_inspector, _context]:
		var alpha := 0.82 if polished else 0.84 if art == Art.FAITHFUL else 0.68 if painted else PANEL.a
		var plate := panel_style(Color(PANEL, alpha), Color(GOLD, 0.59))
		if polished:
			plate.set_corner_radius_all(13)
			plate.shadow_size = 5
			plate.shadow_color = Color(0.12, 0.08, 0.18, 0.22)
		if refined:
			plate.bg_color = Color("29263ad9") if panel == _context else Color("26273ac9")
			plate.border_color = Color(GOLD, 0.37)
			plate.border_width_top = 2 if panel == _context else 1
			plate.shadow_size = 8
		panel.add_theme_stylebox_override("panel", plate)
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if painted else HORIZONTAL_ALIGNMENT_LEFT
	_queue.add_theme_constant_override("separation", 4 if painted else 6)


func _sprig() -> Texture2D:
	var path := PORTRAIT_DIR + "gold-leaf-sprig.png"
	if not _portraits.has(path):
		_portraits[path] = load(path) if ResourceLoader.exists(path) else icon("sprig")
	return _portraits[path]


var drawer_detail_top := -1.0


func fit() -> void:
	if _heading == null:
		return
	var screen := get_viewport_rect().size
	var polished := art >= Art.POLISHED
	var refined := art == Art.REFINED
	_frame_wash.size = screen
	_heading.position = Vector2(57, 16)
	_heading.size.x = minf(345, screen.x * 0.26)
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_turn.position = Vector2(58, 48)
	_goal.position = Vector2(58, 70)
	_queue.position = Vector2(roundf((screen.x - _queue.get_combined_minimum_size().x) * 0.5), 14)
	_queue_note.position = Vector2((screen.x - 286) * 0.5, 76)
	_queue_note.size.x = 286
	_party.position = Vector2(25, screen.y - 101)
	_inspector.position = Vector2(25, 117)
	_context.position = Vector2(screen.x - 330, screen.y - _context.get_combined_minimum_size().y - 93)
	_context.size = Vector2(304, _context.get_combined_minimum_size().y)
	if art == Art.ORIGINAL:
		_move.position = Vector2(screen.x - 152, screen.y - 74)
		_unstage.position = _move.position - Vector2(156, 0)
	_prompt.position = Vector2(screen.x - 445, screen.y - 33)
	_prompt.size.x = 419
	_toast.position = Vector2((screen.x - 490) * 0.5, 110)
	_toast.size.x = 490
	if art == Art.ORIGINAL:
		if drawer_detail_top >= 0.0:
			_context.position.y = drawer_detail_top
		_ornament.position = Vector2(20, 17)
		_ornament.size = Vector2(32, 32)
		return
	var title_width := minf(341, _queue.position.x - 39.0)
	if polished:
		var queue_gap := 12.0
		title_width = clampf(_queue.position.x - 61.0 - queue_gap, 0.0, 340.0) + 35.0
	_heading.position = Vector2(61, 19)
	_heading.add_theme_font_size_override("font_size", 22 if screen.x < 1400.0 else 25 if art == Art.FAITHFUL else 23)
	_heading.size.x = maxf(0.0 if polished else 120.0, title_width - 35.0)
	_turn.position = Vector2(62, 53)
	_turn.size.x = _heading.size.x
	_turn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ornament.position = Vector2(8, 15)
	_ornament.size = Vector2(75, 58)
	_heading_art.position = Vector2(29, 12)
	_heading_art.size = Vector2(title_width + 20, 67)
	_goal_art.position = Vector2(screen.x - 281, 12)
	_goal_art.size = Vector2(257, 65)
	_goal_title.position = Vector2(screen.x - 260, 20)
	_goal_title.size.x = 221
	_goal.position = Vector2(screen.x - 260, 47)
	_goal.size.x = 221
	_goal.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_queue_rail.position = Vector2(_queue.position.x - 28, 34 if refined else 37 if polished else 29)
	_queue_rail.size = Vector2(_queue.get_combined_minimum_size().x + 56, 27)
	_queue_note.position.y = 79
	_inspector.position = Vector2(26, 104)
	_party.position = Vector2(24, screen.y - (124 if refined else 119 if polished else 111))
	var context_height := _context.get_combined_minimum_size().y
	_context.position = Vector2(screen.x - 340, drawer_detail_top if drawer_detail_top >= 0.0
		else minf(screen.y - context_height - 82, _command_top - context_height - 12))
	_art_footer.reset_size()
	_art_footer.position = Vector2(screen.x - _art_footer.get_combined_minimum_size().x - 26, screen.y - 36)
	_other_sprig.position = Vector2(screen.x - 98, screen.y - 146)


func present_turn(title: String, active: String, warning: String, field_rule := "") -> void:
	_heading.text = title
	_turn.text = "Ход · " + active if warning.is_empty() else warning
	_turn.add_theme_color_override("font_color", BLUE if warning.is_empty() else CORAL)
	_goal.text = "Условие · победить противников" if art == Art.ORIGINAL else "Победить всех противников"
	_goal.tooltip_text = field_rule
	_goal.mouse_filter = Control.MOUSE_FILTER_PASS if art != Art.ORIGINAL and not field_rule.is_empty() else Control.MOUSE_FILTER_IGNORE


func present_context(title: String, icon: Texture2D, plan: String, detail: String, invalid: bool, hints: Dictionary) -> void:
	_command_top = float(hints.get("commandTop", INF))
	var was_closed := not _context.visible
	_context.visible = not (title.is_empty() and plan.is_empty() and detail.is_empty())
	_command_title.text = title
	_command_icon.texture = icon
	_command_icon.visible = icon != null
	_details.visible = icon != null
	_plan.visible = not plan.is_empty()
	_plan.text = plan
	_detail.visible = not detail.is_empty()
	_detail.text = detail
	_detail.add_theme_color_override("font_color", CORAL if invalid else CREAM)
	_reaction.text = str(hints.get("reaction", ""))
	_reaction_panel.visible = art == Art.REFINED and not _reaction.text.is_empty()
	_move.text = str(hints.get("move", ""))
	_update_move_meter(hints.get("points", Vector3i.ZERO), bool(hints.get("showMoveBudget", false)))
	_move.visible = bool(hints.get("canMove", false))
	_unstage.visible = bool(hints.get("canUnstage", false))
	_unstage.text = str(hints.get("unstage", "Снять план"))
	_prompt.visible = art == Art.ORIGINAL
	_prompt.text = str(hints.get("prompt", ""))
	_update_legend(hints.get("legend", []))
	if was_closed and _context.visible and art != Art.ORIGINAL:
		_appear(_context)
	fit()


func _update_move_meter(points: Vector3i, shown: bool) -> void:
	var panel := _mov_meter.get_parent() as PanelContainer
	panel.visible = art != Art.ORIGINAL and shown and points.x > 0
	if not panel.visible or _mov_signature == points:
		return
	_mov_signature = points
	_clear(_mov_meter)
	var total := points.x
	var blocked := clampi(points.z, 0, total)
	var planned := clampi(points.y, 0, total - blocked)
	var remaining := total - planned - blocked
	panel.tooltip_text = "MOV %d · план %d · доступно %d" % [total, planned, remaining]
	var caption := _label(_mov_meter, 12, CREAM)
	caption.text = "MOV"
	var unit := 1 if total <= 12 else ceili(float(total) / 12.0)
	for start in range(0, total, unit):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(9, 9)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := Color("45445b") if start >= total - blocked else (Color("e1ac67") if start >= remaining else Color("83cbc0"))
		var border := Color("817a91") if start >= total - blocked else fill.lightened(0.39)
		pip.add_theme_stylebox_override("panel", Story.surface(fill, border, 5))
		_mov_meter.add_child(pip)
	if unit > 1:
		_label(_mov_meter, 12, CREAM).text = "%d/%d" % [remaining, total]


func _update_legend(entries: Array) -> void:
	_legend.visible = art != Art.ORIGINAL and not entries.is_empty()
	if not _legend.visible:
		return
	var key := str(entries)
	if key == _legend_key:
		return
	_legend_key = key
	_clear(_legend)
	for entry: Array in entries:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var emphasis := str(entry[2]) if entry.size() > 2 else "normal"
		chip.set_meta("emphasis", emphasis)
		var plate := _legend_plate("normal") if art >= Art.POLISHED else panel_style(Color(0.13, 0.10, 0.17, 0.81), Color(GOLD, 0.52), 4)
		if art == Art.REFINED:
			plate.bg_color = Color("24404ed6") if emphasis == "active" else Color("262439a3")
			plate.border_color = Color(BLUE, 0.57) if emphasis == "active" else Color(GOLD, 0.31)
		chip.add_theme_stylebox_override("panel", plate)
		_legend.add_child(chip)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(row)
		if art >= Art.POLISHED:
			var cap := PanelContainer.new()
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var cap_style := panel_style(Color("f4e3c9"), Color("d9b786"), 4)
			if art == Art.REFINED:
				cap_style.bg_color = Color("dbf4ee") if emphasis == "active" else Color("b9aaba")
				cap_style.border_color = Color("85c9c4") if emphasis == "active" else Color("8c7b90")
			cap_style.content_margin_top = 0
			cap_style.content_margin_bottom = 0
			cap.add_theme_stylebox_override("panel", cap_style)
			row.add_child(cap)
			var glyph := _label(cap, 12, INK)
			glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			glyph.text = str(entry[0])
		else:
			_label(row, 12, BLUE).text = str(entry[0])
		var copy_tint := Color("cebfc4") if art == Art.REFINED and emphasis == "blocked" else CREAM
		_label(row, 12, copy_tint).text = str(entry[1])
	_appear(_legend)


func _legend_plate(state: String) -> StyleBoxFlat:
	var style := button_style(state)
	style.set_corner_radius_all(13)
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	style.content_margin_left = 7
	style.content_margin_right = 7
	return style


func select_party(id: String) -> void:
	for ally in _party_buttons:
		_party_buttons[ally].set_pressed_no_signal(ally == id)


func title_font() -> Font:
	return _serif


func inspect(unit: Dictionary, detail: String) -> void:
	if unit.is_empty():
		if not _inspector.visible or (_inspector_motion != null and _inspector_motion.is_running()):
			return
		if art == Art.ORIGINAL:
			_inspector.hide()
		else:
			_inspector_motion = create_tween().bind_node(_inspector)
			_inspector_motion.tween_property(_inspector, "modulate:a", 0.0, 0.13)
			_inspector_motion.tween_callback(_inspector.hide)
		return
	if _inspector_motion != null:
		_inspector_motion.kill()
	var entering := not _inspector.visible or _inspector.modulate.a < 0.95
	_inspector.show()
	_inspect_icon.texture = portrait(unit)
	_inspect_title.text = "%s  ·  ур. %d" % [unit.get("displayName", unit.get("name", "")), unit.get("level", 1)]
	_inspect_health.visible = art != Art.ORIGINAL
	_inspect_hp.visible = art != Art.ORIGINAL
	_inspect_icon.custom_minimum_size = Vector2(54, 51) if art != Art.ORIGINAL else Vector2(36, 36)
	if art != Art.ORIGINAL:
		_inspect_health.text = detail.get_slice("\n", 0)
		_inspect_hp.max_value = maxi(1, int(unit.get("maxHp", 0)))
		_inspect_hp.value = int(unit.get("hp", 0))
		var split := detail.find("\n")
		_inspect_text.text = detail.substr(split + 1) if split >= 0 else ""
	else:
		_inspect_text.text = detail
	_inspect_text.visible = not _inspect_text.text.is_empty()
	_inspector.reset_size()
	if entering:
		_inspector_motion = create_tween().bind_node(_inspector)
		_inspector.modulate.a = maxf(0.43, _inspector.modulate.a)
		_inspector_motion.tween_property(_inspector, "modulate:a", 1.0, 0.13)
	else:
		_inspector.modulate.a = 1.0


func present_party(units: Array[Dictionary], active: String, available: Array, target: String) -> void:
	var ids: Array = []
	for unit in units:
		ids.append(str(unit.id))
	if ids != _party_buttons.keys():
		_clear(_party)
		_party_buttons.clear()
		_party_tweens.clear()
		for unit in units:
			_build_party_card(unit)
	for unit in units:
		var id := str(unit.id)
		var card: Button = _party_buttons[id]
		var awake: bool = int(unit.get("hp", 0)) > 0
		var eligible := id in available
		card.get_node("ActiveTurn").visible = id == active
		card.set_pressed_no_signal(id == target)
		var edge := BLUE if id == active or eligible else Color(GOLD, 0.48)
		if art == Art.REFINED and id != active:
			edge = Color("f6ce84") if id == target else Color("8fcbc3") if eligible else Color(GOLD, 0.52)
		if card.get_meta("edge", Color.TRANSPARENT) != edge:
			card.set_meta("edge", edge)
			card.add_theme_stylebox_override("normal", panel_style(Color(0.16, 0.13, 0.20, 0.74), edge))
		var wash := card.get_node_or_null("CardWash") as Wash
		if wash != null:
			for state in ["normal", "hover", "pressed", "disabled"]:
				card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			wash.accent = edge
			wash.active = id == active or id == target
			wash.queue_redraw()
			if id == active and id != _active_party_id:
				_appear(wash)
		var face: CanvasItem = card.get_node_or_null("Emblem")
		if face == null:
			face = card.get_node("Portrait")
		face.modulate = Color.WHITE if awake else Color(0.61, 0.61, 0.68)
		var identity: Label = card.get_node("Identity")
		var level := card.get_node_or_null("Level") as Label
		if level != null:
			identity.text = str(unit.name)
			level.text = "ур. %d" % int(unit.get("level", 1))
		else:
			identity.text = "%s  ·  ур. %d" % [unit.name, unit.get("level", 1)]
		_set_resource(card, "HP", int(unit.get("hp", 0)), int(unit.get("maxHp", 0)))
		_set_resource(card, "MP", int(unit.get("mp", 0)), int(unit.get("maxMp", 0)))
		var statuses: PackedStringArray = unit.get("statusGlyphs", PackedStringArray())
		if not awake:
			statuses = PackedStringArray(["◇  Без сознания"])
		_present_card_statuses(card.get_node("Statuses"), statuses)
		card.tooltip_text = str(unit.get("statusDetail", ""))
		if card.tooltip_text.is_empty():
			card.tooltip_text = "Статусов нет" if awake else "Без сознания"
		if eligible:
			card.tooltip_text = "Выбрать: " + str(unit.name) + ("\n" + card.tooltip_text if not card.tooltip_text.is_empty() else "")
	_active_party_id = active
	fit()


func _build_party_card(unit: Dictionary) -> void:
	var id := str(unit.id)
	var painted := art != Art.ORIGINAL
	var polished := art >= Art.POLISHED
	var refined := art == Art.REFINED
	var card := Button.new()
	card.name = "CompassAlly_" + id
	card.custom_minimum_size = Vector2(202, 84) if refined else Vector2(211, 85) if polished else Vector2(188, 81) if art == Art.FAITHFUL else Vector2(174, 76) if painted else Vector2(157, 77)
	card.toggle_mode = true
	_party.add_child(card)
	_party_buttons[id] = card
	var column := 90.0 if refined else 96.0 if polished else 83.0 if art == Art.FAITHFUL else 75.0 if painted else 55.0
	var text_width := card.custom_minimum_size.x - column - 7
	if painted:
		var wash := _art_wash(card, true)
		wash.name = "CardWash"
		wash.polished = polished
		wash.refined = refined
		if refined:
			wash.skin = painted_texture("party-plaque.tres")
		wash.opacity = 0.92 if polished else 0.87 if art == Art.FAITHFUL else 0.72
		wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait_size := Vector2(94, 108) if refined else Vector2(113, 127) if polished else Vector2(94, 103) if art == Art.FAITHFUL else Vector2(83, 91) if painted else Vector2(46, 49)
	var face := _image(card, portrait_size)
	face.name = "Portrait"
	face.position = Vector2(-5 if refined else -10 if polished else -4, card.custom_minimum_size.y - portrait_size.y + 1) if painted else Vector2(5, 12)
	face.texture = _portrait_bust(unit) if refined else portrait(unit, painted)
	if not PORTRAITS.has(str(unit.get("templateId", id))):
		face.modulate.a = 0.0
		if polished:
			var emblem := _image(card, Vector2(67, 67))
			emblem.position = Vector2(10, 2)
			emblem.texture = icon("unit")
			emblem.modulate = Color(0.68, 0.46, 0.32, 0.61)
		var monogram := _label(card, 31 if painted else 22, INK if painted else GOLD, true)
		monogram.name = "Emblem"
		monogram.text = str(unit.name).left(1)
		monogram.position = Vector2(6, 21)
		monogram.size.x = column - 10
		monogram.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var identity := _label(card, 16 if painted else 15, INK if painted else CREAM, true)
	identity.name = "Identity"
	identity.position = Vector2(column, 6 if refined else 3)
	identity.size.x = text_width - 35 if painted else text_width
	if painted:
		var level := _label(card, 11, Color("61434b"))
		level.name = "Level"
		level.position = Vector2(column + text_width - 37, 9 if refined else 6)
		level.size.x = 37
		level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var active := _label(card, 13 if painted else 11, Color("285567") if painted else BLUE)
	active.name = "ActiveTurn"
	active.text = "✦"
	active.position = Vector2(6, 12 if refined else 4)
	_resource_bar(card, "HP", 22, Color("3c8760") if polished else Color("417d68") if painted else Color("a8d1a5"), column, text_width)
	_resource_bar(card, "MP", 43, Color("367eab") if painted else Color("8fd0ed"), column, text_width)
	var statuses: Control
	if polished:
		statuses = HBoxContainer.new()
		statuses.add_theme_constant_override("separation", 3)
		statuses.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(statuses)
	else:
		var status_label := _label(card, 11, Color("722f48") if painted else CORAL)
		status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		statuses = status_label
	statuses.name = "Statuses"
	statuses.position = Vector2(column, 61)
	statuses.size.x = text_width
	_connect_unit(card, id)


func _present_card_statuses(row: Control, glyphs: PackedStringArray) -> void:
	if row is Label:
		row.text = "  ".join(glyphs)
		return
	if row.get_meta("glyphs", PackedStringArray()) == glyphs:
		return
	row.set_meta("glyphs", glyphs)
	_clear(row)
	row.reset_size()
	var shown := glyphs
	if glyphs.size() > 3:
		shown = glyphs.slice(0, 2)
		shown.append("…%d" % (glyphs.size() - 2))
	for glyph in shown:
		_add_status_chip(row, glyph)


func _add_status_chip(row: Control, glyph: String) -> void:
	var color := Color("255543") if glyph.begins_with("+") else Color("793e53")
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := panel_style(Color(color, 0.12), Color(color, 0.32), 0)
	box.set_corner_radius_all(6)
	box.content_margin_left = 4
	box.content_margin_right = 4
	chip.add_theme_stylebox_override("panel", box)
	row.add_child(chip)
	_label(chip, 10, color).text = glyph


func _bar(parent: Control, color: Color, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y = height
	bar.add_theme_stylebox_override("background", panel_style(Color(0.20, 0.15, 0.24, 0.56), Color.TRANSPARENT, 0))
	bar.add_theme_stylebox_override("fill", panel_style(color, color.lightened(0.32), 0))
	if art >= Art.POLISHED:
		var fill := panel_style(color, color.lightened(0.48), 0)
		fill.set_border_width_all(0)
		fill.border_width_top = 1
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar


func _resource_bar(card: Button, key: String, top: int, color: Color, left: float, width: float) -> void:
	var count := _label(card, 11, INK if art != Art.ORIGINAL else CREAM)
	count.name = key + "Value"
	count.position = Vector2(left, top - 1)
	if art >= Art.POLISHED:
		var symbol := _image(card, Vector2(11, 11))
		symbol.position = count.position + Vector2(0, 3)
		symbol.texture = icon(key.to_lower() + "_etched")
		symbol.modulate = Color("c3675e") if key == "HP" else Color("5397bc")
		var resource_name := _label(card, 11, color.darkened(0.14))
		resource_name.position = count.position + Vector2(15, 0)
		resource_name.text = key
		count.size.x = width
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var bar := _bar(card, color, 5 if art == Art.REFINED else 7 if art == Art.POLISHED else 3 if art == Art.ORIGINAL else 5)
	bar.name = key
	bar.position = Vector2(left, top + 14)
	bar.size = Vector2(width, bar.custom_minimum_size.y)


func _set_resource(card: Button, key: String, current: int, maximum: int) -> void:
	card.get_node(key + "Value").text = "%d / %d" % [current, maximum] if art >= Art.POLISHED else "%s  %d / %d" % [key, current, maximum]
	var bar: ProgressBar = card.get_node(key)
	if int(bar.max_value) != maxi(maximum, 1):
		bar.max_value = maxi(maximum, 1)
	if bar.get_meta("last", -1) == current:
		return
	var editor_key := "%s %s" % [card.name, key]
	var tween: Tween = _party_tweens.get(editor_key)
	if tween != null:
		tween.kill()
	if not bar.has_meta("last") or art == Art.ORIGINAL:
		bar.value = current
	else:
		tween = create_tween().bind_node(bar)
		tween.tween_property(bar, "value", float(current), 0.18).set_trans(Tween.TRANS_SINE)
		_party_tweens[editor_key] = tween
	bar.set_meta("last", current)


func present_queue(entries: Array[Dictionary], forecast: bool) -> void:
	_queue_note.text = "После подтверждения · прогноз очереди" if forecast else ""
	var keys: Array[String] = []
	for entry in entries:
		keys.append("%s:%s:%s:%s" % [entry.id, entry.get("prepared", ""), entry.get("at", ""), entry.get("name", "")])
	if keys == _queue_keys:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var focus_index := focus.get_index() if focus != null and focus.get_parent() == _queue else -1
	_queue_keys = keys
	_clear(_queue)
	for index in entries.size():
		var entry := entries[index]
		var button := Petal.new()
		button.name = "CompassTurn_%d" % index
		button.diamond = true
		button.art = art
		button.marker = index == 0
		button.tint = CORAL if entry.get("team") == "enemy" else BLUE
		var queue_width := 56.0 if get_viewport_rect().size.x < 1300.0 else 63.0
		button.custom_minimum_size = Vector2(queue_width - 5, 52) if art == Art.REFINED else Vector2(queue_width, 62) if art == Art.POLISHED else Vector2(66, 64) if art == Art.FAITHFUL else Vector2(59, 57) if art == Art.AIRY else Vector2(62, 58)
		button.tooltip_text = str(entry.name)
		if not str(entry.get("prepared", "")).is_empty():
			button.tooltip_text += "\n" + str(entry.prepared)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		_queue.add_child(button)
		var side := 33.0 if art == Art.REFINED else 39.0 if art in [Art.FAITHFUL, Art.POLISHED] else 35.0 if art == Art.AIRY else 29.0
		var template_id := str(entry.get("templateId", entry.id))
		if art >= Art.POLISHED and entry.get("team") == "hero" and not PORTRAITS.has(template_id):
			var monogram := _label(button, 22, CREAM, true)
			monogram.position.y = 14
			monogram.size.x = button.custom_minimum_size.x
			monogram.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			monogram.text = str(entry.name).left(1)
		else:
			var face := _image(button, Vector2.ONE * side)
			face.position = Vector2((button.custom_minimum_size.x - side) * 0.5, 8 if art != Art.ORIGINAL else 11)
			face.texture = portrait(entry)
		var score := _label(button, 10, CREAM)
		score.position = Vector2((button.custom_minimum_size.x - 22) * 0.5, button.custom_minimum_size.y - 17)
		score.size.x = 22
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var ordinal := int(entry.get("ordinal", 0))
		score.text = "%s%s" % ["!" if not str(entry.get("prepared", "")).is_empty() else "",
			"№%d" % ordinal if ordinal > 0 else "" if art >= Art.POLISHED else str(index + 1)]
		_connect_unit(button, str(entry.id))
	if focus_index >= 0 and focus_index < _queue.get_child_count():
		_queue.get_child(focus_index).grab_focus()
	fit()
	_appear(_queue)


func _connect_unit(button: Button, id: String) -> void:
	button.mouse_entered.connect(unit_browsed.emit.bind(id))
	button.mouse_exited.connect(unit_departed.emit.bind(id))
	button.focus_entered.connect(unit_browsed.emit.bind(id))
	button.focus_exited.connect(unit_departed.emit.bind(id))
	button.pressed.connect(unit_activated.emit.bind(id))


func notify(copy: String) -> void:
	if copy.is_empty():
		return
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.text = copy
	_toast.show()
	_toast.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.13)
	_toast_tween.tween_interval(1.7)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.22)
	_toast_tween.tween_callback(_toast.hide)


func portrait(unit: Dictionary, bust := false) -> Texture2D:
	var id := str(unit.get("templateId", unit.get("id", "")))
	var name: String = PORTRAITS.get(id, "")
	if name.is_empty():
		return icon("bow" if id == "lake_marksman" else "unit")
	var stock := name + ".png"
	var variants: Dictionary = ART_PORTRAITS.get(id, {})
	var file: String = variants.get("bust" if bust else "face", stock)
	if not _portraits.has(file):
		var path := PORTRAIT_DIR + file
		if not ResourceLoader.exists(path):
			path = PORTRAIT_DIR + stock
		_portraits[file] = load(path) if ResourceLoader.exists(path) else icon("unit")
	return _portraits[file]


func _portrait_bust(unit: Dictionary) -> Texture2D:
	var id := str(unit.get("templateId", unit.get("id", "")))
	if not ART_PORTRAITS.has(id):
		return portrait(unit, true)
	var key := id + "-combat-bust"
	if not _portraits.has(key):
		var image := portrait(unit, true)
		var fraction := Rect2(0.135, 0.060, 0.74, 0.91) if id == "protagonist" else Rect2(0.148, 0.01, 0.71, 0.985)
		var atlas := AtlasTexture.new()
		atlas.atlas = image
		atlas.region = Rect2(fraction.position * image.get_size(), fraction.size * image.get_size())
		atlas.filter_clip = true
		_portraits[key] = atlas
	return _portraits[key]


func icon(key: String) -> Texture2D:
	if not _icons.has(key):
		var etched := key.ends_with("_etched")
		var source := '<svg xmlns="http://www.w3.org/2000/svg" width="36" height="36" viewBox="0 0 24 24"><path d="%s" %s/></svg>'
		var treatment := 'fill="#fff0d6" fill-rule="evenodd" stroke="#8f694c" stroke-width="0.35"' if etched else 'fill="none" stroke="#f4dcaa" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"'
		var path: String = ETCHED_ICONS.get(key.trim_suffix("_etched"), ICON_PATHS.unit) if etched else ICON_PATHS.get(key, ICON_PATHS.unit)
		var image := Image.new()
		image.load_svg_from_string(source % [path, treatment], 2.0)
		_icons[key] = ImageTexture.create_from_image(image)
	return _icons[key]


func painted_texture(file: String) -> Texture2D:
	if not _portraits.has(file):
		var path := PORTRAIT_DIR + file
		_portraits[file] = load(path) if ResourceLoader.exists(path) else null
	return _portraits[file]


func command_icon(kind: String) -> Texture2D:
	var texture := painted_texture("command_icons/%s.svg" % kind)
	return texture if texture != null else icon(kind + "_etched")


func _label(parent: Control, font_size: int, color: Color, serif := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	var dark_copy := color.r < 0.52 and color.g < 0.52
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if dark_copy else Color(0.13, 0.10, 0.18, 0.74))
	label.add_theme_constant_override("shadow_outline_size", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	if serif:
		label.add_theme_font_override("font", _serif)
	parent.add_child(label)
	return label


func _image(parent: Control, dimensions: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = dimensions
	rect.size = dimensions
	parent.add_child(rect)
	return rect


func _utility(node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.custom_minimum_size = Vector2(126, 28)
	button.pressed.connect(action)
	add_child(button)
	return button


func _appear(node: Control) -> void:
	node.modulate.a = 0.67
	create_tween().tween_property(node, "modulate:a", 1.0, 0.15)


static func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


static func panel_style(fill: Color = PANEL, edge: Color = Color(GOLD, 0.56), padding := 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0.0 else 0)
	style.set_corner_radius_all(7 if padding > 0 else 2)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func button_style(state: String) -> StyleBoxFlat:
	match state:
		"focus": return panel_style(Color.TRANSPARENT, BLUE, 5)
		"hover": return panel_style(Color(0.26, 0.19, 0.29, 0.94), GOLD, 5)
		"pressed": return panel_style(Color(0.28, 0.20, 0.32, 0.94), BLUE, 5)
		"disabled": return panel_style(Color(0.13, 0.11, 0.16, 0.70), Color(GOLD, 0.29), 5)
	return panel_style(Color(0.16, 0.125, 0.21, 0.79), Color(GOLD, 0.52), 5)


func _art_wash(parent: Control, cream: bool) -> Wash:
	var layer := Wash.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.cream = cream
	parent.add_child(layer)
	return layer


class Wash extends Control:
	var cream := false
	var polished := false
	var refined := false
	var skin: Texture2D
	var rail := false
	var active := false
	var opacity := 0.75
	var accent := Color("dfbd83")

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var extent := size
		if extent.x < 18.0 or extent.y < 17.0:
			return
		if polished:
			_draw_polished(extent)
			return
		var lower := Color(0.18, 0.13, 0.23, opacity * 0.66)
		var upper := Color(0.25, 0.20, 0.31, opacity * 0.41)
		if cream:
			upper = Color(1.0, 0.94, 0.83, opacity)
			lower = Color(0.84, 0.71, 0.62, opacity)
		var cut := 8.0
		var corners := PackedVector2Array([Vector2(cut, 0), Vector2(extent.x - cut, 0),
			Vector2(extent.x, cut), Vector2(extent.x, extent.y - cut), Vector2(extent.x - cut, extent.y),
			Vector2(cut, extent.y), Vector2(0, extent.y - cut), Vector2(0, cut)])
		var colors := PackedColorArray()
		for point in corners:
			var field := upper.lerp(lower, point.y / maxf(extent.y, 1.0))
			field.a *= 1.0 if cream else lerpf(0.48, 1.0, sin(PI * point.x / maxf(extent.x, 1.0)))
			colors.append(field)
		draw_polygon(corners, colors)
		if cream:
			corners.append(corners[0])
			if active:
				draw_polyline(corners, Color(accent, 0.20), 5, true)
			draw_polyline(corners, Color(accent, 0.83), 1.15, true)
		var y := extent.y - (5.0 if cream else 1.0)
		var trim := Color(accent, 0.58)
		draw_line(Vector2(15, y), Vector2(extent.x - 15, y), trim, 1.0, true)
		for x in [9.0, extent.x - 9.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(x - 3, y), Vector2(x, y - 2),
				Vector2(x + 3, y), Vector2(x, y + 2)]), trim)

	func _draw_polished(extent: Vector2) -> void:
		if cream:
			if refined and skin != null:
				var rect := Rect2(Vector2(1, 0), extent - Vector2(2, 0))
				if active:
					var halo := StyleBoxFlat.new()
					halo.bg_color = Color.TRANSPARENT
					halo.border_color = Color(accent, 0.86)
					halo.shadow_color = Color(accent, 0.48)
					halo.shadow_size = 8
					halo.set_border_width_all(2)
					halo.set_corner_radius_all(12)
					draw_style_box(halo, rect.grow(1.0))
				draw_texture_rect(skin, rect, false, Color.WHITE if active else Color("e7d8d2"))
				if not active:
					draw_line(Vector2(62, extent.y - 7), Vector2(extent.x - 16, extent.y - 7), Color(accent, 0.66), 1.0, true)
				return
			var surface := StyleBoxFlat.new()
			surface.bg_color = Color(0.97, 0.88, 0.76, opacity)
			surface.border_color = Color(accent, 0.95 if active else 0.74)
			surface.set_border_width_all(2 if active else 1)
			surface.set_corner_radius_all(14)
			surface.shadow_color = Color(accent, 0.36) if active else Color(0.07, 0.05, 0.10, 0.33)
			surface.shadow_size = 8 if active else 4
			draw_style_box(surface, Rect2(Vector2.ZERO, extent))
			draw_line(Vector2(22, extent.y - 5), Vector2(extent.x - 12, extent.y - 5), Color(accent, 0.60), 1.0, true)
			return
		# The rail fades at both ends. Titles retain just enough ink under the text.
		var y := extent.y - (1 if rail else 3)
		for segment in 16:
			var start := float(segment) / 16.0
			var finish := float(segment + 1) / 16.0
			var left := extent.x * start
			var right := extent.x * finish
			if not rail:
				var left_ink := Color(0.11, 0.075, 0.15, sin(PI * start) * 0.22)
				var right_ink := Color(0.11, 0.075, 0.15, sin(PI * finish) * 0.22)
				draw_polygon(PackedVector2Array([Vector2(left, 1), Vector2(right, 1), Vector2(right, y), Vector2(left, y)]),
					PackedColorArray([left_ink, right_ink, Color(right_ink, 0.0), Color(left_ink, 0.0)]))
			var opacity_at_center := sin(PI * (start + finish) * 0.5) * (0.63 if refined else 0.72)
			draw_line(Vector2(left, y), Vector2(right, y), Color(accent, opacity_at_center), 1.0, true)


class CommandRose extends TextureRect:
	const COVER_RADIUS := 13.5

	var linked := false:
		set(value):
			linked = value
			queue_redraw()

	func _draw() -> void:
		if not linked:
			return
		var center := size * 0.5
		draw_circle(center, COVER_RADIUS, Color("383144ce"), true, -1.0, true)
		for quarter in 4:
			var axis := Vector2.UP.rotated(quarter * PI * 0.5)
			var side := axis.orthogonal()
			draw_line(center + axis * 7, center + axis * 23, Color(GOLD, 0.64), 1.0, true)
			draw_line(center + (axis + side) * 5, center + (axis + side) * 9.5, Color(GOLD, 0.60), 0.85, true)
			draw_colored_polygon(PackedVector2Array([center, center + axis * 3 + side * 3,
				center + axis * 12.5, center + axis * 3 - side * 3]), Color(GOLD, 0.96))
			draw_line(center, center + axis * 10, Color(CREAM, 0.78), 0.75, true)
		draw_circle(center, 2.3, CREAM, true, -1.0, true)


class CommandFeedback extends Control:
	const DURATION := 0.16
	var _outline := PackedVector2Array()
	var _warm := GOLD
	var _strength := 0.0
	var _fade: Tween

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()

	func play(petal: Petal) -> void:
		if _fade != null:
			_fade.kill()
		var to_local := get_global_transform().affine_inverse() * petal.get_global_transform()
		_outline = to_local * petal.command_outline()
		_warm = petal.command_warmth()
		show()
		_set_strength(1.0)
		_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_fade.tween_method(_set_strength, 1.0, 0.0, DURATION)
		_fade.tween_callback(hide)

	func _set_strength(value: float) -> void:
		_strength = value
		queue_redraw()

	func _draw() -> void:
		if _outline.size() < 3 or _strength <= 0.001:
			return
		draw_polyline(_outline, Color(_warm, 0.12 * _strength), 3.2, true)
		draw_polyline(_outline, Color(_warm.lightened(0.35), 0.85 * _strength), 1.35, true)


class Petal extends Button:
	const JOINED_BOUNDS := [
		Rect2(-50, -112, 100, 112), Rect2(0, -50, 112, 100),
		Rect2(-50, 0, 100, 112), Rect2(-112, -50, 112, 100),
	]
	static var _joined_contour := PackedVector2Array()
	static var _inner_glow: GradientTexture2D
	var tint := Color("dfbd83")
	var art: Art = Art.ORIGINAL
	var skin: Texture2D
	var diamond := false
	var joined := false
	var marker := false
	var direction := 0
	var badge := ""
	var _shape := PackedVector2Array()
	var _command_light := 0.0
	var _light_target := false
	var _light_tween: Tween

	func _ready() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_exited.connect(_update_highlight)
		focus_exited.connect(_update_highlight)
		if joined:
			mouse_entered.connect(_prefer_command_focus.bind(false))
			focus_entered.connect(_prefer_command_focus.bind(true))
			gui_input.connect(_follow_command_pointer)
			button_down.connect(_update_highlight)
			button_up.connect(_update_highlight)
		else:
			mouse_entered.connect(queue_redraw)
			focus_entered.connect(queue_redraw)
		toggled.connect(func(_value: bool): queue_redraw())
		resized.connect(_build_shape)
		_build_shape()

	func _update_highlight() -> void:
		queue_redraw()
		if joined and get_parent() != null:
			for sibling in get_parent().get_children():
				if sibling is Petal and sibling.joined:
					sibling.call_deferred("_sync_command_light")

	func _sync_command_light() -> void:
		if not is_inside_tree():
			return
		var active := command_highlighted()
		if active == _light_target:
			return
		_light_target = active
		if _light_tween != null:
			_light_tween.kill()
		_light_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_light_tween.tween_method(_set_command_light, _command_light, 1.0 if active else 0.0, 0.14 if active else 0.12)

	func _set_command_light(value: float) -> void:
		_command_light = value
		queue_redraw()

	func _prefer_command_focus(prefer: bool) -> void:
		get_parent().set_meta("compass_focus_priority", prefer)
		_update_highlight()

	func _follow_command_pointer(event: InputEvent) -> void:
		if event is InputEventMouseMotion and bool(get_parent().get_meta("compass_focus_priority", false)):
			_prefer_command_focus(false)

	func command_bounds() -> Rect2:
		return JOINED_BOUNDS[direction]

	func command_content_center() -> Vector2:
		var radius := 64.0 if direction == 3 else 68.0
		return Vector2(0, -radius).rotated(direction * PI * 0.5) - command_bounds().position

	static func _command_curve() -> PackedVector2Array:
		if _joined_contour.is_empty():
			var curve := Curve2D.new()
			curve.add_point(Vector2(0, -110), Vector2(-14, 10), Vector2(14, 10))
			curve.add_point(Vector2(43, -76), Vector2(-10, -13), Vector2(10, 12))
			curve.add_point(Vector2(43, -54), Vector2(6, -12), Vector2(-8, 14))
			curve.add_point(Vector2(13, -18), Vector2(11, -12), Vector2(-6, 8))
			curve.add_point(Vector2.ZERO, Vector2(3, -5), Vector2(-3, -5))
			curve.add_point(Vector2(-13, -18), Vector2(6, 8), Vector2(-11, -12))
			curve.add_point(Vector2(-43, -54), Vector2(8, 14), Vector2(-6, -12))
			curve.add_point(Vector2(-43, -76), Vector2(-10, 12), Vector2(10, -13))
			curve.add_point(Vector2(0, -110), Vector2(-14, 10))
			_joined_contour = curve.tessellate(4, 4)
			_joined_contour.remove_at(_joined_contour.size() - 1)
		return _joined_contour

	func _build_shape() -> void:
		if joined:
			var rect := command_bounds()
			var angle := direction * PI * 0.5
			_shape.clear()
			for point in _command_curve():
				_shape.append((point.rotated(angle) - rect.position) * size / rect.size)
			queue_redraw()
			return
		var sizes := size * 0.5
		var points := [
			Vector2(0, -0.97), Vector2(0.97, 0), Vector2(0, 0.97), Vector2(-0.97, 0),
		]
		if not diamond:
			var curve := Curve2D.new()
			curve.add_point(points[0], Vector2(-0.31, 0.17), Vector2(0.31, 0.17))
			curve.add_point(points[1], Vector2(-0.19, -0.35), Vector2(-0.19, 0.30))
			curve.add_point(points[2], Vector2(0.34, -0.17), Vector2(-0.34, -0.17))
			curve.add_point(points[3], Vector2(0.19, 0.30), Vector2(0.19, -0.35))
			curve.add_point(points[0], Vector2(-0.31, 0.17))
			points = Array(curve.tessellate(3, 5))
		_shape.clear()
		for point: Vector2 in points:
			_shape.append(sizes + point.rotated(direction * PI * 0.5) * sizes)
		queue_redraw()

	func _has_point(point: Vector2) -> bool:
		if _shape.size() < 3:
			return Rect2(Vector2.ZERO, size).has_point(point)
		if joined:
			var bounds := command_bounds()
			var from_rose := point * bounds.size / size + bounds.position
			if from_rose.length_squared() <= CommandRose.COVER_RADIUS * CommandRose.COVER_RADIUS:
				return false
		return Geometry2D.is_point_in_polygon(point, _shape)

	func command_highlighted() -> bool:
		if disabled:
			return false
		if get_parent() != null:
			var focused := get_viewport().gui_get_focus_owner()
			if bool(get_parent().get_meta("compass_focus_priority", false)) and focused is Petal and focused.get_parent() == get_parent():
				return focused == self
			for sibling in get_parent().get_children():
				if sibling is Petal and sibling.joined and not sibling.disabled and sibling.is_hovered():
					return sibling == self
		return has_focus() or button_pressed

	func _draw_command_sector() -> void:
		var active := command_highlighted()
		var warm := command_warmth()
		var light := 0.0 if disabled else _command_light
		var edge_light := maxf(light, 0.5 if active and has_focus() else 0.0)
		var content_center := command_content_center()
		var pigment := Color("252a3ac4") if not disabled else Color("292b3aad")
		draw_colored_polygon(_shape, pigment)
		if skin != null:
			var uv := PackedVector2Array()
			var bounds := command_bounds()
			for point in _shape:
				var leaf := (point * bounds.size / size + bounds.position).rotated(-direction * PI * 0.5)
				uv.append(Vector2(0.5 + leaf.x / 154, 0.87 + leaf.y / 150))
			draw_polygon(_shape, PackedColorArray([Color(1, 1, 1, 0.25 if disabled else 0.36)]), uv, skin)
		if light > 0.001:
			_draw_inner_glow(warm, light)
		var outline := command_outline()
		var edge := Color(GOLD, 0.77 if not disabled else 0.40)
		if edge_light > 0.001:
			var glow_center := content_center - Vector2(0, 25)
			var halo := PackedColorArray()
			for point in outline:
				var falloff := 1.0 - clampf(point.distance_to(glow_center) / 112.0, 0.0, 1.0)
				halo.append(Color(warm, 0.18 * falloff * edge_light))
			draw_polyline_colors(outline, halo, 3.2, true)
			edge = edge.lerp(Color(warm.lightened(0.36), 0.98), edge_light)
		draw_polyline(outline, edge, lerpf(1.15, 1.38, edge_light), true)
		if not badge.is_empty():
			var center := content_center + Vector2(0, 25)
			var font := get_theme_default_font()
			var width := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var radius := maxf(9.0, width * 0.55 + 3.2)
			var cap := Color("272638d8").lerp(Color("524039eb"), edge_light * 0.72)
			draw_circle(center, radius, cap, true, -1.0, true)
			draw_arc(center, radius, 0, TAU, 22, Color(edge, 0.81), 1.0, true)
			draw_string(font, center + Vector2(-width * 0.5, 4.5), badge, HORIZONTAL_ALIGNMENT_LEFT,
				-1, 13, Color(CREAM, 0.74 if disabled else 0.97))

	func command_warmth() -> Color:
		return CORAL if direction == 1 else GOLD

	func command_outline() -> PackedVector2Array:
		var outline := _shape.duplicate()
		if not outline.is_empty():
			outline.append(outline[0])
		return outline

	func _draw_inner_glow(warm: Color, light: float) -> void:
		if _inner_glow == null:
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
			gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.44), Color(1, 1, 1, 0)])
			_inner_glow = GradientTexture2D.new()
			_inner_glow.gradient = gradient
			_inner_glow.fill = GradientTexture2D.FILL_RADIAL
			_inner_glow.fill_from = Vector2(0.5, 0.38)
			_inner_glow.fill_to = Vector2(1.0, 0.63)
			_inner_glow.width = 64
			_inner_glow.height = 64
		var uv := PackedVector2Array()
		for point in _shape:
			uv.append(point / size)
		draw_polygon(_shape, PackedColorArray([Color(warm, 0.36 * light)]), uv, _inner_glow)

	func _draw() -> void:
		if _shape.size() < 3:
			return
		if joined:
			_draw_command_sector()
			return
		var active := marker or is_hovered() or button_pressed or has_focus()
		var border := tint.lightened(0.17) if active else Color(tint, 0.69)
		var fill := Color(0.24, 0.17, 0.27, 0.92) if active else Color(0.14, 0.12, 0.21, 0.7)
		if art == Art.REFINED and diamond and not active:
			border.a = 0.57
		if disabled:
			fill = Color(0.13, 0.12, 0.18, 0.60)
			border.a = 0.41
		var outline := _shape.duplicate()
		outline.append(_shape[0])
		if skin != null:
			var pigment := Color(0.94, 0.88, 0.91, 0.92)
			if art == Art.REFINED and not active:
				pigment = Color("bfb2c6e8")
			if active:
				pigment = Color.WHITE.lerp(tint.lightened(0.4), 0.43)
				draw_polyline(outline, Color(tint, 0.19), 9.0, true)
				draw_polyline(outline, Color(tint, 0.37), 3.2, true)
			if disabled:
				pigment = Color(0.64, 0.61, 0.67, 0.73)
			draw_texture_rect(skin, Rect2(Vector2(-2, -2), size + Vector2(4, 4)), false, pigment)
		elif art == Art.ORIGINAL:
			draw_colored_polygon(_shape, fill)
		else:
			var pigments := PackedColorArray()
			var glaze := 0.94 if art == Art.FAITHFUL else 0.75
			var crown := Color("796179") if active else Color("59495f")
			var shade := Color("2a1e35")
			for point in _shape:
				var falloff := point.y / maxf(1.0, size.y)
				var pigment := crown.lerp(shade, falloff).lerp(tint, (1.0 - falloff) * (0.32 if active else 0.19))
				pigments.append(Color(pigment, glaze * (0.61 if disabled else 1.0)))
			draw_polygon(_shape, pigments)
			var inside := PackedVector2Array()
			for point in outline:
				inside.append(point.lerp(size * 0.5, 0.115))
			var line := Color(GOLD, 0.43 if active else 0.24)
			draw_polyline(inside, line, 0.8, true)
			if not diamond and not disabled:
				for x in [-1, 1]:
					var center := Vector2(size.x * (0.5 + float(x) * 0.26), size.y * 0.49)
					var flourish := PackedVector2Array([center + Vector2(-4, 0), center + Vector2(0, -2.7),
						center + Vector2(4, 0), center + Vector2(0, 2.7)])
					draw_colored_polygon(flourish, line)
			border = Color(tint.lerp(GOLD, 0.53), border.a)
		if skin == null:
			if active and not disabled:
				draw_polyline(outline, Color(tint, 0.20), 6.0, true)
			draw_polyline(outline, border, 1.7, true)
		if not badge.is_empty():
			var font := get_theme_default_font()
			var center := Vector2(size.x * 0.5, size.y * 0.77)
			var width := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			if art == Art.ORIGINAL:
				draw_rect(Rect2(center - Vector2(width * 0.5 + 6, 9), Vector2(width + 12, 17)), Color(0.13, 0.10, 0.17, 0.60))
			else:
				draw_circle(center, maxf(9.5, width * 0.55 + 3.0), Color(0.18, 0.13, 0.23, 0.94), true, -1.0, true)
				draw_arc(center, maxf(9.5, width * 0.55 + 3.0), 0.0, TAU, 22, Color(tint, 0.68), 1.0, true)
			draw_string(font, center + Vector2(-width * 0.5, 5), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("fff0d6"))
