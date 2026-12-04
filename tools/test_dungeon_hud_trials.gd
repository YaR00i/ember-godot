extends "res://tools/test_dungeon_integration.gd"
## Native input and matched screenshots from one live seed-4 encounter.

const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const KAI := "protagonist"
const MIRA := "mira"
const START := "res://scenes/ember_village_island/ember_village_island.tscn"
const REPORT := ["baseline", "side", "strip"]

var _hud: Control
var _world: Node3D
var _dungeon: Node3D
var _case := {}
var _scale := "100"


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	create_timer(160.0, true).timeout.connect(func(): _check(false, "HUD comparison timed out"))
	root.size = Vector2i(2560, 1440)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if "--hud-125" in OS.get_cmdline_user_args():
		root.content_scale_factor = 1.25
		_scale = "125"
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "HUD probe uses isolated saves"):
		return
	progress.persistence_enabled = true
	change_scene_to_file(START)
	await scene_changed
	await physics_frame
	progress.save_autosave()
	var story := FileAccess.get_file_as_bytes(progress.autosave_path())
	if not _check(current_scene.find_child("CombatHudTrialPicker", true, false) == null and not story.is_empty(), "story starts without test tools"):
		return
	await _capture_layer_hidden(current_scene.get_node("CanvasLayer"), "source-exploration")
	var pad_b := InputEventJoypadButton.new()
	pad_b.button_index = JOY_BUTTON_B
	var cancel_was_mapped := InputMap.event_is_action(pad_b, "ui_cancel")
	await _escape()
	current_scene.find_child("ExploreMaps", true, false).pressed.emit()
	var map_picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in map_picker.item_count:
		if map_picker.get_item_metadata(index) == MapId:
			map_picker.select(index)
			map_picker.item_selected.emit(index)
			break
	var seed := current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit
	seed.text = "4"
	current_scene.find_child("ExploreDungeonStartSeed", true, false).pressed.emit()
	await scene_changed
	_dungeon = current_scene
	await physics_frame
	if not _check(_dungeon.run_seed == 4 and EmberMapTransition.has_dungeon_return(self), "real Esc menu starts seed 4"):
		return
	await _capture_layer_hidden(_dungeon.get_node("CanvasLayer"), "source-dungeon")
	progress.apply_combat_result({"units": {KAI: {"hp": 2, "mp": 1}}}, false)
	var heal_button := _button_caption(_dungeon, "Восстановить HP / MP отряда")
	if not _check(heal_button != null, "exploration HP/MP control is available in test run"):
		return
	heal_button.pressed.emit()
	var member := progress.party_member_view(KAI)
	if not _check(member.hp == member.maxHp and member.mp == member.maxMp, "exploration restock uses party owner"):
		return
	var host: Node = _dungeon.hosts[_dungeon._fight_slots.find(1)]
	_place_for_field_contact(_dungeon, host)
	for frame in range(420):
		if host.battle != null and host.presentation_complete:
			break
		await physics_frame
	if not _check(host.battle != null and host.presentation_complete, "entered the real field encounter"):
		return
	_hud = host.battle.get_node("CombatHUDLayer/CombatHUD")
	_world = host.battle.get_node("Arena")
	if _hud.deployment_snapshot().active:
		_hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
	await _settle()
	var picker := _hud.find_child("CombatHudTrialPicker", true, false) as OptionButton
	if not _check(picker != null and picker.item_count == preload("res://scripts/prototypes/ember_combat_hud_trial.gd").LABELS.size(), "baseline and previous trials remain accessible beside Compass"):
		return
	_case = _plan_fixture(_hud.state_snapshot())
	if not _check(not _case.is_empty(), "combat geometry admits the matched comparison"):
		return
	for variant in REPORT.size():
		picker.item_selected.emit(variant)
		if not await _compare(variant):
			return
	if not await _check_tools(progress, story):
		return
	await _capture_sources(host, progress)
	if not _check(InputMap.event_is_action(pad_b, "ui_cancel") == cancel_was_mapped, "temporary gamepad bindings removed on return to exploration"):
		return
	print("DUNGEON HUD PASS scale=", root.content_scale_factor, " native=", DisplayServer.window_get_size(),
		" scene=", host.encounter_id, " origin=", _case.origin, " staged=", _case.staged, " landing=", _case.landing,
		" output=", ProjectSettings.globalize_path(_directory))
	quit(0)


