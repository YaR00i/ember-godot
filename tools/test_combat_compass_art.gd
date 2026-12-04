extends "res://tools/test_combat_compass.gd"
## Matched native frames of one live encounter, using the existing Compass input harness.

const PROFILES := [Style.Layout.FAITHFUL, Style.Layout.AIRY]

var _island_capture := false
var _polished := "--polished" in OS.get_cmdline_user_args()
var _refined := "--refined" in OS.get_cmdline_user_args()
var _command_dock := "--command-dock" in OS.get_cmdline_user_args()
var _dock_baseline := "--dock-baseline" in OS.get_cmdline_user_args()
var _recording := false
var _record_index := 0


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		var fence := InputFence.new()
		fence.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(fence)
		scene_changed.connect(func(): root.move_child(fence, -1))
	await super._run()


func _escape() -> void:
	await _key(KEY_ESCAPE)


func _press(event: InputEvent) -> void:
	event.set_meta("compass_probe", true)
	await super._press(event)


func _joy(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 31
	event.button_index = index
	await _press(event)


func _hover_cell(cell: Vector2i) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _world.screen_position_for_cell(cell)
	motion.global_position = motion.position
	motion.set_meta("compass_probe", true)
	root.push_input(motion, true)
	await process_frame


class InputFence extends Node:
	func _input(event: InputEvent) -> void:
		if not event.has_meta("compass_probe"):
			get_viewport().set_input_as_handled()


func _island() -> bool:
	_island_capture = true
	var result := await super._island()
	_island_capture = false
	return result


func _attach(host: Node) -> bool:
	if not await super._attach(host):
		return false
	if not _island_capture:
		return true
	var picker := _hud.find_child("CombatCompassAppearancePicker", true, false) as OptionButton
	var original: Dictionary = _hud.state_snapshot()
	for layout in _comparison_profiles():
		if not await _pick_layout(picker, layout):
			return false
		var tag := _prefix + _tag(layout) + "-island"
		await _capture(tag + "-light")
		if not _check(_hud.state_snapshot() == original, "island art switch preserves the encounter"):
			return false
	return true


func _dungeon_cases() -> bool:
	var original: Dictionary = _hud.state_snapshot()
	var picker := _hud.find_child("CombatHudTrialPicker", true, false) as OptionButton
	if not _check(picker.item_count == Style.LABELS.size() and not picker.is_visible_in_tree() and not _hud._camera_menu.is_visible_in_tree(),
			"the pause contains the layouts and camera controls"):
		return false
	if _command_dock:
		return await _command_dock_case(picker, original)
	if _refined and not _check(picker.get_selected_id() == Style.Layout.POLISHED, "the previous Compass remains the default in a new run"):
		return false
	if _polished:
		var room_labels := get_nodes_in_group("ember_battle_redundant_labels")
		if not _check(not room_labels.is_empty() and room_labels.all(func(label: Label3D): return not label.visible),
				"the field encounter hides duplicate room names while fighting"):
			return false
	_case = _plan_fixture(original)
	if not _check(not _case.is_empty(), "the live geometry offers a matched comparison"):
		return false
	await _reset_fixture()
	# Keep the arena camera itself stable while switching artwork.
	var camera := root.get_camera_3d()
	var comparison_camera := camera.global_transform
	var matched_state: Dictionary = _hud.state_snapshot()
	for layout in _comparison_profiles():
		if not await _pick_layout(picker, layout):
			return false
		await _key(KEY_F2)
		if not _check(camera.global_transform.is_equal_approx(comparison_camera)
				and _hud.state_snapshot() == matched_state, "A/B kept the exact combat state and camera"):
			return false
		var tag := _prefix + _tag(layout)
		await _capture(tag + "-01-neutral-two")
		if _measure:
			await _sample_frames(tag + "-neutral")
	if _measure:
		if not await _pick_layout(picker, Style.Layout.COMPASS):
			return false
		await _key(KEY_M)
		await _hover_cell(_case.landing)
		await _sample_frames(_prefix + "original-move")
		await _key(KEY_ESCAPE)
	var paired_profiles: Array = _comparison_profiles() if _polished or _refined else PROFILES
	for layout in paired_profiles:
		if not await _pick_layout(picker, layout):
			return false
		await _reset_fixture()
		if not await _art_cases(_prefix + _tag(layout), picker):
			return false
	if _polished and not await _compare_camera(comparison_camera):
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


func _comparison_profiles() -> Array:
	if _refined:
		return [Style.Layout.POLISHED, Style.Layout.REFINED]
	return [Style.Layout.FAITHFUL, Style.Layout.POLISHED] if _polished else [Style.Layout.COMPASS] + PROFILES


func _win_and_return(host: Node, label: String) -> bool:
	if not await super._win_and_return(host, label):
		return false
	if not _polished or label != "dungeon":
		return true
	return _check(get_nodes_in_group("ember_battle_redundant_labels").all(func(room: Label3D): return room.visible),
		"the room names return during exploration")


func _compare_camera(original: Transform3D) -> bool:
	await _clear_comparison_inspector()
	var camera := root.get_camera_3d()
	var rig := _world.get_node("CameraRig")
	var state: Dictionary = _hud.state_snapshot()
	var wide: Dictionary = rig.view_snapshot()
	await _capture(_prefix + "camera-A-overview")
	_hud._camera_menu.get_popup().id_pressed.emit(_hud.CAMERA_MENU_CLOSE_FIELD)
	await _settle()
	var close: Dictionary = rig.view_snapshot()
	var visible_rect := root.get_visible_rect().grow(-20)
	for id in _world._unit_roots:
		var actor: Node3D = _world._unit_roots[id]
		if not _check(visible_rect.has_point(camera.unproject_position(actor.global_position)), "closer framing keeps actor %s visible" % id):
			return false
	for cell in [Vector2i.ZERO, Vector2i(state.grid.width - 1, 0), Vector2i(0, state.grid.height - 1), Vector2i(state.grid.width - 1, state.grid.height - 1)]:
		if not _check(visible_rect.has_point(_world.screen_position_for_cell(cell)), "closer framing keeps grid corner %s visible" % str(cell)):
			return false
	var zoom_key := "orthographicSize" if close.projectionMode == 0 else "distance"
	print("COMPASS CLOSEUP ", zoom_key, " wide=", wide[zoom_key], " close=", close[zoom_key])
	if not _check(close[zoom_key] < wide[zoom_key] and _hud.state_snapshot() == state, "closer framing reduces the shot distance without changing encounter state"):
		return false
	await _capture(_prefix + "camera-B-adaptive")
	_hud._camera_menu.get_popup().id_pressed.emit(_hud.CAMERA_MENU_CLOSE_FIELD)
	await _settle()
	return _check(camera.global_transform.is_equal_approx(original) and rig.view_snapshot() == wide,
		"returning to the previous framing restores the matched transform")


func _clear_comparison_inspector() -> void:
	_hud._compass_inspected = ""
	_hud._hovered_unit_id = ""
	_hud._refresh_compass_inspector()
	_hud._compass._toast.hide()
	await create_timer(0.2).timeout


func _pick_layout(picker: OptionButton, layout: int) -> bool:
	var index := picker.get_item_index(layout)
	_hud._open_pause_menu()
	await process_frame
	picker.select(index)
	picker.item_selected.emit(index)
	await process_frame
	_hud._close_pause_menu()
	await _settle()
	return _check(_hud._hud_trial == layout, "the pause selected layout %d; current %d; presented=%s" % [layout, _hud._hud_trial, _world.is_presenting()])


func _tag(layout: int) -> String:
	match layout:
		Style.Layout.FAITHFUL: return "A-faithful"
		Style.Layout.AIRY: return "B-airy"
		Style.Layout.POLISHED: return "B-polished"
		Style.Layout.REFINED: return "C-refined"
	return "original"


func _art_cases(tag: String, picker: OptionButton) -> bool:
	var compass: CompassHud = _hud._compass
	var party := compass.find_child("CompassParty", true, false) as HBoxContainer
	var timeline := compass.find_child("CompassTimeline", true, false) as HBoxContainer
	if not _check(_visible_in_bounds(party) and _visible_in_bounds(timeline) and _visible_in_bounds(compass._art_footer),
			"party, initiative and legend fit at this scale"):
		return false
	if _hud._hud_trial >= Style.Layout.POLISHED:
		var title := compass._heading.text
		compass._heading.text = "Длинное название встречи возле западного крыла Панцирного прохода"
		compass.fit()
		if not _check(compass._heading.get_global_rect().end.x < timeline.position.x, "long encounter title ends before initiative"):
			return false
		compass._heading.text = title
		var petal := _hud.find_child("CombatRadial_strike", true, false) as CompassHud.Petal
		var native_rose := petal != null and petal.has_method("command_bounds") and bool(petal.get("joined"))
		if not _check(petal != null and petal.skin != null and petal.skin.get_width() >= 512
				and (native_rose or (_hud._compass_rose.texture != null and _hud._compass_rose.texture.get_width() >= 256)),
				"full-size art textures loaded in the native Godot controls"):
			return false
	if not await _four_fixture(party, tag):
		return false
	await _reset_fixture()
	var neutral: Dictionary = _hud.state_snapshot()
	if _refined:
		if not _check(_hud._field_walk_active(), "walking is offered before any M press"):
			return false
	else:
		await _key(KEY_M)
	await create_timer(0.18).timeout
	await _capture(tag + "-03-movement-range")
	await _hover_cell(_case.landing)
	await create_timer(0.18).timeout
	if not _check(_hud._action_plan.ok and _world._preview.get("approachPath", []).size() >= 2
			and _world.find_child("CombatStopGlyph", true, false) != null,
			"the physical MOVE route ends in a live marker"):
		return false
	await _capture(tag + "-04-route-and-stop")
	if _measure:
		await _sample_frames(tag + "-move")
	await _click(_world.screen_position_for_cell(_case.staged))
	if not _check(_hud._manual_move_selected and _hud.state_snapshot() == neutral and "План" in compass._plan.text,
			"art leaves the staged position uncommitted"):
		return false
	await _capture(tag + "-05-staged")
	if _hud._hud_trial == Style.Layout.REFINED:
		await _key(KEY_TAB)
		var focused := root.gui_get_focus_owner() as CompassHud.Petal
		if not _check(focused != null and focused.has_focus() and _hud._radial_has_focus(),
				"keyboard Tab visibly focuses the fixed command dock"):
			return false
		await _capture(tag + "-16-keyboard-focus")
		await _joy(JOY_BUTTON_B)
		if not _check(_hud._field_walk_active() and _hud._manual_move_selected and _hud.state_snapshot() == neutral,
				"B returns to the field with the staged route and state intact"):
			return false
		await _joy(JOY_BUTTON_RIGHT_SHOULDER)
		focused = root.gui_get_focus_owner() as CompassHud.Petal
		if not _check(focused != null and focused.has_focus() and _hud._compass_device != "keyboard"
			and focused.badge != "", "gamepad RB focuses the command dock with live gamepad glyphs"):
			return false
		await _capture(tag + "-18-gamepad-focus")
		await _joy(JOY_BUTTON_B)
	await _reset_fixture()
	var strike := _hud.find_child("CombatRadial_strike", true, false) as Button
	await _click(strike.get_global_rect().get_center())
	await _hover_cell(_case.foe)
	await create_timer(0.17).timeout
	if not _check(_hud._selected_action == "strike" and _hud._action_plan.ok and compass._inspector.visible,
			"mouse attack selects the enemy and its inspection card"):
		return false
	if _hud._hud_trial == Style.Layout.REFINED and not _check(
		compass._legend.get_children().any(func(chip: Control) -> bool: return chip.get_meta("emphasis", "") == "active"),
		"the legal aim highlights the relevant legend controls"):
		return false
	await _capture(tag + "-06-attack-and-opponent")
	await _joy(JOY_BUTTON_LEFT_SHOULDER)
	await _capture(tag + "-07-gamepad-legend")
	await _joy(JOY_BUTTON_B)
	await _key(KEY_2)
	await create_timer(0.16).timeout
	await _capture(tag + "-08-magic-drawer")
	var leap := _hud.find_child("CombatCommand_forge_leap", true, false) as Button
	await _click(leap.get_global_rect().get_center())
	await _hover_cell(_case.landing)
	if not _check(_hud._action_plan.ok and _world._preview.get("specialDestination") == _case.landing,
			"the violet arc uses the shared special destination"):
		return false
	await _capture(tag + "-09-special-move")
	await _reset_fixture()
	var state: Dictionary = _hud.state_snapshot()
	state = Combat.with_inventory(state, {"rain_flask": 1, "herb": 1}, EmberItemCatalog.definitions())
	state.grid.cells[Grid.cell_key(_case.staged)].tags = ["oil"]
	state.units[KAI].mp = state.units[KAI].maxMp
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _key(KEY_3)
	var flask := _hud.find_child("CombatCommand_item_rain_flask", true, false) as Button
	if not _check(flask != null and not flask.disabled, "rain flask enters the same item targeting flow"):
		return false
	await _click(flask.get_global_rect().get_center())
	await _hover_cell(_case.staged)
	if not _check(_world._preview.get("footprint", []).size() > 1, "area of effect uses the retained ActionPlan footprint"):
		return false
	await _capture(tag + "-10-area")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _key(KEY_2)
	var kindling := _hud.find_child("CombatCommand_kindle", true, false) as Button
	await _click(kindling.get_global_rect().get_center())
	await _hover_cell(_case.staged)
	if not _check("ignite_oil" in _world._preview.get("elementalIntent", {}).get("kinds", []), "reaction preview remains public and state is intact"):
		return false
	if _hud._hud_trial == Style.Layout.REFINED and not _check(compass._reaction_panel.visible
		and compass._reaction.text.contains("Реакция"), "the reaction text has its own live visual row"):
		return false
	await process_frame
	if _hud._hud_trial == Style.Layout.REFINED and not _check(compass._context.size.y < 185.0,
		"the reaction row wraps within the compact action card instead of covering the field"):
		return false
	await _capture(tag + "-11-reaction")
	await _reset_fixture()
	if _polished or _refined:
		if not await _magic_aim(tag):
			return false
		await _reset_fixture()
	if not await _threat(tag):
		return false
	await _reset_fixture()
	if not await _heal(tag):
		return false
	await _reset_fixture()
	_hud._open_pause_menu()
	await process_frame
	if not _check(picker.is_visible_in_tree() and _hud._camera_menu.is_visible_in_tree(), "camera and variants are usable in pause"):
		return false
	await _capture(tag + "-14-pause")
	_hud._close_pause_menu()
	if "--record" in OS.get_cmdline_user_args() and _hud._hud_trial == Style.Layout.FAITHFUL:
		await _video_sequence()
	return true


func _command_dock_case(picker: OptionButton, original: Dictionary) -> bool:
	if not _check(picker.get_selected_id() == Style.Layout.POLISHED, "previous variant is still the default"):
		return false
	_case = _plan_fixture(original)
	if not _check(not _case.is_empty(), "seed 4 offers the fixed comparison setup"):
		return false
	var camera := root.get_camera_3d()
	var angle := camera.global_transform
	if not await _pick_layout(picker, Style.Layout.REFINED):
		return false
	await _reset_fixture()
	_hud._state = Combat.with_inventory(_hud.state_snapshot(), {}, EmberItemCatalog.definitions())
	_hud._refresh()
	await _settle()
	await _clear_comparison_inspector()
	var matched: Dictionary = _hud.state_snapshot()
	if not _check(camera.global_transform.is_equal_approx(angle) and _hud._field_walk_active(),
		"appearance keeps the camera and direct field walking"):
		return false
	print("DOCK MATCH camera=", angle, " kai=", matched.units[KAI].cell, " mira=", matched.units[MIRA].cell,
		" enemy=", matched.units[_case.enemy].cell, " grid=", matched.grid.width, "x", matched.grid.height)
	var attack := _dock_button("strike")
	var items := _dock_button("items")
	var skills := _dock_button("skills")
	var commands := [skills, attack, _dock_button("defend"), items]
	var icons := ["skills", "attack", "guard", "items"]
	for index in commands.size():
		var button := commands[index] as CompassHud.Petal
		if not _check(button != null and button.get_meta("compass_slot") == index and _visible_in_bounds(button)
			and button._has_point(button.size * 0.5), "direction %d retains a clickable center" % index):
			return false
		if not _dock_baseline and not _check(bool(button.get("joined")) and not button._has_point(Vector2(2, 2))
			and button.skin != null, "sector %d uses the painted contour for hit-testing" % index):
			return false
		if not _dock_baseline:
			var texture := (button.get_child(0) as TextureRect).texture
			if not _check(texture != null and texture.resource_path.ends_with("/command_icons/%s.svg" % icons[index]),
				"sector %d loads its new native icon texture" % index):
				return false
	if not _check(items.disabled and not items.tooltip_text.is_empty(), "unavailable items retain an explanation"):
		return false
	await _dock_capture("01-normal")
	if not _dock_baseline and not await _flower_seams(commands, matched):
		return false
	await _dock_hover(attack.get_global_rect().get_center())
	if not _check(attack.is_hovered(), "mouse reaches the attack sector"):
		return false
	if not _dock_baseline and not _check(attack.call("command_highlighted")
		and commands.filter(func(b: Button) -> bool: return bool(b.call("command_highlighted"))).size() == 1,
		"only the hovered sector is highlighted"):
		return false
	if not _dock_baseline:
		if not await _dock_motion(attack, "enter", true):
			return false
	await _dock_capture("02-hover")
	if not _dock_baseline:
		# Let the full-frame PNG write pass before measuring the next tween.
		await process_frame
		await process_frame
		await _dock_hover(Vector2(8, 8))
		if not await _dock_motion(attack, "exit", false):
			return false
	await _dock_hover(items.get_global_rect().get_center())
	await _click(items.get_global_rect().get_center())
	if not _check(not _hud._command_drawer.visible and _hud.state_snapshot() == matched
		and (_dock_baseline or not _hud._compass_command_feedback.visible),
		"clicking an unavailable sector cannot open or commit a command"):
		return false
	await _dock_capture("03-disabled")
	if _hud._radial_has_focus():
		await _key(KEY_ESCAPE)
	if not _check(_hud._field_walk_active() and not _hud._radial_has_focus(), "focus is in field walking before Tab"):
		return false
	await _dock_hover(attack.get_global_rect().get_center() if not _dock_baseline else Vector2(8, 8))
	await _key(KEY_TAB)
	var focused := root.gui_get_focus_owner() as CompassHud.Petal
	if not _check(focused != null and focused.has_focus() and (_dock_baseline or bool(focused.call("command_highlighted"))),
		"Tab gives a visible keyboard focus to a sector (owner=%s, field=%s)" % [root.gui_get_focus_owner(), _hud._field_walk_active()]):
		return false
	if not _dock_baseline and not _check(commands.filter(func(b: Button) -> bool: return bool(b.call("command_highlighted"))).size() == 1,
		"keyboard focus replaces the mouse highlight on a stationary pointer"):
		return false
	await create_timer(0.16).timeout
	await _dock_capture("04-keyboard-focus")
	if not _dock_baseline and not await _dock_navigate(focused, false):
		return false
	await _key(KEY_ESCAPE)
	await _dock_hover(Vector2(8, 8))
	await _joy(JOY_BUTTON_RIGHT_SHOULDER)
	focused = root.gui_get_focus_owner() as CompassHud.Petal
	if not _check(focused != null and focused.has_focus() and _hud._compass_device != "keyboard"
		and (_dock_baseline or bool(focused.call("command_highlighted"))), "RB gives a visible controller focus"):
		return false
	await create_timer(0.16).timeout
	await _dock_capture("05-controller-focus")
	if not _dock_baseline and not await _dock_navigate(focused, true):
		return false
	await _joy(JOY_BUTTON_B)
	await _click(_dock_button("skills").get_global_rect().get_center())
	if not _check(_hud._command_drawer.visible, "clicking the curved Skills sector opens the shared drawer"):
		return false
	await _key(KEY_ESCAPE)
	if not _check(_dock_button("skills").is_visible_in_tree() and _hud._field_walk_active()
		and _hud.state_snapshot() == matched, "Esc returns from Skills to the same field and command group"):
		return false
	await _joy(JOY_BUTTON_Y)
	if not _check(_hud._command_drawer.visible, "Y still opens the Skills drawer"):
		return false
	await _joy(JOY_BUTTON_B)
	if not _check(_dock_button("skills").is_visible_in_tree() and _hud._field_walk_active()
		and _hud.state_snapshot() == matched, "B restores field controls and leaves battle state intact"):
		return false
	await _click(_dock_button("strike").get_global_rect().get_center())
	if not _check(_hud._selected_action == "strike" and _hud._radial_targeting,
		"clicking the curved Attack sector selects the ordinary strike"):
		return false
	if not _dock_baseline:
		var feedback: CompassHud.CommandFeedback = _hud._compass_command_feedback
		if not _check(feedback.visible and feedback._strength > 0.0 and not _hud._radial_menu.visible
				and _hud.state_snapshot() == matched, "confirmation leaves a brief trace after aim opens without committing the attack"):
			return false
		await RenderingServer.frame_post_draw
		_dock_crop(root.get_texture().get_image()).save_png(_directory.path_join(_prefix + "motion-confirm.png"))
		await create_timer(0.20).timeout
		if not _check(not feedback.visible and is_zero_approx(feedback._strength), "confirmation finishes and clears itself"):
			return false
	await _key(KEY_ESCAPE)
	_hud._state = original
	_hud._clear_selected_action_state()
	_hud._radial_page = "root"
	_hud._browsed_command_id = ""
	_hud._refresh()
	await _settle()
	return true


func _flower_seams(commands: Array, state: Dictionary) -> bool:
	var rose := _hud._compass_rose as Control
	var center := rose.get_global_rect().get_center()
	var scale: float = _hud._radial_menu.scale.x
	var context := _hud._compass._context as Control
	var upper := commands[0] as CompassHud.Petal
	var gap := upper.get_global_rect().position.y - context.get_global_rect().end.y
	if not _check(context.visible and gap >= 14.0, "upper petal keeps a gap below MOVE (%.1f)" % gap):
		return false
	for index in commands.size():
		var petal := commands[index] as CompassHud.Petal
		var local := petal.get_global_transform().affine_inverse()
		var root_point := local * center
		var points: PackedVector2Array = petal._shape
		var axis := Vector2.UP.rotated(index * PI * 0.5) * scale
		var inside_leaf := center + axis * 21.0
		if not _check(Array(points).any(func(point: Vector2) -> bool: return point.distance_to(root_point) < 0.1)
			and not petal._has_point(root_point) and petal._has_point(local * inside_leaf),
			"petal %d meets the rose, with a live base outside the decorative center" % index):
			return false
		if not _check(petal._has_point(local * (center + axis * 104.0))
			and not petal._has_point(local * (center + axis * 113.0)), "petal %d stops receiving clicks at its tip" % index):
			return false
	var dead_spots := [center]
	for index in 4:
		dead_spots.append(center + Vector2(24, 24).rotated(index * PI * 0.5) * scale)
	for spot: Vector2 in dead_spots:
		for petal: CompassHud.Petal in commands:
			if not _check(not petal._has_point(petal.get_global_transform().affine_inverse() * spot),
				"the decorative center and seams are outside all four click areas"):
				return false
		await _click(spot)
		if not _check(_hud._selected_action.is_empty() and not _hud._command_drawer.visible
			and not _hud._manual_move_selected and _hud.state_snapshot() == state,
			"clicking a seam cannot open a command or stage a move"):
			return false
	print("FLOWER PASS four independent petals, inactive center and seams, MOVE gap=", gap)
	return true


func _dock_button(id: String) -> CompassHud.Petal:
	return _hud.find_child("CombatRadial_" + id, true, false) as CompassHud.Petal


func _dock_navigate(previous: CompassHud.Petal, controller: bool) -> bool:
	if controller:
		await _joy(JOY_BUTTON_DPAD_DOWN)
	else:
		await _key(KEY_DOWN)
	var current := root.gui_get_focus_owner() as CompassHud.Petal
	return _check(current != null and current != previous and not current.disabled and current.command_highlighted(),
		"directional input moves focus between petals (controller=%s, from=%s, to=%s)" % [controller, previous, current])


func _dock_hover(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.set_meta("compass_probe", true)
	root.push_input(motion, true)
	await process_frame


func _dock_capture(state: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var stage := "before" if _dock_baseline else "after"
	var name := _prefix + stage + "-" + state
	frame.save_png(_directory.path_join(name + ".png"))
	_dock_crop(frame).save_png(_directory.path_join(name + "-crop.png"))


func _dock_crop(frame: Image) -> Image:
	var center: Vector2 = _hud._compass_rose.get_global_rect().get_center()
	var scale := Vector2(frame.get_size()) / root.get_visible_rect().size
	var region := Rect2i(Vector2i((center - Vector2(135, 123)) * scale), Vector2i(Vector2(270, 250) * scale))
	return frame.get_region(region.intersection(Rect2i(Vector2i.ZERO, frame.get_size())))


func _dock_motion(petal: CompassHud.Petal, name: String, entering: bool) -> bool:
	var started := Time.get_ticks_msec()
	var values: Array[float] = []
	var elapsed: Array[int] = []
	var crops: Array[Image] = []
	for deadline in [0, 47, 150]:
		while Time.get_ticks_msec() - started < deadline:
			await process_frame
		await RenderingServer.frame_post_draw
		elapsed.append(Time.get_ticks_msec() - started)
		values.append(petal._command_light)
		crops.append(_dock_crop(root.get_texture().get_image()))
	for index in crops.size():
		var file := "%smotion-%s-%d.png" % [_prefix, name, index + 1]
		crops[index].save_png(_directory.path_join(file))
	print("DOCK MOTION ", name, " ms=", elapsed, " light=", values)
	var delta := values[2] - values[0]
	return _check((delta > 0.1 and is_equal_approx(values.back(), 1.0)) if entering
		else (delta < -0.1 and is_zero_approx(values.back())), "command light eases to rest on " + name)


func _magic_aim(tag: String) -> bool:
	var state: Dictionary = _hud.state_snapshot()
	state.units[MIRA].nextAt = -10.0
	state.units[MIRA].cell = _case.staged
	_hud._state = state
	_hud._refresh()
	await _settle()
	await _key(KEY_2)
	var gust := _hud.find_child("CombatCommand_gust", true, false) as Button
	if not _check(gust != null and not gust.disabled, "Mira's real spell is available"):
		return false
	await _click(gust.get_global_rect().get_center())
	await _hover_cell(_case.foe)
	if not _check(_hud._action_plan.ok and _case.foe in _world._preview.get("footprint", [])
			and _world._preview.get("elementalIntent", {}).get("cells", []).is_empty(),
			"ordinary magic has a projected footprint without a surface reaction"):
		return false
	await _capture(tag + "-15-magic-aim")
	return true


func _four_fixture(party: HBoxContainer, tag: String) -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var reserve := Combat.initial_state(4, PackedStringArray(["orik", "sena"]))
	for id in ["orik", "sena"]:
		state.units[id] = reserve.units[id]
		state.units[id].cell = _case.landing + (Vector2i.UP if id == "orik" else Vector2i.DOWN)
		state.units[id].nextAt = float(state.units[KAI].nextAt) + 35.0 if _polished or _refined else 260.0
	if not _polished:
		state.units.sena.hp = 0
	if _polished or _refined:
		state.units[MIRA].statuses = {"guard": 2, "wet": 2}
	_hud._state = state
	_hud._refresh(false)
	await _settle()
	if _polished or _refined:
		await _clear_comparison_inspector()
	if not _check(party.get_child_count() == 4 and _visible_in_bounds(party), "four canonical records fit without clipping"):
		return false
	if _hud._hud_trial >= Style.Layout.POLISHED and (_polished or _refined):
		var statuses := party.get_node("CompassAlly_mira/Statuses")
		if not _check(statuses.get_child_count() == 2, "the party card shows both positive and negative statuses"):
			return false
	if _hud._hud_trial == Style.Layout.REFINED:
		var widths := party.get_children().map(func(card: Control) -> float: return card.size.x)
		if not _check(widths.all(func(width: float) -> bool: return is_equal_approx(width, widths[0]))
			and party.get_global_rect().end.y < _hud._compass._art_footer.get_global_rect().position.y,
			"four fixed card slots leave a separate lane for the legend"):
			return false
	await _capture(tag + "-02-four-fixture")
	return true


func _threat(tag: String) -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var id: String = _case.enemy
	state.units[id].actions.append("frost_line")
	state.units[id].mp = maxi(8, state.units[id].mp)
	state.units[id].maxMp = maxi(8, state.units[id].maxMp)
	state.units[id].nextAt = -20.0
	var preparation := Grid.action_plan(state, "frost_line", _case.origin)
	var prepared: Dictionary = preparation.get("resolved", {}).get("prepareCharge", {})
	if not _check(preparation.ok and not prepared.is_empty(), "shared resolver prepared real Frost Line in the comparison fixture"):
		return false
	_hud._state = Combat.commit(state, preparation.resolved)
	_hud._refresh()
	await _settle()
	_hud._compass_unit_browsed(id)
	await create_timer(0.16).timeout
	if not _check(_world.find_child("CombatThreatLabels", true, false) != null, "prepared footprint and source are visible"):
		return false
	await _capture(tag + "-12-prepared-threat")
	return true


func _heal(tag: String) -> bool:
	var state: Dictionary = _hud.state_snapshot()
	state.units[MIRA].nextAt = -10.0
	state.units[MIRA].cell = _case.staged
	state.units[KAI].hp = 3
	_hud._state = state
	_hud._refresh()
	await _settle()
	var staged := Combat.INVALID_CELL
	if _refined:
		var movement := Grid.movement_field(state, MIRA)
		for cell: Vector2i in movement.get("costs", {}):
			if cell == state.units[MIRA].cell:
				continue
			var context := Grid.action_plan_context(state, "mira_mend", cell, true)
			var plan := Grid.action_plan(state, "mira_mend", state.units[KAI].cell, cell, Combat.INVALID_CELL, "hold", context, KAI)
			if plan.ok and plan.willExecute:
				staged = cell
				break
		if not _check(staged != Combat.INVALID_CELL, "the staged support fixture has a legal position and line of sight"):
			return false
		await _click(_world.screen_position_for_cell(staged))
		if not _check(_hud._manual_move_selected and _hud._pending_cell == staged
			and _hud.state_snapshot() == state, "Mira stages a route before choosing support"):
			return false
	await _key(KEY_2)
	if not await _click_mend():
		return false
	var ally := _hud._compass.find_child("CompassAlly_protagonist", true, false) as Button
	ally.grab_focus()
	await create_timer(0.17).timeout
	if not _check(_hud._selected_target == KAI and _hud._action_plan.ok, "the portrait aims the actual ally (action=%s, target=%s, reason=%s)" % [
		_hud._selected_action, _hud._selected_target, _hud._action_plan.get("reason", "")]):
		return false
	await _capture(tag + "-13-heal-on-card")
	if _refined:
		await _joy(JOY_BUTTON_B)
		if not _check(not _hud._radial_targeting and _hud._manual_move_selected and _hud._pending_cell == staged
			and _hud.state_snapshot() == state, "cancelling the ally preview preserves the staged move and resources"):
			return false
		await _capture(tag + "-17-heal-cancel")
		if not await _click_mend():
			return false
	await _click(ally.get_global_rect().get_center())
	await _settle()
	return _check(_hud._state.units[KAI].hp > 3 and _hud._state.units[MIRA].mp == state.units[MIRA].mp - 10,
			"portrait click resolves the heal and charges exactly once")


func _click_mend() -> bool:
	var mend := _hud.find_child("CombatCommand_mira_mend", true, false) as Button
	if not _check(mend != null and mend.is_visible_in_tree() and not mend.disabled,
		"Mira can select support from the visible drawer"):
		return false
	var scroll := _hud.find_child("CombatCommandDrawerScroll", true, false) as ScrollContainer
	await process_frame
	scroll.ensure_control_visible(mend)
	await process_frame
	var point := mend.get_global_rect().get_center()
	if not _check(scroll.get_global_rect().has_point(point), "the support row is within the drawer's scroll viewport"):
		return false
	await _click(point)
	return _check(_hud._selected_action == "mira_mend", "mouse opens the actual support aim")


func _sample_frames(label: String) -> void:
	var frames: Array[float] = []
	var previous := Time.get_ticks_usec()
	for frame in range(160):
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - previous) / 1000.0)
		previous = now
	frames.sort()
	print("COMPASS ART FRAME ", label, " n=", frames.size(), " p50_ms=", frames[80],
		" p95_ms=", frames[151], " max_ms=", frames.back())


func _video_sequence() -> void:
	_record_index = 0
	_recording = true
	var directory := _directory.path_join("compass-video")
	DirAccess.make_dir_recursive_absolute(directory)
	_record_frames(directory)
	await create_timer(0.55).timeout
	await _key(KEY_M)
	await _hover_cell(_case.landing)
	await create_timer(1.0).timeout
	await _click(_world.screen_position_for_cell(_case.staged))
	await create_timer(0.65).timeout
	await _joy(JOY_BUTTON_Y)
	await create_timer(0.65).timeout
	var leap := _hud.find_child("CombatCommand_forge_leap", true, false) as Button
	await _click(leap.get_global_rect().get_center())
	await _hover_cell(_case.landing)
	await create_timer(1.0).timeout
	await _joy(JOY_BUTTON_B)
	await create_timer(0.55).timeout
	_recording = false


func _record_frames(directory: String) -> void:
	while _recording:
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
		frame.save_jpg(directory.path_join("frame-%04d.jpg" % _record_index), 0.88)
		_record_index += 1
		await create_timer(0.047).timeout
