extends RefCounted
## Internal pure rules for reusable effect steps and battlefield mutations.
## EmberCombatPrototype remains the only public preview/commit resolver.

const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const StatusRules := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const DamageRules := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Reactions := preload("res://scripts/prototypes/ember_combat_reaction_rules.gd")
const INVALID_CELL := Vector2i(-999999, -999999)

enum Impact { PRESET = 1, SOAK = 2, QUENCH = 4, CHILL = 8, CONDUCT = 16, HEAT = 32, IGNITE = 64 }
const ALL_IMPACTS := 127
const PRESET_IMPACTS := {
	"douse": Impact.SOAK | Impact.QUENCH,
	"chill": Impact.CHILL,
	"freeze_surface": Impact.CHILL,
	"spark": Impact.CONDUCT,
	"kindle": Impact.HEAT | Impact.IGNITE,
	"ignite_leaves": Impact.HEAT | Impact.IGNITE,
	"quench_leaves": Impact.QUENCH,
}


static func impacts(action: Dictionary) -> int:
	var mask := int(action.get("elementalImpacts", Impact.PRESET))
	if mask == Impact.PRESET:
		return PRESET_IMPACTS.get(action.get("effect", ""), 0)
	return mask


static func has_impact(action: Dictionary, impact: int) -> bool:
	return (impacts(action) & impact) != 0


static func surface_reaction_kind(state: Dictionary, action: Dictionary, cell: Vector2i, soak_contact := false) -> String:
	var mask := impacts(action)
	if mask == 0 or not _grid_inside(state, cell):
		return ""
	var tile := Terrain.cell_definition(state, cell)
	if tile.get("blocked", true):
		return ""
	var tags: Array = tile.get("tags", [])
	if (mask & Impact.HEAT) and "frozen" in tags:
		return "thaw"
	if (mask & Impact.CHILL) and "wet" in tags:
		return "freeze"
	if (mask & Impact.IGNITE) and "oil" in tags:
		return "ignite_oil"
	if (mask & Impact.IGNITE) and "dry_leaves" in tags:
		return "ignite_leaves"
	if (mask & Impact.QUENCH) and burning_surface(tags):
		return "quench_oil" if "burning_oil" in tags else "quench_leaves"
	if soak_contact and (mask & Impact.SOAK) and "wet" not in tags and "frozen" not in tags:
		return "soak"
	return ""


static func surface_reaction(state: Dictionary, action: Dictionary, cell: Vector2i, soak_contact := false) -> Dictionary:
	var kind := surface_reaction_kind(state, action, cell, soak_contact)
	var label: String
	var source: String
	var output: String
	var linked := true
	match kind:
		"thaw":
			label = "Лёд тает, образуется проводящая лужа"
			source = "frozen"
			output = "wet"
		"freeze":
			label = "Мокрая поверхность замерзает"
			source = "wet"
			output = "frozen"
		"ignite_oil":
			label = "Масло загорится"
			source = "oil"
			output = "burning_oil"
		"ignite_leaves":
			label = "Листья загорятся"
			source = "dry_leaves"
			output = "burning_leaves"
			linked = false
		"quench_oil", "quench_leaves":
			source = "burning_oil" if kind == "quench_oil" else "burning_leaves"
			label = "Горящее масло погаснет" if kind == "quench_oil" else "Огонь погаснет"
			output = "wet"
			linked = kind == "quench_oil" or str(Terrain.cell_definition(state, cell).get("group", "")).begins_with("painted_burning_leaves_")
		"soak":
			label = "Намокание поверхности"
			source = "oil"
			output = "wet"
			linked = false
		_:
			return {}
	var cells: Array[Vector2i] = [cell]
	if linked:
		cells = linked_surface_cells(state, cell, source)
	return {"kind": kind, "label": label, "cells": cells, "add": output, "remove": source}


static func apply_surface_reaction(state: Dictionary, result: Dictionary, reaction: Dictionary) -> void:
	if reaction.is_empty():
		return
	for cell: Vector2i in reaction.cells:
		set_cell_tags(state, result, cell, [reaction.add], [reaction.remove])
	if str(result.get("reaction", "")).is_empty() or reaction.kind == "ignite_oil":
		result["reaction"] = reaction.label


