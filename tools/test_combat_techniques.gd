extends "res://tools/test_combat_defense.gd"

const Abilities := preload("res://scripts/ember_ability_rules.gd")
const Timing := preload("res://scripts/prototypes/ember_combat_time.gd")
const Source := "ability:second_wave"


func _run() -> void:
	_inverse()
	_overflow()
	_anchor_and_wave()
	_readiness()
	_ai()
	_series()
	for message in failures:
		printerr("TECHNIQUES FAIL ", message)
	if failures.is_empty():
		print("TECHNIQUES PASS effective cards, targeting, damage, healing, movement, events, AI and saves")
	quit(0 if failures.is_empty() else 1)


func _passives(unit: Dictionary, ids: Array) -> void:
	var passive := Abilities.passive_projection({"enabled": true, "ready_passive": ids})
	unit["techniqueSources"] = passive.techniqueSources
	unit["abilityConditions"] = passive.conditions
	unit["timeModifiers"] = passive.timeModifiers
	unit["abilityReactions"] = passive.reactions
	var slots: Dictionary = unit.get("reactionState", {})
	for key in passive.reactions:
		slots[key] = {"remaining": int(passive.reactions[key].capacity), "sourceId": str(passive.reactions[key].abilityId)}
	unit["reactionState"] = slots


func _inverse() -> void:
	var state := _field("mira")
	var id := "mira_light_heal"
	var base := Combat.action_definition(id)
	_passives(state.units.mira, ["inverse_flow"])
	state.units.mira.mag = 10
	state.units.warden.res = 8
	state.units.warden.def = 90
	state.units.warden.resistances.physical = 25
	state.units.protagonist.actions.append(id)
	var effective := Combat.command_definition(state, id)
	var other := Combat.command_definition(state, id, "protagonist")
	_check(effective.get("target") == "enemy" and effective.get("power") == 5 and effective.get("attackChannel") == "magical"
		and effective.get("scaling") == "magic" and other == base and Combat.action_definition(id) == base,
		"same action ID has independent actor-specific definitions")
	_check(effective.mpCost == base.mpCost and effective.range == base.range and effective.delay == base.delay
		and Timing.action(effective, state.units.mira) == Timing.action(base, state.units.mira),
		"change preserves MP, geometry and timing")
	_check(Combat.eligible_target_ids(state, id).has("warden") and not Combat.eligible_target_ids(state, id).has("orik")
		and not _preview(state, id, "orik").get("ok", false), "hostile target only")
	var result := _hit(state, id, "warden")
	var expected := 6
	var after := Combat.commit(state, result)
	_check(result.get("damage", {}).get("warden") == expected and result.get("restoreHp", {}).is_empty()
		and result.get("setStatuses", {}).is_empty() and after.units.warden.hp == state.units.warden.hp - expected
		and after.units.mira.mp == state.units.mira.mp - base.mpCost, "5 + MAG/2 − RES mitigation then neutral resistance, once")
	_check(Combat.ReactionRules.absorbs_action({"damageFilter": "magical"}, effective)
		and not Combat.ReactionRules.absorbs_action({"damageFilter": "physical"}, effective),
		"neutral magic matches a magical shield, not a physical shield")
	var planned := Grid.action_plan(state, id, state.units.warden.cell)
	_check(planned.get("willExecute", false) and planned.get("resolved", {}).get("damage", {}).get("warden") == expected
		and planned.get("elementalIntent", {}).is_empty(), "ActionPlan uses the same resolution without an elemental forecast")
	state.units.warden.hp = 1
	_check(_preview(state, id, "warden").get("damage", {}).get("warden") == expected,
		"target missing HP does not change hostile effect")
	var area := base.duplicate(true)
	area.merge({"areaShape": "radius", "areaTeams": "allies", "areaSize": 2}, true)
	state.authoringActions = {id: area}
	_check(Combat.command_definition(state, id).get("areaTeams") == "enemies"
		and Combat.command_definition(state, id).get("areaSize") == 2, "area retains geometry with hostile coverage")
	state.erase("authoringActions")
	state.units.mira.techniqueSources.append_array([
		{"sourceName": "Лечение", "parameter": "direct_heal", "basis": "original", "category": "direct_heal", "flat": 2},
		{"sourceName": "Урон", "parameter": "power", "basis": "effective", "category": "direct_damage", "flat": 1},
		{"sourceName": "Лишняя поправка", "parameter": "direct_heal", "basis": "effective", "category": "direct_heal", "flat": 20},
	])
	var stacked := Combat.command_definition(state, id)
	_check(stacked.get("power") == 8 and stacked.get("techniqueSources") == ["Обратный поток", "Лечение", "Урон"]
		and Combat.TechniqueRules.effective(stacked, state.units.mira) == stacked, "original and transformed qualifiers, no repeated projection")
	for unaffected in ["mira_regen", "mira_cleanse", "mira_quicken"]:
		_check(Combat.command_definition(state, unaffected) == Combat.action_definition(unaffected), "unaffected card " + unaffected)


