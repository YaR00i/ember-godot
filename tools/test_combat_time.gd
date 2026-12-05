extends SceneTree
## Fixed mechanical cases and matched series. No strategy reads hidden rolls.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Timing := preload("res://scripts/prototypes/ember_combat_time.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Encounters := preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const Runner := preload("res://tools/test_combat_economy.gd")
const ItemStore := preload("res://addons/ember_import/ember_item_store.gd")
const Session := preload("res://addons/ember_import/ember_game_systems_session.gd")
const DraftForm := preload("res://addons/ember_import/ember_game_systems_draft_editor.gd")
const FocusStatus := preload("res://content/combat/statuses/cast_focus.tres")
const Healer := preload("res://tools/fixtures/combat_time/healer_charm.tres")
const Defender := preload("res://tools/fixtures/combat_time/defender_charm.tres")
const LightHeal := preload("res://tools/fixtures/combat_time/light_heal.tres")
const LightBolt := preload("res://tools/fixtures/combat_time/light_bolt.tres")
const SEEDS := [13, 61, 127, 211, 409]
const SUPPORT_TRIALS := {
	"baseline": Vector2i(120, 120), "both_100": Vector2i(100, 100),
	"both_moderate": Vector2i(105, 110), "mend_only": Vector2i(105, 120),
	"regen_only": Vector2i(120, 105), "light-heal": Vector2i(105, 110),
}

var _failures: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_action_costs()
	_speed_in_queue()
	_pair()
	_periodic()
	_authoring()
	_healing_choices()
	if "--series" in OS.get_cmdline_user_args():
		_series()
	for failure in _failures:
		printerr("COMBAT_TIME FAIL ", failure)
	if _failures.is_empty():
		print("COMBAT_TIME PASS formula, filtering, queue/commit, preparation, pairs, periodic HP and resource projection")
	quit(0 if _failures.is_empty() else 1)


func _action_costs() -> void:
	var items := {Healer.item_id: Healer.to_definition(), Defender.item_id: Defender.to_definition()}
	for item: Dictionary in items.values():
		_check(ItemStore.validation_errors(item).is_empty(), "test equipment validates")
	_check(LightHeal.validation_errors().is_empty(), "light heal card validates")
	_check(LightBolt.validation_errors().is_empty(), "light spell card validates")
	var mira := _equipped("mira", Healer.item_id, items)
	mira.statuses = {"haste": 2, "cast_focus": 2}
	var orik := _equipped("orik", Defender.item_id, items)
	var neutral: Dictionary = Combat.initial_state().units.mira
	var prepared := Combat.action_definition("frost_line")
	var spells := {}
	for id in ["strike", "forge_leap", "mira_water_shot", "mira_mend", "mira_regen", "mira_cleanse", "orik_fortify", "overload"]:
		var definition := Combat.action_definition(id)
		spells[id] = {"normal": Timing.action(definition, neutral).recovery,
			"fast": Timing.action(definition, mira).recovery, "slow": Timing.action(definition, orik).recovery}
	var focus := Timing.action(prepared, mira)
	var physical := Combat.action_definition("forge_leap")
	physical.windup = 100
	var no_magic := Timing.action(physical, mira)
	_check(is_equal_approx(focus.preparation / no_magic.preparation, 0.75) and focus.sources.size() == 3,
		"cast focus affects only preparation of a command requiring casting")
	_check(is_equal_approx(spells.mira_mend.fast / spells.mira_mend.normal * 18.0 / 12.0, 0.8)
		and is_equal_approx(spells.mira_regen.fast / spells.mira_regen.normal * 18.0 / 12.0, 0.8)
		and is_equal_approx(spells.forge_leap.fast / spells.forge_leap.normal * 18.0 / 12.0, 1.0)
		and is_equal_approx(spells.strike.fast / spells.strike.normal * 18.0 / 12.0, 1.0),
		"healer gear affects direct and periodic healing, not strike or leap")
	_check(spells.mira_cleanse.normal < spells.mira_mend.normal and spells.overload.normal > spells.mira_mend.normal,
		"support, cleansing and heavy magic have distinct timing")
	_check(int(mira.moveRange) == int(neutral.moveRange) and int(mira.eva) == int(neutral.eva), "battle SPEED does not change EVA or MOVE")
	var extreme := mira.duplicate(true)
	extreme.timeModifiers.append({"parameter": "recovery", "percent": -9999})
	_check(Timing.action(prepared, extreme).recovery >= Timing.MIN_INTERVAL, "no zero time under large reductions")
	var layered := mira.duplicate(true)
	layered.timeModifiers.append({"parameter": "recovery", "filter": "healing", "flat": -20, "percent": -30})
	var mend := Combat.action_definition("mira_mend")
	var layered_expected := (float(mend.delay) - 20.0) * 0.5 * 10.0 / 18.0
	_check(is_equal_approx(Timing.action(mend, layered).recovery, layered_expected),
		"fixed deltas precede summed percentage points")
	print("TIME_DEFS ", JSON.stringify({"actions": spells, "lightHeal": Timing.action(LightHeal.to_definition(), neutral).recovery,
		"speed": [Timing.speed(neutral), Timing.speed(mira), Timing.speed(orik)], "cast": focus, "physical": no_magic}))
	var sena: Dictionary = Combat.initial_state().units.sena
	var lightning := [LightBolt.to_definition(), Combat.action_definition("overload")]
	var outcomes: Array[Dictionary] = []
	for spell: Dictionary in lightning:
		var before := Combat.initial_state()
		_turn(before, "sena")
		before.units.warden.zone = sena.zone
		before.authoringActions = {spell.id: spell}
		if spell.id not in before.units.sena.actions:
			before.units.sena.actions.append(spell.id)
		var after := Combat.commit(before, Combat.preview(before, spell.id, "warden"))
		_check(after.turn == before.turn + 1 and is_equal_approx(float(after.units.sena.nextAt), Timing.action(spell, sena).recovery),
			"light and heavy spells schedule from the same resolver")
		outcomes.append({"id": spell.id, "mp": spell.mpCost, "power": spell.power, "range": spell.range,
			"recovery": after.units.sena.nextAt})
	print("TIME_SPELLS ", JSON.stringify(outcomes))


