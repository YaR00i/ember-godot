extends SceneTree
## Comparable resolver-only series; no input, user profile, or save mutation.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Policy := preload("res://tools/fixtures/ember_combat_economy_policy.gd")
const Encounters := preload("res://scripts/prototypes/ember_encounter_catalog.gd")

const ROOMS := ["lake_beetle_pass", "lake_fox_copse", "lake_beaver_dam", "lake_tactics"]
const SEEDS := [13, 61, 127, 211, 409]
const ACTION_LIMIT := 72


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_matrix()
	_status_trials()
	var items := EmberInteractionContent.item_definitions()
	var party := Party.battle_snapshot(Party.new_game(items), items)
	var case_filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--room="):
			case_filter = arg.trim_prefix("--room=")
	for id: String in ROOMS:
		if not case_filter.is_empty() and id != case_filter:
			continue
		var encounter := Encounters.definition(id)
		var active: Array[String] = Party.HERO_IDS if id == "lake_tactics" else Party.STARTING_HERO_IDS
		var styles := ["basic", "mixed", "elemental"] if id == "lake_tactics" else ["basic", "mixed"]
		for seed: int in SEEDS:
			var start: Dictionary = encounter.initial_state(party, seed, active)
			if id == "lake_tactics":
				_gallery_trial(start)
			for style: String in styles:
				var metrics := simulate(start, style)
				print("ECONOMY_RUN ", JSON.stringify({"room": id, "seed": seed, "style": style, "party": active, "metrics": metrics}))
	quit()


func _gallery_trial(state: Dictionary) -> void:
	# A matched opening in the authored gallery. Mira can reach the shooter,
	# Sena can follow, and both branches of the comparison can use the pool.
	state.units.mira.cell = Vector2i(2, 2)
	state.units.sena.cell = Vector2i(4, 1)
	state.units.lake_marksman.cell = Vector2i(5, 2)
	state.units.mira.nextAt = 0.0
	state.units.sena.nextAt = 20.0
	state.units.lake_marksman.nextAt = 75.0
	state.units.lake_storm_wisp.nextAt = 85.0


func _status_trials() -> void:
	# All three choices take the same turn under the same poison. This also
	# checks the self-target case where removal occurs before the current tick.
	var poisoned := Combat.initial_state(13)
	poisoned.units.mira.hp = 7
	poisoned.units.mira.statuses = {"poison": 2}
	for id in ["defend", "mira_cleanse", "mira_mend"]:
		var applied := Combat.commit(poisoned, Combat.preview(poisoned, id, "mira"))
		print("ECONOMY_CASE ", JSON.stringify({"action": id, "hp": applied.units.mira.hp,
			"mp": applied.units.mira.mp, "statuses": applied.units.mira.statuses,
			"nextAt": applied.units.mira.nextAt, "committed": applied.turn == poisoned.turn + 1}))
	for seed in SEEDS:
		var ready := Combat.initial_state(seed)
		ready.units.sena.nextAt = -1.0
		ready.units.warden.zone = ready.units.sena.zone
		ready.units.warden.hp = 10
		ready.units.warden.statuses = {"regeneration": 3, "physical_defense_up": 2, "poison": 2}
		var dispel := Combat.preview(ready, "sena_dispel", "warden")
		var before := Status.turn_end(ready.units.warden)
		var after := Status.turn_end(Combat.commit(ready, dispel).units.warden)
		print("ECONOMY_CASE ", JSON.stringify({"action": "sena_dispel", "seed": seed,
			"hit": dispel.get("hit", false), "healingBefore": before.healing,
			"healingAfter": after.healing, "poisonAfter": after.damage}))