func _compare(variant: int) -> bool:
	await _reset_fixture()
	var baseline := variant == 0
	var tag := "%s-%s-" % [_scale, REPORT[variant]]
	var context := _hud.find_child("CombatTrialContext", true, false) as Control
	var queue := _hud.find_child("CombatTimelinePanel", true, false) as Control
	if not _check(context.visible != baseline and queue.visible and _hud._ability_info_panel.visible == baseline
			and _hud._command_panel.visible == baseline, "one context panel and shared queue for " + tag):
		return false
	if not _check(_visible_in_bounds(queue) and _visible_in_bounds(_hud._console_input)
			and (baseline or _visible_in_bounds(context)), "context, queue and console inside the viewport " + tag):
		return false
	for control in _hud._radial_menu.get_children():
		if control is Button and control.visible and not _check(_visible_in_bounds(control), "command inside viewport " + str(control.name)):
			return false
	await _capture(tag + "01-commands")
	if baseline:
		await _capture_layer_hidden(_hud.get_parent(), "source-battle")
	var strike := _hud.find_child("CombatRadial_strike", true, false) as Button
	await _click(strike.get_global_rect().get_center())
	if not _check(_hud._selected_action == "strike", "mouse opens the normal strike " + tag):
		return false
	await _hover_cell(_case.foe)
	var current: Dictionary = _hud.state_snapshot()
	if not _check(_hud._action_plan.ok and _hud._selected_target == _case.enemy, "mouse aims at the actual enemy " + tag):
		return false
	await _capture(tag + "02-target")
	await _joy(JOY_BUTTON_B)
	if not _check(_hud._selected_action.is_empty() and _hud.state_snapshot() == current, "gamepad cancels aim without committing " + tag):
		return false
	await _key(KEY_M)
	await _click(_world.screen_position_for_cell(_case.staged))
	await _settle()
	if not _check(_hud._manual_move_selected and _hud._pending_cell == _case.staged and _hud.state_snapshot() == current,
			"M changes only the previewed position " + tag):
		return false
	await _key(KEY_1)
	await _hover_cell(_case.foe)
	if not _check(not _world._preview.has("approachPath") and (baseline or "План MOVE" in context.find_child("CombatTrialPlan", true, false).text),
			"aim does not duplicate the staged route and marks it as a plan " + tag):
		return false
	await _capture(tag + "03-staged")
	if baseline:
		await _capture_layer_hidden(_hud.get_parent(), "source-aim")
	await _key(KEY_ESCAPE)
	if not _check(_hud._selected_action.is_empty() and _hud._pending_cell == _case.staged and _hud.state_snapshot() == current,
			"keyboard cancel returns to command focus and keeps the separate plan " + tag):
		return false
	await _capture(tag + "03b-cancel")
	if not await _open_leap():
		return false
	await _hover_cell(_case.foe)
	var refusal := str(_hud._action_plan.get("reason", ""))
	if not _check(not _hud._action_plan.ok and not refusal.is_empty()
			and (baseline or context.find_child("CombatTrialDetail", true, false).text == refusal), "invalid landing has a reason " + tag):
		return false
	await _capture(tag + "04-blocked")
	await _click(_world.screen_position_for_cell(_case.foe))
	if not _check(_hud.state_snapshot() == current, "invalid click spends nothing " + tag):
		return false
	await _hover_cell(_case.landing)
	await _capture(tag + "05-leap-after-M")
	if baseline:
		await _capture_layer_hidden(_hud.get_parent(), "source-leap")
	if not await _confirm_leap(tag):
		return false
	await _reset_fixture()
	if not await _open_leap():
		return false
	# Both cells are in the same row. The second directional input is D-pad.
	await _hover_cell(_case.staged)
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	if not _check(_hud._hover_cell == _case.landing, "D-pad moves the target cursor in the real field " + tag):
		return false
	await _capture(tag + "06-leap-now")
	return await _confirm_leap(tag)


