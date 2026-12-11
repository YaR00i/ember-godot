class_name EmberCombatPrototype
extends RefCounted
## Pure D1 combat laboratory model.
## This is deliberately not a production battle/save/content owner. The lab UI,
## preview and commit all call the same resolver so the tested rules cannot drift.

const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Area = preload("res://scripts/prototypes/ember_combat_area.gd")
const UnitCatalog = preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const ItemCatalog = preload("res://scripts/ember_item_catalog.gd")
const ActionCatalog = preload("res://scripts/prototypes/ember_combat_action_catalog.gd")
const AiProfileCatalog = preload("res://scripts/prototypes/ember_combat_ai_profile_catalog.gd")
const StatusRules = preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const ReactionRules = preload("res://scripts/prototypes/ember_combat_reaction_rules.gd")
const ActionConditions = preload("res://scripts/prototypes/ember_combat_action_conditions.gd")
const DamageRules = preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const TimeRules = preload("res://scripts/prototypes/ember_combat_time.gd")
const TechniqueRules = preload("res://scripts/prototypes/ember_combat_technique_rules.gd")
const EffectRules = preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const StateSchema = preload("res://scripts/prototypes/ember_combat_state_schema.gd")
const Mechanisms = preload("res://scripts/ember_combat_mechanisms.gd")
const INVALID_CELL := Vector2i(-999999, -999999)
const ITEM_COMMAND_PREFIX := "item:"
const SURFACE_SPARK := "spark_surface"
const HELD_THROW_COMMAND := "__held_throw"
const HELD_LOWER_COMMAND := "__held_lower"
const HELD_GUARD_COMMAND := "__held_guard"

const ZONES := [
	{
		"id": "hero_rear", "name": "Тыл героев",
		"subtitle": "без правила", "tags": [],
		"color": Color("31435f"),
	},
	{
		"id": "wet_lowland", "name": "Мокрая низина",
		"subtitle": "Вода проводит молнию", "tags": ["wet"],
		"color": Color("245b73"),
	},
	{
		"id": "stone_crossing", "name": "Каменный мост",
		"subtitle": "узкая позиция", "tags": [],
		"color": Color("5a5268"),
	},
	{
		"id": "enemy_rear", "name": "Тыл врагов",
		"subtitle": "без правила", "tags": [],
		"color": Color("65404c"),
	},
]


static func initial_state(rng_seed: int = 1, roster_ids: PackedStringArray = PackedStringArray(["mira", "orik", "sena", "protagonist", "wisp", "raider", "warden"])) -> Dictionary:
	var units := UnitCatalog.definitions()
	# Catalog additions belong to authored encounters, not automatically to the
	# baseline comparison battle. Encounters supply their own explicit roster.
	for unit_id in units.keys():
		if unit_id not in roster_ids: units.erase(unit_id)
	return {
		"encounterId": "e1_wet_conductor",
		"turn": 1,
		"rngSeed": rng_seed,
		"units": units,
		"itemDefinitions": _carried_item_definitions(units),
		"holds": {},
		"zones": ZONES.duplicate(true),
		"log": ["E1 · Мокрый проводник: намочите цель и используйте реакцию."],
	}


static func action_definition(action_id: String) -> Dictionary:
	return ActionCatalog.definition(action_id)


static func command_definition(state: Dictionary, command_id: String, actor_id := "") -> Dictionary:
	# Draft previews supply local definitions without publishing them to the catalog.
	var draft: Dictionary = state.get("authoringActions", {}).get(command_id, {})
	if not draft.is_empty():
		return _effective_command(state, draft, actor_id)
	if command_id.begins_with(Mechanisms.CHARGE_PREFIX):
		return Mechanisms.charge_commands(state, current_unit_id(state)).get(command_id, {})
	if command_id == "freeze_surface":
		var actor := unit_definition(state, current_unit_id(state))
		if "chill" not in actor.get("actions", []) or not held_target_id(state, str(actor.id)).is_empty():
			return {}
		var action := action_definition("chill").duplicate(true)
		action.merge({"id": command_id, "name": "Заморозить поверхность", "target": "cell",
			"effect": command_id, "power": 0, "surfaceTag": "wet", "baseActionId": "chill",
			"elementalImpacts": EffectRules.Impact.CHILL,
			"hint": "Связанный мокрый участок покроется льдом.",
			"requirements": "Нужна видимая мокрая клетка в пределах досягаемости."}, true)
		return action
	if command_id == SURFACE_SPARK:
		var id := current_unit_id(state)
		var actor := unit_definition(state, id)
		if "spark" not in actor.get("actions", []) or not held_target_id(state, id).is_empty():
			return {}
		var action := action_definition("spark").duplicate(true)
		action.merge({"id": command_id, "name": "Искра по поверхности", "target": "cell",
			"surfaceTag": "wet", "baseActionId": "spark",
			"elementalImpacts": EffectRules.Impact.CONDUCT,
			"hint": "Пускает разряд по связанной воде. Он задевает всех бойцов в луже.",
			"requirements": "Нужна видимая мокрая клетка в пределах досягаемости."}, true)
		return action
	if command_id in ["ignite_leaves", "quench_leaves"]:
		var ignite := command_id == "ignite_leaves"
		var base_id := "kindle" if ignite else "douse"
		var actor := unit_definition(state, current_unit_id(state))
		if base_id not in actor.get("actions", []) or not held_target_id(state, str(actor.id)).is_empty():
			return {}
		var action := action_definition(base_id).duplicate(true)
		action.merge({"id": command_id, "name": "Нагреть поверхность" if ignite else "Потушить огонь",
			"target": "cell", "effect": command_id, "power": 0,
			"elementalImpacts": EffectRules.Impact.HEAT | EffectRules.Impact.IGNITE if ignite else EffectRules.Impact.QUENCH,
			"surfaceTag": "dry_leaves" if ignite else "burning_leaves", "baseActionId": base_id,
			"hint": "Превращает связанный лёд в проводящую лужу или поджигает сухие листья и масло." if ignite
				else "Огонь погаснет, на клетке останется мокрая поверхность.",
			"requirements": "Нужны видимая клетка льда, сухие листья или масло в пределах досягаемости." if ignite
				else "Нужен горящий участок в пределах досягаемости."}, true)
		return action
	if command_id == "push_world_item":
		return {"id": command_id, "name": "Толкнуть", "element": "physical",
			"target": "unit", "effect": "gust", "power": 0, "mpCost": 0,
			"range": 1, "force": 1, "delay": 100, "requiresBodyControl": true,
			"hint": "Толкнуть соседний ящик на одну свободную клетку от себя."}
	if command_id in [HELD_THROW_COMMAND, HELD_LOWER_COMMAND, HELD_GUARD_COMMAND]:
		var carrier_id := current_unit_id(state)
		if held_target_id(state, carrier_id).is_empty():
			return {}
		var definitions := {
			HELD_THROW_COMMAND: {
				"id": HELD_THROW_COMMAND, "name": "Бросить", "element": "physical",
				"target": "cell", "effect": "held_throw", "mpCost": 0,
				"requiresBodyControl": true,
				"delay": 100, "range": _held_throw_range(state, carrier_id),
				"power": int(_held_lift_action(state, carrier_id).get("power", 0)),
				"hint": "Бросить удерживаемую цель на выбранную клетку.",
			},
			HELD_LOWER_COMMAND: {
				"id": HELD_LOWER_COMMAND, "name": "Опустить", "element": "support",
				"target": "self", "effect": "held_lower", "power": 0, "mpCost": 0,
				"delay": 100, "range": 0,
				"hint": "Поставить удерживаемую цель на ближайшую допустимую клетку.",
			},
			HELD_GUARD_COMMAND: {
				"id": HELD_GUARD_COMMAND, "name": "Удерживать и защищаться",
				"element": "support", "target": "self", "effect": "held_guard",
				"power": 0, "mpCost": 0, "delay": 100, "range": 0,
				"hint": "Сохранить удержание и завершить ход в Защите.",
			},
		}
		return (definitions[command_id] as Dictionary).duplicate(true)
	if not is_item_command(command_id):
		return _effective_command(state, action_definition(command_id), actor_id)
	var item_id := item_id_from_command(command_id)
	var item := combat_item_definition(state, item_id)
	if item.is_empty():
		return {}
	var linked_action: Dictionary = item.get("linkedAction", {})
	if not linked_action.is_empty():
		linked_action.merge({
			"id": command_id,
			"itemId": item_id,
			"name": str(item.get("nameRu", linked_action.name)),
			"mpCost": 0,
			"menuGroup": "item",
			"menuGroupLabel": "Предмет",
			"iconId": str(item.get("iconId", "")),
		}, true)
		return linked_action
	var effects: Array[String] = []
	if int(item.get("hpRestore", 0)) > 0:
		effects.append("HP +%d" % int(item.get("hpRestore", 0)))
	if int(item.get("mpRestore", 0)) > 0:
		effects.append("MP +%d" % int(item.get("mpRestore", 0)))
	if int(item.get("reviveHp", 0)) > 0:
		effects.append("воскрешение с %d HP" % int(item.get("reviveHp", 0)))
	var item_range := maxi(0, int(item.get("combatRange", 1)))
	return {
		"id": command_id,
		"itemId": item_id,
		"name": str(item.get("nameRu", item.get("name", item_id))),
		"element": "support",
		"target": "self" if item_range == 0 else "ally",
		"effect": "item_use",
		"power": 0,
		"mpCost": 0,
		"delay": maxi(1, int(item.get("combatDelay", 100))),
		"range": item_range,
		"hint": ", ".join(effects),
		"requirements": (
			"Только павший союзник; предмет расходуется и завершает действие."
			if int(item.get("reviveHp", 0)) > 0
			else ("На себя" if item_range == 0 else "Живой союзник") \
				+ " с неполными HP или MP; предмет расходуется и завершает действие."
		),
		"menuGroup": "item",
		"menuGroupLabel": "Предмет",
		"uiColor": Color("79d8a3"),
		"iconId": str(item.get("iconId", "")),
		"hpRestore": int(item.get("hpRestore", 0)),
		"mpRestore": int(item.get("mpRestore", 0)),
		"reviveHp": int(item.get("reviveHp", 0)),
	}


static func _effective_command(state: Dictionary, base: Dictionary, actor_id: String) -> Dictionary:
	if base.is_empty():
		return base
	if not actor_id.is_empty():
		return TechniqueRules.effective(base, unit_definition(state, actor_id))
	for unit: Dictionary in state.get("units", {}).values():
		if unit.has("techniqueSources"):
			return TechniqueRules.effective(base, unit_definition(state, current_unit_id(state)))
	return base


static func is_item_command(command_id: String) -> bool:
	return command_id.begins_with(ITEM_COMMAND_PREFIX) and not item_id_from_command(command_id).is_empty()


static func item_id_from_command(command_id: String) -> String:
	return command_id.trim_prefix(ITEM_COMMAND_PREFIX).strip_edges()


static func _item_cost(action_id: String) -> Dictionary:
	return {"itemId": item_id_from_command(action_id), "count": 1} if is_item_command(action_id) else {}


static func supports_item_action(action: Dictionary) -> bool:
	if action.is_empty() or not str(action.get("partnerId", "")).is_empty():
		return false
	if action.get("target", "") == "cell":
		return action.get("effect", "") in ["damage", "effect_chain", "spark", "freeze_surface"]
	return action.get("target", "") in ["enemy", "ally", "self", "unit"] \
		and action.get("effect", "") in ["damage", "effect_chain", "douse", "chill",
			"spark", "kindle", "gust", "guard", "defend", "steam_breach"]


static func item_restores_resources(item: Dictionary) -> bool:
	return int(item.get("hpRestore", 0)) > 0 or int(item.get("mpRestore", 0)) > 0 \
		or int(item.get("reviveHp", 0)) > 0


static func combat_item_definition(state: Dictionary, item_id: String) -> Dictionary:
	var item: Dictionary = state.get("itemDefinitions", {}).get(item_id, {})
	var use_in := str(item.get("useIn", "explore"))
	if str(item.get("kind", "")) != "consumable" or use_in not in ["arena", "both"]:
		return {}
	var linked_id := str(item.get("combatActionId", "")).strip_edges()
	if linked_id.is_empty():
		return item.duplicate(true) if item_restores_resources(item) else {}
	if use_in != "arena" or item_restores_resources(item):
		return {}
	var action := action_definition(linked_id)
	if not supports_item_action(action):
		return {}
	var result := item.duplicate(true)
	result["linkedAction"] = action
	return result


static func _item_inventory(state: Dictionary, actor: Dictionary) -> Dictionary:
	match str(actor.get("team", "")):
		"hero": return state.get("inventory", {})
		"enemy": return actor.get("carriedItems", {})
	return {}


static func _can_use_item(state: Dictionary, actor: Dictionary, action: Dictionary) -> bool:
	var item_id := str(action.get("itemId", ""))
	if int(_item_inventory(state, actor).get(item_id, 0)) <= 0:
		return false
	return actor.get("team") == "hero" or EffectRules.supports_enemy_consumable(
		state.get("itemDefinitions", {}).get(item_id, {}), action,
	)