func _matrix() -> void:
	for id in Combat.action_ids():
		var action := Combat.action_definition(id)
		var steps := PackedStringArray()
		for effect: Dictionary in action.get("effects", []):
			var summary := str(effect.get("id", ""))
			if effect.get("operation") == "apply_status":
				summary += " %d х." % Status.duration_for(str(effect.statusId), int(effect.get("statusDuration", 0)))
			steps.append(summary)
		var actor := {"str": 12, "mag": 10, "acc": 92}
		var target := {"def": 10, "res": 7, "eva": 10, "resistances": {}}
		print("ECONOMY_CARD ", JSON.stringify({
			"id": id, "name": action.name, "power": action.get("power", 0), "scaling": action.get("scaling", "none"),
			"damage": Damage.scaled_action_damage(actor, target, action, int(action.power), false) if int(action.power) > 0 else 0,
			"accuracy": Damage.hit_chance(actor, target, action), "accuracyModifier": action.get("accuracyModifier", 0),
			"mp": action.get("mpCost", 0), "delay": action.get("delay", 100), "windup": action.get("windup", 0),
			"reach": action.get("range", 0), "target": action.get("target", ""), "shape": action.get("areaShape", "legacy"),
			"radius": action.get("areaSize", 0), "anchor": action.get("areaAnchor", ""), "areaTeams": action.get("areaTeams", ""),
			"force": action.get("force", 0), "preset": action.get("effect", ""), "impacts": action.get("elementalImpacts", 0),
			"partner": action.get("partnerId", ""), "partnerMp": action.get("partnerMpCost", 0),
			"partnerDelay": action.get("partnerDelay", 0), "steps": steps,
		}))
	for base_defense in [4, 8, 16, 24]:
		var target := {"def": base_defense, "eva": base_defense, "resistances": {}}
		var actor := {"str": 12, "acc": 90}
		var action := Combat.action_definition("strike")
		var samples := PackedInt32Array()
		for value: int in [base_defense, base_defense + 6, base_defense - 6, roundi(base_defense * 1.35), roundi(base_defense * 0.65)]:
			target.def = maxi(0, value)
			samples.append(Damage.scaled_action_damage(actor, target, action, int(action.power), false))
		var clear := Damage.hit_chance(actor, target, action)
		actor.statuses = {"blind": 2}
		print("ECONOMY_STAT ", JSON.stringify({"defense": base_defense, "damage": samples,
			"accuracy": clear, "blind": Damage.hit_chance(actor, target, action)}))


static func simulate(start: Dictionary, style: String, carry_out: Dictionary = {}) -> Dictionary:
	var state := start.duplicate(true)
	var active := Combat.current_unit_id(state)
	var from := float(state.units[active].nextAt)
	var last := from
	var result := new_metrics()
	for _index in ACTION_LIMIT:
		if Combat.outcome(state) != "active":
			break
		var id := Combat.current_unit_id(state)
		if id.is_empty():
			break
		var unit: Dictionary = state.units[id]
		var hero: bool = unit.team == "hero"
		var action := Grid.automatic_command(state)
		if action.is_empty():
			if hero:
				var chosen := Policy.choice(state, style)
				action = chosen.plan.resolved if not chosen.is_empty() else _advance(state)
			else:
				action = Grid.enemy_command(state)
		if not action.get("ok", false):
			break
		var next := Combat.commit(state, action)
		if int(next.turn) != int(state.turn) + 1:
			break
		last = float(unit.nextAt)
		record(result, state, action, hero)
		state = next
	result["outcome"] = Combat.outcome(state)
	result["initiative"] = snappedf(last - from, 0.01)
	result["hpLeft"] = 0
	result["mpLeft"] = 0
	for unit: Dictionary in state.units.values():
		if unit.team == "hero":
			result.hpLeft += int(unit.hp)
			result.mpLeft += int(unit.mp)
	carry_out.assign(state)
	return result


static func _advance(state: Dictionary) -> Dictionary:
	var id := Combat.current_unit_id(state)
	var cell := Policy.approach_cell(state)
	var stop: Vector2i = state.units[id].cell if cell == Combat.INVALID_CELL else cell
	return Grid.command_preview(state, "defend", id, stop)


static func new_metrics() -> Dictionary:
	return {"heroTurns": 0, "enemyTurns": 0, "mp": 0, "items": 0, "damage": 0, "healing": 0,
		"statusApplies": {}, "statusContacts": {}, "statusTicks": {}, "statusRemovals": {}, "blockedCasts": 0,
		"shadowedCasts": 0, "commands": {}, "targets": {}, "reactions": 0, "moves": 0,
		"damageDealt": 0, "absorbed": 0, "cover": 0, "counters": 0, "orikTurns": 0}


