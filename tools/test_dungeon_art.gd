extends "res://tools/test_dungeon_expedition_native.gd"
## Paired visual staging. The ordinary success and Retry runs are separate.

var _ticks: Array[int] = []
var _tick_started := 0
var _collect := false
var _native_art := true


func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus",
		"art probe requires an isolated Forward+ scene"):
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(2560, 1440)
	process_frame.connect(_record_frame)
	create_timer(300.0, true).timeout.connect(func(): _check(false, "dungeon art probe timeout"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	_native_art = "--dungeon-graybox" not in OS.get_cmdline_user_args()
	if "--art-puzzle" in OS.get_cmdline_user_args():
		if await _puzzle():
			quit()
		return
	Dungeon.next_gallery_mode = Dungeon.GalleryMode.WET
	if not await _open_expedition(4):
		return
	_progress.set_active_hero_ids(Party.STARTING_HERO_IDS, false)
	var dungeon := current_scene as Dungeon
	for floor_number in range(1, 4):
		if not await _capture_floor(dungeon):
			return
		if floor_number == 3:
			break
		var before := _progress.capture_save().party as Dictionary
		for slot: int in dungeon.plan.required:
			var index := dungeon._fight_slots.find(slot)
			var host := dungeon.hosts[index]
			host.victory_receipt = {"encounterId": host.encounter_id, "xpRows": [], "loot": []}
			dungeon._on_fight_returned(true, index)
		dungeon._run_exit.activate()
		if not _check(dungeon._descent_confirmation.visible, "art staging reached the normal descent warning"):
			return
		var request := Time.get_ticks_usec()
		dungeon._descent_confirmation.get_ok_button().pressed.emit()
		dungeon._descent_confirmation.hide()
		await scene_changed
		dungeon = current_scene as Dungeon
		dungeon.floor_timing["firstRenderedAtUs"] = await _rendered_at()
		_menu_started = request
		if not _check(before == _progress.capture_save().party, "art staging preserves party resources across descent"):
			return
	print("DUNGEON ART PASS ", ProjectSettings.globalize_path(_directory))
	quit()


func _puzzle() -> bool:
	if not await _open_expedition(10):
		return false
	var dungeon := current_scene as Dungeon
	for room: Dictionary in dungeon.plan.rooms:
		if room.role == "puzzle":
			var path := NodePath("Map/Props/Cache_" + str(room.id))
			if not await _check_cache(dungeon, dungeon._player, _progress, path):
				return false
			print("DUNGEON ART PUZZLE PASS original grate, carry, pressure plate, chest and loot")
			return true
	return _check(false, "seed 10 has a pressure cache")


func _capture_floor(dungeon: Dungeon) -> bool:
	var prefix := "floor-%d" % dungeon.floor_number
	var after := dungeon.get_node_or_null("Map/Props/DungeonDressing")
	if not _check((after != null) == _native_art and (after == null or _dressing_is_visual(after)),
		"art mode matches launch and adds no collision or interaction owners"):
		return false
	var gameplay := {
		"plan": var_to_bytes(dungeon.plan).hex_encode().sha256_text(),
		"cards": JSON.stringify(dungeon._run_cards).sha256_text(),
		"shapes": _shape_fingerprint(dungeon.get_node("Map/Geometry")),
	}
	print("DUNGEON_ART_DIGEST ", JSON.stringify({"floor": dungeon.floor_number, "state": gameplay}))
	await _measure_floor(dungeon, _menu_started, "dressed" if _native_art else "graybox")
	await _sample(prefix + "-exploration", 160)
	var orbit := InputEventMouseMotion.new()
	orbit.button_mask = MOUSE_BUTTON_MASK_RIGHT
	orbit.relative = Vector2(70.0, 0.0)
	var camera := dungeon._player.camera_rig
	var yaw := camera.yaw
	root.push_input(orbit, true)
	await _sample(prefix + "-camera", 100)
	if not _check(absf(camera.yaw - yaw) > 0.01, "camera responds to ordinary RMB orbit"):
		return false
	camera.yaw = yaw
	for frame in range(12):
		await physics_frame
	await _capture(prefix + "-entry")
	var slot := _photo_room(dungeon)
	var host := dungeon.hosts[dungeon._fight_slots.find(slot)]
	var room: Dictionary = dungeon.plan.rooms[slot]
	var bounds: Rect2i = room.bounds
	var point := dungeon._point(Vector2i(room.center.x, bounds.end.y - 2))
	_place_island_player(dungeon._player, point)
	dungeon._party_followers.reset_to_leader()
	for frame in range(12):
		await physics_frame
	await _capture(prefix + "-room")
	if host.battle == null and not _progress.combat_party_locked:
		_place_for_field_contact(dungeon, host)
	if not await _attach(host):
		return false
	if not _check(dungeon.floor_number != 2 or not host.wet_surface_path.is_empty(), "paired gallery uses actual shared water cells"):
		return false
	await _sample(prefix + "-battle", 160)
	await _capture(prefix + "-battle")
	await _key(KEY_M)
	var preview: Dictionary = _hud.state_snapshot()
	var destinations := Grid.reachable_cells(preview, Combat.current_unit_id(preview))
	if not destinations.is_empty():
		await _hover_cell(destinations.back())
	await _capture(prefix + "-targeting")
	for frame in range(8):
		await process_frame
	if dungeon.floor_number == 2 and not await _cast_gallery_action(prefix):
		return false
	# Finish staging through normal presentation, without replaying the whole fight.
	for unit: Dictionary in _hud._state.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	_hud._refresh()
	for frame in range(420):
		if host.battle == null:
			break
		await physics_frame
	return _check(host.battle == null and not _progress.combat_party_locked, "leave visual staging battle")


func _photo_room(dungeon: Dungeon) -> int:
	if dungeon.floor_number == 2:
		for slot in dungeon._fight_slots:
			if dungeon.plan.rooms[slot].pool.has_area() and dungeon.room_is_wet(dungeon.plan.rooms[slot]):
				return slot
	return dungeon.plan.required.back() if dungeon.floor_number == 3 else dungeon.plan.required.front()


func _cast_gallery_action(prefix: String) -> bool:
	var state: Dictionary = _hud.state_snapshot()
	var choice := _pick(state)
	if not _check(choice.get("action") == "mira_water_shot", "paired gallery opens with a water action"):
		return false
	var contacts: Array[Dictionary] = []
	var record := func(phase: StringName, solved: Dictionary):
		if phase == &"impact" and solved.get("actionId") == choice.action:
			contacts.append(solved)
	_world.action_phase.connect(record)
	_start_frames()
	await _play(state, choice)
	await _settle()
	_stop_frames(prefix + "-contact")
	_world.action_phase.disconnect(record)
	if not _check(not contacts.is_empty(), "the water action reached its native impact phase"):
		return false
	print("DUNGEON_ART_CONTACT ", JSON.stringify({"action": choice.action, "target": choice.target,
		"element": Combat.command_definition(state, choice.action).get("element"),
		"reaction": contacts[0].get("reaction", "")}))
	await _capture(prefix + "-surface")
	return true


func _dressing_is_visual(node: Node) -> bool:
	if node is CollisionObject3D or node.is_in_group("ember_interact"):
		return false
	for child in node.get_children():
		if not _dressing_is_visual(child):
			return false
	return true


func _shape_fingerprint(root_node: Node) -> String:
	var rows: Array[String] = []
	for body in root_node.get_children():
		for shape: Node in body.get_children():
			if shape is CollisionShape3D:
				rows.append("%s:%s:%s" % [body.name, shape.position, shape.shape.size])
	return "\n".join(rows).sha256_text()


func _record_frame() -> void:
	if not _collect:
		return
	var now := Time.get_ticks_usec()
	_ticks.append(now - _tick_started)
	_tick_started = now


func _start_frames() -> void:
	_ticks.clear()
	_tick_started = Time.get_ticks_usec()
	_collect = true


func _stop_frames(label: String) -> void:
	_collect = false
	_ticks.sort()
	if _ticks.is_empty():
		return
	print("DUNGEON_ART_FRAMES ", JSON.stringify({"stage": label, "count": _ticks.size(),
		"medianUs": _ticks[_ticks.size() / 2], "p95Us": _ticks[ceili(_ticks.size() * 0.95) - 1],
		"p99Us": _ticks[ceili(_ticks.size() * 0.99) - 1], "maxUs": _ticks.back(),
		"cpuBytes": OS.get_static_memory_usage(), "videoBytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}))


func _sample(label: String, frames: int) -> void:
	_start_frames()
	for frame in range(frames):
		await process_frame
	_stop_frames(label)