func _overflow() -> void:
	var state := _field("mira")
	_passives(state.units.mira, ["overflow_ward"])
	var original_hp: int = state.units.orik.maxHp
	state.units.orik.hp = original_hp - 3
	var small := _preview(state, "mira_light_heal", "orik")
	var after := Combat.commit(state, small)
	_check(after.units.orik.hp == original_hp and _remaining(after, "orik", "ward_overheal") == 1
		and after.units.orik.statuses.ward_overheal == 2, "heal 3 of 5 and give floor(2/2) shield for two own actions")
	_turn(after, "mira")
	var plan := Grid.action_plan(after, "mira_mend", after.units.orik.cell)
	_check(plan.get("willExecute", false) and "барьер 5 HP" in " ".join(plan.get("defenseIntent", [])),
		"full-health target is eligible when there is a public shield benefit")
	var capped := Combat.commit(after, plan.get("resolved", {}))
	_check(_remaining(capped, "orik", "ward_overheal") == 5 and capped.units.orik.hp == original_hp,
		"capped shield applies without exceeding maximum HP")
	_turn(capped, "mira")
	_check(not _preview(capped, "mira_mend", "orik").get("ok", false), "full HP and unchanged shield cannot target")
	capped.units.orik.hp = original_hp - 3
	var refreshed := _act(capped, "mira_light_heal", "orik")
	_check(_remaining(refreshed, "orik", "ward_overheal") == 5, "smaller overflow preserves the greater reserve")
	var missing := _field("mira")
	_passives(missing.units.mira, ["overflow_ward"])
	missing.units.orik.hp = 1
	var healed := _act(missing, "mira_mend", "orik")
	_check(healed.units.orik.hp == 13 and not Status.has(healed.units.orik, "ward_overheal"),
		"whole heal used without overflow grants no barrier")
	_turn(refreshed, "sena")
	refreshed.units.orik.team = "enemy"
	_passives(refreshed.units.orik, ["second_wave"])
	var dispelled := Combat.commit(refreshed, _hit(refreshed, "sena_dispel", "orik"))
	_check(not Status.has(dispelled.units.orik, "ward_overheal") and not Status.has(dispelled.units.orik, "haste")
		and _remaining(dispelled, "orik", Source) == 1, "dispel removes overflow without triggering a break")


func _anchor_and_wave() -> void:
	var state := _field("warden")
	state.units.warden.actions.append("beetle_shove")
	_passives(state.units.orik, ["unbreakable", "second_wave"])
	_add(state, "orik", "ward_barrier")
	state.units.warden.str = 5
	var hit := _hit(state, "beetle_shove", "orik")
	var intact := Combat.commit(state, hit)
	_check(_remaining(intact, "orik", "ward_barrier") in range(1, 8)
		and intact.units.orik.cell == state.units.orik.cell and _remaining(intact, "orik", Source) == 1,
		"remaining own shield blocks same impact push without spending wave")
	state.units.orik.reactionState.ward_barrier.remaining = 1
	var broke := _preview(state, "beetle_shove", "orik")
	var pushed := Combat.commit(state, broke)
	_check(not Status.has(pushed.units.orik, "ward_barrier") and pushed.units.orik.cell != state.units.orik.cell,
		"same impact breaks shield before push")
	_check(Status.has(pushed.units.orik, "haste") and pushed.units.orik.nextAt < state.units.orik.nextAt
		and _remaining(pushed, "orik", Source) == 0 and broke.get("combatEvents", []).size() == 1,
		"real barrier break schedules one acceleration and reprices waiting")
	_turn(pushed, "warden")
	pushed.units.orik.cell = state.units.orik.cell
	_add(pushed, "orik", "ward_barrier")
	pushed.units.orik.reactionState.ward_barrier.remaining = 1
	pushed.units.orik.statuses.erase("haste")
	var second := Combat.commit(pushed, _preview(pushed, "beetle_shove", "orik"))
	_check(not Status.has(second.units.orik, "haste") and _remaining(second, "orik", Source) == 0,
		"second break cannot grant another wave")
	state.units.orik.reactionState.ward_barrier.remaining = 8
	state.units.orik.reactionState.ward_barrier.sourceId = "mira"
	var borrowed := Combat.commit(state, _preview(state, "beetle_shove", "orik"))
	_check(_remaining(borrowed, "orik", "ward_barrier") > 0 and borrowed.units.orik.cell != state.units.orik.cell,
		"someone else's barrier absorbs but cannot anchor the target")
	var expiry := _field("orik")
	_passives(expiry.units.orik, ["second_wave"])
	_add(expiry, "orik", "ward_barrier")
	expiry.units.orik.statuses.ward_barrier = 1
	var expired := _act(expiry, "defend", "orik")
	_check(not Status.has(expired.units.orik, "ward_barrier") and _remaining(expired, "orik", Source) == 1,
		"natural expiry is not a destruction event")
	expiry.units.orik.reactionState.ward_barrier.remaining = 1
	var renewed := _act(expiry, "orik_barrier", "orik")
	_check(_remaining(renewed, "orik", "ward_barrier") == 8 and _remaining(renewed, "orik", Source) == 1
		and not Status.has(renewed.units.orik, "haste"), "replacement is not a destruction event")
	state.units.orik.reactionState.ward_barrier = {"remaining": 1, "sourceId": "orik"}
	_add(state, "orik", "ward_overheal")
	state.units.orik.reactionState.ward_overheal.remaining = 1
	var both := _preview(state, "beetle_shove", "orik")
	var fired: Array = both.get("reactionEvents", []).filter(func(row: Dictionary) -> bool:
		return row.get("abilityId") == "second_wave")
	_check(both.get("combatEvents", []).size() == 2 and fired.size() == 1,
		"two barriers broken by one contact produce one spent wave")


