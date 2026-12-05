extends "res://tools/test_combat_control_native.gd"
## Opens the trial from the ordinary dungeon tools and drives Compass itself.

var _observed: Array[Dictionary] = []


func _before_dungeon_contact() -> bool:
	await _escape()
	var tools := _dungeon.find_child("JourneyMaps", true, false) as Button
	if not _check(tools != null and tools.is_visible_in_tree(), "Esc exposes maps and tools"):
		return false
	await _click(tools.get_global_rect().get_center())
	var toggle := _dungeon.find_child("DungeonControlSkills", true, false) as CheckButton
	if not _check(toggle != null and toggle.is_visible_in_tree() and not toggle.button_pressed, "Control trial is opt-in"):
		return false
	var container := toggle.get_parent()
	while container != null and not container is ScrollContainer:
		container = container.get_parent()
	if container != null:
		container.ensure_control_visible(toggle)
		await process_frame
	await _click(toggle.get_global_rect().get_center())
	if not _check(toggle.button_pressed, "turn trial on using the existing menu"):
		return false
	await _capture("01-control-tool")
	await _escape()
	return _check(not paused, "Esc returns control before live contact")


func _probe_timing() -> bool:
	var original: Dictionary = _hud.state_snapshot()
	if not _check(original.units.has("orik") and original.units.has("sena")
			and "trial_lullaby" in original.units.mira.actions and "trial_confuse" in original.units.sena.actions
			and "trial_frenzy" in original.units.protagonist.actions,
			"existing test provider adds trial commands for four live heroes"):
		return false
	_world.action_phase.connect(_observe_control)
	for row in [["trial_lullaby", "orik", "skip"], ["trial_confuse", "protagonist", "confused"]]:
		var state := original.duplicate(true)
		var target := str(row[1])
		var caster := "mira" if row[0] == "trial_lullaby" else "sena"
		for unit: Dictionary in state.units.values():
			unit.nextAt = 130.0
		state.units[caster].nextAt = 0.0
		state.units[target].nextAt = 1.0
		state.units[caster].mp = state.units[caster].maxMp
		var neighbors := Combat.Terrain.action_distance(state, state.units[caster].cell, state.units[target].cell)
		if not _check(neighbors <= 3, "trial has a real ally in range"):
			return false
		_observed.clear()
		_hud._state = state
		_hud._refresh()
		await _settle()
		await _play(state, {"action": row[0], "target": target, "basic": false, "capture": true})
		await _settle()
		await create_timer(0.25).timeout
		var after: Dictionary = _hud.state_snapshot()
		if not _check(after.turn >= state.turn + 2 and _observed.size() == 1
				and _observed[0].actor == target and _observed[0].mode == row[2]
				and "бросок" not in str(_observed[0].hud),
				"Compass executes the expected controlled opportunity for " + str(row[0])):
			return false
		await _capture("02-" + str(row[2]))
		print("NATIVE_CONDITIONS ", JSON.stringify(_observed[0]))
	print("NATIVE_CONDITIONS PASS real entry, four heroes, skill targeting, skip and deterministic forced turn")
	return true


func _observe_control(phase: StringName, solved: Dictionary) -> void:
	if phase == &"impact" and solved.has("automaticControl"):
		_observed.append({"actor": solved.actorId, "mode": solved.automaticControl,
			"action": solved.actionId, "target": solved.targetId, "hud": solved.get("compassControl", "")})
