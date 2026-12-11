extends "res://tools/test_combat_playtest.gd"
## Existing dungeon tools, menus and Compass with the published controls.


func _before_dungeon_contact() -> bool:
	await _escape()
	var tools := _dungeon.find_child("JourneyMaps", true, false) as Button
	if not _check(tools != null and tools.is_visible_in_tree(), "Esc exposes maps and tools"):
		return false
	await _click(tools.get_global_rect().get_center())
	for id in ["mira", "orik"]:
		var toggle := _dungeon.find_child("DungeonTempo_" + id, true, false) as CheckButton
		if not _check(toggle != null and toggle.is_visible_in_tree() and not toggle.disabled, "actual test kit toggle " + id):
			return false
		var container := toggle.get_parent()
		while container != null and not container is ScrollContainer:
			container = container.get_parent()
		if container != null:
			container.ensure_control_visible(toggle)
			await process_frame
		await _click(toggle.get_global_rect().get_center())
		var item := "time_healer_charm" if id == "mira" else "time_defender_charm"
		if not _check(toggle.button_pressed and item in _progress.party_member_view(id).equipment.values(),
				"test accessory is equipped through the real menu"):
			return false
		await _click(toggle.get_global_rect().get_center())
		if not _check(not toggle.button_pressed and int(_progress.inventory.get(item, 0)) == 1, "normal build returns one item to the run bag"):
			return false
		await _click(toggle.get_global_rect().get_center())
		if not _check(toggle.button_pressed and not _progress.inventory.has(item), "repeated toggle never duplicates the kit"):
			return false
	await _capture("kits-in-tools")
	await _escape()
	return _check(not paused, "Esc returns control before engaging the encounter")


