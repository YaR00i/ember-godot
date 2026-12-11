extends "res://tools/test_combat_defense.gd"


func _run() -> void:
	_skip_and_cleanse()
	_closing_poison()
	_contact_and_responses()
	_preparation_and_paralysis()
	_forced_actions()
	_repeat_pressure()
	for error in failures:
		printerr("CONDITIONS FAIL ", error)
	if failures.is_empty():
		print("CONDITIONS PASS skip, contact, preparation, reactions, forced actions and repeat pressure")
	quit(0 if failures.is_empty() else 1)


func _skip_and_cleanse() -> void:
	var state := _field("orik")
	_add(state, "orik", "warden_counter_cycle")
	state.units.orik.reactionState.warden_counter_cycle.remaining = 0
	state.units.orik.statuses.merge({"stun_lock": 1, "poison": 1})
	var skip := Grid.automatic_command(state)
	var after := Combat.commit(state, skip)
	_check(skip.get("automaticControl") == "skip" and after.turn == state.turn + 1
		and after.units.orik.nextAt > state.units.orik.nextAt, "one skip advances the actual timeline")
	_check(after.units.orik.hp == state.units.orik.hp - 5
		and not Status.has(after.units.orik, "poison") and not Status.has(after.units.orik, "stun_lock")
		and after.units.orik.get("controlRelief", false), "last poison tick and both expirations happen once")
	_check(_remaining(after, "orik", "warden_counter_cycle") == 0
		and Combat.commit(after, skip) == after, "skip does not refresh a response or allow a stale repeat")
	_turn(state, "mira")
	var cleaned := _act(state, "mira_cleanse", "orik")
	_check(not Status.has(cleaned.units.orik, "stun_lock") and cleaned.units.orik.get("controlRelief", false)
		and cleaned.units.orik.nextAt == state.units.orik.nextAt, "cleansing restores choice without moving the target's slot")
	_turn(cleaned, "orik")
	var guarded := _act(cleaned, "defend", "orik")
	_check(not guarded.units.orik.get("controlRelief", false), "normal action spends the relief")


func _closing_poison() -> void:
	var state := _field("protagonist")
	for id: String in state.units:
		if state.units[id].team == "enemy":
			state.units[id].hp = 1 if id == "warden" else 0
	state.units.protagonist.hp = 1
	state.units.protagonist.statuses.poison = 1
	var strike := _hit(state, "strike", "warden")
	var after := Combat.commit(state, strike)
	var explanation := str(after.get("lastTurnKnockout", ""))
	_check(Combat.outcome(after) == "victory" and int(after.units.protagonist.hp) == 0
		and explanation.contains(Combat.status_name("poison")) and explanation.ends_with("без сознания")
		and str(after.log.back()).contains(explanation), "victory strike commits the lethal poison tick and logs its actual cause")


func _contact_and_responses() -> void:
	var state := _field("warden")
	_add(state, "orik", "ward_barrier")
	_add(state, "orik", "warden_counter")
	_add(state, "orik", "sleep_lock")
	var full := _hit(state, "enemy_strike", "orik")
	var masked := Combat.commit(state, full)
	_check(int(full.get("damage", {}).get("orik", -1)) == 0
		and Status.has(masked.units.orik, "sleep_lock") and not full.has("counter"), "barrier absorbs contact without waking")
	state.units.orik.reactionState.ward_barrier.remaining = 1
	var partial := _preview(state, "enemy_strike", "orik")
	var woke := Combat.commit(state, partial)
	_check(woke.units.orik.hp < state.units.orik.hp and not Status.has(woke.units.orik, "sleep_lock")
		and woke.units.orik.get("controlRelief", false) and not partial.has("counter"), "direct HP loss wakes without replying to this hit")
	state.units.orik.statuses.erase("sleep_lock")
	state.units.orik.statuses.stun_lock = 1
	_check(Status.has(Combat.commit(state, _preview(state, "enemy_strike", "orik")).units.orik, "stun_lock"),
		"stun does not wake from the same direct hit")
	for control in ["sleep_lock", "stun_lock"]:
		var covered := _field("warden")
		_add(covered, "orik", "warden_cover", "protagonist")
		covered.units.orik.statuses[control] = 1
		var attack := _hit(covered, "enemy_strike", "protagonist")
		_check(attack.get("targetId") == "protagonist", "incapacitated protector does not intercept " + control)
	var late := _field("orik")
	late.units.orik.statuses.merge({"sleep_lock": 2, "poison": 2})
	late.grid.cells[Grid.cell_key(late.units.orik.cell)].tags = ["burning_oil"]
	var later := Combat.commit(late, Grid.automatic_command(late))
	_check(later.units.orik.hp < late.units.orik.hp and Status.has(later.units.orik, "sleep_lock"),
		"damage on period/surface does not wake a sleeper")
	var contact := {"notes": []}
	state.units.orik.statuses.clear()
	state.units.orik.statusResistances = {"sleep_lock": 1}
	_check(Status.set_hostile_status(contact, state.units.orik, "sleep_lock", 2)
		and contact.get("setStatuses", {}).get("orik", {}).get("sleep_lock") == 1, "individual resistance can shorten rather than forbid a control")
	_check(not Status.set_hostile_status(contact, state.units.orik, "stun_lock", 2),
		"two hard controls in the same packet do not overwrite each other")
	state.units.orik.statuses.sleep_lock = 1
	_check(not Status.set_hostile_status({"notes": []}, state.units.orik, "sleep_lock", 3)
		and not Status.set_hostile_status({"notes": []}, state.units.orik, "frozen", 2),
		"active hard control blocks its own extension and a different hard control")


