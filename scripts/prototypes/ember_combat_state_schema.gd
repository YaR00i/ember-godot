extends RefCounted
## Runtime boundary validation for dictionary snapshots. Dictionaries remain the
## serialization-neutral value format, but malformed state is rejected before
## the resolver reads dozens of string keys.

const StatusCatalog := preload("res://scripts/prototypes/ember_combat_status_catalog.gd")
const TimeModifiers := preload("res://scripts/prototypes/ember_combat_time_modifiers.gd")

const REQUIRED_UNIT_KEYS := [
	"id", "name", "team", "hp", "maxHp", "mp", "maxMp", "speed",
	"nextAt", "statuses", "actions", "resistances", "statusResistances",
]
const RESULT_DICTIONARY_KEYS := [
	"damage", "fixedDamage", "setStatuses", "removeStatuses", "moves",
	"cellChanges", "restoreHp", "restoreMp", "inventoryCost",
]


static func validation_errors(state: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if typeof(state.get("units", null)) != TYPE_DICTIONARY:
		errors.append("Состояние боя: units должен быть Dictionary.")
		return errors
	if typeof(state.get("holds", null)) != TYPE_DICTIONARY:
		errors.append("Состояние боя: holds должен быть Dictionary.")
	if typeof(state.get("log", null)) != TYPE_ARRAY:
		errors.append("Состояние боя: log должен быть Array.")
	if not state.has("turn") or int(state.get("turn", 0)) <= 0:
		errors.append("Состояние боя: turn должен быть положительным.")
	if not state.has("rngSeed"):
		errors.append("Состояние боя: отсутствует rngSeed.")
	var units: Dictionary = state.get("units", {})
	var checked_statuses := {}
	for raw_id in units:
		var unit_id := str(raw_id)
		if typeof(units[raw_id]) != TYPE_DICTIONARY:
			errors.append("Боец %s должен быть Dictionary." % unit_id)
			continue
		var unit: Dictionary = units[raw_id]
		for key in REQUIRED_UNIT_KEYS:
			if not unit.has(key):
				errors.append("Боец %s: отсутствует поле %s." % [unit_id, key])
		if str(unit.get("id", "")) != unit_id:
			errors.append("Боец %s: внутренний id не совпадает с ключом." % unit_id)
		if str(unit.get("team", "")) not in ["hero", "enemy", "object"]:
			errors.append("Боец %s: неизвестная сторона." % unit_id)
		var resilience: Variant = unit.get("statusResistances")
		if not resilience is Dictionary:
			errors.append("Боец %s: statusResistances должен быть Dictionary." % unit_id)
		else:
			for id in resilience:
				if not resilience[id] is int or int(resilience[id]) < -1:
					errors.append("Боец %s: некорректная устойчивость к %s." % [unit_id, id])
		if str(unit.get("team",""))=="object":
			if not unit.get("worldItemId") is String or str(unit.get("worldItemId","")).is_empty() or unit_id!="world_item:"+str(unit.get("worldItemId","")):errors.append("Некорректная идентичность предмета боя.")
			if not unit.get("worldItemBreakable") is bool:errors.append("Некорректная прочность предмета боя.")
			if not unit.get("worldItemMass") is float or not is_finite(unit.worldItemMass) or unit.worldItemMass<=0:errors.append("Некорректная масса предмета боя.")
		elif unit.has("worldItemId"):errors.append("Предмет боя не может иметь сторону героя или противника.")
		if typeof(unit.get("statuses", null)) != TYPE_DICTIONARY:
			errors.append("Боец %s: statuses должен быть Dictionary." % unit_id)
		else:
			for raw_status_id in unit.get("statuses", {}):
				var status_id := str(raw_status_id)
				var authored := StatusCatalog.resource(status_id)
				if authored == null:
					errors.append("Боец %s: неизвестный статус %s." % [unit_id, status_id])
				else:
					var value: Variant = unit.statuses[raw_status_id]
					var valid: bool = typeof(value) == TYPE_INT and value > 0
					if value is Array:
						valid = authored.max_stacks > 1 and not value.is_empty() and value.size() <= authored.max_stacks
						for timer in value:
							if typeof(timer) != TYPE_INT or timer <= 0: valid = false
					if not valid: errors.append("Боец %s: статус %s требует положительный срок или допустимые сроки независимых доз." % [unit_id, status_id])
				if authored != null and not checked_statuses.has(status_id):
					checked_statuses[status_id] = true
					for error in authored.call("validation_errors"): errors.append("Статус %s: %s" % [status_id, error])
		var carried: Variant = unit.get("carriedItems", {})
		if not carried is Dictionary or (unit.get("team") != "enemy" and not carried.is_empty()):
			errors.append("Боец %s: личные расходники должны принадлежать врагу." % unit_id)
		else:
			for item_id in carried:
				if not item_id is String or str(item_id).strip_edges().is_empty() \
						or not carried[item_id] is int or int(carried[item_id]) <= 0:
					errors.append("Боец %s: некорректный запас расходника." % unit_id)
		if typeof(unit.get("actions", null)) != TYPE_ARRAY:
			errors.append("Боец %s: actions должен быть Array." % unit_id)
		if unit.has("timeModifiers"):
			errors.append_array(TimeModifiers.validation_errors(unit.timeModifiers))
		var ability_reactions: Variant = unit.get("abilityReactions", {})
		if not ability_reactions is Dictionary:
			errors.append("Боец %s: некорректные пассивные реакции." % unit_id)
			ability_reactions = {}
		for id in ability_reactions:
			var source: Variant = ability_reactions[id]
			if (not source is Dictionary or id != "ability:" + str(source.get("abilityId", ""))
				or not _valid_ability_reaction(source)):
				errors.append("Боец %s: некорректное определение пассивной реакции %s." % [unit_id, id])
		if unit.has("reactionState"):
			if not unit.reactionState is Dictionary:
				errors.append("Боец %s: ожидаются данные защитных реакций." % unit_id)
			else:
				for id in unit.reactionState:
					var slot: Variant = unit.reactionState[id]
					if (not slot is Dictionary or not slot.get("remaining") is int or int(slot.remaining) < 0
						or (not unit.get("statuses", {}).has(id) and not ability_reactions.has(id))):
						errors.append("Боец %s: некорректный запас реакции %s." % [unit_id, id])
	if state.has("grid"):
		_validate_grid(state.get("grid", {}), errors)
	return errors


static func _valid_ability_reaction(source: Dictionary) -> bool:
	if (not source.get("capacity") is int or source.capacity < 1 or not source.get("mpCost") is int
		or source.mpCost < 0 or not source.get("priority") is int or source.get("refreshOnTurn") != false):
		return false
	match source.get("kind"):
		"counter":
			return (source.get("range") is int and source.range >= 0
				and source.get("actionId") is String and not source.actionId.is_empty())
		"event":
			return (source.get("event") == "barrier_broken" and source.get("statusIdOnEvent") is String
				and StatusCatalog.resource(source.statusIdOnEvent) != null
				and source.get("duration") is int and source.duration > 0 and source.mpCost == 0)
	return false


static func result_validation_errors(resolved: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if not bool(resolved.get("ok", false)):
		return errors
	for key in ["stateTurn", "stateHash", "actorId", "actionId"]:
		if not resolved.has(key):
			errors.append("Результат preview: отсутствует поле %s." % key)
	for key in RESULT_DICTIONARY_KEYS:
		if typeof(resolved.get(key, null)) != TYPE_DICTIONARY:
			errors.append("Результат preview: %s должен быть Dictionary." % key)
	if resolved.has("statusRulesHash") and typeof(resolved.statusRulesHash) != TYPE_INT:
		errors.append("Результат preview: statusRulesHash должен быть целым числом.")
	if resolved.has("actionConditionsHash") and typeof(resolved.actionConditionsHash) != TYPE_INT:
		errors.append("Результат preview: actionConditionsHash должен быть целым числом.")
	if resolved.has("effectConditionsHash") and typeof(resolved.effectConditionsHash) != TYPE_INT:
		errors.append("Результат preview: effectConditionsHash должен быть целым числом.")
	if resolved.has("counter"):
		var reply: Variant = resolved.counter
		if not reply is Dictionary or reply.has("counter") or not reply.get("ok", false) \
				or reply.get("actorId") != resolved.get("targetId") or reply.get("targetId") != resolved.get("actorId"):
			errors.append("Результат preview: недопустимый ответ на контакт.")
		else:
			errors.append_array(result_validation_errors(reply))
	return errors


static func first_error(state: Dictionary) -> String:
	var errors := validation_errors(state)
	return "" if errors.is_empty() else errors[0]


static func first_result_error(resolved: Dictionary) -> String:
	var errors := result_validation_errors(resolved)
	return "" if errors.is_empty() else errors[0]


static func _validate_grid(raw: Variant, errors: Array[String]) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("Состояние боя: grid должен быть Dictionary.")
		return
	var grid := raw as Dictionary
	if int(grid.get("width", 0)) <= 0 or int(grid.get("height", 0)) <= 0:
		errors.append("Состояние боя: grid требует положительные width и height.")
	if typeof(grid.get("cells", null)) != TYPE_DICTIONARY:
		errors.append("Состояние боя: grid.cells должен быть Dictionary.")
