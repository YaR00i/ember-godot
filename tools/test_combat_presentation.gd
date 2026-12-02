extends "res://tools/test_combat_spatial_preview.gd"
## Native playback proof for the public 3D projection of canonical combat packets.

const EMPTY := Combat.INVALID_CELL
const SWING := "strike"
const WATER_SHOT := "mira_water_shot"
const DRAWS := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
var _observed: Array[Dictionary] = []
var _phase_label := ""
var _presentation_evidence := "user://ember-tests/action-presentation"
var _watched := ""
var _watched_cell := EMPTY
var _cue_finished := false
var _samples: Array[Dictionary] = []
var _actor_signals: Array[String] = []
var _fx_visible := true
var _phase_started := 0


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(2560, 1440)
	_fx_visible = "--hide-effects" not in OS.get_cmdline_user_args()
	var fast := "--fast" in OS.get_cmdline_user_args()
	if fast:
		_presentation_evidence += "-fast"
	DirAccess.make_dir_recursive_absolute(_presentation_evidence)
	var lab := LabScene.instantiate()
	_world = lab.get_node("Arena")
	if fast:
		_world.presentation_speed = 1.6
	var rate: float = _world.presentation_speed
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
	await process_frame
	await process_frame
	for id in ["mira", "protagonist"]:
		var visual: Node = _hero_models[id].get_child(0)
		visual.sync_animation_equipment(progress.party_member_view(id).get("equipment", {}), progress.inventory)
		_check(visual.skeleton.modifier_callback_mode_process == Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
			"laboratory actor uses manual skeleton sampling")
		visual.enter_combat_pose()
		_world.actor_visuals[id] = visual
		visual.animation_marker.connect(func(marker: StringName, clip: StringName):
			_actor_signals.append("%s:%s:%s" % [id, marker, clip]))
		visual.spell_released.connect(func(_origin: Vector3, _direction: Vector3):
			_actor_signals.append(id + ":spell_released"))
	_world.action_phase.connect(_observe_phase)
	_world.action_presentation_finished.connect(func(): _cue_finished = true)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await create_timer(0.35).timeout
	_take_sample("idle")
	await _play("01-sword", "protagonist", SWING, "wisp", Vector2i(3, 3))
	await _play("02-water", "mira", WATER_SHOT, "wisp", Vector2i(4, 2))
	await _play("03-arrow", "raider", "raider_shot", "mira", Vector2i(4, 2))
	await _play("04-miss", "raider", "raider_shot", "mira", Vector2i(4, 2), "miss")
	await _play("05-healing", "mira", "mira_mend", "protagonist", Vector2i(2, 2))
	await _play("06-fire", "protagonist", "kindle", "", Vector2i(3, 2), "oil")
	await _play("07-freeze", "mira", "chill", "", Vector2i(3, 2), "wet")
	await _play("08-thaw", "protagonist", "kindle", "", Vector2i(3, 2), "frozen")
	await _play("09-quench", "mira", "douse", "", Vector2i(3, 2), "burning_oil")
	await _play("10-chain", "sena", "spark", "", Vector2i(3, 2), "wet")
	await _play("11-block", "protagonist", SWING, "wisp", Vector2i(2, 2), "guard")
	await _play("12-immune", "mira", WATER_SHOT, "wisp", Vector2i(4, 2), "immune")
	await _cancel_during_flight()
	await _destroy_during_playback()
	print("COMBAT_PRESENTATION_RATE ", rate)
	print("COMBAT_PRESENTATION_RENDER ", JSON.stringify(_samples))
	for failure in _errors:
		printerr("COMBAT_PRESENTATION FAIL ", failure)
	if _errors.is_empty():
		print("COMBAT_PRESENTATION PASS ", ProjectSettings.globalize_path(_presentation_evidence))
	quit(0 if _errors.is_empty() else 1)