func _equipped(id: String, item_id: String, items: Dictionary) -> Dictionary:
	var base := Combat.initial_state().units[id] as Dictionary
	var member := {"hp": base.hp, "mp": base.mp, "level": 1, "equipment": {"accessory1": item_id}}
	var stats := Party.derived_stats(id, member, items)
	var projected := Party.project_combat_member(base, member, stats)
	_check(Party.project_combat_member(projected, member, stats).timeModifiers == projected.timeModifiers,
		"repeated projection replaces equipment modifiers")
	return projected


func _speed_in_queue() -> void:
	var state := Grid.initial_state(null, 13)
	_turn(state, "mira")
	state.units.mira.cell = Vector2i(1, 1)
	state.units.orik.cell = Vector2i(1, 2)
	state.units.orik.speed = 10
	state.units.orik.nextAt = 90.0
	for variant in ["haste", "slow"]:
		var trial := state.duplicate(true)
		_give_status_action(trial, "mira", variant, "ally")
		var plan := Grid.action_plan(trial, "time_" + variant, trial.units.orik.cell, Combat.INVALID_CELL,
			Combat.INVALID_CELL, "throw", {}, "orik")
		var after := Combat.commit(trial, plan.get("resolved", {}))
		var changed: Dictionary = plan.get("waitingInitiative", {}).get("orik", {})
		var expected := 90.0 * 10.0 / (14.0 if variant == "haste" else 6.0)
		_check(not changed.is_empty() and is_equal_approx(float(changed.get("at", -1.0)), expected)
			and is_equal_approx(float(after.units.orik.nextAt), expected), "waiting timeline and commit " + variant)
		var forecast := Combat.timeline(trial, 16, "time_" + variant, plan.get("waitingInitiative", {}))
		_check(is_equal_approx(_at(forecast, "orik"), expected), "queue uses rescaled " + variant)
		var again := Combat.commit(after, plan.get("resolved", {}))
		_check(after == again and trial.units.orik.nextAt == 90.0, "unchanged inputs and no duplicate rescale")
		print("TIME_WAIT ", JSON.stringify({"status": variant, "A": 90.0, "B": after.units.orik.nextAt, "predicted": _at(forecast, "orik")}))

	var preparing := state.duplicate(true)
	_give_status_action(preparing, "mira", "haste", "ally")
	var action := Combat.action_definition("frost_line")
	preparing.units.orik.actions.append("frost_line")
	preparing.charges = {"orik": {"origin": preparing.units.orik.cell, "preparedAction": "frost_line",
		"aim": Vector2i(4, 2), "aimMode": "cell", "cells": [Vector2i(4, 2)], "name": action.name}}
	var after_cast := Combat.commit(preparing, Combat.preview(preparing, "time_haste", "orik"))
	_check(after_cast.units.orik.nextAt == 90.0 and Status.has(after_cast.units.orik, "haste"),
		"started preparation preserves its promised slot")
	_turn(after_cast, "orik", 90.0)
	var release := Combat.prepared_action(after_cast)
	var released := Combat.commit(after_cast, release)
	_check(is_equal_approx(float(released.units.orik.nextAt), 90.0 + 1000.0 / 14.0),
		"release recovery reads effective speed at release")
	print("TIME_CAST ", JSON.stringify({"waiting": after_cast.units.orik.nextAt, "afterRelease": released.units.orik.nextAt}))

	var enemy := Combat.initial_state(61)
	_turn(enemy, "wisp")
	enemy.units.warden.nextAt = 90.0
	enemy.units.warden.speed = 10
	enemy.units.warden.zone = enemy.units.wisp.zone
	_give_status_action(enemy, "wisp", "haste", "ally")
	var command := Combat.preview(enemy, "time_haste", "warden")
	var enemy_after := Combat.commit(enemy, command)
	_check(is_equal_approx(float(enemy_after.units.warden.nextAt), 900.0 / 14.0),
		"enemy status uses same initiative contract")