func _preparation_and_paralysis() -> void:
	var original := _field("orik")
	original.units.orik.actions.append("frost_line")
	var aim: Vector2i = original.units.warden.cell
	var start := Grid.command_preview(original, "frost_line", "", original.units.orik.cell, Combat.INVALID_CELL, aim)
	var ready := Combat.commit(original, start)
	if not ready.get("charges", {}).has("orik"):
		_check(false, "real authored preparation " + str(start.get("error", "")))
		return
	for control in ["silence", "sleep_lock", "stun_lock", "paralysis_lock"]:
		var state := ready.duplicate(true)
		_turn(state, "orik")
		state.units.orik.statuses.merge({control: 1, "poison": 2})
		var release := Grid.automatic_command(state)
		var after := Combat.commit(state, release)
		_check(after.turn == state.turn + 1 and not after.get("charges", {}).has("orik")
			and after.units.orik.mp == ready.units.orik.mp and after.units.orik.hp == ready.units.orik.hp
			and after.units.orik.statuses.get("poison") == 2, "release consumes no extra MP or periodic step " + control)
		_check(release.get("blockedRelease", false) == (control != "paralysis_lock"), "release rules are evaluated on current control " + control)
	var pair := _field("protagonist")
	pair.units.mira.statuses.sleep_lock = 1
	_check(not _preview(pair, "duo_pulse", "warden").get("ok", false), "a sleeping participant invalidates a paired technique")
	var cold := ready.duplicate(true)
	_turn(cold, "mira")
	cold.units.mira.actions.append("chill")
	cold.units.orik.team = "enemy"
	cold.units.orik.statuses.wet = 2
	var frozen := Combat.commit(cold, _hit(cold, "chill", "orik"))
	_check(Status.has(frozen.units.orik, "frozen") and not frozen.get("charges", {}).has("orik")
		and frozen.units.orik.nextAt == cold.units.orik.nextAt and frozen.units.orik.mp == ready.units.orik.mp,
		"published Freeze cancels immediately, keeping the already paid MP and booked slot")
	var stopped := _field("protagonist")
	stopped.units.protagonist.statuses.paralysis_lock = 1
	_check(not _preview(stopped, "strike", "warden").get("ok", false)
		and _preview(stopped, "defend", "protagonist").get("ok", false), "parallel physical brawler has Guard but no Strike")
	_turn(stopped, "mira")
	stopped.units.mira.statuses.paralysis_lock = 1
	var magic := _preview(stopped, "mira_water_shot", "warden")
	_check(magic.get("ok", false), "parallel caster still casts an allowed stationary spell")


