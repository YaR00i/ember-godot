@tool
extends RefCounted
## Builds a disposable battle snapshot and runs the ordinary combat commands.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Rules := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const StatusCatalog := preload("res://scripts/prototypes/ember_combat_status_catalog.gd")
const Action := "__author_action"
const Wait := "__author_wait"
const SIZE := Vector2i(8, 5)
const CASTER := Vector2i(1, 2)
const TARGET := Vector2i(3, 2)
const EMPTY := Vector2i(3, 1)
const WALL := Vector2i(2, 2)


static func run(resource: Resource, caster: Dictionary, target: Dictionary, setup: Dictionary) -> Dictionary:
	var definition := _definition(resource)
	var state := _state(definition, caster, target, setup)
	var aim: Vector2i = setup.get("aim", TARGET)
	if definition.target == "self":
		aim = CASTER
	elif definition.target != "cell":
		aim = state.units.target.cell
	var needs_cell: bool = definition.target == "cell"
	var impact := aim
	if definition.effect == "lift_throw":
		var landings := Combat.valid_secondary_cells(state, Action, "target")
		if not landings.is_empty():
			impact = landings.front()
	var command := Grid.command_preview(state, Action, "" if needs_cell else ("caster" if definition.target == "self" else "target"),
		CASTER, impact, aim if needs_cell else Combat.INVALID_CELL)
	var zone: Array[Vector2i] = []
	if command.get("ok", false):
		zone.assign(command.get("areaCells", Combat.action_footprint(state, Action, aim)))
	var frames := [_frame(state, zone, "До применения")]
	var trial := {"frames": frames, "definition": definition,
		"reason": _unavailable(resource, definition, state, aim, command),
		"command": command, "has_setup": _has_status_setup(definition)}
	var applied := Combat.commit(state, command)
	if applied == state:
		return trial
	if command.get("prepareCharge", {}).has("preparedAction"):
		frames.append(_frame(applied, zone, "Подготовка"))
		applied = _advance_to(applied, "caster")
		var release := Combat.prepared_action(applied)
		if release.is_empty():
			frames.append(_frame(applied, [], "Подготовка сорвана"))
			return trial
		command = release
		zone.assign(command.get("areaCells", []))
		applied = Combat.commit(applied, release)
		trial.command = release
	frames.append(_frame(applied, zone, "После применения", command))
	return trial


static func target_turn(state: Dictionary) -> Dictionary:
	if not _present(state, "target"): return {}
	var ready := _advance_to(state, "target")
	if Combat.current_unit_id(ready) != "target": return {}
	var command := Combat.preview(ready, Wait, "target")
	var result := Combat.commit(ready, command)
	return {} if result == ready else _frame(result, [], "После хода цели", command)


static func _advance_to(state: Dictionary, id: String) -> Dictionary:
	for _step in 64:
		var current := Combat.current_unit_id(state)
		if current.is_empty() or current == id or not _present(state, id):
			return state
		var next := Combat.commit(state, Combat.preview(state, Wait, current))
		if next == state: return state
		state = next
	return state


static func _present(state: Dictionary, id: String) -> bool:
	return int(state.units.get(id, {}).get("hp", 0)) > 0 and not Combat.is_held(state, id)


static func _unavailable(resource: Resource, action: Dictionary, state: Dictionary, aim: Vector2i, command: Dictionary) -> String:
	if command.get("ok", false): return ""
	if not Combat.Area.aim_is_visible(state, action, CASTER, aim):
		return "Прицел закрыт укрытием."
	if Terrain.action_distance(state, CASTER, aim) > int(action.get("range", 0)):
		return "Цель вне дальности."
	if resource is EmberCombatEffectResource:
		var target: Dictionary = {} if action.target == "cell" else state.units.target
		var reason := Rules.target_condition_reason(resource.to_definition(), target)
		if not reason.is_empty(): return "Эффект пропущен · " + reason
	return str(command.get("error", "Действие недоступно."))


static func _has_status_setup(action: Dictionary) -> bool:
	var conditions: Dictionary = action.get("applicationConditions", {})
	for key in ["actor_required_status_ids", "actor_forbidden_status_ids", "target_required_status_ids", "target_forbidden_status_ids"]:
		if not conditions.get(key, []).is_empty(): return true
	for effect: Dictionary in action.get("effects", []):
		if not effect.get("targetRequiredStatusIds", []).is_empty() or not effect.get("targetForbiddenStatusIds", []).is_empty():
			return true
		if effect.get("operation") in ["spread", "remove_status"] or (
			effect.get("operation") == "cell_patch" and (effect.get("blockMode") == "open"
				or int(effect.get("elevationDelta", 0)) < 0 or not effect.get("removeCellTags", []).is_empty())):
			return true
	return false