func _snapshot(actor: String, action: String, target: String, cell: Vector2i, condition := "") -> Dictionary:
	var state := Grid.initial_state()
	var party := Kai.to_definition()
	state.units["protagonist"] = party
	state.grid.focus = {}
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": [], "group": ""}, true)
	for id in state.units:
		state.units[id].nextAt = 0.0 if id == actor else 10000.0
		if id not in ["mira", "protagonist", "wisp", "raider", "sena"]:
			state.units[id].hp = 0
	state.units["sena" if actor != "sena" else "mira"].nextAt = 50.0
	state.units.mira.cell = Vector2i(1, 2)
	state.units.protagonist.cell = Vector2i(0, 3)
	state.units.raider.cell = Vector2i(1, 2)
	state.units.wisp.cell = Vector2i(6, 4)
	state.units.sena.cell = Vector2i(0, 0)
	state.units[actor].cell = Vector2i(1, 2)
	if actor != "mira": state.units.mira.cell = Vector2i(0, 4)
	if actor != "raider": state.units.raider.cell = Vector2i(5, 0)
	state.units[actor].actions = [action, "defend"]
	state.units[actor].moveRange = 3
	if not target.is_empty():
		state.units[target].cell = cell
		if action == "mira_mend": state.units[target].hp = 3
		if condition == "guard": state.units[target].statuses = {"guard": 2}
		if condition == "immune": state.units[target].resistances.water = 100
	elif not condition.is_empty():
		for x in [3, 4, 5]:
			state.grid.cells[Grid.cell_key(Vector2i(x, 2))].tags = [condition]
		if action == "spark":
			state.units.wisp.cell = Vector2i(4, 2)
			state.units.protagonist.cell = Vector2i(5, 2)
	return state


func _locked_plan(state: Dictionary, action: String, target: String, cell: Vector2i, misses: bool) -> Dictionary:
	var plan := {}
	for seed in range(1, 170):
		state.rngSeed = seed
		plan = Grid.action_plan(state, action, cell, EMPTY, EMPTY, "hold", {}, target, "cell" if target.is_empty() else "unit")
		if plan.get("ok", false) and plan.resolved.get("hit", true) != misses:
			return plan
	return {}


func _play(label: String, actor: String, action: String, target: String, cell: Vector2i, condition := "") -> void:
	var state := _snapshot(actor, action, target, cell, condition)
	var plan := _locked_plan(state, action, target, cell, condition == "miss")
	if plan.is_empty():
		_check(false, label + " no valid committed result")
		return
	var after := Combat.commit(state, plan.resolved)
	_hud._clear_selected_action_state()
	_hud._pending_actor_id = ""
	_hud._state = state
	_phase_label = ""
	_hud._refresh()
	await create_timer(0.32).timeout
	_observed.clear()
	_actor_signals.clear()
	_cue_finished = false
	_phase_label = label
	_phase_started = Time.get_ticks_usec()
	_watched = target if not target.is_empty() else "wisp"
	_watched_cell = cell
	_hud._current_preview = plan.resolved
	_hud._confirm_action()
	var frames := 0
	while _world.is_presenting() and frames < 250:
		frames += 1
		await process_frame
	_check(_cue_finished and not _world.is_presenting(), label + " finishes the queue")
	_check(_observed.size() == 4, label + " has preparation, release, impact and recovery")
	var initial_hp: int = state.units[_watched].hp
	var initial_tags: Array = Grid.cell_definition(state, cell).tags
	for row in _observed:
		var committed: bool = row.phase in [&"impact", &"recovery"]
		var hp: int = after.units[_watched].hp if committed else initial_hp
		var tags: Array = Grid.cell_definition(after, cell).tags if committed else initial_tags
		_check(row.hp == hp and row.tags == tags, label + " publishes actual state at contact " + str(row.phase))
	_check(_hud.state_snapshot().turn == state.turn + 1, label + " resolves once")
	if label == "01-sword":
		_check(plan.resolved.get("movementPath", []).size() > 1, "sword uses automatic approach")
		_check(_actor_signals.any(func(event: String): return event.begins_with("protagonist:impact:")), "sword uses the ACT impact marker")
	if label == "02-water":
		_check("mira:spell_released" in _actor_signals, "water uses the ACT staff release event")
	print("COMBAT_PRESENTATION_ACTION ", label, " path=", plan.resolved.get("movementPath", []), " ACT=", _actor_signals)
	if action == WATER_SHOT:
		_check(plan.resolved.get("mpCost", -1) == 0 and not plan.resolved.get("setStatuses", {}).has(target), "water basic has no MP and adds no Wet")
	if condition in ["guard", "miss", "immune"]:
		_check(plan.resolved.get("contactEvents", {}).get(target) == condition, label + " matches resolver contact")
	if action == "spark":
		_check(plan.resolved.get("conductionSources", {}).size() >= 2, "resolver records ally and enemy conduct endpoints")
	_phase_label = ""


