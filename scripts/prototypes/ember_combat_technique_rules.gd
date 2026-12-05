extends RefCounted
## An actor-specific value projection over the published action definition.


static func effective(base: Dictionary, actor: Dictionary) -> Dictionary:
	var sources: Array = actor.get("techniqueSources", [])
	if base.is_empty() or sources.is_empty() or base.has("itemId") or base.has("techniqueSources"):
		return base
	if not sources.any(func(row: Dictionary) -> bool: return _matches_action(row, base)):
		return base
	var projected := base.duplicate(true)
	var applied: Array[String] = []
	var original_healing := direct_healing(base)
	var transformed := false
	var overflow := {}
	for row: Dictionary in sources:
		if original_healing <= 0 or not _matches_action(row, base):
			continue
		match row.get("operation", ""):
			"invert_heal":
				if transformed:
					continue
				transformed = true
				projected.merge({
					"name": "%s · обратный поток" % base.name,
					"target": "enemy", "effect": "damage", "element": "physical", "elementalImpacts": 0,
					"scaling": "magic", "attackChannel": "magical", "power": original_healing,
					"effects": [], "presentation": "shot", "icon": null, "iconId": "",
					"uiColor": Color("c98dc4"),
					"hint": "Магический урон без стихии. Не восстанавливает HP.",
					"requirements": "Живой видимый противник. Действуют обычные попадание, магическая защита и сопротивление урону без стихии.",
					"techniqueTransform": "invert_heal",
				}, true)
				if base.get("areaShape", "legacy") != "legacy":
					projected["areaTeams"] = "enemies"
				# Existing time sources keep the original action classification.
				projected["originalTimingAction"] = base
				applied.append(str(row.sourceName))
			"overheal_barrier":
				if overflow.is_empty():
					overflow = row
	if transformed:
		# Healing modifiers matching the original category modify the converted
		# base. The ordinary magical formula adds MAG only on damage resolution.
		projected["power"] = maxi(1, _number(original_healing, sources, "direct_heal", base, projected, applied))
	else:
		if not overflow.is_empty():
			projected["overhealBarrier"] = overflow.duplicate()
			applied.append(str(overflow.sourceName))
		for effect: Dictionary in projected.get("effects", []):
			if effect.get("operation", "") == "restore_hp":
				var before := int(effect.get("restoreHpAmount", 0))
				effect["restoreHpAmount"] = _number(before, sources, "direct_heal", base, projected, applied)
		if not overflow.is_empty():
			projected["hint"] = "Лечит до %d HP. Часть избытка обновляет остаточный барьер." % direct_healing(projected)
			projected["requirements"] = "Живой видимый союзник. При полном HP барьер должен получить запас или обновить срок."
	if int(projected.get("power", 0)) > 0:
		projected["power"] = maxi(1, _number(int(projected.power), sources, "power", base, projected, applied))
	if applied.is_empty():
		return base
	projected["techniqueSources"] = applied
	return projected


static func direct_healing(action: Dictionary) -> int:
	# First transformations are defined for a single deterministic HP restore.
	# A compound, periodic, conditional or item action keeps its own rules.
	var effects: Array = action.get("effects", [])
	if (effects.size() != 1 or action.has("itemId") or action.get("target") != "ally"
		or int(action.get("power", 0)) != 0
		or effects[0].get("operation") != "restore_hp"
		or not effects[0].get("targetRequiredStatusIds", []).is_empty()
		or not effects[0].get("targetForbiddenStatusIds", []).is_empty()):
		return 0
	return maxi(0, int(effects[0].get("restoreHpAmount", 0)))


static func _matches_action(row: Dictionary, original: Dictionary) -> bool:
	var ids: Array = row.get("actions", [])
	return ids.is_empty() or original.get("id", "") in ids


static func _number(
	value: int, rows: Array, parameter: String, original: Dictionary, projected: Dictionary, applied: Array[String],
) -> int:
	var flat := 0
	var percent := 0
	var used := PackedStringArray()
	for row: Dictionary in rows:
		if row.get("parameter") != parameter or not _matches_action(row, original):
			continue
		var basis: String = row.get("basis", "effective")
		var view := original if basis == "original" else projected
		var category: String = row.get("category", "any")
		if not (category == "any" or (category == "direct_heal" and direct_healing(view) > 0)
			or (category == "direct_damage" and int(view.get("power", 0)) > 0)):
			continue
		flat += int(row.get("flat", 0))
		percent += int(row.get("percent", 0))
		var source := str(row.get("sourceName", ""))
		if source not in used:
			used.append(source)
	for source in used:
		if source not in applied:
			applied.append(source)
	return maxi(0, roundi(float(value + flat) * maxf(0.0, 1.0 + float(percent) / 100.0)))