static func supports_enemy_consumable(item: Dictionary, action: Dictionary) -> bool:
	if item.get("kind") != "consumable" or item.get("useIn") != "arena" \
			or int(item.get("hpRestore", 0)) > 0 or int(item.get("mpRestore", 0)) > 0 or int(item.get("reviveHp", 0)) > 0 \
			or action.get("target") != "cell" or action.get("effect") != "effect_chain" \
			or not str(action.get("partnerId", "")).is_empty():
		return false
	for effect: Dictionary in action.get("effects", []):
		var tags: Array = effect.get("addCellTags", [])
		if effect.get("operation") == "cell_patch" and ("wet" in tags or "oil" in tags):
			return true
	return false


static func set_push(
	state: Dictionary,
	resolved: Dictionary,
	actor: Dictionary,
	target: Dictionary,
	force: int,
) -> void:
	if force <= int(target.get("pushResistance", 0)):
		(resolved.get("notes", []) as Array).append("Устойчивость цели блокирует отбрасывание.")
		return
	if target.get("abilityConditions", {}).get("anchorWhileShielded", false) and Reactions.own_barrier_remaining(target):
		var pending: Dictionary = resolved.get("conditionalPushes", {})
		pending[str(target.id)] = {"cell": actor.get("cell", INVALID_CELL), "zone": actor.get("zone", 0)}
		resolved["conditionalPushes"] = pending
		return
	apply_push(state, resolved, actor, target)


static func apply_push(state: Dictionary, resolved: Dictionary, actor: Dictionary, target: Dictionary) -> void:
	if state.has("grid") and actor.has("cell") and target.has("cell"):
		var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
		var path := _push_path(state, actor.cell, target_cell, not target.has("worldItemId"))
		if path.size() > 1:
			var target_id := str(target.get("id", ""))
			var moves: Dictionary = resolved.get("moves", {})
			moves[target_id] = path[-1]
			resolved["moves"] = moves
			if path.size() > 2:
				var slides: Dictionary = resolved.get("iceSlides", {})
				slides[target_id] = path
				resolved["iceSlides"] = slides
			var fall := Terrain.path_fall_damage(state, path)
			if fall > 0:
				DamageRules.add_damage(resolved, target_id, fall)
				resolved["fallDamage"] = int(resolved.get("fallDamage", 0)) + fall
				(resolved.get("notes", []) as Array).append(
					"Столкновение с края наносит %d HP." % fall
				)
		return
	var actor_zone := int(actor.get("zone", 0))
	var target_zone := int(target.get("zone", 0))
	var direction := 1 if target_zone >= actor_zone else -1
	var zone_count := maxi(1, (state.get("zones", []) as Array).size())
	var destination := clampi(target_zone + direction, 0, zone_count - 1)
	if destination != target_zone:
		var moves: Dictionary = resolved.get("moves", {})
		moves[str(target.get("id", ""))] = destination
		resolved["moves"] = moves


static func push_destination(state: Dictionary, actor_cell: Vector2i, target_cell: Vector2i) -> Vector2i:
	var path := _push_path(state, actor_cell, target_cell, false)
	return path[-1] if path.size() > 1 else INVALID_CELL


static func ice_push_length(state: Dictionary, actor_cell: Vector2i, target: Dictionary, force: int) -> int:
	if force <= int(target.get("pushResistance", 0)) or target.has("worldItemId") or not target.has("cell"):
		return 0
	var path := _push_path(state, actor_cell, target.cell, true, true)
	return maxi(0, path.size() - 2)


