extends SceneTree

const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Encounters := preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const Runner := preload("res://tools/test_combat_economy.gd")

var failures: PackedStringArray = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_authoring_values()
	_barriers()
	_cover_and_response()
	_limits_and_statuses()
	_preparation_and_sides()
	_area_contact()
	_pressure_trial()
	if "--series" in OS.get_cmdline_user_args():
		_series()
	for error in failures:
		printerr("DEFENSE FAIL ", error)
	if failures.is_empty():
		print("DEFENSE PASS barrier, target redirect, responses, budgets and compatibility")
	quit(0 if failures.is_empty() else 1)


func _authoring_values() -> void:
	var source := Status.StatusCatalog.resource("warden_counter_cycle")
	var path := "user://defense-authoring-roundtrip.tres"
	var saved := ResourceSaver.save(source.duplicate(true), path)
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) if saved == OK else null
	_check(loaded != null and loaded.validation_errors().is_empty()
		and loaded.reaction_definition() == source.reaction_definition(), "reaction fields round-trip with the usual Resource owner")
	_check(Combat.action_definition("orik_intercept").effects[0].statusOnActor,
		"standard action definition preserves the selected ally on actor status")


func _barriers() -> void:
	var state := _field("orik")
	_check(not Combat.preview(state, "orik_intercept", "orik").ok, "cover requires a different ally")
	state = _act(state, "orik_barrier", "protagonist")
	_check(_remaining(state, "protagonist", "ward_barrier") == 8, "published barrier grants 8")
	_turn(state, "warden")
	var baseline := state.duplicate(true)
	baseline.units.protagonist.reactionState.clear()
	baseline.units.protagonist.statuses.erase("ward_barrier")
	var strike := _hit(baseline, "enemy_strike", "protagonist")
	state.rngSeed = baseline.rngSeed
	var full := _preview(state, "enemy_strike", "protagonist")
	var full_after := Combat.commit(state, full)
	var amount := int(strike.get("damage", {}).get("protagonist", 0))
	_check(amount > 2 and amount <= 8 and int(full.damage.get("protagonist", -1)) == 0
		and _remaining(full_after, "protagonist", "ward_barrier") == 8 - amount, "full absorption preserves HP and spends exactly incoming damage")
	state.units.protagonist.reactionState.ward_barrier.remaining = 2
	var partial := _preview(state, "enemy_strike", "protagonist")
	var partial_after := Combat.commit(state, partial)
	_check(int(partial.damage.protagonist) == amount - 2 and not Status.has(partial_after.units.protagonist, "ward_barrier"),
		"partial absorption exhausts and removes barrier")
	_add(state, "protagonist", "ward_spell")
	_add(state, "protagonist", "ward_fire")
	_add(state, "protagonist", "guard")
	var physical := _hit(state, "enemy_strike", "protagonist")
	_check(physical.reactionEvents.size() == 1 and physical.reactionEvents[0].statusId == "ward_barrier"
		and "guard" in physical.removeStatuses.protagonist, "Guard applies before barrier; magic and fire filters reject physical")
	state.units.warden.actions.append("kindle")
	state.units.warden.str = 30
	state.units.warden.mag = 30
	var physical_fire := _hit(state, "kindle", "protagonist")
	var physical_barriers: Array = physical_fire.get("reactionEvents", [])
	_check(physical_barriers.any(func(row: Dictionary) -> bool: return row.statusId == "ward_fire")
		and not physical_barriers.any(func(row: Dictionary) -> bool: return row.statusId == "ward_spell"),
		"fire matches element without changing the physical contact channel")
	var spell := Combat.action_definition("kindle")
	spell.attackChannel = "magical"
	state.authoringActions = {"kindle": spell}
	var fire := _hit(state, "kindle", "protagonist")
	var fire_barriers: Array = fire.get("reactionEvents", [])
	_check(fire_barriers.size() >= 2 and fire_barriers[0].statusId == "ward_fire" and fire_barriers[1].statusId == "ward_spell",
		"magic and fire barriers stack in authored priority order")
	var fire_after := Combat.commit(state, fire)
	_check(Status.has(fire_after.units.protagonist, "burning") == (fire.get("setStatuses", {}).get("protagonist", {}).has("burning")),
		"barrier leaves the actual contact's status result intact")
	_turn(fire_after, "orik")
	var refilled := _act(fire_after, "orik_barrier", "protagonist")
	_check(_remaining(refilled, "protagonist", "ward_barrier") == 8, "repeat refreshes capacity without stacking its ID")
	_turn(refilled, "protagonist")
	_add(refilled, "protagonist", "poison")
	refilled.grid.cells[Grid.cell_key(refilled.units.protagonist.cell)].tags = ["burning_oil"]
	var on_fire := _act(refilled, "defend", "protagonist")
	_check(on_fire.units.protagonist.hp < refilled.units.protagonist.hp
		and _remaining(on_fire, "protagonist", "ward_barrier") == 8, "poison and surface fire ignore the barrier")
	on_fire.units.protagonist.statuses.ward_barrier = 1
	_turn(on_fire, "protagonist")
	var expired := _act(on_fire, "defend", "protagonist")
	_check(_remaining(expired, "protagonist", "ward_barrier") < 0 and not Status.has(expired.units.protagonist, "ward_barrier"),
		"barrier expiry removes its unused absorption")
	print("DEFENSE_BARRIER ", JSON.stringify({"incoming": amount, "fullHpLoss": full.damage.protagonist,
		"partialHpLoss": partial.damage.protagonist, "fire": fire.reactionEvents}))


