extends "res://tools/test_combat_spatial_preview.gd"
## Native play-through of movement staging and the separate action overlays.

const MIRA := "mira"
const KAI_ID := "protagonist"
const WATER := "mira_water_shot"
const LEAP := "forge_leap"
const START := Vector2i(1, 2)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	if "--movie" not in OS.get_cmdline_user_args():
		root.size = Vector2i(2560, 1440)
	var lab := LabScene.instantiate()
	_world = lab.get_node("Arena")
	_camera = _world.get_node("CameraRig/CombatCamera3D")
	_hud = lab.get_node("CombatHUDLayer/CombatHUD")
	_hud.request_fullscreen = false
	root.add_child(lab)
	current_scene = lab
	await process_frame
	_add_gameplay_models(lab)
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	progress.persistence_enabled = false
	progress.restore_enabled = false
	for id in [MIRA, KAI_ID]:
		var visual: Node = _hero_models[id].get_child(0)
		visual.sync_animation_equipment(progress.party_member_view(id).get("equipment", {}), progress.inventory)
		visual.enter_combat_pose()
		_world.actor_visuals[id] = visual
	await _mira_stage("strike", BOAR_ID, Vector2i(3, 2))
	await _mira_stage(WATER, BOAR_ID, Vector2i(5, 2))
	await _mira_stage("mira_mend", KAI_ID, Vector2i(2, 3))
	await _leap(false)
	await _leap(true)
	await _approach_and_cancel()
	await _area_choices()
	for error in _errors:
		printerr("INTENT_MODES FAIL ", error)
	if _errors.is_empty():
		print("INTENT_MODES PASS")
	quit(0 if _errors.is_empty() else 1)


func _start(actor: String, foe: Vector2i, ally: Vector2i) -> Dictionary:
	var state := Grid.initial_state()
	var mira: Dictionary = state.units.mira
	state.units = {MIRA: mira, KAI_ID: Kai.to_definition(), BOAR_ID: Boar.to_definition()}
	state.grid.focus = {}
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	for id in [MIRA, KAI_ID]:
		state.units[id].cell = START if id == actor else ally
		state.units[id].nextAt = 0.0 if id == actor else 60.0
		state.units[id].mp = state.units[id].maxMp
	state.units[BOAR_ID].merge({"cell": foe, "nextAt": 250.0, "hp": 70, "maxHp": 70}, true)
	_hud._clear_selected_action_state()
	_hud._pending_actor_id = ""
	_hud._manual_move_selected = false
	_hud._move_mode = false
	_hud._state = state
	_hud._refresh()
	await create_timer(0.55).timeout
	return state


func _stage(destination: Vector2i, before: Dictionary) -> void:
	_hud._toggle_move_mode()
	_hud._on_grid_cell_hovered(destination)
	_check(_world._preview.intentMode == "move" and _world._preview.get("approachPath", []).size() > 1
		and not _world._preview.has("castCells"), "ordinary MOVE draws exactly one planned route")
	await create_timer(0.28).timeout
	_hud._on_grid_cell_chosen(destination, "")
	await create_timer(0.60).timeout
	_check(_hud.state_snapshot() == before and _hud._pending_cell == destination
		and _world._preview.get("approachPath", []).is_empty(), "selected MOVE changes projection, clears its line and leaves the turn open")


func _mira_stage(action: String, target: String, at: Vector2i) -> void:
	var state := await _start(MIRA, at if target == BOAR_ID else Vector2i(5, 2), at if target == KAI_ID else Vector2i(0, 4))
	if action == "strike":
		# Mira's published basic attack is the water shot. Also exercise the shared melee command.
		state.units.mira.actions.append(action)
	state.units.protagonist.hp = 5
	_hud._refresh()
	await _stage(Vector2i(2, 2), state)
	_hud._select_action(action)
	_check(_world._preview.intentMode == "aim" and not _world._preview.has("movementCells")
		and at in _world._preview.get("castCells", []), "Mira sees range from staged position")
	_hud._on_grid_cell_hovered(at, target)
	var packet: Dictionary = _hud._current_preview
	_check(packet.get("ok", false) and _world._preview.get("approachPath", []).is_empty() and _world._preview.footprint.has(at),
		"Mira keeps one aim without the staged route for " + action)
	await create_timer(0.38).timeout
	_hud._on_grid_cell_chosen(at, target)
	await _wait_playback()
	var after: Dictionary = _hud.state_snapshot()
	_check(after.turn == state.turn + 1 and after == Combat.commit(state, packet), "Mira commits the exact displayed ActionPlan")
	_check(_world._preview.get("approachPath", []).is_empty() and _world._preview.intentMode == "neutral", "Mira releases the targeting overlays")
	print("INTENT_MIRA ", action, " cell=", after.units.mira.cell, " turn=", after.turn)