static func combat_item_ids(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var actor := unit_definition(state, current_unit_id(state))
	for raw_id in _item_inventory(state, actor):
		var command := ITEM_COMMAND_PREFIX + str(raw_id)
		if _can_use_item(state, actor, command_definition(state, command)):
			result.append(command)
	result.sort_custom(func(a: String, b: String) -> bool:
		return str(command_definition(state, a).get("name", a)).naturalnocasecmp_to(
			str(command_definition(state, b).get("name", b))
		) < 0
	)
	return result


static func command_ids_for_current_actor(state: Dictionary, include_items := true) -> Array[String]:
	var actor_id := current_unit_id(state)
	if actor_id.is_empty():
		return []
	if not held_target_id(state, actor_id).is_empty():
		var held_commands: Array[String] = [HELD_THROW_COMMAND, HELD_LOWER_COMMAND, HELD_GUARD_COMMAND]
		for id: String in Mechanisms.charge_commands(state, actor_id):
			held_commands.append(id)
		return held_commands
	var result: Array[String] = []
	for raw_id in unit_definition(state, actor_id).get("actions", []):
		result.append(str(raw_id))
	if not eligible_target_ids(state, "push_world_item").is_empty():
		result.append("push_world_item")
	if not eligible_target_cells(state, "break_barrier").is_empty():
		result.append("break_barrier")
	if include_items:
		result.append_array(combat_item_ids(state))
	return result


static func held_target_id(state: Dictionary, carrier_id: String) -> String:
	return str((state.get("holds", {}) as Dictionary).get(carrier_id, ""))


static func carrier_id_for(state: Dictionary, target_id: String) -> String:
	for raw_carrier_id in state.get("holds", {}):
		var carrier_id := str(raw_carrier_id)
		if held_target_id(state, carrier_id) == target_id:
			return carrier_id
	return ""


static func is_held(state: Dictionary, unit_id: String) -> bool:
	return not carrier_id_for(state, unit_id).is_empty()


static func _carried_item_definitions(units: Dictionary) -> Dictionary:
	var definitions := {}
	for unit: Dictionary in units.values():
		for item_id: String in unit.get("carriedItems", {}):
			if not definitions.has(item_id):
				definitions[item_id] = ItemCatalog.definition(item_id)
	return definitions


static func with_inventory(
	state: Dictionary,
	inventory: Dictionary,
	item_definitions: Dictionary,
) -> Dictionary:
	var result := state.duplicate(true)
	var counts := {}
	var definitions := _carried_item_definitions(result.get("units", {}))
	for raw_id in inventory:
		var item_id := str(raw_id).strip_edges()
		var count := maxi(0, int(inventory.get(raw_id, 0)))
		if item_id.is_empty() or count <= 0:
			continue
		counts[item_id] = count
		var item := (item_definitions.get(item_id, {}) as Dictionary)
		if not item.is_empty():
			definitions[item_id] = item.duplicate(true)
	result["inventory"] = counts
	result["itemDefinitions"] = definitions
	return result


static func _item_has_effect_for_target(action: Dictionary, target: Dictionary) -> bool:
	var hp := int(target.get("hp", 0))
	if int(action.get("reviveHp", 0)) > 0:
		return hp <= 0
	if hp <= 0:
		return false
	var missing_hp := hp < int(target.get("maxHp", hp))
	var mp := int(target.get("mp", 0))
	var missing_mp := mp < int(target.get("maxMp", mp))
	return (
		(int(action.get("hpRestore", 0)) > 0 and missing_hp)
		or (int(action.get("mpRestore", 0)) > 0 and missing_mp)
	)


static func action_ids() -> PackedStringArray:
	return ActionCatalog.ids()


static func unit_definition(state: Dictionary, unit_id: String) -> Dictionary:
	return ((state.get("units", {}) as Dictionary).get(unit_id, {}) as Dictionary).duplicate(true)


static func state_validation_errors(state: Dictionary) -> Array[String]:
	return StateSchema.validation_errors(state)


static func current_unit_id(state: Dictionary) -> String:
	var best_id := ""
	var best_at := INF
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		var unit: Dictionary = (state.get("units", {}) as Dictionary).get(unit_id, {})
		if int(unit.get("hp", 0)) <= 0 or is_held(state, unit_id) or unit.has("worldItemId"):
			continue
		var next_at := float(unit.get("nextAt", 0.0))
		if next_at < best_at or (is_equal_approx(next_at, best_at) and unit_id < best_id):
			best_at = next_at
			best_id = unit_id
	return best_id


static func timeline(state: Dictionary, count: int = 8, pending_action_id: String = "", waiting_changes: Dictionary = {}, pending_timing: Dictionary = {}) -> Array[Dictionary]:
	var times := {}
	var recoveries := {}
	var releases := {}
	for id in state.get("charges", {}):
		var intent: Dictionary = state.charges[id]
		if intent.has("preparedAction"):
			releases[id] = command_definition(state, intent.preparedAction, str(id))
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit_id := str(raw_id)
		var unit: Dictionary = units[unit_id]
		if int(unit.get("hp", 0)) <= 0 or is_held(state, unit_id) or unit.has("worldItemId"):
			continue
		times[unit_id] = float(waiting_changes.get(unit_id, {}).get("at", unit.get("nextAt", 0.0)))
		var projected: Dictionary = waiting_changes.get(unit_id, {}).get("unit", unit)
		recoveries[unit_id] = float(TimeRules.action({}, projected).recovery)
	var active_id := current_unit_id(state)
	if not pending_action_id.is_empty() and times.has(active_id):
		var pending := command_definition(state, pending_action_id)
		if (
			not pending.is_empty()
			and duo_partner_unavailable_reason(state, pending_action_id).is_empty()
		):
			var timing := action_initiative(state, pending_action_id) if pending_timing.is_empty() else pending_timing
			times[active_id] = float(times[active_id]) + float(timing.next)
			if int(pending.get("windup", 0)) > 0:
				releases[active_id] = pending
			var partner_id := str(pending.get("partnerId", ""))
			if times.has(partner_id) and int(pending.get("windup", 0)) == 0:
				times[partner_id] = float(times[partner_id]) + float(timing.partner)
	var result: Array[Dictionary] = []
	for _index in maxi(0, count):
		if times.is_empty():
			break
		var next_id := _earliest_id(times)
		var entry := {"unitId": next_id, "at": float(times[next_id])}
		var release: Dictionary = releases.get(next_id, {})
		var recovery := float(recoveries[next_id])
		if not release.is_empty():
			entry["preparedName"] = release.name
			var partner_id := str(release.get("partnerId", ""))
			var timing := TimeRules.action(release, units[next_id], waiting_changes.get(partner_id, {}).get("unit", units.get(partner_id, {})))
			recovery = timing.recovery
			if times.has(partner_id):
				times[partner_id] = float(times[partner_id]) + float(timing.partner)
			releases.erase(next_id)
		result.append(entry)
		times[next_id] = float(times[next_id]) + recovery
	return result


static func action_initiative(state: Dictionary, action_id: String, recovered_actor: Dictionary = {}) -> Dictionary:
	var action := command_definition(state, action_id)
	var actor := unit_definition(state, current_unit_id(state))
	if action.is_empty() or actor.is_empty():
		return {}
	var partner := unit_definition(state, str(action.get("partnerId", "")))
	return TimeRules.action(action, actor if recovered_actor.is_empty() else recovered_actor, partner)


static func public_status_initiative(state: Dictionary, action: Dictionary, targets: Array) -> Dictionary:
	# Only authored status steps. No contact, damage or hidden resistance is read.
	var result := {"waiting": {}, "conditional": {}, "actor": {}}
	if int(action.get("windup", 0)) > 0:
		return result
	var status_steps: Array = action.get("effects", []).filter(func(step: Dictionary) -> bool:
		return step.get("operation", "") in ["apply_status", "remove_status"])
	if status_steps.is_empty():
		return result
	var control := action.duplicate()
	control["effects"] = status_steps
	var actor := unit_definition(state, current_unit_id(state))
	for id in targets:
		var target := unit_definition(state, str(id))
		if target.is_empty() or target.has("worldItemId"):
			continue
		var conditional: bool = target.team != actor.team
		var view := perceived_status_target(state, str(actor.team), target) if conditional else target
		var expected := {"ok": true, "notes": []}
		EffectRules.apply_authored_effects(state, expected, actor, view, control, view.get("cell", INVALID_CELL))
		if id == actor.id:
			result.actor = _self_recovery_actor(actor, expected)
			continue
		var projected := target.duplicate()
		_apply_unit_effects(projected, expected)
		var shift := _waiting_initiative(state, actor, projected)
		if not shift.is_empty():
			if conditional:
				shift.erase("unit")
			var changes: Dictionary = result.conditional if conditional else result.waiting
			changes[id] = shift
	return result


static func _self_recovery_actor(actor: Dictionary, resolved: Dictionary) -> Dictionary:
	var id := str(actor.get("id", ""))
	var changes: Array = resolved.get("setStatuses", {}).get(id, {}).keys() + resolved.get("removeStatuses", {}).get(id, [])
	if not changes.any(func(status: String) -> bool: return StatusRules.definition(status).get("keepSelfApplicationTurn", false)):
		return actor
	var projected := actor.duplicate()
	_apply_unit_effects(projected, {"setStatuses": resolved.get("setStatuses", {}), "removeStatuses": resolved.get("removeStatuses", {})})
	return projected


static func waiting_initiative_intent(state: Dictionary, resolved: Dictionary) -> Dictionary:
	# Only guaranteed, same-side status changes are projected. Never read a
	# hostile contact's rolled damage, status application or immunity.
	if not resolved.get("ok", false) or resolved.has("prepareCharge"):
		return {}
	var actor := unit_definition(state, str(resolved.get("actorId", "")))
	if actor.is_empty():
		return {}
	var action := command_definition(state, str(resolved.get("actionId", "")))
	if action.get("target", "") not in ["ally", "self"] and action.get("areaTeams", "") != "allies":
		return {}
	var changed := {}
	var set_statuses: Dictionary = resolved.get("setStatuses", {})
	var removed: Dictionary = resolved.get("removeStatuses", {})
	for raw_id in set_statuses.keys() + removed.keys():
		var id := str(raw_id)
		var target := unit_definition(state, id)
		if changed.has(id) or target.get("team") != actor.team:
			continue
		var effects: Array = set_statuses.get(id, {}).keys() + removed.get(id, [])
		if not effects.any(func(status: String) -> bool: return TimeRules.status_changes_speed(status)):
			continue
		var copy := target.duplicate()
		_apply_unit_effects(copy, {"setStatuses": set_statuses, "removeStatuses": removed})
		var shift := _waiting_initiative(state, actor, copy)
		if not shift.is_empty():
			changed[id] = shift
	return changed


static func _waiting_initiative(state: Dictionary, actor: Dictionary, target: Dictionary) -> Dictionary:
	var id := str(target.id)
	if id == actor.id or is_held(state, id) or state.get("charges", {}).has(id) or int(target.hp) <= 0:
		return {}
	var before: Dictionary = state.units[id]
	if int(before.hp) <= 0:
		return {}
	if before.get("statuses", {}) == target.get("statuses", {}) and before.speed == target.speed \
			and before.get("timeModifiers", []) == target.get("timeModifiers", []):
		return {}
	var previous := TimeRules.speed(before)
	var current := TimeRules.speed(target)
	if is_equal_approx(previous, current):
		return {}
	return {"at": TimeRules.waiting_at(float(actor.nextAt), float(before.nextAt), previous, current), "speed": current,
		"unit": target}


static func valid_target_ids(state: Dictionary, action_id: String) -> Array[String]:
	return _unit_target_ids(state, action_id, true)


static func eligible_target_ids(state: Dictionary, action_id: String) -> Array[String]:
	## Position-independent target eligibility for the grid approach planner.
	## Range and line of sight are intentionally deferred; ownership, resources,
	## team, life state and authored target conditions still apply.
	return _unit_target_ids(state, action_id, false)


static func _unit_target_ids(
	state: Dictionary,
	action_id: String,
	check_position: bool,
	check_conditions := true,
	paid := false,
) -> Array[String]:
	var result: Array[String] = []
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var action := command_definition(state, action_id)
	var item_command := is_item_command(action_id)
	var synthetic_command := action_id in [HELD_LOWER_COMMAND, HELD_GUARD_COMMAND] or action_id.begins_with(Mechanisms.CHARGE_PREFIX)
	if (
		actor.is_empty()
		or action.is_empty()
		or (not item_command and not synthetic_command and action_id != "push_world_item" and action_id not in actor.get("actions", []))
		or (item_command and not paid and not _can_use_item(state, actor, action))
		or (not held_target_id(state, actor_id).is_empty() and not synthetic_command)
	):
		return result
	if _has_authored_area(action) and not state.has("grid"):
		return result
	if not paid and int(actor.get("mp", 0)) < int(action.get("mpCost", 0)):
		return result
	if not duo_partner_unavailable_reason(state, action_id).is_empty():
		return result
	if not StatusRules.action_block_reason(actor, action).is_empty():
		return result
	var conditions: Variant = action.get("applicationConditions", {})
	if check_conditions and (not ActionConditions.validation_errors(conditions, str(action.get("target", "")), false).is_empty() or not ActionConditions.unit_reason(actor, conditions, "actor").is_empty()): return result
	var target_team := str(action.get("target", "enemy"))
	var effect_id := str(action.get("effect", "damage"))
	if target_team == "cell":
		return result
	if effect_id == "lift_throw" and not state.has("grid"):
		return result
	for raw_id in state.get("units", {}):
		var target_id := str(raw_id)
		var target := unit_definition(state, target_id)
		if is_held(state, target_id):
			continue
		if action_id == "push_world_item":
			if actor.get("team", "") != "hero" or not target.get("worldItemPushable", false):
				continue
			if not actor.has("cell") or not target.has("cell"):
				continue
			if check_position:
				var offset: Vector2i = target.cell - actor.cell
				if absi(offset.x) + absi(offset.y) != 1:
					continue
				if EffectRules.push_destination(state, actor.cell, target.cell) == INVALID_CELL:
					continue
		var same_team := str(target.get("team", "")) == str(actor.get("team", ""))
		if item_command and target.has("worldItemId"):
			continue
		if item_command and effect_id == "item_use":
			if not same_team or not _item_has_effect_for_target(action, target):
				continue
		elif int(target.get("hp", 0)) <= 0:
			continue
		if target_team == "unit" and target_id == actor_id:
			continue
		if target_team == "self" and target_id != actor_id:
			continue
		if target_team == "enemy" and same_team and not _confused_ally_contact(actor, target, action):
			continue
		if target_team == "ally" and not same_team:
			continue
		if target_id == actor_id and action.get("effects", []).any(func(step: Dictionary) -> bool:
			return step.get("statusOnActor", false) and StatusRules.definition(str(step.get("statusId", ""))).get("reaction", {}).get("kind", "") == "cover"):
			continue
		if not _authored_effects_allow_unit_target(action, target, state):
			continue
		if check_conditions and not ActionConditions.pair_reason(actor, target, conditions).is_empty(): continue
		if (
			effect_id == "lift_throw"
			and int(target.get("weightClass", 1)) > int(action.get("maxLiftWeight", 0))
		):
			continue
		if state.has("grid") and check_position:
			var actor_cell: Vector2i = actor.get("cell", Vector2i.ZERO)
			var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
			var distance := Terrain.command_distance(state, action, actor_cell, target_cell)
			if distance > int(action.get("range", 1)):
				continue
			if target_team != "self" and not Area.aim_is_visible(state, action, actor_cell, target_cell):
				continue
		if str(action.get("effect", "")) == "duo_pulse" and not _is_wet(state, target):
			continue
		if str(action.get("effect", "")) == "steam_breach" and not _is_frozen(state, target):
			continue
		result.append(target_id)
	return result


static func _confused_ally_contact(actor: Dictionary, target: Dictionary, action: Dictionary) -> bool:
	return actor.get("team") == target.get("team") and actor.get("id") != target.get("id") \
		and not target.has("worldItemId") and StatusRules.forced_control(actor).get("mode", "") == "confused" \
		and StatusRules.allows_forced_attack("confused", action)


static func has_valid_target(state: Dictionary, action_id: String) -> bool:
	var action := command_definition(state, action_id)
	if str(action.get("target", "")) == "cell":
		return not valid_target_cells(state, action_id).is_empty()
	return not valid_target_ids(state, action_id).is_empty()


static func valid_target_cells(state: Dictionary, action_id: String) -> Array[Vector2i]:
	return _target_cells(state, action_id, true)


static func can_target_cell(state: Dictionary, action_id: String, cell: Vector2i) -> bool:
	return not _target_cells(state, action_id, true, [cell]).is_empty()


static func eligible_target_cells(state: Dictionary, action_id: String) -> Array[Vector2i]:
	return _target_cells(state, action_id, false)


static func aims_at_cells(action: Dictionary) -> bool:
	var target := str(action.get("target", ""))
	return target == "cell" or (target in ["enemy", "ally", "unit"] and EffectRules.impacts(action) != 0
		and str(action.get("partnerId", "")).is_empty())


static func _target_cells(
	state: Dictionary, action_id: String, check_position: bool, candidates: Array[Vector2i] = [], paid := false,
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var action := command_definition(state, action_id)
	var synthetic_throw := action_id == HELD_THROW_COMMAND
	var item_command := is_item_command(action_id)
	if (
		actor.is_empty()
		or action.is_empty()
		or not aims_at_cells(action)
		or not state.has("grid")
		or (action_id == "break_barrier" and actor.get("team") != "hero")
		or (not item_command and not synthetic_throw and not action.has("surfaceTag")
			and action_id != "break_barrier" and action_id not in actor.get("actions", []))
		or (item_command and not paid and not _can_use_item(state, actor, action))
		or (not held_target_id(state, actor_id).is_empty() and not synthetic_throw)
		or (not paid and int(actor.get("mp", 0)) < int(action.get("mpCost", 0)))
		or not duo_partner_unavailable_reason(state, action_id).is_empty()
	):
		return result
	if not action_condition_reason(state, action_id).is_empty(): return result
	if action.get("target") != "cell" and not ActionConditions.pair_reason(actor, {}, action.get("applicationConditions", {})).is_empty():
		return result
	var actor_cell: Vector2i = actor.get("cell", INVALID_CELL)
	var grid: Dictionary = state.get("grid", {})
	var width := int(grid.get("width", 0))
	var height := int(grid.get("height", 0))
	if candidates.is_empty():
		candidates = []
		for y in height:
			for x in width:
				candidates.append(Vector2i(x, y))
	for cell in candidates:
		if cell.x < 0 or cell.x >= width or cell.y < 0 or cell.y >= height:
			continue
		if synthetic_throw:
			if _release_cell_available(state, actor_id, cell) and (
				not check_position or Terrain.action_distance(state, actor_cell, cell) <= int(action.get("range", 0))
			):
				result.append(cell)
			continue
		if (
			(check_position and Terrain.action_distance(state, actor_cell, cell) > int(action.get("range", 0)))
			or (check_position and not Area.aim_is_visible(state, action, actor_cell, cell))
			or (check_position and action.get("areaShape") == "line" and cell == actor_cell)
			or not _cell_accepts_action(state, action, cell)
		):
			continue
		result.append(cell)
	return result


static func _cell_accepts_action(state: Dictionary, action: Dictionary, cell: Vector2i) -> bool:
	if action.get("id") == "break_barrier":
		var entry_definition := Terrain.cell_definition(state, cell)
		if not entry_definition.get("tags", []).has("breakable_barrier") or state.get("fieldGeometry", {}).get("blocked", {}).has(cell):
			return false
	var hybrid: bool = action.get("target") != "cell"
	var reaction := EffectRules.surface_reaction_kind(state, action, cell)
	if hybrid:
		return not reaction.is_empty() or _spark_uses_surface(state, action, cell)
	var actor := unit_definition(state, current_unit_id(state))
	var conducts := EffectRules.has_impact(action, EffectRules.Impact.CONDUCT) and _application_power(state, actor, action) > 0
	if conducts and not _has_authored_area(action):
		var target := unit_definition(state, _grid_occupant(state, cell))
		var wet_surface := _spark_uses_surface(state, action, cell)
		if action.get("id") == SURFACE_SPARK:
			return wet_surface and not _grid_cell_definition(state, cell).get("blocked", true)
		var wet_enemy: bool = int(target.get("hp", 0)) > 0 and target.get("team", "") != actor.get("team", "") and not target.has("worldItemId") \
			and not is_held(state, str(target.get("id", ""))) and _has_status(target, "wet")
		return not _grid_cell_definition(state, cell).get("blocked", false) and (wet_surface or wet_enemy)
	if _has_authored_area(action):
		return not is_item_command(str(action.get("id", ""))) or action.get("areaWalls", "") == "break" \
			or not _grid_cell_definition(state, cell).get("blocked", false)
	if not action.has("surfaceTag"):
		return not reaction.is_empty() or not EffectRules.surface_reaction_kind(state, action, cell, true).is_empty() or _effect_steps_apply_to_cell(state, action, cell)
	var definition := Terrain.cell_definition(state, cell)
	if definition.get("blocked", true):
		return false
	var tags: Array = definition.get("tags", [])
	if EffectRules.impacts(action) != 0:
		return not reaction.is_empty()
	return action.surfaceTag in tags


static func action_condition_reason(state: Dictionary, action_id: String, target_id := "") -> String:
	var action := command_definition(state, action_id)
	var actor := unit_definition(state, current_unit_id(state))
	var status_reason := StatusRules.action_block_reason(actor, action)
	if not status_reason.is_empty():
		return status_reason
	var rules: Variant = action.get("applicationConditions", {})
	var errors := ActionConditions.validation_errors(rules, str(action.get("target", "")), false)
	if not errors.is_empty(): return "Некорректные условия: " + errors[0]
	if not ActionConditions.has_conditions(rules): return ""
	var actor_reason := ActionConditions.unit_reason(actor, rules, "actor")
	if not actor_reason.is_empty(): return actor_reason
	if str(action.get("target", "")) == "cell": return ActionConditions.pair_reason(actor, {}, rules)
	if not target_id.is_empty(): return ActionConditions.pair_reason(actor, unit_definition(state, target_id), rules)
	var candidates := _unit_target_ids(state, action_id, false, false)
	for candidate in candidates:
		if ActionConditions.pair_reason(actor, unit_definition(state, candidate), rules).is_empty(): return ""
	if not candidates.is_empty(): return "Нет подходящей цели. " + ActionConditions.pair_reason(actor, unit_definition(state, candidates[0]), rules)
	return ""


static func duo_partner_unavailable_reason(state: Dictionary, action_id: String) -> String:
	var action := command_definition(state, action_id)
	var partner_id := str(action.get("partnerId", ""))
	if partner_id.is_empty():
		return ""
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var partner := unit_definition(state, partner_id)
	if partner.is_empty() or partner_id == actor_id or str(partner.get("team", "")) != str(actor.get("team", "")):
		return "Партнёр недоступен"
	if int(partner.get("hp", 0)) <= 0:
		return "%s выведен из боя" % str(partner.get("name", partner_id))
	if is_held(state, partner_id) or not held_target_id(state, partner_id).is_empty():
		return "%s не может участвовать, пока удерживается боец." % str(partner.name)
	var partner_block := StatusRules.action_block_reason(partner, action)
	if not partner_block.is_empty():
		return "%s не может участвовать · %s" % [partner.name, partner_block]
	var context := duo_partner_context(state, action_id)
	if not bool(context.get("hasGridDistance", false)):
		return "Для связки требуется клеточное поле"
	if not bool(context.get("inRange", false)):
		return "%s вне радиуса: %d/%d клеток" % [
			str(partner.get("name", partner_id)),
			int(context.get("distance", -1)),
			int(context.get("range", 0)),
		]
	var partner_cost := int(action.get("partnerMpCost", 0))
	if int(partner.get("mp", 0)) < partner_cost:
		return "%s: нужно %d MP" % [str(partner.get("name", partner_id)), partner_cost]
	return ""


static func duo_partner_context(state: Dictionary, action_id: String) -> Dictionary:
	var action := command_definition(state, action_id)
	var partner_id := str(action.get("partnerId", ""))
	if partner_id.is_empty():
		return {}
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var partner := unit_definition(state, partner_id)
	var radius := maxi(0, int(action.get("partnerRange", 0)))
	var result := {
		"actionId": action_id,
		"actorId": actor_id,
		"partnerId": partner_id,
		"partnerName": str(partner.get("name", partner_id)),
		"range": radius,
		"distance": -1,
		"hasGridDistance": false,
		"inRange": false,
	}
	if (
		state.has("grid")
		and actor.has("cell")
		and partner.has("cell")
		and radius > 0
	):
		var distance := Terrain.action_distance(
			state,
			actor.get("cell", Vector2i.ZERO),
			partner.get("cell", Vector2i.ZERO),
		)
		result["distance"] = distance
		result["hasGridDistance"] = true
		result["inRange"] = distance <= radius
	return result


static func valid_secondary_cells(
	state: Dictionary,
	action_id: String,
	target_id: String,
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var action := command_definition(state, action_id)
	if (
		str(action.get("effect", "")) != "lift_throw"
		or target_id not in valid_target_ids(state, action_id)
	):
		return result
	var target := unit_definition(state, target_id)
	if not target.has("cell"):
		return result
	var grid: Dictionary = state.get("grid", {})
	for y in int(grid.get("height", 0)):
		for x in int(grid.get("width", 0)):
			var cell := Vector2i(x, y)
			if _secondary_cell_available(state, action, target, cell):
				result.append(cell)
	return result


static func preview(
	state: Dictionary,
	action_id: String,
	target_id: String,
	secondary_cell: Vector2i = INVALID_CELL,
	target_cell: Vector2i = INVALID_CELL,
	lift_choice: String = "throw",
) -> Dictionary:
	var state_error := StateSchema.first_error(state)
	if not state_error.is_empty():
		return _invalid_preview(state_error)
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var action := command_definition(state, action_id)
	if state.get("charges", {}).get(actor_id, {}).has("preparedAction"):
		return _invalid_preview("Сейчас срабатывает подготовленный приём.")
	var hybrid_ground: bool = target_id.is_empty() and target_cell != INVALID_CELL and action.get("target") != "cell" and aims_at_cells(action)
	var cell_target: bool = str(action.get("target", "")) == "cell" or hybrid_ground
	var cell_is_valid := cell_target and not _target_cells(state, action_id, true, [target_cell]).is_empty()
	var resolved_target_id := target_id
	if cell_target:
		if hybrid_ground or action.has("surfaceTag") or _spark_uses_surface(state, action, target_cell):
			resolved_target_id = ""
		elif cell_is_valid:
			resolved_target_id = _grid_occupant(state, target_cell)
	var target := unit_definition(state, resolved_target_id)
	if actor.is_empty() or action.is_empty() or (not cell_target and target.is_empty()):
		return _invalid_preview("Не выбраны действие или цель.")
	var condition_reason := action_condition_reason(state, action_id, resolved_target_id)
	if not condition_reason.is_empty(): return _invalid_preview(condition_reason)
	var synthetic_command := (action_id in [HELD_THROW_COMMAND, HELD_LOWER_COMMAND, HELD_GUARD_COMMAND]
		or action_id.begins_with(Mechanisms.CHARGE_PREFIX))
	if (
		(
			not is_item_command(action_id)
			and not synthetic_command
			and action_id not in ["push_world_item", "break_barrier"]
			and not action.has("surfaceTag")
			and action_id not in actor.get("actions", [])
		)
		or (not held_target_id(state, actor_id).is_empty() and not synthetic_command)
		or (
			cell_target
			and not cell_is_valid
		)
		or (
			not cell_target
			and target_id not in valid_target_ids(state, action_id)
		)
	):
		return _invalid_preview("Эта цель недоступна для выбранного действия.")
	var effect_id := str(action.get("effect", "damage"))
	if (
		effect_id == "lift_throw"
		and lift_choice not in ["hold", "lower"]
		and not _secondary_cell_available(state, action, target, secondary_cell)
	):
		return _invalid_preview("Выберите допустимую клетку приземления.")
	var aim: Vector2i = target_cell if cell_target else target.get("cell", INVALID_CELL)
	var projection := {}
	if _has_authored_area(action):
		projection = Area.project(state, action, actor.get("cell", INVALID_CELL), aim)
		if projection.cells.is_empty() and projection.barriers.is_empty():
			return _invalid_preview("Зона не достигает ни одной клетки.")
	if int(action.get("windup", 0)) > 0:
		var selection := {"targetId": "" if cell_target else target_id, "aim": aim,
			"secondaryCell": secondary_cell, "liftChoice": lift_choice, "aimMode": "cell" if cell_target else "unit"}
		return _prepare_action(state, action, actor, selection, projection)
	if not projection.is_empty():
		var area_result := _apply_area(state, action, actor, aim, projection)
		if not cell_target: area_result["targetId"] = target_id
		area_result["aimMode"] = "cell" if cell_target else "unit"
		return area_result
	var resolved := _preview_application(state, action, actor, target, target_cell if cell_target else INVALID_CELL, secondary_cell, lift_choice)
	resolved["aimMode"] = "cell" if cell_target else "unit"
	return resolved


static func _has_authored_area(action: Dictionary) -> bool:
	return action.get("areaShape", "legacy") != "legacy"


static func _prepare_action(
	state: Dictionary, action: Dictionary, actor: Dictionary, selection: Dictionary, projection: Dictionary,
) -> Dictionary:
	var area := _has_authored_area(action)
	var result := _area_result(
		state, action, actor, selection.aim, projection if area else {"cells": [], "barriers": []},
	)
	var intent := selection.duplicate()
	intent.merge({
		"preparedAction": str(action.id),
		"origin": actor.get("cell", INVALID_CELL),
		"followId": selection.targetId if not area or action.get("areaAnchor") == "target" else "",
		"name": action.name,
		"hint": "Сработает на отмеченном месте в очереди",
	})
	if not area:
		result.areaCells = _prepared_direct_cells(state, action, intent, selection.aim)
	intent["cells"] = result.areaCells.duplicate()
	result["targetId"] = selection.targetId
	result["aimMode"] = selection.aimMode
	result["prepareCharge"] = intent
	result["summary"] = describe_preview(state, result)
	return result


static func _area_result(
	state: Dictionary, action: Dictionary, actor: Dictionary, aim: Vector2i, projection: Dictionary,
) -> Dictionary:
	var result := _ai_idle_preview(state, actor, "", [])
	var mp_cost := int(action.get("mpCost", 0))
	var mp_before := int(actor.get("mp", 0))
	result.merge({
		"actionId": str(action.id), "targetCell": aim,
		"mpBefore": mp_before, "mpCost": mp_cost, "mpAfter": maxi(0, mp_before - mp_cost),
		"areaCells": projection.cells + projection.barriers,
		"areaBarriers": projection.barriers.duplicate(),
		"inventoryCost": _item_cost(str(action.id)),
		"actionConditionsHash": hash(action.get("applicationConditions", {})),
		"effectConditionsHash": EffectRules.conditions_hash(action),
	}, true)
	result.notes.clear()
	var targets: Array[String] = []
	for cell: Vector2i in projection.cells:
		var target := _area_target(state, action, actor, cell)
		if not target.is_empty(): targets.append(str(target.id))
	result["areaTargets"] = targets
	return result


static func _area_target(state: Dictionary, action: Dictionary, actor: Dictionary, cell: Vector2i) -> Dictionary:
	var target := unit_definition(state, _grid_occupant(state, cell))
	if target.is_empty() or int(target.get("hp", 0)) <= 0:
		return {}
	var same_team: bool = target.team == actor.team
	var teams := str(action.get("areaTeams", "all"))
	if (teams == "enemies" and (same_team or target.team == "object")) or (teams == "allies" and not same_team):
		return {}
	if not ActionConditions.pair_reason(actor, target, action.get("applicationConditions", {})).is_empty():
		return {}
	return target


static func _apply_area(
	state: Dictionary, action: Dictionary, actor: Dictionary, aim: Vector2i, projection: Dictionary,
	assume_contact := false,
) -> Dictionary:
	var result := _area_result(state, action, actor, aim, projection)
	var terrain_steps: Array = action.get("effects", []).filter(func(step: Dictionary) -> bool: return step.get("operation") == "cell_patch")
	var terrain_item := is_item_command(str(action.id)) and not terrain_steps.is_empty()
	var ice_slides := {}
	var direct_hits := {}
	var reactions := PackedStringArray()
	var contacts := {}
	var conduction_sources := {}
	for cell: Vector2i in projection.cells:
		var target := _area_target(state, action, actor, cell)
		if target.is_empty() and terrain_steps.is_empty() and EffectRules.impacts(action) == 0:
			continue
		var contact := _preview_application(state, action, actor, target, cell, INVALID_CELL, "throw", true, assume_contact)
		if terrain_item and not contact.get("hit", true):
			# An occupied tile still receives the surface when the direct hit misses.
			EffectRules.apply_authored_effects(state, contact, actor, target, {"effects": terrain_steps}, cell, true)
		var conduction: Dictionary = contact.get("conductedDamage", {})
		for id in contact.damage:
			if id not in conduction:
				direct_hits[id] = true
				result.damage[id] = contact.damage[id]
				conduction_sources.erase(id)
				contacts[id] = contact.get("contactEvents", {}).get(id, "hit")
			elif id not in direct_hits and int(contact.damage[id]) >= int(result.damage.get(id, 0)):
				result.damage[id] = contact.damage[id]
				contacts[id] = contact.get("contactEvents", {}).get(id, "hit")
				conduction_sources[id] = contact.get("conductionSources", {}).get(id, cell)
		for id in contact.get("contactEvents", {}):
			if id not in contacts:
				contacts[id] = contact.contactEvents[id]
		var reaction := str(contact.get("reaction", ""))
		if not reaction.is_empty() and reaction not in reactions:
			reactions.append(reaction)
		for key in ["fixedDamage", "setStatuses", "removeStatuses", "cellChanges", "restoreHp", "restoreMp", "reactionStateChanges", "unabsorbableDamage", "conditionalPushes"]:
			if contact.has(key):
				var entries: Dictionary = result.get(key, {})
				entries.merge(contact[key], true)
				result[key] = entries
		for key in ["elementalContacts", "statusResistanceContacts"]:
			var combined: Dictionary = result.get(key, {})
			combined.merge(contact.get(key, {}), true)
			result[key] = combined
		for feedback: String in contact.get("statusFeedback", []):
			StatusRules.add_feedback(result, feedback)
		for id in contact.get("moves", {}):
			var destination: Variant = contact.moves[id]
			if destination not in result.moves.values():
				result.moves[id] = destination
				if contact.get("iceSlides", {}).has(id):
					ice_slides[id] = contact.iceSlides[id]
		if not target.is_empty() and not contact.get("hit", true):
			result.notes.append("%s: промах." % target.name)
	if not ice_slides.is_empty():
		result["iceSlides"] = ice_slides
	result["reaction"] = " · ".join(reactions)
	result["contactEvents"] = contacts
	result["conductionSources"] = conduction_sources
	result["directDamageIds"] = direct_hits.keys()
	_apply_barriers(state, result, action)
	var breach := action_definition("break_barrier")
	for barrier: Vector2i in projection.barriers:
		EffectRules.apply_authored_effects(state, result, actor, {}, breach, barrier)
	result["summary"] = describe_preview(state, result)
	return result


static func prepared_action(state: Dictionary) -> Dictionary:
	var actor_id := current_unit_id(state)
	var intent: Dictionary = state.get("charges", {}).get(actor_id, {})
	if not intent.has("preparedAction"):
		return {}
	var action := command_definition(state, intent.preparedAction)
	var actor := unit_definition(state, actor_id)
	if action.is_empty():
		action = {"id": intent.preparedAction, "name": intent.name}
	var aim := _prepared_aim(state, intent)
	var result: Dictionary
	var block := StatusRules.action_block_reason(actor, action)
	if block.is_empty(): block = duo_partner_unavailable_reason(state, str(action.id))
	if not block.is_empty():
		result = _area_result(state, action, actor, aim, {"cells": [], "barriers": []})
		result["blockedRelease"] = true
		result["consumedControl"] = StatusRules.action_loss(actor)
		if str(result.consumedControl).is_empty():
			result["consumedControl"] = StatusRules.forced_control(actor).get("status", "")
		result.notes.append("Выпуск сорван · " + block)
		StatusRules.add_feedback(result, "Выпуск сорван · " + block)
	elif _has_authored_area(action):
		result = _apply_area(state, action, actor, aim, _prepared_projection(state, action, actor.cell, aim))
		if result.areaCells.is_empty():
			result.notes.append("Зона перекрыта.")
	elif _prepared_direct_available(state, action, intent):
		var target_cell := aim if _prepared_targets_cell(action, intent) else INVALID_CELL
		var target_id := str(intent.get("targetId", ""))
		if target_cell != INVALID_CELL and action.get("target") == "cell" and not action.has("surfaceTag") and not _spark_uses_surface(state, action, target_cell):
			target_id = _grid_occupant(state, target_cell)
		result = _preview_application(
			state, action, actor, unit_definition(state, target_id), target_cell,
			intent.get("secondaryCell", INVALID_CELL), intent.get("liftChoice", "throw"), false, false, true,
		)
		result["areaCells"] = _prepared_direct_cells(state, action, intent, aim)
	else:
		result = _area_result(state, action, actor, aim, {"cells": [], "barriers": []})
		result.notes.append("Цель подготовленного приёма недоступна.")
	result["mpCost"] = 0
	result["mpAfter"] = result.mpBefore
	result["inventoryCost"] = {}
	result["releaseCharge"] = true
	result["releaseAuthored"] = true
	result["aimMode"] = "cell" if _prepared_targets_cell(action, intent) else "unit"
	result["summary"] = describe_preview(state, result)
	return result


## The planner callback may supply a path, but only the resolver may consume
## an opportunity or choose the deterministic action/target pair.
static func automatic_command(state: Dictionary, planner: Callable = Callable()) -> Dictionary:
	var prepared := prepared_action(state)
	if not prepared.is_empty():
		return prepared
	var actor := unit_definition(state, current_unit_id(state))
	var lost := StatusRules.action_loss(actor)
	var forced := StatusRules.forced_control(actor)
	if lost.is_empty() and forced.is_empty():
		return {}
	var reply := _ai_idle_preview(state, actor, "", [])
	if not lost.is_empty():
		reply["automaticControl"] = "skip"
		reply["controlStatus"] = lost
		if state.get("charges", {}).has(str(actor.id)):
			reply["releaseCharge"] = true
			reply["blockedRelease"] = true
			reply["consumedControl"] = lost
		reply["summary"] = "%s пропускает действие · %s." % [actor.name, status_name(lost)]
	elif state.get("charges", {}).has(str(actor.id)):
		reply["automaticControl"] = str(forced.mode)
		reply["controlStatus"] = str(forced.status)
		reply["releaseCharge"] = true
		reply["blockedRelease"] = true
		reply["consumedControl"] = str(forced.status)
		reply["summary"] = "%s срывает подготовку · %s." % [actor.name, status_name(str(forced.status))]
	else:
		var options: Array[Dictionary] = []
		var ids: Array = actor.get("actions", []).duplicate()
		ids.sort()
		for action_id: String in ids:
			var action := command_definition(state, action_id)
			if not StatusRules.allows_forced_attack(forced.mode, action):
				continue
			var targets := eligible_target_ids(state, action_id) if planner.is_valid() else valid_target_ids(state, action_id)
			targets.sort()
			for id in targets:
				if unit_definition(state, id).has("worldItemId"):
					continue
				var row: Dictionary = planner.call(action_id, id) if planner.is_valid() else {"resolved": preview(state, action_id, id), "willExecute": true}
				var packet: Dictionary = row.get("resolved", {})
				if row.get("willExecute", false) and packet.get("ok", false) and packet.get("actionId") == action_id:
					options.append({"packet": packet, "cost": float(row.get("movementCost", 0.0))})
		if not options.is_empty():
			var index := 0
			if forced.mode == "confused":
				index = (DamageRules.locked_roll(state, actor, {"id": "forced_control"}, actor, INVALID_CELL, "confusion") - 1) % options.size()
			else:
				for candidate in range(1, options.size()):
					if float(options[candidate].cost) < float(options[index].cost): index = candidate
			reply = options[index].packet
		else:
			reply["summary"] = "%s выжидает · допустимой атаки нет." % actor.name
		reply["automaticControl"] = str(forced.mode)
		reply["controlStatus"] = str(forced.status)
		reply["summary"] = status_name(str(forced.status)) + " · " + str(reply.summary)
	StatusRules.add_feedback(reply, str(reply.summary))
	return reply


static func _prepared_targets_cell(action: Dictionary, intent: Dictionary) -> bool:
	return intent.get("aimMode", "") == "cell" or action.get("target") == "cell"


static func _prepared_direct_available(state: Dictionary, action: Dictionary, intent: Dictionary) -> bool:
	if _prepared_targets_cell(action, intent):
		return not _target_cells(state, intent.preparedAction, true, [intent.aim], true).is_empty()
	var id := str(intent.get("targetId", ""))
	if id not in _unit_target_ids(state, intent.preparedAction, true, true, true):
		return false
	if action.get("effect") == "lift_throw" and intent.get("liftChoice", "throw") == "throw":
		return _secondary_cell_available(state, action, unit_definition(state, id), intent.get("secondaryCell", INVALID_CELL))
	return true


static func _prepared_direct_cells(
	state: Dictionary, action: Dictionary, intent: Dictionary, aim: Vector2i,
) -> Array[Vector2i]:
	var mode := "cell" if _prepared_targets_cell(action, intent) else "unit"
	var cells := action_footprint(state, intent.preparedAction, aim, mode, str(intent.get("targetId", "")))
	var landing: Vector2i = intent.get("secondaryCell", INVALID_CELL)
	if action.get("effect") == "lift_throw" and intent.get("liftChoice", "throw") == "throw" \
			and _grid_inside(state, landing) and landing not in cells:
		cells.append(landing)
	return cells


static func _prepared_aim(state: Dictionary, intent: Dictionary) -> Vector2i:
	var follow := str(intent.get("followId", ""))
	if follow.is_empty():
		return intent.aim
	var target := unit_definition(state, follow)
	if int(target.get("hp", 0)) <= 0:
		return INVALID_CELL
	return target.get("cell", INVALID_CELL)


static func _prepared_projection(state: Dictionary, action: Dictionary, origin: Vector2i, aim: Vector2i) -> Dictionary:
	if aim == INVALID_CELL:
		return {"cells": [], "barriers": []}
	if action.get("areaShape") != "line" and not Area.aim_is_visible(state, action, origin, aim):
		return {"cells": [], "barriers": []}
	return Area.project(state, action, origin, aim)


static func _preview_application(
	state: Dictionary, action: Dictionary, actor: Dictionary, target: Dictionary,
	target_cell: Vector2i, secondary_cell: Vector2i, lift_choice: String, area_contact := false,
	assume_contact := false,
	already_paid := false,
) -> Dictionary:
	var direct := not area_contact and not assume_contact and _reactive_direct_contact(state, actor, target, action, target_cell)
	var cover := _cover_choice(state, target, str(action.id)) if direct else {}
	var receiver := unit_definition(state, str(cover.ownerId)) if not cover.is_empty() else target
	var packet := _contact_application(state, action, actor, receiver, target_cell, secondary_cell, lift_choice, area_contact, assume_contact)
	if already_paid:
		packet["mpCost"] = 0
		packet["mpAfter"] = packet.mpBefore
	if not cover.is_empty():
		packet["selectedTargetId"] = str(target.id)
		ReactionRules.spend(packet, cover, str(target.id), 1, int(cover.mpCost), "target_selected", ReactionRules.cause(state, packet))
		ReactionRules.add_feedback(packet, "%s перехватывает · цель: %s · −1 заряд%s" % [receiver.name, target.name,
			" · −%d MP" % cover.mpCost if cover.mpCost > 0 else ""], true)
	elif direct:
		var unavailable := ReactionRules.cover_sources(state, target)
		if not unavailable.is_empty():
			ReactionRules.add_feedback(packet, "Перехват · " + _cover_block(state, target, str(action.id), unavailable[0]))
	if direct and packet.get("hit", false):
		_append_counter(state, packet)
	elif direct and not ReactionRules.sources(receiver, "counter").is_empty():
		ReactionRules.add_feedback(packet, "Ответ не требуется · промах.")
	if not area_contact:
		packet["summary"] = describe_preview(state, packet)
	return packet


static func _reactive_direct_contact(state: Dictionary, actor: Dictionary, target: Dictionary, action: Dictionary, cell: Vector2i) -> bool:
	return state.has("grid") and cell == INVALID_CELL and not target.is_empty() and not target.has("worldItemId") \
		and actor.get("team") != target.get("team") and int(action.get("power", 0)) > 0 and not _has_authored_area(action) \
		and action.get("effect", "") not in ["duo_pulse", "lift_throw", "held_throw"] \
		and not (EffectRules.has_impact(action, EffectRules.Impact.CONDUCT) and _is_wet(state, target))


static func _cover_choice(state: Dictionary, target: Dictionary, action_id: String) -> Dictionary:
	for row in ReactionRules.cover_sources(state, target):
		if _cover_block(state, target, action_id, row).is_empty():
			return row
	return {}


static func _cover_block(state: Dictionary, target: Dictionary, action_id: String, row: Dictionary) -> String:
	var owner := unit_definition(state, str(row.ownerId))
	var reason := ReactionRules.unavailable(state, owner, target, row)
	if not reason.is_empty():
		return reason
	if not held_target_id(state, str(owner.id)).is_empty():
		return "Защитник удерживает бойца или предмет."
	if owner.id not in _unit_target_ids(state, action_id, true, true, true):
		return "Атака не достигает защитника с этой позиции."
	return ""


static func defense_intent(state: Dictionary, action: Dictionary, target: Dictionary, unit_aim: bool) -> Dictionary:
	var lines := PackedStringArray()
	var actor := unit_definition(state, current_unit_id(state))
	var recipient := target
	if unit_aim and _reactive_direct_contact(state, actor, target, action, INVALID_CELL):
		for row in ReactionRules.cover_sources(state, target):
			var owner := unit_definition(state, str(row.ownerId))
			var reason := _cover_block(state, target, str(action.id), row)
			if reason.is_empty():
				recipient = owner
				lines.append("Перехватит %s · 1 заряд" % owner.name)
				break
			lines.append("Перехват · " + reason)
		for row in ReactionRules.sources(recipient, "counter"):
			var reason := _counter_block(state, recipient, actor, row)
			var title := str(row.get("sourceName", "Ответ"))
			lines.append(title + " · сработает при попадании и выживании" if reason.is_empty() else title + " · " + reason)
	for row in ReactionRules.sources(recipient, "barrier"):
		if int(action.get("power", 0)) > 0:
			lines.append("%s · %d HP%s" % [status_name(str(row.statusId)), int(row.remaining),
				"" if ReactionRules.absorbs_action(row, action) else " · пропускает этот урон"])
	if not recipient.is_empty():
		var rule: Dictionary = action.get("overhealBarrier", {})
		var hp := int(recipient.get("hp", 0))
		var offer := ReactionRules.overheal_offer(recipient, TechniqueRules.direct_healing(action), rule, hp)
		if offer.get("improves", false):
			var amount := mini(TechniqueRules.direct_healing(action), int(recipient.maxHp) - hp)
			var healing := "Лечение +%d HP" % amount if amount > 0 else "HP полны"
			lines.append("%s · остаточный барьер %d HP" % [healing, offer.remaining])
		if recipient.get("abilityConditions", {}).get("anchorWhileShielded", false) and ReactionRules.own_barrier_remaining(recipient):
			lines.append("Несокрушимый · защищён от толчка, пока цел собственный барьер.")
		if int(action.get("power", 0)) > 0 and not ReactionRules.sources(recipient, "barrier").is_empty():
			for row in ReactionRules.sources(recipient, "event"):
				if row.event == "barrier_broken" and int(row.remaining) > 0:
					lines.append("%s · %s при разрушении барьера ударом врага." % [
						row.sourceName, status_name(str(row.statusIdOnEvent))])
	return {"targetId": recipient.get("id", ""), "lines": lines}


static func _counter_block(state: Dictionary, owner: Dictionary, attacker: Dictionary, row: Dictionary) -> String:
	var reason := ReactionRules.unavailable(state, owner, attacker, row)
	if not reason.is_empty():
		return reason
	var action := command_definition(state, str(row.actionId), str(owner.id))
	if action.is_empty() or action.get("target") != "enemy" or int(action.get("windup", 0)) > 0 \
			or not str(action.get("partnerId", "")).is_empty() or action_moves_actor(action) \
			or not _reactive_direct_contact(state, owner, attacker, action, INVALID_CELL):
		return "Нет подходящего одиночного ответного приёма."
	if int(owner.mp) < int(action.get("mpCost", 0)) + int(row.mpCost):
		return "Недостаточно MP для ответного приёма."
	var view := _reaction_actor_view(state, owner, str(row.actionId))
	if attacker.id not in valid_target_ids(view, str(row.actionId)):
		var restriction := StatusRules.action_block_reason(owner, action)
		return restriction if not restriction.is_empty() else "Ответ не достигает цели или его условия не выполнены."
	return ""


static func _reaction_actor_view(state: Dictionary, unit: Dictionary, action_id: String) -> Dictionary:
	var view := _ai_turn_view(state, unit)
	view.units[unit.id].actions = unit.actions.duplicate()
	if action_id not in unit.actions:
		view.units[unit.id].actions.append(action_id)
	return view


static func _append_counter(state: Dictionary, parent: Dictionary) -> void:
	var target := unit_definition(state, str(parent.targetId))
	if ReactionRules.sources(target, "counter").is_empty() or not StatusRules.reaction_block_reason(target).is_empty():
		return
	var before := response_state(state, parent)
	var defender := unit_definition(before, str(parent.targetId))
	var striker := unit_definition(before, str(parent.actorId))
	if int(defender.get("hp", 0)) <= 0 or int(striker.get("hp", 0)) <= 0:
		return
	for row in ReactionRules.sources(defender, "counter"):
		var reason := _counter_block(before, defender, striker, row)
		if not reason.is_empty():
			ReactionRules.add_feedback(parent, "Ответ · " + reason)
			continue
		var view := _reaction_actor_view(before, defender, str(row.actionId))
		var action := command_definition(view, str(row.actionId))
		# Responses use ordinary contact, including Guard and barriers. They do
		# not re-enter target selection or schedule a further response.
		var counter := _contact_application(view, action, defender, striker, INVALID_CELL, INVALID_CELL, "throw")
		if not counter.get("ok", false):
			continue
		counter["mpCost"] = int(counter.mpCost) + int(row.mpCost)
		counter["mpAfter"] = int(defender.mp) - int(counter.mpCost)
		counter["outOfTurn"] = true
		ReactionRules.spend(counter, row, striker.id, 1, int(counter.mpCost), "confirmed_contact", ReactionRules.cause(state, parent))
		var title := str(row.get("sourceName", ""))
		ReactionRules.add_feedback(counter, "%s отвечает%s · −1 заряд%s · без нового хода" % [defender.name,
			" · " + title if not title.is_empty() else "",
			" · −%d MP" % counter.mpCost if counter.mpCost > 0 else ""])
		counter["summary"] = describe_preview(before, counter)
		parent["counter"] = counter
		return


static func _contact_application(
	state: Dictionary, action: Dictionary, actor: Dictionary, target: Dictionary,
	target_cell: Vector2i, secondary_cell: Vector2i, lift_choice: String, area_contact := false,
	assume_contact := false,
) -> Dictionary:
	var actor_id := str(actor.id)
	var action_id := str(action.id)
	var target_id := str(target.get("id", ""))
	var resolved_target_id := target_id
	var effect_id := str(action.get("effect", "damage"))
	var partner_id := str(action.get("partnerId", ""))
	var partner := unit_definition(state, partner_id)
	var partner_mp_cost := int(action.get("partnerMpCost", 0))
	var partner_context := duo_partner_context(state, action_id)
	var item_cost := _item_cost(action_id)
	var result := {
		"ok": true,
		"stateTurn": int(state.get("turn", 1)),
		"stateHash": 0 if area_contact else hash(state),
		"statusRulesHash": 0 if area_contact else StatusRules.content_hash(),
		"actionConditionsHash": 0 if area_contact else hash(action.get("applicationConditions", {})),
		"effectConditionsHash": 0 if area_contact else EffectRules.conditions_hash(action),
		"actorId": actor_id,
		"actionId": action_id,
		"targetId": resolved_target_id,
		"targetCell": target_cell,
		"mpCost": int(action.get("mpCost", 0)),
		"mpBefore": int(actor.get("mp", 0)),
		"mpAfter": maxi(0, int(actor.get("mp", 0)) - int(action.get("mpCost", 0))),
		"partnerId": partner_id,
		"partnerRange": int(partner_context.get("range", 0)),
		"partnerDistance": int(partner_context.get("distance", -1)),
		"partnerMpCost": partner_mp_cost,
		"partnerMpBefore": int(partner.get("mp", 0)) if not partner.is_empty() else 0,
		"partnerMpAfter": maxi(0, int(partner.get("mp", 0)) - partner_mp_cost) if not partner.is_empty() else 0,
		"partnerDelay": int(action.get("partnerDelay", 0)),
		"damage": {},
		"fixedDamage": {},
		"setStatuses": {},
		"removeStatuses": {},
		"moves": {},
		"cellChanges": {},
		"restoreHp": {},
		"restoreMp": {},
		"inventoryCost": item_cost,
		"reaction": "",
		"notes": [],
		"secondaryCell": secondary_cell,
	}
	if not partner.is_empty():
		(result["notes"] as Array).append(
			"%s участвует в технике и задерживается в очереди." % str(partner.get("name", partner_id))
		)
	var world_throw := effect_id=="held_throw" and unit_definition(state,held_target_id(state,actor_id)).has("worldItemId")
	var steps: Array = action.get("effects", [])
	var terrain_item: bool = not item_cost.is_empty() and action.get("target", "") == "cell" \
		and str(action.get("effect", "")) == "effect_chain" and int(action.get("power", 0)) == 0 \
		and not steps.is_empty() and steps.all(func(step: Dictionary) -> bool: return step.get("operation") == "cell_patch")
	var contact_cell: Vector2i = target_cell if target_cell != INVALID_CELL else target.get("cell", INVALID_CELL)
	var surface := EffectRules.surface_reaction(state, action, contact_cell, not target.is_empty() or action.get("target") == "cell")
	var hostile: bool = not terrain_item and not target.is_empty() and not target.has("worldItemId") \
		and (actor.get("team") != target.get("team") or _confused_ally_contact(actor, target, action))
	result["hostile"] = hostile
	result["hitChance"] = 100
	result["hitRoll"] = 0
	result["hit"] = true
	result["critChance"] = 0
	result["critRoll"] = 0
	result["critical"] = false
	if hostile and not assume_contact:
		var hit_chance := _hit_chance(actor, target, action)
		var hit_roll := _locked_roll(state, actor, action, target, secondary_cell, "hit")
		var critical_chance := _critical_chance(actor, action)
		var critical_roll := _locked_roll(state, actor, action, target, secondary_cell, "crit")
		result["hitChance"] = hit_chance
		result["hitRoll"] = hit_roll
		result["hit"] = hit_roll <= hit_chance
		result["critChance"] = critical_chance
		result["critRoll"] = critical_roll
		result["critical"] = bool(result["hit"]) and critical_chance > 0 and critical_roll <= critical_chance
		if not bool(result["hit"]):
			result["contactEvents"] = {target_id: "miss"}
			(result["notes"] as Array).append("Промах. Предмет расходуется и действие заканчивается."
				if not item_cost.is_empty() else "Атака не попадает; MP и ход всё равно расходуются.")
			if not world_throw:
				if area_contact:
					EffectRules.apply_surface_reaction(state, result, surface)
				return result
	var power := _application_power(state, actor, action, result.notes)
	if power > 0 and effect_id != "lift_throw" and not world_throw and not resolved_target_id.is_empty():
		_set_damage(result, resolved_target_id, power)
	_apply_elemental_contact(state, result, action, actor, target, target_cell, power, area_contact)
	EffectRules.apply_surface_reaction(state, result, surface)
	match effect_id:
		"mechanism_charge":
			(result["notes"] as Array).append("Параметр предмета после хода · " + str(action.hint))
		"item_use":
			var hp_restore := int(action.get("hpRestore", 0))
			var mp_restore := int(action.get("mpRestore", 0))
			var revive_hp := int(action.get("reviveHp", 0))
			if int(target.get("hp", 0)) <= 0 and revive_hp > 0:
				(result["restoreHp"] as Dictionary)[target_id] = mini(
					int(target.get("maxHp", 1)), revive_hp
				)
				result["reaction"] = "Возвращение в бой"
			else:
				if hp_restore > 0:
					(result["restoreHp"] as Dictionary)[target_id] = mini(
						int(target.get("maxHp", 1)), int(target.get("hp", 0)) + hp_restore
					)
				if mp_restore > 0:
					(result["restoreMp"] as Dictionary)[target_id] = mini(
						int(target.get("maxMp", 0)), int(target.get("mp", 0)) + mp_restore
					)
		"gust":
			_set_push(state, result, actor, target, int(action.get("force", 0)))
		"guard":
			_set_status(result, target_id, "guard", 1, state)
		"defend":
			_set_status(result, target_id, "guard", 2 if target_id == actor_id else 1, state)
			result["reaction"] = "Оборона"
			(result["notes"] as Array).append("Ход завершается без атаки.")
		"held_guard":
			_set_status(result, actor_id, "guard", 2, state)
			result["reaction"] = "Удержание и оборона"
			(result["notes"] as Array).append("Цель остаётся поднятой; носитель защищается.")
		"held_lower":
			var lower_cell := _nearest_release_cell(state, actor_id)
			if lower_cell == INVALID_CELL:
				return _invalid_preview("Нет допустимой клетки, чтобы опустить цель.")
			result["releaseHold"] = {"carrierId": actor_id, "targetId": held_target_id(state, actor_id)}
			(result["moves"] as Dictionary)[held_target_id(state, actor_id)] = lower_cell
			result["reaction"] = "Цель опущена"
			(result["notes"] as Array).append("Освобождение: %s." % _cell_label(lower_cell))
		"held_throw":
			var held_id := held_target_id(state, actor_id)
			var held_target := unit_definition(state, held_id)
			result["releaseHold"] = {"carrierId": actor_id, "targetId": held_id}
			(result["moves"] as Dictionary)[held_id] = target_cell
			result["throwPath"] = [actor.get("cell", INVALID_CELL), target_cell]
			result["reaction"] = "Бросок удерживаемой цели"
			if held_target.has("worldItemId"):
				result["objectImpactCell"]=target_cell
				if not target.is_empty() and bool(result.hit):_add_damage(result,str(target.id),int(held_target.get("worldItemDamage",8)))
				if held_target.worldItemBreakable:_add_fixed_damage(result,held_id,1)
				elif not target.is_empty():
					(result["moves"] as Dictionary)[held_id]=_nearest_release_cell_for_units(state,state.units,str(target.id),held_id)
			elif str(actor.get("team", "")) != str(held_target.get("team", "")) and power > 0:
				_add_damage(result, held_id, power)
			var held_origin: Vector2i = actor.get("cell", INVALID_CELL)
			var held_fall := Terrain.fall_damage(state, held_origin, target_cell)
			if held_fall > 0:
				_add_fixed_damage(result, held_id, held_fall)
				result["fallDamage"] = held_fall
		"duo_pulse":
			result["reaction"] = "Грозовая связка"
			for raw_id in state.get("units", {}):
				var chained_id := str(raw_id)
				var chained := unit_definition(state, chained_id)
				if (
					chained_id == target_id
					or int(chained.get("hp", 0)) <= 0
					or str(chained.get("team", "")) == str(actor.get("team", ""))
					or not _shares_conduction_area(state, target, chained)
					or not _is_wet(state, chained)
				):
					continue
				_set_damage(result, chained_id, maxi(1, power - 2))
			(result["notes"] as Array).append("Связка проходит по мокрым врагам одной цепи.")
		"steam_breach":
			result["reaction"] = "Паровой пробой"
			_add_damage(result, target_id, 3)
			_remove_status(result, target_id, "frozen")
			_set_push(state, result, actor, target, int(action.get("force", 0)))
			if target.has("cell") and EffectRules.thaw_surface(state, result, target.cell):
				(result["notes"] as Array).append("Пар возвращает воду на связанные панели.")
		"lift_throw":
			var target_origin: Vector2i = target.get("cell", INVALID_CELL)
			if lift_choice == "lower":
				(result["moves"] as Dictionary)[target_id] = target_origin
				result["reaction"] = "Цель опущена"
			elif lift_choice == "hold":
				_set_status(result, actor_id, "guard", 2, state)
				result["setHold"] = {"carrierId": actor_id, "targetId": target_id}
				result["reaction"] = "Цель оставлена поднятой"
				(result["notes"] as Array).append("Цель больше не занимает исходную клетку.")
			else:
				var moves: Dictionary = result.get("moves", {})
				moves[target_id] = secondary_cell
				result["moves"] = moves
				result["throwPath"] = [target_origin, secondary_cell]
				result["reaction"] = "Подъём и бросок"
				if str(actor.get("team", "")) != str(target.get("team", "")) and power > 0:
					_add_damage(result, target_id, power)
				var fall := Terrain.fall_damage(state, target_origin, secondary_cell)
				if fall > 0:
					_add_fixed_damage(result, target_id, fall)
					result["fallDamage"] = int(result.get("fallDamage", 0)) + fall
					(result["notes"] as Array).append(
						"Падение с h%d на h%d наносит %d HP." % [
							Terrain.elevation(state, target_origin),
							Terrain.elevation(state, secondary_cell),
							fall,
						]
					)
				(result["notes"] as Array).append(
					"Приземление: %s." % _cell_label(secondary_cell)
				)
	EffectRules.apply_authored_effects(state, result, actor, target, action, target_cell, area_contact)
	if action_id not in [HELD_THROW_COMMAND, HELD_LOWER_COMMAND]:
		_strip_held_effects(state, result)
	_finalize_action_damage(state, result, actor, action)
	_filter_world_item_effects(state,result)
	if hostile and result.get("hit", false) and not target_id.is_empty() and target_id not in result.get("conductedDamage", {}):
		result["directDamageIds"] = [target_id]
	_apply_guard_preview(state, result, action, area_contact)
	return result


static func _application_power(state: Dictionary, actor: Dictionary, action: Dictionary, notes: Array = []) -> int:
	var power := maxi(0, int(action.get("power", 0)))
	if power > 0 and _has_status(actor, "overheated"):
		power += 2
		notes.append("Накал усиливает силу приёма на +2.")
	if power > 0:
		var bonus := StatusRules.power_bonus(actor)
		power = maxi(0, power + bonus)
		if bonus != 0: notes.append("Активные статусы меняют силу приёма на %+d." % bonus)
	var field_bonus := _field_power_bonus(state, actor, str(action.get("element", "")))
	if field_bonus > 0:
		power += field_bonus
		notes.append("Жар-фокус усиливает огонь на +%d." % field_bonus)
	return power


static func _apply_elemental_contact(
	state: Dictionary, result: Dictionary, action: Dictionary, actor: Dictionary,
	target: Dictionary, cell: Vector2i, power: int, _area_contact: bool,
) -> void:
	var mask := EffectRules.impacts(action)
	if mask == 0:
		return
	var effect := str(action.get("effect", ""))
	var target_id := str(target.get("id", ""))
	if not target_id.is_empty() and not target.has("worldItemId"):
		var wet := _is_wet(state, target)
		var frozen := _is_frozen(state, target)
		if (mask & EffectRules.Impact.QUENCH) and _has_status(target, "burning"):
			_remove_status(result, target_id, "burning")
			result["reaction"] = "Тушение"
		if mask & EffectRules.Impact.SOAK:
			_set_hostile_status(result, target, "wet", 2)
		if (mask & EffectRules.Impact.CHILL) and wet:
			if _set_hostile_status(result, target, "frozen", 1):
				_remove_status(result, target_id, "wet")
				if effect == "chill": _set_damage(result, target_id, power + 1)
				result["reaction"] = "Заморозка"
		elif (mask & EffectRules.Impact.HEAT) and _has_status(target, "frozen"):
			_remove_status(result, target_id, "frozen")
			result["reaction"] = "Оттепель"
			if effect == "kindle":
				_set_damage(result, target_id, power + 2)
				_set_push(state, result, actor, target, int(action.get("force", 0)))
				result["reaction"] = "Паровой импульс"
		elif (mask & EffectRules.Impact.HEAT) and effect == "kindle" and wet and not frozen:
			_remove_status(result, target_id, "wet")
			_set_damage(result, target_id, maxi(1, power - 2))
			result["reaction"] = "Испарение"
		elif (mask & EffectRules.Impact.IGNITE) and not wet and not frozen:
			_set_hostile_status(result, target, "burning", 2)
	if (mask & EffectRules.Impact.CONDUCT) == 0 or power <= 0:
		return
	var ground := target_id.is_empty() and _spark_uses_surface(state, action, cell)
	if not ground and (target_id.is_empty() or not _is_wet(state, target) or target.has("worldItemId")):
		return
	result["reaction"] = "Проводящая цепь"
	var source := {"id": "", "cell": cell} if ground else target
	for chained: Dictionary in state.get("units", {}).values():
		if not _can_chain_spark(state, source, chained, ground):
			continue
		var is_center: bool = ground and chained.get("cell", INVALID_CELL) == cell
		var chained_power := power if is_center else maxi(1, power - 1)
		_set_damage(result, str(chained.id), chained_power)
		var conduction: Dictionary = result.get("conductedDamage", {})
		conduction[str(chained.id)] = true
		result["conductedDamage"] = conduction
		var sources: Dictionary = result.get("conductionSources", {})
		sources[str(chained.id)] = source.get("cell", INVALID_CELL)
		result["conductionSources"] = sources


static func _apply_unit_effects(unit: Dictionary, resolved: Dictionary) -> void:
	# The same action projection feeds commit and the internal turn-end preview.
	# The caller owns the mutable unit copy; healing/revival semantics stay intact.
	var id := str(unit.get("id", ""))
	if unit.has("worldItemId") and not unit.get("worldItemBreakable",false):return
	if resolved.get("damage", {}).has(id):
		unit.hp = maxi(0, int(unit.get("hp", 0)) - int(resolved.damage[id]))
	if unit.has("worldItemId"):return
	if resolved.get("removeStatuses", {}).has(id) or resolved.get("setStatuses", {}).has(id):
		var had_control := StatusRules.has_hard_control(unit)
		var statuses: Dictionary = unit.get("statuses", {}).duplicate()
		for status in resolved.get("removeStatuses", {}).get(id, []): statuses.erase(str(status))
		for status in resolved.get("setStatuses", {}).get(id, {}): statuses[str(status)] = ((resolved.setStatuses[id][status] as Array).duplicate() as Variant) if resolved.setStatuses[id][status] is Array else int(resolved.setStatuses[id][status])
		unit.statuses = statuses
		StatusRules.remember_control_exit(unit, had_control)
	if unit.has("reactionState") or resolved.get("reactionStateChanges", {}).has(id):
		ReactionRules.apply_state(unit, resolved)
	if resolved.get("restoreHp", {}).has(id): unit.hp = clampi(int(resolved.restoreHp[id]), 0, int(unit.get("maxHp", 1)))
	if resolved.get("restoreMp", {}).has(id): unit.mp = clampi(int(resolved.restoreMp[id]), 0, int(unit.get("maxMp", 0)))


static func _apply_effect_packet(units: Dictionary, packet: Dictionary) -> void:
	for unit: Dictionary in units.values():
		_apply_unit_effects(unit, packet)
	for id: String in packet.get("moves", {}):
		if not units.has(id):
			continue
		var destination: Variant = packet.moves[id]
		if destination is Vector2i:
			units[id].cell = destination
		else:
			units[id].zone = int(destination)
	for event: Dictionary in packet.get("reactionEvents", []):
		var id: String = event.ownerId
		if event.kind == "cover" and units.has(id):
			units[id].mp = maxi(0, int(units[id].mp) - int(event.mp))


static func response_state(state: Dictionary, parent: Dictionary) -> Dictionary:
	var result := state.duplicate()
	result.units = state.units.duplicate(true)
	_apply_effect_packet(result.units, parent)
	var actor: Dictionary = result.units[parent.actorId]
	actor.mp = maxi(0, int(actor.mp) - int(parent.get("mpCost", 0)))
	var partner: Dictionary = result.units.get(parent.get("partnerId", ""), {})
	if not partner.is_empty():
		partner.mp = maxi(0, int(partner.mp) - int(parent.get("partnerMpCost", 0)))
	var changes: Dictionary = parent.get("cellChanges", {})
	return result if changes.is_empty() else Terrain.project_cell_changes(result, changes)


static func turn_end_preview(state: Dictionary, resolved: Dictionary) -> Dictionary:
	# Internal exact projection; do not expose it through the player intent UI,
	# which deliberately hides the action's hit/crit/damage before commit.
	if not resolved.get("ok", false) or resolved.get("blockedRelease", false): return {}
	var actor := unit_definition(state, str(resolved.get("actorId", "")))
	if actor.is_empty(): return {}
	var ids: Array = actor.get("statuses", {}).keys()
	for id in resolved.get("setStatuses", {}).get(str(actor.id), {}):
		if id not in ids: ids.append(id)
	var periodic := false
	for id in ids:
		if StatusRules.duration_after_preview(state, resolved, str(actor.id), str(id)) > 0 and int(StatusRules.definition(str(id)).get("turnEndHpChange", 0)) != 0:
			periodic = true
			break
	var cell: Vector2i = resolved.get("moves", {}).get(str(actor.id), actor.get("cell", INVALID_CELL)) if state.has("grid") else INVALID_CELL
	var patch: Dictionary = resolved.get("cellChanges", {}).get(Terrain.cell_key(cell), {})
	var fire := EffectRules.burning_surface(patch.tags) if patch.has("tags") else _on_burning_surface(state, cell)
	if not periodic and not fire: return {}
	var projected := actor.duplicate(true)
	_apply_unit_effects(projected, resolved)
	_apply_unit_effects(projected, resolved.get("counter", {}))
	return _turn_ending(projected, fire, StatusRules.fresh_control_statuses(resolved, str(actor.id)))


static func _turn_ending(actor: Dictionary, on_burning_surface: bool, retained: Array[String] = []) -> Dictionary:
	var ending := StatusRules.turn_end(actor, retained)
	if on_burning_surface:
		var damage := StatusRules.damage_after_resistance(actor, 2, "fire")
		ending["surfaceDamage"] = mini(int(ending.hp), damage)
		ending.hp = int(ending.hp) - int(ending.surfaceDamage)
	return ending


static func turn_end_description(actor: Dictionary, ending: Dictionary) -> String:
	if ending.is_empty() or int(ending.get("beforeHp", 0)) <= 0: return ""
	var parts := PackedStringArray()
	if not ending.healingNames.is_empty(): parts.append("%s: +%d HP" % [", ".join(ending.healingNames), ending.healing])
	if not ending.damageNames.is_empty(): parts.append("%s: −%d HP" % [", ".join(ending.damageNames), ending.damage])
	if ending.has("surfaceDamage"):
		parts.append("Горящая поверхность: −%d HP" % ending.surfaceDamage)
	if parts.is_empty():
		return ""
	var result := "Конец хода · %s · %s · HP %d → %d" % [
		actor.get("name", "?"), " · ".join(parts), ending.beforeHp, ending.hp]
	return result + " · без сознания" if int(ending.hp) == 0 else result


static func commit(state: Dictionary, resolved: Dictionary) -> Dictionary:
	if not StateSchema.first_error(state).is_empty():
		return state.duplicate(true)
	if not StateSchema.first_result_error(resolved).is_empty():
		return state.duplicate(true)
	if not bool(resolved.get("ok", false)):
		return state.duplicate(true)
	if resolved.has("stateTurn") and int(resolved.get("stateTurn", -1)) != int(state.get("turn", 1)):
		return state.duplicate(true)
	if resolved.has("stateHash") and int(resolved.get("stateHash", 0)) != hash(state):
		return state.duplicate(true)
	if resolved.has("statusRulesHash") and int(resolved.statusRulesHash) != StatusRules.content_hash():
		return state.duplicate(true)
	var condition_action := command_definition(state, str(resolved.get("actionId", "")))
	if resolved.has("actionConditionsHash") and int(resolved.actionConditionsHash) != hash(condition_action.get("applicationConditions", {})): return state.duplicate(true)
	if resolved.has("effectConditionsHash") and int(resolved.effectConditionsHash) != EffectRules.conditions_hash(condition_action): return state.duplicate(true)
	var releases_area := bool(resolved.get("releaseAuthored", false))
	var auto := str(resolved.get("automaticControl", ""))
	var source := unit_definition(state, current_unit_id(state))
	var control := "skip" if not StatusRules.action_loss(source).is_empty() else str(StatusRules.forced_control(source).get("mode", ""))
	if resolved.get("actorId") != source.get("id") or (not releases_area and control != auto):
		return state.duplicate(true)
	if releases_area:
		var intent: Dictionary = state.get("charges", {}).get(resolved.get("actorId", ""), {})
		if resolved.actorId != current_unit_id(state) or intent.get("preparedAction", "") != resolved.actionId:
			return state.duplicate(true)
	elif (auto.is_empty() or not str(resolved.get("actionId", "")).is_empty()) \
			and not action_condition_reason(state, str(resolved.get("actionId", "")), str(resolved.get("targetId", ""))).is_empty():
		return state.duplicate(true)
	var partner_id := str(resolved.get("partnerId", ""))
	if not partner_id.is_empty():
		var partner_before := unit_definition(state, partner_id)
		var action_before := command_definition(state, str(resolved.get("actionId", "")))
		if (
			partner_before.is_empty()
			or int(partner_before.get("hp", 0)) <= 0
			or str(action_before.get("partnerId", "")) != partner_id
			or int(partner_before.get("mp", 0)) < int(resolved.get("partnerMpCost", 0))
			or not duo_partner_unavailable_reason(
				state, str(resolved.get("actionId", ""))
			).is_empty()
		):
			return state.duplicate(true)
	var inventory_cost := resolved.get("inventoryCost", {}) as Dictionary
	var actor_id := str(resolved.get("actorId", ""))
	if not inventory_cost.is_empty():
		var actor_before := unit_definition(state, actor_id)
		var cost_item_id := str(inventory_cost.get("itemId", ""))
		var cost_count := maxi(1, int(inventory_cost.get("count", 1)))
		if actor_id != current_unit_id(state) or cost_item_id != condition_action.get("itemId", "") \
				or not _can_use_item(state, actor_before, condition_action) \
				or int(_item_inventory(state, actor_before).get(cost_item_id, 0)) < cost_count:
			return state.duplicate(true)
	var result := state.duplicate(true)
	var units: Dictionary = result.get("units", {})
	if str(resolved.get("actionId", "")).begins_with(Mechanisms.CHARGE_PREFIX):
		var charging_actor := current_unit_id(state)
		if resolved.get("actorId") != charging_actor or resolved.get("targetId") != charging_actor:
			return state.duplicate(true)
		var destination: Vector2i = resolved.get("moves", {}).get(charging_actor, units[charging_actor].cell)
		var charge_state := state
		if destination != units[charging_actor].cell:
			charge_state = state.duplicate(true)
			charge_state.units[charging_actor].cell = destination
			Mechanisms.advance(charge_state, 0.0)
		var charge := command_definition(charge_state, resolved.actionId)
		if charge.is_empty():
			return state.duplicate(true)
		var item: Dictionary = units[charge.heldItemId]
		item.worldItemProperties = Mechanisms.Parameters.with_assignment(item.get("worldItemProperties", {}), charge.propertyRule)
	_apply_effect_packet(units, resolved)
	var holds := (result.get("holds", {}) as Dictionary).duplicate(true)
	var released_target_id := ""
	var set_hold := resolved.get("setHold", {}) as Dictionary
	if not set_hold.is_empty():
		var carrier_id := str(set_hold.get("carrierId", ""))
		var held_id := str(set_hold.get("targetId", ""))
		if units.has(carrier_id) and units.has(held_id):
			holds[carrier_id] = held_id
			var held_unit: Dictionary = units[held_id]
			held_unit.erase("cell")
			units[held_id] = held_unit
	var release_hold := resolved.get("releaseHold", {}) as Dictionary
	if not release_hold.is_empty():
		released_target_id = str(release_hold.get("targetId", ""))
		holds.erase(str(release_hold.get("carrierId", "")))
	result = Terrain.apply_cell_changes(result, resolved.get("cellChanges", {}))
	var counter: Dictionary = resolved.get("counter", {})
	if not counter.is_empty():
		_apply_effect_packet(units, counter)
		units[counter.actorId].mp = maxi(0, int(units[counter.actorId].mp) - int(counter.mpCost))
		result = Terrain.apply_cell_changes(result, counter.get("cellChanges", {}))
	if not inventory_cost.is_empty():
		var user: Dictionary = units[actor_id]
		var inventory := _item_inventory(result, user).duplicate()
		var cost_item_id := str(inventory_cost.get("itemId", ""))
		var next_count := int(inventory.get(cost_item_id, 0)) - maxi(
			1, int(inventory_cost.get("count", 1))
		)
		if next_count > 0:
			inventory[cost_item_id] = next_count
		else:
			inventory.erase(cost_item_id)
		if user.team == "enemy":
			user["carriedItems"] = inventory
		else:
			result["inventory"] = inventory
	var ending_copy := ""
	result.erase("lastTurnKnockout")
	var source_actor := unit_definition(state, actor_id)
	var timing := TimeRules.action(condition_action, _self_recovery_actor(source_actor, resolved), unit_definition(state, partner_id))
	if units.has(actor_id):
		var actor: Dictionary = units[actor_id]
		var action := command_definition(state, str(resolved.get("actionId", "")))
		actor["mp"] = maxi(0, int(actor.get("mp", 0)) - int(resolved.get("mpCost", 0)))
		actor["nextAt"] = float(actor.get("nextAt", 0.0)) + float(timing.recovery)
		if resolved.get("prepareCharge", {}).has("preparedAction"):
			actor.nextAt = float(source_actor.nextAt) + float(timing.preparation)
		elif resolved.has("prepareCharge"):
			# A targeted warning leaves the threatened hero a turn. Other charges
			# keep their usual timing after the first living, free hero.
			var response_at := INF
			var threatened_id := str(resolved.prepareCharge.get("responseUnitId", ""))
			for unit: Dictionary in units.values():
				if unit.get("team") != "hero" or int(unit.get("hp", 0)) <= 0 or is_held(state, str(unit.id)):
					continue
				if unit.id == threatened_id:
					response_at = float(unit.nextAt)
					break
				response_at = minf(response_at, float(unit.nextAt))
			if is_finite(response_at): actor.nextAt = maxf(float(actor.nextAt), response_at + 0.01)
		if resolved.has("chargeDelay"):
			var charge_timing := TimeRules.action(action.merged({"delay": resolved.chargeDelay}, true), source_actor)
			actor.nextAt = float(source_actor.nextAt) + float(charge_timing.recovery)
		var had_control := StatusRules.has_hard_control(actor)
		var blocked_release := bool(resolved.get("blockedRelease", false))
		if not releases_area and not blocked_release:
			var ending := _turn_ending(actor, _on_burning_surface(result, actor.get("cell", INVALID_CELL)),
				StatusRules.fresh_control_statuses(resolved, actor_id))
			ending_copy = turn_end_description(actor, ending)
			if actor.get("team") == "hero" and int(ending.beforeHp) > 0 and int(ending.hp) == 0:
				result["lastTurnKnockout"] = ending_copy
			actor["hp"] = ending.hp
			actor["statuses"] = ending.statuses
			if actor.has("reactionState"):
				ReactionRules.apply_state(actor, {}, auto != "skip")
		elif blocked_release:
			var consumed_id := str(resolved.get("consumedControl", ""))
			if StatusRules.has(actor, consumed_id):
				var left := StatusRules.remaining(actor.statuses[consumed_id]) - 1
				if left == 0: actor.statuses.erase(consumed_id)
				else: actor.statuses[consumed_id] = left
		StatusRules.remember_control_exit(actor, had_control)
		if auto.is_empty() and not blocked_release and source_actor.get("controlRelief", false):
			actor.erase("controlRelief")
		units[actor_id] = actor
		# Effects are applied once. Reprice the remaining wait of other units
		# before adding any new partner action to the same schedule.
		for unit: Dictionary in units.values():
			var shift := _waiting_initiative(state, source_actor, unit)
			if not shift.is_empty():
				unit["nextAt"] = shift.at
	if not partner_id.is_empty() and units.has(partner_id):
		var partner: Dictionary = units[partner_id]
		partner["mp"] = maxi(
			0, int(partner.get("mp", 0)) - int(resolved.get("partnerMpCost", 0))
		)
		partner["nextAt"] = float(partner.get("nextAt", 0.0)) + float(timing.partner)
		units[partner_id] = partner
	_normalize_held_timeline(units, holds)
	if not released_target_id.is_empty():
		var still_held_ids: Array[String] = []
		for raw_held_id in holds.values():
			still_held_ids.append(str(raw_held_id))
		_advance_unit_past_current(units, released_target_id, still_held_ids)
	for raw_carrier_id in holds.keys():
		var carrier_id := str(raw_carrier_id)
		if not units.has(carrier_id) or int((units[carrier_id] as Dictionary).get("hp", 0)) > 0:
			continue
		var held_id := str(holds.get(carrier_id, ""))
		var release_cell := _nearest_release_cell_for_units(result, units, carrier_id, held_id)
		if units.has(held_id) and release_cell != INVALID_CELL:
			var held_unit: Dictionary = units[held_id]
			held_unit["cell"] = release_cell
			units[held_id] = held_unit
		holds.erase(carrier_id)
	result["holds"] = holds
	result["units"] = units
	_record_resistances(result, resolved, str(state.units.get(actor_id, {}).get("team", "")))
	if not counter.is_empty():
		_record_resistances(result, counter, str(units[counter.actorId].team))
	if resolved.get("passageSwitched", false):
		result["passageSwitched"] = true
	if resolved.has("prepareCharge"):
		if not result.has("charges"): result["charges"] = {}
		result.charges[actor_id] = resolved.prepareCharge.duplicate(true)
	if result.has("mechanisms"):
		var next_actor := unit_definition(result, current_unit_id(result))
		var previous_time := float(state.units.get(actor_id, {}).get("nextAt", 0.0))
		var elapsed := maxf(0.0, float(next_actor.get("nextAt", previous_time)) - previous_time)
		Mechanisms.advance(result, elapsed / 100.0)
	if result.has("charges"):
		_update_charges(result, actor_id if resolved.get("releaseCharge", false) else "")
	result["turn"] = int(result.get("turn", 1)) + 1
	var log_entries: Array = result.get("log", []).duplicate()
	var summary := str(resolved.get("summary", "Действие выполнено."))
	if not counter.is_empty(): summary += "\n" + str(counter.summary)
	if not ending_copy.is_empty() and not summary.contains(ending_copy): summary += "\n" + ending_copy
	log_entries.append(summary)
	result["log"] = log_entries
	return result


static func observed_resistances(state: Dictionary, team: String, target_id: String, kind: String) -> Dictionary:
	return state.get("observedResistances", {}).get(team, {}).get(target_id, {}).get(kind, {})


static func perceived_status_target(state: Dictionary, team: String, target: Dictionary) -> Dictionary:
	if target.is_empty() or target.get("team") == team:
		return target
	var projected := target.duplicate()
	projected.statusResistances = observed_resistances(state, team, str(target.id), "status")
	return projected


static func _record_resistances(state: Dictionary, resolved: Dictionary, team: String) -> void:
	if team not in ["hero", "enemy"]:
		return
	var contacts: Dictionary = resolved.get("elementalContacts", {})
	var statuses: Dictionary = resolved.get("statusResistanceContacts", {})
	if contacts.is_empty() and statuses.is_empty():
		return
	var all: Dictionary = state.get("observedResistances", {})
	var witnessed: Dictionary = all.get(team, {})
	var ids: Array = contacts.keys()
	for id in statuses:
		if id not in ids:
			ids.append(id)
	for id in ids:
		var target := unit_definition(state, str(id))
		if target.is_empty() or target.get("team") == team or target.has("worldItemId"):
			continue
		var entry: Dictionary = witnessed.get(id, {"damage": {}, "status": {}})
		if contacts.has(id):
			var element := str(contacts[id])
			entry.damage[element] = int(target.get("resistances", {}).get(element, 0))
		entry.status.merge(statuses.get(id, {}), true)
		witnessed[id] = entry
	all[team] = witnessed
	state["observedResistances"] = all


static func enemy_command(
	state: Dictionary,
	position_options: Array[Dictionary] = [],
	pursuit_routes: Callable = Callable(),
	explain := false,
	barrier_detour: Callable = Callable(),
	choose_passages: Callable = Callable(),
	movement_options: Callable = Callable(),
) -> Dictionary:
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var automatic := automatic_command(state)
	if not automatic.is_empty():
		return automatic
	if str(actor.get("team", "")) != "enemy":
		return _invalid_preview("Сейчас ход не врага.")
	var profile_id := str(actor.get("aiProfileId", "")).strip_edges()
	var profile := AiProfileCatalog.definition(profile_id)
	if profile.is_empty():
		profile = {
			"id": "fallback", "targetPriority": "lowest_hp",
			"actionPriority": "unit_order", "preferReactions": false,
			"lowHpThresholdPercent": 0, "lowHpBehavior": "keep_fighting",
			"positioningBehavior": "move_to_action",
		}
	var charge := _ai_charge_preview(state, actor, profile)
	if charge.is_empty():
		charge = _ai_passage_preview(state, actor, choose_passages)
	if not charge.is_empty():
		charge["aiProfileId"] = profile_id
		if explain:
			charge["aiDecision"] = {"reason": "charge", "summary": charge.summary}
			if charge.has("passageChoice"):
				charge.aiDecision.summary += "
Подход героев: %+d MOVE. Выигрыш союзников: %+d MOVE." % [charge.passageChoice.heroDelay, charge.passageChoice.allyGain]
		return charge
	var low_hp_command := (
		{}
		if not held_target_id(state, actor_id).is_empty()
		else _ai_low_hp_command(state, actor, profile)
	)
	if bool(low_hp_command.get("ok", false)):
		low_hp_command["aiProfileId"] = profile_id
		if explain: low_hp_command["aiDecision"] = {"reason": "low_hp", "alternatives": []}
		return low_hp_command
	var positions: Array[Dictionary] = [{
		"state": state,
		"destination": actor.get("cell", Vector2i.ZERO),
		"movementCost": 0,
	}]
	if (
		str(profile.get("positioningBehavior", "move_to_action")) != "hold_position"
		and not position_options.is_empty()
	):
		positions = position_options
	var ally_chain_targets: Array[Dictionary] = []
	if profile.get("avoidAllyChains", false):
		ally_chain_targets = _ai_ally_chain_targets(state, actor)
	var ally_charge_lane := _ai_ally_charge_lane(state, actor)
	var candidates: Array[Dictionary] = []
	var role := str(profile.get("tacticalRole", "standard"))
	var screen := _ai_guard_line(state, actor) if role == "defender" and state.has("grid") else {}
	var actions: Array[String] = command_ids_for_current_actor(state, state.has("grid"))
	var origin: Vector2i = actor.get("cell", Vector2i.ZERO)
	var origin_screen := _ai_guard_score(origin, screen)
	var has_ice_chain := false
	for option in positions:
		var positioned_state: Dictionary = option.get("state", state)
		var positioned_actor := unit_definition(positioned_state, actor_id)
		var destination: Vector2i = option.get("destination", origin)
		var movement_cost := maxf(0.0, float(option.get("movementCost", 0)))
		var blocks_ally_chain: bool = not ally_chain_targets.is_empty()
		for primary: Dictionary in ally_chain_targets:
			if not _can_chain_spark(positioned_state, primary, positioned_actor, str(primary.id).is_empty()):
				blocks_ally_chain = false
				break
		var position_cost := movement_cost * (10.0 / StatusRules.MOVE_POINTS_PER_STEP) + int(option.get("fallDamage", 0)) * 1000
		var screen_score := _ai_guard_score(destination, screen)
		# Keep an open chain when choosing between otherwise comparable attacks.
		if blocks_ally_chain:
			position_cost += 180
		var blocks_ally_charge := ally_charge_lane.has(destination)
		if blocks_ally_charge:
			position_cost += 180
		if screen_score > origin_screen and screen_score > position_cost:
			var path: Array[Vector2i] = []
			path.assign(option.get("movementPath", []))
			if path.size() > 1:
				var reposition := _ai_idle_preview(state, actor, "", path)
				_compose_movement_preview(reposition, actor_id, path, int(option.get("fallDamage", 0)))
				reposition["movementOnly"] = true
				reposition["summary"] = "%s прикрывает союзника: %s → %s." % [actor.name, _cell_label(origin), _cell_label(destination)]
				candidates.append({
					"score": screen_score - position_cost, "reacts": false, "movementCost": movement_cost,
					"tactics": {"friendlyRisk": 0, "distance": 0}, "roleScore": screen_score,
					"blocksAllyChain": blocks_ally_chain, "blocksAllyCharge": blocks_ally_charge,
					"key": "%04d|guard|%d:%d" % [movement_cost, destination.x, destination.y],
					"resolved": reposition,
				})
		# Movement options start at the origin. Keep the first viable setup and
		# still rank ordinary attacks and two-action reactions from every position.
		var ready_surfaces := {"skip_long_ice": has_ice_chain}
		var freeze_gains: Dictionary = {}
		for action_index in actions.size():
			var action_id := str(actions[action_index])
			var action := command_definition(positioned_state, action_id)
			if action.is_empty():
				continue
			if aims_at_cells(action):
				var builds_barrier: bool = role == "defender" and action.get("effects", []).any(func(effect: Dictionary) -> bool: return effect.get("blockMode") == "block")
				if builds_barrier and (screen.is_empty() or not barrier_detour.is_valid()):
					continue
				var item_command := is_item_command(action_id)
				var patches := _ai_item_terrain_steps(action) if item_command else {}
				for target_cell in valid_target_cells(positioned_state, action_id):
					var surface_score := 0
					var projected_item := {}
					if not patches.is_empty():
						projected_item = _ai_item_surface_preview(positioned_state, positioned_actor, action, patches, target_cell)
						surface_score = _ai_item_surface_score(
							positioned_state, positioned_actor, action, projected_item, ready_surfaces, movement_options,
						)
						if surface_score <= 0:
							continue
					var resolved := preview(
						positioned_state, action_id, "", INVALID_CELL, target_cell
					)
					if not bool(resolved.get("ok", false)):
						continue
					if _ai_area_conducts_through_ally(positioned_state, positioned_actor, action, resolved):
						continue
					var prepares: bool = resolved.get("prepareCharge", {}).has("preparedAction")
					var effects := resolved
					if builds_barrier or EffectRules.impacts(action) != 0 or (item_command and patches.is_empty()):
						effects = _ai_cell_application(positioned_state, positioned_actor, action, target_cell)
					var detour := 0.0
					if builds_barrier:
						detour = float(barrier_detour.call(positioned_state, screen.ally, effects.cellChanges))
						if detour <= 0:
							continue
					if destination != origin:
						var path: Array[Vector2i] = []
						for raw_cell in option.get("movementPath", [origin, destination]):
							if raw_cell is Vector2i:
								path.append(raw_cell)
						_compose_movement_preview(
							resolved, actor_id, path, int(option.get("fallDamage", 0))
						)
						resolved["summary"] = "Перемещение: %s → %s\n%s" % [
							_cell_label(origin), _cell_label(destination),
							describe_preview(positioned_state, resolved),
						]
					var occupant := unit_definition(positioned_state, _grid_occupant(positioned_state, target_cell))
					var ground_spark := _spark_uses_surface(positioned_state, action, target_cell)
					var primary := {"id": "", "cell": target_cell} if ground_spark else occupant
					var reaction := EffectRules.surface_reaction_kind(positioned_state, action, target_cell)
					var heats := reaction in ["thaw", "ignite_oil", "ignite_leaves"]
					if heats:
						surface_score = _ai_heat_score(positioned_state, positioned_actor, effects, ready_surfaces)
					elif reaction == "freeze" and not item_command:
						if not freeze_gains.has(target_cell):
							var freeze_gain := _ai_ice_setup_gain(positioned_state, positioned_actor, effects, ready_surfaces, movement_options)
							for patch: Dictionary in effects.cellChanges.values():
								freeze_gains[patch.cell] = freeze_gain
						var gain := int(freeze_gains.get(target_cell, 0))
						if gain > 0:
							# A prepared strike still outranks spending a turn to set up ice.
							surface_score = (
								mini(8000, 4000 + gain * 700) if profile.get("preferReactions", false)
								else 46000 + gain * 1500
							)
					elif item_command and (not prepares or patches.is_empty()) \
							and projected_item.get("cellChanges") != effects.cellChanges:
						surface_score = _ai_item_surface_score(
							positioned_state, positioned_actor, action, effects, ready_surfaces, movement_options,
						)
					if (heats or item_command) and surface_score <= 0:
						continue
					var reacts: bool = bool(profile.get("preferReactions", false)) and (
						ground_spark or (not reaction.is_empty() and not effects.get("cellChanges", {}).is_empty())
						or (not occupant.is_empty() and _has_reaction_setup(positioned_state, occupant, action)))
					var tactics := _ai_tactical_score(positioned_state, positioned_actor, primary, action, profile, reacts, ground_spark)
					if tactics.friendlyRisk > 0 or (ground_spark and tactics.chainFoes == 0):
						continue
					var base_index := actions.find(str(action.get("baseActionId", action_id)))
					var score := _ai_action_score(action, base_index if base_index >= 0 else action_index, actions.size(), profile) + surface_score
					if not occupant.is_empty() and occupant.team != positioned_actor.team:
						score += _ai_target_score(positioned_state, positioned_actor, occupant, profile)
					var role_score := mini(detour, 6) * 6000 + screen_score
					if int(action.get("power", 0)) > 0:
						role_score += _ai_attack_roles(positioned_state, positioned_actor, occupant, profile)
					score += int(tactics.score) - position_cost + role_score + _ai_area_score(positioned_state, positioned_actor, resolved)
					candidates.append({
						"score": score, "reacts": reacts, "movementCost": movement_cost, "tactics": tactics, "roleScore": role_score, "barrierDetour": detour,
						"blocksAllyChain": blocks_ally_chain, "blocksAllyCharge": blocks_ally_charge,
						"key": "%04d|%s|cell:%d:%d|%d:%d" % [
							movement_cost, action_id, target_cell.x, target_cell.y,
							destination.x, destination.y,
						],
						"resolved": resolved,
					})
				if action.get("target") == "cell": continue
			for target_id in valid_target_ids(positioned_state, action_id):
				var target := unit_definition(positioned_state, target_id)
				if (
					str(action.get("effect", "")) == "lift_throw"
					and str(target.get("team", "")) == str(positioned_actor.get("team", ""))
				):
					continue
				if EffectRules.has_impact(action, EffectRules.Impact.IGNITE) and target.has("cell") and _grid_cell_has_tag(positioned_state, target.cell, "oil"):
					var fire_cells := linked_surface_cells(positioned_state, target.cell)
					if _ai_fire_pressure(positioned_state, positioned_actor, fire_cells) < 0:
						continue
				var secondary_cells: Array[Vector2i] = [INVALID_CELL]
				if str(action.get("effect", "")) == "lift_throw":
					secondary_cells = valid_secondary_cells(positioned_state, action_id, target_id)
				for secondary_cell in secondary_cells:
					var resolved := preview(positioned_state, action_id, target_id, secondary_cell)
					if not bool(resolved.get("ok", false)):
						continue
					if _ai_area_conducts_through_ally(positioned_state, positioned_actor, action, resolved):
						continue
					if destination != origin:
						var path: Array[Vector2i] = []
						for raw_cell in option.get("movementPath", [origin, destination]):
							if raw_cell is Vector2i:
								path.append(raw_cell)
						_compose_movement_preview(
							resolved, actor_id, path, int(option.get("fallDamage", 0))
						)
						resolved["summary"] = "Перемещение: %s → %s\n%s" % [
							_cell_label(origin), _cell_label(destination),
							describe_preview(positioned_state, resolved),
						]
					var score := _ai_action_score(action, action_index, actions.size(), profile)
					score += _ai_target_score(
						positioned_state, positioned_actor, target, profile,
					)
					var reacts := bool(profile.get("preferReactions", false)) and _has_reaction_setup(positioned_state, target, action)
					var tactics := _ai_tactical_score(positioned_state, positioned_actor, target, action, profile, reacts)
					if tactics.friendlyRisk > 0:
						continue
					var role_score := screen_score + _ai_attack_roles(positioned_state, positioned_actor, target, profile)
					var slide := _ai_ice_push_length(positioned_state, positioned_actor, target, action)
					if slide > 0:
						score += 48000 + slide * 1500
					score += int(tactics.score) - position_cost + role_score + _ai_area_score(positioned_state, positioned_actor, resolved)
					candidates.append({
						"score": score, "reacts": reacts, "movementCost": movement_cost, "tactics": tactics, "roleScore": role_score,
						"blocksAllyChain": blocks_ally_chain, "blocksAllyCharge": blocks_ally_charge,
						"key": "%04d|%s|%s|%d:%d|%d:%d" % [
							movement_cost, action_id, target_id, destination.x, destination.y,
							secondary_cell.x, secondary_cell.y,
						],
						"resolved": resolved,
					})
		has_ice_chain = has_ice_chain or ready_surfaces.get("found_long_ice", false)
	if candidates.is_empty():
		var pursuit := _ai_pursuit_preview(state, actor, profile, positions, pursuit_routes)
		if not bool(pursuit.get("ok", false)):
			pursuit = _ai_idle_preview(state, actor, "", [])
			pursuit["summary"] = "%s пропускает ход: нет доступного действия или пути к цели." % actor.get("name", actor_id)
			if explain: pursuit["aiDecision"] = {"reason": "wait", "alternatives": []}
		elif explain:
			pursuit["aiDecision"] = {
				"reason": "pursuit", "alternatives": [],
				"targetId": pursuit.get("approachTargetId", pursuit.get("targetId", "")),
			}
		pursuit["aiProfileId"] = profile_id
		return pursuit
	candidates.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if int(left.get("score", 0)) != int(right.get("score", 0)):
			return int(left.get("score", 0)) > int(right.get("score", 0))
		return str(left.get("key", "")) < str(right.get("key", ""))
	)
	var selected := (candidates[0].get("resolved", {}) as Dictionary).duplicate(true)
	selected["aiProfileId"] = profile_id
	if explain:
		var alternatives: Array[Dictionary] = []
		for index in mini(3, candidates.size()):
			var candidate := candidates[index]
			var resolved: Dictionary = candidate.resolved
			alternatives.append({
				"actionId": resolved.get("actionId", ""), "targetId": resolved.get("targetId", ""),
				"targetCell": resolved.get("targetCell", INVALID_CELL),
				"destination": resolved.get("moves", {}).get(actor_id, origin),
				"score": candidate.score, "movementCost": candidate.movementCost, "roleScore": candidate.roleScore, "barrierDetour": candidate.get("barrierDetour", 0),
			"reactionPreferred": candidate.reacts and int(candidate.tactics.friendlyRisk) == 0,
			"friendlyRisk": candidate.tactics.friendlyRisk, "distance": candidate.tactics.distance,
				"blocksAllyChain": candidate.blocksAllyChain, "blocksAllyCharge": candidate.blocksAllyCharge,
			})
		selected["aiDecision"] = {
			"reason": "action", "alternatives": alternatives, "tacticalRole": role,
			"allyChainAvailable": not ally_chain_targets.is_empty(),
			"allyChargeAvailable": not ally_charge_lane.is_empty(),
			"targetPriority": profile.get("targetPriority", ""), "actionPriority": profile.get("actionPriority", ""),
		}
	return selected


static func _ai_guard_line(state: Dictionary, actor: Dictionary) -> Dictionary:
	var allies: Array[Dictionary] = []
	var threats: Array[Dictionary] = []
	for unit: Dictionary in state.units.values():
		if unit.id == actor.id or int(unit.get("hp", 0)) <= 0 or not unit.has("cell") or is_held(state, unit.id):
			continue
		if unit.team == actor.team:
			allies.append(unit)
		elif unit.team == "hero":
			threats.append(unit)
	# Every defender uses its nearest ally under pressure. The ID tie-break
	# makes the result independent of instance insertion order.
	var nearest := {}
	var best := 1000000
	var key := ""
	for ally in allies:
		for threat in threats:
			var score := _ai_distance(state, ally, threat) * 4 + _ai_distance(state, actor, ally)
			var pair := "%s|%s" % [ally.id, threat.id]
			if score < best or (score == best and pair < key):
				nearest = {"ally": ally.cell, "threat": threat.cell}
				best = score
				key = pair
	return nearest


static func _ai_guard_score(cell: Vector2i, screen: Dictionary) -> int:
	if screen.is_empty():
		return 0
	var ally: Vector2i = screen.ally
	var threat: Vector2i = screen.threat
	var axis := Vector2(threat - ally)
	if axis.length_squared() < 4.0:
		return 0
	var forward := axis.normalized()
	var offset := Vector2(cell - ally)
	var depth := clampf(axis.length() - 1.0, 1.0, 2.0)
	var intercept := forward * depth
	# Allow progress toward the lane over several turns. The destination and
	# every step toward it still come from shared movement rules.
	var miss := (offset - intercept).length()
	return maxi(1, roundi(13000.0 / (1.0 + miss * miss)))


static func _ai_attack_roles(state: Dictionary, actor: Dictionary, target: Dictionary, profile: Dictionary) -> int:
	var primary := _ai_role_attack_score(state, actor, target, str(profile.get("tacticalRole", "")))
	var secondary := _ai_role_attack_score(state, actor, target, str(profile.get("secondaryRole", "")))
	return primary + roundi(float(secondary) * 0.5)


static func _ai_role_attack_score(state: Dictionary, actor: Dictionary, target: Dictionary, role: String) -> int:
	if role not in ["assault", "flanker", "saboteur", "archer", "mage"] or not actor.has("cell") or not target.has("cell") or target.team == actor.team:
		return 0
	if role == "assault":
		return maxi(0, 4 - _ai_distance(state, actor, target)) * 65
	if role in ["archer", "mage"]:
		return mini(4, _ai_distance(state, actor, target)) * 90
	var approach := Vector2(actor.cell - target.cell).normalized()
	var best := 0
	var has_ally := false
	for ally: Dictionary in state.units.values():
		if ally.team != actor.team or ally.id == actor.id or int(ally.hp) <= 0 or not ally.has("cell") or is_held(state, ally.id):
			continue
		var offset := Vector2(ally.cell - target.cell)
		if offset.length_squared() > 16.0:
			continue
		has_ally = true
		best = maxi(best, roundi((1.0 - approach.dot(offset.normalized())) * 320.0))
	if has_ally:
		return best
	# A solitary flanker prefers the side with less immediate retaliation.
	for other: Dictionary in state.units.values():
		if other.id != target.id and other.team == target.team and int(other.hp) > 0 and other.has("cell") and not is_held(state, other.id):
			best -= maxi(0, 3 - _ai_distance(state, actor, other)) * 180
	return best


static func _ai_pursuit_preview(
	state: Dictionary,
	actor: Dictionary,
	profile: Dictionary,
	positions: Array[Dictionary],
	pursuit_routes: Callable,
) -> Dictionary:
	if str(profile.get("positioningBehavior", "move_to_action")) == "hold_position":
		return {}
	var actor_id := str(actor.get("id", ""))
	var origin: Vector2i = actor.get("cell", Vector2i.ZERO)
	var targets: Array[Dictionary] = []
	for raw_id in state.get("units", {}):
		var resolved_target_id := str(raw_id)
		var target := unit_definition(state, resolved_target_id)
		if (
			int(target.get("hp", 0)) <= 0
			or str(target.get("team", "")) == str(actor.get("team", ""))
			or not target.has("cell")
		):
			continue
		targets.append({
			"id": resolved_target_id,
			"score": _ai_target_score(state, actor, target, profile),
		})
	if targets.is_empty():
		return {}
	targets.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		if int(left.get("score", 0)) != int(right.get("score", 0)):
			return int(left.get("score", 0)) > int(right.get("score", 0))
		return str(left.get("id", "")) < str(right.get("id", ""))
	)
	var target_id := str(targets[0].id)
	var route: Dictionary = {}
	if pursuit_routes.is_valid():
		var routes: Dictionary = pursuit_routes.call()
		target_id = ""
		for target in targets:
			route = routes.get(str(target.id), {})
			if route.has(origin):
				target_id = str(target.id)
				break
		if target_id.is_empty(): return {}
	var best_destination := origin
	var best_distance := float(route[origin]) if not route.is_empty() else float(_ai_distance(state, actor, unit_definition(state, target_id)))
	var best_cost := 0.0
	var best_path: Array[Vector2i] = []
	var best_fall := 0
	var best_state := state
	for option in positions:
		var positioned_state: Dictionary = option.get("state", state)
		var destination: Vector2i = option.get("destination", origin)
		var movement_cost := maxf(0.0, float(option.get("movementCost", 0)))
		var distance := float(route.get(destination, 1000000)) if not route.is_empty() else float(_ai_distance(
			positioned_state, unit_definition(positioned_state, actor_id), unit_definition(positioned_state, target_id)))
		var tied := distance == best_distance and best_destination != origin and (
			movement_cost < best_cost or (movement_cost == best_cost and destination < best_destination))
		if distance < best_distance or tied:
			best_destination = destination
			best_distance = distance
			best_cost = movement_cost
			best_state = positioned_state
			best_path.clear()
			for raw_cell in option.get("movementPath", [origin, destination]):
				if raw_cell is Vector2i:
					best_path.append(raw_cell)
			best_fall = int(option.get("fallDamage", 0))
	if best_destination == origin:
		return {}
	var actor_name := str(actor.get("name", actor_id))
	var target_name := str(unit_definition(state, target_id).get("name", target_id))
	for raw_action_id in actor.get("actions", []):
		var defend_id := str(raw_action_id)
		if str(command_definition(best_state, defend_id).get("effect", "")) != "defend":
			continue
		if actor_id not in valid_target_ids(best_state, defend_id):
			continue
		var defended := preview(best_state, defend_id, actor_id)
		if not bool(defended.get("ok", false)):
			continue
		_compose_movement_preview(defended, actor_id, best_path, best_fall)
		defended["approachTargetId"] = target_id
		defended["approachDestination"] = best_destination
		defended["approachPath"] = best_path.duplicate()
		defended["approachWillExecute"] = false
		defended["approachFallbackDefend"] = true
		defended["summary"] = "%s приближается к %s: %s → %s. Затем применяет Защиту." % [
			actor_name, target_name, _cell_label(origin), _cell_label(best_destination),
		]
		if best_fall > 0:
			defended["summary"] += "\nПадение по пути наносит %d HP." % best_fall
		return defended
	var result := _ai_idle_preview(state, actor, target_id, best_path)
	result["movementOnly"] = true
	result["summary"] = "%s приближается к %s: %s → %s. Ход завершается без атаки." % [
		actor_name, target_name, _cell_label(origin), _cell_label(best_destination),
	]
	_compose_movement_preview(result, actor_id, best_path, best_fall)
	if best_fall > 0:
		result["summary"] += "\nПадение по пути наносит %d HP." % best_fall
	return result


static func _ai_passage_preview(state: Dictionary, actor: Dictionary, choose_passages: Callable) -> Dictionary:
	var rule: Dictionary = state.get("passageRule", {})
	if rule.is_empty() or not actor.has("cell") or not state.has("grid") 		or str(actor.get("templateId", actor.id)) != str(rule.templateId) or state.get("passageSwitched", false):
		return {}
	var origin: Vector2i = actor.cell
	var pending: Dictionary = state.get("charges", {}).get(actor.id, {})
	var blocked := StatusRules.action_block_reason(actor, action_definition("shift_passage"))
	if not blocked.is_empty():
		if not pending.has("openCell"):
			return {}
		var release := _ai_idle_preview(state, actor, "", [])
		release["releaseCharge"] = true
		release["blockedRelease"] = true
		release["summary"] = "%s: подготовка сорвана · %s" % [rule.name, blocked]
		StatusRules.add_feedback(release, str(release.summary))
		return release
	if pending.is_empty():
		for intent: Dictionary in state.get("charges", {}).values():
			if intent.has("openCell"):
				return {}
		if _charge_interrupted(state, actor, origin):
			return {}
		var pair := _passage_pair(state, rule, origin, choose_passages)
		if pair.is_empty():
			return {}
		var result := _ai_idle_preview(state, actor, "", [])
		result["prepareCharge"] = {
			"cells": [pair.closeCell], "openCell": pair.openCell, "origin": origin, "name": rule.name,
			"hint": "красный закроется, бирюзовый откроется · сдвинь врага или займи красную клетку",
		}
		if pair.has("heroDelay"):
			result["passageChoice"] = pair
		result["summary"] = "%s · %s закроется, %s откроется. Сдвиньте запрудника или займите красную клетку." % [
			rule.name, _cell_label(pair.closeCell), _cell_label(pair.openCell),
		]
		return result
	if not pending.has("openCell"):
		return {}
	var close_cell: Vector2i = pending.cells[0]
	var open_cell: Vector2i = pending.openCell
	var resolved := _ai_idle_preview(state, actor, "", [])
	resolved["releaseCharge"] = true
	resolved["chargeDelay"] = int(rule.delay)
	if not _passages_can_switch(state, rule, close_cell, open_cell):
		resolved["summary"] = "%s: подготовка сорвана. Проходы не изменились." % rule.name
		return resolved
	_apply_authored_effects(state, resolved, actor, {}, {"effects": [rule.closeEffect]}, close_cell)
	_apply_authored_effects(state, resolved, actor, {}, {"effects": [rule.openEffect]}, open_cell)
	resolved["chargeTargetCell"] = close_cell
	resolved["passageSwitched"] = true
	resolved["summary"] = "Проход %s закрыт, %s открыт." % [_cell_label(close_cell), _cell_label(open_cell)]
	return resolved


static func _passage_pair(state: Dictionary, rule: Dictionary, origin: Vector2i, choose_passages: Callable) -> Dictionary:
	var candidates: Array = rule.get("candidates", []).duplicate()
	var fixed := candidates.is_empty()
	if fixed:
		candidates = [rule.closeCell, rule.openCell]
	else:
		candidates.sort()
	var pairs: Array[Dictionary] = []
	for close_cell: Vector2i in candidates:
		if (fixed and close_cell != rule.closeCell) or Terrain.action_distance(state, origin, close_cell) > int(rule.range):
			continue
		for open_cell: Vector2i in candidates:
			if (fixed and open_cell != rule.openCell) or Terrain.action_distance(state, origin, open_cell) > int(rule.range):
				continue
			if _passages_can_switch(state, rule, close_cell, open_cell):
				pairs.append({"closeCell": close_cell, "openCell": open_cell})
	if pairs.is_empty():
		return {}
	if fixed:
		return pairs[0]
	return choose_passages.call(state, pairs) if choose_passages.is_valid() else {}


static func _passages_can_switch(state: Dictionary, rule: Dictionary, close_cell: Vector2i, open_cell: Vector2i) -> bool:
	var field_blocks: Dictionary = state.get("fieldGeometry", {}).get("blocked", {})
	var passages: Dictionary = state.get("mechanismPassages", {})
	var close_definition := Terrain.cell_definition(state, close_cell)
	return (not rule.closeEffect.is_empty() and not rule.openEffect.is_empty()
		and not passages.has(close_cell) and not passages.has(open_cell)
		and not close_definition.is_empty() and not close_definition.get("blocked", true)
		and Terrain.cell_definition(state, open_cell).get("blocked", false)
		and not field_blocks.has(open_cell) and _grid_occupant(state, close_cell).is_empty())


static func _ai_charge_preview(state: Dictionary, actor: Dictionary, profile: Dictionary) -> Dictionary:
	var rule: Dictionary = state.get("chargeRule", {})
	if rule.is_empty() or not actor.has("cell") or not state.has("grid") \
		or str(actor.get("templateId", actor.id)) != str(rule.get("templateId", "")):
		return {}
	var actor_id := str(actor.id)
	var action: Dictionary = rule.action
	var origin: Vector2i = actor.cell
	var pending: Dictionary = state.get("charges", {}).get(actor_id, {})
	var result := _ai_idle_preview(state, actor, "", [])
	var action_name := str(action.name)
	var block := StatusRules.action_block_reason(actor, action)
	if block.is_empty(): block = StatusRules.movement_block_reason(actor)
	if not block.is_empty():
		if pending.is_empty(): return {}
		result["releaseCharge"] = true
		result["blockedRelease"] = true
		result["chargeDelay"] = int(action.delay)
		result["summary"] = "Выпуск сорван · " + block
		StatusRules.add_feedback(result, str(result.summary))
		return result
	if not pending.is_empty():
		result["releaseCharge"] = true
		result["chargeTargetCell"] = pending.cells[-1]
		result["chargeDelay"] = int(action.delay)
		var path := _open_charge_path(state, actor, pending.cells)
		var target_id := ""
		if not path.is_empty():
			target_id = _grid_occupant(state, path[-1])
		if not target_id.is_empty():
			var target := unit_definition(state, target_id)
			path.pop_back()
			if target.team != actor.team and not target.has("worldItemId"):
				var hit := _locked_roll(state, actor, action, target, target.cell, "hit") <= _hit_chance(actor, target, action)
				if hit:
					result["critical"] = _locked_roll(state, actor, action, target, target.cell, "crit") <= _critical_chance(actor, action)
					result.damage[target_id] = int(action.power)
					var impact_actor := actor.duplicate()
					impact_actor.cell = path[-1]
					_apply_authored_effects(state, result, impact_actor, target, action, target.cell)
					_finalize_action_damage(state, result, actor, action)
					result["directDamageIds"] = [target_id]
					_apply_guard_preview(state, result, action)
				result["targetId"] = target_id
				result["summary"] = "%s · %s: %s" % [action_name, target.name, "−%d HP" % result.damage.get(target_id, 0) if hit else "промах"]
				if result.moves.has(target_id):
					result.summary += " · отброшен на %s" % _cell_label(result.moves[target_id])
			else:
				result["summary"] = "%s остановлен препятствием." % action_name
		else:
			result["summary"] = "%s: %s" % [action_name, "путь перекрыт" if path.size() <= 1 else "полоса пуста"]
		if path.size() > 1:
			_compose_movement_preview(result, actor_id, path, Terrain.path_fall_damage(state, path))
		return result
	if _charge_interrupted(state, actor, origin):
		return {}
	var aim := _charge_target(state, actor, int(action.range), profile)
	if not aim.is_empty():
		result["prepareCharge"] = {"cells": aim.cells, "origin": origin, "name": action_name}
		if profile.get("targetPriority") == "isolated":
			result.prepareCharge["responseUnitId"] = aim.target.id
			result["summary"] = "%s · цель: %s. Покиньте отмеченную полосу." % [action_name, aim.target.name]
		else:
			result["summary"] = "%s готовится. Покиньте отмеченную полосу." % action_name
		return result
	return {}


static func _open_charge_path(state: Dictionary, actor: Dictionary, cells: Array) -> Array[Vector2i]:
	var path: Array[Vector2i] = [actor.cell]
	for cell: Vector2i in cells:
		var ground := Terrain.cell_definition(state, cell)
		if ground.is_empty() or ground.get("blocked", false) \
			or cell == state.grid.get("focus", {}).get("cell", INVALID_CELL) \
			or not Terrain.can_step(state, path[-1], cell, int(actor.get("jumpHeight", 0))):
			break
		path.append(cell)
		if not _grid_occupant(state, cell).is_empty(): break
	return path


static func _charge_target(state: Dictionary, actor: Dictionary, reach: int, profile: Dictionary) -> Dictionary:
	var origin: Vector2i = actor.cell
	var best := {}
	var best_score := -INF
	var prefer_isolated := str(profile.get("targetPriority", "")) == "isolated"
	for axis: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var line: Array[Vector2i] = []
		for step in range(1, reach + 1):
			line.append(origin + axis * step)
		var path := _open_charge_path(state, actor, line)
		var distance := path.size() - 1
		if distance < 2: continue
		var target := unit_definition(state, _grid_occupant(state, path[-1]))
		if target.get("team") != "hero": continue
		var score := _ai_target_score(state, actor, target, profile) if prefer_isolated else -distance
		if score > best_score:
			best = {"cells": path.slice(1), "target": target}
			best_score = score
	return best


static func _charge_interrupted(state: Dictionary, actor: Dictionary, origin: Vector2i) -> bool:
	return int(actor.get("hp", 0)) <= 0 or actor.get("cell", INVALID_CELL) != origin \
		or is_held(state, str(actor.id)) or not held_target_id(state, str(actor.id)).is_empty() \
		or not StatusRules.preparation_interrupt(actor).is_empty()


static func _update_charges(state: Dictionary, consumed: String) -> void:
	var charges: Dictionary = state.charges
	charges.erase(consumed)
	for id: String in charges.keys():
		var intent: Dictionary = charges[id]
		var actor := unit_definition(state, id)
		var authored := intent.has("preparedAction")
		var action := command_definition(state, intent.preparedAction, id) if authored else {}
		var aim := _prepared_aim(state, intent) if authored else INVALID_CELL
		var area := authored and _has_authored_area(action)
		if _charge_interrupted(state, actor, intent.origin) or (area and aim == INVALID_CELL):
			var control := StatusRules.preparation_interrupt(actor)
			state.log.append("%s: подготовка сорвана%s." % [intent.name, " · " + status_name(control) if not control.is_empty() else ""])
			charges.erase(id)
		elif authored:
			if area:
				var projection := _prepared_projection(state, action, actor.cell, aim)
				intent["cells"] = projection.cells + projection.barriers
				intent["hint"] = "Зона перекрыта" if intent.cells.is_empty() else "Сработает на отмеченном месте в очереди"
			else:
				var view := _ai_turn_view(state, actor)
				var available := _prepared_direct_available(view, action, intent)
				intent["cells"] = _prepared_direct_cells(view, action, intent, aim) if available else []
				intent["hint"] = "Сработает на отмеченном месте в очереди" if available else "Цель сейчас недоступна"
	if charges.is_empty(): state.erase("charges")


static func charge_cells(state: Dictionary) -> Dictionary:
	var cells := {}
	for charge: Dictionary in state.get("charges", {}).values():
		for cell: Vector2i in charge.cells: cells[cell] = true
	return cells


static func _ai_idle_preview(state: Dictionary, actor: Dictionary, target_id: String, path: Array[Vector2i]) -> Dictionary:
	return {
		"ok": true, "stateTurn": int(state.get("turn", 1)), "stateHash": hash(state),
		"actorId": str(actor.get("id", "")), "actionId": "", "targetId": target_id,
		"statusRulesHash": StatusRules.content_hash(),
		"mpCost": 0, "mpBefore": int(actor.get("mp", 0)), "mpAfter": int(actor.get("mp", 0)),
		"damage": {}, "fixedDamage": {}, "setStatuses": {}, "removeStatuses": {},
		"moves": {}, "movementPath": path, "cellChanges": {},
		"restoreHp": {}, "restoreMp": {}, "inventoryCost": {},
		"notes": ["Ход завершается без атаки."],
	}


static func _ai_low_hp_command(
	state: Dictionary,
	actor: Dictionary,
	profile: Dictionary,
) -> Dictionary:
	if str(profile.get("lowHpBehavior", "")) != "defend_if_available":
		return {}
	var max_hp := maxi(1, int(actor.get("maxHp", 1)))
	var hp_percent := int(round(100.0 * float(actor.get("hp", 0)) / float(max_hp)))
	if hp_percent > int(profile.get("lowHpThresholdPercent", 0)):
		return {}
	for raw_action_id in actor.get("actions", []):
		var action_id := str(raw_action_id)
		if str(action_definition(action_id).get("effect", "")) != "defend":
			continue
		var targets := valid_target_ids(state, action_id)
		if not targets.is_empty():
			return preview(state, action_id, targets[0])
	return {}


static func _ai_ally_charge_lane(state: Dictionary, actor: Dictionary) -> Dictionary:
	var lane := {}
	for id: String in state.get("charges", {}):
		if id != actor.id and unit_definition(state, id).get("team") == actor.team:
			for cell: Vector2i in state.charges[id].cells:
				lane[cell] = true
	return lane


static func _ai_surface_units(state: Dictionary) -> Array[Dictionary]:
	var units: Array[Dictionary] = []
	for unit: Dictionary in state.get("units", {}).values():
		if int(unit.get("hp", 0)) > 0 and not unit.has("worldItemId") and not is_held(state, unit.id) \
				and (not state.has("grid") or unit.has("cell")):
			units.append(unit)
	return units


static func _ai_spark_chain(
	state: Dictionary, actor: Dictionary, primary: Dictionary, ground: bool, ignored_id := "",
) -> Vector2i:
	var count := Vector2i.ZERO
	for unit in _ai_surface_units(state):
		if unit.id == ignored_id or not _can_chain_spark(state, primary, unit, ground):
			continue
		if unit.team == actor.team:
			count.y += 1
		else:
			count.x += 1
	return count


static func _ai_turn_view(state: Dictionary, caster: Dictionary) -> Dictionary:
	var view := state.duplicate()
	view.units = (state.units as Dictionary).duplicate()
	var ready := caster.duplicate()
	ready.nextAt = float(state.units.get(current_unit_id(state), {}).get("nextAt", 0.0)) - 1.0
	view.units[caster.id] = ready
	return view


static func _ai_ally_chain_targets(state: Dictionary, actor: Dictionary) -> Array[Dictionary]:
	var primaries: Array[Dictionary] = []
	if not state.has("grid"):
		return primaries
	for caster in _ai_surface_units(state):
		if caster.id == actor.id or caster.team != actor.team or _has_status(caster, "frozen"):
			continue
		var view := _ai_turn_view(state, caster)
		var spark_actions := _ai_impact_actions(view, caster, EffectRules.Impact.CONDUCT)
		if spark_actions.is_empty():
			continue
		var checked := {}
		for action_id: String in spark_actions:
			for target_id in valid_target_ids(view, action_id):
				var primary: Dictionary = state.units[target_id]
				if not _is_wet(state, primary):
					continue
				var count := _ai_spark_chain(state, caster, primary, false, actor.id)
				if count.x > 0 and count.y == 0:
					primaries.append(primary)
			for cell in valid_target_cells(view, action_id):
				if checked.has(cell) or not _grid_cell_has_tag(state, cell, "wet"):
					continue
				for wet_cell in linked_surface_cells(state, cell):
					checked[wet_cell] = true
				var primary := {"id": "", "cell": cell}
				var count := _ai_spark_chain(state, caster, primary, true, actor.id)
				if count.x > 1 and count.y == 0:
					primaries.append(primary)
	return primaries


static func _ai_impact_actions(state: Dictionary, caster: Dictionary, impact: int) -> Array[String]:
	var result: Array[String] = []
	for action_id: String in caster.get("actions", []):
		var action := command_definition(state, action_id)
		if aims_at_cells(action) and EffectRules.has_impact(action, impact):
			result.append(action_id)
	return result


static func _ai_cell_application(
	state: Dictionary, actor: Dictionary, action: Dictionary, cell: Vector2i,
) -> Dictionary:
	if _has_authored_area(action):
		return _apply_area(state, action, actor, cell, Area.project(state, action, actor.cell, cell), true)
	var target := {}
	if action.get("target") == "cell" and not action.has("surfaceTag") and not _spark_uses_surface(state, action, cell):
		target = unit_definition(state, _grid_occupant(state, cell))
	return _preview_application(state, action, actor, target, cell, INVALID_CELL, "throw", false, true)


static func _ai_item_terrain_steps(action: Dictionary) -> Dictionary:
	var steps: Array = action.get("effects", [])
	var terrain := steps.filter(func(step: Dictionary) -> bool: return step.get("operation") == "cell_patch")
	if _has_authored_area(action):
		# Use the full resolver for actions with extra ways to change the field.
		if action.get("areaWalls") == "break" or not steps.all(func(step: Dictionary) -> bool:
			return step.get("operation") in ["cell_patch", "apply_status", "remove_status"]):
			return {}
	elif terrain.size() != steps.size() or int(action.get("power", 0)) != 0:
		return {}
	return {"effects": terrain}


static func _ai_item_surface_preview(
	state: Dictionary, actor: Dictionary, action: Dictionary, patches: Dictionary, aim: Vector2i,
) -> Dictionary:
	var result := {"cellChanges": {}, "notes": []}
	if _has_authored_area(action):
		var projection := Area.project(state, action, actor.cell, aim)
		for cell: Vector2i in projection.cells:
			var target := _area_target(state, action, actor, cell)
			EffectRules.apply_authored_effects(state, result, actor, target, patches, cell, true)
	else:
		var target := unit_definition(state, _grid_occupant(state, aim))
		EffectRules.apply_authored_effects(state, result, actor, target, patches, aim)
	return result


static func _ai_item_surface_score(
	state: Dictionary, actor: Dictionary, action: Dictionary, resolved: Dictionary,
	ready_surfaces: Dictionary, movement_options: Callable,
) -> int:
	var score := _ai_surface_followup_score(state, actor, resolved, 1, ready_surfaces)
	if score > 0 or ready_surfaces.get("skip_long_ice", false):
		return score
	var slide := _ai_water_to_ice_gain(state, actor, action, resolved.cellChanges, ready_surfaces, movement_options)
	if slide <= 0:
		return 0
	ready_surfaces["found_long_ice"] = true
	return 32000 + mini(slide, 3) * 900


static func _ai_water_to_ice_gain(
	state: Dictionary, actor: Dictionary, action: Dictionary, patches: Dictionary,
	ready_surfaces: Dictionary, movement_options: Callable,
) -> int:
	var water: Array[Vector2i] = []
	for patch: Dictionary in patches.values():
		if "wet" in patch.get("tags", []) and not _grid_cell_has_tag(state, patch.cell, "wet"):
			water.append(patch.cell)
	if water.is_empty():
		return 0
	if not ready_surfaces.has("push_commands"):
		ready_surfaces["push_commands"] = _ai_ice_push_commands(state, actor)
	var commands: Dictionary = ready_surfaces.push_commands
	if commands.is_empty():
		return 0

	# The same enemy has to take its next turn to push after the throw.
	var pusher := actor.duplicate()
	var timing := TimeRules.action(action, actor)
	pusher.nextAt = float(actor.nextAt) + float(timing.recovery) + float(timing.preparation)
	var units := _ai_surface_units(state)
	var changes_geometry := patches.values().any(func(patch: Dictionary) -> bool:
		return patch.has("blocked") or patch.has("elevation")
	)
	var exposed := false
	for unit in units:
		if unit.team != "hero" or not _ai_acts_before(pusher, unit):
			continue
		for entry in water:
			var direction: Vector2i = entry - unit.cell
			if absi(direction.x) + absi(direction.y) != 1:
				continue
			var next := entry + direction
			if changes_geometry or _ai_can_enter_ice_lane(state, unit.cell, entry, next):
				exposed = true
				break
		if exposed:
			break
	if not exposed:
		return 0
	var projected := Terrain.project_cell_changes(state, patches)
	projected.units = (state.units as Dictionary).duplicate()
	projected.units[pusher.id] = pusher
	var best := 0
	for freezer in units:
		if not _ai_can_follow(state, freezer, actor) or _ai_impact_actions(state, freezer, EffectRules.Impact.CHILL).is_empty() \
				or not _ai_acts_before(freezer, pusher):
			continue
		var view := _ai_turn_view(projected, freezer)
		var slide := _ai_freeze_for_push(view, pusher, commands, water, movement_options)
		if slide == 0:
			for option in _ai_followup_positions(view, freezer, movement_options):
				if option.get("destination", freezer.cell) == freezer.cell or int(option.get("fallDamage", 0)) >= int(freezer.hp):
					continue
				slide = _ai_freeze_for_push(option.state, pusher, commands, water, movement_options)
				if slide > 0:
					break
		best = maxi(best, slide)
	return best


static func _ai_can_enter_ice_lane(state: Dictionary, start: Vector2i, entry: Vector2i, next: Vector2i) -> bool:
	return not Terrain.cell_definition(state, entry).get("blocked", true) \
		and not Terrain.cell_definition(state, next).get("blocked", true) \
		and Terrain.can_force_move(state, start, entry) and Terrain.can_force_move(state, entry, next)


static func _ai_freeze_for_push(
	state: Dictionary, pusher: Dictionary, commands: Dictionary,
	water: Array[Vector2i], movement_options: Callable,
) -> int:
	var checked := {}
	var best := 0
	var freezer := unit_definition(state, current_unit_id(state))
	for action_id in _ai_impact_actions(state, freezer, EffectRules.Impact.CHILL):
		var action := command_definition(state, action_id)
		for aim in _target_cells(state, action_id, true, water):
			if checked.has(aim):
				continue
			var frozen := {"cellChanges": {}, "notes": []}
			EffectRules.apply_surface_reaction(state, frozen, EffectRules.surface_reaction(state, action, aim))
			for patch: Dictionary in frozen.cellChanges.values():
				checked[patch.cell] = true
			var ice := Terrain.project_cell_changes(state, frozen.cellChanges)
			best = maxi(best, _ai_ice_push_from_positions(ice, pusher, commands, movement_options, true))
	return best


static func _ai_ice_setup_gain(
	state: Dictionary, actor: Dictionary, resolved: Dictionary, ready_surfaces: Dictionary,
	movement_options: Callable,
) -> int:
	var patches: Dictionary = resolved.cellChanges
	if patches.is_empty():
		return 0
	var projected := Terrain.project_cell_changes(state, patches)
	var slide := _ai_best_ally_ice_push(projected, actor, movement_options)
	if slide <= 0:
		return 0
	if not ready_surfaces.has("ice_push"):
		var cells: Dictionary = state.grid.cells
		var has_ice := cells.values().any(func(cell: Dictionary) -> bool: return "frozen" in cell.get("tags", []))
		ready_surfaces["ice_push"] = _ai_best_ally_ice_push(state, actor, movement_options) if has_ice else 0
	return maxi(0, slide - int(ready_surfaces.ice_push))


static func _ai_best_ally_ice_push(state: Dictionary, actor: Dictionary, movement_options: Callable) -> int:
	var best := 0
	for ally in _ai_surface_units(state):
		if not _ai_can_follow(state, ally, actor):
			continue
		var commands := _ai_ice_push_commands(state, ally)
		if not commands.is_empty():
			best = maxi(best, _ai_ice_push_from_positions(state, ally, commands, movement_options))
	return best


static func _ai_can_follow(state: Dictionary, ally: Dictionary, actor: Dictionary) -> bool:
	return ally.id != actor.id and ally.team == actor.team and not _has_status(ally, "frozen") \
		and held_target_id(state, ally.id).is_empty() and not state.get("charges", {}).has(ally.id)


static func _ai_ice_push_commands(state: Dictionary, pusher: Dictionary) -> Dictionary:
	var commands := {}
	for id: String in pusher.actions:
		var action := command_definition(state, id)
		if str(action.get("target", "")) not in ["enemy", "unit"] or _has_authored_area(action) \
				or int(action.get("windup", 0)) > 0 or int(action.get("mpCost", 0)) > int(pusher.mp):
			continue
		if action.get("effect") in ["gust", "kindle", "steam_breach"] or action.get("effects", []).any(
			func(step: Dictionary) -> bool: return step.get("operation") == "push"
		):
			commands[id] = action
	return commands


static func _ai_acts_before(first: Dictionary, second: Dictionary) -> bool:
	var first_at := float(first.nextAt)
	var second_at := float(second.nextAt)
	return first_at < second_at or (is_equal_approx(first_at, second_at) and str(first.id) < str(second.id))


static func _ai_followup_positions(view: Dictionary, ally: Dictionary, movement_options: Callable) -> Array[Dictionary]:
	var profile := AiProfileCatalog.definition(str(ally.get("aiProfileId", "")))
	if movement_options.is_valid() and StatusRules.movement_budget(ally) > 0 and profile.get("positioningBehavior", "") != "hold_position":
		return movement_options.call(view, ally)
	return [{"state": view}]


static func _ai_ice_push_from_positions(
	state: Dictionary, ally: Dictionary, commands: Dictionary, movement_options: Callable, prefer_stationary := false,
) -> int:
	var view := _ai_turn_view(state, ally)
	var best := _ai_ice_push_at_position(view, ally, commands)
	if (prefer_stationary and best > 0) or not movement_options.is_valid() or StatusRules.movement_budget(ally) <= 0:
		return best
	for option in _ai_followup_positions(view, ally, movement_options):
		if option.get("destination", ally.cell) == ally.cell or int(option.get("fallDamage", 0)) >= int(ally.hp):
			continue
		best = maxi(best, _ai_ice_push_at_position(option.state, ally, commands))
		if prefer_stationary and best >= 3:
			break # The flask score is capped at three cells of extra travel.
	return best


static func _ai_ice_push_at_position(state: Dictionary, ally: Dictionary, commands: Dictionary) -> int:
	var pusher: Dictionary = state.units[ally.id]
	var best := 0
	for id: String in commands:
		var eligible: Array[String] = []
		var checked := false
		for target: Dictionary in state.units.values():
			if target.get("team") != "hero" or int(target.hp) <= 0 or not _ai_acts_before(ally, target):
				continue
			var slide := _ai_ice_push_length(state, pusher, target, commands[id])
			if slide <= best:
				continue
			if not checked:
				eligible = valid_target_ids(state, id)
				checked = true
			if target.id in eligible:
				best = slide
	return best


static func _ai_ice_push_length(
	state: Dictionary, actor: Dictionary, target: Dictionary, action: Dictionary,
) -> int:
	if target.get("team") != "hero" or not target.has("cell") or not actor.has("cell") or _has_authored_area(action):
		return 0
	var force := 0
	if action.get("effect") in ["gust", "steam_breach"] \
			or (action.get("effect") == "kindle" and _has_status(target, "frozen")):
		force = int(action.get("force", 0))
	for step: Dictionary in action.get("effects", []):
		if step.get("operation") == "push" and EffectRules.target_conditions_met(step, target):
			force = maxi(force, int(step.get("force", 0)))
	if force <= 0:
		return 0
	return EffectRules.ice_push_length(state, actor.cell, target, force)


static func _ai_heat_score(
	state: Dictionary, actor: Dictionary, resolved: Dictionary, ready_surfaces: Dictionary,
) -> int:
	var fire: Array[Vector2i] = []
	for patch: Dictionary in resolved.get("cellChanges", {}).values():
		if EffectRules.burning_surface(patch.get("tags", [])):
			fire.append(patch.cell)
	if not fire.is_empty():
		var pressure := _ai_fire_pressure(state, actor, fire)
		# A ready ignition has value on this turn; spilling oil needs another actor.
		return pressure + 7000 if pressure > 0 else pressure
	return 23000 if _ai_surface_followup_score(state, actor, resolved, 2, ready_surfaces) > 0 else 0


static func _ai_surface_followup_score(
	state: Dictionary, actor: Dictionary, resolved: Dictionary, min_chain_targets: int,
	ready_surfaces: Dictionary,
) -> int:
	var wet: Array[Vector2i] = []
	var oil: Array[Vector2i] = []
	for patch: Dictionary in resolved.get("cellChanges", {}).values():
		var tags: Array = patch.get("tags", [])
		if "wet" in tags and not _grid_cell_has_tag(state, patch.cell, "wet"):
			wet.append(patch.cell)
		if "oil" in tags and not _grid_cell_has_tag(state, patch.cell, "oil"):
			oil.append(patch.cell)
	if wet.is_empty() and oil.is_empty():
		return 0
	var units := _ai_surface_units(state)
	var wet_foes := 0
	if not wet.is_empty():
		for unit in units:
			if unit.team != actor.team:
				var patch: Dictionary = resolved.cellChanges.get(Terrain.cell_key(unit.cell), {})
				var is_wet: bool = "wet" in patch.tags if patch.has("tags") else _grid_cell_has_tag(state, unit.cell, "wet")
				if is_wet:
					wet_foes += 1
	var projected: Dictionary = {}
	var score := 0
	for caster in units:
		if caster.id == actor.id or caster.team != actor.team or _has_status(caster, "frozen"):
			continue
		var sparks: Array[String] = []
		var heats: Array[String] = []
		if wet_foes >= min_chain_targets: sparks = _ai_impact_actions(state, caster, EffectRules.Impact.CONDUCT)
		if not oil.is_empty(): heats = _ai_impact_actions(state, caster, EffectRules.Impact.IGNITE)
		if sparks.is_empty() and heats.is_empty():
			continue
		if projected.is_empty():
			projected = Terrain.project_cell_changes(state, resolved.cellChanges)
		var view := _ai_turn_view(projected, caster)
		for command: String in sparks:
			var ready_targets := _ai_ready_surface_score(state, caster, command, ready_surfaces, true)
			if ready_targets < wet_foes:
				for cell in _target_cells(view, command, true, wet):
					var count := _ai_spark_chain(projected, caster, {"id": "", "cell": cell}, true)
					if count.x >= min_chain_targets and count.x > ready_targets and count.y == 0:
						score = maxi(score, 27000 + (count.x - ready_targets) * 4500)
						if count.x == wet_foes:
							break
		for command: String in heats:
			var ready_heat := _ai_ready_surface_score(state, caster, command, ready_surfaces, false)
			for cell in _target_cells(view, command, true, oil):
				var pressure := _ai_fire_pressure(projected, caster, linked_surface_cells(projected, cell))
				if pressure > ready_heat:
					# Like laying water for a teammate, a viable oil setup buys an extra reaction.
					score = maxi(score, 27000 + mini(28000, pressure - ready_heat))
	return score


static func _ai_ready_surface_score(
	state: Dictionary, caster: Dictionary, command: String, ready_surfaces: Dictionary, conducts: bool,
) -> int:
	var cache_key := "%s:%s:%s" % [caster.id, command, conducts]
	if ready_surfaces.has(cache_key):
		return int(ready_surfaces[cache_key])
	var ready_score := 0
	var checked := {}
	for cell in valid_target_cells(_ai_turn_view(state, caster), command):
		if cell in checked:
			continue
		if not _grid_cell_has_tag(state, cell, "wet" if conducts else "oil"):
			continue
		var linked := linked_surface_cells(state, cell)
		for linked_cell in linked:
			checked[linked_cell] = true
		if conducts:
			var chain := _ai_spark_chain(state, caster, {"id": "", "cell": cell}, true)
			if chain.y == 0:
				ready_score = maxi(ready_score, chain.x)
		else:
			ready_score = maxi(ready_score, _ai_fire_pressure(state, caster, linked))
	ready_surfaces[cache_key] = ready_score
	return ready_score


static func _ai_fire_pressure(state: Dictionary, actor: Dictionary, cells: Array[Vector2i]) -> int:
	var pressure := 0
	for unit in _ai_surface_units(state):
		if unit.cell in cells:
			if unit.team == actor.team:
				return -1
			pressure += 30000
		elif unit.team != actor.team:
			for cell in cells:
				var gap: Vector2i = (cell - unit.cell).abs()
				if gap.x + gap.y == 1 and Terrain.can_step(state, unit.cell, cell, int(unit.get("jumpHeight", 0))):
					pressure += 22000
					break
	return pressure


static func _ai_tactical_score(
	state: Dictionary, actor: Dictionary, target: Dictionary, action: Dictionary, profile: Dictionary, reacts: bool,
	ground_spark := false,
) -> Dictionary:
	var score := 1000000 if reacts else 0
	score += _ai_effect_intent_score(state, actor, target, action, profile)
	var distance_bonus := 0
	var chain := Vector2i.ZERO
	if not target.is_empty() and EffectRules.has_impact(action, EffectRules.Impact.CONDUCT) and (ground_spark or _is_wet(state, target)):
		chain = _ai_spark_chain(state, actor, target, ground_spark)
		if reacts:
			score += chain.x * 1500
	if str(profile.get("positioningBehavior", "")) == "keep_distance" and state.has("grid"):
		var nearest := 1000
		for other in _ai_surface_units(state):
			if other.team != actor.team:
				nearest = mini(nearest, _ai_distance(state, actor, other))
		if nearest < 1000:
			distance_bonus = mini(nearest, int(action.get("range", 1)))
			score += distance_bonus * 40
	return {"score": score, "friendlyRisk": chain.y, "chainFoes": chain.x, "distance": distance_bonus}


static func _ai_effect_intent_score(state: Dictionary, actor: Dictionary, target: Dictionary, action: Dictionary, profile: Dictionary) -> int:
	if target.is_empty() or target.has("worldItemId"):
		return 0
	var opposing: bool = target.get("team") != actor.get("team")
	var score := 0
	var id := str(target.id)
	var team := str(actor.team)
	if opposing and int(action.get("power", 0)) > 0:
		var element := str(action.get("element", "physical"))
		var observed := int(observed_resistances(state, team, id, "damage").get(element, 0))
		score -= 110000 if observed >= 100 else observed * 55
	var roles := [profile.get("tacticalRole", ""), profile.get("secondaryRole", "")]
	for effect: Dictionary in action.get("effects", []):
		if not EffectRules.target_conditions_met(effect, target):
			continue
		match effect.get("operation", ""):
			"apply_status":
				var status := str(effect.get("statusId", ""))
				var rules := StatusRules.definition(status)
				var changes_unit: bool = not rules.get("statModifiers", {}).is_empty() or not rules.get("timeModifiers", []).is_empty() \
					or rules.get("blocksCasting", false) or rules.get("blocksVoluntaryMovement", false) \
					or rules.get("blocksBodyControl", false) or int(rules.get("turnEndHpChange", 0)) != 0 \
					or rules.get("blocksActions", false) or not str(rules.get("forcedBehavior", "")).is_empty() \
					or not rules.get("reaction", {}).is_empty()
				var active := StatusRules.remaining(target.get("statuses", {}).get(status, 0))
				var resilience := int(observed_resistances(state, team, id, "status").get(status, 0))
				if resilience == StatusRules.IMMUNE or active > 1:
					score -= 12500
				elif changes_unit and opposing and ("controller" in roles or "saboteur" in roles):
					score += 4600
				elif not opposing and ("support" in roles or "defender" in roles):
					score += 3600
			"restore_hp":
				if not opposing and "support" in roles:
					var amount := int(effect.get("restoreHpAmount", 0))
					score += mini(int(target.maxHp) - int(target.hp), amount) * 950
					var offer := ReactionRules.overheal_offer(target, amount, action.get("overhealBarrier", {}), int(target.hp))
					if offer.get("improves", false):
						var current := int(target.get("reactionState", {}).get(action.overhealBarrier.statusId, {}).get("remaining", 0))
						score += maxi(0, int(offer.remaining) - current) * 480
	return score


static func _ai_area_score(state: Dictionary, actor: Dictionary, resolved: Dictionary) -> int:
	var score := 0
	for id: String in resolved.get("areaTargets", []):
		var target := unit_definition(state, id)
		if target.team == actor.team:
			score += 160 if resolved.get("restoreHp", {}).has(id) else -320
		elif target.team != "object":
			score += 220
	return score


static func _ai_area_conducts_through_ally(state: Dictionary, actor: Dictionary, action: Dictionary, resolved: Dictionary) -> bool:
	if not _has_authored_area(action) or not EffectRules.has_impact(action, EffectRules.Impact.CONDUCT):
		return false
	var intent := elemental_intent(state, action, resolved.get("targetCell", INVALID_CELL),
		str(resolved.get("aimMode", "")), str(resolved.get("targetId", "")))
	for id in intent.get("conductedTargets", []):
		if unit_definition(state, id).get("team") == actor.team:
			return true
	return false


static func _ai_action_score(
	action: Dictionary,
	action_index: int,
	action_count: int,
	profile: Dictionary,
) -> int:
	match str(profile.get("actionPriority", "unit_order")):
		"highest_power":
			return int(action.get("power", 0)) * 10000 - int(action.get("delay", 100))
		"fastest":
			return (1000 - int(action.get("delay", 100))) * 100 + int(action.get("power", 0))
		_:
			return maxi(0, action_count - action_index) * 10000


static func _ai_target_score(
	state: Dictionary,
	actor: Dictionary,
	target: Dictionary,
	profile: Dictionary,
) -> int:
	var current_hp := int(target.get("hp", 0))
	var distance := _ai_distance(state, actor, target)
	match str(profile.get("targetPriority", "lowest_hp")):
		"highest_hp":
			return current_hp
		"nearest":
			return 1000 - distance
		"farthest":
			return distance
		"isolated":
			var nearest_ally := -1
			for ally: Dictionary in state.get("units", {}).values():
				if ally.id == target.id or ally.team != target.team or int(ally.hp) <= 0 \
					or ally.has("worldItemId") or is_held(state, ally.id) \
					or (state.has("grid") and not ally.has("cell")):
					continue
				var gap := _ai_distance(state, target, ally)
				nearest_ally = gap if nearest_ally < 0 else mini(nearest_ally, gap)
			return maxi(0, nearest_ally) * 100 - distance
		_:
			return 10000 - current_hp


static func _ai_distance(state: Dictionary, actor: Dictionary, target: Dictionary) -> int:
	if state.has("grid") and actor.has("cell") and target.has("cell"):
		var actor_cell: Vector2i = actor.get("cell", Vector2i.ZERO)
		var target_cell: Vector2i = target.get("cell", Vector2i.ZERO)
		return absi(actor_cell.x - target_cell.x) + absi(actor_cell.y - target_cell.y)
	return absi(int(actor.get("zone", 0)) - int(target.get("zone", 0)))


static func outcome(state: Dictionary) -> String:
	var heroes_alive := false
	var enemies_alive := false
	for raw_id in state.get("units", {}):
		var unit := unit_definition(state, str(raw_id))
		if int(unit.get("hp", 0)) <= 0:
			continue
		if str(unit.get("team", "")) == "hero":
			heroes_alive = true
		elif str(unit.get("team", "")) == "enemy":
			enemies_alive = true
	if not enemies_alive:
		return "victory"
	if not heroes_alive:
		return "defeat"
	return "active"


static func describe_intent(
	state: Dictionary,
	action_id: String,
	target_id: String = "",
	destination: Vector2i = INVALID_CELL,
	pair_context_state: Dictionary = {},
	target_cell: Vector2i = INVALID_CELL,
	intent_plan: Dictionary = {},
) -> String:
	## Player-facing information before commit. The resolver still locks the full
	## result internally, but this copy deliberately never reveals hit/crit rolls
	## or damage. Learning the enemy remains part of the battle.
	var action := command_definition(state, action_id)
	if action.is_empty():
		return "Выберите действие."
	var actor := unit_definition(state, current_unit_id(state))
	var intent_state := state if pair_context_state.is_empty() else pair_context_state
	var subject_id := current_unit_id(state) if str(action.get("target", "")) == "self" else target_id
	if str(action.get("target", "")) == "cell" and target_cell != INVALID_CELL:
		subject_id = _grid_occupant(intent_state, target_cell)
	var target := unit_definition(intent_state, subject_id)
	var parts: Array[String] = [str(action.get("name", action_id))]
	if EffectRules.has_impact(action, EffectRules.Impact.HEAT) and Terrain.is_ice(intent_state, target_cell):
		parts.append("Связанный лёд растает. По воде снова можно пустить разряд.")
	if int(action.get("windup", 0)) > 0:
		parts.append("Подготовка · отметка срабатывания в очереди")
	if intent_plan.has("areaTargets"):
		var affected := PackedStringArray()
		for id: String in intent_plan.areaTargets:
			affected.append(str(unit_definition(state, id).get("name", id)))
		if not affected.is_empty(): parts.append("Сейчас в зоне: " + ", ".join(affected))
		if not intent_plan.get("areaBarriers", []).is_empty(): parts.append("Разрушаемая преграда попадёт под удар.")
	if str(action.get("effect", "")) == "gust" and not actor.is_empty() and not target.is_empty() \
		and not intent_plan.get("approachFallbackDefend", false):
		var actor_cell: Vector2i = destination if destination != INVALID_CELL else actor.get("cell", INVALID_CELL)
		var push_state := intent_state
		var staged_actor := unit_definition(intent_state, str(actor.id))
		if staged_actor.has("cell") and staged_actor.cell != actor_cell:
			push_state = intent_state.duplicate()
			push_state["units"] = intent_state.units.duplicate()
			staged_actor["cell"] = actor_cell
			push_state.units[actor.id] = staged_actor
		var push := {"moves": {}, "notes": []}
		EffectRules.set_push(push_state, push, {"cell": actor_cell}, target, int(action.get("force", 0)))
		if push.get("iceSlides", {}).has(subject_id):
			parts.append("При попадании цель проскользит по льду до %s." % _cell_label(push.moves[subject_id]))
		if push.moves.has(subject_id) and intent_state.get("charges", {}).has(subject_id):
			parts.append("При попадании Порыв сдвинет цель и сорвёт подготовку.")
	var effect_copy := EffectRules.conditional_intent(action, target, not subject_id.is_empty() or target_cell != INVALID_CELL)
	if not effect_copy.is_empty(): parts.append(effect_copy)
	var target_kind := str(action.get("target", "enemy"))
	var target_label := _target_label(target_kind)
	if target_kind != "cell" and aims_at_cells(action):
		target_label += " или подходящая поверхность"
	parts.append("%s · %s · цель: %s · дальность: %d" % [
		str(action.get("menuGroupLabel", "Действие")),
		_element_label(str(action.get("element", "physical"))),
		target_label,
		int(action.get("range", 0)),
	])
	var mp_cost := int(action.get("mpCost", 0))
	if mp_cost > 0:
		parts.append("MP: %d · доступно: %d" % [mp_cost, int(actor.get("mp", 0))])
	var partner_id := str(action.get("partnerId", ""))
	if not partner_id.is_empty():
		var pair_state := state if pair_context_state.is_empty() else pair_context_state
		var partner := unit_definition(pair_state, partner_id)
		var partner_context := duo_partner_context(pair_state, action_id)
		var distance_copy := (
			"%d/%d · В РАДИУСЕ" % [
				int(partner_context.get("distance", -1)),
				int(partner_context.get("range", 0)),
			]
			if bool(partner_context.get("inRange", false))
			else "%d/%d · ВНЕ РАДИУСА" % [
				int(partner_context.get("distance", -1)),
				int(partner_context.get("range", 0)),
			]
		)
		parts.append("Партнёр: %s · дистанция %s · MP: %d · доступно: %d" % [
			str(partner.get("name", partner_id)),
			distance_copy,
			int(action.get("partnerMpCost", 0)),
			int(partner.get("mp", 0)),
		])
	parts.append("Эффект: %s" % str(action.get("hint", "—")))
	parts.append("Условия: %s" % str(action.get("requirements", "—")))
	var conditions_copy := ActionConditions.summary(action.get("applicationConditions", {}))
	if not conditions_copy.is_empty(): parts.append("Проверяемые условия:\n" + conditions_copy)
	if not target.is_empty():
		parts.append("Выбранная цель: %s" % str(target.get("name", target_id)))
	elif target_cell != INVALID_CELL:
		parts.append("Выбранная клетка: %s" % _cell_label(target_cell))
	if destination != INVALID_CELL and actor.has("cell") and destination != actor.get("cell"):
		parts.append("Перемещение перед действием: %s" % _cell_label(destination))
	var ending_hint := StatusRules.turn_end_hint(actor)
	if not ending_hint.is_empty(): parts.append(ending_hint)
	var end_cell: Vector2i = destination if destination != INVALID_CELL else actor.get("cell", INVALID_CELL)
	var surface := EffectRules.surface_reaction(intent_state, action, target_cell)
	var quenched: bool = surface.get("kind", "") in ["quench_oil", "quench_leaves"] and end_cell in surface.get("cells", [])
	if _on_burning_surface(state, end_cell) and not quenched:
		parts.append("Опасная клетка: −2 HP в конце хода.")
	return "\n".join(parts)


static func _on_burning_surface(state: Dictionary, cell: Vector2i) -> bool:
	return EffectRules.burning_surface(Terrain.cell_definition(state, cell).get("tags", []))


static func describe_preview(state: Dictionary, resolved: Dictionary) -> String:
	if not bool(resolved.get("ok", false)):
		return str(resolved.get("error", "Недоступное действие."))
	var actor := unit_definition(state, str(resolved.get("actorId", "")))
	var target := unit_definition(state, str(resolved.get("targetId", "")))
	var action := command_definition(state, str(resolved.get("actionId", "")))
	if resolved.get("prepareCharge", {}).has("preparedAction"):
		var summary := "%s готовит «%s»." % [actor.name, action.name]
		if not resolved.get("inventoryCost", {}).is_empty():
			summary += "\nРасходуется 1 предмет."
		return summary
	var target_cell: Vector2i = resolved.get("targetCell", INVALID_CELL)
	var heading := (
		"%s → %s: %s" % [
			str(actor.get("name", "?")), _cell_label(target_cell), str(action.get("name", "?")),
		]
		if target.is_empty() and target_cell != INVALID_CELL
		else (
			"%s: %s" % [str(actor.get("name", "?")), str(action.get("name", "?"))]
			if str(resolved.get("actorId", "")) == str(resolved.get("targetId", ""))
			else "%s → %s: %s" % [
				str(actor.get("name", "?")),
				str(target.get("name", "?")),
				str(action.get("name", "?")),
			]
		)
	)
	var parts: Array[String] = [heading]
	if not resolved.get("inventoryCost", {}).is_empty():
		parts.append("Расходуется 1 предмет.")
	if bool(resolved.get("hostile", false)):
		var hit_copy := "Попадание %d%% · бросок %d → %s" % [
			int(resolved.get("hitChance", 100)),
			int(resolved.get("hitRoll", 0)),
			"ПОПАДАНИЕ" if bool(resolved.get("hit", true)) else "ПРОМАХ",
		]
		if bool(resolved.get("critical", false)):
			hit_copy += " · КРИТ"
		elif int(resolved.get("critChance", 0)) > 0 and bool(resolved.get("hit", true)):
			hit_copy += " · крит %d%% (бросок %d)" % [
				int(resolved.get("critChance", 0)), int(resolved.get("critRoll", 0)),
			]
		parts.append(hit_copy)
	var mp_cost := int(resolved.get("mpCost", 0))
	if mp_cost > 0:
		parts.append("MP: %d → %d (−%d)" % [
			int(resolved.get("mpBefore", 0)), int(resolved.get("mpAfter", 0)), mp_cost,
		])
	var partner_id := str(resolved.get("partnerId", ""))
	if not partner_id.is_empty():
		parts.append("%s: MP %d → %d (−%d)" % [
			str(unit_definition(state, partner_id).get("name", partner_id)),
			int(resolved.get("partnerMpBefore", 0)),
			int(resolved.get("partnerMpAfter", 0)),
			int(resolved.get("partnerMpCost", 0)),
		])
	for raw_id in resolved.get("restoreHp", {}):
		var unit_id := str(raw_id)
		var before_hp := int(unit_definition(state, unit_id).get("hp", 0))
		var after_hp := int((resolved.get("restoreHp", {}) as Dictionary)[raw_id])
		parts.append("%s: HP %d → %d" % [
			str(unit_definition(state, unit_id).get("name", unit_id)), before_hp, after_hp,
		])
	for raw_id in resolved.get("restoreMp", {}):
		var unit_id := str(raw_id)
		var before_mp := int(unit_definition(state, unit_id).get("mp", 0))
		var after_mp := int((resolved.get("restoreMp", {}) as Dictionary)[raw_id])
		parts.append("%s: MP %d → %d" % [
			str(unit_definition(state, unit_id).get("name", unit_id)), before_mp, after_mp,
		])
	var reaction := str(resolved.get("reaction", ""))
	if not reaction.is_empty():
		parts.append("Реакция: %s" % reaction)
	var damage_parts: Array[String] = []
	for raw_id in resolved.get("damage", {}):
		var unit_id := str(raw_id)
		damage_parts.append("%s −%d HP" % [
			str(unit_definition(state, unit_id).get("name", unit_id)),
			int((resolved.get("damage", {}) as Dictionary)[unit_id]),
		])
	if not damage_parts.is_empty():
		parts.append(", ".join(damage_parts))
	for feedback: String in resolved.get("statusFeedback", []):
		parts.append(feedback)
	for feedback: String in resolved.get("reactionFeedback", []):
		parts.append(feedback)
	for raw_id in resolved.get("setStatuses", {}):
		var unit_id := str(raw_id)
		var names: Array[String] = []
		for raw_status in (resolved.get("setStatuses", {}) as Dictionary)[unit_id]:
			names.append(status_name(str(raw_status)))
		parts.append("%s получает %s" % [
			str(unit_definition(state, unit_id).get("name", unit_id)),
			", ".join(names),
		])
	for raw_id in resolved.get("moves", {}):
		var unit_id := str(raw_id)
		var destination: Variant = (resolved.get("moves", {}) as Dictionary)[unit_id]
		var destination_name := (
			_cell_label(destination as Vector2i)
			if destination is Vector2i
			else zone_name(state, int(destination))
		)
		var movement := "скользит по льду до" if resolved.get("iceSlides", {}).has(unit_id) else "перемещается:"
		parts.append("%s %s %s" % [
			str(unit_definition(state, unit_id).get("name", unit_id)), movement, destination_name,
		])
	var changed_cells: Array[String] = []
	for raw_key in resolved.get("cellChanges", {}):
		var patch: Dictionary = (resolved.get("cellChanges", {}) as Dictionary).get(raw_key, {})
		var cell: Vector2i = patch.get("cell", Vector2i(-1, -1))
		if cell.x < 0:
			continue
		var changes: Array[String] = []
		var tags: Array = patch.get("tags", [])
		if "activated" in tags:
			changes.append("узел активирован")
		elif "frozen" in tags:
			changes.append("Лёд")
		elif "wet" in tags:
			changes.append("Вода")
		if patch.has("elevation"):
			changes.append("высота h%d" % int(patch.get("elevation", 0)))
		if patch.has("blocked"):
			changes.append("преграда" if bool(patch.get("blocked", false)) else "проход открыт")
		changed_cells.append("%s → %s" % [
			_cell_label(cell), ", ".join(changes) if not changes.is_empty() else "изменено",
		])
	if not changed_cells.is_empty():
		parts.append("Поле: %s" % "; ".join(changed_cells))
	for note in resolved.get("notes", []):
		parts.append(str(note))
	var ending_copy := "" if resolved.get("releaseAuthored", false) else turn_end_description(actor, turn_end_preview(state, resolved))
	if not ending_copy.is_empty(): parts.append(ending_copy)
	return "\n".join(parts)


static func status_name(status_id: String) -> String:
	return StatusRules.display_name(status_id)


static func status_intent(action: Dictionary, target: Dictionary) -> PackedStringArray:
	return EffectRules.status_intent(action, target)


static func status_definition(status_id: String) -> Dictionary:
	return StatusRules.definition(status_id)


static func _element_label(element_id: String) -> String:
	return str({
		"physical": "Физический",
		"water": "Вода",
		"cold": "Холод",
		"lightning": "Молния",
		"fire": "Огонь",
		"air": "Воздух",
		"support": "Поддержка",
		"duo": "Парное",
		"earth": "Земля",
	}.get(element_id, element_id))


static func _target_label(target_id: String) -> String:
	return str({
		"enemy": "враг",
		"ally": "союзник",
		"self": "на себя",
		"unit": "любой боец",
		"cell": "клетка",
	}.get(target_id, target_id))


static func zone_name(state: Dictionary, zone_index: int) -> String:
	var zones: Array = state.get("zones", [])
	if zone_index < 0 or zone_index >= zones.size():
		return "?"
	return str((zones[zone_index] as Dictionary).get("name", "?"))


static func _earliest_id(times: Dictionary) -> String:
	var best_id := ""
	var best_at := INF
	for raw_id in times:
		var unit_id := str(raw_id)
		var at := float(times[raw_id])
		if at < best_at or (is_equal_approx(at, best_at) and unit_id < best_id):
			best_id = unit_id
			best_at = at
	return best_id


static func _has_status(unit: Dictionary, status_id: String) -> bool:
	return StatusRules.has(unit, status_id)


static func _zone_has_tag(state: Dictionary, zone_index: int, tag: String) -> bool:
	var zones: Array = state.get("zones", [])
	if zone_index < 0 or zone_index >= zones.size():
		return false
	return tag in (zones[zone_index] as Dictionary).get("tags", [])


static func _is_wet(state: Dictionary, unit: Dictionary) -> bool:
	if _has_status(unit, "wet"):
		return true
	if state.has("grid") and unit.has("cell"):
		return "wet" in _grid_cell_definition(state, unit.get("cell", Vector2i(-1, -1))).get("tags", [])
	return _zone_has_tag(state, int(unit.get("zone", -1)), "wet")


static func _spark_uses_surface(state: Dictionary, action: Dictionary, cell: Vector2i) -> bool:
	if cell == INVALID_CELL or not EffectRules.has_impact(action, EffectRules.Impact.CONDUCT):
		return false
	var definition := _grid_cell_definition(state, cell)
	if definition.get("blocked", true) or "wet" not in definition.get("tags", []):
		return false
	return _application_power(state, unit_definition(state, current_unit_id(state)), action) > 0


static func _can_chain_spark(state: Dictionary, primary: Dictionary, unit: Dictionary, ground_spark := false) -> bool:
	var wet := _grid_cell_has_tag(state, unit.get("cell", INVALID_CELL), "wet") if ground_spark else _is_wet(state, unit)
	return (
		unit.id != primary.id
		and int(unit.get("hp", 0)) > 0
		and not unit.has("worldItemId")
		and not is_held(state, unit.id)
		and wet
		and _shares_conduction_area(state, primary, unit)
	)


static func _is_frozen(state: Dictionary, unit: Dictionary) -> bool:
	if _has_status(unit, "frozen"):
		return true
	if state.has("grid") and unit.has("cell"):
		return "frozen" in _grid_cell_definition(state, unit.get("cell", Vector2i(-1, -1))).get("tags", [])
	return false


static func _has_reaction_setup(
	state: Dictionary,
	target: Dictionary,
	action: Dictionary,
) -> bool:
	var mask := EffectRules.impacts(action)
	if (mask & EffectRules.Impact.QUENCH) and _has_status(target, "burning"):
		return true
	if (mask & (EffectRules.Impact.CHILL | EffectRules.Impact.CONDUCT)) and _is_wet(state, target):
		return true
	if (mask & EffectRules.Impact.HEAT) and (_is_frozen(state, target) or (action.get("effect") == "kindle" and _is_wet(state, target))):
		return true
	match str(action.get("effect", "")):
		"duo_pulse":
			return _is_wet(state, target)
		"steam_breach":
			return _is_frozen(state, target)
	return false


static func _hit_chance(actor: Dictionary, target: Dictionary, action: Dictionary) -> int:
	return DamageRules.hit_chance(actor, target, action)


static func _critical_chance(actor: Dictionary, action: Dictionary) -> int:
	return DamageRules.critical_chance(actor, action)


static func _locked_roll(
	state: Dictionary,
	actor: Dictionary,
	action: Dictionary,
	target: Dictionary,
	secondary_cell: Vector2i,
	channel: String,
) -> int:
	return DamageRules.locked_roll(state, actor, action, target, secondary_cell, channel)


static func _finalize_action_damage(
	state: Dictionary,
	resolved: Dictionary,
	actor: Dictionary,
	action: Dictionary,
) -> void:
	var damage: Dictionary = resolved.get("damage", {})
	var fixed_damage: Dictionary = resolved.get("fixedDamage", {})
	var contacts: Dictionary = resolved.get("contactEvents", {})
	var elemental: Dictionary = resolved.get("elementalContacts", {})
	for raw_id in damage.keys():
		var unit_id := str(raw_id)
		var fixed_amount := maxi(0, int(fixed_damage.get(unit_id, 0)))
		var action_power := maxi(0, int(damage.get(unit_id, 0)) - fixed_amount)
		var scaled := 0
		if action_power > 0:
			var target := unit_definition(state, unit_id)
			scaled = _scaled_action_damage(
				actor,
				target,
				action,
				action_power,
				bool(resolved.get("critical", false)),
			)
			var element := str(action.get("element", "physical"))
			elemental[unit_id] = element
			var resistance := int(target.get("resistances", {}).get(element, 0))
			contacts[unit_id] = "immune" if resistance >= 100 else "hit"
		damage[unit_id] = scaled + fixed_amount
	resolved["damage"] = damage
	resolved["contactEvents"] = contacts
	resolved["elementalContacts"] = elemental


static func _scaled_action_damage(
	actor: Dictionary,
	target: Dictionary,
	action: Dictionary,
	raw_power: int,
	critical: bool,
) -> int:
	return DamageRules.scaled_action_damage(actor, target, action, raw_power, critical)


static func _set_damage(resolved: Dictionary, unit_id: String, amount: int) -> void:
	DamageRules.set_damage(resolved, unit_id, amount)


static func _add_damage(resolved: Dictionary, unit_id: String, amount: int) -> void:
	DamageRules.add_damage(resolved, unit_id, amount)


static func _add_fixed_damage(resolved: Dictionary, unit_id: String, amount: int) -> void:
	DamageRules.add_fixed_damage(resolved, unit_id, amount)


static func _set_status(resolved: Dictionary, unit_id: String, status_id: String, duration: int, state: Dictionary = {}) -> void:
	StatusRules.set_status(resolved, unit_id, status_id, duration, unit_definition(state, unit_id).get("statuses", {}))


static func _set_hostile_status(
	resolved: Dictionary,
	target: Dictionary,
	status_id: String,
	duration: int,
) -> bool:
	return StatusRules.set_hostile_status(resolved, target, status_id, duration)


static func _remove_status(resolved: Dictionary, unit_id: String, status_id: String) -> void:
	StatusRules.remove_status(resolved, unit_id, status_id)


static func _set_push(
	state: Dictionary,
	resolved: Dictionary,
	actor: Dictionary,
	target: Dictionary,
	force: int,
) -> void:
	EffectRules.set_push(state, resolved, actor, target, force)


static func _shares_conduction_area(
	state: Dictionary,
	first: Dictionary,
	second: Dictionary,
) -> bool:
	return EffectRules.shares_conduction_area(state, first, second)


static func _field_power_bonus(state: Dictionary, actor: Dictionary, element: String) -> int:
	return EffectRules.field_power_bonus(state, actor, element)


static func _grid_cell_definition(state: Dictionary, cell: Vector2i) -> Dictionary:
	return Terrain.cell_definition(state, cell)


static func _grid_cell_has_tag(state: Dictionary, cell: Vector2i, tag: String) -> bool:
	return tag in _grid_cell_definition(state, cell).get("tags", [])


static func linked_surface_cells(state: Dictionary, origin: Vector2i) -> Array[Vector2i]:
	return EffectRules.linked_surface_cells(state, origin)


static func _effect_steps_apply_to_cell(
	state: Dictionary,
	action: Dictionary,
	cell: Vector2i,
) -> bool:
	return EffectRules.effect_steps_apply_to_cell(state, action, cell)


static func _apply_authored_effects(
	state: Dictionary,
	resolved: Dictionary,
	actor: Dictionary,
	target: Dictionary,
	action: Dictionary,
	target_cell: Vector2i,
) -> void:
	EffectRules.apply_authored_effects(state, resolved, actor, target, action, target_cell)


static func _authored_effects_allow_unit_target(action: Dictionary, target: Dictionary, state: Dictionary) -> bool:
	return EffectRules.authored_effects_allow_unit_target(action, target, state)


static func _is_grid_focus_cell(state: Dictionary, cell: Vector2i) -> bool:
	return ((state.get("grid", {}) as Dictionary).get("focus", {}) as Dictionary).get(
		"cell", INVALID_CELL
	) == cell


static func _grid_inside(state: Dictionary, cell: Vector2i) -> bool:
	var grid: Dictionary = state.get("grid", {})
	return (
		cell.x >= 0 and cell.y >= 0
		and cell.x < int(grid.get("width", 0))
		and cell.y < int(grid.get("height", 0))
	)


static func _grid_occupant(state: Dictionary, cell: Vector2i) -> String:
	for raw_id in state.get("units", {}):
		var unit := unit_definition(state, str(raw_id))
		if int(unit.get("hp", 0)) > 0 and unit.get("cell", Vector2i(-1, -1)) == cell:
			return str(raw_id)
	return ""


static func _secondary_cell_available(
	state: Dictionary,
	action: Dictionary,
	target: Dictionary,
	cell: Vector2i,
) -> bool:
	if not _grid_inside(state, cell) or not target.has("cell"):
		return false
	var origin: Vector2i = target.get("cell", INVALID_CELL)
	if (
		cell == origin
		or Terrain.action_distance(state, origin, cell) > maxi(0, int(action.get("throwRange", 0)))
		or bool(_grid_cell_definition(state, cell).get("blocked", true))
		or not _grid_occupant(state, cell).is_empty()
	):
		return false
	var focus: Dictionary = (state.get("grid", {}) as Dictionary).get("focus", {})
	return focus.get("cell", INVALID_CELL) != cell


static func _cell_label(cell: Vector2i) -> String:
	return "%s%d" % [String.chr(65 + cell.x), cell.y + 1]


static func _compose_movement_preview(
	resolved: Dictionary,
	actor_id: String,
	path: Array[Vector2i],
	fall_damage: int,
) -> void:
	if path.is_empty():
		return
	var moves: Dictionary = resolved.get("moves", {})
	moves[actor_id] = path[-1]
	resolved["moves"] = moves
	resolved["movementPath"] = path.duplicate()
	if fall_damage > 0:
		_add_fixed_damage(resolved, actor_id, fall_damage)
		resolved["fallDamage"] = int(resolved.get("fallDamage", 0)) + fall_damage
		(resolved.get("notes", []) as Array).append(
			"Падение по пути наносит %d HP." % fall_damage
		)


static func _apply_guard_preview(state: Dictionary, resolved: Dictionary, action: Dictionary, area_contact := false) -> void:
	var damage: Dictionary = resolved.get("damage", {})
	for raw_id in damage.keys():
		var unit_id := str(raw_id)
		var unit := unit_definition(state, unit_id)
		damage[unit_id] = StatusRules.damage_amount(unit, int(damage[unit_id]), false)
		var fixed := StatusRules.damage_amount(unit, int(resolved.get("fixedDamage", {}).get(unit_id, 0)), false)
		if _has_status(unit, "guard"):
			if int(damage[unit_id]) > 0:
				var contacts: Dictionary = resolved.get("contactEvents", {})
				contacts[unit_id] = "guard"
				resolved["contactEvents"] = contacts
			damage[unit_id] = ceili(float(damage[unit_id]) * 0.5)
			fixed = ceili(float(fixed) * 0.5)
			_remove_status(resolved, unit_id, "guard")
			(resolved.get("notes", []) as Array).append("Защита уменьшает входящий урон.")
		if fixed > 0:
			var fixed_amounts: Dictionary = resolved.get("unabsorbableDamage", {})
			fixed_amounts[unit_id] = fixed
			resolved["unabsorbableDamage"] = fixed_amounts
	resolved["damage"] = damage
	if not area_contact:
		_apply_barriers(state, resolved, action)


static func _apply_barriers(state: Dictionary, resolved: Dictionary, action: Dictionary) -> void:
	var damage: Dictionary = resolved.get("damage", {})
	for id: String in damage:
		var unit := unit_definition(state, id)
		var unabsorbable := mini(int(damage[id]), int(resolved.get("unabsorbableDamage", {}).get(id, 0)))
		var eligible := int(damage[id]) - unabsorbable
		if eligible > 0 and not ReactionRules.sources(unit, "barrier").is_empty():
			damage[id] = unabsorbable + ReactionRules.absorb(state, resolved, unit, action, eligible)
	_apply_conditional_pushes(state, resolved)
	ReactionRules.apply_events(state, resolved)
	for id: String in damage:
		var unit := unit_definition(state, id)
		var unabsorbable := mini(int(damage[id]), int(resolved.get("unabsorbableDamage", {}).get(id, 0)))
		var direct := maxi(0, int(damage[id]) - unabsorbable) if id in resolved.get("directDamageIds", []) else 0
		StatusRules.remove_after_damage(resolved, unit, int(damage[id]), direct)


static func _apply_conditional_pushes(state: Dictionary, resolved: Dictionary) -> void:
	for id: String in resolved.get("conditionalPushes", {}):
		var target := unit_definition(state, id)
		if ReactionRules.own_barrier_remaining(target, resolved):
			ReactionRules.add_feedback(resolved, "%s · Несокрушимый: барьер удержал от толчка." % target.name)
			continue
		var push := {}
		EffectRules.apply_push(state, push, resolved.conditionalPushes[id], target)
		if not push.get("moves", {}).has(id) or push.moves[id] in resolved.moves.values():
			continue
		resolved.moves[id] = push.moves[id]
		if push.get("iceSlides", {}).has(id):
			var slides: Dictionary = resolved.get("iceSlides", {})
			slides[id] = push.iceSlides[id]
			resolved["iceSlides"] = slides
		var fall := int(push.get("fallDamage", 0))
		if fall > 0:
			var actual := StatusRules.damage_amount(target, fall, false)
			if _has_status(target, "guard"):
				actual = ceili(float(actual) * 0.5)
			_add_fixed_damage(resolved, id, actual)
			var bypass: Dictionary = resolved.get("unabsorbableDamage", {})
			bypass[id] = int(bypass.get(id, 0)) + actual
			resolved["unabsorbableDamage"] = bypass
			resolved["fallDamage"] = int(resolved.get("fallDamage", 0)) + actual
	resolved.erase("conditionalPushes")


## Geometric intent only: never read resolved damage, hit, crit or cell deltas.
static func target_unavailable_reason(state: Dictionary, action_id: String, _cell: Vector2i, target_id: String) -> String:
	var actor_id := current_unit_id(state)
	var actor := unit_definition(state, actor_id)
	var action := command_definition(state, action_id)
	if int(actor.get("mp", 0)) < int(action.get("mpCost", 0)):
		return "Недостаточно MP."
	if not held_target_id(state, actor_id).is_empty():
		return "Носитель может только бросить, опустить или удерживать и защищаться."
	var partner_reason := duo_partner_unavailable_reason(state, action_id)
	if not partner_reason.is_empty():
		return partner_reason
	var condition_reason := action_condition_reason(state, action_id, target_id)
	if not condition_reason.is_empty(): return condition_reason
	if str(action.get("target", "")) == "cell":
		return "Содержимое, препятствие или теги клетки не подходят этому действию."
	if target_id.is_empty():
		return "На клетке нет подходящего бойца."
	var target := unit_definition(state, target_id)
	if is_held(state, target_id):
		return "Поднятую цель нельзя выбирать."
	if str(action.get("effect", "")) == "lift_throw" and int(target.get("weightClass", 1)) > int(action.get("maxLiftWeight", 0)):
		return "Цель слишком тяжёлая для подъёма."
	if str(action.get("target", "")) == "enemy" and str(actor.get("team", "")) == str(target.get("team", "")):
		return "Действие применяется к врагу."
	if str(action.get("target", "")) == "ally" and str(actor.get("team", "")) != str(target.get("team", "")):
		return "Действие применяется к союзнику."
	if action.has("overhealBarrier") and int(target.get("hp", 0)) >= int(target.get("maxHp", 1)):
		return "HP цели полны, остаточный барьер не обновится."
	return "Состояние цели или условия действия не позволяют применить его."


static func elemental_intent(state: Dictionary, action: Dictionary, center: Vector2i, aim_mode: String, target_id := "") -> Dictionary:
	var mask := EffectRules.impacts(action)
	if mask == 0 or not _grid_inside(state, center):
		return {}
	var actor := unit_definition(state, current_unit_id(state))
	var area := _has_authored_area(action)
	var centers: Array[Vector2i] = [center]
	if area:
		centers.assign(Area.project(state, action, actor.get("cell", INVALID_CELL), center).cells)
	var kinds := PackedStringArray()
	var labels := PackedStringArray()
	var cells := {}
	var cell_kinds := {}
	var participants := {}
	var conducted := {}
	var conducts := (mask & EffectRules.Impact.CONDUCT) != 0 and _application_power(state, actor, action) > 0
	for cell in centers:
		var target := _area_target(state, action, actor, cell) if area else unit_definition(state, target_id)
		if not area and target.is_empty() and aim_mode == "cell" and action.get("target") == "cell" \
				and not action.has("surfaceTag") and not _spark_uses_surface(state, action, cell):
			target = unit_definition(state, _grid_occupant(state, cell))
		var kind := EffectRules.surface_reaction(state, action, cell, not target.is_empty() or action.get("target") == "cell")
		if not kind.is_empty():
			if kind.kind not in kinds: kinds.append(kind.kind)
			if kind.label not in labels: labels.append(kind.label)
			for patch_cell: Vector2i in kind.cells:
				cells[patch_cell] = true
				cell_kinds[patch_cell] = kind.kind
		if not target.is_empty() and not target.has("worldItemId"):
			var unit_labels := PackedStringArray()
			var wet := _is_wet(state, target)
			var frozen := _is_frozen(state, target)
			var perceived := perceived_status_target(state, str(actor.get("team", "")), target)
			if (mask & EffectRules.Impact.SOAK) and StatusRules.adjusted_duration(perceived, "wet", 2) > 0:
				unit_labels.append("Намокание")
			if (mask & EffectRules.Impact.QUENCH) and _has_status(target, "burning"):
				unit_labels.append("Тушение")
			if (mask & EffectRules.Impact.CHILL) and wet:
				unit_labels.append("Заморозка" if StatusRules.adjusted_duration(perceived, "frozen", 1) > 0 else "Снятие намокания")
			if (mask & EffectRules.Impact.HEAT) and _has_status(target, "frozen"):
				unit_labels.append("Паровой импульс" if action.get("effect") == "kindle" else "Оттепель")
			elif (mask & EffectRules.Impact.HEAT) and action.get("effect") == "kindle" and wet and not frozen:
				unit_labels.append("Испарение")
			elif (mask & EffectRules.Impact.IGNITE) and not wet and not frozen and StatusRules.adjusted_duration(perceived, "burning", 2) > 0:
				unit_labels.append("Горение")
			if not unit_labels.is_empty():
				participants[str(target.id)] = true
				cells[cell] = true
				for label in unit_labels:
					if label not in labels: labels.append(label)
		var ground := target.is_empty() and (aim_mode == "cell" or area) and _spark_uses_surface(state, action, cell)
		if conducts and (ground or (not target.is_empty() and _is_wet(state, target) and not target.has("worldItemId"))):
			var source := {"id": "", "cell": cell} if ground else target
			if "Проводящая цепь" not in labels: labels.append("Проводящая цепь")
			if ground:
				for wet_cell in linked_surface_cells(state, cell):
					if _grid_cell_has_tag(state, wet_cell, "wet"): cells[wet_cell] = true
			else:
				participants[str(target.id)] = true
			for chained: Dictionary in state.get("units", {}).values():
				if _can_chain_spark(state, source, chained, ground):
					participants[str(chained.id)] = true
					conducted[str(chained.id)] = true
					if chained.has("cell"): cells[chained.cell] = true
	return {"labels": labels, "kinds": kinds, "cells": cells.keys(), "cellKinds": cell_kinds,
		"targets": participants.keys(), "conductedTargets": conducted.keys()}


static func action_footprint(state: Dictionary, action_id: String, center: Vector2i, aim_mode := "", target_id := "", declared_intent: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _grid_inside(state, center):
		return result
	result.append(center)
	var action := command_definition(state, action_id)
	var mode := aim_mode if not aim_mode.is_empty() else ("cell" if action.get("target") == "cell" else "unit")
	var subject := target_id if mode == "cell" or not target_id.is_empty() else _grid_occupant(state, center)
	var intent := elemental_intent(state, action, center, mode, subject) if declared_intent.is_empty() else declared_intent
	var projected_cells: Array = intent.get("cells", [])
	if _has_authored_area(action):
		var actor := unit_definition(state, current_unit_id(state))
		var projection := Area.project(state, action, actor.get("cell", INVALID_CELL), center)
		result.assign(projection.cells + projection.barriers)
		for cell: Vector2i in projected_cells:
			if cell not in result: result.append(cell)
		return result
	for cell: Vector2i in projected_cells:
		if cell not in result: result.append(cell)
	var preset := str(action.get("effect", ""))
	var tags: Array = _grid_cell_definition(state, center).get("tags", [])
	if preset == "steam_breach" and "frozen" in tags:
		result = linked_surface_cells(state, center)
	if preset == "duo_pulse":
		var target := unit_definition(state, _grid_occupant(state, center))
		var actor := unit_definition(state, current_unit_id(state))
		if not target.is_empty() and _is_wet(state, target):
			for raw_id in state.get("units", {}):
				var unit := unit_definition(state, str(raw_id))
				var chains: bool = (
					not is_held(state, str(raw_id)) and int(unit.get("hp", 0)) > 0
					and unit.get("team") != actor.get("team")
					and _shares_conduction_area(state, target, unit) and _is_wet(state, unit)
				)
				if chains and unit.has("cell") and unit["cell"] not in result:
					result.append(unit["cell"])
	var footprint_target: Dictionary = (state.get("units", {}) as Dictionary).get(_grid_occupant(state, center), {})
	for raw_effect in action.get("effects", []):
		var effect := raw_effect as Dictionary
		if str(effect.get("operation", "")) != "spread" or not EffectRules.target_conditions_met(effect, footprint_target):
			continue
		var grid: Dictionary = state.get("grid", {})
		for y in int(grid.get("height", 0)):
			for x in int(grid.get("width", 0)):
				var cell := Vector2i(x, y)
				if cell not in result and Terrain.action_distance(state, center, cell) <= maxi(1, int(effect.get("spreadRadius", 1))):
					result.append(cell)
	return result


static func action_moves_actor(action: Dictionary) -> bool:
	for raw_effect in action.get("effects", []):
		if str((raw_effect as Dictionary).get("operation", "")) == "move_actor":
			return true
	return false


static func _held_throw_range(state: Dictionary, carrier_id: String) -> int:
	return maxi(1, int(_held_lift_action(state, carrier_id).get("throwRange", 1)))


static func _held_lift_action(state: Dictionary, carrier_id: String) -> Dictionary:
	var carrier := unit_definition(state, carrier_id)
	for raw_action_id in carrier.get("actions", []):
		var action := action_definition(str(raw_action_id))
		if str(action.get("effect", "")) == "lift_throw":
			return action
	return {}


static func _release_cell_available(state: Dictionary, carrier_id: String, cell: Vector2i) -> bool:
	if (
		not _grid_inside(state, cell)
		or bool(_grid_cell_definition(state, cell).get("blocked", true))
		or _is_grid_focus_cell(state, cell)
	):
		return false
	var held_id := held_target_id(state, carrier_id)
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		if unit_id == held_id:
			continue
		var unit := unit_definition(state, unit_id)
		if int(unit.get("hp", 0)) > 0 and unit.get("cell", INVALID_CELL) == cell:
			var held:=unit_definition(state,held_id)
			return held.has("worldItemId") and unit_id!=carrier_id and (held.get("worldItemBreakable",false) or _nearest_release_cell_for_units(state,state.units,unit_id,held_id)!=INVALID_CELL)
	return true


static func _nearest_release_cell(state: Dictionary, carrier_id: String) -> Vector2i:
	var held_id := held_target_id(state, carrier_id)
	var preferred: Array[Vector2i] = []
	if unit_definition(state, held_id).has("worldItemId"):
		preferred = Mechanisms.plate_cells(state)
	return _nearest_release_cell_for_units(
		state, state.get("units", {}) as Dictionary, carrier_id, held_id, preferred
	)


static func _nearest_release_cell_for_units(
	state: Dictionary,
	units: Dictionary,
	carrier_id: String,
	held_id: String,
	preferred: Array[Vector2i] = [],
) -> Vector2i:
	if not units.has(carrier_id):
		return INVALID_CELL
	var origin: Vector2i = (units[carrier_id] as Dictionary).get("cell", INVALID_CELL)
	if origin == INVALID_CELL:
		return INVALID_CELL
	var grid := state.get("grid", {}) as Dictionary
	var candidates: Array[Vector2i] = []
	for y in int(grid.get("height", 0)):
		for x in int(grid.get("width", 0)):
			var cell := Vector2i(x, y)
			if bool(_grid_cell_definition(state, cell).get("blocked", true)) or _is_grid_focus_cell(state, cell):
				continue
			var occupied := false
			for raw_id in units:
				var unit_id := str(raw_id)
				if unit_id in [carrier_id, held_id]:
					continue
				var unit := units[unit_id] as Dictionary
				if int(unit.get("hp", 0)) > 0 and unit.get("cell", INVALID_CELL) == cell:
					occupied = true
					break
			var carrier_dead := int((units[carrier_id] as Dictionary).get("hp", 0)) <= 0
			if not occupied and (cell != origin or carrier_dead):
				candidates.append(cell)
	for cell in preferred:
		var offset := (cell - origin).abs()
		if cell in candidates and offset.x + offset.y == 1:
			return cell
	candidates.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		var left_distance := absi(left.x - origin.x) + absi(left.y - origin.y)
		var right_distance := absi(right.x - origin.x) + absi(right.y - origin.y)
		return left_distance < right_distance or (
			left_distance == right_distance and _cell_label(left) < _cell_label(right)
		)
	)
	return candidates[0] if not candidates.is_empty() else INVALID_CELL


static func _strip_held_effects(state: Dictionary, resolved: Dictionary) -> void:
	for key in ["damage", "fixedDamage", "setStatuses", "removeStatuses", "restoreHp", "restoreMp", "moves"]:
		var values := resolved.get(key, {}) as Dictionary
		for raw_id in values.keys():
			if is_held(state, str(raw_id)):
				values.erase(raw_id)
		resolved[key] = values


static func _normalize_held_timeline(units: Dictionary, holds: Dictionary) -> void:
	var held_ids: Array[String] = []
	for raw_held_id in holds.values():
		held_ids.append(str(raw_held_id))
	for raw_carrier_id in holds:
		_advance_unit_past_current(units, str(holds[raw_carrier_id]), held_ids)


static func _advance_unit_past_current(
	units: Dictionary,
	unit_id: String,
	ignored_ids: Array[String] = [],
) -> void:
	if not units.has(unit_id):
		return
	if units[unit_id].has("worldItemId"):return
	var current_at := INF
	for raw_id in units:
		var other_id := str(raw_id)
		if other_id == unit_id or other_id in ignored_ids:
			continue
		var other := units[other_id] as Dictionary
		if int(other.get("hp", 0)) > 0 and not other.has("worldItemId"):
			current_at = minf(current_at, float(other.get("nextAt", 0.0)))
	if is_inf(current_at):
		return
	var unit := units[unit_id] as Dictionary
	var delay := float(TimeRules.action({}, unit).recovery)
	var scheduled := float(unit.get("nextAt", 0.0))
	if scheduled <= current_at:
		unit["nextAt"] = scheduled + (floorf((current_at - scheduled) / delay) + 1.0) * delay
	units[unit_id] = unit

static func _filter_world_item_effects(state: Dictionary,resolved: Dictionary) -> void:
	for id in state.get("units",{}):
		var unit: Dictionary=state.units[id]
		if not unit.has("worldItemId"):continue
		for key in ["setStatuses","removeStatuses","restoreHp","restoreMp"]:resolved.get(key,{}).erase(id)
		if not unit.get("worldItemBreakable",false):
			resolved.get("damage",{}).erase(id);resolved.get("fixedDamage",{}).erase(id)


static func _invalid_preview(message: String) -> Dictionary:
	return {"ok": false, "error": message, "summary": message}