func _cover_and_response() -> void:
	var state := _field("orik")
	state = _act(state, "orik_intercept", "protagonist")
	_turn(state, "orik")
	state = _act(state, "orik_counter_stance", "orik")
	_add(state, "warden", "warden_counter")
	_add(state, "orik", "ward_barrier")
	_add(state, "orik", "poison")
	_turn(state, "warden")
	var resolved := _hit(state, "enemy_strike", "protagonist")
	var plan := Grid.action_plan(state, "enemy_strike", state.units.protagonist.cell)
	var after := Combat.commit(state, resolved)
	_check(resolved.selectedTargetId == "protagonist" and resolved.targetId == "orik" and resolved.reactionEvents[0].kind == "cover"
		and not resolved.damage.has("protagonist"), "defender receives the contact before rolling")
	_check(resolved.hitChance == Combat.DamageRules.hit_chance(state.units.warden, state.units.orik, Combat.action_definition("enemy_strike")),
		"new recipient determines the roll threshold")
	_check(after.units.orik.cell == state.units.orik.cell and after.units.protagonist.cell == state.units.protagonist.cell,
		"cover leaves both actual positions intact")
	_check(resolved.has("counter") and not resolved.counter.has("counter") and after.turn == state.turn + 1
		and after.units.orik.nextAt == state.units.orik.nextAt and after.units.orik.statuses.poison == state.units.orik.statuses.poison,
		"counter has no recursion, extra turn, time advance or periodic tick")
	_check(after.units.orik.mp == state.units.orik.mp - 2 and _remaining(after, "orik", "warden_counter") == 1
		and not Status.has(after.units.orik, "warden_cover") and Combat.commit(after, resolved) == after, "cover and counter costs commit once")
	_check("Перехватит Орик" in " ".join(plan.defenseIntent) and not "hitRoll" in str(plan.defenseIntent), "public plan shows cover possibility without revealing RNG")
	for block in ["rooted", "frozen", "paralysis_lock", "dead", "distant"]:
		var trial := state.duplicate(true)
		match block:
			"dead": trial.units.orik.hp = 0
			"distant": trial.units.orik.cell = Vector2i(0, 0)
			_: _add(trial, "orik", block)
		_check(_preview(trial, "enemy_strike", "protagonist").targetId == "protagonist", "cover denied for " + block)
	for seed in range(1, 150):
		state.rngSeed = seed
		var miss := _preview(state, "enemy_strike", "protagonist")
		if not miss.get("hit", true):
			_check(not miss.has("counter") and miss.reactionEvents[0].kind == "cover", "cover pays at selection, misses never grant a counter")
			break
	print("DEFENSE_COMBINATION ", JSON.stringify({"events": resolved.reactionEvents, "response": resolved.counter.reactionEvents,
		"beforeMp": state.units.orik.mp, "afterMp": after.units.orik.mp, "nextAt": after.units.orik.nextAt}))


