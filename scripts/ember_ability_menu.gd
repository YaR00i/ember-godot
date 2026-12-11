extends VBoxContainer
## Native Airy Journey page. Mutations go through EmberExploreState.

const Art := preload("res://scripts/ember_storybook_ui.gd")
const Abilities := preload("res://scripts/ember_ability_rules.gd")
const Timing := preload("res://scripts/prototypes/ember_combat_time.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Techniques := preload("res://scripts/prototypes/ember_combat_technique_rules.gd")

var progress: EmberExploreState
var entries: ItemList
var _kind := "active"
var _member: Dictionary
var _selected_id := ""
var _list_signature: Array
var _tabs := {}
var _budget: Label
var _budget_bar: ProgressBar
var _prepared_summary: Label
var _heading: Label
var _description: Label
var _comparison: Label
var _change: Button
var _reason: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 10)
	add_child(modes)
	for id in ["active", "passive"]:
		var tab := _button(modes, "Техники" if id == "active" else "Мастерство", &"JourneySection")
		tab.name = "JourneyAbility_" + id
		tab.toggle_mode = true
		tab.add_theme_color_override("font_pressed_color", Art.JOURNEY_INK)
		tab.add_theme_color_override("font_hover_pressed_color", Art.JOURNEY_INK)
		tab.pressed.connect(_select_kind.bind(id))
		_tabs[id] = tab
	_budget = _text(modes, 18)
	_budget.size_flags_horizontal = SIZE_EXPAND_FILL
	_budget.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_budget_bar = ProgressBar.new()
	_budget_bar.show_percentage = false
	_budget_bar.custom_minimum_size = Vector2(92, 8)
	_budget_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_budget_bar.add_theme_stylebox_override("fill", Art.surface(Color("629087"), Color.TRANSPARENT, 4))
	modes.add_child(_budget_bar)
	_prepared_summary = _text(self, 16)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 20)
	add_child(columns)
	entries = ItemList.new()
	entries.name = "JourneyAbilityList"
	entries.custom_minimum_size.x = 330
	entries.size_flags_horizontal = SIZE_EXPAND_FILL
	entries.add_theme_font_size_override("font_size", 17)
	entries.fixed_icon_size = Vector2i(23, 23)
	entries.add_theme_constant_override("v_separation", 7)
	entries.add_theme_stylebox_override("panel", Art.surface(Color("f3e4c9e8"), Color("a88553"), 16, 13))
	entries.item_selected.connect(_select_entry)
	columns.add_child(entries)
	var detail_column := VBoxContainer.new()
	detail_column.size_flags_horizontal = SIZE_EXPAND_FILL
	detail_column.size_flags_stretch_ratio = 1.5
	columns.add_child(detail_column)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_column.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	_heading = _text(content, 27)
	Art.heading(_heading, 27, Art.JOURNEY_INK)
	_description = _text(content, 17)
	_comparison = _text(content, 17)
	_reason = _text(detail_column, 16)
	_change = _button(detail_column, "Подготовить", &"JourneyPrimary")
	_change.name = "JourneyAbilityPrepare"
	_change.custom_minimum_size.x = 175
	_change.size_flags_horizontal = SIZE_SHRINK_END
	_change.pressed.connect(_toggle_prepared)
	entries.focus_neighbor_right = entries.get_path_to(_change)
	_change.focus_neighbor_left = _change.get_path_to(entries)


func _button(parent: Control, caption: String, style := &"JourneyQuiet") -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = style
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	parent.add_child(button)
	return button


