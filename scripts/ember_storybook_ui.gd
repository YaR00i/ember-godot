extends RefCounted
## Shared presentation for the optional exploration UI.

const INK := Color("382a3e")
const MUTED := Color("685463")
const GOLD := Color("a98655")
const PAPER := Color("f5e5ce")
const PANEL := Color("fff3dc")
const BLUE := Color("3c7183")
const FOCUS := Color("547f98")
const JOURNEY_DIR := "res://assets/ui/airy_journey/"
const JOURNEY_ITEMS := [
	"lamplighter_staff", "herb", "apple", "linen_bandage",
	"river_guard_sword", "padded_vest", "frost_salt", "lamp_oil",
	"rain_flask", "spring_bead", "shore_boar_hide", "lake_sluice_key",
	"forest_berry", "nut_flatbread", "tarred_boots", "storm_charge",
]
const JOURNEY_ART := ["background", "kai", "mira", "reserve", "atlas", "nav"]
const JOURNEY_INK := Color("392d40")
const JOURNEY_WARM := Color("ae7d46")
const JOURNEY_GOOD := Color("285e47")
const JOURNEY_BAD := Color("913743")
const JOURNEY_MUTED := Color("675568")
const JOURNEY_BAND := preload("res://assets/ui/airy_journey/navigation-band.svg")
static var _journey_band: StyleBoxTexture
static var _journey_glyphs: Dictionary[String, Texture2D] = {}

## Shared icon, label, and resource columns. The Button remains the focus and click owner.
static func fill_list_row(button: Button, texture: Texture2D, caption: String, badge: String, amount: String,
		ink: Color, accent: Color, icon_size := 27, owner_icon: Texture2D = null, badge_width := 78.0) -> void:
	button.custom_minimum_size.y = maxf(44.0, icon_size + 12.0)
	button.icon = null
	button.text = ""
	var row := HBoxContainer.new()
	row.name = "ListColumns"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_right = -10.0
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * icon_size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	row.add_child(icon)
	var title := _list_label(row, caption, ink)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if owner_icon != null:
		var owner := TextureRect.new()
		owner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		owner.custom_minimum_size = Vector2.ONE * 21
		owner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		owner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		owner.texture = owner_icon
		row.add_child(owner)
	if not badge.is_empty():
		var marker := _list_label(row, badge, accent)
		marker.add_theme_font_size_override("font_size", 12)
		marker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		marker.custom_minimum_size.x = badge_width
	var resource := _list_label(row, amount, accent)
	resource.custom_minimum_size.x = 57.0
	resource.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


