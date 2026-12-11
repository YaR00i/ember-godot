extends "res://tools/test_dungeon_hud_trials.gd"
## Native Compass coverage through the actual island and dungeon encounter hosts.
## The reproducible staging cases rearrange fixture cells, never saved progress.

const CompassHud := preload("res://scripts/prototypes/ember_combat_compass.gd")
const Style := preload("res://scripts/prototypes/ember_combat_hud_trial.gd")
const ISLAND_HOST := "Map/Props/Enemy_13a4a812"

var _native_size := Vector2i(2560, 1440)
var _prefix := ""
var _measure := false
var _progress: EmberExploreState


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	create_timer(210.0, true).timeout.connect(func(): _check(false, "Compass scenario time limit"))
	if "--1080" in OS.get_cmdline_user_args():
		_native_size = Vector2i(1920, 1080)
	if "--hud-125" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = _native_size
	_measure = "--perf" in OS.get_cmdline_user_args()
	if _measure:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_prefix = "%d-%d-" % [_native_size.x, roundi(root.content_scale_factor * 100)]
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated party and saves"):
		return
	_progress.persistence_enabled = true
	change_scene_to_file(START)
	await scene_changed
	if not "--dungeon-only" in OS.get_cmdline_user_args():
		if not await _island():
			return
	_progress.save_autosave()
	var before := FileAccess.get_file_as_bytes(_progress.autosave_path())
	if not await _start_dungeon():
		return
	if not await _dungeon_cases():
		return
	if not await _win_and_return(_dungeon.hosts[_dungeon._fight_slots.find(1)], "dungeon"):
		return
	if not _check(_dungeon.cleared_count == 1 and FileAccess.get_file_as_bytes(_progress.autosave_path()) == before,
		"dungeon victory advances the run and preserves the story autosave"):
		return
	print("COMPASS PASS native=", DisplayServer.window_get_size(), " scale=", root.content_scale_factor,
		" renderer=", RenderingServer.get_current_rendering_method(), " output=", ProjectSettings.globalize_path(_directory))
	quit()


func _island() -> bool:
	var island := current_scene
	var host: Node = island.get_node(ISLAND_HOST)
	var actor := host.get_node("Actor") as EmberFieldEnemy
	for frame in range(780):
		if host.field_entry_ready():
			break
		await physics_frame
	if not _check(host.field_entry_ready(), "island is ready for its existing encounter"):
		return false
	var player := island.find_child("Player", true, false) as EmberPlayer
	if not _check(player != null, "island player exists"):
		return false
	var spawn_area := host.get_node("SpawnZone") as Area3D
	_place_island_player(player, spawn_area.global_position + Vector3.UP * 0.1)
	for frame in range(160):
		if actor.field_ready_for_battle() or host.battle != null:
			break
		await physics_frame
	if not _check(actor.field_ready_for_battle() or host.battle != null, "island player opens the existing enemy spawn zone"):
		return false
	if host.battle == null:
		_place_island_player(player, actor.global_position + Vector3.LEFT * 1.2)
		island._party_followers.reset_to_leader()
		await physics_frame
	if host.battle == null:
		var result: Error = host.engage("player", KAI)
		if not _check(result == OK, "start the real island host %s: %s" % [error_string(result), host.last_error]):
			return false
	if not await _attach(host):
		return false
	if not _check(_hud.find_child("CombatHudTrialPicker", true, false) == null, "story battle uses Compass and has no test picker"):
		return false
	await _capture(_prefix + "island-neutral")
	_hud._show_camera_overview()
	await create_timer(0.7).timeout
	await _capture(_prefix + "island-overview")
	return await _win_and_return(host, "island")