func _probe_timing() -> bool:
	var original: Dictionary = _hud.state_snapshot()
	var camera_probe := "--control-camera" in OS.get_cmdline_user_args()
	var rig := _world.get_node("CameraRig") as OrbitCamera
	if not _check(original.units.has("orik") and original.units.has("sena")
			and not original.units.mira.get("timeModifiers", []).is_empty(),
			"tool kit and four heroes enter the real battle snapshot"):
		return false
	var enemy := ""
	for unit: Dictionary in original.units.values():
		if unit.team == "enemy" and int(unit.hp) > 0:
			enemy = str(unit.id)
			break
	if not _check(not enemy.is_empty(), "live encounter enemy"):
		return false
	for row in [["mira", "mira_quicken", "orik"], ["sena", "sena_lag", enemy],
			["orik", "orik_ice_shackle", enemy], ["orik", "frost_line", enemy],
			["mira", "mira_light_heal", "protagonist"], ["mira", "mira_quicken", "mira"],
			["mira", "mira_cleanse", "orik"], ["sena", "sena_dispel", enemy],
			["orik", "orik_chill_step", enemy], ["protagonist", "kai_light_step", "protagonist"],
			["sena", "duo_pulse", enemy]]:
		var actor: String = row[0]
		var id: String = row[1]
		var target: String = row[2]
		if camera_probe and id not in ["frost_line", "duo_pulse"]:
			continue
		var state := original.duplicate(true)
		state.erase("charges")
		for unit: Dictionary in state.units.values():
			unit.nextAt = 130.0
		state.units[target].nextAt = 90.0
		state.units.protagonist.nextAt = 45.0
		state.units[actor].nextAt = 0.0
		state.units.protagonist.hp = 5
		if target == enemy:
			state.units[enemy].statuses = {}
		if id == "frost_line":
			state.units.orik.statuses = {"cast_focus": 2}
		elif id == "mira_cleanse":
			state.units.orik.statuses = {"slow": 2}
		elif id == "sena_dispel":
			state.units[enemy].statuses = {"haste": 2}
		elif id == "duo_pulse":
			state.units.mira.statuses = {"haste": 2}
			state.units[enemy].statuses = {"wet": 2}
			var near_sena: Array[Vector2i] = []
			for offset in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN,
					Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var cell: Vector2i = state.units.sena.cell + offset
				if Grid.is_inside(state, cell) and not Grid.cell_definition(state, cell).get("blocked", true) \
						and not state.units.values().any(func(unit: Dictionary) -> bool: return unit.get("cell") == cell):
					near_sena.append(cell)
			if not _check(near_sena.size() >= 2, "pair fixture finds two free adjacent cells"):
				return false
			state.units[enemy].cell = near_sena[0]
			state.units.mira.cell = near_sena[1]
		_hud._state = state
		_hud._refresh()
		await _settle()
		var plan := Grid.action_plan(state, id, state.units[target].cell, Combat.INVALID_CELL, Combat.INVALID_CELL,
			"throw", {}, target, "cell" if id == "frost_line" else "")
		if not _check(plan.ok, "published command can be aimed " + id + " " + str(plan.get("reason", ""))):
			return false
		if id == "sena_lag" and not _check(plan.get("conditionalInitiative", {}).has(target)
				and not plan.get("waitingInitiative", {}).has(target), "hostile timeline remains conditional"):
			return false
		var before_camera := {}
		var camera_targets: Array[Vector3] = []
		var camera_interrupts: Array[bool] = []
		var observe := func(phase: StringName, solved: Dictionary):
			if phase == &"prepare" and solved.get("actionId") == id:
				camera_targets.append(rig._action_target)
				if id == "duo_pulse":
					_probe_camera_interrupt.call_deferred(rig, camera_interrupts)
		if camera_probe:
			rig.action_camera_enabled = true
			rig.follow_new_turn = false
			rig.return_home_view(false)
			rig.focus_on(rig.target + Vector3(1.2, 0.1, 0.8), false)
			before_camera = rig.view_snapshot()
			_world.action_phase.connect(observe)
		await _play(state, {"action": id, "target": target, "basic": false, "capture": true})
		await _settle()
		if camera_probe:
			_world.action_phase.disconnect(observe)
			await create_timer(rig.focus_smoothing_duration + 0.14).timeout
			var after_camera := rig.view_snapshot()
			if not _check(not camera_targets.is_empty() and camera_targets[0].is_finite()
				and camera_targets[0].distance_to(before_camera.target) < 0.04, "camera saved the player view for " + id):
				return false
			if id == "duo_pulse" and not _check(camera_interrupts == [true]
				and (after_camera.distance < before_camera.distance or after_camera.orthographicSize < before_camera.orthographicSize),
				"wheel interrupts automatic framing during the paired action and keeps manual zoom"):
				return false
			if id == "frost_line" and not _check(after_camera.target.distance_to(before_camera.target) < 0.04
				and after_camera.pitchDegrees == before_camera.pitchDegrees
				and after_camera.orthographicSize == before_camera.orthographicSize
				and after_camera.distance == before_camera.distance, "camera restores the player view after " + id):
				return false
		var after: Dictionary = _hud.state_snapshot()
		if not _check(after.turn == state.turn + 1 and after.units[actor].mp < state.units[actor].mp, "normal input commits the real card " + id):
			return false
		if id == "mira_quicken":
			var expected := float(plan.timing.recovery) if target == actor else float(plan.waitingInitiative[target].at)
			if not _check(Status.remaining(after.units[target].statuses.get("haste", 0)) == 2
					and is_equal_approx(after.units[target].nextAt, expected), "native haste forecast and remaining uses equal execution"):
				return false
		var old_hp := int(state.units[target].hp)
		if id == "mira_light_heal" and not _check(after.units[target].hp == old_hp + 5, "published minor heal restores 5 HP"):
			return false
		if id == "frost_line" and not _check(after.get("charges", {}).has("orik")
				and is_equal_approx(after.units.orik.nextAt, plan.timing.preparation)
				and is_equal_approx(plan.timing.preparation, 93.75), "published frost line uses the casting modifier"):
			return false
		if id == "mira_cleanse" and not _check(not Status.has(after.units.orik, "slow")
				and is_equal_approx(after.units.orik.nextAt, plan.waitingInitiative.orik.at), "native cleanse advances the waiting ally"):
			return false
		if id == "sena_dispel" and not _check(not Status.has(after.units[enemy], "haste")
				and is_equal_approx(after.units[enemy].nextAt, plan.conditionalInitiative[enemy].at), "native dispel retimes the waiting enemy after contact"):
			return false
		if id == "kai_light_step" and not _check(Status.movement_budget(after.units[actor]) == Status.movement_budget(state.units[actor]) + 4,
				"native light step raises the next movement budget"):
			return false
		if id == "duo_pulse" and not _check(after.units.mira.mp == state.units.mira.mp - 6
				and plan.timing.partner > 0.0, "native paired technique uses its partner cost and separate recovery"):
			return false
		print("NATIVE_CONTROL ", JSON.stringify({"action": id, "target": target, "at": after.units[target].nextAt,
			"hp": after.units[target].hp, "statuses": after.units[target].statuses}))
	if camera_probe:
		print("NATIVE CONTROL CAMERA PASS area and pair")
		return true
	if not await _probe_root_movement(original, enemy):
		return false
	_control_probe_toast()
	await create_timer(0.2).timeout
	await _capture("forecast-and-burning")
	return true