func _leap(staged: bool) -> void:
	var state := await _start(KAI_ID, Vector2i(5, 0), Vector2i(0, 4))
	var landing := Vector2i(6, 2) if staged else Vector2i(4, 3)
	var launch := Vector2i(3, 2) if staged else START
	if staged:
		await _stage(launch, state)
	_hud._select_action(LEAP)
	_hud._on_grid_cell_hovered(state.units[BOAR_ID].cell, BOAR_ID)
	_hud._on_grid_cell_chosen(state.units[BOAR_ID].cell, BOAR_ID)
	_check(_hud.state_snapshot() == state and not _world._preview.has("specialDestination"),
		"occupied leap destination spends no MOVE, MP or turn")
	_hud._on_grid_cell_hovered(landing)
	var packet: Dictionary = _hud._current_preview
	_check(packet.get("ok", false) and _world._preview.intentMode == "mobility"
		and _world._preview.get("specialDestination") == landing
		and _world._preview.get("approachAttackPosition") == launch
		and not _world._preview.has("movementCells") and not _world._preview.has("approachPath")
		and _hud._approach_intent_copy(packet).contains("5 MP"),
		"leap has its own cells, origin, landing and cost")
	if staged:
		await _hud._cancel_radial_targeting()
		_check(_hud.state_snapshot() == state and _hud._pending_cell == launch
			and not _world._preview.has("specialDestination"), "cancel leap preserves the staged MOVE and resources")
		_hud._select_action(LEAP)
		_hud._on_grid_cell_hovered(landing)
		packet = _hud._current_preview
	await create_timer(0.58).timeout
	_hud._on_grid_cell_chosen(landing, "")
	await _wait_playback()
	var after: Dictionary = _hud.state_snapshot()
	_check(after == Combat.commit(state, packet) and after.units.protagonist.cell == landing
		and after.units.protagonist.mp == state.units.protagonist.mp - 5, "leap commits the preview and pays once")
	print("INTENT_LEAP staged=", staged, " path=", packet.get("movementPath"), " mp=", after.units.protagonist.mp)


func _approach_and_cancel() -> void:
	var at := Vector2i(6, 2)
	var state := await _start(MIRA, at, Vector2i(0, 4))
	_hud._select_action(WATER)
	_check(at not in _world._preview.castCells, "base cast range excludes cells reachable only after approach")
	_hud._on_grid_cell_hovered(at, BOAR_ID)
	_check(_world._preview.get("approachPath", []).size() > 1 and _hud.state_snapshot() == state,
		"one proposed automatic approach appears for the actual target")
	await _hud._cancel_radial_targeting()
	_check(_world._preview.intentMode == "neutral" and not _world._preview.has("approachPath")
		and _hud.state_snapshot() == state, "cancel clears aim without resources or movement")
	_hud._select_action(WATER)
	_hud._on_grid_cell_hovered(at, BOAR_ID)
	var packet: Dictionary = _hud._current_preview
	_hud._on_grid_cell_chosen(at, BOAR_ID)
	await _wait_playback()
	_check(not packet.is_empty() and _hud.state_snapshot() == Combat.commit(state, packet),
		"automatic approach commits the exact proposed route")
	state = await _start(MIRA, Vector2i(2, 2), Vector2i(0, 4))
	state.grid.cells[Grid.cell_key(START)].tags = ["burning_oil"]
	_hud._refresh()
	_hud._select_action(WATER)
	_hud._on_grid_cell_hovered(Vector2i(2, 2), BOAR_ID)
	_check(_hud._action_plan.get("ok", false) and _world._preview.get("approachPath", []).is_empty()
		and _hud._action_plan.destination == START, "a legal attack stays in place even from a hazardous tile")
	await _hud._cancel_radial_targeting()


func _area_choices() -> void:
	var state := await _start(KAI_ID, Vector2i(5, 2), Vector2i(0, 4))
	var action := Combat.action_definition("kindle").duplicate(true)
	action.merge({"id": "test_actor_area", "target": "self", "areaShape": "radius", "areaSize": 1,
		"areaAnchor": "actor", "range": 0}, true)
	state.authoringActions = {"test_actor_area": action}
	state.units.protagonist.actions.append("test_actor_area")
	_hud._refresh()
	_hud._select_action("test_actor_area")
	_check(_hud.state_snapshot() == state and _world._preview.get("footprint", []).size() > 1
		and START in _world._preview.footprint, "self area waits for confirmation around the actor")
	await create_timer(0.42).timeout
	var self_packet: Dictionary = _hud._current_preview
	_hud._on_grid_cell_chosen(START, KAI_ID)
	await _wait_playback()
	_check(self_packet.get("ok", false) and _hud.state_snapshot().turn == state.turn + 1
		and _hud.state_snapshot() == Combat.commit(state, self_packet),
		"self area confirms through the same HUD")
	state = await _start(KAI_ID, Vector2i(5, 2), Vector2i(0, 4))
	var ground := Vector2i(3, 2)
	state.grid.cells[Grid.cell_key(ground)].tags = ["oil"]
	_hud._refresh()
	_hud._select_action("kindle")
	var range_cells: Array = _world._preview.get("castCells", [])
	_hud._on_grid_cell_hovered(ground)
	_check(ground in range_cells and _world._preview.get("footprint", []).has(ground)
		and not _world._preview.has("movementCells"), "cell action separates cast range from the aimed footprint")
	var cell_packet: Dictionary = _hud._current_preview
	_hud._on_grid_cell_chosen(ground, "")
	await _wait_playback()
	_check(cell_packet.get("ok", false) and _hud.state_snapshot().turn == state.turn + 1
		and _hud.state_snapshot() == Combat.commit(state, cell_packet),
		"cell action commits the aimed result")


func _wait_playback() -> void:
	for frame in 360:
		if not _world.is_presenting():
			return
		await process_frame
	_check(false, "presentation completed within the native fixture limit")
