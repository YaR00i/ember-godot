extends SceneTree
## Matched resolver trials using authored encounters selected from the same floor seed.

const Dungeon := preload("res://scenes/ember_dungeon/ember_dungeon.gd")
const Scene := preload("res://scenes/ember_dungeon/ember_dungeon.tscn")
const Party := preload("res://scripts/ember_party_state.gd")
const Abilities := preload("res://scripts/ember_ability_rules.gd")
const Economy := preload("res://tools/test_combat_economy.gd")
const SEEDS := [4, 17, 61]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	var items := EmberInteractionContent.item_definitions()
	for seed in SEEDS:
		for floor_number in [2, 3]:
			var dungeon := Scene.instantiate() as Dungeon
			var reason := dungeon.prepare_dungeon(progress, seed, {}, true, floor_number)
			if not reason.is_empty():
				printerr(reason)
				quit(1)
				return
			var slot: int = dungeon.plan.required.back()
			var encounter := dungeon._encounters[dungeon._fight_slots.find(slot)]
			var random_seed := int(dungeon._run_cards[str(slot)].battleSeed)
			for style in ["basic", "mixed", "control", "defense"]:
				var party := _build(style, items)
				var start := encounter.initial_state(Party.battle_snapshot(party, items), random_seed, Party.HERO_IDS)
				var metrics := Economy.simulate(start, style)
				print("EXPEDITION_BUILD ", JSON.stringify({"seed": seed, "floor": floor_number, "encounter": encounter.encounter_id,
					"style": style, "metrics": metrics}))
			for host in dungeon.hosts:
				host.free()
			dungeon.free()
	print("EXPEDITION BUILDS PASS matched resolver samples (individual outcomes logged)")
	quit()


func _build(style: String, items: Dictionary) -> Dictionary:
	var party := Party.new_game(items)
	for hero: String in Party.HERO_IDS:
		party[hero]["abilities"] = Abilities.enabled_loadout({}, hero, Party.ability_roster(hero), true)
	match style:
		"mixed":
			party.protagonist.equipment.weapon = "river_guard_sword"
			_prepare(party, "protagonist", "active", "steam_breach", "kai_light_step")
		"control":
			_prepare(party, "orik", "active", "orik_ice_shackle", "guard")
			_prepare(party, "sena", "active", "sena_lag", "overload")
			_prepare(party, "mira", "active", "mira_quicken", "gust")
		"defense":
			party.orik.equipment.accessory1 = "time_defender_charm"
			_prepare(party, "orik", "active", "orik_counter_stance", "guard")
			_prepare(party, "orik", "passive", "unbreakable")
			_prepare(party, "orik", "passive", "second_wave")
			_prepare(party, "mira", "passive", "overflow_ward")
	return party


func _prepare(party: Dictionary, hero: String, kind: String, id: String, replace := "") -> void:
	var loadout: Dictionary = party[hero].abilities
	var known: Array = loadout["known_" + kind]
	var prepared: Array = loadout["ready_" + kind]
	if id not in known:
		known.append(id)
	if not replace.is_empty():
		prepared.erase(replace)
	prepared.append(id)