func _probe_camera_interrupt(rig: OrbitCamera, observed: Array[bool]) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.position = Vector2(root.size) * Vector2(0.52, 0.47)
	wheel.global_position = wheel.position
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var during_action: bool = _world.is_presenting() and rig._action_target.is_finite()
	root.push_input(wheel, true)
	observed.append(during_action and not rig._action_target.is_finite())
	wheel.pressed = false
	root.push_input(wheel, true)


func _probe_root_movement(original: Dictionary, enemy: String) -> bool:
	var state := original.duplicate(true)
	state.erase("charges")
	for unit: Dictionary in state.units.values():
		unit.nextAt = 130.0
	var kai: Dictionary = state.units.protagonist
	kai.nextAt = 0.0
	kai.statuses = {"rooted": 1}
	var occupied := {}
	for unit: Dictionary in state.units.values():
		if unit.id != enemy and unit.has("cell"):
			occupied[unit.cell] = true
	var origin: Vector2i = kai.cell
	for offset in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		var adjacent: Vector2i = origin + offset
		if Grid.is_inside(state, adjacent) and not occupied.has(adjacent) and not Grid.cell_definition(state, adjacent).get("blocked", true):
			state.units[enemy].cell = adjacent
			break
	_hud._state = state
	_hud._refresh()
	await _settle()
	if not _check(not Grid.action_plan(state, "__move", origin + Vector2i.RIGHT).ok
			and "Обездвиживание" in _hud._command_availability_copy("forge_leap", state),
			"native Compass explains unavailable movement and jump"):
		return false
	var strike := Grid.action_plan(state, "strike", state.units[enemy].cell, Combat.INVALID_CELL, Combat.INVALID_CELL, "throw", {}, enemy)
	if not _check(strike.ok and strike.destination == origin, "stationary strike is available"):
		return false
	await _play(state, {"action": "strike", "target": enemy, "basic": true, "capture": true})
	await _settle()
	if not _check(_hud._state.turn == state.turn + 1 and _hud._state.units.protagonist.cell == origin, "rooted strike committed without stepping"):
		return false
	var jump := Combat.action_definition("forge_leap")
	jump.effects[0].movementKind = "teleport"
	jump.name = "Проверочная телепортация"
	var teleport := state.duplicate(true)
	teleport.authoringActions = {"forge_leap": jump}
	_hud._state = teleport
	_hud._refresh()
	await _settle()
	var cells := Combat.valid_target_cells(teleport, "forge_leap")
	if not _check(not cells.is_empty(), "rooted unit can choose a legal teleport cell"):
		return false
	var stop: Vector2i = cells[0]
	await _play(teleport, {"action": "forge_leap", "target": enemy, "cell": stop, "basic": false, "capture": true})
	await _settle()
	var succeeded: bool = _hud._state.turn == teleport.turn + 1 and _hud._state.units.protagonist.cell == stop
	print("NATIVE_CONTROL_MOVE ", JSON.stringify({"rootedStrike": true, "teleport": succeeded, "destination": str(stop)}))
	return _check(succeeded, "teleport reaches its planned cell through native input")


func _control_probe_toast() -> void:
	# Check the actual HUD rectangles and simultaneous visibility with the same
	# transient notification used by a real resolved burning action.
	var compass: Control = _hud._compass
	compass._queue_note.text = "После подтверждения · прогноз очереди"
	compass.notify("Наложено · Горение")
	_check(not compass._queue_note.get_global_rect().intersects(compass._toast.get_global_rect()), "forecast and feedback occupy separate zones")


func _win_and_return(host: Node, label: String) -> bool:
	for step in range(2):
		var resources := {}
		for id in Party.HERO_IDS:
			var member := _progress.party_member_view(id)
			resources[id] = [member.hp, member.mp, member.level]
		print("NATIVE_CONTROL_CARRY ", JSON.stringify({"room": host.encounter_id, "resources": resources}))
		if not await super._win_and_return(host, label + "-" + str(step + 1)):
			return false
		if step == 1:
			break
		_metrics = Economy.new_metrics()
		_rounds.clear()
		host = _dungeon.hosts[_dungeon._fight_slots.find(Layout.HARD_SLOT)]
		label = str(host.encounter_id)
		_place_for_field_contact(_dungeon, host)
		if not await _attach(host):
			return false
	return true