func _plan_fixture(source: Dictionary) -> Dictionary:
	var template := source.duplicate(true)
	var enemies: Array[String] = []
	for id: String in template.units:
		template.units[id].nextAt = 50.0 if id == MIRA else 180.0
		if template.units[id].team == "enemy":
			enemies.append(id)
	template.units[KAI].nextAt = 0.0
	template.units[KAI].mp = template.units[KAI].maxMp
	var grid: Dictionary = template.grid
	var floor: Array[Vector2i] = []
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			var tile := Grid.cell_definition(template, cell)
			if not tile.get("blocked", false) and not Grid.is_focus_cell(template, cell):
				floor.append(cell)
	var midpoint := Vector2(grid.width, grid.height) * 0.5
	floor.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_squared_to(midpoint) < Vector2(b).distance_squared_to(midpoint))
	for origin in floor:
		var staged := origin + Vector2i.RIGHT
		var landing := staged + Vector2i.RIGHT
		var foe := origin + Vector2i.DOWN
		if not [staged, landing, foe].all(func(cell: Vector2i) -> bool: return cell in floor):
			continue
		var state := template.duplicate(true)
		state.units[KAI].cell = origin
		state.units[enemies[0]].cell = foe
		var reserved := [origin, staged, landing, foe]
		var other_cells := floor.filter(func(cell: Vector2i) -> bool: return cell not in reserved)
		for id: String in [MIRA] + enemies.slice(1):
			state.units[id].cell = other_cells.pop_back()
		if not Grid.action_plan(state, "__move", staged).ok:
			continue
		if not Grid.action_plan(state, "strike", foe).ok or not Grid.action_plan(state, "forge_leap", landing).ok:
			continue
		return {"state": state, "origin": origin, "staged": staged, "landing": landing, "foe": foe, "enemy": enemies[0]}
	return {}


func _reset_fixture() -> void:
	_hud._state = _case.state.duplicate(true)
	_hud._clear_selected_action_state()
	_hud._pending_actor_id = ""
	_hud._manual_move_selected = false
	_hud._move_mode = false
	_hud._radial_page = "root"
	_hud._browsed_command_id = ""
	_hud._refresh()
	await _settle()


func _open_leap() -> bool:
	var skills := _hud.find_child("CombatRadial_skills", true, false) as Button
	if not _check(skills != null and skills.is_visible_in_tree(), "skill category has focusable entry"):
		return false
	skills.grab_focus()
	await _joy(JOY_BUTTON_A)
	var leap := _hud.find_child("CombatCommand_forge_leap", true, false) as Button
	if not _check(leap != null and leap.is_visible_in_tree() and not leap.disabled, "gamepad opens skill list and published leap"):
		return false
	leap.grab_focus()
	await _joy(JOY_BUTTON_A)
	return _check(_hud._selected_action == "forge_leap", "gamepad arms mobility skill")


func _confirm_leap(tag: String) -> bool:
	var before: Dictionary = _hud.state_snapshot()
	var preview: Dictionary = _hud._current_preview
	if not _check(preview.get("ok", false) and _world._preview.get("specialDestination") == _case.landing,
			"valid mobility preview " + tag):
		return false
	await _joy(JOY_BUTTON_A)
	await _settle()
	var after: Dictionary = _hud.state_snapshot()
	return _check(after == Combat.commit(before, preview) and after.units[KAI].cell == _case.landing
			and after.units[KAI].mp == before.units[KAI].mp - 5, "leap commits the preview and pays once " + tag)