static func _frame(state: Dictionary, zone: Array, label: String, result: Dictionary = {}) -> Dictionary:
	return {"state": state, "zone": zone.duplicate(), "label": label, "result": result}


static func _definition(resource: Resource) -> Dictionary:
	var data: Dictionary = resource.call("to_definition")
	if resource is EmberCombatEffectResource:
		var cell_effect: bool = data.operation in ["cell_patch", "move_actor", "activate_focus"]
		data = {
			"name": data.name, "element": "support", "target": "cell" if cell_effect else "ally",
			"effect": "effect_chain", "effects": [data], "range": 7, "delay": 100,
		}
	data["id"] = Action
	return data


static func _state(action: Dictionary, caster: Dictionary, target: Dictionary, setup: Dictionary) -> Dictionary:
	caster = caster.duplicate(true)
	target = target.duplicate(true)
	var position: Vector2i = setup.get("target", TARGET)
	var team := "hero" if action.target == "ally" else "enemy"
	caster.merge({"id": "caster", "name": "Исполнитель", "cell": CASTER, "nextAt": 0.0,
		"team": "hero", "actions": [Action, Wait], "statuses": {}}, true)
	target.merge({"id": "target", "templateId": str(target.id), "cell": position, "nextAt": 35.0, "team": team,
		"hp": maxi(1, floori(float(target.maxHp) / 2.0)), "actions": [Wait], "statuses": {}}, true)
	if setup.get("wet", false): target.statuses["wet"] = 2
	if setup.get("conditions", true):
		var requirements: Dictionary = action.get("applicationConditions", {})
		var receiver := caster if action.target == "self" else target
		_match_statuses(caster, requirements.get("actor_required_status_ids", []), requirements.get("actor_forbidden_status_ids", []))
		_match_statuses(receiver, requirements.get("target_required_status_ids", []), requirements.get("target_forbidden_status_ids", []))
		for effect: Dictionary in action.get("effects", []):
			_match_statuses(receiver, effect.get("targetRequiredStatusIds", []), effect.get("targetForbiddenStatusIds", []))
			if effect.get("operation") == "remove_status":
				_match_statuses(receiver, effect.get("removeStatusIds", []), [])
			if effect.get("operation") == "spread":
				_match_statuses(receiver, effect.get("spreadStatusIds", []), [])
	var cells := {}
	for y in SIZE.y:
		for x in SIZE.x:
			var cell := Vector2i(x, y)
			var blocked: bool = setup.get("wall", false) and cell == WALL and cell != position
			cells[Terrain.cell_key(cell)] = {"elevation": 0, "blocked": blocked,
				"terrain": 0, "tags": ["breakable_barrier"] if blocked else [], "group": ""}
	var state := {"turn": 1, "rngSeed": int(setup.get("seed", 21)), "units": {"caster": caster, "target": target},
		"log": [], "holds": {}, "grid": {"width": SIZE.x, "height": SIZE.y, "cells": cells, "focus": {}},
		"authoringActions": {Action: action, Wait: {"id": Wait, "name": "Ожидание", "target": "self", "effect": "damage", "range": 0, "delay": 100}}}
	var partner_id := str(action.get("partnerId", ""))
	if not partner_id.is_empty():
		var partner := EmberCombatUnitCatalog.definition(partner_id)
		if not partner.is_empty():
			partner.merge({"cell": CASTER + Vector2i.DOWN, "nextAt": 50.0, "actions": [Wait]}, true)
			state.units[partner_id] = partner
	if action.target == "cell":
		var aim: Vector2i = setup.get("aim", TARGET)
		for effect: Dictionary in action.get("effects", []):
			if effect.get("operation") == "activate_focus":
				state.grid.focus = {"cell": aim}
			if setup.get("conditions", true) and effect.get("operation") == "cell_patch":
				var tile: Dictionary = cells[Terrain.cell_key(aim)]
				tile["elevation"] = maxi(int(tile.elevation), -int(effect.get("elevationDelta", 0)))
				tile["blocked"] = tile.blocked or (effect.get("blockMode") == "open" and aim != position and aim != CASTER)
				for tag in effect.get("removeCellTags", []):
					if tag not in tile.tags: tile.tags.append(tag)
	if setup.get("conditions", true):
		for effect: Dictionary in action.get("effects", []):
			if effect.get("operation") == "spread":
				var tags: Array = cells[Terrain.cell_key(position)].tags
				for tag in effect.get("spreadCellTags", []):
					if tag not in tags: tags.append(tag)
	if setup.get("wet", false):
		cells[Terrain.cell_key(position)]["tags"].append("wet")
	return state


static func _match_statuses(unit: Dictionary, required: Variant, forbidden: Variant) -> void:
	for id in required:
		if StatusCatalog.resource(str(id)) != null: unit.statuses[id] = 2
	for id in forbidden:
		unit.statuses.erase(id)