static func _push_path(
	state: Dictionary, actor_cell: Vector2i, target_cell: Vector2i, slide_on_ice: bool, only_ice := false,
) -> Array[Vector2i]:
	var delta := target_cell - actor_cell
	var direction := Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y) and delta.x != 0:
		direction.x = signi(delta.x)
	elif delta.y != 0:
		direction.y = signi(delta.y)
	var path: Array[Vector2i] = [target_cell]
	if direction == Vector2i.ZERO:
		return path
	var entry := target_cell + direction
	var on_ice := slide_on_ice and Terrain.is_ice(state, entry)
	if only_ice and not on_ice:
		return path
	if not _grid_inside(state, entry) or _grid_cell_definition(state, entry).get("blocked", true) \
			or not Terrain.can_force_move(state, target_cell, entry) or not _grid_occupant(state, entry).is_empty():
		return path
	if on_ice:
		path.append_array(Terrain.ice_run(state, entry, direction,
			func(cell: Vector2i) -> bool: return _grid_occupant(state, cell).is_empty()))
	else:
		path.append(entry)
	return path


static func shares_conduction_area(state: Dictionary, first: Dictionary, second: Dictionary) -> bool:
	if state.has("grid") and first.has("cell") and second.has("cell"):
		var first_cell: Vector2i = first.cell
		var second_cell: Vector2i = second.cell
		var first_tile := _grid_cell_definition(state, first_cell)
		var second_tile := _grid_cell_definition(state, second_cell)
		var first_group := str(first_tile.get("group", ""))
		var second_group := str(second_tile.get("group", ""))
		if not first_group.is_empty() and first_group == second_group:
			return true
		return "wet" in first_tile.get("tags", []) and "wet" in second_tile.get("tags", []) \
			and second_cell in linked_surface_cells(state, first_cell)
	return int(first.get("zone", -1)) == int(second.get("zone", -2))


static func field_power_bonus(state: Dictionary, actor: Dictionary, element: String) -> int:
	if element != "fire" or not state.has("grid") or not actor.has("cell"):
		return 0
	var grid: Dictionary = state.get("grid", {})
	var focus: Dictionary = grid.get("focus", {})
	if str(focus.get("effect", "")) != "fire_power":
		return 0
	var focus_group := str(_grid_cell_definition(
		state, focus.get("cell", Vector2i(-1, -1))
	).get("group", ""))
	var actor_group := str(_grid_cell_definition(
		state, actor.get("cell", Vector2i(-1, -1))
	).get("group", ""))
	if focus_group.is_empty() or focus_group != actor_group:
		return 0
	return maxi(0, int(focus.get("bonus", 0)))


static func linked_surface_cells(state: Dictionary, origin: Vector2i, surface := "") -> Array[Vector2i]:
	if surface.is_empty():
		var tags: Array = _grid_cell_definition(state, origin).get("tags", [])
		for tag in ["wet", "frozen", "oil", "burning_oil"]:
			if tag in tags:
				surface = tag
				break
	var cells: Dictionary = state.get("grid", {}).get("cells", {})
	var affected: Array[Vector2i] = [origin]
	var visited := {origin: true}
	var visited_groups := {}
	var index := 0
	while index < affected.size():
		var cell := affected[index]
		index += 1
		var tile := _grid_cell_definition(state, cell)
		var group := str(tile.get("group", ""))
		if not group.is_empty() and not visited_groups.has(group):
			visited_groups[group] = true
			for key: String in cells:
				if str(cells[key].get("group", "")) != group:
					continue
				var parts := key.split(":")
				if parts.size() != 2:
					continue
				var member := Vector2i(int(parts[0]), int(parts[1]))
				if visited.has(member):
					continue
				var member_tile := _grid_cell_definition(state, member)
				if not surface.is_empty() and (member_tile.get("blocked", true) or surface not in member_tile.get("tags", [])):
					continue
				visited[member] = true
				affected.append(member)
		if surface in ["", "burning_leaves"] or tile.get("blocked", true):
			continue
		# Dynamic surface joins neighboring cells on the same level.
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + direction
			if visited.has(next) or Terrain.world_edge_blocked(state, cell, next):
				continue
			var neighbor := _grid_cell_definition(state, next)
			if neighbor.get("blocked", true) or surface not in neighbor.get("tags", []) \
					or int(neighbor.get("elevation", 0)) != int(tile.get("elevation", 0)):
				continue
			visited[next] = true
			affected.append(next)
	return affected