func _text(parent: Control, size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Art.JOURNEY_INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _select_kind(kind: String) -> void:
	if _kind != kind:
		_selected_id = ""
	_kind = kind
	refresh(_member)


func refresh(member: Dictionary) -> void:
	if member.get("heroId") != _member.get("heroId"):
		_selected_id = ""
	_member = member
	for mode in _tabs:
		_tabs[mode].set_pressed_no_signal(mode == _kind)
	var roster := EmberPartyState.ability_roster(str(member.heroId))
	var saved: Dictionary = member.get("abilities", {})
	var loadout := Abilities.enabled_loadout(saved, member.heroId, roster, saved.get("enabled", false))
	var known: Array = loadout["known_" + _kind].filter(func(id: String) -> bool:
		return Abilities.allowed(_kind, id, member.heroId, roster))
	var prepared: Array = loadout["ready_" + _kind] if loadout.enabled else []
	var used := Abilities.usage(loadout, _kind) if loadout.enabled else 0
	_budget.text = "%s · ур. %d    %s %d / %d" % [member.nameRu, member.level,
		"Слоты" if _kind == "active" else "Мастерство", used,
		Abilities.ACTIVE_SLOTS if _kind == "active" else Abilities.MASTERY_BUDGET]
	_budget_bar.max_value = Abilities.ACTIVE_SLOTS if _kind == "active" else Abilities.MASTERY_BUDGET
	_budget_bar.value = used
	var titles := PackedStringArray()
	for id in prepared:
		titles.append(_ability_name(id))
	_prepared_summary.text = ("Подготовлено · " + ("пока пусто" if titles.is_empty() else " · ".join(titles))) if loadout.enabled else "Действует прежний набор. Подготовку можно включить в инструментах забега."
	var signature: Array = [_kind, known.duplicate(), prepared.duplicate(), member.heroId]
	if signature != _list_signature:
		_list_signature = signature
		entries.clear()
		for id: String in known:
			var ready := id in prepared
			var title := _ability_name(id)
			var price := "  ·  %d очк." % Abilities.passive(id).cost if _kind == "passive" and not Abilities.passive(id).is_empty() else ""
			var card := Abilities.Actions.definition(id) if _kind == "active" else {}
			var icon: Texture2D = card.get("icon") as Texture2D
			if icon == null:
				icon = Art.journey_tab_icon(1)
			var index := entries.add_item(("✓  " if ready else "") + title + price, icon)
			entries.set_item_custom_fg_color(index, Art.JOURNEY_GOOD if ready else Art.JOURNEY_INK)
			entries.set_item_metadata(index, id)
			entries.set_item_tooltip(index, "Подготовлено" if ready else "Изучено")
		if _selected_id not in known:
			_selected_id = str(known[0]) if not known.is_empty() else ""
		for index in entries.item_count:
			if entries.get_item_metadata(index) == _selected_id:
				entries.select(index)
				break
	_refresh_detail()


func _select_entry(index: int) -> void:
	_selected_id = str(entries.get_item_metadata(index))
	_refresh_detail()


func _ability_name(id: String) -> String:
	var definition := Abilities.Actions.definition(id) if _kind == "active" else Abilities.passive(id)
	return str(definition.get("name", id))


func _refresh_detail() -> void:
	var loadout: Dictionary = _member.get("abilities", {})
	var prepared: bool = loadout.get("enabled", false) and _selected_id in loadout.get("ready_" + _kind, [])
	var action := Abilities.Actions.definition(_selected_id) if _kind == "active" else {}
	var passive := Abilities.passive(_selected_id) if _kind == "passive" else {}
	_heading.text = "Нет изученных способностей" if _selected_id.is_empty() else _ability_name(_selected_id)
	_description.text = ""
	_comparison.text = ""
	_reason.text = ""
	_change.text = "Снять" if prepared else "Подготовить"
	_change.disabled = true
	if action.is_empty() and passive.is_empty():
		return
	var reason := progress.ability_prepare_reason(_member.heroId, _kind, _selected_id) if not prepared else ""
	_reason.text = reason
	_change.disabled = not reason.is_empty() or progress.combat_party_locked
	if not action.is_empty():
		var effective := Techniques.effective(action, _member)
		_heading.text = str(effective.get("name", _heading.text))
		var explanation := str(effective.get("requirements", ""))
		if explanation.is_empty():
			explanation = str(effective.get("hint", ""))
		_description.text = "%s\nMP %d · дальность %d · 1 слот" % [
			explanation, effective.get("mpCost", 0), effective.get("range", 0)]
		var actual := Timing.action(effective, _member)
		var base := _member.duplicate()
		base.timeModifiers = []
		var ordinary := Timing.action(action, base)
		var lines := _stats(_member)
		if effective.has("techniqueSources"):
			lines.append(_technique_change(action, effective))
			lines.append("Источники техники · " + ", ".join(PackedStringArray(effective.techniqueSources)))
		lines.append(_timing_line("", ordinary, actual))
		lines.append("Источники времени · " + _sources(actual.sources))
		if prepared:
			_reason.text = progress.ability_actor_reason(_member.heroId, _selected_id)
		_comparison.text = "\n".join(lines)
	else:
		_description.text = "%s\n%d из %d очков мастерства" % [passive.description, passive.cost, Abilities.MASTERY_BUDGET]
		if prepared or Abilities.conflict(loadout.get("ready_passive", []), _selected_id).is_empty():
			_comparison.text = _passive_comparison(loadout, prepared)


func _technique_change(before: Dictionary, after: Dictionary) -> String:
	var targets := {"ally": "союзник", "enemy": "противник", "cell": "клетка", "self": "себя"}
	var original := str(targets.get(before.get("target", ""), before.get("target", "")))
	var effective := str(targets.get(after.get("target", ""), after.get("target", "")))
	var line := "Цель · %s → %s" % [original, effective] if original != effective else "Цель · " + effective
	var healed := Techniques.direct_healing(before)
	if after.get("techniqueTransform") == "invert_heal":
		line += "\nЛечение %d HP → магический урон, основа %d" % [healed, after.power]
	elif before.get("techniqueTransform") == "invert_heal":
		line += "\nМагический урон, основа %d → лечение %d HP" % [before.power, Techniques.direct_healing(after)]
	elif after.has("overhealBarrier"):
		line += "\nЛечение до %d HP · избыток частично даёт барьер" % Techniques.direct_healing(after)
	elif before.has("overhealBarrier"):
		line += "\nЛечение до %d HP · без остаточного барьера" % Techniques.direct_healing(after)
	elif healed != Techniques.direct_healing(after):
		line += "\nЛечение %d → %d HP" % [healed, Techniques.direct_healing(after)]
	return line


func _stats(member: Dictionary) -> PackedStringArray:
	return PackedStringArray(["HP %d/%d · MP %d/%d · Сила %d · Магия %d · Сопр. %d" % [
		member.hp, member.maxHp, member.mp, member.maxMp, member.str, member.mag, member.res],
		"SPEED %.0f · DEF %d · MOVE %d · Уст. к толчку %d" % [
			Timing.speed(member), member.def, Status.movement_points(member.moveRange), member.pushResistance]])


func _sources(rows: Array) -> String:
	var names := PackedStringArray()
	for row in rows:
		var name := str(row.get("sourceName", ""))
		if not name.is_empty() and name not in names:
			names.append(name)
	return "базовые параметры" if names.is_empty() else ", ".join(names)


func _timing_line(title: String, before: Dictionary, after: Dictionary) -> String:
	return "%sПодготовка %.0f → %.0f · восстановление %.0f → %.0f" % [
		title, before.preparation, after.preparation, before.recovery, after.recovery]


func _passive_comparison(loadout: Dictionary, prepared: bool) -> String:
	var lines := _stats(_member)
	var next := _member.duplicate(true)
	next.abilities = loadout.duplicate(true)
	next.abilities.enabled = true
	var ready: Array = next.abilities.get("ready_passive", []).duplicate()
	if prepared:
		ready.erase(_selected_id)
	elif _selected_id not in ready:
		ready.append(_selected_id)
	next.abilities["ready_passive"] = ready
	var after := EmberPartyState.derived_stats(_member.heroId, next, progress.menu_item_catalog())
	lines.append("При %s" % ("снятии" if prepared else "подготовке"))
	for key in {"def": "DEF", "moveRange": "MOVE", "pushResistance": "Устойчивость к толчку"}:
		if _member[key] != after[key]:
			var caption: String = {"def": "DEF", "moveRange": "MOVE", "pushResistance": "Устойчивость к толчку"}[key]
			var scale := Status.MOVE_POINTS_PER_STEP if key == "moveRange" else 1
			lines.append("%s · %d → %d" % [caption, int(_member[key]) * scale, int(after[key]) * scale])
	if Timing.speed(_member) != Timing.speed(after):
		lines.append("SPEED · %.0f → %.0f" % [Timing.speed(_member), Timing.speed(after)])
	for key in loadout.get("known_active", []):
		var action := Abilities.Actions.definition(key)
		var before_action := Techniques.effective(action, _member)
		var after_action := Techniques.effective(action, after)
		var before_time := Timing.action(before_action, _member)
		var after_time := Timing.action(after_action, after)
		if before_time.preparation != after_time.preparation or before_time.recovery != after_time.recovery:
			lines.append(_timing_line(str(action.get("name", key)) + " · ", before_time, after_time))
		if before_action.get("techniqueSources", []) != after_action.get("techniqueSources", []):
			lines.append("%s · %s" % [action.get("name", key), _technique_change(before_action, after_action)])
	for row in Abilities.passive(_selected_id).get("resistances", {}):
		lines.append("Сопротивление урону · %d%% → %d%%" % [_member.resistances.get(row, 0), after.resistances.get(row, 0)])
	for row in Abilities.passive(_selected_id).get("statusResistances", {}):
		lines.append("Устойчивость · %d → %d" % [_member.statusResistances.get(row, 0), after.statusResistances.get(row, 0)])
	if Abilities.passive(_selected_id).has("reaction"):
		var source := Abilities.REACTION_PREFIX + _selected_id
		lines.append("Заряды за бой · %d → %d" % [
			_member.get("abilityReactions", {}).get(source, {}).get("capacity", 0),
			after.get("abilityReactions", {}).get(source, {}).get("capacity", 0)])
	var sources: Array = after.get("abilitySources", [])
	lines.append("Источники мастерства · " + ("пока нет" if sources.is_empty() else ", ".join(PackedStringArray(sources))))
	return "\n".join(lines)


func _toggle_prepared() -> void:
	var loadout: Dictionary = _member.get("abilities", {})
	var want: bool = _selected_id not in loadout.get("ready_" + _kind, [])
	var result := progress.set_ability_prepared(_member.heroId, _kind, _selected_id, want)
	if result.ok:
		refresh(progress.party_member_view(_member.heroId))
		if _change.disabled:
			entries.grab_focus()
	else:
		_reason.text = result.reason