static func _list_label(parent: Control, caption: String, ink: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	return label


static var _theme: Theme
static var _heading: SystemFont
static var _journey_textures: Dictionary[String, Texture2D] = {}
static var _journey_icons: Dictionary[String, AtlasTexture] = {}


static func theme_resource() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font_size = 17
	var dark_controls := [&"Button", &"OptionButton", &"CheckButton", &"ItemList", &"PopupMenu", &"LineEdit"]
	for type in dark_controls:
		_theme.set_color(&"font_color", type, INK)
		_theme.set_color(&"font_hover_color", type, INK)
		_theme.set_color(&"font_pressed_color", type, INK)
		_theme.set_color(&"font_focus_color", type, INK)
		_theme.set_color(&"font_selected_color", type, INK)
		_theme.set_color(&"font_disabled_color", type, MUTED)
		_theme.set_stylebox(&"normal", type, surface(PANEL, GOLD, 12, 8))
		_theme.set_stylebox(&"hover", type, surface(Color("faedda"), GOLD, 12, 8))
		_theme.set_stylebox(&"pressed", type, surface(Color("d7e9ef"), FOCUS, 12, 8))
		_theme.set_stylebox(&"hover_pressed", type, surface(Color("cee5ef"), FOCUS, 12, 8))
		_theme.set_stylebox(&"disabled", type, surface(Color("e5d7c6"), Color("c2ab92"), 12, 8))
		var focus := surface(Color.TRANSPARENT, FOCUS, 12, 8, 2)
		focus.draw_center = false
		_theme.set_stylebox(&"focus", type, focus)
	_theme.set_color(&"font_color", &"Label", INK)
	_theme.set_stylebox(&"panel", &"PanelContainer", surface(PAPER, GOLD, 15, 15))
	_theme.set_stylebox(&"panel", &"PopupMenu", surface(PANEL, GOLD, 10, 8))
	_theme.set_stylebox(&"panel", &"ItemList", surface(PANEL, GOLD, 10, 8))
	var selected := surface(Color("d9e8ed"), FOCUS, 6, 3)
	_theme.set_stylebox(&"selected", &"ItemList", selected)
	_theme.set_stylebox(&"selected_focus", &"ItemList", selected)
	_theme.set_stylebox(&"hovered_selected", &"ItemList", selected)
	_theme.set_stylebox(&"hovered_selected_focus", &"ItemList", selected)
	_theme.set_stylebox(&"hovered", &"ItemList", surface(Color("f0dfc7"), Color.TRANSPARENT, 6, 3))
	_theme.set_color(&"font_hovered_color", &"ItemList", INK)
	_theme.set_color(&"font_hovered_selected_color", &"ItemList", INK)
	_theme.set_stylebox(&"hover", &"PopupMenu", selected)
	_theme.set_constant(&"v_separation", &"ItemList", 10)
	_theme.set_constant(&"h_separation", &"ItemList", 9)
	_theme.set_constant(&"v_separation", &"PopupMenu", 9)
	_theme.set_stylebox(&"background", &"ProgressBar", surface(Color("d9c7b6"), Color.TRANSPARENT, 4))
	_theme.set_type_variation(&"JournalDialog", &"ConfirmationDialog")
	_theme.set_color(&"title_color", &"JournalDialog", Color("fff3dc"))
	_theme.set_font_size(&"title_font_size", &"JournalDialog", 21)
	var dialog_frame := surface(Color("352c42"), GOLD, 13, 0)
	dialog_frame.expand_margin_top = 34.0
	_theme.set_stylebox(&"embedded_border", &"JournalDialog", dialog_frame)
	_theme.set_stylebox(&"embedded_unfocused_border", &"JournalDialog", dialog_frame)
	_theme.set_stylebox(&"panel", &"JournalDialog", surface(Color("292236"), GOLD, 12, 12))
	_add_journal_buttons()
	_theme.set_type_variation(&"JournalSeed", &"LineEdit")
	_theme.set_color(&"font_placeholder_color", &"JournalSeed", MUTED)
	_theme.set_color(&"caret_color", &"JournalSeed", INK)
	_theme.set_color(&"selection_color", &"JournalSeed", Color("bfdce4"))
	_add_journey_theme()
	return _theme


static func _add_journal_buttons() -> void:
	var action := &"JournalPrimary"
	var link := &"JournalLink"
	_theme.set_type_variation(action, &"Button")
	_theme.set_type_variation(link, &"Button")
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		_theme.set_color(state, action, Color("fff3db"))
	_theme.set_stylebox(&"normal", action, surface(Color("416876"), Color("bc935d"), 14, 8))
	_theme.set_stylebox(&"hover", action, surface(Color("507f89"), Color("dfb779"), 14, 8))
	_theme.set_stylebox(&"pressed", action, surface(Color("345468"), Color("e2be86"), 14, 8))
	_theme.set_stylebox(&"disabled", action, surface(Color("e5d7c6"), Color("c2ab92"), 14, 8))
	var focus := surface(Color.TRANSPARENT, Color("a6e2eb"), 14, 8, 2)
	focus.draw_center = false
	_theme.set_stylebox(&"focus", action, focus)
	_theme.set_stylebox(&"normal", link, surface(Color("fff3dc60"), Color("b18c5a77"), 9, 6))
	_theme.set_stylebox(&"hover", link, surface(Color("fff6e5"), Color("b18c5a"), 9, 6))
	_theme.set_stylebox(&"pressed", link, surface(Color("d7e9ef"), FOCUS, 9, 6))
	_theme.set_stylebox(&"disabled", link, surface(Color("eadac442"), Color("b18c5a45"), 9, 6))


static func journal_frame() -> StyleBoxTexture:
	var frame := StyleBoxTexture.new()
	frame.texture = load("res://assets/ui/storybook/journal-frame.svg") as Texture2D
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame.set_texture_margin(side, 40)
		frame.set_content_margin(side, 0)
	return frame


static func surface(fill: Color, edge: Color, corner: int, padding := 0, border := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(corner)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func journey_band() -> StyleBoxTexture:
	if _journey_band != null:
		return _journey_band
	_journey_band = StyleBoxTexture.new()
	_journey_band.texture = JOURNEY_BAND
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		_journey_band.set_texture_margin(side, 78)
		_journey_band.set_content_margin(side, 30)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		_journey_band.set_texture_margin(side, 34)
		_journey_band.set_content_margin(side, 10)
	_journey_band.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return _journey_band


static func journey_panel(parent: Node, gap := 7) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"JourneySurface"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	panel.add_child(column)
	return column


static func journey_glyph(id: String) -> Texture2D:
	if _journey_glyphs.has(id):
		return _journey_glyphs[id]
	var shapes := {
		"journal": "M5 4h15v16H5q-2-2 0-5z M8 4v11 M5 15h15 M11 7h6 M11 10h6",
		"system": "M6 4v16 M12 4v16 M18 4v16 M3 9h6v4H3z M9 13h6v4H9z M15 6h6v4h-6z",
		"weapon": "M17 3 21 3 21 7 11 17 7 13z M4 11l9 9 M8 16l-4 4",
		"armor": "M6 4l4 2h4l4-2 3 5-4 3v8H7v-8L3 9z M10 6l2 5 2-5",
		"shoes": "M7 4h8v9l5 3v4H4v-5l3-2z M7 11h8 M4 17h15",
		"accessory": "M12 3 15 7 12 11 9 7z M12 11a5 5 0 1 1-0.01 0",
	}
	if not shapes.has(id):
		return null
	var art := Image.new()
	art.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#8c643e" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>' % shapes[id])
	_journey_glyphs[id] = ImageTexture.create_from_image(art)
	return _journey_glyphs[id]


static func stat_line(parent: Node, caption: String, help: String) -> Array[Label]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = help
	parent.add_child(row)
	var title := _list_label(row, caption, JOURNEY_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var current := _list_label(row, "", JOURNEY_INK)
	var future := _list_label(row, "", JOURNEY_INK)
	for label in [title, current, future]:
		label.add_theme_font_size_override("font_size", 13)
	current.custom_minimum_size.x = 40
	future.custom_minimum_size.x = 54
	current.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	future.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return [current, future]


static func heading(label: Label, pixels: int, tint := INK) -> void:
	if _heading == null:
		_heading = SystemFont.new()
		_heading.font_names = PackedStringArray(["Georgia", "Noto Serif", "DejaVu Serif"])
	label.add_theme_font_override(&"font", _heading)
	label.add_theme_font_size_override(&"font_size", pixels)
	label.add_theme_color_override(&"font_color", tint)


static func portrait(hero_id: String) -> Texture2D:
	var art_id := "kai" if hero_id == "protagonist" else hero_id
	var path := "res://assets/ui/compass/%s-storybook-face.tres" % art_id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func texture_layer(parent: Control, asset: String, anchors: int, from: Vector2, to: Vector2) -> TextureRect:
	var layer := TextureRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := "res://assets/ui/compass/%s.png" % asset
	if ResourceLoader.exists(path):
		layer.texture = load(path) as Texture2D
	parent.add_child(layer)
	layer.set_anchors_preset(anchors)
	layer.offset_left = from.x
	layer.offset_top = from.y
	layer.offset_right = to.x
	layer.offset_bottom = to.y
	return layer


static func corner_leaves(parent: Control, inset: int) -> void:
	texture_layer(parent, "gold-leaf-sprig", Control.PRESET_TOP_LEFT, Vector2(inset, inset), Vector2(inset + 77, inset + 53))
	var opposite := texture_layer(parent, "gold-leaf-sprig", Control.PRESET_TOP_RIGHT,
		Vector2(-inset - 77, inset), Vector2(-inset, inset + 53))
	opposite.flip_h = true


static func party_button(button: Button, member: Dictionary, selected: bool) -> void:
	var hero_id := str(member.get("heroId", ""))
	button.icon = portrait(hero_id)
	button.text = "%s  ·  ур. %d\nHP %d/%d  ·  MP %d/%d" % [
		member.get("nameRu", hero_id), member.get("level", 1),
		member.get("hp", 0), member.get("maxHp", 0), member.get("mp", 0), member.get("maxMp", 0),
	]
	button.button_pressed = selected


static func bind_modal_pad() -> Dictionary:
	var bindings := {
		&"ui_accept": JOY_BUTTON_A, &"ui_cancel": JOY_BUTTON_B,
		&"ui_left": JOY_BUTTON_DPAD_LEFT, &"ui_right": JOY_BUTTON_DPAD_RIGHT,
		&"ui_up": JOY_BUTTON_DPAD_UP, &"ui_down": JOY_BUTTON_DPAD_DOWN,
	}
	var added := {}
	for action: StringName in bindings:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = bindings[action]
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
			added[action] = event
	return added


static func release_modal_pad(bindings: Dictionary) -> void:
	for action: StringName in bindings:
		InputMap.action_erase_event(action, bindings[action])
	bindings.clear()


static func warm_journey_art() -> void:
	for key in JOURNEY_ART:
		var path := JOURNEY_DIR + "journey-%s.png" % key
		if not _journey_textures.has(key) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			if ResourceLoader.exists(path):
				ResourceLoader.load_threaded_request(path, "Texture2D")


static func journey_art(key: String) -> Texture2D:
	if not _journey_textures.has(key):
		var path := JOURNEY_DIR + "journey-%s.png" % key
		if ResourceLoader.exists(path):
			var pending := ResourceLoader.load_threaded_get_status(path)
			var texture := ResourceLoader.load_threaded_get(path) if pending in [
				ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED,
			] else load(path)
			_journey_textures[key] = texture as Texture2D
	return _journey_textures.get(key)


static func journey_portrait(hero_id: String) -> Texture2D:
	if hero_id == "protagonist":
		return journey_art("kai")
	return journey_art("mira" if hero_id == "mira" else "reserve")


static func journey_item_icon(item_id: String, kind: String = "") -> Texture2D:
	var index := JOURNEY_ITEMS.find(item_id)
	if index >= 0:
		return _journey_atlas("atlas", index, 4)
	var existing := EmberItemVisuals.item_texture(item_id, 80)
	if existing != null:
		return existing
	match kind:
		"weapon_jrpg", "weapon_arena": return journey_glyph("weapon")
		"armor", "shoes", "accessory": return journey_glyph(kind)
		_:
			return journey_tab_icon(2)


static func journey_tab_icon(index: int) -> Texture2D:
	return _journey_atlas("nav", index, 2)


static func _journey_atlas(key: String, index: int, columns: int) -> Texture2D:
	var id := "%s:%d" % [key, index]
	if not _journey_icons.has(id):
		var texture := journey_art(key)
		if texture == null:
			return null
		var cell := texture.get_size() / float(columns)
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(Vector2(index % columns, floorf(float(index) / columns)) * cell, cell)
		atlas.filter_clip = true
		_journey_icons[id] = atlas
	return _journey_icons[id]


static func _add_journey_theme() -> void:
	for type in [&"JourneyTab", &"JourneyQuiet", &"JourneyPrimary"]:
		_theme.set_type_variation(type, &"Button")
		_theme.set_color(&"font_color", type, Color("fff3dc") if type == &"JourneyPrimary" else JOURNEY_INK)
		_theme.set_color(&"font_hover_color", type, Color("fff3dc") if type == &"JourneyPrimary" else JOURNEY_INK)
		_theme.set_color(&"font_pressed_color", type, Color("fff3dc") if type == &"JourneyPrimary" else JOURNEY_INK)
		_theme.set_color(&"font_focus_color", type, Color("fff3dc") if type == &"JourneyPrimary" else JOURNEY_INK)
		var focus := surface(Color.TRANSPARENT, FOCUS, 10, 7, 2)
		focus.draw_center = false
		_theme.set_stylebox(&"focus", type, focus)
		var primary: bool = type == &"JourneyPrimary"
		_theme.set_stylebox(&"normal", type, surface(Color("426e71") if primary else Color("fff0d476"), Color("b68b537a"), 10, 7))
		_theme.set_stylebox(&"hover", type, surface(Color("518485") if primary else Color("fff5dce8"), GOLD, 10, 7))
		_theme.set_stylebox(&"pressed", type, surface(Color("315c65") if primary else Color("dcebe1ed"), Color("709494"), 10, 7))
		_theme.set_stylebox(&"hover_pressed", type, _theme.get_stylebox(&"pressed", type))
		_theme.set_stylebox(&"disabled", type, surface(Color("e5d7c6"), Color("b68b534c"), 10, 7))
	_theme.set_stylebox(&"normal", &"JourneyTab", surface(Color.TRANSPARENT, Color.TRANSPARENT, 10, 7))
	_theme.set_type_variation(&"JourneyGearSlot", &"JourneyQuiet")
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		var shape := _theme.get_stylebox(state, &"JourneyQuiet").duplicate() as StyleBoxFlat
		shape.set_content_margin(SIDE_TOP, 3)
		shape.set_content_margin(SIDE_BOTTOM, 3)
		_theme.set_stylebox(state, &"JourneyGearSlot", shape)
	_theme.set_font_size(&"font_size", &"JourneyGearSlot", 15)
	_theme.set_type_variation(&"JourneySection", &"JourneyTab")
	_theme.set_stylebox(&"normal", &"JourneySection", surface(Color("fff3db45"), Color("ad86535e"), 10, 6))
	_theme.set_stylebox(&"hover", &"JourneySection", surface(Color("fff8e9"), Color("a78252"), 10, 6))
	var selected := surface(Color("dbe9df"), Color("537c7b"), 10, 6, 2)
	_theme.set_stylebox(&"pressed", &"JourneySection", selected)
	_theme.set_stylebox(&"hover_pressed", &"JourneySection", selected)
	_theme.set_stylebox(&"panel", &"JourneySurface", surface(Color("fff5dccc"), Color("ad865380"), 10, 10))
	_theme.set_type_variation(&"JourneySurface", &"PanelContainer")
	_theme.set_type_variation(&"ExplorationCommand", &"Button")
	for key in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		_theme.set_color(key, &"ExplorationCommand", Color("fff3db"))
	_theme.set_color(&"font_disabled_color", &"ExplorationCommand", Color("eadbc8"))
	_theme.set_stylebox(&"normal", &"ExplorationCommand", surface(Color("382f43dc"), Color("c29b67b0"), 14, 5))
	_theme.set_stylebox(&"hover", &"ExplorationCommand", surface(Color("504153f2"), Color("e6c690"), 14, 5))
	_theme.set_stylebox(&"pressed", &"ExplorationCommand", surface(Color("416876f5"), Color("a6e2eb"), 14, 5))
	_theme.set_stylebox(&"disabled", &"ExplorationCommand", surface(Color("3a303ede"), Color("977c61"), 14, 5))
	_theme.set_type_variation(&"JourneyGrid", &"ItemList")
	_theme.set_stylebox(&"panel", &"JourneyGrid", surface(Color("fff2d982"), Color("ab80534d"), 8, 8))
	_theme.set_font_size(&"font_size", &"JourneyGrid", 15)
	_theme.set_constant(&"v_separation", &"JourneyGrid", 12)
	_theme.set_constant(&"h_separation", &"JourneyGrid", 9)
