extends RefCounted
## Repeatable player choices. Rank before resolving a contact and use the plan
## only to verify movement, field coverage, and legality.

const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const TimeRules := preload("res://scripts/prototypes/ember_combat_time.gd")

const MIXED := [
	"kindle", "kai_armor_break", "mira_cleanse", "mira_mend", "mira_regen",
	"orik_fortify", "sena_dazzle", "silencing_pulse", "sena_dispel", "spark", "overload",
]
const ELEMENTAL := ["douse", "chill", "gust", "duo_pulse", "steam_breach"]
const CONTROL := ["mira_light_heal", "mira_quicken", "orik_ice_shackle", "orik_chill_step", "sena_lag"]
const DEFENSE := ["orik_barrier", "orik_intercept", "orik_counter_stance"]


static func choice(state: Dictionary, style: String) -> Dictionary:
	var actor := Combat.unit_definition(state, Combat.current_unit_id(state))
	var basic := "mira_water_shot" if actor.id == "mira" else "strike"
	var candidates := [basic]
	if style != "basic":
		candidates.append_array(MIXED)
	if style == "elemental":
		candidates.append_array(ELEMENTAL)
	if style == "light-heal":
		candidates.append("time_light_heal")
	if style == "control":
		candidates.append_array(CONTROL)
	if style == "defense":
		candidates.append_array(DEFENSE)
	var legal := Combat.command_ids_for_current_actor(state, false)
	var options: Array[Dictionary] = []
	for id: String in candidates:
		if id not in legal:
			continue
		var action := Combat.command_definition(state, id)
		for target_id in Combat.eligible_target_ids(state, id):
			var target := Combat.unit_definition(state, target_id)
			var margin := _value(state, actor, target, action, style)
			if margin > 0.0:
				options.append({"action": id, "target": target_id, "basic": id == basic, "score": margin})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_equal_approx(a.score, b.score):
			return str(a.action) + ":" + str(a.target) < str(b.action) + ":" + str(b.target)
		return a.score > b.score)
	for option in options:
		var target := Combat.unit_definition(state, option.target)
		var plan := Grid.action_plan(state, option.action, target.cell, Combat.INVALID_CELL, Combat.INVALID_CELL, "throw", {}, option.target)
		if not plan.get("ok", false) or not plan.get("willExecute", false):
			continue
		var conducted: Array = plan.get("elementalIntent", {}).get("conductedTargets", [])
		if conducted.any(func(id: String) -> bool: return state.units[id].team == "hero"):
			continue
		option["plan"] = plan
		return option
	return {}


static func _value(state: Dictionary, actor: Dictionary, target: Dictionary, action: Dictionary, style: String) -> float:
	var id := str(action.id)
	var opposing: bool = target.team != actor.team
	var tick := Status.turn_end(target)
	var value := 0.0
	var hp := int(target.hp)
	if opposing and int(action.get("power", 0)) > 0:
		var viewed := target.duplicate()
		viewed.resistances = Combat.observed_resistances(state, "hero", str(target.id), "damage")
		var contact := Damage.scaled_action_damage(actor, viewed, action, int(action.power), false)
		var chance := float(Damage.hit_chance(actor, viewed, action)) / 100.0
		value = float(mini(hp, contact)) * chance
		if contact >= hp:
			value += chance * 5.0
		if float(target.nextAt) <= float(actor.nextAt) + 60.0:
			value += 0.9 if contact >= hp else 0.3
		if float(target.get("res", 0)) < float(target.get("def", 0)) and id == "mira_water_shot":
			value += 0.3
	if action.get("techniqueTransform") == "invert_heal":
		return value - float(action.get("mpCost", 0)) * 0.14
	if action.has("overhealBarrier") and not opposing:
		var amount := Combat.TechniqueRules.direct_healing(action)
		var offer := Combat.ReactionRules.overheal_offer(target, amount, action.overhealBarrier, hp)
		if offer.get("improves", false) and _nearby_threat(state, target, 3):
			var current := int(target.get("reactionState", {}).get(action.overhealBarrier.statusId, {}).get("remaining", 0))
			return value + mini(int(target.maxHp) - hp, amount) * 0.7 + float(offer.remaining - current) * 0.92
	match id:
		"orik_barrier":
			if not Status.has(target, "ward_barrier") and _nearby_threat(state, target, 3):
				value += 7.0 + (3.0 if hp <= 10 else 0.0)
		"orik_intercept":
			if not Status.has(actor, "warden_cover") and hp < int(actor.hp) \
					and Terrain.action_distance(state, actor.cell, target.cell) <= 2 and _nearby_threat(state, target, 2):
				value += 9.0 if hp <= 12 else 4.0
		"orik_counter_stance":
			if not Status.has(actor, "warden_counter") and _nearby_threat(state, actor, 2) and _foe_hp(state) >= 16:
				value += 9.0
		"mira_mend":
			var missing := int(target.maxHp) - hp
			if missing < 7 or int(tick.hp) > 7:
				return 0.0
			value += mini(missing, 12) * 0.7 + (3.0 if int(tick.hp) <= 4 else 0.0)
		"time_light_heal", "mira_light_heal":
			var missing := int(target.maxHp) - hp
			if missing < 5 or int(tick.hp) > (12 if id == "mira_light_heal" else 10):
				return 0.0
			value += mini(missing, 5) * 0.85 + (2.5 if int(tick.hp) <= 5 else 0.0)
		"mira_quicken":
			if _foe_hp(state) >= 25 and not Status.has(target, "haste"):
				value += 7.0 if Status.has(target, "slow") else 4.5
		"sena_lag":
			if hp >= 10 and float(target.nextAt) <= float(actor.nextAt) + 60.0 and not Status.has(target, "slow"):
				value += 6.0
		"orik_ice_shackle", "orik_chill_step":
			if hp >= 10 and not Status.has(target, "rooted") and not Status.has(target, "hobbled") and _melee_must_approach(state, target):
				value += 7.5 if id == "orik_ice_shackle" else 6.0
		"mira_regen":
			if Status.has(target, "regeneration") or hp < 7 or hp + 6 > int(target.maxHp) or _foe_hp(state) < 22:
				return 0.0
			value += 6.0
		"mira_cleanse":
			var removed_risk := 0.0
			for status in target.get("statuses", {}):
				var definition := Status.definition(str(status))
				if definition.get("kind") == "debuff":
					removed_risk += maxi(0, -int(definition.get("turnEndHpChange", 0))) * mini(2, Status.remaining(target.statuses[status]))
					if definition.get("blocksCasting", false) and target.id == "mira":
						removed_risk += 4.0
			value += removed_risk * 0.7
			if removed_risk > 0.0 and int(tick.hp) <= 2:
				value += 4.0
		"kai_armor_break":
			if hp >= 14 and int(target.def) >= 6 and not Status.has(target, "physical_defense_down"):
				value += 2.4
		"kindle":
			var known := Combat.observed_resistances(state, "hero", str(target.id), "status")
			if hp > 7 and not Status.has(target, "burning") and not _wet(state, target) and int(known.get("burning", 0)) != -1:
				value += 2.6
		"orik_fortify":
			if hp >= 6 and hp < 13 and _foe_hp(state) >= 24 and not Status.has(target, "physical_defense_up"):
				value += 5.0
		"sena_dazzle":
			if hp > 12 and not Status.has(target, "blind"):
				value += 1.8
		"silencing_pulse":
			if hp >= 12 and not Status.has(target, "silence") and _cast_mp_threat(state, target):
				value += 7.0
		"sena_dispel":
			if hp >= 9 and (Status.has(target, "guard") or Status.has(target, "physical_defense_up") or Status.has(target, "regeneration")):
				value += 5.5
		"douse":
			var known := Combat.observed_resistances(state, "hero", str(target.id), "status")
			if style == "elemental" and hp >= 9 and not _wet(state, target) and int(known.get("wet", 0)) != -1 and _party_uses(state, "spark"):
				value += 9.0
			elif style == "elemental" and _wet(state, target):
				value -= 4.0
		"chill":
			if hp >= 9 and _wet(state, target):
				value += 4.0
		"spark", "duo_pulse":
			if _wet(state, target):
				value += 8.0 if style == "elemental" else 1.5
	var spent := float(action.get("mpCost", 0)) + float(action.get("partnerMpCost", 0))
	var timing := TimeRules.action(action, actor, Combat.unit_definition(state, str(action.get("partnerId", ""))))
	# Normalize within the actor's base speed to retain the previous policy
	# scale while comparing the actual costs of modified abilities.
	var delay := (float(timing.recovery) + float(timing.preparation) + float(timing.partner) * 0.65) * float(actor.get("speed", 10)) / 10.0
	return value / (0.55 + delay * 0.0045) - spent * 0.16