func _pair() -> void:
	var state := Grid.initial_state(null, 1)
	_turn(state, "sena")
	state.units.mira.nextAt = 25.0
	state.units.mira.statuses = {"haste": 2}
	state.units.sena.statuses = {"slow": 2, "cast_focus": 2}
	state.units.wisp.cell = Vector2i(2, 1)
	state.units.wisp.statuses = {"wet": 2}
	var action := Combat.preview(state, "duo_pulse", "wisp")
	var timings := Combat.action_initiative(state, "duo_pulse")
	var committed := Combat.commit(state, action)
	var forecast := Combat.timeline(state, 16, "duo_pulse")
	_check(committed.turn == state.turn + 1 and is_equal_approx(_at(forecast, "mira"), 25.0 + float(timings.partner))
		and is_equal_approx(_at(forecast, "sena"), float(timings.recovery))
		and is_equal_approx(float(committed.units.mira.nextAt), _at(forecast, "mira"))
		and is_equal_approx(float(committed.units.sena.nextAt), _at(forecast, "sena"))
		and committed.units.mira.mp == state.units.mira.mp - 6, "paired technique agrees for both actor and partner")
	print("TIME_PAIR ", JSON.stringify(timings))


func _periodic() -> void:
	var state := Combat.initial_state()
	var unit := state.units.mira as Dictionary
	unit.hp = 10
	unit.statuses = {"poison": 2, "regeneration": 2, "burning": 2, "physical_defense_up": 2}
	var quick := unit.duplicate(true)
	var slow := unit.duplicate(true)
	quick.statuses["haste"] = 2
	slow.statuses["slow"] = 2
	var outcomes := []
	for sample: Dictionary in [quick, slow]:
		var ending := Status.turn_end(sample)
		_check(ending.hp == 8 and ending.healing == 5 and ending.damage == 7
			and int(ending.statuses.physical_defense_up) == 1, "speed preserves periodic HP and one tick of guard")
		outcomes.append({"speed": Timing.speed(sample), "next": Timing.action({}, sample).recovery,
			"hp": ending.hp, "statuses": ending.statuses})
	print("TIME_PERIODIC ", JSON.stringify(outcomes))


