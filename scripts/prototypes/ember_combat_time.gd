extends RefCounted
## Timing math for the resolver, queue and AI. Only the resolver writes nextAt.

const Modifiers := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const MIN_INTERVAL := 0.01
## Protect a normal 100-unit turn from near-zero recovery and extreme delays.
## Normal timings stay linear between these points.
const FAST_KNEE := 35.0
const FAST_HEADROOM := 15.0
const SLOW_KNEE := 200.0
const SLOW_HEADROOM := 120.0
const WAIT_KNEE := SLOW_KNEE + SLOW_HEADROOM


static func interval(units: float, effective_speed: float) -> float:
	return maxf(MIN_INTERVAL, units * 10.0 / maxf(1.0, effective_speed))


static func _limit_recovery(raw: float) -> float:
	if raw < FAST_KNEE:
		var gain := FAST_KNEE - raw
		return FAST_KNEE - FAST_HEADROOM * gain / (FAST_HEADROOM + gain)
	return _limit_wait(raw)


static func _limit_wait(raw: float, knee := SLOW_KNEE) -> float:
	if raw <= knee:
		return raw
	var excess := raw - knee
	return knee + SLOW_HEADROOM * excess / (SLOW_HEADROOM + excess)


static func speed(unit: Dictionary) -> float:
	return float(_value(float(unit.get("speed", 10)), sources(unit), "speed", {}).value)


static func action(action_def: Dictionary, actor: Dictionary, partner: Dictionary = {}) -> Dictionary:
	var rows := sources(actor)
	var pace := _value(float(actor.get("speed", 10)), rows, "speed", {})
	var windup := _value(float(action_def.get("windup", 0)), rows, "windup", action_def)
	var recovery := _value(float(action_def.get("delay", 100)), rows, "recovery", action_def)
	var preparation_time := interval(windup.value, pace.value) if int(action_def.get("windup", 0)) > 0 else 0.0
	var recovery_time := _limit_recovery(interval(recovery.value, pace.value))
	var partner_time := 0.0
	var partner_sources: Array[Dictionary] = []
	if not partner.is_empty() and int(action_def.get("partnerDelay", 0)) > 0:
		var partner_rows := sources(partner)
		var partner_pace := _value(float(partner.get("speed", 10)), partner_rows, "speed", {})
		var partner_recovery := _value(float(action_def.partnerDelay), partner_rows, "recovery", action_def)
		partner_time = _limit_recovery(interval(partner_recovery.value, partner_pace.value))
		partner_sources = partner_pace.sources + partner_recovery.sources
	var applied: Array[Dictionary] = pace.sources + recovery.sources
	if preparation_time > 0.0:
		applied.append_array(windup.sources)
	return {"next": preparation_time if preparation_time > 0.0 else recovery_time,
		"preparation": preparation_time, "recovery": recovery_time, "partner": partner_time,
		"speed": pace.value, "sources": applied, "partnerSources": partner_sources}


static func waiting_at(now: float, scheduled: float, previous: float, current: float) -> float:
	if scheduled <= now or is_equal_approx(previous, current):
		return scheduled
	return now + _limit_wait(maxf(MIN_INTERVAL, (scheduled - now) * previous / current), WAIT_KNEE)


static func status_changes_speed(id: String) -> bool:
	var definition := Status.definition(id)
	if int(definition.get("statModifiers", {}).get("speed", 0)) != 0:
		return true
	for row: Dictionary in definition.get("timeModifiers", []):
		if row.get("parameter", "") == "speed":
			return true
	return false


static func sources(unit: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	output.assign(unit.get("timeModifiers", []))
	var ids: Array = unit.get("statuses", {}).keys()
	ids.sort()
	for id in ids:
		if not Status.has(unit, str(id)):
			continue
		var definition := Status.definition(str(id))
		var entry := {"sourceKind": "status", "sourceId": str(id), "sourceName": str(definition.name)}
		var flat := int(definition.get("statModifiers", {}).get("speed", 0))
		if flat != 0:
			output.append(entry.merged({"parameter": "speed", "flat": flat}))
		for row: Dictionary in definition.get("timeModifiers", []):
			output.append(entry.merged(row))
	return output


static func _value(base: float, rows: Array[Dictionary], parameter: String, action_def: Dictionary) -> Dictionary:
	var flat := 0.0
	var percent := 0.0
	var applied: Array[Dictionary] = []
	for row in rows:
		var category_view: Dictionary = action_def if row.get("basis", "original") == "effective" else action_def.get("originalTimingAction", action_def)
		if row.get("parameter", "") != parameter or not Modifiers.valid(row) or not _matches(str(row.get("filter", "all")), category_view):
			continue
		flat += float(row.get("flat", 0))
		percent += float(row.get("percent", 0))
		applied.append(row)
	return {"value": maxf(1.0, (base + flat) * maxf(0.0, 1.0 + percent / 100.0)), "sources": applied}


static func _matches(filter: String, action_def: Dictionary) -> bool:
	match filter:
		"all": return true
		"casting": return bool(action_def.get("requiresCasting", false))
		"physical", "magical":
			var channel := str(action_def.get("attackChannel", "legacy"))
			if channel == "legacy" and int(action_def.get("power", 0)) > 0:
				channel = "physical" if action_def.get("element", "physical") == "physical" else "magical"
			return channel == filter
		"healing":
			if int(action_def.get("hpRestore", 0)) > 0:
				return true
			for effect: Dictionary in action_def.get("effects", []):
				if effect.get("operation", "") == "restore_hp":
					return true
				if effect.get("operation", "") == "apply_status" and int(Status.definition(str(effect.get("statusId", ""))).get("turnEndHpChange", 0)) > 0:
					return true
			return false
	return action_def.get("menuGroup", "") == filter
