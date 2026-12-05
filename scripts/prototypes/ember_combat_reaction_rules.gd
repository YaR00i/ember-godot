extends RefCounted
## Selects and accounts for defense reactions inside a resolver action packet.

const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")


static func sources(unit: Dictionary, kind: String = "") -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id: String in unit.get("reactionState", {}):
		var rules := _rules(unit, id)
		if rules.is_empty() or (not kind.is_empty() and rules.kind != kind):
			continue
		rows.append(unit.reactionState[id].merged(rules).merged({"statusId": id, "ownerId": unit.id}))
	if rows.any(func(row: Dictionary) -> bool: return row.kind == "counter" and not row.has("abilityId")):
		rows = rows.filter(func(row: Dictionary) -> bool: return row.kind != "counter" or not row.has("abilityId"))
	rows.sort_custom(_has_priority)
	return rows


static func _rules(unit: Dictionary, id: String) -> Dictionary:
	var ability: Dictionary = unit.get("abilityReactions", {}).get(id, {})
	if not ability.is_empty():
		return ability
	return Status.definition(id).get("reaction", {}) if Status.has(unit, id) else {}


static func cover_sources(state: Dictionary, target: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for unit: Dictionary in state.get("units", {}).values():
		if unit.get("id") == target.get("id") or unit.get("team") != target.get("team"):
			continue
		for row in sources(unit, "cover"):
			if row.get("protectedId", "") == target.get("id", ""):
				rows.append(row)
	rows.sort_custom(_has_priority)
	return rows


static func _has_priority(left: Dictionary, right: Dictionary) -> bool:
	if left.priority != right.priority:
		return left.priority > right.priority
	if left.ownerId != right.ownerId:
		return left.ownerId < right.ownerId
	return left.statusId < right.statusId


static func unavailable(state: Dictionary, owner: Dictionary, other: Dictionary, row: Dictionary) -> String:
	if int(owner.get("hp", 0)) <= 0 or not owner.has("cell"):
		return "Защитник вне строя."
	var blocked := Status.reaction_block_reason(owner)
	if not blocked.is_empty():
		return blocked
	if row.kind == "cover":
		blocked = Status.movement_block_reason(owner)
		if blocked.is_empty():
			blocked = Status.action_block_reason(owner, {"requiresBodyControl": true})
		if not blocked.is_empty():
			return blocked
	if int(row.remaining) <= 0:
		return "Ответ уже использован до своего действия." if row.refreshOnTurn else "Заряды исчерпаны."
	if int(owner.get("mp", 0)) < int(row.mpCost):
		return "Недостаточно MP для реакции."
	if not other.has("cell") or Terrain.action_distance(state, owner.cell, other.cell) > int(row.range):
		return "Цель вне дальности реакции."
	return ""


static func absorb(state: Dictionary, resolved: Dictionary, unit: Dictionary, action: Dictionary, incoming: int) -> int:
	var remaining := incoming
	for row in sources(unit, "barrier"):
		if remaining == 0:
			break
		if not absorbs_action(row, action):
			continue
		var amount := mini(remaining, int(row.remaining))
		if amount <= 0:
			continue
		remaining -= amount
		spend(resolved, row, unit.id, amount, 0, "absorb", cause(state, resolved))
		add_feedback(resolved, "%s · барьер поглотил %d, осталось %d" % [unit.name, amount, int(row.remaining) - amount])
		if amount == int(row.remaining):
			var events: Array = resolved.get("combatEvents", [])
			events.append({"kind": "barrier_broken", "ownerId": unit.id,
				"actorId": resolved.get("actorId", ""), "shieldId": row.statusId, "cause": cause(state, resolved)})
			resolved["combatEvents"] = events
	return remaining


static func own_barrier_remaining(unit: Dictionary, packet: Dictionary = {}) -> bool:
	var id := str(unit.get("id", ""))
	var changes: Dictionary = packet.get("reactionStateChanges", {}).get(id, {})
	var removed: Array = packet.get("removeStatuses", {}).get(id, [])
	for row in sources(unit, "barrier"):
		if row.get("sourceId", "") != id or row.statusId in removed:
			continue
		if int(changes.get(row.statusId, {}).get("remaining", row.remaining)) > 0:
			return true
	return false


static func overheal_offer(target: Dictionary, value: int, rule: Dictionary, before_hp: int) -> Dictionary:
	if rule.is_empty() or before_hp <= 0:
		return {}
	var id := str(rule.statusId)
	var capacity := int(Status.definition(id).get("reaction", {}).get("capacity", 0))
	var excess := maxi(0, value - maxi(0, int(target.get("maxHp", 1)) - before_hp))
	var amount := mini(capacity, floori(float(excess * int(rule.percent)) / 100.0))
	if amount <= 0:
		return {}
	var current := int(target.get("reactionState", {}).get(id, {}).get("remaining", 0))
	var duration := int(rule.duration)
	var expires := Status.remaining(target.get("statuses", {}).get(id, 0))
	return {"remaining": maxi(current, amount), "duration": maxi(expires, duration),
		"improves": amount > current or duration > expires}


static func apply_overheal(
	packet: Dictionary, actor: Dictionary, target: Dictionary, rule: Dictionary, offer: Dictionary,
) -> void:
	if not offer.get("improves", false):
		return
	var status := str(rule.statusId)
	var id := str(target.id)
	var source := {"sourceId": str(actor.id), "sourceActionId": str(packet.get("actionId", ""))}
	if not Status.set_status(packet, id, status, int(offer.duration), target.get("statuses", {}), source):
		return
	packet.reactionStateChanges[id][status]["remaining"] = int(offer.remaining)
	add_feedback(packet, "%s · остаточный барьер %d HP" % [target.name, offer.remaining])


static func apply_events(state: Dictionary, packet: Dictionary) -> void:
	# Consume the recorded absorption events once, outside their production loop.
	# A triggered effect does not enter the attack resolver and cannot break a shield.
	for event: Dictionary in packet.get("combatEvents", []):
		var unit: Dictionary = state.units.get(event.ownerId, {})
		var source: Dictionary = state.units.get(event.actorId, {})
		if (unit.is_empty() or source.is_empty() or source.team == unit.team or event.ownerId not in packet.get("directDamageIds", [])
			or int(packet.get("damage", {}).get(unit.id, 0)) >= int(unit.hp)):
			continue
		var pending: Dictionary = packet.get("reactionStateChanges", {}).get(unit.id, {})
		for row in sources(unit, "event"):
			if row.event != event.kind or int(pending.get(row.statusId, {}).get("remaining", row.remaining)) <= 0:
				continue
			var metadata := {"sourceId": str(unit.id), "sourceActionId": str(packet.get("actionId", ""))}
			if Status.set_status(packet, str(unit.id), str(row.statusIdOnEvent),
					int(row.duration), unit.statuses, metadata):
				spend(packet, row, str(unit.id), 1, 0, str(event.kind), str(event.cause))
				add_feedback(packet, "%s · %s: %s" % [unit.name, row.sourceName, Status.display_name(row.statusIdOnEvent)])
				pending = packet.get("reactionStateChanges", {}).get(unit.id, {})


static func absorbs_action(row: Dictionary, action: Dictionary) -> bool:
	var filter: String = row.damageFilter
	var channel := "physical" if Damage.defense_stat(action) == "def" else "magical"
	if filter in ["physical", "magical"]:
		return filter == channel
	return filter == "all" or filter == action.get("element", "physical")


static func cause(state: Dictionary, action: Dictionary) -> String:
	return "%d:%s:%s" % [int(state.get("turn", 0)), str(action.get("actorId", "")), str(action.get("actionId", ""))]


static func add_feedback(packet: Dictionary, message: String, first := false) -> void:
	var lines: Array = packet.get("reactionFeedback", [])
	if first:
		lines.push_front(message)
	else:
		lines.append(message)
	packet["reactionFeedback"] = lines


static func spend(packet: Dictionary, source: Dictionary, target_id: String, amount: int, mp: int, phase: String, event: String) -> void:
	var owner: String = source.ownerId
	var status: String = source.statusId
	var changes: Dictionary = packet.get("reactionStateChanges", {})
	var slots: Dictionary = changes.get(owner, {})
	var remaining := int(source.remaining) - amount
	if remaining == 0 and not source.refreshOnTurn and not source.has("abilityId"):
		Status.remove_status(packet, owner, status, true)
	else:
		slots[status] = {"remaining": remaining, "sourceId": source.get("sourceId", ""),
			"sourceActionId": source.get("sourceActionId", ""), "sourceTurn": source.get("sourceTurn", 0),
			"protectedId": source.get("protectedId", "")}
		changes[owner] = slots
		packet["reactionStateChanges"] = changes
	var events: Array = packet.get("reactionEvents", [])
	var entry := {"phase": phase, "kind": source.kind, "ownerId": owner, "sourceId": source.get("sourceId", owner),
		"sourceActionId": source.get("sourceActionId", ""), "statusId": status, "targetId": target_id,
		"amount": amount, "mp": mp, "remaining": remaining, "cause": event}
	if source.has("abilityId"):
		entry["abilityId"] = source.abilityId
	if phase == "absorb":
		events.append(entry)
	else:
		events.push_front(entry)
	packet["reactionEvents"] = events


static func apply_state(unit: Dictionary, resolved: Dictionary, reset_on_turn := false) -> void:
	var slots: Dictionary = unit.get("reactionState", {}).duplicate()
	slots.merge(resolved.get("reactionStateChanges", {}).get(str(unit.id), {}), true)
	for id: String in slots.keys():
		var rules := _rules(unit, id)
		if rules.is_empty():
			slots.erase(id)
		elif reset_on_turn and rules.get("refreshOnTurn", false):
			slots[id] = slots[id].merged({"remaining": int(rules.capacity)}, true)
	if slots.is_empty():
		unit.erase("reactionState")
	else:
		unit["reactionState"] = slots
