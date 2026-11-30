@tool
extends EditorDock
## Shared presentation for tools with editable fields and a catalog of choices.

const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const PARAMETERS := 0
const VARIANTS := 1
const PREVIEW_HEIGHT := 90

var caption := Label.new()
var _detail := Label.new()
var parameters := VBoxContainer.new()
var variants := VBoxContainer.new()
var actions := MenuButton.new()
var content := VBoxContainer.new()
var _tabs := TabContainer.new()
var _sections: Array[ScrollContainer] = []
var _context := ""
var _had_parameters := false
var _commands: Array[Callable] = []


func _init() -> void:
	default_slot = EditorDock.DOCK_SLOT_RIGHT_UL
	available_layouts = EditorDock.DOCK_LAYOUT_VERTICAL
	global = false
	transient = true
	content.custom_minimum_size.x = 286
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	add_child(content)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_color_override("font_color", WorkshopTheme.INK)
	caption.add_theme_font_size_override("font_size", EditorInterface.get_editor_theme().get_default_font_size() + 2)
	content.add_child(caption)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_theme_color_override("font_color", WorkshopTheme.MUTED)
	content.add_child(_detail)
	_detail.hide()
	actions.text = "Действия с объектом"
	actions.theme_type_variation = &"WorkshopDisclosureButton"
	actions.get_popup().id_pressed.connect(func(id: int): _commands[id].call())
	content.add_child(actions)
	actions.hide()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.use_hidden_tabs_for_min_size = false
	_tabs.get_tab_bar().theme_type_variation = &"WorkshopTabBar"
	content.add_child(_tabs)
	_add_section("Параметры", parameters)
	_add_section("Варианты", variants)


func _add_section(label: String, content: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, label)
	_sections.append(scroll)


func set_target(title: String, detail := "") -> void:
	caption.text = title
	_detail.text = detail
	_detail.visible = not detail.is_empty()


func add_variant_section(title: String) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_color_override("font_color", WorkshopTheme.MUTED)
	variants.add_child(label)


func add_variant_card(card: Button) -> void:
	card.theme_type_variation = &"WorkshopVariantButton"
	card.custom_minimum_size.y = 42
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	variants.add_child(card)


func reserve_preview(card: Button) -> void:
	card.custom_minimum_size.y = PREVIEW_HEIGHT


func set_preview(card: Button, texture: Texture2D) -> void:
	if texture == null: return
	reserve_preview(card)
	card.expand_icon = true
	card.icon = texture
	card.theme_type_variation = &"WorkshopVariantPreviewButton"


func clear_actions() -> void:
	actions.get_popup().clear()
	_commands.clear()
	actions.hide()


func add_action(label: String, command: Callable) -> void:
	actions.get_popup().add_item(label, _commands.size())
	_commands.append(command)
	actions.show()


func refresh_sections(context: String, has_parameters: bool, prefer_variants := false) -> void:
	var has_variants := variants.get_child_count() > 0
	var changed := context != _context
	if changed:
		_context = context
		for section in _sections:
			section.scroll_vertical = 0
			section.scroll_horizontal = 0
	_tabs.set_tab_disabled(PARAMETERS, not has_parameters)
	_tabs.set_tab_disabled(VARIANTS, not has_variants)
	_tabs.visible = has_parameters or has_variants
	if has_parameters and (not has_variants or (changed and not prefer_variants) or (not changed and not _had_parameters)):
		_tabs.current_tab = PARAMETERS
	elif has_variants and (changed or not has_parameters):
		_tabs.current_tab = VARIANTS
	_had_parameters = has_parameters
