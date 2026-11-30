@tool
extends VBoxContainer
## Shows the existing effect rules on a small, disposable combat example.

const Rules := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Palette := preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const BOARD := Vector2i(4, 3)
const TARGET := Vector2i(1, 1)
const EMPTY_CELL := Vector2i(1, 0)

var _effect: EmberCombatEffectResource
var _result: HFlowContainer
var _conditions: CheckButton
var _note: Label


func setup(effect: EmberCombatEffectResource) -> void:
	_effect = effect
	var toolbar := HFlowContainer.new()
	add_child(toolbar)
	var title := Label.new()
	title.text = "Проба на учебной цели"
	title.add_theme_font_size_override("font_size", 18)
	toolbar.add_child(title)
	_conditions = CheckButton.new()
	_conditions.text = "Подготовить условия"
	_conditions.tooltip_text = "Добавляет нужные статусы и убирает запрещённые у учебной цели."
	_conditions.button_pressed = true
	toolbar.add_child(_conditions)
	_conditions.toggled.connect(func(_enabled: bool): refresh())
	_result = HFlowContainer.new()
	_result.add_theme_constant_override("h_separation", 12)
	add_child(_result)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", Palette.MUTED)
	add_child(_note)
	refresh()


func refresh() -> void:
	for child in _result.get_children():
		_result.remove_child(child)
		child.queue_free()
	var data := _effect.to_definition()
	_conditions.visible = not data.targetRequiredStatusIds.is_empty() or not data.targetForbiddenStatusIds.is_empty()
	var state := _sample(data, _conditions.button_pressed)
	var actor: Dictionary = state.units.caster
	var target: Dictionary = state.units.target
	var location := TARGET
	if data.operation in ["cell_patch", "move_actor", "activate_focus"]: location = EMPTY_CELL
	var resolved := {"ok": true, "notes": [], "restoreHp": {}}
	var occupant := target if location == TARGET else {}
	if Rules.effect_steps_apply_to_cell(state, {"effects": [data]}, location):
		Rules.apply_authored_effects(state, resolved, actor, occupant, {"effects": [data]}, location)
	_render("До", state, {}, location)
	_render("После", state, resolved, location)
	var reason := Rules.target_condition_reason(data, occupant)
	_note.text = "\n".join(resolved.notes)
	if not reason.is_empty(): _note.text = "Эффект пропущен · " + reason
	elif not resolved.get("ok", true): _note.text = str(resolved.get("error", "Эффект не применился"))
	_note.visible = not _note.text.is_empty()


func _sample(data: Dictionary, with_conditions: bool) -> Dictionary:
	var actor := {"id": "caster", "hp": 20, "maxHp": 20, "cell": Vector2i(0, 1), "statuses": {}}
	var statuses := {}
	if data.operation == "remove_status":
		for id in data.removeStatusIds: statuses[id] = 2
	if data.operation == "spread":
		for id in data.spreadStatusIds: statuses[id] = 2
	if with_conditions:
		for id in data.targetRequiredStatusIds: statuses[id] = 2
		for id in data.targetForbiddenStatusIds: statuses.erase(id)
	else:
		for id in data.targetRequiredStatusIds: statuses.erase(id)
		if data.targetRequiredStatusIds.is_empty() and not data.targetForbiddenStatusIds.is_empty():
			statuses[data.targetForbiddenStatusIds[0]] = 2
	var target := {"id": "target", "hp": 6, "maxHp": 20, "cell": TARGET, "statuses": statuses}
	var cells := {}
	for y in BOARD.y:
		for x in BOARD.x: cells[Terrain.cell_key(Vector2i(x, y))] = {"blocked": false, "elevation": 0, "tags": []}
	var sample: Dictionary = cells[Terrain.cell_key(EMPTY_CELL)]
	if data.operation == "cell_patch":
		sample.elevation = maxi(0, -int(data.elevationDelta))
		sample.blocked = data.blockMode == "open"
		sample.tags = data.removeCellTags.duplicate()
	if data.operation == "spread":
		cells[Terrain.cell_key(TARGET)].tags = data.spreadCellTags.duplicate()
	return {"units": {"caster": actor, "target": target}, "grid": {"width": BOARD.x, "height": BOARD.y,
		"cells": cells, "focus": {"cell": EMPTY_CELL} if data.operation == "activate_focus" else {}}}


func _render(title: String, state: Dictionary, diff: Dictionary, focus: Vector2i) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Palette._box(Palette.SURFACE_LOW, Palette.BORDER, 6))
	_result.add_child(panel)
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 230
	panel.add_child(content)
	var heading := Label.new()
	heading.text = title
	content.add_child(heading)
	var board := GridContainer.new()
	board.columns = BOARD.x
	board.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(board)
	var positions: Dictionary = diff.get("moves", {})
	var actor: Vector2i = positions.get("caster", state.units.caster.cell)
	var target: Vector2i = positions.get("target", state.units.target.cell)
	for y in BOARD.y:
		for x in BOARD.x:
			var cell := Vector2i(x, y)
			var change: Dictionary = diff.get("cellChanges", {}).get(Terrain.cell_key(cell), {})
			var base := Terrain.cell_definition(state, cell).merged(change, true)
			var tile := Label.new()
			tile.custom_minimum_size = Vector2(44, 30)
			tile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tile.text = "Ты" if cell == actor else "Цель" if cell == target else "×" if base.blocked else str(base.elevation) if base.elevation else "∙"
			tile.tooltip_text = "Высота %d" % int(base.elevation)
			if not base.tags.is_empty(): tile.tooltip_text += " · " + ", ".join(base.tags)
			var fill := Color("#3d5148") if cell == actor else Color("#51425b") if cell == target else Palette.SURFACE
			if not change.is_empty(): fill = fill.lerp(Color("#674b2c"), 0.75)
			tile.add_theme_stylebox_override("normal", Palette._box(fill, Palette.AMBER if cell == focus else Palette.BORDER, 4))
			board.add_child(tile)
	var target_hp := Label.new()
	target_hp.text = "Цель · %d / %d HP" % [diff.get("restoreHp", {}).get("target", state.units.target.hp), state.units.target.maxHp]
	content.add_child(target_hp)
	for id in ["target", "caster"]:
		var statuses: Dictionary = state.units[id].statuses.duplicate()
		for removed in diff.get("removeStatuses", {}).get(id, []): statuses.erase(removed)
		statuses.merge(diff.get("setStatuses", {}).get(id, {}), true)
		for status_id in statuses:
			var status := Status.definition(status_id)
			var badge := Label.new()
			badge.text = "%s%s %s · %s" % ["Ты · " if id == "caster" else "", status.get("icon", "●"),
				status.get("name", status_id), Status.timer_text(statuses[status_id])]
			badge.modulate = status.get("color", Color.WHITE)
			content.add_child(badge)