static func record(result: Dictionary, before: Dictionary, solved: Dictionary, hero: bool) -> void:
	var id := str(solved.get("actorId", ""))
	var actor := Combat.unit_definition(before, id)
	var action := Combat.command_definition(before, str(solved.get("actionId", "")))
	if hero:
		result.heroTurns += 1
		if id == "orik": result.orikTurns += 1
		_add(result.commands, str(action.get("id", "wait")))
		_add(result.targets, str(solved.get("targetId", "")))
		result.mp += int(solved.get("mpCost", 0)) + int(solved.get("partnerMpCost", 0))
		result.items += int(solved.get("inventoryCost", {}).get("count", 0))
		result.moves += maxi(0, solved.get("movementPath", []).size() - 1)
		if not str(solved.get("reaction", "")).is_empty():
			result.reactions += 1
	else:
		result.enemyTurns += 1
		if Status.has(actor, "silence"):
			if solved.get("releaseAuthored", false) and action.get("requiresCasting", false):
				result.blockedCasts += 1
			else:
				result.shadowedCasts += _casting_options(before, id)
	for target in solved.get("damage", {}):
		var receiver := Combat.unit_definition(before, str(target))
		var amount := int(solved.damage[target])
		if receiver.get("team") == "hero":
			result.damage += mini(int(receiver.hp), amount)
		elif hero and receiver.get("team") == "enemy":
			result.damageDealt += mini(int(receiver.hp), amount)
		if amount > 0 and not action.is_empty() and Damage.defense_stat(action) == "def":
			for status in ["physical_defense_up", "physical_defense_down"]:
				if Status.has(receiver, status):
					_add(result.statusContacts, status)
		if amount > 0 and Status.has(actor, "blind"):
			_add(result.statusContacts, "blind")
	_record_defense(result, before, solved)
	for target in solved.get("restoreHp", {}):
		var receiver := Combat.unit_definition(before, str(target))
		if receiver.get("team") == "hero":
			var damaged_hp := maxi(0, int(receiver.hp) - int(solved.get("damage", {}).get(target, 0)))
			result.healing += maxi(0, int(solved.restoreHp[target]) - damaged_hp)
	if not solved.get("releaseAuthored", false):
		var ending := Combat.turn_end_preview(before, solved)
		if hero:
			result.damage += int(ending.get("damage", 0)) + int(ending.get("surfaceDamage", 0))
			result.healing += int(ending.get("healing", 0))
		if int(ending.get("healing", 0)) > 0:
			for name in ending.healingNames:
				_add(result.statusTicks, str(name))
		for tick: Dictionary in ending.get("damageTicks", []):
			if int(tick.amount) > 0:
				_add(result.statusTicks, str(tick.name))
	for target in solved.get("setStatuses", {}):
		for status in solved.setStatuses[target]:
			_add(result.statusApplies, str(status))
	for target in solved.get("removeStatuses", {}):
		for status in solved.removeStatuses[target]:
			_add(result.statusRemovals, str(status))


static func _record_defense(result: Dictionary, before: Dictionary, packet: Dictionary) -> void:
	for event: Dictionary in packet.get("reactionEvents", []):
		if before.units.get(event.ownerId, {}).get("team") != "hero":
			continue
		match event.kind:
			"barrier": result.absorbed += int(event.amount)
			"cover": result.cover += 1
			"counter": result.counters += 1
		result.mp += int(event.mp)
	var counter: Dictionary = packet.get("counter", {})
	if counter.is_empty():
		return
	for id: String in counter.get("damage", {}):
		var target := Combat.unit_definition(before, id)
		var hp_before := int(target.get("hp", 0)) - int(packet.get("damage", {}).get(id, 0))
		var damage := clampi(int(counter.damage[id]), 0, maxi(0, hp_before))
		if target.get("team") == "hero":
			result.damage += damage
		elif target.get("team") == "enemy":
			result.damageDealt += damage
	_record_defense(result, before, counter)


static func _add(table: Dictionary, key: String) -> void:
	if not key.is_empty():
		table[key] = int(table.get(key, 0)) + 1


static func _casting_options(state: Dictionary, id: String) -> int:
	# Record legal alternative casts as opportunities, never as prevented actions.
	var copy := state.duplicate(true)
	copy.units[id].statuses.erase("silence")
	var count := 0
	for command: String in Combat.command_ids_for_current_actor(copy, false):
		var action := Combat.command_definition(copy, command)
		if action.get("requiresCasting", false) and Combat.has_valid_target(copy, command):
			count += 1
	return count