func _limits_and_statuses() -> void:
	for id in ["warden_counter", "warden_counter_cycle"]:
		var state := _field("warden")
		_add(state, "orik", id)
		state.units.orik.statuses.merge({"haste": 2, "silence": 2, "rooted": 2, "blind": 2}, true)
		var first := _hit(state, "enemy_strike", "orik")
		var once := Combat.commit(state, first)
		_check(first.has("counter") and first.counter.hitChance < 90 and once.units.orik.statuses.haste == 2,
			"physical response uses blindness and survives silence/root without timing ticks")
		_turn(once, "warden")
		var second := _hit(once, "enemy_strike", "orik")
		_check(second.has("counter") == (id == "warden_counter"), "frequency mode differs before defender acts")
		_turn(once, "orik")
		var own := _act(once, "defend", "orik")
		_check(_remaining(own, "orik", id) == 1 and own.units.orik.statuses.silence == 1,
			"own action ticks statuses and resets interval mode only")
		print("DEFENSE_WINDOW ", JSON.stringify({"mode": id, "first": first.has("counter"), "second": second.has("counter"), "afterOwn": _remaining(own, "orik", id)}))
	var state := _field("sena")
	_add(state, "warden", "ward_barrier")
	_add(state, "warden", "slow")
	var dispel := _hit(state, "sena_dispel", "warden")
	var removed := Combat.commit(state, dispel)
	_check(_remaining(removed, "warden", "ward_barrier") < 0 and Status.has(removed.units.warden, "slow"), "dispel clears barrier and leaves debuff")
	_turn(removed, "mira")
	_add(removed, "orik", "warden_counter")
	_add(removed, "orik", "slow")
	var cleansed := _act(removed, "mira_cleanse", "orik")
	_check(_remaining(cleansed, "orik", "warden_counter") == 2 and not Status.has(cleansed.units.orik, "slow"), "cleanse removes Slow and leaves response")


func _preparation_and_sides() -> void:
	var state := _field("warden")
	var cast := Combat.action_definition("enemy_strike")
	cast.windup = 30
	cast.mpCost = 3
	state.authoringActions = {"enemy_strike": cast}
	_add(state, "orik", "warden_cover", "protagonist")
	_add(state, "orik", "warden_counter")
	var announce := _preview(state, "enemy_strike", "protagonist")
	var prepared := Combat.commit(state, announce)
	var scheduled: float = prepared.units.warden.nextAt
	_check(not announce.has("reactionEvents") and prepared.charges.has("warden"), "announcement pays and charges without triggering defense")
	var release := Combat.prepared_action(prepared)
	var final := Combat.commit(prepared, release)
	_check(release.get("targetId") == "orik" and release.mpCost == 0 and prepared.units.warden.mp == final.units.warden.mp
		and final.units.warden.nextAt > scheduled, "prepared direct attack checks cover on release and pays once")
	var enemy := _field("protagonist")
	_add(enemy, "warden", "warden_counter")
	_add(enemy, "warden", "ward_barrier")
	var against := _hit(enemy, "strike", "warden")
	_check(against.counter.actorId == "warden" and against.reactionEvents[0].ownerId == "warden", "enemy uses the same barrier and response")
	var dead := _field("warden")
	dead.units.orik.hp = 1
	_add(dead, "orik", "warden_counter")
	var fatal := _hit(dead, "enemy_strike", "orik")
	_check(not fatal.has("counter") and Combat.commit(dead, fatal).units.orik.hp == 0, "dead defender cannot respond")
	var duo := _field("sena")
	_add(duo, "warden", "ward_barrier")
	_add(duo, "warden", "wet")
	_add(duo, "wisp", "warden_cover", "warden")
	var pair := _hit(duo, "duo_pulse", "warden")
	var finished := Combat.commit(duo, pair)
	_check(pair.get("targetId") == "warden" and not pair.has("selectedTargetId") and finished.units.mira.mp == duo.units.mira.mp - 6
		and not pair.get("reactionEvents", []).is_empty(), "paired chain bypasses cover but respects barrier and partner MP")
	print("DEFENSE_RELEASE ", JSON.stringify({"at": scheduled, "receiver": release.targetId, "mp": final.units.warden.mp}))


func _area_contact() -> void:
	var state := _field("warden")
	_add(state, "orik", "warden_cover", "protagonist")
	_add(state, "protagonist", "ward_barrier")
	var action := Combat.action_definition("enemy_strike")
	action.target = "cell"
	action.areaShape = "point"
	action.areaTeams = "enemies"
	state.authoringActions = {"enemy_strike": action}
	var packet := {}
	for seed in range(1, 150):
		state.rngSeed = seed
		packet = Grid.command_preview(state, "enemy_strike", "", state.units.warden.cell,
			Combat.INVALID_CELL, state.units.protagonist.cell)
		if not packet.get("reactionEvents", []).is_empty():
			break
	_check(packet.get("reactionEvents", []).size() == 1 and packet.reactionEvents[0].kind == "barrier"
		and packet.reactionEvents[0].ownerId == "protagonist" and not packet.has("counter"), "cell area bypasses cover and spends one barrier")
	var after := Combat.commit(state, packet)
	_check(_remaining(after, "orik", "warden_cover") == 1 and _remaining(after, "protagonist", "ward_barrier") < 8,
		"area applies the same barrier change once")


