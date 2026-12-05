extends "res://tools/test_dungeon_expedition_native.gd"
## Paired visual staging. The ordinary success and Retry runs are separate.

var _ticks: Array[int] = []
var _tick_started := 0
var _collect := false
var _native_art := true
var _art_seed := 4
var _art_views := false
var _art_control := false
var _art_surfaces := false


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
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--art-seed="):
			_art_seed = int(argument.trim_prefix("--art-seed="))
		elif argument == "--art-views":
			_art_views = true
		elif argument == "--art-control":
			_art_views = true
			_art_control = true
		elif argument == "--art-surfaces":
			_art_surfaces = true
	if "--art-puzzle" in OS.get_cmdline_user_args():
		if await _puzzle():
			quit()
		return
	Dungeon.next_gallery_mode = Dungeon.GalleryMode.WET
	if not await _open_expedition(_art_seed):
		return
	_progress.set_active_hero_ids(Party.STARTING_HERO_IDS, false)
	var dungeon := current_scene as Dungeon
	for floor_number in range(1, 4):
		if (not _art_surfaces or floor_number == 2) and not await _capture_floor(dungeon):
			return
		if floor_number == 3 or _art_control or (_art_surfaces and floor_number == 2):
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
	var staged_enemies: Array[Node] = []
	if _art_views:
		for enemy in get_nodes_in_group("ember_field_enemies"):
			if enemy.is_physics_processing():
				enemy.set_physics_process(false)
				staged_enemies.append(enemy)
	if _art_views and not await _corridor_view(dungeon, prefix, slot):
		return false
	var point := dungeon._point(Vector2i(room.center.x, bounds.end.y - 2))
	_place_island_player(dungeon._player, point)
	dungeon._party_followers.reset_to_leader()
	for frame in range(12):
		await physics_frame
	await _capture(prefix + "-room")
	if _art_views and not await _angle_photos(dungeon, prefix):
		return false
	for enemy in staged_enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(true)
	if host.battle == null and not _progress.combat_party_locked:
		_place_for_field_contact(dungeon, host)
	if not await _attach(host):
		return false
	if not _check(dungeon.floor_number != 2 or _art_seed != 4 or not host.wet_surface_path.is_empty(), "paired gallery uses actual shared water cells"):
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
	if dungeon.floor_number == 2 and _art_seed == 4 and not await _cast_gallery_action(prefix):
		return false
	if dungeon.floor_number == 2 and _art_surfaces and not await _surface_photo(prefix):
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


func _corridor_view(dungeon: Dungeon, prefix: String, slot: int) -> bool:
	var player := dungeon._player
	for passage: Dictionary in dungeon.plan.passages:
		if passage.edge.y != slot:
			continue
		var axis: Vector2i = passage.axis
		var direction := Vector3(axis.x, 0, axis.y)
		var start := dungeon._point(passage.door - axis * 2)
		if not dungeon.plan.floor.has(passage.door - axis * 2):
			continue
		_place_island_player(player, start)
		dungeon._party_followers.reset_to_leader()
		await _key(KEY_7)
		player.camera_rig._close_test_yaw = atan2(-direction.x, -direction.z)
		for frame in range(32):
			await physics_frame
		if not _check(await _walk_to(player, start + direction, 100), "walk one metre in the actual corridor with the rear camera"):
			return false
		await _capture(prefix + "-corridor")
		await _key(KEY_5)
		return true
	return _check(false, "generated battle chamber has an approach corridor")


