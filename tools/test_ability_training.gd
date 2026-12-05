extends "res://tools/test_combat_defense.gd"

const Abilities := preload("res://scripts/ember_ability_rules.gd")
const Timing := preload("res://scripts/prototypes/ember_combat_time.gd")
const Reactions := preload("res://scripts/prototypes/ember_combat_reaction_rules.gd")
const BOOK := "cold_current_manual"


func _run() -> void:
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	EmberMapTransition.enable_test_mode(progress)
	progress.set_active_hero_ids(Party.HERO_IDS, false)
	if _training(progress):
		_reactive_sources(progress)
		_build_series(progress)
	for message in failures:
		printerr("TRAINING FAIL ", message)
	if failures.is_empty():
		print("TRAINING PASS knowledge, preparation, effects, contact, Retry snapshots and build series")
	quit(0 if failures.is_empty() else 1)


func _training(progress: EmberExploreState) -> bool:
	var items := progress.menu_item_catalog()
	var previous := progress.combat_party_snapshot()
	var encounter := Encounters.definition("lake_tactics")
	var legacy := encounter.initial_state(previous, 13, Party.HERO_IDS)
	_check(not previous.mira.has("abilities") and "mira_regen" in legacy.units.mira.actions
		and "duo_pulse" in legacy.units.sena.actions, "old saved and new default rosters use the entire legacy action list")
	_check(progress.set_training_trial(true), "opt-in for the isolated run")
	var ready := progress.combat_party_snapshot()
	var fresh := encounter.initial_state(ready, 13, Party.HERO_IDS)
	_check(fresh.units.mira.actions.size() == 7 and "mira_water_shot" in fresh.units.mira.actions
		and "defend" in fresh.units.mira.actions and "mira_regen" not in fresh.units.mira.actions
		and "duo_pulse" not in fresh.units.sena.actions, "five skills with basic/defend, pair requires preparation")
	var inventory := progress.grant_item(BOOK, 1, false)
	_check(inventory.get("ok", false), "book exists in the common item catalog")
	_check(not progress.use_item_on_member("orik", BOOK, false).get("ok", false)
		and progress.inventory.get(BOOK, 0) == 1, "wrong or already knowledgeable recipient keeps the book")
	var learned := progress.use_item_on_member("mira", BOOK, false)
	_check(learned.get("learned") == "chill" and not progress.inventory.has(BOOK), "reading the book teaches its canonical action once")
	var mira := progress.party_member_view("mira")
	if mira.get("abilities", {}).is_empty():
		_check(false, "loadout present in the progress owner")
		return false
	_check("chill" in mira.abilities.known_active and "chill" not in mira.abilities.ready_active
		and not progress.set_ability_prepared("mira", "active", "chill", true).ok, "knowledge is permanent and independent of a full five slots")
	progress.grant_item(BOOK, 1, false)
	_check(not progress.use_item_on_member("mira", BOOK, false).ok and progress.inventory.get(BOOK, 0) == 1,
		"duplicate study is neither consumed nor added")
	_check(progress.set_ability_prepared("mira", "active", "gust", false).ok
		and progress.set_ability_prepared("mira", "active", "chill", true).ok, "preparation is an explicit replacement")
	_check(progress.set_ability_prepared("sena", "active", "sena_dazzle", false).ok
		and progress.set_ability_prepared("sena", "active", "duo_pulse", true).ok, "an independently prepared duo uses its ordinary rules")
	progress.combat_party_locked = true
	_check(not progress.set_ability_prepared("mira", "active", "chill", false).ok
		and not progress.learn_ability("mira", "passive", "free_step", false).ok
		and not progress.set_training_trial(false), "all mutation paths respect the combat transaction lock")
	progress.combat_party_locked = false
	var base := progress.party_member_view("mira")
	_check(progress.set_ability_prepared("mira", "passive", "quick_help", true).ok
		and progress.set_ability_prepared("mira", "passive", "water_affinity", true).ok, "passives use a distinct budget")
	_check(progress.set_training_trial(true, true) and not progress.set_ability_prepared("mira", "passive", "lightness", true).ok,
		"no over-budget preparation, even after unlocking the library")
	var projected := progress.party_member_view("mira")
	var after := encounter.initial_state(progress.combat_party_snapshot(), 13, Party.HERO_IDS)
	var heal := Combat.action_definition("mira_mend")
	_check(after.units.mira.actions.has("chill") and not after.units.mira.actions.has("gust")
		and after.units.sena.actions.has("duo_pulse"), "actual snapshot contains just the chosen techniques")
	_check(Timing.action(heal, after.units.mira).recovery < Timing.action(heal, base).recovery
		and after.units.mira.resistances.water == int(base.resistances.get("water", 0)) + 20
		and projected.hp == base.hp and projected.mp == base.mp, "timing/resistance use effective rules without restoring HP/MP")
	var copy := progress.capture_save()
	copy.party.mira.abilities.known_active.append("removed_technique")
	copy.party.mira.abilities.ready_active.append_array(["chill", "removed_technique"])
	var compatible := Party.battle_snapshot(copy.party, items)
	_check(compatible.mira.abilities.ready_active.count("chill") == 1 and not compatible.mira.abilities.ready_active.has("removed_technique")
		and compatible.mira.abilities.known_active.has("removed_technique"), "unknown knowledge is retained, no stale or duplicated command is prepared")
	_check(progress.set_training_trial(false), "trial can be disabled")
	var reverted := encounter.initial_state(progress.combat_party_snapshot(), 13, Party.HERO_IDS)
	_check(reverted.units.mira.actions == legacy.units.mira.actions and not reverted.units.mira.has("abilityLoadout")
		and progress.party_member_view("mira").abilities.known_active.has("chill"), "opt-out restores full commands, keeps knowledge")
	return progress.set_training_trial(true)