static func set_cell_tags(
	state: Dictionary,
	resolved: Dictionary,
	cell: Vector2i,
	add_tags: Array[String],
	remove_tags: Array[String],
) -> void:
	var changes: Dictionary = resolved.get("cellChanges", {})
	var key := Terrain.cell_key(cell)
	var patch: Dictionary = (changes.get(key, {}) as Dictionary).duplicate(true)
	var tags: Array[String] = []
	var source_tags: Array = patch.get("tags", _grid_cell_definition(state, cell).get("tags", []))
	for raw_tag in source_tags:
		var tag := str(raw_tag)
		if tag not in remove_tags and tag not in tags:
			tags.append(tag)
	for tag in add_tags:
		if tag not in tags:
			tags.append(tag)
	patch["cell"] = cell
	patch["tags"] = tags
	changes[key] = patch
	resolved["cellChanges"] = changes


static func burning_surface(tags: Array) -> bool:
	return "burning_leaves" in tags or "burning_oil" in tags


static func thaw_surface(state: Dictionary, resolved: Dictionary, cell: Vector2i) -> bool:
	var reaction := surface_reaction(state, {"elementalImpacts": Impact.HEAT}, cell)
	if reaction.is_empty():
		return false
	apply_surface_reaction(state, resolved, reaction)
	return true


static func target_conditions_met(effect: Dictionary, target: Dictionary) -> bool:
	return target_condition_reason(effect, target, false).is_empty()


static func target_condition_reason(effect: Dictionary, target: Dictionary, explain := true) -> String:
	# One predicate owner. The resolver needs only a cheap nonempty sentinel on
	# failure; player intent additionally resolves authored status names.
	var required: Array = effect.get("targetRequiredStatusIds", [])
	var forbidden: Array = effect.get("targetForbiddenStatusIds", [])
	if required.is_empty() and forbidden.is_empty(): return ""
	if target.is_empty(): return "на клетке нет бойца" if explain else "missing_target"
	for id in required:
		if not StatusRules.has(target, str(id)):
			return "нет статуса «%s»" % StatusRules.display_name(str(id)) if explain else "missing_required"
	for id in forbidden:
		if StatusRules.has(target, str(id)):
			return "есть запрещённый статус «%s»" % StatusRules.display_name(str(id)) if explain else "has_forbidden"
	return ""


static func conditional_intent(action: Dictionary, target: Dictionary, target_chosen: bool) -> String:
	# Read only the pre-effect target. Never inspect preview, rolls or outcome.
	var lines := PackedStringArray()
	for effect in action.get("effects", []):
		if effect.get("targetRequiredStatusIds", []).is_empty() and effect.get("targetForbiddenStatusIds", []).is_empty(): continue
		if not target_chosen: return "Условные эффекты: выберите цель для проверки."
		var reason := target_condition_reason(effect, target)
		lines.append("• %s: %s." % [str(effect.get("name", "Эффект")), "условия выполнены" if reason.is_empty() else "пропустится — " + reason])
	if lines.is_empty(): return ""
	return "Эффекты по статусам до приёма:\n" + "\n".join(lines) + "\nЭффекты зависят от попадания и устойчивости."


static func conditions_hash(action: Dictionary) -> int:
	var rules: Array = []
	for effect in action.get("effects", []):
		rules.append([effect.get("id", ""), effect.get("targetRequiredStatusIds", []),
			effect.get("targetForbiddenStatusIds", []), effect.get("statusId", ""),
			effect.get("statusDuration", 0), effect.get("removeStatusKind", ""), effect.get("removeStatusIds", [])])
	return hash([impacts(action), action.get("attackChannel", "legacy"), bool(action.get("requiresCasting", false)), rules])


