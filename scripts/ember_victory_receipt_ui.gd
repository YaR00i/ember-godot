extends Control
## A transient view of an already committed result. Owns only the reveal.

const Storybook := preload("res://scripts/ember_storybook_ui.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const GOLD := Color("a47435")
const TEAL := Color("417684")
const STATS := {
	"maxHp": "HP", "maxMp": "MP", "str": "Сила", "mag": "Магия",
	"def": "Защита", "res": "Сопр.", "speed": "Скорость", "acc": "Точность", "luck": "Удача",
}

var blocked: Callable
var occupied_top: Callable
var pad_controls_map := false
var _box: PanelContainer
var _summary: Label
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _detail_button: Button
var _skip_button: Button
var _age := 0.0
var _has_receipt := false
var _expanded := true
var _user_expanded := false
var _xp_tween: Tween
var _entries: Array[Dictionary] = []
var _encounter_name := ""
var _compact_summary := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Storybook.theme_resource()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var frame := Storybook.surface(Color("f7e5cd"), Color("bc955b"), 18, 15)
	frame.corner_radius_top_left = 29
	frame.corner_radius_bottom_right = 27
	frame.shadow_color = Color("2921356e")
	frame.shadow_size = 7
	frame.shadow_offset = Vector2(0, 3)
	_box.add_theme_stylebox_override("panel", frame)
	add_child(_box)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 7)
	_box.add_child(content)
	var heading := Control.new()
	heading.custom_minimum_size.y = 39
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(heading)
	Storybook.heading(_label(heading, "Победа", 30), 30)
	Storybook.texture_layer(heading, "gold-leaf-sprig", PRESET_TOP_RIGHT, Vector2(-72, -3), Vector2(-5, 37))
	_summary = _label(content, "", 14, Storybook.MUTED)
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 5)
	_scroll.add_child(_rows)
	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation", 6)
	content.add_child(actions)
	_detail_button = _button(actions, "Свернуть", _toggle_details)
	_detail_button.tooltip_text = "L" if pad_controls_map else "L / нажатие левого стика"
	_skip_button = _button(actions, "Ускорить", skip_animation)
	_skip_button.tooltip_text = "L / нажатие левого стика"
	_button(actions, "Скрыть", dismiss)
	resized.connect(_layout)
	var layer := get_parent() as CanvasLayer
	layer.visibility_changed.connect(func():
		if not layer.visible:
			dismiss()
	)
	hide()


func present(receipt: Dictionary) -> void:
	dismiss()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_entries.clear()
	var closing_damage := str(receipt.get("closingDamage", ""))
	if not closing_damage.is_empty():
		var explanation := _label(_rows, closing_damage + "\nПосле победы герой возвращается с 1 HP.", 15, Color("783e36"))
		explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for row: Dictionary in receipt.get("xpRows", []):
		_add_hero(row)
	_add_loot(receipt.get("loot", []))
	_encounter_name = str(receipt.get("name", ""))
	var highest_xp := 0
	for entry in _entries:
		highest_xp = maxi(highest_xp, int(entry.credit))
	var detail_hint := "Опыт и награды"
	if highest_xp > 0:
		detail_hint = "+%d XP" % highest_xp
	if not receipt.get("loot", []).is_empty():
		detail_hint += "  ·  Добыча получена"
	_compact_summary = detail_hint
	_summary.tooltip_text = _encounter_name
	_user_expanded = false
	_has_receipt = true
	_age = 0.0
	_set_expanded(true)
	_skip_button.show()
	_xp_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_box.modulate.a = 0.0
	_xp_tween.tween_property(_box, "modulate:a", 1.0, 0.22)
	_xp_tween.tween_method(_show_xp, 0.0, 1.0, 1.15).set_delay(0.13)
	_xp_tween.finished.connect(skip_animation)
	_show_xp(0.0)
	visible = not _is_blocked()
	_layout.call_deferred()


func _add_hero(row: Dictionary) -> void:
	var hero_id := str(row.heroId)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	_rows.add_child(line)
	var gained_levels := int(row.levelAfter) - int(row.levelBefore)
	var portrait_frame := PanelContainer.new()
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.custom_minimum_size = Vector2(50, 50)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var style := Storybook.surface(Color("e4cbaa"), GOLD if gained_levels > 0 else Color("be9c72"), 17)
	if gained_levels > 0:
		style.shadow_color = Color("e6ad58bb")
		style.shadow_size = 7
	portrait_frame.add_theme_stylebox_override("panel", style)
	line.add_child(portrait_frame)
	var portrait := Storybook.portrait(hero_id)
	if portrait == null and hero_id in ["protagonist", "mira"]:
		portrait = Storybook.journey_portrait(hero_id)
	if portrait != null:
		_picture(portrait_frame, portrait, 48)
	else:
		var initial := _label(portrait_frame, str(row.nameRu).left(1), 22, GOLD)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	line.add_child(info)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(heading)
	var name_label := _label(heading, str(row.nameRu), 20)
	Storybook.heading(name_label, 20)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var credit := int(row.xpAfter) - int(row.xpBefore)
	for level in range(int(row.levelBefore), int(row.levelAfter)):
		credit += Party.xp_to_next(level)
	_label(heading, "+%d XP" % credit, 15, TEAL)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size.y = 5
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", Storybook.surface(GOLD if gained_levels > 0 else TEAL, Color.TRANSPARENT, 4))
	info.add_child(bar)
	var progress_text := _label(info, "", 13, GOLD if gained_levels > 0 else Storybook.MUTED)
	if gained_levels > 0:
		var growth: Array[String] = []
		for key in STATS:
			if row.statGrowth.has(key):
				growth.append("%s %+d" % [STATS[key], int(row.statGrowth[key])])
		for start in range(0, growth.size(), 3):
			_label(info, " · ".join(growth.slice(start, start + 3)), 13, Storybook.MUTED)
	_entries.append({"row": row, "credit": credit, "bar": bar, "label": progress_text, "style": style})


