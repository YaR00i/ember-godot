extends "res://tools/test_combat_control_native.gd"
## The ordinary dungeon entry and Compass inputs, followed by a fixed contact.

var _defense_impacts: Array[String] = []


func _probe_timing() -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var foe := ""
	for unit: Dictionary in state.units.values():
		if unit.team == "enemy" and unit.hp > 0:
			foe = unit.id
			break
	if not _check(not foe.is_empty() and _defense_positions(state, foe), "live room has a clear contact lane"):
		return false
	var orik: Dictionary = state.units.orik
	if not _check(orik.equipment.values().has("time_defender_charm"), "real defender kit is in the combat snapshot"):
		return false
	for row in [["orik_barrier", "orik", "ward_barrier"], ["orik_intercept", "protagonist", "warden_cover"],
			["orik_counter_stance", "orik", "warden_counter"]]:
		var action: String = row[0]
		var recipient: String = row[1]
		_turn_fixture(state, "orik")
		_hud._state = state
		_hud._refresh()
		await _settle()
		await _play(state, {"action": action, "target": recipient, "basic": false, "capture": true})
		await _settle()
		var after: Dictionary = _hud.state_snapshot()
		if not _check(after.turn == state.turn + 1 and Status.has(after.units.orik, str(row[2])),
				"real command installs the defensive status " + action):
			return false
		state = after
	_turn_fixture(state, foe)
	state.units[foe].actions = ["enemy_strike"]
	var attack := {}
	for seed in range(1, 150):
		state.rngSeed = seed
		attack = Grid.command_preview(state, "enemy_strike", "protagonist", state.units[foe].cell)
		if attack.get("hit", false) and attack.has("counter"):
			break
	var plan := Grid.action_plan(state, "enemy_strike", state.units.protagonist.cell)
	if not _check(attack.get("targetId") == "orik" and attack.has("counter")
			and "Перехватит Орик" in " ".join(plan.get("defenseIntent", PackedStringArray())), "matching native preview and reactive contact"):
		return false
	_hud._state = state
	_hud._refresh()
	await _settle()
	_world.action_phase.connect(_capture_defense_impact)
	var after := Combat.commit(state, attack)
	_hud._queue_world_animation(state, attack, after)
	_hud._state = after
	_hud._refresh()
	await _settle()
	await create_timer(0.25).timeout
	if not _check(_defense_impacts == ["enemy_strike", "warden_riposte"], "Forward+ emits primary contact then response exactly once"):
		return false
	if not _check(after.units.orik.cell == state.units.orik.cell and after.units.orik.nextAt == state.units.orik.nextAt
			and after.units.orik.mp == state.units.orik.mp - 2 and after.units.protagonist.hp == state.units.protagonist.hp,
			"native reaction holds positions and only spends its own charges and MP"):
		return false
	print("NATIVE_DEFENSE ", JSON.stringify({"impacts": _defense_impacts, "events": attack.reactionEvents,
		"response": attack.counter.reactionEvents, "hp": after.units.orik.hp, "mp": after.units.orik.mp}))
	return true


func _defense_positions(state: Dictionary, foe: String) -> bool:
	var reserved := {}
	for unit: Dictionary in state.units.values():
		if unit.id not in [foe, "orik", "protagonist"]:
			reserved[unit.cell] = true
	for index in int(state.grid.width) * int(state.grid.height):
		var width := int(state.grid.width)
		var center := Vector2i(index % width, floori(float(index) / width))
		var tile := Grid.cell_definition(state, center)
		var positions := [center, center + Vector2i.LEFT, center + Vector2i.UP]
		if positions.any(func(cell: Vector2i) -> bool:
			return not Grid.is_inside(state, cell) or reserved.has(cell) or Grid.cell_definition(state, cell).get("blocked", true) \
				or Grid.cell_definition(state, cell).get("elevation", 0) != tile.get("elevation", 0)):
			continue
		state.units[foe].cell = positions[0]
		state.units.orik.cell = positions[1]
		state.units.protagonist.cell = positions[2]
		return true
	return false


func _turn_fixture(state: Dictionary, active: String) -> void:
	for unit: Dictionary in state.units.values():
		unit.nextAt = 0.0 if unit.id == active else 190.0


func _capture_defense_impact(phase: StringName, solved: Dictionary) -> void:
	if phase != &"impact":
		return
	_defense_impacts.append(str(solved.actionId))
	await create_timer(0.16).timeout
	await _capture("confirmed-" + str(solved.actionId))