func _observe_phase(phase: StringName, resolved: Dictionary) -> void:
	if _phase_label.is_empty():
		return
	var state := _world.projected_state()
	_observed.append({"phase": phase, "hp": state.units[_watched].hp, "tags": Grid.cell_definition(state, _watched_cell).tags})
	var label := _phase_label
	var elapsed_ms := (Time.get_ticks_usec() - _phase_started) / 1000.0
	print("COMBAT_PHASE ", label, " ", phase, " ms=", elapsed_ms, " contacts=", resolved.get("contactEvents", {}))
	if is_instance_valid(_world._effects):
		_world._effects.visible = _fx_visible
	if label in ["02-water", "03-arrow", "06-fire", "10-chain"]:
		_capture_phase.call_deferred(label, phase)


func _capture_phase(label: String, phase: StringName) -> void:
	if phase == &"release" and label in ["02-water", "03-arrow"]:
		await create_timer(0.09).timeout
	await RenderingServer.frame_post_draw
	_take_sample(label + "-" + String(phase))
	if _fx_visible and (label == "02-water" or phase in [&"release", &"impact"]):
		var path := _presentation_evidence.path_join(label + "-" + String(phase) + ".png")
		_check(root.get_texture().get_image().save_png(path) == OK, "capture " + path)


func _take_sample(label: String) -> void:
	var rid := root.get_viewport_rid()
	_samples.append({
		"phase": label,
		"fx_visible": _fx_visible,
		"cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
		"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
		"draw_calls": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, DRAWS),
	})


func _cancel_during_flight() -> void:
	var state := _snapshot("mira", WATER_SHOT, "wisp", Vector2i(4, 2))
	var plan := _locked_plan(state, WATER_SHOT, "wisp", Vector2i(4, 2), false)
	if plan.is_empty():
		_check(false, "cancel fixture")
		return
	_hud._state = state
	_hud._refresh()
	_hud._current_preview = plan.resolved
	_hud._confirm_action()
	_check(_world.is_presenting(), "cancellation begins in an active presentation")
	_hud.release_world_presentation()
	_hud._state = state
	_hud._refresh()
	await create_timer(0.85).timeout
	_check(not _world.is_presenting() and _world.projected_state() == state and _hud.state_snapshot() == state,
		"cancel discards cues and preserves the restored snapshot")


func _destroy_during_playback() -> void:
	var state := _snapshot("mira", WATER_SHOT, "wisp", Vector2i(4, 2))
	var plan := _locked_plan(state, WATER_SHOT, "wisp", Vector2i(4, 2), false)
	if plan.is_empty():
		_check(false, "teardown fixture")
		return
	_hud._state = state
	_hud._pending_actor_id = ""
	_hud._refresh()
	_hud._current_preview = plan.resolved
	_hud._confirm_action()
	await process_frame
	var holder: Node3D = _hero_models.mira
	_hero_models.erase("mira")
	holder.queue_free()
	await create_timer(0.06).timeout
	_check(_world.is_presenting(), "scene removal interrupts a pending cue with a freed actor")
	process_frame.disconnect(_position_gameplay_models)
	var scene_root := current_scene
	scene_root.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_valid(scene_root), "in-flight presentation tears down with the arena")