func _pressure_trial() -> void:
	var items := EmberInteractionContent.item_definitions()
	for mode in ["ordinary", "warden_counter", "warden_counter_cycle"]:
		var party := Party.new_game(items)
		if mode != "ordinary":
			party.orik.equipment.accessory1 = "time_defender_charm"
		var state := Party.apply_to_combat_state(_field("orik"), Party.battle_snapshot(party, items), items)
		state.units.warden.nextAt = 20.0
		for id in state.units.keys():
			if id not in ["orik", "warden"]:
				state.units.erase(id)
		if mode == "warden_counter_cycle":
			var stance := Combat.action_definition("orik_counter_stance")
			stance.effects[0].statusId = mode
			state.authoringActions = {"orik_counter_stance": stance}
		var stats := Runner.new_metrics()
		for step in range(12):
			if Combat.outcome(state) != "active":
				break
			var actor := Combat.current_unit_id(state)
			var hero := actor == "orik"
			var command := "enemy_strike"
			if hero:
				command = "orik_counter_stance" if mode != "ordinary" and not Status.has(state.units.orik, mode) else "defend"
			var packet := _preview(state, command, "orik")
			var next := Combat.commit(state, packet)
			_check(next.turn == state.turn + 1, "matched response pressure test advances")
			if next.turn == state.turn:
				break
			Runner.record(stats, state, packet, hero)
			state = next
		print("DEFENSE_PRESSURE ", JSON.stringify({"mode": mode, "mp": state.units.orik.mp, "hp": state.units.orik.hp,
			"spd": Combat.TimeRules.speed(state.units.orik), "def": state.units.orik.def, "stats": stats}))


func _series() -> void:
	var items := EmberInteractionContent.item_definitions()
	for style in ["mixed", "defense"]:
		for seed in [13, 61, 127, 211, 409]:
			var party := Party.new_game(items)
			if style == "defense":
				party.orik.equipment.accessory1 = "time_defender_charm"
			for room in ["lake_beetle_pass", "lake_beaver_dam", "lake_tactics"]:
				var encounter := Encounters.definition(room)
				var state := encounter.initial_state(Party.battle_snapshot(party, items), seed, Party.HERO_IDS)
				var end := {}
				var stats := Runner.simulate(state, style, end)
				print("DEFENSE_RUN ", JSON.stringify({"style": style, "seed": seed, "room": room, "stats": stats}))
				if stats.outcome != "victory":
					break
				party = Party.apply_combat_result(party, end, items, encounter.victory_xp, true)


func _field(active: String) -> Dictionary:
	var state := Grid.initial_state(null, 13)
	state.grid.focus = {}
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	var locations := {"orik": Vector2i(2, 1), "warden": Vector2i(2, 2), "mira": Vector2i(1, 2),
		"protagonist": Vector2i(3, 2), "sena": Vector2i(1, 1), "wisp": Vector2i(3, 3), "raider": Vector2i(5, 3)}
	for unit: Dictionary in state.units.values():
		unit.cell = locations[unit.id]
	_turn(state, active)
	state.units.warden.mp = 20
	return state


func _turn(state: Dictionary, active: String) -> void:
	for unit: Dictionary in state.units.values():
		unit.nextAt = 0.0 if unit.id == active else 90.0


func _add(state: Dictionary, id: String, status: String, protected := "") -> void:
	var unit: Dictionary = state.units[id]
	unit.statuses[status] = 2
	var rules: Dictionary = Status.definition(status).get("reaction", {})
	if not rules.is_empty():
		if not unit.has("reactionState"):
			unit.reactionState = {}
		unit.reactionState[status] = {"remaining": rules.capacity, "protectedId": protected, "sourceId": id}


func _act(state: Dictionary, action: String, target: String) -> Dictionary:
	var preview := _preview(state, action, target)
	var after := Combat.commit(state, preview)
	_check(after.turn == state.turn + 1, "normal commit " + action + " " + str(preview.get("error", "")))
	return after


func _hit(state: Dictionary, action: String, target: String) -> Dictionary:
	for seed in range(1, 150):
		state.rngSeed = seed
		var result := _preview(state, action, target)
		if result.get("ok", false) and result.get("hit", false) and not result.get("critical", false):
			return result
	_check(false, "valid confirmed hit " + action)
	return {}


func _preview(state: Dictionary, action: String, target: String) -> Dictionary:
	return Grid.command_preview(state, action, target, state.units[Combat.current_unit_id(state)].cell)


func _remaining(state: Dictionary, id: String, status: String) -> int:
	return int(state.units[id].get("reactionState", {}).get(status, {}).get("remaining", -1))


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
