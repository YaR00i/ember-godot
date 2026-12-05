extends "res://tools/test_combat_playtest.gd"
## Entry through the normal island menu, with a disposable story and expedition slot.

const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const MOVE_ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]


func _run() -> void:
	if not _check(_setup.progress_isolated and RenderingServer.get_current_rendering_method() == "forward_plus", "expedition native isolated Forward+"):
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	create_timer(180.0, true).timeout.connect(func(): _check(false, "native expedition timeout"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not await _open_expedition(4):
		return
	var dungeon := current_scene as Dungeon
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
	quit()


func _open_expedition(seed: int, continuing := false) -> bool:
	if not _check(change_scene_to_file(START) == OK, "open ordinary island"):
		return false
	await scene_changed
	for frame in range(8):
		await physics_frame
	if not _check(_progress.set_active_hero_ids(Party.HERO_IDS, false), "four heroes selected on island"):
		return false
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
	var button := current_scene.find_child("ExploreDungeonContinue" if continuing else "ExploreDungeonStartExpedition", true, false) as Button
	if not _check(button != null and button.is_visible_in_tree() and not button.disabled, "expedition action in Maps"):
		return false
	(current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit).text = str(seed)
	button.pressed.emit()
	await scene_changed
	for frame in range(15):
		await physics_frame
	_dungeon = current_scene
	return _check(_dungeon is Dungeon and _dungeon.expedition and _dungeon.run_seed == seed
		and _progress.active_hero_ids == Party.HERO_IDS and not paused, "expedition ready with selected party")


func _walk_to(player: EmberPlayer, target: Vector3, limit := 240) -> bool:
	for frame in range(limit):
		var delta := target - player.global_position
		delta.y = 0.0
		if delta.length() < 0.27:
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
