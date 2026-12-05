extends RefCounted
## Knowledge and readiness are saved IDs. Effective combat values are derived.

const Actions := preload("res://scripts/prototypes/ember_combat_action_catalog.gd")
const TimeModifiers := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")
const Library := preload("res://content/combat/abilities/first_training_library.tres")
const ACTIVE_SLOTS := 5
const MASTERY_BUDGET := 6
const ALWAYS := ["strike", "mira_water_shot", "defend", "remote_relay"]
const REACTION_PREFIX := "ability:"


static func passive(id: String) -> Dictionary:
	return Library.passives.get(id, {})


static func passive_ids(hero: String) -> Array:
	return Library.passives.keys().filter(func(id: String) -> bool: return allowed("passive", id, hero, []))


static func allowed(kind: String, id: String, hero: String, roster: Array) -> bool:
	if kind == "active":
		return (id not in ALWAYS and (id in roster or hero in Library.additional_active.get(id, []))
			and Actions.resource(id) != null)
	if kind != "passive" or not Library.passives.has(id):
		return false
	var allowed_heroes: Array = passive(id).get("heroes", [])
	return allowed_heroes.is_empty() or hero in allowed_heroes


static func normalize(raw: Variant, hero: String, roster: Array) -> Dictionary:
	if not raw is Dictionary or raw.is_empty():
		return {}
	var result := {"enabled": raw.get("enabled", false) == true}
	for kind in ["active", "passive"]:
		var known := _ids(raw.get("known_" + kind, []))
		result["known_" + kind] = known
		var prepared: Array[String] = []
		var used := 0
		var limit := ACTIVE_SLOTS if kind == "active" else MASTERY_BUDGET
		for id in _ids(raw.get("ready_" + kind, [])):
			if id not in known or not allowed(kind, id, hero, roster):
				continue
			if kind == "passive" and not conflict(prepared, id).is_empty():
				continue
			var cost := 1 if kind == "active" else int(passive(id).cost)
			if used + cost <= limit:
				prepared.append(id)
				used += cost
		result["ready_" + kind] = prepared
	return result


static func _ids(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if raw is Array or raw is PackedStringArray:
		for id in raw:
			if id is String and id.is_valid_identifier() and id not in result:
				result.append(id)
	return result


static func enabled_loadout(raw: Dictionary, hero: String, roster: Array, enabled: bool) -> Dictionary:
	var result := normalize(raw, hero, roster)
	if result.is_empty():
		result = normalize({
			"enabled": enabled, "known_active": roster.filter(func(id: String) -> bool: return allowed("active", id, hero, roster)),
			"known_passive": Library.starting_passives.get(hero, []),
			"ready_active": Library.starting_active.get(hero, []),
		}, hero, roster)
	result["enabled"] = enabled
	return result


static func valid_knowledge(raw: Dictionary, hero: String, roster: Array, kind: String, id: String) -> String:
	if not allowed(kind, id, hero, roster):
		return "Эта техника недоступна герою."
	if id in raw.get("known_" + kind, []):
		return "Уже изучено."
	return ""


static func usage(loadout: Dictionary, kind: String) -> int:
	var ids: Array = loadout.get("ready_" + kind, [])
	if kind == "active":
		return ids.size()
	var cost := 0
	for id in ids:
		cost += int(passive(id).get("cost", 0))
	return cost


static func readiness(loadout: Dictionary, hero: String, roster: Array, kind: String, id: String) -> String:
	if not loadout.get("enabled", false):
		return "Подготовку можно включить в инструментах забега."
	if not allowed(kind, id, hero, roster) or id not in loadout.get("known_" + kind, []):
		return "Сначала изучи способность."
	if id in loadout.get("ready_" + kind, []):
		return "Уже подготовлено."
	if kind == "passive":
		var other := conflict(loadout.get("ready_passive", []), id)
		if not other.is_empty():
			return "Несовместимо с «%s»." % passive(other).name
	var cost := 1 if kind == "active" else int(passive(id).cost)
	if usage(loadout, kind) + cost > (ACTIVE_SLOTS if kind == "active" else MASTERY_BUDGET):
		return "Нет свободного слота." if kind == "active" else "Не хватает очков мастерства."
	return ""


static func conflict(prepared: Array, id: String) -> String:
	var group := str(passive(id).get("exclusiveGroup", ""))
	if group.is_empty():
		return ""
	for other: String in prepared:
		if other != id and passive(other).get("exclusiveGroup", "") == group:
			return other
	return ""


static func combat_actions(existing: Array, loadout: Dictionary, hero: String, roster: Array) -> Array[String]:
	var result: Array[String] = []
	for id in existing:
		if id in ALWAYS:
			result.append(id)
	for id in loadout.get("ready_active", []):
		if allowed("active", id, hero, roster) and id in loadout.get("known_active", []):
			result.append(id)
	return result


static func passive_projection(loadout: Dictionary) -> Dictionary:
	var result := {"stats": {}, "resistances": {}, "statusResistances": {}, "timeModifiers": [],
		"reactions": {}, "sources": [], "techniqueSources": [], "conditions": {}}
	if not loadout.get("enabled", false):
		return result
	var ids: Array = loadout.get("ready_passive", []).duplicate()
	ids.sort()
	for id: String in ids:
		var row := passive(id)
		if row.is_empty():
			continue
		result.sources.append(str(row.name))
		for domain in ["stats", "resistances", "statusResistances"]:
			for key in row.get(domain, {}):
				result[domain][key] = int(result[domain].get(key, 0)) + int(row[domain][key])
		for modifier in row.get("timeModifiers", []):
			if TimeModifiers.valid(modifier):
				result.timeModifiers.append(modifier.merged({"sourceKind": "ability", "sourceId": id, "sourceName": row.name}))
		if row.has("reaction"):
			result.reactions[REACTION_PREFIX + id] = row.reaction.merged({"sourceName": row.name, "abilityId": id})
		var source := {"sourceKind": "ability", "sourceId": id, "sourceName": str(row.name)}
		if row.has("technique"):
			result.techniqueSources.append(row.technique.merged(source))
		for modifier: Dictionary in row.get("techniqueModifiers", []):
			result.techniqueSources.append(modifier.merged(source))
		result.conditions.merge(row.get("conditions", {}))
	return result
