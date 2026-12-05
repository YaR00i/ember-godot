extends "res://tools/test_ability_training_native.gd"
## Existing dungeon entry, Airy Journey and Compass. Only the shield timing probe
## fixes a position and incoming hit to compare the two absorption outcomes.

var _inverse_used := false
var _ward_probe := false


func _run() -> void:
	_ward_probe = "--ward-probe" in OS.get_cmdline_user_args()
	await super._run()


func _before_dungeon_contact() -> bool:
	if not await super._before_dungeon_contact():
		return false
	await _key(KEY_U)
	var tab := _dungeon.find_child("JourneyTab_abilities", true, false) as Button
	await _click(tab.get_global_rect().get_center())
	_select_hero("mira")
	var mastery := _dungeon.find_child("JourneyAbility_passive", true, false) as Button
	await _click(mastery.get_global_rect().get_center())
	var passive := "overflow_ward" if _ward_probe else "inverse_flow"
	if not await _toggle_passive(passive):
		return false
	if not await _pick_ability("inverse_flow" if _ward_probe else "overflow_ward"):
		return false
	var prepare := _dungeon.find_child("JourneyAbilityPrepare", true, false) as Button
	if not _check(prepare.disabled, "Airy Journey disallows the conflicting healing conversion"):
		return false
	await _capture("10-incompatible-passives")
	if _ward_probe:
		_select_hero("orik")
		for ability in ["response_stance", "unbreakable", "second_wave"]:
			if not await _toggle_passive(ability):
				return false
	else:
		var active := _dungeon.find_child("JourneyAbility_active", true, false) as Button
		await _click(active.get_global_rect().get_center())
		if not await _pick_ability("mira_mend"):
			return false
		await _capture("11-effective-mend")
	await _escape()
	if paused:
		await _escape()
	return _check(not paused, "ability setup returns to the real map")


func _toggle_passive(id: String) -> bool:
	if not await _pick_ability(id):
		return false
	var button := _dungeon.find_child("JourneyAbilityPrepare", true, false) as Button
	if not _check(not button.disabled, "real mastery button is enabled for " + id):
		return false
	await _click(button.get_global_rect().get_center())
	return true


func _attach(host: Node) -> bool:
	if not await super._attach(host):
		return false
	if "--resume-training" in OS.get_cmdline_user_args():
		var resumed: Dictionary = _hud.state_snapshot()
		return _check(Combat.command_definition(resumed, "mira_mend", "mira").get("techniqueTransform") == "invert_heal",
			"cold Continue projects the same converted technique")
	return true


func _pick(state: Dictionary) -> Dictionary:
	if not _inverse_used and Combat.current_unit_id(state) == "mira":
		for id in ["mira_mend", "mira_light_heal"]:
			for target in Grid.approach_target_ids(state, id):
				return {"action": id, "target": target, "basic": false, "capture": true}
	return super._pick(state)


func _record_contact(phase: StringName, solved: Dictionary) -> void:
	super._record_contact(phase, solved)
	if (phase == &"impact" and solved.get("actorId") == "mira" and solved.get("hostile", false)
		and solved.get("actionId") in ["mira_mend", "mira_light_heal"]):
		_inverse_used = true
		print("NATIVE_TECHNIQUES INVERSE ", JSON.stringify({"id": solved.actionId,
			"target": solved.targetId, "hit": solved.hit, "damage": solved.damage, "mp": solved.mpCost}))


func _win_and_return(host: Node, label: String) -> bool:
	if not await super._win_and_return(host, label):
		return false
	if _strategy == "defeat":
		var retried: Dictionary = _hud.state_snapshot()
		return _check(Combat.command_definition(retried, "mira_mend", "mira").get("techniqueTransform") == "invert_heal",
			"Retry rebuilds the converted card")
	return _check(_inverse_used, "Compass confirmed the hostile technique in the ordinary run")


func _probe_timing() -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var foe := "lake_armored_beetle"
	if not _check(state.units.has(foe) and _shield_positions(state, foe), "real encounter has a clear shove lane"):
		return false
	_turn_only(state, "mira")
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _play(state, {"action": "mira_mend", "target": "orik", "basic": false, "capture": true})
	await _settle()
	state = _hud.state_snapshot()
	if not _check(state.units.orik.get("reactionState", {}).get("ward_overheal", {}).get("remaining") == 5,
			"ordinary Compass casts on a healthy ally and installs an overflow shield"):
		return false
	_turn_only(state, "orik")
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _play(state, {"action": "orik_barrier", "target": "orik", "basic": false})
	await _settle()
	var prepared: Dictionary = _hud.state_snapshot()
	if not _check(prepared.units.orik.get("reactionState", {}).get("ward_barrier", {}).get("remaining") == 8,
			"the defensive spell produces a separate own barrier"):
		return false
	_world.action_phase.connect(_shield_impact)
	for shield in [8, 1]:
		state = prepared.duplicate(true)
		_turn_only(state, foe)
		state.units.mira.nextAt = 60.0
		state.units[foe].actions = ["beetle_shove"]
		state.units[foe].str = 5
		state.units.orik.reactionState.ward_barrier.remaining = shield
		var hit := {}
		for seed in range(1, 150):
			state.rngSeed = seed
			hit = Grid.command_preview(state, "beetle_shove", "orik", state.units[foe].cell)
			if hit.get("hit", false) and not hit.get("critical", false):
				break
		var after := Combat.commit(state, hit)
		var moved: bool = after.units.orik.cell != state.units.orik.cell
		if not _check(hit.get("ok", false) and (moved == (shield == 1))
				and Status.has(after.units.orik, "haste") == (shield == 1), "barrier survival determines shove and wave"):
			return false
		_hud._queue_world_animation(state, hit, after)
		_hud._state = after
		_hud._refresh()
		await _settle()
		await _capture("12-shield-%s" % ("intact" if shield == 8 else "broken"))
	print("NATIVE_TECHNIQUES PASS overflow and post-absorption movement with a confirmed speed event")
	return true


func _shield_impact(phase: StringName, result: Dictionary) -> void:
	if phase == &"impact" and result.get("actionId") == "beetle_shove":
		print("NATIVE_TECHNIQUES SHIELD ", JSON.stringify({"events": result.get("reactionEvents", []),
			"feedback": result.get("reactionFeedback", []), "moved": result.get("moves", {}).has("orik")}))


func _turn_only(state: Dictionary, active: String) -> void:
	for unit: Dictionary in state.units.values():
		unit.nextAt = 400.0 if unit.id != active else 0.0


func _shield_positions(state: Dictionary, foe: String) -> bool:
	var reserve := {}
	for unit: Dictionary in state.units.values():
		if unit.id not in [foe, "orik", "mira"]:
			reserve[unit.cell] = true
	var width := int(state.grid.width)
	for index in width * int(state.grid.height):
		var cell := Vector2i(index % width, floori(float(index) / width))
		var positions := [cell, cell + Vector2i.RIGHT, cell + Vector2i.RIGHT * 2, cell + Vector2i.DOWN]
		if positions.any(func(point: Vector2i) -> bool:
			return not Grid.is_inside(state, point) or reserve.has(point) or Grid.cell_definition(state, point).get("blocked", true)):
			continue
		state.units[foe].cell = positions[0]
		state.units.orik.cell = positions[1]
		state.units.mira.cell = positions[3]
		return true
	return false