func _readiness() -> void:
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	EmberMapTransition.enable_test_mode(progress)
	progress.set_active_hero_ids(Party.HERO_IDS, false)
	progress.set_training_trial(true, true)
	var before := progress.party_member_view("mira")
	_check(progress.set_ability_prepared("mira", "passive", "inverse_flow", true).ok
		and "Несовместимо" in progress.ability_prepare_reason("mira", "passive", "overflow_ward"),
		"mutual incompatibility gets a reason before budget failure")
	_check(progress.set_ability_prepared("mira", "passive", "inverse_flow", false).ok
		and progress.set_ability_prepared("mira", "passive", "overflow_ward", true).ok
		and progress.set_ability_prepared("mira", "passive", "overflow_ward", false).ok
		and progress.set_ability_prepared("mira", "passive", "inverse_flow", true).ok,
		"remove and prepare again through the owner")
	var after := progress.party_member_view("mira")
	var saved := progress.capture_save()
	_check(after.hp == before.hp and after.mp == before.mp and saved.party.mira.abilities.ready_passive == ["inverse_flow"]
		and "overflow_ward" in saved.party.mira.abilities.known_passive and not saved.party.mira.has("techniqueSources"),
		"only knowledge and readiness persist, no HP/MP or derived-state copy")


func _ai() -> void:
	var state := _field("warden")
	state.units.warden.actions = ["mira_mend"]
	_passives(state.units.warden, ["inverse_flow"])
	var action := Grid.enemy_command(state)
	_check(action.get("actionId") == "mira_mend" and state.units.get(action.get("targetId"), {}).get("team") == "hero",
		"authorable enemy uses inverted technique to attack")
	_passives(state.units.warden, ["overflow_ward"])
	var ally: Dictionary = state.units.wisp
	ally.cell = Vector2i(2, 3)
	var offer := Grid.action_plan(state, "mira_mend", ally.cell)
	var casting := Grid.enemy_command(state)
	_check(offer.get("willExecute", false) and casting.get("actionId") == "mira_mend"
		and state.units.get(casting.get("targetId"), {}).get("team") == "enemy",
		"enemy can deliver an overflow shield to its side")


func _series() -> void:
	var items := EmberInteractionContent.item_definitions()
	var encounter := Encounters.definition("lake_tactics")
	for seed in [13, 61, 127]:
		for row in [["base", [], []], ["quick", ["quick_help"], []], ["overflow", ["overflow_ward"], []],
				["inverse", ["inverse_flow"], []], ["anchor", [], ["unbreakable"]],
				["reactive", [], ["response_stance", "second_wave"]],
				["combined", ["overflow_ward", "quick_help"], ["unbreakable", "second_wave"]]]:
			var party := Party.new_game(items)
			for hero in ["mira", "orik"]:
				var loadout := Abilities.enabled_loadout({}, hero, Party.ability_roster(hero), true)
				var passives: Array = row[1] if hero == "mira" else row[2]
				loadout.known_passive.append_array(passives)
				loadout.ready_passive.assign(passives)
				party[hero]["abilities"] = loadout
			party.mira.hp = 10
			var start := encounter.initial_state(Party.battle_snapshot(party, items), seed, Party.HERO_IDS)
			var results := Runner.simulate(start, "defense")
			print("TECHNIQUES_SERIES ", JSON.stringify({"build": row[0], "seed": seed, "metrics": results}))