static func _nearby_threat(state: Dictionary, unit: Dictionary, reach: int) -> bool:
	return state.units.values().any(func(foe: Dictionary) -> bool:
		return foe.team == "enemy" and int(foe.hp) > 0 and foe.has("cell") \
			and Terrain.action_distance(state, unit.cell, foe.cell) <= reach)


static func _wet(state: Dictionary, unit: Dictionary) -> bool:
	return Status.has(unit, "wet") or "wet" in Terrain.cell_definition(state, unit.cell).get("tags", [])


static func _melee_must_approach(state: Dictionary, unit: Dictionary) -> bool:
	if not unit.has("cell"):
		return false
	for id in unit.actions:
		var definition := Combat.command_definition(state, id)
		if int(definition.get("range", 0)) > 1 and int(definition.get("power", 0)) > 0:
			return false
	for hero: Dictionary in state.units.values():
		if hero.team == "hero" and int(hero.hp) > 0 and hero.has("cell") and Terrain.action_distance(state, hero.cell, unit.cell) <= 1:
			return false
	return true


static func _party_uses(state: Dictionary, action: String) -> bool:
	for unit: Dictionary in state.units.values():
		if unit.team == "hero" and int(unit.hp) > 0 and action in unit.actions and int(unit.mp) >= int(Combat.action_definition(action).get("mpCost", 0)):
			return true
	return false


static func _cast_mp_threat(state: Dictionary, unit: Dictionary) -> bool:
	for id: String in unit.actions:
		var action := Combat.command_definition(state, id)
		if action.get("requiresCasting", false) and int(unit.mp) >= int(action.get("mpCost", 0)):
			return true
	return false


static func _foe_hp(state: Dictionary) -> int:
	var hp := 0
	for unit: Dictionary in state.units.values():
		if unit.team == "enemy":
			hp += int(unit.hp)
	return hp


static func approach_cell(state: Dictionary) -> Vector2i:
	var actor := Combat.unit_definition(state, Combat.current_unit_id(state))
	var field := Grid.action_plan_context(state, "__move")
	var origin: Vector2i = actor.cell
	var best := Combat.INVALID_CELL
	var best_score := INF
	for cell: Vector2i in field.movementField.costs:
		if cell == origin:
			continue
		for unit: Dictionary in state.units.values():
			if unit.team != "enemy" or int(unit.hp) <= 0:
				continue
			var delta: Vector2i = cell - unit.cell
			var score := float(abs(delta.x) + abs(delta.y)) + float(field.movementField.costs[cell]) * 0.03
			if score < best_score:
				best = cell
				best_score = score
	return best