func _check_tools(progress: EmberExploreState, story: PackedByteArray) -> bool:
	await _reset_fixture()
	var starting: Dictionary = _hud.state_snapshot()
	await _key(KEY_QUOTELEFT)
	if not _check(root.gui_get_focus_owner() == _hud._console_input, "console shortcut still focuses the shared input"):
		return false
	_hud._console_input.text_submitted.emit("run")
	if not _check("Сид 4" in _hud._console_messages.back(), "console reports the real seed and encounter"):
		return false
	await _key(KEY_ESCAPE)
	if not _check(_hud._radial_menu.is_ancestor_of(root.gui_get_focus_owner()), "console Esc restores command focus"):
		return false
	_hud._state.units[KAI].hp = 3
	_hud._state.units[KAI].mp = 2
	_hud._refresh()
	_hud._open_pause_menu()
	_hud.find_child("CombatTrialRestoreVitals", true, false).pressed.emit()
	if not _check(_hud._state.units[KAI].hp == starting.units[KAI].maxHp
			and _hud._state.units[KAI].mp == starting.units[KAI].maxMp, "battle restore uses actual maximum HP/MP"):
		return false
	_hud._open_pause_menu()
	_hud.find_child("CombatPauseRetry", true, false).pressed.emit()
	await _settle()
	if not _check(_hud.state_snapshot().rngSeed == starting.rngSeed and _hud._state.turn == starting.turn
			and _dungeon.cleared_count == 0 and FileAccess.get_file_as_bytes(progress.autosave_path()) == story,
			"retry uses the encounter seed without progression or story writes"):
		return false
	return true


func _visible_in_bounds(control: Control) -> bool:
	return control.is_visible_in_tree() and root.get_visible_rect().grow(2.0).encloses(control.get_global_rect())


func _capture_layer_hidden(layer: CanvasLayer, label: String) -> void:
	var visible := layer.visible
	layer.hide()
	await _capture(_scale + "-" + label)
	layer.visible = visible


func _capture_sources(host: Node, progress: EmberExploreState) -> void:
	var roster: Array[Dictionary] = []
	for id in ["protagonist", "mira", "orik", "sena"]:
		var member := progress.party_member_view(id)
		member["id"] = id
		member["active"] = id in progress.active_hero_ids
		roster.append(member)
	var outcome: Dictionary = _hud.state_snapshot()
	for unit: Dictionary in outcome.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	var definition := host.encounter_definition() as EmberEncounterResource
	var receipt := EmberCombatResult.build(definition, outcome, "victory")
	var file := FileAccess.open(_directory.path_join("source-data.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"party": roster, "inventory": progress.inventory_view_for_member(KAI),
		"battle": _case.state, "queue": Combat.timeline(_case.state, 8),
		"receipt": receipt, "seed": _dungeon.run_seed, "encounter": definition.encounter_id,
	}, "  "))
	file.close()
	for unit: Dictionary in _hud._state.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	_hud._refresh()
	for frame in range(240):
		await physics_frame
		if host.battle == null and _dungeon._player.can_process():
			break
	await _capture_layer_hidden(_dungeon.get_node("CanvasLayer"), "source-victory")


func _button_caption(node: Node, caption: String) -> Button:
	for child in node.find_children("*", "Button", true, false):
		if child.text == caption:
			return child
	return null


func _hover_cell(cell: Vector2i) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _world.screen_position_for_cell(cell)
	motion.global_position = motion.position
	root.push_input(motion, true)
	await process_frame


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	await _press(event)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	await _press(event)


func _joy(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	await _press(event)


func _press(event: InputEvent) -> void:
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	var released := event.duplicate() as InputEvent
	released.pressed = false
	root.push_input(released, true)
	await process_frame


func _settle() -> void:
	for frame in range(210):
		await process_frame
		if frame >= 16 and not _world.is_presenting():
			return