func _show_xp(fraction: float) -> void:
	for entry in _entries:
		var row: Dictionary = entry.row
		var level := int(row.levelBefore)
		var xp := int(row.xpBefore) + floori(int(entry.credit) * fraction)
		var threshold := Party.xp_to_next(level)
		while threshold > 0 and xp >= threshold and level < int(row.levelAfter):
			xp -= threshold
			level += 1
			threshold = Party.xp_to_next(level)
		if fraction >= 1.0:
			xp = int(row.xpAfter)
			level = int(row.levelAfter)
			threshold = int(row.xpToNext)
		var level_text := "Ур. %d" % level
		if level > int(row.levelBefore):
			level_text = "Ур. %d → %d" % [row.levelBefore, level]
		entry.bar.value = float(xp) / threshold if threshold > 0 else 1.0
		entry.label.text = "%s  ·  %s" % [level_text, "%d / %d XP" % [xp, threshold] if threshold > 0 else "Макс."]
		if int(row.levelAfter) > int(row.levelBefore):
			entry.style.shadow_color.a = lerpf(0.25, 0.7, sin(PI * fraction))


func _add_loot(loot: Array) -> void:
	if loot.is_empty():
		return
	var totals := {}
	for item: Dictionary in loot:
		var id := str(item.itemId)
		if not totals.has(id):
			totals[id] = {"name": str(item.nameRu), "count": 0}
		totals[id].count += int(item.count)
	var heading := _label(_rows, "Награды", 19)
	Storybook.heading(heading, 19, GOLD)
	var definitions := EmberInteractionContent.item_definitions()
	for id in totals:
		var definition: Dictionary = definitions.get(id, {})
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rows.add_child(line)
		var icon := Storybook.journey_item_icon(id, str(definition.get("kind", "")))
		_picture(line, icon, 23)
		var loot_name := totals[id].name as String
		if "currency" in definition.get("tags", []):
			loot_name += " · валюта"
		var name_label := _label(line, loot_name, 15)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(line, "×%d" % totals[id].count, 15, GOLD)


func _process(delta: float) -> void:
	if not _has_receipt:
		return
	visible = not _is_blocked()
	if not visible:
		return
	_age += delta
	if _age >= 18.0:
		dismiss()
	elif _age >= 7.0 and _expanded and not _user_expanded:
		_set_expanded(false)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _is_blocked() or not event.is_pressed() or event.is_echo():
		return
	var key: bool = event is InputEventKey and event.physical_keycode == KEY_L
	var pad: bool = not pad_controls_map and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_STICK
	if key or pad:
		if _skip_button.visible:
			skip_animation()
		else:
			_toggle_details()
		get_viewport().set_input_as_handled()


func _is_blocked() -> bool:
	return blocked.is_valid() and blocked.call()


func try_skip_animation() -> bool:
	if not visible or _is_blocked() or not _skip_button.visible:
		return false
	skip_animation()
	return true


func skip_animation() -> void:
	if _xp_tween != null and _xp_tween.is_valid():
		_xp_tween.kill()
	_box.modulate.a = 1.0
	_show_xp(1.0)
	_skip_button.hide()


func dismiss() -> void:
	if _xp_tween != null and _xp_tween.is_valid():
		_xp_tween.kill()
	_has_receipt = false
	hide()


func _toggle_details() -> void:
	_user_expanded = not _expanded
	_age = 0.0
	_set_expanded(not _expanded)


func _set_expanded(expanded: bool) -> void:
	_expanded = expanded
	_summary.text = _encounter_name if expanded else _compact_summary
	_scroll.visible = expanded
	_detail_button.text = "Свернуть" if expanded else "Подробнее"
	_layout()


func _layout() -> void:
	var width := minf(345.0, maxf(260.0, size.x * 0.28))
	var top := maxf(100.0, size.y * 0.14)
	if occupied_top.is_valid():
		top = maxf(top, float(occupied_top.call()))
	_scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, maxf(68.0, size.y - top - 160.0))
	_box.reset_size()
	_box.size.x = maxf(width, _box.get_combined_minimum_size().x)
	_box.position = Vector2(size.x - _box.size.x - 27.0, top)


func _label(parent: Control, content: String, pixels: int, color := Storybook.INK) -> Label:
	var label := Label.new()
	label.text = content
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _picture(parent: Control, texture: Texture2D, pixels: int) -> void:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2.ONE * pixels
	parent.add_child(picture)


func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = &"JournalLink"
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