func _angle_photos(dungeon: Dungeon, prefix: String) -> bool:
	var rig := dungeon._player.camera_rig
	var enclosure := dungeon.get_node_or_null("Map/Props/DungeonDressing/Enclosure")
	await _key(KEY_6)
	for frame in range(32):
		await physics_frame
	if not _check(rig.current_camera_view() == EmberFollowCamera.View.ISO, "ordinary key switches to ISO"):
		return false
	if enclosure != null and not _check(enclosure._cutaway and enclosure._ceilings[0].cast_shadow ==
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"high view retains hidden architecture as shadow casters"):
		return false
	await _sample(prefix + "-iso", 100)
	await _capture(prefix + "-iso")
	var lamps := get_nodes_in_group("ember_dungeon_local_light")
	if enclosure != null:
		var environment: Environment = dungeon.get_node("Lighting/WorldEnvironment").environment
		if not _check(not dungeon.get_node("Lighting/Sun").visible and environment.sky == null
			and environment.background_color == Color.BLACK and not lamps.is_empty()
			and lamps.all(func(lamp: OmniLight3D) -> bool: return lamp.shadow_enabled), "interior uses local shadow lights and a black environment"):
			return false
		var nearest := 0
		for lamp: OmniLight3D in lamps:
			nearest += int(lamp.global_position.distance_to(rig.view_camera().global_position) < 29.0)
			lamp.shadow_enabled = false
		print("DUNGEON_ART_LIGHTS ", JSON.stringify({"floor": dungeon.floor_number, "total": lamps.size(), "withinShadowDistance": nearest}))
		await _sample(prefix + "-iso-no-shadows", 100)
		if dungeon.floor_number == 1 and _art_seed == 4:
			await _capture(prefix + "-no-shadows")
		for lamp: OmniLight3D in lamps:
			lamp.shadow_enabled = true
			lamp.hide()
		if dungeon.floor_number == 1 and _art_seed == 4:
			await _capture(prefix + "-lights-off")
			if not _check(_dark_section_samples() >= 28, "the native high-camera frame contains the black rock section"):
				return false
		for lamp: OmniLight3D in lamps:
			lamp.show()
		if _art_control:
			var wall_shell := enclosure.get_node("Walls") as Node3D
			wall_shell.hide()
			for ceiling: MeshInstance3D in enclosure._ceilings:
				ceiling.hide()
			await _sample(prefix + "-iso-shell-off", 100)
			wall_shell.show()
			for ceiling: MeshInstance3D in enclosure._ceilings:
				ceiling.show()
	await _key(KEY_7)
	rig._close_test_yaw = 0.0
	for frame in range(32):
		await physics_frame
	if not _check(rig.current_camera_view() == EmberFollowCamera.View.REAR and (enclosure == null
		or (not enclosure._cutaway and enclosure._ceilings[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)),
		"rear camera renders the intact ceiling (view=%s, combat=%s, y=%.2f)" % [
			rig.current_camera_view(), _progress.combat_party_locked, rig.view_camera().global_position.y]):
		return false
	await _sample(prefix + "-rear", 100)
	await _capture(prefix + "-rear")
	await _key(KEY_8)
	for frame in range(30):
		await physics_frame
	if not _check(rig.current_camera_view() == EmberFollowCamera.View.SIDE, "ordinary key switches to side camera"):
		return false
	await _key(KEY_5)
	for frame in range(32):
		await physics_frame
	return _check(rig.current_camera_view() == EmberFollowCamera.View.AUTO, "return to default exploration camera")


func _dark_section_samples() -> int:
	var frame := root.get_texture().get_image()
	var count := 0
	for y in range(160, frame.get_height() - 150, 100):
		for x in [20, 85, 140, frame.get_width() - 20, frame.get_width() - 85, frame.get_width() - 140]:
			if frame.get_pixel(x, y).get_luminance() < 0.02:
				count += 1
	return count


func _surface_photo(prefix: String) -> bool:
	# Stage four adjacent dry cells for a readability photo, then restore the live state.
	var state: Dictionary = _hud.state_snapshot()
	var changes := {}
	var sample_tags := ["wet", "frozen", "oil", "burning_oil"]
	var offsets := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, 1)]
	var best := -INF
	for y in range(1, int(state.grid.height) - 2):
		for x in range(1, int(state.grid.width) - 2):
			var patch := {}
			for index in offsets.size():
				var cell: Vector2i = Vector2i(x, y) + offsets[index]
				var definition := Terrain.cell_definition(state, cell)
				if definition.get("blocked", false) or not definition.get("tags", []).is_empty():
					break
				patch[Terrain.cell_key(cell)] = {"tags": [sample_tags[index]], "group": "art_sample"}
			var screen: Vector2 = _world.screen_position_for_cell(Vector2i(x, y))
			var score: float = screen.y - absf(screen.x - root.size.x * 0.48) * 0.35
			if patch.size() == offsets.size() and score > best:
				best = score
				changes = patch
	if not _check(not changes.is_empty(), "gallery has four clear sample cells for surface readability"):
		return false
	var current: Dictionary = _hud._state
	_hud._state = Terrain.apply_cell_changes(current, changes)
	_hud._refresh()
	for frame in range(12):
		await physics_frame
	var overlay := _world.find_child("WorldSurfaceStates", true, false) as MeshInstance3D
	if not _check(overlay != null and overlay.mesh.get_surface_count() >= 4, "all four native surface materials rendered"):
		return false
	await _capture(prefix + "-surface-materials")
	_hud._state = current
	_hud._refresh()
	print("DUNGEON ART SURFACES PASS water, ice, oil and fire")
	return true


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
