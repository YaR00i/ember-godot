extends RefCounted
## Pure status-state rules used by the single combat resolver. Authored names,
## kind and visuals come from StatusCatalog; battle snapshots remain dictionaries.

const StatusCatalog := preload("res://scripts/prototypes/ember_combat_status_catalog.gd")
const IMMUNE := -1
const MOVE_POINTS_PER_STEP := 2


static func definition(status_id: String) -> Dictionary:
	var authored := StatusCatalog.definition(status_id)
	return authored if not authored.is_empty() else {
		"id": status_id,
		"name": status_id,
		"kind": "debuff",
		"icon": "●",
		"color": Color.WHITE,
	}


static func display_name(status_id: String) -> String:
	return str(definition(status_id).get("name", status_id))


static func has(unit: Dictionary, status_id: String) -> bool:
	return remaining((unit.get("statuses", {}) as Dictionary).get(status_id, 0)) > 0


static func durations(raw: Variant) -> Array[int]:
	var result: Array[int] = []
	if raw is Array:
		for value in raw:
			if typeof(value) == TYPE_INT and value > 0: result.append(value)
	elif typeof(raw) == TYPE_INT and raw > 0: result.append(raw)
	return result

static func remaining(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT: return maxi(0, raw)
	var result := 0
	if raw is Array:
		for value in raw:
			if typeof(value) == TYPE_INT: result = maxi(result, value)
	return result

static func count(unit: Dictionary, status_id: String) -> int:
	var raw: Variant = unit.get("statuses", {}).get(status_id, 0)
	if typeof(raw) == TYPE_INT: return 1 if raw > 0 else 0
	var result := 0
	if raw is Array:
		for value in raw:
			if typeof(value) == TYPE_INT and value > 0: result += 1
	return result

static func timer_text(raw: Variant) -> String:
	var values := durations(raw)
	if values.is_empty(): return ""
	if not raw is Array: return str(values[0])
	var labels := PackedStringArray()
	for value in values: labels.append(str(value))
	return "×%d · ходы %s" % [values.size(), "/".join(labels)]

static func set_status(
	resolved: Dictionary,
	unit_id: String,
	status_id: String,
	duration: int,
	current: Dictionary = {},
	source: Dictionary = {},
	protected := false,
) -> bool:
	var authored := StatusCatalog.resource(status_id)
	var errors: Array = authored.call("validation_errors") if authored != null else ["Статус отсутствует в каталоге."]
	if not errors.is_empty():
		resolved["ok"] = false
		resolved["error"] = "Статус %s: %s" % [status_id, " ".join(errors)]
		return false
	var all_statuses: Dictionary = resolved.get("setStatuses", {})
	var statuses: Dictionary = all_statuses.get(unit_id, {})
	var pending := statuses.has(status_id)
	var removed: Array = (resolved.get("removeStatuses", {}) as Dictionary).get(unit_id, [])
	var previous: Variant = statuses.get(status_id, current.get(status_id, 0)) if status_id not in removed else 0
	var existing := remaining(previous)
	var incoming := duration_for(status_id, duration)
	var rules := definition(status_id)
	var control_reason := control_rejection(current, statuses, status_id, protected)
	if not control_reason.is_empty():
		add_feedback(resolved, control_reason)
		return false
	if int(rules.get("maxStacks", 1)) == 1 and existing > 0 and rules.get("reapply", "") == "ignore":
		return false
	var group := str(rules.get("exclusiveGroup", ""))
	if not group.is_empty():
		for other in current.keys() + statuses.keys():
			if other != status_id and definition(str(other)).get("exclusiveGroup", "") == group:
				statuses.erase(other)
				remove_status(resolved, unit_id, str(other), true)
	if int(rules.get("maxStacks", 1)) > 1:
		var doses := durations(previous)
		if doses.size() < int(rules.maxStacks): doses.append(incoming)
		else:
			var earliest := doses.find(doses.min())
			doses[earliest] = incoming
		statuses[status_id] = doses
	else:
		var next := incoming
		match str(rules.get("reapply", "refresh")):
			"refresh": next = maxi(existing, incoming) if pending else incoming
			"keep_longest": next = maxi(existing, incoming)
			"extend": next = mini(int(rules.get("maxDuration", 12)), existing + incoming)
		statuses[status_id] = maxi(1, next)
	all_statuses[unit_id] = statuses
	resolved["setStatuses"] = all_statuses
	var removals: Array = resolved.get("removeStatuses", {}).get(unit_id, [])
	removals.erase(status_id)
	var reaction: Dictionary = rules.get("reaction", {})
	if not reaction.is_empty():
		var changes: Dictionary = resolved.get("reactionStateChanges", {})
		var slots: Dictionary = changes.get(unit_id, {})
		slots[status_id] = source.merged({"remaining": int(reaction.capacity)}, true)
		changes[unit_id] = slots
		resolved["reactionStateChanges"] = changes
	return true


static func set_hostile_status(
	resolved: Dictionary,
	target: Dictionary,
	status_id: String,
	duration: int,
	source: Dictionary = {},
) -> bool:
	var resistance := int(target.get("statusResistances", {}).get(status_id, 0))
	var applied_duration := adjusted_duration(target, status_id, duration)
	if resistance != 0:
		var observations: Dictionary = resolved.get("statusResistanceContacts", {})
		var contacts: Dictionary = observations.get(str(target.get("id", "")), {})
		contacts[status_id] = resistance
		observations[str(target.get("id", ""))] = contacts
		resolved["statusResistanceContacts"] = observations
	if applied_duration <= 0:
		(resolved.get("notes", []) as Array).append(
			"Иммунитет: %s." % display_name(status_id) if resistance == IMMUNE
			else "Устойчивость цели блокирует эффект %s." % display_name(status_id)
		)
		add_feedback(resolved, "Не наложено · " + display_name(status_id))
		return false
	if not set_status(resolved, str(target.get("id", "")), status_id, applied_duration, target.get("statuses", {}), source,
			target.get("controlRelief", false)):
		return false
	if resistance > 0:
		(resolved.get("notes", []) as Array).append(
			"Устойчивость цели сокращает %s до %d хода." % [
				display_name(status_id), applied_duration,
			]
		)
	return bool(resolved.get("ok", true))


static func adjusted_duration(target: Dictionary, status_id: String, duration: int) -> int:
	var resistance := int(target.get("statusResistances", {}).get(status_id, 0))
	return 0 if resistance == IMMUNE else maxi(0, duration_for(status_id, duration) - resistance)


static func stat(unit: Dictionary, key: String, fallback := 0) -> int:
	var amount := int(unit.get(key, fallback))
	for id in unit.get("statuses", {}):
		if has(unit, str(id)):
			amount += int(definition(str(id)).get("statModifiers", {}).get(key, 0))
	return maxi(0, amount)


static func action_block_reason(unit: Dictionary, action: Dictionary) -> String:
	var lost := action_loss(unit)
	if not lost.is_empty():
		return "%s: действие недоступно." % display_name(lost)
	var forced := forced_control(unit)
	if not forced.is_empty() and not allows_forced_attack(forced.mode, action):
		return "%s: доступна только принудительная атака." % display_name(forced.status)
	var status := _blocking_status(unit, "blocksCasting") if action.get("requiresCasting", false) else ""
	if not status.is_empty():
		return "%s: приём требует произнесения." % display_name(status)
	status = _blocking_status(unit, "blocksBodyControl") if action.get("requiresBodyControl", false) else ""
	if not status.is_empty():
		return "%s: приём требует контроля тела." % display_name(status)
	for effect: Dictionary in action.get("effects", []):
		if effect.get("operation", "") == "move_actor" and effect.get("movementKind", "jump") != "teleport":
			return movement_block_reason(unit)
	return ""


static func reaction_block_reason(unit: Dictionary) -> String:
	var status := action_loss(unit)
	if status.is_empty(): status = _blocking_status(unit, "blocksReactions")
	return display_name(status) + ": реакции подавлены." if not status.is_empty() else ""


static func movement_block_reason(unit: Dictionary) -> String:
	var status := action_loss(unit)
	if status.is_empty(): status = _blocking_status(unit, "blocksVoluntaryMovement")
	return "%s: добровольное движение недоступно." % display_name(status) if not status.is_empty() else ""


## Authored moveRange and its modifiers retain their original scale.
static func movement_points(authored_value: int) -> int:
	return authored_value * MOVE_POINTS_PER_STEP


static func movement_budget(unit: Dictionary) -> int:
	return movement_points(stat(unit, "moveRange")) if movement_block_reason(unit).is_empty() else 0


static func _blocking_status(unit: Dictionary, property: String) -> String:
	var ids: Array = unit.get("statuses", {}).keys()
	ids.sort()
	for id in ids:
		if has(unit, str(id)) and definition(str(id)).get(property, false):
			return str(id)
	return ""


static func fresh_control_statuses(resolved: Dictionary, id: String) -> Array[String]:
	var result: Array[String] = []
	for status in resolved.get("setStatuses", {}).get(id, {}):
		if definition(str(status)).get("keepSelfApplicationTurn", false):
			result.append(str(status))
	return result


static func action_loss(unit: Dictionary) -> String:
	return _blocking_status(unit, "blocksActions")


static func preparation_interrupt(unit: Dictionary) -> String:
	return _blocking_status(unit, "interruptsPreparation")


static func has_hard_control(unit: Dictionary) -> bool:
	return not _blocking_status(unit, "hardControl").is_empty()


static func control_rejection(current: Dictionary, pending: Dictionary, id: String, protected: bool) -> String:
	if not definition(id).get("hardControl", false):
		return ""
	if protected:
		return "Передышка · %s недоступно до следующего нормального действия цели." % display_name(id)
	if has_hard_control({"statuses": current}) or has_hard_control({"statuses": pending}):
		return "Жёсткий контроль уже действует · %s не продлевает его." % display_name(id)
	return ""


static func remember_control_exit(unit: Dictionary, had_control: bool) -> void:
	if had_control and not has_hard_control(unit):
		unit["controlRelief"] = true


static func forced_control(unit: Dictionary) -> Dictionary:
	var ids: Array = unit.get("statuses", {}).keys()
	ids.sort()
	for id: String in ids:
		var mode := str(definition(id).get("forcedBehavior", ""))
		if not mode.is_empty() and has(unit, id):
			return {"status": id, "mode": mode}
	return {}


static func allows_forced_attack(mode: String, action: Dictionary) -> bool:
	return bool(action.get("confusionAttack" if mode == "confused" else "berserkAttack", false)) \
		and action.get("target") == "enemy" and int(action.get("power", 0)) > 0 and int(action.get("windup", 0)) == 0 \
		and str(action.get("partnerId", "")).is_empty() and not action.has("itemId") \
		and (mode != "confused" or (int(action.get("mpCost", 0)) == 0 and action.get("areaShape", "legacy") == "legacy"))


static func add_feedback(resolved: Dictionary, message: String) -> void:
	var feedback: Array = resolved.get("statusFeedback", [])
	if message not in feedback:
		feedback.append(message)
	resolved["statusFeedback"] = feedback


static func remove_status(resolved: Dictionary, unit_id: String, status_id: String, cancel_pending := false) -> void:
	var all_statuses: Dictionary = resolved.get("removeStatuses", {})
	var statuses: Array = all_statuses.get(unit_id, [])
	if status_id not in statuses:
		statuses.append(status_id)
	all_statuses[unit_id] = statuses
	resolved["removeStatuses"] = all_statuses
	if cancel_pending:
		var pending: Dictionary = (resolved.get("setStatuses", {}) as Dictionary).get(unit_id, {})
		pending.erase(status_id)


static func duration_for(status_id: String, explicit_duration: int) -> int:
	return maxi(1, explicit_duration if explicit_duration > 0 else int(definition(status_id).get("defaultDuration", 2)))


static func power_bonus(unit: Dictionary) -> int:
	var result := 0
	for status_id in unit.get("statuses", {}):
		if has(unit, str(status_id)): result += int(definition(str(status_id)).get("powerBonus", 0))
	return result


static func damage_amount(unit: Dictionary, amount: int, outgoing: bool, physical := false) -> int:
	var multiplier := 1.0
	var ids: Array = (unit.get("statuses", {}) as Dictionary).keys()
	ids.sort()
	for status_id in ids:
		if has(unit, str(status_id)):
			var rules := definition(str(status_id))
			multiplier *= float(rules.get("outgoingDamagePercent" if outgoing else "incomingDamagePercent", 100)) / 100.0
			if outgoing and physical: multiplier *= float(rules.get("physicalOutgoingPercent", 100)) / 100.0
	return maxi(0, ceili(minf(float(amount) * multiplier, 2147483647.0)))


static func damage_after_resistance(unit: Dictionary, amount: int, element: String) -> int:
	var resistance := int(unit.get("resistances", {}).get(element, 0))
	return maxi(0, roundi(float(amount) * float(100 - resistance) / 100.0))


static func _tick_hp(unit: Dictionary, rules: Dictionary, doses: int) -> int:
	var change := int(rules.get("turnEndHpChange", 0)) * doses
	var element := str(rules.get("turnEndDamageElement", ""))
	return -damage_after_resistance(unit, -change, element) if change < 0 and not element.is_empty() else change


static func remove_after_damage(resolved: Dictionary, unit: Dictionary, amount: int, direct_hp := 0) -> void:
	if amount <= 0: return
	for status_id in unit.get("statuses", {}):
		if not has(unit, str(status_id)): continue
		var rules := definition(str(status_id))
		if rules.get("removeOnDamage", false) or (direct_hp > 0 and rules.get("wakesOnDirectDamage", false)):
			remove_status(resolved, str(unit.get("id", "")), str(status_id), true)
			if rules.get("wakesOnDirectDamage", false):
				add_feedback(resolved, "%s просыпается от урона." % unit.name)


static func content_hash() -> int:
	var signatures := PackedStringArray()
	for status in StatusCatalog.resources(): signatures.append(str(status.call("content_signature")))
	return hash(signatures)


static func decay(raw: Variant, retained: Array[String] = []) -> Dictionary:
	var source: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var result := {}
	for raw_id in source:
		var timers: Variant = source[raw_id]
		if str(raw_id) in retained:
			result[str(raw_id)] = timers
			continue
		var values: Array[int] = []
		for value in durations(timers):
			if value > 1: values.append(value - 1)
		if not values.is_empty(): result[str(raw_id)] = (values as Variant) if timers is Array else values[0]
	return result


static func turn_end(unit: Dictionary, retained: Array[String] = []) -> Dictionary:
	# A single simultaneous healing phase, then a damage phase. No ID-order
	# dependence, defense multipliers, critical rolls or resurrection.
	var before := int(unit.get("hp", 0))
	var healing := 0
	var damage := 0
	var healing_names := PackedStringArray()
	var damage_names := PackedStringArray()
	var damage_ticks: Array[Dictionary] = []
	var statuses: Dictionary = unit.get("statuses", {})
	var ids: Array = statuses.keys()
	ids.sort()
	for id in ids:
		if not has(unit, str(id)): continue
		var rules := definition(str(id))
		var doses := count(unit, str(id))
		var change := _tick_hp(unit, rules, doses)
		if change > 0:
			healing += change
			healing_names.append(str(rules.get("name", id)) + (" ×%d" % doses if doses > 1 else ""))
		elif int(rules.get("turnEndHpChange", 0)) < 0:
			damage -= change
			damage_names.append(str(rules.get("name", id)) + (" ×%d" % doses if doses > 1 else ""))
			damage_ticks.append({"name": str(rules.get("name", id)), "amount": -change, "element": rules.get("turnEndDamageElement", "")})
	var healed := mini(int(unit.get("maxHp", 1)), before + healing) if before > 0 and healing > 0 else before
	var after := maxi(0, healed - damage) if before > 0 else before
	if healed > after:
		statuses = statuses.duplicate()
		for id in ids:
			if has(unit, str(id)) and bool(definition(str(id)).get("removeOnDamage", false)): statuses.erase(id)
	return {"beforeHp": before, "healedHp": healed, "hp": after, "healing": healed - before, "damage": healed - after,
		"healingNames": healing_names, "damageNames": damage_names, "damageTicks": damage_ticks, "statuses": decay(statuses, retained)}


static func turn_end_hint(unit: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in unit.get("statuses", {}):
		if not has(unit, str(id)): continue
		var rules := definition(str(id))
		var amount := _tick_hp(unit, rules, count(unit, str(id)))
		if int(rules.get("turnEndHpChange", 0)) != 0:
			parts.append("%s: %+d HP" % [rules.get("name", id), amount])
	return "Конец своего хода — сначала лечение, затем урон: " + "; ".join(parts) + "." if not parts.is_empty() else ""


static func duration_after_preview(
	state: Dictionary,
	resolved: Dictionary,
	unit_id: String,
	status_id: String,
) -> int:
	var pending: Dictionary = (resolved.get("setStatuses", {}) as Dictionary).get(unit_id, {})
	if pending.has(status_id):
		return remaining(pending[status_id])
	if status_id in (resolved.get("removeStatuses", {}) as Dictionary).get(unit_id, []):
		return 0
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	return remaining((unit.get("statuses", {}) as Dictionary).get(status_id, 0))