static func _removable_statuses(effect: Dictionary, target: Dictionary, resolved: Dictionary = {}) -> Array[String]:
	var unit_id := str(target.get("id", ""))
	var kind := str(effect.get("removeStatusKind", ""))
	var ids: Array = target.get("statuses", {}).keys()
	for id in resolved.get("setStatuses", {}).get(unit_id, {}):
		if id not in ids:
			ids.append(id)
	ids.sort()
	var result: Array[String] = []
	for raw_id in ids:
		var id := str(raw_id)
		if id in resolved.get("removeStatuses", {}).get(unit_id, []):
			continue
		if kind.is_empty() and id not in effect.get("removeStatusIds", []):
			continue
		if not kind.is_empty() and StatusRules.definition(id).get("kind") != kind:
			continue
		result.append(id)
	return result


static func status_intent(action: Dictionary, target: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for effect in action.get("effects", []):
		if not target_conditions_met(effect, target):
			continue
		match effect.get("operation", ""):
			"apply_status":
				var id := str(effect.get("statusId", ""))
				var turns := StatusRules.adjusted_duration(target, id, int(effect.get("statusDuration", 0)))
				var label := StatusRules.display_name(id)
				var control := StatusRules.control_rejection(target.get("statuses", {}), {}, id, target.get("controlRelief", false))
				if not control.is_empty():
					lines.append(control)
				elif not target.is_empty() and turns == 0:
					lines.append("Устойчивость блокирует · " + label)
				else:
					lines.append("%s · %d х." % [label, turns])
			"remove_status":
				for id in _removable_statuses(effect, target):
					lines.append("Снять · " + StatusRules.display_name(id))
	return lines


static func _has_base_effect(action: Dictionary, state: Dictionary) -> bool:
	if str(action.get("element", "")) == "fire" and field_power_bonus(state, _unit_definition(state, _current_unit_id(state)), "fire") > 0: return true
	return str(action.get("effect", "damage")) != "effect_chain" or int(action.get("power", 0)) > 0 or action.get("effects", []).is_empty()


static func effect_steps_apply_to_cell(state: Dictionary, action: Dictionary, cell: Vector2i) -> bool:
	var effects: Array = action.get("effects", [])
	if effects.is_empty() or not _grid_inside(state, cell):
		return false
	var definition := _grid_cell_definition(state, cell)
	var occupant_id := _grid_occupant(state, cell)
	var target: Dictionary = (state.get("units", {}) as Dictionary).get(occupant_id, {})
	var active := false
	for raw_effect in effects:
		var effect := raw_effect as Dictionary
		if not target_conditions_met(effect, target): continue
		active = true
		match str(effect.get("operation", "")):
			"apply_status", "push":
				if occupant_id.is_empty():
					return false
			"remove_status":
				if occupant_id.is_empty() or _removable_statuses(effect, target).is_empty():
					return false
			"cell_patch":
				if not _cell_patch_available(state, cell, effect, definition, occupant_id):
					return false
			"spread":
				if not _spread_source_available(state, cell, effect):
					return false
			"move_actor":
				var actor := _unit_definition(state, _current_unit_id(state))
				var actor_cell: Vector2i = actor.get("cell", INVALID_CELL)
				if (
					bool(definition.get("blocked", false))
					or not occupant_id.is_empty()
					or _is_grid_focus_cell(state, cell)
					or cell == actor_cell
					or absi(int(definition.get("elevation", 0)) - int(_grid_cell_definition(state, actor_cell).get("elevation", 0))) > int(effect.get("moveMaxHeightDelta", 0))
				):
					return false
			"activate_focus":
				if not _is_grid_focus_cell(state, cell) or "activated" in definition.get("tags", []):
					return false
	return active or (not occupant_id.is_empty() and _has_base_effect(action, state))


static func _cell_patch_available(state: Dictionary, cell: Vector2i, effect: Dictionary, definition: Dictionary, occupant_id: String) -> bool:
	if _is_grid_focus_cell(state, cell):
		return false
	if "oil" in effect.get("addCellTags", []):
		var tags: Array = definition.get("tags", [])
		if definition.get("blocked", false) or "wet" in tags or "frozen" in tags or "oil" in tags or burning_surface(tags):
			return false
	var block_mode := str(effect.get("blockMode", "keep"))
	if block_mode == "block" and (bool(definition.get("blocked", false)) or not occupant_id.is_empty()):
		return false
	if block_mode == "open" and not bool(definition.get("blocked", false)):
		return false
	var next_elevation := int(definition.get("elevation", 0)) + int(effect.get("elevationDelta", 0))
	return next_elevation >= 0 and next_elevation <= 16


static func apply_authored_effects(
	state: Dictionary,
	resolved: Dictionary,
	actor: Dictionary,
	target: Dictionary,
	action: Dictionary,
	target_cell: Vector2i,
	area_contact := false,
) -> void:
	var cell := target_cell
	if cell == INVALID_CELL and not target.is_empty():
		cell = target.get("cell", INVALID_CELL)
	for raw_effect in action.get("effects", []):
		var effect := raw_effect as Dictionary
		var effect_name := str(effect.get("name", effect.get("id", "Эффект")))
		if not target_conditions_met(effect, target):
			(resolved.get("notes", []) as Array).append("%s: условия статусов цели не выполнены, эффект пропущен." % effect_name)
			continue
		match str(effect.get("operation", "")):
			"apply_status":
				var recipient := actor if effect.get("statusOnActor", false) else target
				if not recipient.is_empty():
					var id := str(effect.get("statusId", ""))
					var source := {"sourceId": str(actor.get("id", "")), "sourceActionId": str(action.get("id", "")),
						"protectedId": str(target.get("id", "")), "sourceTurn": int(state.get("turn", 0))}
					if StatusRules.set_hostile_status(resolved, recipient, id, int(effect.get("statusDuration", 0)), source):
						StatusRules.add_feedback(resolved, "Наложено · " + StatusRules.display_name(id))
				continue
			"remove_status":
				if not target.is_empty():
					for id in _removable_statuses(effect, target, resolved):
						StatusRules.remove_status(resolved, str(target.get("id", "")), id, true)
						StatusRules.add_feedback(resolved, "Снято · " + StatusRules.display_name(id))
				continue
			"push":
				if not target.is_empty():
					set_push(state, resolved, actor, target, int(effect.get("force", 0)))
			"cell_patch":
				if (area_contact or impacts(action) != 0) and not _cell_patch_available(state, cell, effect, _grid_cell_definition(state, cell), _grid_occupant(state, cell)):
					continue
				_apply_cell_patch_effect(state, resolved, cell, effect)
			"spread":
				_apply_spread_effect(state, resolved, cell, effect)
			"restore_hp":
				if not target.is_empty():
					var target_id := str(target.get("id", ""))
					var before := int(resolved.get("restoreHp", {}).get(target_id, target.get("hp", 0)))
					var amount := int(effect.get("restoreHpAmount", 0))
					var healed := mini(int(target.get("maxHp", 1)), before + amount)
					(resolved["restoreHp"] as Dictionary)[target_id] = healed
					var rule: Dictionary = action.get("overhealBarrier", {})
					Reactions.apply_overheal(resolved, actor, target, rule, Reactions.overheal_offer(target, amount, rule, before))
			"move_actor":
				_apply_actor_move_effect(state, resolved, actor, cell, str(effect.get("movementKind", "jump")))
			"activate_focus":
				set_cell_tags(state, resolved, cell, ["activated"], [])
				(resolved.get("notes", []) as Array).append("Узел %s активирован дистанционно." % _cell_label(cell))
		if str(resolved.get("reaction", "")).is_empty():
			resolved["reaction"] = effect_name


static func authored_effects_allow_unit_target(action: Dictionary, target: Dictionary, state: Dictionary = {}) -> bool:
	var active := false
	for raw_effect in action.get("effects", []):
		var effect := raw_effect as Dictionary
		if not target_conditions_met(effect, target): continue
		if (
			effect.get("operation", "") == "remove_status"
			and not str(effect.get("removeStatusKind", "")).is_empty()
			and _removable_statuses(effect, target).is_empty()
		):
			continue
		active = true
		if str(effect.get("operation", "")) == "restore_hp" and int(target.get("hp", 0)) >= int(target.get("maxHp", 1)):
			var offer := Reactions.overheal_offer(target, int(effect.get("restoreHpAmount", 0)),
				action.get("overhealBarrier", {}), int(target.get("hp", 0)))
			return offer.get("improves", false)
	return active or _has_base_effect(action, state)


static func _apply_actor_move_effect(state: Dictionary, resolved: Dictionary, actor: Dictionary, destination: Vector2i, kind: String) -> void:
	if destination == INVALID_CELL:
		return
	var actor_id := str(actor.get("id", ""))
	var origin: Vector2i = actor.get("cell", INVALID_CELL)
	var moves: Dictionary = resolved.get("moves", {})
	moves[actor_id] = destination
	resolved["moves"] = moves
	resolved["movementPath"] = [origin, destination]
	resolved["actorRelocationKind"] = kind
	var fall := 0 if kind == "teleport" else Terrain.fall_damage(state, origin, destination)
	if fall > 0:
		DamageRules.add_fixed_damage(resolved, actor_id, fall)
		resolved["fallDamage"] = int(resolved.get("fallDamage", 0)) + fall
		(resolved.get("notes", []) as Array).append("Приземление ниже наносит %d HP." % fall)


static func _apply_cell_patch_effect(state: Dictionary, resolved: Dictionary, cell: Vector2i, effect: Dictionary) -> void:
	if cell == INVALID_CELL or not _grid_inside(state, cell):
		return
	var changes: Dictionary = resolved.get("cellChanges", {})
	var key := Terrain.cell_key(cell)
	var patch: Dictionary = (changes.get(key, {}) as Dictionary).duplicate(true)
	var definition := _grid_cell_definition(state, cell)
	patch["cell"] = cell
	var elevation_delta := int(effect.get("elevationDelta", 0))
	if elevation_delta != 0:
		patch["elevation"] = clampi(int(patch.get("elevation", definition.get("elevation", 0))) + elevation_delta, 0, 16)
	var block_mode := str(effect.get("blockMode", "keep"))
	if block_mode != "keep":
		patch["blocked"] = block_mode == "block"
	var tags: Array[String] = []
	for raw_tag in patch.get("tags", definition.get("tags", [])):
		var tag := str(raw_tag)
		if tag not in effect.get("removeCellTags", []) and tag not in tags:
			tags.append(tag)
	for raw_tag in effect.get("addCellTags", []):
		var tag := str(raw_tag)
		if tag not in tags:
			tags.append(tag)
	if not effect.get("addCellTags", []).is_empty() or not effect.get("removeCellTags", []).is_empty():
		patch["tags"] = tags
	changes[key] = patch
	resolved["cellChanges"] = changes
	(resolved.get("notes", []) as Array).append("%s изменяет клетку %s до конца боя." % [str(effect.get("name", "Эффект земли")), _cell_label(cell)])


static func _apply_spread_effect(state: Dictionary, resolved: Dictionary, source_cell: Vector2i, effect: Dictionary) -> void:
	if source_cell == INVALID_CELL or not _grid_inside(state, source_cell):
		return
	var source_statuses := _spread_source_statuses(state, resolved, source_cell, effect)
	var source_tags := _spread_source_tags(state, resolved, source_cell, effect)
	if source_statuses.is_empty() and source_tags.is_empty():
		return
	var radius := maxi(1, int(effect.get("spreadRadius", 1)))
	var affected_cells := 0
	var affected_units := 0
	var grid: Dictionary = state.get("grid", {})
	for y in int(grid.get("height", 0)):
		for x in int(grid.get("width", 0)):
			var cell := Vector2i(x, y)
			if cell == source_cell or Terrain.action_distance(state, source_cell, cell) > radius:
				continue
			if bool(effect.get("spreadToCells", true)) and not source_tags.is_empty() and not bool(_grid_cell_definition(state, cell).get("blocked", false)):
				set_cell_tags(state, resolved, cell, source_tags, [])
				affected_cells += 1
			if not bool(effect.get("spreadToUnits", true)):
				continue
			var target_id := _grid_occupant(state, cell)
			if target_id.is_empty():
				continue
			var target := _unit_definition(state, target_id)
			for status_id in source_statuses:
				var duration := _spread_source_duration(state, resolved, source_cell, status_id, int(effect.get("spreadStatusDuration", 2)))
				if StatusRules.duration_after_preview(state, resolved, target_id, status_id) >= duration:
					continue
				if StatusRules.set_hostile_status(resolved, target, status_id, duration):
					affected_units += 1
	(resolved.get("notes", []) as Array).append("Ветер распространяет стихию: %d клеток, %d наложений на бойцов." % [affected_cells, affected_units])


static func _spread_source_available(state: Dictionary, cell: Vector2i, effect: Dictionary) -> bool:
	return not _spread_source_statuses(state, {}, cell, effect).is_empty() or not _spread_source_tags(state, {}, cell, effect).is_empty()


static func _spread_source_statuses(state: Dictionary, resolved: Dictionary, cell: Vector2i, effect: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var occupant_id := _grid_occupant(state, cell)
	if occupant_id.is_empty():
		return result
	for raw_status in effect.get("spreadStatusIds", []):
		var status_id := str(raw_status)
		if StatusRules.duration_after_preview(state, resolved, occupant_id, status_id) > 0:
			result.append(status_id)
	return result


static func _spread_source_tags(state: Dictionary, resolved: Dictionary, cell: Vector2i, effect: Dictionary) -> Array[String]:
	var current: Array = _grid_cell_definition(state, cell).get("tags", [])
	var patch: Dictionary = (resolved.get("cellChanges", {}) as Dictionary).get(Terrain.cell_key(cell), {})
	var tags: Array = patch.get("tags", current)
	var result: Array[String] = []
	for raw_tag in effect.get("spreadCellTags", []):
		var tag := str(raw_tag)
		if tag in tags:
			result.append(tag)
	return result


static func _spread_source_duration(state: Dictionary, resolved: Dictionary, cell: Vector2i, status_id: String, fallback: int) -> int:
	var occupant_id := _grid_occupant(state, cell)
	var copied := StatusRules.duration_after_preview(state, resolved, occupant_id, status_id) if not occupant_id.is_empty() else 0
	return maxi(1, copied if copied > 0 else fallback)


static func _unit_definition(state: Dictionary, unit_id: String) -> Dictionary:
	return ((state.get("units", {}) as Dictionary).get(unit_id, {}) as Dictionary).duplicate(true)


static func _current_unit_id(state: Dictionary) -> String:
	var best_id := ""
	var best_at := INF
	var holds: Dictionary = state.get("holds", {})
	var held_ids: Array = holds.values()
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		var unit := _unit_definition(state, unit_id)
		if int(unit.get("hp", 0)) <= 0 or unit_id in held_ids:
			continue
		var next_at := float(unit.get("nextAt", 0.0))
		if next_at < best_at or (is_equal_approx(next_at, best_at) and unit_id < best_id):
			best_at = next_at
			best_id = unit_id
	return best_id


static func _grid_cell_definition(state: Dictionary, cell: Vector2i) -> Dictionary:
	return Terrain.cell_definition(state, cell)


static func _grid_inside(state: Dictionary, cell: Vector2i) -> bool:
	var grid: Dictionary = state.get("grid", {})
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(grid.get("width", 0)) and cell.y < int(grid.get("height", 0))


static func _grid_occupant(state: Dictionary, cell: Vector2i) -> String:
	for raw_id in state.get("units", {}):
		var unit := _unit_definition(state, str(raw_id))
		if int(unit.get("hp", 0)) > 0 and unit.get("cell", Vector2i(-1, -1)) == cell:
			return str(raw_id)
	return ""


static func _is_grid_focus_cell(state: Dictionary, cell: Vector2i) -> bool:
	return ((state.get("grid", {}) as Dictionary).get("focus", {}) as Dictionary).get("cell", INVALID_CELL) == cell


static func _cell_label(cell: Vector2i) -> String:
	return "%s%d" % [String.chr(65 + cell.x), cell.y + 1]