func _authoring() -> void:
	var history := UndoRedo.new()
	var session := Session.new()
	session.configure(history)
	session.create("status", "time_draft_probe", "Проверка темпа", FocusStatus)
	var form := DraftForm.new()
	root.add_child(form)
	form.setup(session)
	var add := form.find_child("TimingAddModifier", true, false) as Button
	if add != null:
		add.pressed.emit()
	_check(add != null and session.draft.time_modifiers.size() == 2, "status timing field writes into the draft")
	form.call("_undo_draft")
	_check(session.draft.time_modifiers.size() == 1, "status timing Undo")
	form.call("_redo_draft")
	_check(session.draft.time_modifiers.size() == 2, "status timing Redo")
	var status_path := "user://time-status-%d.tres" % OS.get_process_id()
	var item_path := "user://time-equipment-%d.tres" % OS.get_process_id()
	_check(ResourceSaver.save(session.draft, status_path) == OK and ResourceSaver.save(Healer, item_path) == OK,
		"timing resources serialize")
	var status := ResourceLoader.load(status_path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberCombatStatusResource
	var item := ResourceLoader.load(item_path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberItemResource
	_check(status != null and status.time_modifiers == session.draft.time_modifiers
		and item != null and item.to_definition().timeModifiers == Healer.to_definition().timeModifiers, "timing data survives reopen")
	form.free()
	session.discard()
	_check(FocusStatus.time_modifiers.size() == 1, "discard does not alter source status")
	history.clear_history(false)
	history.free()


func _healing_choices() -> void:
	for hp in [13, 6]:
		var before := Combat.initial_state()
		before.units.mira.hp = hp
		before.units.mira.actions.append(LightHeal.action_id)
		before.authoringActions = {LightHeal.action_id: LightHeal.to_definition()}
		before.units.wisp.nextAt = 75.0
		for id in ["mira_mend", LightHeal.action_id, "mira_regen"]:
			var command := Combat.preview(before, id, "mira")
			var timing := Combat.action_initiative(before, id)
			var after := Combat.commit(before, command)
			_check(after.turn == before.turn + 1 and after.units.mira.nextAt == timing.recovery,
				"heal consumes its own turn and enters the normal queue")
			print("TIME_HEAL ", JSON.stringify({"hp": hp, "action": id, "healedNow": after.units.mira.hp - hp,
				"mp": before.units.mira.mp - after.units.mira.mp, "recovery": timing.recovery,
				"before_enemy_75": float(after.units.mira.nextAt) < 75.0}))


func _series() -> void:
	var items := EmberInteractionContent.item_definitions()
	var party := Party.battle_snapshot(Party.new_game(items), items)
	for id in ["lake_beetle_pass", "lake_beaver_dam"]:
		for seed in SEEDS:
			var start: Dictionary = Encounters.definition(id).initial_state(party, seed, Party.HERO_IDS)
			# Shared wounded opening makes both direct heals meaningful with four heroes.
			start.units.mira.hp = 7
			start.units.orik.hp = 10
			for mode: String in SUPPORT_TRIALS:
				var trial := start.duplicate(true)
				var delays: Vector2i = SUPPORT_TRIALS[mode]
				trial["authoringActions"] = {
					"mira_mend": Combat.action_definition("mira_mend").merged({"delay": delays.x}, true),
					"mira_regen": Combat.action_definition("mira_regen").merged({"delay": delays.y}, true)}
				if mode == "light-heal":
					trial.authoringActions[LightHeal.action_id] = LightHeal.to_definition()
					trial.units.mira.actions.append(LightHeal.action_id)
				print("TIME_RUN ", JSON.stringify({"room": id, "seed": seed, "mode": mode,
					"metrics": Runner.simulate(trial, "light-heal" if mode == "light-heal" else "mixed")}))


func _turn(state: Dictionary, id: String, tick := 0.0) -> void:
	for key in state.units:
		state.units[key].nextAt = tick if key == id else tick + 80.0


func _give_status_action(state: Dictionary, actor: String, id: String, target: String) -> void:
	var command := "time_" + id
	var definition := Combat.action_definition("mira_cleanse")
	definition.merge({"id": command, "target": target, "requiresCasting": false, "mpCost": 0,
		"effects": [{"operation": "apply_status", "statusId": id, "statusDuration": 2}]}, true)
	state["authoringActions"] = {command: definition}
	state.units[actor].actions.append(command)


func _at(queue: Array[Dictionary], id: String) -> float:
	for row in queue:
		if row.unitId == id:
			return float(row.at)
	return -1.0


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