func _forced_actions() -> void:
	var state := _field("protagonist")
	state.units.protagonist.actions = ["strike", "defend"]
	state.units.protagonist.statuses.berserk_lock = 1
	_check(Status.damage_amount(state.units.protagonist, 12, true, true) == 15
		and Status.damage_amount(state.units.protagonist, 12, true, false) == 12,
		"the Berserk multiplier only applies to the matching physical damage channel")
	for control in ["berserk_lock", "confused_lock"]:
		state.units.protagonist.statuses = {control: 1}
		var friendly := false
		for seed in range(1, 21):
			state.rngSeed = seed
			var command := Grid.automatic_command(state)
			var target := Combat.unit_definition(state, str(command.get("targetId", "")))
			_check(Grid.automatic_command(state) == command and command.get("actionId") == "strike",
				"forced choice is deterministic and uses the configured basic attack")
			if target.get("team") == "hero": friendly = true
			var after := Combat.commit(state, command)
			_check(after.turn == state.turn + 1 and after.units.protagonist.mp == state.units.protagonist.mp
				and not Status.has(after.units.protagonist, control), "one forced choice without MP spend for the basic")
			if control == "berserk_lock":
				_check(target.get("team") == "enemy", "Berserk chooses hostile targets")
		_check(friendly == (control == "confused_lock"), "only Confusion can target an ally")
	state.units.protagonist.actions = ["defend"]
	var fallback := Grid.automatic_command(state)
	_check(fallback.get("actionId", "") == "" and Combat.commit(state, fallback).turn == state.turn + 1,
		"no eligible target/action falls back to one safe wait")
	_turn(state, "warden")
	state.units.warden.statuses.confused_lock = 1
	state.units.warden.actions = ["enemy_strike"]
	_check(Grid.enemy_command(state) == Grid.automatic_command(state), "enemy uses the same forced planner")


func _repeat_pressure() -> void:
	var relief := _pressure_series(false)
	var diminishing := _pressure_series(true)
	_check(relief.normal > 0 and relief.lost > 0 and relief.maxConsecutive <= 2
		and relief.preventedReapplications > 0, "fast controller cannot erase all slow turns with A")
	print("CONDITIONS PRESSURE A ", JSON.stringify(relief))
	print("CONDITIONS PRESSURE B (test-only duration reduction) ", JSON.stringify(diminishing))


func _pressure_series(diminishing: bool) -> Dictionary:
	var state := _field("warden")
	for unit: Dictionary in state.units.values():
		unit.nextAt = 10000.0
	state.units.warden.nextAt = 0.0
	state.units.warden.spd = 24
	state.units.orik.nextAt = 25.0
	state.units.orik.spd = 6
	state.units.warden.actions = ["defend", "trial_stagger", "trial_lullaby"]
	state.units.warden.mp = 500
	state.units.warden.maxMp = 500
	state.units.warden.acc = 100
	var start_stun := Combat.action_definition("trial_stagger").duplicate(true)
	start_stun.effects[0].statusDuration = 2
	var start_sleep := Combat.action_definition("trial_lullaby").duplicate(true)
	start_sleep.effects[0].statusDuration = 2
	state.authoringActions = {"trial_stagger": start_stun, "trial_lullaby": start_sleep}
	var totals := {"normal": 0, "lost": 0, "attempts": 0, "preventedReapplications": 0, "maxConsecutive": 0}
	var streak := 0
	var previous_success := false
	while totals.normal + totals.lost < 8 and state.turn < 160:
		var actor := Combat.current_unit_id(state)
		var packet: Dictionary
		if actor == "warden":
			var spell := "trial_stagger" if totals.attempts % 2 == 0 else "trial_lullaby"
			if diminishing:
				# Same scenario, replace only the post-exit grace with −1 turn
				# on repeat exposure, down to a minimum of one.
				state.units.orik.erase("controlRelief")
				state.authoringActions[spell].effects[0].statusDuration = 1 if previous_success else 2
			packet = _hit(state, spell, "orik")
			previous_success = previous_success or packet.get("setStatuses", {}).has("orik")
			totals.attempts += 1
			if not packet.get("statusFeedback", []).is_empty() and not packet.get("setStatuses", {}).has("orik"):
				totals.preventedReapplications += 1
		elif actor == "orik":
			packet = Grid.automatic_command(state)
			if packet.is_empty():
				packet = _preview(state, "defend", "orik")
				totals.normal += 1
				streak = 0
				previous_success = false
			else:
				totals.lost += 1
				streak += 1
				totals.maxConsecutive = maxi(totals.maxConsecutive, streak)
		else:
			break
		var after := Combat.commit(state, packet)
		if after.turn == state.turn:
			_check(false, "pressure command accepted " + str(packet.get("error", "")))
			break
		state = after
	_check(totals.normal + totals.lost == 8, "eight target opportunities measured")
	return totals
