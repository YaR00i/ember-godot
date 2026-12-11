extends SceneTree
## Native data through the production resolver and grid, with matched seeds.

const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Timing := preload("res://scripts/prototypes/ember_combat_time.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Encounters := preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const Runner := preload("res://tools/test_combat_economy.gd")
const RunSlot := preload("res://scenes/ember_dungeon/dungeon_run_slot.gd")
var _failures: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_catalog()
	_speed()
	_hostile()
	_enemy_control()
	_movement()
	_healing()
	_limits()
	if "--series" in OS.get_cmdline_user_args():
		_series()
	for message in _failures:
		printerr("CONTROL FAIL ", message)
	if _failures.is_empty():
		print("CONTROL PASS statuses, targeting, movement, timing, healing and saved recipes")
	quit(0 if _failures.is_empty() else 1)


func _catalog() -> void:
	for id in ["mira_light_heal", "mira_quicken", "orik_ice_shackle", "orik_chill_step", "sena_lag", "kai_light_step"]:
		var definition := Combat.ActionCatalog.resource(id)
		_check(definition != null and definition.validation_errors().is_empty(), "published valid action " + id)
	for id in RunSlot.CARD_RECIPE_HISTORY:
		var revisions: Array = RunSlot.CARD_RECIPE_HISTORY[id]
		var after := {"1": {"encounter": id, "signature": revisions.back(), "fieldSignature": "field"}}
		_check(Encounters.definition(id).content_signature().sha256_text() == revisions.back(), "migration recipe " + id)
		for old in revisions.slice(0, -1):
			var before := {"1": {"encounter": id, "signature": old, "fieldSignature": "field"}}
			_check(RunSlot.cards_match(before, after) and not RunSlot.cards_match(after, before), "prior slot recipe " + id)
			before["1"].fieldSignature = "changed"
			_check(not RunSlot.cards_match(before, after), "migration rejects changed field " + id)


func _speed() -> void:
	var state := _field("mira")
	state.units.orik.nextAt = 90.0
	state.units.orik.speed = 10
	var plan := _plan(state, "mira_quicken", "orik")
	var fast := Combat.commit(state, plan.get("resolved", {}))
	_check(Status.has(fast.units.orik, "haste") and Status.has(fast.units.orik, "cast_focus")
		and is_equal_approx(fast.units.orik.nextAt, 900.0 / 14.0)
		and is_equal_approx(plan.get("waitingInitiative", {}).get("orik", {}).get("at", -1.0), fast.units.orik.nextAt),
		"ally haste and casting focus use common forecast")
	var refilled := state.duplicate(true)
	refilled.units.orik.statuses = {"haste": 1}
	var refreshed := Combat.commit(refilled, _plan(refilled, "mira_quicken", "orik").get("resolved", {}))
	_check(refreshed.units.orik.nextAt == 90.0 and refreshed.units.orik.statuses.get("haste") == 2,
		"refresh resets duration without retiming")
	refilled.units.orik.statuses = {"slow": 2}
	var reversed := Combat.commit(refilled, _plan(refilled, "mira_quicken", "orik").get("resolved", {}))
	_check(Status.has(reversed.units.orik, "haste") and not Status.has(reversed.units.orik, "slow")
		and is_equal_approx(reversed.units.orik.nextAt, 540.0 / 14.0), "haste replaces an opposite status")
	var cleansed := Combat.commit(refilled, _plan(refilled, "mira_cleanse", "orik").get("resolved", {}))
	_check(not Status.has(cleansed.units.orik, "slow") and is_equal_approx(cleansed.units.orik.nextAt, 54.0), "cleanse reprices waiting")
	var self_plan := _plan(state, "mira_quicken", "mira")
	var self_cast := Combat.commit(state, self_plan.get("resolved", {}))
	var duration := int(self_cast.units.mira.statuses.get("haste", 0))
	_check(duration == 2 and is_equal_approx(self_cast.units.mira.nextAt, 52.5)
		and is_equal_approx(self_plan.get("timing", {}).get("recovery", -1.0), 52.5),
		"self haste affects recovery, preserving two subsequent actions")
	var expired := _field("orik")
	expired.units.orik.statuses = {"haste": 1}
	var last_fast := Combat.commit(expired, _plan(expired, "defend", "orik").get("resolved", {}))
	_check(not Status.has(last_fast.units.orik, "haste") and is_equal_approx(last_fast.units.orik.nextAt, 850.0 / 14.0),
		"expiry consumes last buffed action, not the next one")
	expired.units.orik.statuses = {"slow": 1}
	var last_slow := Combat.commit(expired, _plan(expired, "defend", "orik").get("resolved", {}))
	_check(not Status.has(last_slow.units.orik, "slow") and is_equal_approx(last_slow.units.orik.nextAt, 850.0 / 6.0),
		"slow expires on an ordinary action")
	var preparing := state.duplicate(true)
	preparing.charges = {"orik": {"origin": preparing.units.orik.cell, "preparedAction": "frost_line",
		"aim": Vector2i(3, 2), "aimMode": "cell", "cells": [Vector2i(3, 2)], "name": "Ледяная полоса"}}
	var prepared := Combat.commit(preparing, _plan(preparing, "mira_quicken", "orik").get("resolved", {}))
	_check(prepared.units.orik.nextAt == 90.0 and prepared.get("charges", {}).has("orik"), "announced release stays fixed")
	print("CONTROL_SPEED ", JSON.stringify({"waiting": fast.units.orik.nextAt, "self": self_cast.units.mira.nextAt,
		"renewed": refreshed.units.orik.nextAt, "reversed": reversed.units.orik.nextAt, "cleansed": cleansed.units.orik.nextAt,
		"lastFast": last_fast.units.orik.nextAt, "lastSlow": last_slow.units.orik.nextAt, "prepared": prepared.units.orik.nextAt}))


func _hostile() -> void:
	var samples := {"hit": 0, "miss": 0, "immune": 0}
	for seed in range(1, 31):
		var state := _field("sena")
		state.rngSeed = seed * 2371 + 13
		state.units.wisp.speed = 10
		state.units.wisp.nextAt = 90.0
		state.units.wisp.statuses = {"haste": 2}
		if seed <= 4:
			state.units.wisp.statusResistances["slow"] = -1
		else:
			state.units.sena.acc = 68
			state.units.wisp.eva = 21
		var plan := _plan(state, "sena_lag", "wisp")
		var applied := Combat.commit(state, plan.get("resolved", {}))
		var slowed := Status.has(applied.units.wisp, "slow")
		var candidate: Dictionary = plan.get("conditionalInitiative", {}).get("wisp", {})
		_check(plan.get("waitingInitiative", {}).is_empty() and is_equal_approx(float(candidate.get("at", -1.0)), Timing.waiting_at(0.0, 90.0, 14.0, 6.0)),
			"public conditional ignores hidden roll and undiscovered immunity")
		if slowed:
			samples.hit += 1
			_check(not Status.has(applied.units.wisp, "haste") and is_equal_approx(applied.units.wisp.nextAt, candidate.at), "slow replaces haste on hit")
		else:
			var category := "immune" if bool(plan.get("resolved", {}).get("hit", false)) else "miss"
			samples[category] += 1
			_check(Status.has(applied.units.wisp, "haste") and applied.units.wisp.nextAt == 90.0, "failed hostile contact leaves waiting time")
	_check(samples.hit > 0 and samples.miss > 0 and samples.immune > 0, "same conditional forecast on hit, miss and hidden immunity")
	var dispelled := false
	for seed in range(1, 25):
		var state := _field("sena")
		state.rngSeed = seed * 2371 + 13
		state.units.wisp.speed = 10
		state.units.wisp.nextAt = 90.0
		state.units.wisp.statuses = {"haste": 2}
		var plan := _plan(state, "sena_dispel", "wisp")
		var after := Combat.commit(state, plan.get("resolved", {}))
		if not Status.has(after.units.wisp, "haste"):
			dispelled = is_equal_approx(after.units.wisp.nextAt, 126.0)
			break
	_check(dispelled, "arcane dispel removes haste and reprices the remaining wait")
	samples["dispelled"] = dispelled
	print("CONTROL_HOSTILE ", JSON.stringify(samples))


func _enemy_control() -> void:
	var items := EmberInteractionContent.item_definitions()
	var party := Party.battle_snapshot(Party.new_game(items), items)
	var state: Dictionary = Encounters.definition("lake_tactics").initial_state(party, 13, Party.HERO_IDS)
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	state.grid.focus = {}
	var enemy: Dictionary = state.units.lake_storm_wisp
	for unit: Dictionary in state.units.values():
		unit.nextAt = 120.0
		if unit.team != enemy.team:
			unit.statuses = {"silence": 2}
	enemy.nextAt = 0.0
	enemy.cell = Vector2i(5, 2)
	enemy.statuses = {"rooted": 1, "silence": 1}
	enemy.carriedItems = {}
	state.units.mira.cell = Vector2i(3, 2)
	state.units.lake_marksman.cell = Vector2i(6, 3)
	var command := Grid.enemy_command(state)
	_check(command.get("actionId") == "sena_lag" and command.get("movementPath", []).size() <= 1,
		"published enemy AI can slow an ally of the player while immobilized and silenced")
	print("CONTROL_AI ", JSON.stringify({"actor": command.get("actorId"), "action": command.get("actionId"),
		"target": command.get("targetId"), "statuses": command.get("setStatuses", {})}))


func _movement() -> void:
	var base := _field("protagonist")
	base.units.protagonist.moveRange = 3
	var plain := Grid.movement_field(base, "protagonist")
	var plain_budget := Status.movement_budget(base.units.protagonist)
	base.units.protagonist.statuses = {"mobility": 2}
	var free := Grid.movement_field(base, "protagonist")
	var free_budget := Status.movement_budget(base.units.protagonist)
	base.units.protagonist.statuses = {"hobbled": 2}
	var tight := Grid.movement_field(base, "protagonist")
	_check(free.costs.size() > plain.costs.size() and plain.costs.size() > tight.costs.size(), "MOVE expands and contracts the field")
	_check(plain.costs.get(Vector2i(1, 3), -1) == 3, "diagonal costs three whole points")
	_check(plain_budget == 6 and free_budget == 10 and Status.movement_budget(base.units.protagonist) == 2,
		"movement modifiers use the same point scale")
	base.units.protagonist.statuses = {"rooted": 1}
	var walk := Grid.action_plan(base, "__move", Vector2i(3, 3))
	var move_attack := _plan(base, "strike", "warden")
	var stationary := _plan(base, "strike", "wisp")
	_check(not walk.ok and not move_attack.ok and stationary.ok and stationary.movementCost == 0.0,
		"immobilized actor can strike only from present cell")
	var landing := Vector2i(1, 2)
	var modes := {}
	for mode in ["jump", "dash", "teleport"]:
		var leap := Combat.action_definition("forge_leap")
		leap.effects[0].movementKind = mode
		leap.requiresBodyControl = false
		base.authoringActions = {"forge_leap": leap}
		var move := Grid.action_plan(base, "forge_leap", landing)
		modes[mode] = move.ok
		_check(move.ok == (mode == "teleport"), "root filters movement type " + mode)
		if mode == "teleport":
			_check(Combat.commit(base, move.get("resolved", {})).units.protagonist.cell == landing,
				"teleport uses a legal destination even while immobilized")
	base.erase("authoringActions")
	var conditions := {}
	for status in ["paralysis_body", "paralysis_lock"]:
		base.units.protagonist.statuses = {status: 1}
		conditions[status] = {"walk": Grid.action_plan(base, "__move", Vector2i(3, 3)).ok,
			"strike": _plan(base, "strike", "wisp").ok, "magic": _plan(base, "kindle", "wisp").ok}
		_check(not conditions[status].strike and conditions[status].magic
			and conditions[status].walk == (status == "paralysis_body"), "deterministic paralysis variant " + status)
	var push := _field("mira")
	push.units.wisp.statuses = {"rooted": 1}
	push.units.wisp.pushResistance = 0
	var position: Vector2i = push.units.wisp.cell
	for seed in range(1, 25):
		push.rngSeed = seed
		var command := _plan(push, "gust", "wisp")
		if bool(command.get("resolved", {}).get("hit", false)):
			position = Combat.commit(push, command.resolved).units.wisp.cell
			break
	_check(position != push.units.wisp.cell, "forced movement ignores voluntary root")
	print("CONTROL_MOVE ", JSON.stringify({"cells": [plain.costs.size(), free.costs.size(), tight.costs.size()],
		"forcedDestination": str(position), "modes": modes, "paralysis": conditions, "diagonal": plain.costs.get(Vector2i(1, 3))}))


func _healing() -> void:
	for id in ["defend", "mira_light_heal", "mira_mend"]:
		var state := _field("mira")
		state.units.protagonist.hp = 4
		state.units.protagonist.statuses = {"poison": 1}
		var command := _plan(state, id, "mira" if id == "defend" else "protagonist")
		var healed := Combat.commit(state, command.get("resolved", {}))
		var timing := float(healed.units.mira.nextAt)
		for unit: Dictionary in healed.units.values():
			unit.nextAt = 120 if unit.id != "protagonist" else 60
		var acted := Combat.commit(healed, _plan(healed, "defend", "protagonist").get("resolved", {}))
		_check(acted.units.protagonist.hp == {"defend": 0, "mira_light_heal": 4, "mira_mend": 11}[id],
			"real healing before a lethal tick " + id)
		print("CONTROL_HEAL ", JSON.stringify({"action": id, "hp": acted.units.protagonist.hp,
			"mp": state.units.mira.mp - acted.units.mira.mp, "recovery": timing}))


func _limits() -> void:
	var rows: Array[Dictionary] = []
	for speed: int in [6, 8, 10, 12, 16, 20, 30]:
		var fixed := speed + 4
		rows.append({"base": speed, "fixed": fixed, "percent": speed * 1.4,
			"recoveryFixed": Timing.action({}, {"speed": fixed}).recovery,
			"recoveryPercent": Timing.action({}, {"speed": speed, "timeModifiers": [{"parameter": "speed", "percent": 40}]}).recovery,
			"slowFixed": Timing.action({}, {"speed": speed - 4}).recovery,
			"slowPercent": Timing.action({}, {"speed": speed, "timeModifiers": [{"parameter": "speed", "percent": -40}]}).recovery})
	var maximum := Timing.action({"delay": 72}, {"speed": 99,
		"timeModifiers": [{"parameter": "speed", "flat": 40}, {"parameter": "speed", "percent": 100},
			{"parameter": "recovery", "percent": -100}]})
	var compares := {"technical": Timing.interval(1.0, 278.0), "hard": 25.0, "soft": maximum.recovery}
	_check(maximum.recovery > 24.0 and maximum.recovery < 25.0 and Timing.action({"delay": 170}, {"speed": 1}).recovery < 320.0,
		"extreme stacking cannot leave either side waiting thousands of phases")
	print("CONTROL_LIMITS ", JSON.stringify({"speed": rows, "extreme": compares}))


func _series() -> void:
	var items := EmberInteractionContent.item_definitions()
	for style in ["mixed", "control"]:
		for seed in [13, 61, 127, 211, 409]:
			var party := Party.new_game(items)
			for room in ["lake_beetle_pass", "lake_beaver_dam", "lake_tactics"]:
				var encounter := Encounters.definition(room)
				var state: Dictionary = encounter.initial_state(Party.battle_snapshot(party, items), seed, Party.HERO_IDS)
				var end := {}
				var stats := Runner.simulate(state, style, end)
				print("CONTROL_RUN ", JSON.stringify({"style": style, "seed": seed, "room": room, "stats": stats}))
				if stats.outcome != "victory":
					break
				party = Party.apply_combat_result(party, end, items, encounter.victory_xp, true)


func _field(active: String) -> Dictionary:
	var state := Grid.initial_state(null, 13)
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	state.grid.focus = {}
	var positions := {"protagonist": Vector2i(2, 2), "mira": Vector2i(2, 1),
		"orik": Vector2i(1, 1), "sena": Vector2i(3, 1), "wisp": Vector2i(3, 2),
		"warden": Vector2i(5, 2), "raider": Vector2i(5, 3)}
	for unit: Dictionary in state.units.values():
		unit.nextAt = 0.0 if unit.id == active else 120.0
		unit.cell = positions.get(unit.id, unit.cell)
	return state


func _plan(state: Dictionary, action: String, target: String) -> Dictionary:
	return Grid.action_plan(state, action, state.units[target].cell, Combat.INVALID_CELL, Combat.INVALID_CELL,
		"throw", {}, target)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
