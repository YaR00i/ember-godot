extends PanelContainer
## Presentation only. EmberCombatLab supplies the current turn and ActionPlan.

enum Layout { BASELINE, SIDE, STRIP, COMPASS, FAITHFUL, AIRY, POLISHED, REFINED }
const LABELS := ["Штатный HUD", "Правая панель", "Нижняя полоса", "Compass · исходный", "Faithful Compass", "Airy Compass", "Compass · художественная проба", "Compass · художественная доработка"]
const DEFAULT := Layout.REFINED


static func selected(progress: EmberExploreState) -> int:
	if progress == null:
		return DEFAULT
	var key := str(progress.ui_preference("combat_hud", "REFINED"))
	var value := int(Layout.get(key, DEFAULT))
	return value if value >= Layout.COMPASS else DEFAULT


static func store(progress: EmberExploreState, layout: int) -> Error:
	if progress == null or layout < Layout.COMPASS or layout >= LABELS.size():
		return ERR_INVALID_PARAMETER
	return progress.set_ui_preference("combat_hud", Layout.find_key(layout))


static func fill_picker(picker: OptionButton, layout: int, diagnostics := false) -> void:
	for index in range(0 if diagnostics else Layout.COMPASS, LABELS.size()):
		picker.add_item(LABELS[index], index)
	picker.select(picker.get_item_index(layout))

var _actor: Label
var _vitals: Label
var _phase: Label
var _plan: Label
var _detail: Label


func _ready() -> void:
	name = "CombatTrialContext"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.065, 0.102, 0.96)
	style.border_color = Color("527385")
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	add_theme_stylebox_override("panel", style)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 3)
	add_child(content)
	var identity := HBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.add_theme_constant_override("separation", 12)
	content.add_child(identity)
	_actor = _label(identity, "CombatTrialActor", 20, Color("e9f4fb"))
	_actor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actor.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_vitals = _label(identity, "CombatTrialVitals", 14, Color("b9e2e8"))
	_vitals.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phase = _label(content, "CombatTrialPhase", 17, Color("e9f4fb"))
	_plan = _label(content, "CombatTrialPlan", 15, Color("f6ce85"))
	_detail = _label(content, "CombatTrialDetail", 15, Color("c4d2e2"))
	_phase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.max_lines_visible = 3


func _label(parent: Control, label_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func present(actor: String, vitals: String, phase: String, plan: String, detail: String, invalid: bool) -> void:
	_actor.text = actor
	_vitals.text = vitals
	_phase.text = phase
	_plan.text = plan
	_plan.visible = not plan.is_empty()
	_detail.text = detail
	_detail.visible = not detail.is_empty()
	_detail.add_theme_color_override("font_color", Color("ffc0aa") if invalid else Color("c4d2e2"))
