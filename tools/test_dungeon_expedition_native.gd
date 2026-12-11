extends "res://tools/test_combat_playtest.gd"
## Entry through the normal island menu, with a disposable story and expedition slot.

const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const ExpeditionSlot := preload("res://scenes/ember_dungeon/dungeon_run_slot.gd")
const MOVE_ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]
var _expedition_seed := 4
var _menu_started := 0
var _story_hash := ""
var _demonstrated_lessons := {}
var _cold_saved := {}


func _fixture_directory() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--expedition-profile="):
			var profile := arg.trim_prefix("--expedition-profile=")
			return "user://ember-tests/expedition-" + profile if profile.is_valid_identifier() else ""
	return super._fixture_directory()


func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus", "expedition native isolated Forward+"):
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(2560, 1440)
	root.content_scale_factor = 1.25 if "--hud-125" in OS.get_cmdline_user_args() else 1.0
	create_timer(900.0, true).timeout.connect(func(): _check(false, "native expedition timeout"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--expedition-seed="):
			_expedition_seed = int(arg.trim_prefix("--expedition-seed="))
	var resume := "--expedition-resume" in OS.get_cmdline_user_args()
	var record := "--expedition-record" in OS.get_cmdline_user_args()
	var retry := "--expedition-retry" in OS.get_cmdline_user_args()
	var summary := "--expedition-summary" in OS.get_cmdline_user_args()
	if resume or retry or summary:
		_progress.restore_enabled = true
		if not _check(_progress.load_autosave(), "cold process opens isolated story save"):
			return
		_cold_saved = _progress.read_dungeon_run().get("data", {})
	if not await _open_expedition(_expedition_seed, resume or retry or summary):
		return
	var dungeon := current_scene as Dungeon
	if summary:
		if await _summary_fixture(dungeon):
			quit()
		return
	if resume or retry or record:
		if await _play_expedition(dungeon, record, retry):
			quit()
		return
	if "--camera-floor" in OS.get_cmdline_user_args():
		if await _camera_floor_fixture(dungeon):
			quit()
		return
	var player: EmberPlayer = dungeon._player
	if not _check(player.is_on_floor() and Floor.valid(dungeon.plan, 1)
			and dungeon.hosts.all(func(host: Node) -> bool: return host.field_enabled and host.battle == null),
			"first floor built; live encounters wait for contact"):
		return
	var start := player.global_position
	var finish := dungeon._point(dungeon.plan.rooms[0].center + Vector2i.RIGHT * 3)
	if not _check(await _walk_to(player, finish) and start.distance_to(player.global_position) > 1.0,
			"normal physics walk on generated floor"):
		return
	await _capture("expedition-floor-1")
	print("EXPEDITION NATIVE PASS island menu, four live heroes, first floor, physical movement")
	if "--checkpoint-fixture" in OS.get_cmdline_user_args() and not await _checkpoint_fixture(dungeon):
		return
	if "--secret-fixture" in OS.get_cmdline_user_args() and not await _secret_fixture(dungeon):
		return
	quit()


func _camera_floor_fixture(dungeon: Dungeon) -> bool:
	await _key(KEY_7)
	await create_timer(0.5).timeout
	var rig := dungeon._player.camera_rig
	var before := rig.view_camera().global_basis.z
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	event.relative = Vector2(42, -60)
	event.position = Vector2(root.size) / 2.0
	Input.parse_input_event(event)
	await create_timer(0.5).timeout
	var after := rig.view_camera().global_basis.z
	if not _check(absf(before.y - after.y) > 0.1, "rear RMB drag changes vertical orbit"):
		return false
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = event.position
	wheel.pressed = true
	Input.parse_input_event(wheel)
	wheel = wheel.duplicate()
	wheel.pressed = false
	Input.parse_input_event(wheel)
	await create_timer(0.5).timeout
	# Fixture skips fights to isolate the real floor handoff and checkpoint.
	for slot in dungeon.plan.required:
		dungeon._defeated_rooms[slot] = true
	var direction := rig.view_camera().global_basis.z
	var view := rig.current_camera_view()
	var zoom := rig._preset_zoom_targets[view] as float
	dungeon._descend()
	await scene_changed
	var next := (current_scene as Dungeon)._player.camera_rig
	await create_timer(0.5).timeout
	var passed := _check(next.current_camera_view() == view and is_equal_approx(next._preset_zoom_targets[view], zoom)
		and next.view_camera().global_basis.z.dot(direction) > 0.97, "rear orbit and zoom survive the real floor transition")
	if passed:
		print("EXPEDITION CAMERA FLOOR PASS")
	return passed


func _summary_fixture(dungeon: Dungeon) -> bool:
	if not _check(dungeon.completed and dungeon.floor_number == 3 and dungeon._victories.size() == 6,
			"open exact completed save from the full native run"):
		return false
	await _interact()
	await RenderingServer.frame_post_draw
	var dialog := dungeon._run_summary
	var details := dungeon._summary_details
	if not _check(dialog.visible and dialog.size.x <= 660 and dialog.size.y <= 500
			and "Встречи 6/12" in details.text and "Добыча" in details.text,
			"summary wraps loot in a bounded window and counts encounters across all floors"):
		return false
	await _capture("finished-expedition")
	details.scroll_to_line(details.get_line_count() - 1)
	await _capture("finished-expedition-loot")
	print("EXPEDITION SUMMARY PASS completed archive, bounded layout, total encounters, scrollable loot")
	return true


func _secret_fixture(dungeon: Dungeon) -> bool:
	var secrets: Array = dungeon.plan.rooms.filter(func(room: Dictionary) -> bool: return room.role == "secret")
	if not _check(not secrets.is_empty(), "selected seed contains a secret room"):
		return false
	var secret: Dictionary = secrets.front()
	var chest := dungeon.get_node("Map/Regions/Chest_" + str(secret.id)) as EmberRegion
	var seam := dungeon.get_node("Map/Props/Seam_" + str(secret.id)) as EmberRegion
	var cover_path := NodePath("Map/Props/DungeonDressing/Enclosure/ConcealedCache_" + str(secret.id))
	var art := dungeon.get_node_or_null("Map/Props/DungeonDressing/Enclosure")
	if art != null and not _check(dungeon.get_node_or_null(cover_path) is Node3D and not dungeon.get_node(cover_path).visible,
			"closed secret shell stays hidden independent of the architectural cutaway"):
		return false
	if not _check(not chest.visible and not dungeon._opened_secrets.has(secret.id), "secret chest starts concealed"):
		return false
	var at := seam.global_position
	if not _check(dungeon._secret_meshes[secret.id].all(func(mesh: MeshInstance3D) -> bool: return not mesh.visible)
			and not dungeon._atlas.ink.has(secret.center), "secret floor and atlas are blank before discovery"):
		return false
	if not _check(dungeon.save_run_and_leave() == OK, "closed seam is saved"):
		return false
	await scene_changed
	if not await _open_expedition(_expedition_seed, true):
		return false
	dungeon = current_scene as Dungeon
	chest = dungeon.get_node("Map/Regions/Chest_" + str(secret.id)) as EmberRegion
	if not _check(not chest.visible and not dungeon._atlas.ink.has(secret.center), "cold resume keeps the whole branch hidden"):
		return false
	await _capture("secret-closed")
	if not await _walk_plan(dungeon, Vector2i(floori(at.x), floori(at.z))):
		return _check(false, "physical path to hidden seam")
	await _interact()
	if not _check(chest.visible and dungeon._opened_secrets.has(secret.id) and not dungeon._secret_meshes.has(secret.id),
		"F reveals the chamber and its floor"):
		return false
	await _capture("secret-open")
	if not _check(dungeon.save_run_and_leave() == OK, "save the open passage"):
		return false
	await scene_changed
	if not await _open_expedition(_expedition_seed, true):
		return false
	var restored := current_scene as Dungeon
	var visible_chest := restored.get_node("Map/Regions/Chest_" + str(secret.id)) as EmberRegion
	var verified := _check(restored._opened_secrets.has(secret.id) and visible_chest.visible
		and not restored.has_node("Map/Props/Secret_" + str(secret.id)) and not restored.has_node(cover_path),
		"open secret stays visible and has no cover after resume")
	if verified:
		print("EXPEDITION SECRET PASS")
	return verified


func _checkpoint_fixture(dungeon: Dungeon) -> bool:
	# This fixture tests the slot and transition independently of fight duration.
	# It does not count as a played battle or a progression run.
	var before := _progress.capture_save()
	var geometry := var_to_bytes(dungeon.plan)
	for slot: int in dungeon.plan.required:
		var index := dungeon._fight_slots.find(slot)
		var host := dungeon.hosts[index]
		host.victory_receipt = {"encounterId": host.encounter_id, "xpRows": [], "loot": []}
		dungeon._on_fight_returned(true, index)
		var reward := dungeon.get_node("Map/Regions/Reward_" + str(dungeon.plan.rooms[slot].id)) as EmberRegion
		reward.activate()
	if not _check(dungeon._run_exit.unlocked and dungeon.save_run_checkpoint(),
			"fixture opens first descent and writes the expedition slot"):
		return false
	dungeon._run_exit.activate()
	if not _check(dungeon._descent_confirmation.visible, "descent has an irreversible-transition confirmation"):
		return false
	dungeon._descent_confirmation.confirmed.emit()
	await scene_changed
	await physics_frame
	var next := current_scene as Dungeon
	if not _check(next.floor_number == 2 and next.floor_count == 3 and not paused
			and is_instance_valid(next._player) and _progress.capture_save().party == before.party,
			"floor two preserves party without refilling resources"):
		return false
	if not await _supply_fixture(next):
		return false
	var second := var_to_bytes(next.plan)
	if not _check(next.save_run_checkpoint() and next.save_run_and_leave() == OK, "save floor two and leave"):
		return false
	await scene_changed
	await physics_frame
	if not _check(current_scene.map_id == EmberMapTransition.DEFAULT_MAP_ID, "return to island"):
		return false
	if not await _open_expedition(4, true):
		return false
	var restored := current_scene as Dungeon
	if not _check(restored.floor_number == 2 and var_to_bytes(restored.plan) == second
			and var_to_bytes(ExpeditionSlot.unpack_floor(restored._floor_records.front())) == geometry
			and restored._victories.size() == 2 and restored.cleared_count == 0
			and int(_progress.shop_stock.expedition_supplies.mint_drops) == 1,
			"snapshot restores topology, cleared rooms and finite supply stock"):
		return false
	await _capture("expedition-floor-2-resume")
	print("EXPEDITION CHECKPOINT PASS stage clearing fixture, descent, v2 slot, return, exact resume")
	return true


func _supply_fixture(dungeon: Dungeon) -> bool:
	var supply := dungeon.get_node("Map/Props/ExpeditionSupplies") as EmberInteract
	var at := supply.global_position
	if not await _walk_plan(dungeon, Vector2i(floori(at.x), floori(at.z))):
		return _check(false, "physical path to floor two supplies")
	await _interact()
	if not _check(dungeon._interaction_ui.is_open(), "F opens the shared shop"):
		return false
	var result := _progress.buy(supply.shop_id, "mint_drops")
	await _capture("expedition-supplies")
	dungeon._interaction_ui.close()
	return _check(result.get("ok", false) and int(_progress.shop_stock[supply.shop_id].mint_drops) == 1,
		"purchase uses earned coin and finite shared stock")


func _open_expedition(seed: int, continuing := false) -> bool:
	if not _check(change_scene_to_file(START) == OK, "open ordinary island"):
		return false
	await scene_changed
	for frame in range(8):
		await physics_frame
	if not _check(_progress.set_active_hero_ids(Party.HERO_IDS, false), "four heroes selected on island"):
		return false
	_progress.persistence_enabled = true
	if not continuing and not _check(_progress.save_autosave(), "write isolated story before start"):
		return false
	_story_hash = FileAccess.get_sha256(_progress.autosave_path())
	await _escape()
	var maps := current_scene.find_child("JourneyMaps", true, false) as Button
	if not _check(maps != null and maps.is_visible_in_tree(), "Esc exposes Maps"):
		return false
	maps.pressed.emit()
	var picker := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in range(picker.item_count):
		if picker.get_item_metadata(index) == MapId:
			picker.select(index)
			picker.item_selected.emit(index)
			break
	var button := current_scene.find_child("ExploreDungeonContinue" if continuing else "ExploreVisitTestLocation", true, false) as Button
	if not _check(button != null and button.is_visible_in_tree() and not button.disabled, "expedition action in Maps"):
		return false
	if not continuing and not _check(button.text == "Новый этажный забег", "ordinary Maps entry is the expedition"):
		return false
	(current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit).text = str(seed)
	await process_frame
	_menu_started = Time.get_ticks_usec()
	button.pressed.emit()
	await scene_changed
	_dungeon = current_scene
	if _dungeon is Dungeon:
		_dungeon.floor_timing["firstRenderedAtUs"] = await _rendered_at()
	for frame in range(15):
		await physics_frame
	return _check(_dungeon is Dungeon and _dungeon.expedition and _dungeon.run_seed == seed
		and _progress.active_hero_ids == Party.HERO_IDS and not paused, "expedition ready with selected party")


func _walk_to(player: EmberPlayer, target: Vector3, limit := 240, tolerance := 0.27) -> bool:
	for frame in range(limit):
		var delta := target - player.global_position
		delta.y = 0.0
		if delta.length() < tolerance:
			_release_move()
			return true
		if _progress.combat_party_locked:
			break
		var direction := delta.normalized().rotated(Vector3.UP, -player.camera_rig.movement_yaw())
		Input.action_press("move_west", maxf(0.0, -direction.x))
		Input.action_press("move_east", maxf(0.0, direction.x))
		Input.action_press("move_north", maxf(0.0, -direction.z))
		Input.action_press("move_south", maxf(0.0, direction.z))
		await physics_frame
	_release_move()
	return false


func _release_move() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func _play_expedition(dungeon: Dungeon, record: bool, retry: bool) -> bool:
	var saved := _cold_saved
	if not _check(_progress.party_member_view("mira").abilities.get("enabled", false) and dungeon.floor_number == (1 if record else 2),
		"normal starting techniques and expected floor"):
		return false
	if not record and not _check(saved.version == ExpeditionSlot.EXPEDITION_VERSION
			and dungeon._floor_geometry == saved.floors[1].geometry
			and JSON.parse_string(JSON.stringify(_progress.capture_save().party)) == saved.explore.party,
			"cold resume preserves exact floor, learned skills and equipped items from this seed's save"):
		return false
	_full_party = true
	_seed = _expedition_seed
	await _measure_floor(dungeon, _menu_started, "fresh" if record else "resumed")
	for number in range(dungeon.floor_number, dungeon.floor_count + 1):
		for slot: int in dungeon.plan.required:
			if dungeon._defeated_rooms.has(slot):
				var reward_path := "Map/Regions/Reward_" + str(dungeon.plan.rooms[slot].id)
				var reward := dungeon.get_node_or_null(reward_path) as EmberRegion
				if reward != null and not "%s:%s" % [MapId, reward.region_id] in _progress.opened_chests:
					if not await _loot_room(dungeon, slot, false) or not _apply_discovered_loadout():
						return false
				continue
			var host := dungeon.hosts[dungeon._fight_slots.find(slot)]
			if not await _walk_into_encounter(dungeon, host, slot):
				return false
			_strategy = "defeat" if retry else "economy-mixed"
			_rounds.clear()
			_metrics = Economy.new_metrics()
			if not await _win_and_return(host, "floor-%d-room-%d" % [number, slot]):
				return false
			if retry:
				var restored := _check(Combat.outcome(_hud.state_snapshot()) == "active"
					and int(_hud.state_snapshot().rngSeed) == host.battle_seed
					and FileAccess.get_sha256(_progress.autosave_path()) == _story_hash,
					"floor two defeat and Retry preserve battle seed and story")
				if restored:
					print("EXPEDITION RETRY PASS genuine floor two defeat, restored HP/MP, units and battle seed")
				return restored
			if not await _loot_room(dungeon, slot):
				return false
			if not _apply_discovered_loadout():
				return false
			print("EXPEDITION_PROGRESS ", JSON.stringify({"floor": number, "slot": slot, "party": _party_resources()}))
		if number == 1 and not await _rest_once(dungeon):
			return false
		if not await _walk_between_encounters(dungeon, dungeon.plan.rooms[dungeon.plan.exit].center):
			return _check(false, "walk to floor exit")
		await _interact()
		if number == dungeon.floor_count:
			return await _finish_expedition(dungeon)
		if not _check(dungeon._descent_confirmation.visible, "F opens a warning before descent"):
			return false
		await _capture("floor-%d-descent" % number)
		var before := _party_resources()
		var outgoing: WeakRef = weakref(dungeon)
		var request := Time.get_ticks_usec()
		dungeon._descent_confirmation.get_ok_button().pressed.emit()
		dungeon._descent_confirmation.hide()
		await scene_changed
		dungeon = current_scene as Dungeon
		dungeon.floor_timing["firstRenderedAtUs"] = await _rendered_at()
		if not _check(dungeon.floor_number == number + 1 and before == _party_resources(), "descent carries resources and level exactly"):
			return false
		if not _check(outgoing.get_ref() == null, "previous floor nodes are released"):
			return false
		await _measure_floor(dungeon, request, "descent")
		if record:
			if not _check(dungeon.save_run_checkpoint() and dungeon.save_run_and_leave() == OK, "save floor two and return"):
				return false
			await scene_changed
			print("EXPEDITION_RECORD ", ProjectSettings.globalize_path(_directory))
			return _check(current_scene.map_id == EmberMapTransition.DEFAULT_MAP_ID
				and FileAccess.get_sha256(_progress.autosave_path()) == _story_hash, "story file unchanged after first leg")
	return false


func _walk_between_encounters(dungeon: Dungeon, destination: Vector2i) -> bool:
	for attempt in dungeon.hosts.size() + 1:
		if await _walk_plan(dungeon, destination):
			return true
		if not await _finish_incidental_encounter(dungeon):
			return false
	return false


func _finish_incidental_encounter(dungeon: Dungeon) -> bool:
	for index in dungeon.hosts.size():
		var host: Node = dungeon.hosts[index]
		if host.battle == null:
			continue
		var slot: int = dungeon._fight_slots[index]
		if slot in dungeon.plan.required or not await _attach(host):
			return false
		_rounds.clear()
		_metrics = Economy.new_metrics()
		_strategy = "economy-mixed"
		if not await _win_and_return(host, "floor-%d-optional-%d" % [dungeon.floor_number, slot]):
			return false
		if not await _loot_room(dungeon, slot, false) or not _apply_discovered_loadout():
			return false
		print("EXPEDITION OPTIONAL ", dungeon.floor_number, " ", slot)
		return true
	return false


func _walk_into_encounter(dungeon: Dungeon, host: Node, slot: int) -> bool:
	var player := dungeon._player
	var center: Vector2i = dungeon.plan.rooms[slot].center
	if not await _walk_plan(dungeon, center, 2) and host.battle == null and not _progress.combat_party_locked:
		return _check(false, "physical route to living encounter " + host.encounter_id)
	if host.battle == null:
		for child in host.get_children():
			if child is EmberFieldEnemy and child.field_ready_for_battle():
				var toward: Vector3 = (child.global_position - player.global_position).normalized()
				await _walk_to(player, child.global_position - toward * 0.75, 110)
				if host.battle != null or _progress.combat_party_locked:
					break
	return await _attach(host)


func _walk_plan(dungeon: Dungeon, goal: Vector2i, radius := 0) -> bool:
	var player := dungeon._player
	var pos := player.global_position
	var cell := Vector2i(floori(pos.x), floori(pos.z))
	var open: Array[Vector2i] = [cell]
	var previous := {cell: cell}
	var cursor := 0
	var space := player.get_world_3d().direct_space_state
	var capsule := player.get_node("Shape") as CollisionShape3D
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = capsule.shape
	sweep.collision_mask = 1
	sweep.exclude = [player.get_rid()]
	var offset_y := capsule.position.y + 0.05
	var reachable := false
	while cursor < open.size():
		var current := open[cursor]
		cursor += 1
		if (current - goal).length_squared() <= radius * radius:
			goal = current
			reachable = true
			break
		for offset: Vector2i in Floor.DIRECTIONS:
			var next := current + offset
			if previous.has(next) or not dungeon.plan.floor.has(next):
				continue
			sweep.transform = Transform3D(Basis.IDENTITY, dungeon._point(current, offset_y))
			sweep.motion = Vector3(offset.x, 0, offset.y)
			var result := space.cast_motion(sweep)
			if result.size() == 2 and result[0] < 0.999:
				continue
			previous[next] = current
			open.append(next)
	if not reachable:
		print("EXPEDITION_WALK no path from ", cell, " to ", goal, " (radius ", radius, ")")
		return false
	var steps: Array[Vector2i] = [goal]
	while steps.back() != cell:
		steps.append(previous[steps.back()])
	steps.reverse()
	var index := 1
	while index < steps.size():
		var direction := steps[index] - steps[index - 1]
		while index + 1 < steps.size() and steps[index + 1] - steps[index] == direction:
			index += 1
		var destination := dungeon._point(steps[index])
		var frames := ceili(player.global_position.distance_to(destination) * 30.0) + 60
		if not await _walk_to(player, destination, frames, 0.14):
			print("EXPEDITION_WALK stopped at ", player.global_position, " toward ", destination,
				" combat=", _progress.combat_party_locked)
			return false
		index += 1
	return true


func _loot_room(dungeon: Dungeon, slot: int, check_receipt := true) -> bool:
	var room: Dictionary = dungeon.plan.rooms[slot]
	var chest := dungeon.get_node_or_null("Map/Regions/Reward_" + str(room.id)) as EmberRegion
	if not _check(chest != null, "normal victory creates a real reward chest"):
		return false
	if check_receipt:
		for frame in 100:
			if is_instance_valid(dungeon._victory_receipt_ui) and dungeon._victory_receipt_ui.visible:
				break
			await physics_frame
		await RenderingServer.frame_post_draw
		var panel := dungeon._victory_receipt_ui
		if not _check(panel != null and panel.visible and not panel._box.get_global_rect().intersects(dungeon._minimap.get_global_rect()),
			"victory receipt reserves the full height of the minimap"):
			return false
	var pos := chest.global_position
	var chest_cell := Vector2i(floori(pos.x), floori(pos.z))
	if not _check((room.bounds as Rect2i).grow(-2).has_point(chest_cell)
		and dungeon.plan.passages.all(func(passage: Dictionary): return Vector2(passage.door - chest_cell).length() > 2.0),
		"room reward avoids all passage doors"):
		return false
	var opened := "%s:%s" % [MapId, chest.region_id]
	for side: Vector2i in [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]:
		if not await _walk_plan(dungeon, chest_cell + side):
			continue
		var direction := Vector3(side.x, 0.0, side.y)
		await _walk_to(dungeon._player, pos + direction * 0.83, 50, 0.08)
		if dungeon._player.global_position.distance_to(pos) <= 1.24:
			await _interact()
			if opened in _progress.opened_chests:
				break
	if not _check(opened in _progress.opened_chests, "F opens reward through shared interaction"):
		return false
	var inventory := _progress.inventory.duplicate()
	await _interact()
	return _check(inventory == _progress.inventory, "reward cannot be collected twice")


func _apply_discovered_loadout() -> bool:
	for lesson in [["mira", "cold_current_manual", "active", "chill", "gust"],
		["mira", "overflow_ward_manual", "passive", "overflow_ward", ""],
		["orik", "frost_line_manual", "active", "frost_line", "guard"],
		["orik", "second_wave_manual", "passive", "second_wave", ""]]:
		if not _progress.inventory.has(lesson[1]):
			continue
		if not _check(_progress.use_item_on_member(lesson[0], lesson[1]).ok, "learn earned " + lesson[1]):
			return false
		if not str(lesson[4]).is_empty():
			if not _check(_progress.set_ability_prepared(lesson[0], "active", lesson[4], false).ok, "make room for lesson"):
				return false
		if not _check(_progress.set_ability_prepared(lesson[0], lesson[2], lesson[3], true).ok, "prepare learned " + lesson[3]):
			return false
	for kit in [["protagonist", "river_guard_sword", "weapon"], ["mira", "time_healer_charm", "accessory1"],
		["orik", "time_defender_charm", "accessory1"]]:
		if _progress.inventory.has(kit[1]) and not _check(
			_progress.equip_item_for_member(kit[0], kit[1], kit[2]).ok, "equip earned " + kit[1]):
			return false
	return true


func _pick(state: Dictionary) -> Dictionary:
	if _strategy == "economy-mixed":
		var actor := Combat.current_unit_id(state)
		var lesson: String = {"mira": "chill", "orik": "frost_line"}.get(actor, "")
		if not lesson.is_empty() and not _demonstrated_lessons.has(lesson) and lesson in state.units[actor].actions:
			for target in Grid.approach_target_ids(state, lesson):
				var plan := Grid.action_plan(state, lesson, state.units[target].cell, Combat.INVALID_CELL,
					Combat.INVALID_CELL, "throw", {}, target)
				if plan.get("ok", false) and plan.get("willExecute", false):
					_demonstrated_lessons[lesson] = true
					return {"action": lesson, "target": target, "basic": false, "plan": plan}
	return super._pick(state)


func _rest_once(dungeon: Dungeon) -> bool:
	var pos := dungeon._rest_point.global_position
	if not await _walk_between_encounters(dungeon, Vector2i(floori(pos.x), floori(pos.z))):
		return _check(false, "walk to safe rest")
	await _interact()
	if not _check(dungeon._rest_confirmation.visible, "rest offers a single explicit recovery"):
		return false
	dungeon._rest_confirmation.get_ok_button().pressed.emit()
	dungeon._rest_confirmation.hide()
	await physics_frame
	var after := _party_resources()
	await _interact()
	await physics_frame
	return _check(_progress.flags.get(dungeon._rest_id(), false) == true and not dungeon._rest_confirmation.visible
		and after == _party_resources(), "rest replenishes resources once")


func _party_resources() -> Dictionary:
	var result := {}
	for id in Party.HERO_IDS:
		var member := _progress.party_member_view(id)
		result[id] = [member.hp, member.mp, member.level, member.xp]
	return result


func _finish_expedition(dungeon: Dungeon) -> bool:
	if not _check(dungeon._run_summary.visible and dungeon.completed and dungeon._victories.size() >= 6
		and _party_resources().values().any(func(row: Array) -> bool: return int(row[2]) > 1),
		"earned levels and run summary after final encounter"):
		return false
	await _capture("finished-expedition")
	dungeon._run_summary.get_ok_button().pressed.emit()
	await scene_changed
	var result := _check(current_scene.map_id == EmberMapTransition.DEFAULT_MAP_ID and not _progress.read_dungeon_run().present
		and FileAccess.get_sha256(_progress.autosave_path()) == _story_hash, "completed slot archived and story remains byte-identical")
	if result:
		var island_map := current_scene.get_node("Map") as EmberMapLoader
		var sun := island_map.world_sun_node()
		if not _check(sun != null and sun.is_visible_in_tree() and sun.light_energy > 0.0
			and get_nodes_in_group("ember_dungeon_local_light").is_empty(), "island restores outdoor lighting after leaving the dungeon"):
			return false
		await _capture("island-return-light")
		print("EXPEDITION PLAYTHROUGH PASS ", ProjectSettings.globalize_path(_directory))
	return result


func _rendered_at() -> int:
	await RenderingServer.frame_post_draw
	return Time.get_ticks_usec()


func _interact() -> void:
	Input.action_press("interact")
	await physics_frame
	await process_frame
	Input.action_release("interact")
	await physics_frame


func _measure_floor(dungeon: Dungeon, requested_at: int, phase: String) -> void:
	var metrics := dungeon.floor_timing.duplicate()
	var first := int(metrics.get("firstRenderedAtUs", 0))
	if first == 0:
		first = await _rendered_at()
	var leader := dungeon._player.controlled_hero_id
	var started := Time.get_ticks_usec()
	dungeon._player.cycle_controlled_hero()
	var tab_sync := Time.get_ticks_usec() - started
	await process_frame
	var tab_frame := Time.get_ticks_usec() - started
	var took_control := dungeon._player.controlled_hero_id != leader
	var samples: Array[int] = []
	for frame in range(100):
		started = Time.get_ticks_usec()
		await process_frame
		samples.append(Time.get_ticks_usec() - started)
	samples.sort()
	metrics.erase("readyAtUs")
	metrics.erase("requestAtUs")
	metrics.erase("firstRenderedAtUs")
	metrics.merge({"floor": dungeon.floor_number, "phase": phase, "resolution": str(root.size),
		"readyUs": int(dungeon.floor_timing.readyAtUs) - requested_at, "frameObservedUs": first - requested_at,
		"tabSyncUs": tab_sync, "tabFrameUs": tab_frame, "tabChanged": took_control,
		"medianFrameUs": samples[50], "p99FrameUs": samples[98],
		"staticBytes": OS.get_static_memory_usage(), "videoBytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)})
	print("EXPEDITION_TIMING ", JSON.stringify(metrics))