func _reactive_sources(progress: EmberExploreState) -> void:
	_check(progress.set_ability_prepared("orik", "passive", "response_stance", true).ok, "Orik prepares the response")
	var source := "ability:response_stance"
	var snapshot := progress.combat_party_snapshot()
	var state := Party.apply_to_combat_state(_field("warden"), snapshot, progress.menu_item_catalog())
	var initial_mp: int = state.units.orik.mp
	var hit := _hit(state, "enemy_strike", "orik")
	var reply: Dictionary = hit.get("counter", {})
	var after := Combat.commit(state, hit)
	_check(reply.get("reactionEvents", [{}])[0].get("abilityId") == "response_stance"
		and after.units.orik.reactionState[source].remaining == 0 and after.units.orik.mp == initial_mp - 1
		and after.units.orik.nextAt == state.units.orik.nextAt, "one paid response without taking an ordinary turn")
	_turn(after, "orik")
	var own_turn := _act(after, "defend", "orik")
	_turn(own_turn, "warden")
	_check(not _hit(own_turn, "enemy_strike", "orik").has("counter"), "passive charge never refreshes on own actions")
	for control in ["sleep_lock", "stun_lock", "paralysis_lock"]:
		var stopped := state.duplicate(true)
		stopped.units.orik.statuses[control] = 1
		_check(not _preview(stopped, "enemy_strike", "orik").has("counter")
			and stopped.units.orik.reactionState[source].remaining == 1, "physical response obeys " + control)
	var silenced := state.duplicate(true)
	silenced.units.orik.statuses.silence = 1
	_check(_preview(silenced, "enemy_strike", "orik").has("counter"), "Silence does not prevent physical riposte")
	var active := state.duplicate(true)
	_add(active, "orik", "warden_counter")
	var counter := _preview(active, "enemy_strike", "orik").get("counter", {}) as Dictionary
	_check(counter.get("reactionEvents", [{}])[0].get("statusId") == "warden_counter", "active source masks passive and cannot produce a second response")
	var retried := Party.apply_to_combat_state(_field("warden"), snapshot, progress.menu_item_catalog())
	_check(retried.units.orik.reactionState[source].remaining == 1
		and not snapshot.orik.has("reactionState"), "new encounter or Retry starts with one charge from the same saved readiness")


func _build_series(progress: EmberExploreState) -> void:
	var items := progress.menu_item_catalog()
	var normal := progress.combat_party_snapshot()
	var builds := [
		["A", ["douse", "gust", "mira_light_heal", "mira_mend", "mira_cleanse"], ["water_affinity"],
			["chill", "guard", "orik_fortify", "orik_ice_shackle", "orik_counter_stance"], []],
		["B", ["mira_light_heal", "mira_mend", "mira_regen", "mira_cleanse", "mira_quicken"], ["quick_help", "lightness"],
			["chill", "guard", "orik_fortify", "frost_line", "orik_barrier"], ["response_stance", "hardened_defender"]],
		["C", ["douse", "gust", "chill", "mira_quicken", "mira_cleanse"], ["free_step"],
			["chill", "guard", "orik_fortify", "orik_barrier", "orik_intercept"], ["hardened_defender", "steady_feet"]],
	]
	for row in builds:
		var party := normal.duplicate(true)
		party.mira.abilities.ready_active = row[1]
		party.mira.abilities.ready_passive = row[2]
		party.orik.abilities.ready_active = row[3]
		party.orik.abilities.ready_passive = row[4]
		if row[0] == "B":
			party.orik.equipment.accessory1 = "time_defender_charm"
		party.mira.hp = 10
		for room in ["lake_tactics", "lake_beaver_dam"]:
			var start := Encounters.definition(room).initial_state(Party.battle_snapshot(party, items), 61, Party.HERO_IDS)
			var metrics := Runner.simulate(start, "economy-defense")
			print("TRAINING_BUILD ", JSON.stringify({"build": row[0], "room": room, "seed": 61,
				"speed": [Timing.speed(start.units.mira), Timing.speed(start.units.orik)], "metrics": metrics}))