func _place_island_player(player: EmberPlayer, at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _start_dungeon() -> bool:
	await _escape()
	current_scene.find_child("ExploreMaps", true, false).pressed.emit()
	var picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in picker.item_count:
		if picker.get_item_metadata(index) == MapId:
			picker.select(index)
			picker.item_selected.emit(index)
			break
	var seed := current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit
	seed.text = "4"
	current_scene.find_child("ExploreDungeonStartSeed", true, false).pressed.emit()
	await scene_changed
	_dungeon = current_scene
	await physics_frame
	if not _check(_dungeon.run_seed == 4 and EmberMapTransition.has_dungeon_return(self), "real Esc menu starts seed 4"):
		return false
	var host: Node = _dungeon.hosts[_dungeon._fight_slots.find(1)]
	_place_for_field_contact(_dungeon, host)
	return await _attach(host)


func _attach(host: Node) -> bool:
	for frame in range(450):
		if host.battle != null and host.presentation_complete:
			break
		await physics_frame
	if not _check(host.battle != null and host.presentation_complete, "native battle ready: " + host.encounter_id):
		return false
	_hud = host.battle.get_node("CombatHUDLayer/CombatHUD")
	_world = host.battle.get_node("Arena")
	if _hud.deployment_snapshot().active:
		_hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
	await _settle()
	return _check(_hud._compass.is_visible_in_tree() and not _hud._timeline_panel.visible and not _hud._command_panel.visible,
		"Compass is the single normal 3D combat HUD")


func _dungeon_cases() -> bool:
	var original: Dictionary = _hud.state_snapshot()
	var picker := _hud.find_child("CombatHudTrialPicker", true, false) as OptionButton
	if not _check(picker.item_count == Style.LABELS.size() and picker.get_selected_id() == Style.Layout.REFINED
			and _hud._compass.art == CompassHud.Art.REFINED, "dungeon opens the refined Compass by default"):
		return false
	if not await _dungeon_wheel_zoom(original):
		return false
	picker.item_selected.emit(Style.Layout.BASELINE)
	await _settle()
	if not _check(_hud._timeline_panel.visible and not _hud._compass.visible and _hud.state_snapshot() == original,
			"baseline selection changes presentation only (old=%s compass=%s turn=%s/%s layout=%s presenting=%s)" % [
				_hud._timeline_panel.visible, _hud._compass.visible, original.turn, _hud._state.turn,
				_hud._hud_trial, _world.is_presenting()]):
		return false
	picker.item_selected.emit(Style.Layout.COMPASS)
	_case = _plan_fixture(original)
	if not _check(not _case.is_empty(), "fixture chooses valid attack, MOVE and leap locations"):
		return false
	await _reset_fixture()
	var compass: CompassHud = _hud._compass
	var party := compass.find_child("CompassParty", true, false) as HBoxContainer
	var timeline := compass.find_child("CompassTimeline", true, false) as HBoxContainer
	if not _check(party.get_child_count() == 2 and timeline.get_child_count() == 8 and _visible_in_bounds(party) and _visible_in_bounds(timeline), "two real cards and eight turns fit"):
		return false
	if not _check(not _hud._header_panel.visible or not _hud._header_panel.get_global_rect().intersects(timeline.get_global_rect()),
		"header controls do not cover the queue at this HUD scale"):
		return false
	var neutral: Dictionary = _hud.state_snapshot()
	if not await _default_walk_cases(neutral):
		return false
	if _measure:
		await _measure_comparison(picker)
	await _capture(_prefix + "dungeon-neutral-two")
	await _four_party(party)
	await _reset_fixture()
	var strike := _hud.find_child("CombatRadial_strike", true, false) as Button
	if not _check(_visible_in_bounds(strike) and strike._has_point(strike.size * 0.5), "strike petal has a clickable hit area"):
		return false
	await _click(strike.get_global_rect().get_center())
	await _hover_cell(_case.foe)
	if not _check(_hud._selected_action == "strike" and _hud._action_plan.ok and _hud._selected_target == _case.enemy, "mouse arms attack and aims on the field"):
		return false
	await _capture(_prefix + "dungeon-attack-mouse")
	await _joy(JOY_BUTTON_B)
	if not _check(_hud._field_walk_active() and _hud._selected_action.is_empty() and _hud._compass_device in ["xbox", "playstation"] and _hud.state_snapshot() == neutral,
		"B cancels aim to walking (walk=%s action=%s device=%s state=%s)" % [
			_hud._field_walk_active(), _hud._selected_action, _hud._compass_device, _hud.state_snapshot() == neutral]):
		return false
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	strike = _hud.find_child("CombatRadial_strike", true, false) as Button
	if not _check(strike.has_focus(), "RB and the D-pad reach the attack command"):
		return false
	await _joy(JOY_BUTTON_A)
	await _hover_cell(_case.foe)
	if not _check(_hud._selected_action == "strike" and _hud._action_plan.ok, "A selects the focused combat command"):
		return false
	await _capture(_prefix + "dungeon-gamepad")
	var details := compass.find_child("CompassDetails", true, false) as Button
	await _click(details.get_global_rect().get_center())
	if not _check(_hud._compass_details and not details.has_focus() and _hud._selected_action == "strike",
		"mouse details preserve the armed gamepad action and leave Accept available"):
		return false
	await _joy(JOY_BUTTON_START)
	if not _check(_hud._pause_overlay.visible, "Start still opens the battle pause for the gamepad"):
		return false
	await _joy(JOY_BUTTON_START)
	if not _check(not _hud._pause_overlay.visible and _hud._selected_action == "strike", "closing pause preserves the aim"):
		return false
	await _joy(JOY_BUTTON_B)
	await _hover_cell(_case.staged)
	await _capture(_prefix + "dungeon-move")
	await _click(_world.screen_position_for_cell(_case.staged))
	if not _check(_hud._manual_move_selected and _hud.state_snapshot() == neutral and "План" in compass._plan.text, "move remains staged"):
		return false
	await _key(KEY_1)
	var aim_range := _world.get_node("CombatOverlays3D/WorldCellEdges")
	var before_aim: Image = aim_range._cell_image.duplicate()
	await _hover_cell(_case.foe)
	var kept_range := 0
	for cell: Vector2i in _world._preview.get("castCells", []):
		if cell != _case.foe and cell != _case.staged and before_aim.get_pixelv(cell).a > 0.1 \
				and aim_range._cell_image.get_pixelv(cell).a > 0.1:
			kept_range += 1
	if not _check(kept_range > 0 and _hud.state_snapshot() == neutral,
			"the published attack range stays visible on other cells while aiming after MOVE"):
		return false
	await _capture(_prefix + "dungeon-staged-aim")
	await _joy(JOY_BUTTON_B)
	if not _check(_hud._field_walk_active() and _hud._pending_cell == _case.staged and _hud._selected_action.is_empty()
			and is_instance_valid(_world._action_ghost) and _world._action_ghost.visible, "aim cancellation restores walking and preserves the projection"):
		return false
	await _joy(JOY_BUTTON_Y)
	if not _check(_hud._radial_page == "compass" and _visible_in_bounds(_hud._command_drawer), "Y opens abilities and magic"):
		return false
	await _capture(_prefix + "dungeon-magic")
	var leap := _hud.find_child("CombatCommand_forge_leap", true, false) as Button
	leap.grab_focus()
	await _joy(JOY_BUTTON_A)
	await _hover_cell(_case.foe)
	if not _check(not _hud._action_plan.ok and compass._detail.text == _hud._action_plan.reason and _hud.state_snapshot() == neutral, "invalid target shares resolver reason and spends nothing"):
		return false
	await _capture(_prefix + "dungeon-invalid-landing")
	await _hover_cell(_case.landing)
	await _capture(_prefix + "dungeon-leap-after-move")
	if not await _confirm_leap("Compass"):
		return false
	await _capture(_prefix + "dungeon-next-actor")
	await _reset_fixture()
	if not await _reaction_and_heal():
		return false
	_hud._state = original
	_hud._clear_selected_action_state()
	_hud._radial_page = "root"
	_hud._pending_actor_id = ""
	_hud._manual_move_selected = false
	_hud._browsed_command_id = ""
	_hud._refresh()
	await _settle()
	return true


func _default_walk_cases(neutral: Dictionary) -> bool:
	var actor := _world.get_node("CombatActors3D").get_node("CombatUnit_" + KAI) as Node3D
	var origin := actor.global_position
	if not _check(_hud._field_walk_active() and _hud._radial_menu.visible
			and _world._preview.get("intentMode") == "move", "the turn offers walking and commands immediately"):
		return false
	await _click(_world.screen_position_for_cell(_case.foe))
	if not _check(not _hud._manual_move_selected and _hud.state_snapshot() == neutral, "an occupied cell cannot stage movement"):
		return false
	_hud._hover_cell = Combat.INVALID_CELL
	await _key(KEY_RIGHT)
	if not _check(_hud._hover_cell == _case.staged, "Right selects the adjacent cell while walking (cursor=%s, focus=%s)" % [
			_hud._hover_cell, root.gui_get_focus_owner()]):
		return false
	await _key(KEY_ENTER)
	actor = _world.get_node("CombatActors3D").get_node("CombatUnit_" + KAI) as Node3D
	if not _check(_hud._manual_move_selected and _hud._pending_cell == _case.staged
			and is_instance_valid(_world._action_ghost) and _world._action_ghost.visible
			and _world._action_ghost.position.is_equal_approx(_world._world_position(_case.staged, _world.UNIT_Y_OFFSET))
			and str(_world.projected_occupant_at(_case.staged)).is_empty()
			and actor.global_position.is_equal_approx(origin) and _hud.state_snapshot() == neutral,
			"arrows and Enter mark a plan while the hero stays put (plan=%s, cell=%s, visual=%s)" % [
				_hud._manual_move_selected, _hud._pending_cell, actor.global_position]):
		return false
	await _capture(_prefix + "dungeon-walk-planned")
	await _key(KEY_ESCAPE)
	if not _check(_hud._field_walk_active() and not _hud._manual_move_selected, "Esc removes the plan and keeps walking active"):
		return false
	await create_timer(0.20).timeout
	if not _check(not _world._action_ghost.visible, "full cancellation fades the projection"):
		return false
	var projection: Node3D = _world._action_ghost
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	await _joy(JOY_BUTTON_A)
	if not _check(_hud._manual_move_selected and _hud._pending_cell == _case.staged
			and _world._action_ghost == projection, "D-pad and A reuse the existing projection"):
		return false
	await _joy(JOY_BUTTON_B)
	await _joy(JOY_BUTTON_B)
	if not _check(not _hud._manual_move_selected and not _hud._pause_overlay.visible
			and _hud._selected_action.is_empty() and _hud.state_snapshot() == neutral, "B clears the plan and never arms a root attack"):
		return false
	await _key(KEY_TAB)
	if not _check(_hud._radial_has_focus(), "Tab moves keyboard focus to the commands"):
		return false
	await _key(KEY_ESCAPE)
	if not _check(_hud._field_walk_active() and not _hud._radial_has_focus(), "Esc returns focus to the field"):
		return false
	await _click(_world.screen_position_for_cell(_case.staged))
	await _key(KEY_G)
	await _settle()
	var after: Dictionary = _hud.state_snapshot()
	if not _check(after.units[KAI].cell == _case.staged and after.turn == neutral.turn + 1 and _world._action_ghost == null,
			"Guard walks the staged path and spends exactly one turn"):
		return false
	await _reset_fixture()
	return true


func _dungeon_wheel_zoom(original: Dictionary) -> bool:
	var rig := _world.get_node("CameraRig") as OrbitCamera
	await _key(KEY_HOME)
	await create_timer(rig.focus_smoothing_duration + 0.1).timeout
	var zoom_key := "orthographicSize" if rig.projection_mode == 0 else "distance"
	var overview: float = rig.view_snapshot()[zoom_key]
	var center_cell := Vector2i(original.grid.width / 2, original.grid.height / 2)
	var field_point: Vector2 = _world.screen_position_for_cell(center_cell)
	await _capture(_prefix + "dungeon-wheel-overview")
	for step in 3:
		await _wheel_at(MOUSE_BUTTON_WHEEL_UP, field_point)
	var closer: float = rig.view_snapshot()[zoom_key]
	if not _check(closer < overview and _hud.state_snapshot() == original, "wheel zooms in over the field without choosing a cell"):
		return false
	await _capture(_prefix + "dungeon-wheel-closer")
	await _wheel_at(MOUSE_BUTTON_WHEEL_DOWN, field_point)
	if not _check(float(rig.view_snapshot()[zoom_key]) > closer, "opposite wheel direction zooms out"):
		return false
	await _key(KEY_HOME)
	await create_timer(rig.focus_smoothing_duration + 0.1).timeout
	if not _check(is_equal_approx(float(rig.view_snapshot()[zoom_key]), overview), "Home restores the field overview"):
		return false
	await _key(KEY_2)
	await _settle()
	var scroll := _hud.find_child("CombatCommandDrawerScroll", true, false) as ScrollContainer
	if not _check(scroll.is_visible_in_tree() and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
			"the real ability list can scroll"):
		return false
	var initial_scroll := scroll.scroll_vertical
	scroll.scroll_vertical = 0
	var drawer_point := scroll.get_global_rect().get_center()
	await _wheel_at(MOUSE_BUTTON_WHEEL_DOWN, drawer_point)
	if not _check(scroll.scroll_vertical > 0, "the mouse wheel scrolls the ability list"):
		return false
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await _wheel_at(MOUSE_BUTTON_WHEEL_DOWN, drawer_point)
	if not _check(is_equal_approx(float(rig.view_snapshot()[zoom_key]), overview), "scrolling at the end of the ability list does not zoom"):
		return false
	scroll.scroll_vertical = initial_scroll
	await _key(KEY_ESCAPE)
	print("COMPASS WHEEL ", zoom_key, " overview=", overview, " closer=", closer)
	return _check(_hud.state_snapshot() == original, "wheel, Home and drawer keep the encounter state")


func _wheel_at(index: MouseButton, at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	await process_frame
	var wheel := InputEventMouseButton.new()
	wheel.position = at
	wheel.global_position = at
	wheel.button_index = index
	await _press(wheel)


func _measure_comparison(picker: OptionButton) -> void:
	for layout in [Style.Layout.BASELINE, Style.Layout.COMPASS]:
		picker.item_selected.emit(layout)
		await _settle()
		var sample: Array[float] = []
		var previous := Time.get_ticks_usec()
		for frame in range(150):
			await process_frame
			var now := Time.get_ticks_usec()
			sample.append((now - previous) / 1000.0)
			previous = now
		sample.sort()
		print("COMPASS FRAME ", Style.LABELS[layout], " n=", sample.size(), " p50_ms=", sample[75], " p95_ms=", sample[142], " max_ms=", sample.back())


func _four_party(party: HBoxContainer) -> void:
	var fixture: Dictionary = _hud.state_snapshot()
	var extra := Combat.initial_state(4, PackedStringArray(["orik", "sena"]))
	for id in ["orik", "sena"]:
		fixture.units[id] = extra.units[id]
		fixture.units[id].cell = _case.landing + (Vector2i.UP if id == "orik" else Vector2i.DOWN)
		fixture.units[id].nextAt = 260.0
	fixture.units.sena.hp = 0
	_hud._state = fixture
	_hud._refresh(false)
	await _settle()
	if _check(party.get_child_count() == 4 and _visible_in_bounds(party)
		and "Без сознания" in party.get_node("CompassAlly_sena/Statuses").text,
		"four canonical hero records and unconscious state fit in the persistent rail"):
		await _capture(_prefix + "dungeon-four-fixture")


func _reaction_and_heal() -> bool:
	var state: Dictionary = _hud.state_snapshot()
	state.units[KAI].mp = 0
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _key(KEY_2)
	var costly := _hud.find_child("CombatCommand_kindle", true, false) as Button
	if not _check(costly != null and "MP" in costly.tooltip_text, "unavailable ability shows the real resource requirement"):
		return false
	costly.grab_focus()
	await process_frame
	if not _check(costly.has_focus() and "MP" in _hud._compass._detail.text, "unavailable ability can be inspected with a controller"):
		return false
	await _key(KEY_ENTER)
	if not _check(_hud._selected_action.is_empty() and _hud.state_snapshot() == state,
			"an unavailable ability cannot spend MP or enter targeting"):
		return false
	await _capture(_prefix + "dungeon-disabled-mp")
	await _reset_fixture()
	state = _hud.state_snapshot()
	state.grid.cells[Grid.cell_key(_case.staged)].tags = ["oil"]
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _key(KEY_2)
	var flame := _hud.find_child("CombatCommand_kindle", true, false) as Button
	if not _check(flame != null and not flame.disabled, "actual Kai fire magic is available"):
		return false
	await _click(flame.get_global_rect().get_center())
	await _hover_cell(_case.staged)
	if not _check("ignite_oil" in _hud._action_plan.get("elementalIntent", {}).get("kinds", []), "reaction preview comes from real ActionPlan"):
		return false
	await _capture(_prefix + "dungeon-reaction")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _reset_fixture()
	state = _hud.state_snapshot()
	state.units[MIRA].nextAt = -10.0
	state.units[MIRA].cell = _case.staged
	state.units[KAI].hp = 3
	state = Combat.with_inventory(state, {"herb": 1}, EmberItemCatalog.definitions())
	var heal_plan := Grid.action_plan(state, "mira_mend", state.units[KAI].cell)
	if not _check(heal_plan.ok, "the fixture puts the wounded ally within legal healing range: " + str(heal_plan.get("reason", ""))):
		return false
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _joy(JOY_BUTTON_X)
	if not _check(_hud._radial_page == "item" and _hud.find_child("CombatCommand_item_herb", true, false) != null, "X opens the actual inventory commands"):
		return false
	await _capture(_prefix + "dungeon-items")
	await _joy(JOY_BUTTON_B)
	await _key(KEY_2)
	var mend := _hud.find_child("CombatCommand_mira_mend", true, false) as Button
	if not _check(mend != null and not mend.disabled, "Mira's real heal is enabled for wounded Kai"):
		return false
	var scroll := _hud.find_child("CombatCommandDrawerScroll", true, false) as ScrollContainer
	scroll.ensure_control_visible(mend)
	await process_frame
	await _click(mend.get_global_rect().get_center())
	var ally := _hud._compass.find_child("CompassAlly_protagonist", true, false) as Button
	ally.grab_focus()
	await process_frame
	if not _check(_hud._selected_target == KAI and _hud._action_plan.ok,
			"the party card aims the same ActionPlan as the field (action=%s target=%s reason=%s)" % [
				_hud._selected_action, _hud._selected_target, _hud._action_plan.get("reason", "")]):
		return false
	await _capture(_prefix + "dungeon-heal-card")
	await _click(ally.get_global_rect().get_center())
	await _settle()
	var after: Dictionary = _hud.state_snapshot()
	if not _check(after.units[KAI].hp > 3 and after.units[MIRA].mp == state.units[MIRA].mp - 10,
			"clicking Kai's party card heals through the shared command with one MP spend"):
		return false
	await _key(KEY_QUOTELEFT)
	if not _check(root.gui_get_focus_owner() == _hud._console_input, "console opens without activating a Compass command"):
		return false
	await _joy(JOY_BUTTON_B)
	return _check(not _hud._console_panel.visible and not _hud._console_input.has_focus(), "B closes console and restores battle input")


func _settle() -> void:
	var started := Time.get_ticks_msec()
	for frame in range(1200):
		await process_frame
		if Time.get_ticks_msec() - started >= 180 and not _world.is_presenting() and not _world.has_queued_action_animations():
			return


func _win_and_return(host: Node, label: String) -> bool:
	for step in range(32):
		if Combat.outcome(_hud._state) != "active":
			break
		var state: Dictionary = _hud.state_snapshot()
		var actor := Combat.current_unit_id(state)
		var commands := Combat.command_ids_for_current_actor(state, false)
		var action := ""
		var target := ""
		var score := 0
		for command_id in commands:
			for id in Grid.approach_target_ids(state, command_id):
				var preview := Grid.approach_command_preview(state, command_id, id)
				var damage := int(preview.get("damage", {}).get(id, 0))
				if preview.get("ok", false) and state.units[id].team == "enemy" and damage > score:
					score = damage
					action = command_id
					target = id
		if action.is_empty():
			var basic := str(commands[0])
			for id in Grid.approach_target_ids(state, basic):
				if state.units[id].team == "enemy":
					action = basic
					target = id
					break
		if action.is_empty():
			var cells: Array[Vector2i] = []
			for unit in state.units.values():
				if unit.team == "enemy" and unit.hp > 0:
					cells.append(unit.cell)
			var stop := _closer_position(state, cells)
			if stop != Combat.INVALID_CELL:
				_hud._toggle_move_mode()
				_hud._on_grid_cell_chosen(stop, "")
			await _key(KEY_G)
			action = "move/defend"
		else:
			_hud._select_action(action)
			_hud._compass_unit_activated(target)
		await _settle()
		if not _check(_hud._state.turn > state.turn, label + " spends a turn using " + action):
			return false
		print("COMPASS combat ", label, " step=", step, " actor=", actor, " action=", action, " result=", Combat.outcome(_hud._state))
	if not _check(Combat.outcome(_hud._state) == "victory", label + " full resolver combat won"):
		return false
	var finish := _hud.find_child("CombatResultContinue", true, false) as Button
	if not _check(finish == null or not finish.is_visible_in_tree(), label + " needs no victory confirmation"):
		return false
	var player := current_scene.get("_player") as EmberPlayer
	for frame in range(300):
		if host.battle == null and player.can_process():
			break
		await physics_frame
	await _capture(_prefix + label + "-victory")
	return _check(host.battle == null and player.can_process() and not _progress.combat_party_locked,
		label + " victory returns to exploration")


func _closer_position(state: Dictionary, enemies: Array[Vector2i]) -> Vector2i:
	var origin: Vector2i = state.units[Combat.current_unit_id(state)].cell
	var stop := Combat.INVALID_CELL
	var score := INF
	var context := Grid.action_plan_context(state, "__move")
	for cell: Vector2i in context.movementField.costs:
		if cell == origin:
			continue
		var plan := Grid.action_plan(state, "__move", cell, Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", context)
		if not plan.ok:
			continue
		for foe in enemies:
			var delta: Vector2i = plan.destination - foe
			var distance := absf(delta.x) + absf(delta.y) + float(plan.movementCost) * 0.04
			if distance < score:
				score = distance
				stop = plan.destination
	return stop
