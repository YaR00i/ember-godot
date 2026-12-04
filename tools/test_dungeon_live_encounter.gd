extends SceneTree
## Real dungeon input, field initiative, actor projection and isolated return.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Dungeon := preload("res://scenes/ember_dungeon/ember_dungeon.gd")
const FieldEnemy := preload("res://scripts/ember_field_enemy.gd")
const Field := preload("res://scripts/ember_field_encounter.gd")
const Geometry := preload("res://scripts/ember_field_geometry.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]
const MAP_ID := EmberMapTransition.DUNGEON_MAP_ID
const ENCOUNTER := "workshop_lakeside_boar"
const ENEMY := "shore_boar"
const KAI := "protagonist"

var _directory: String
var _setup: Dictionary
var _progress: EmberExploreState
var _player: EmberPlayer
var _boar: FieldEnemy
var _host: Field
var _dungeon: Dungeon
var _battle_count := 0
var _capture_frames := "--field-capture" in OS.get_cmdline_user_args()

func _init() -> void:
	_directory = "user://ember-tests/dungeon-field-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_setup = Fixture.prepare(self, _directory)
	_run.call_deferred()

func _run() -> void:
	create_timer(160.0, true).timeout.connect(func(): _check(false, "time limit"))
	node_added.connect(func(node: Node):
		if node.scene_file_path == EmberCombatTransition.COMBAT_SCENE:
			_battle_count += 1)
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated save owner"):
		return
	var origin := Fixture.save_map("dungeon_field_origin", _directory)
	if not _check(origin != null, "save origin fixture"):
		return
	var origin_path := EmberMapTransition.scene_path("dungeon_field_origin")
	if not _check(change_scene_to_file(origin_path) == OK, "open origin map"):
		return
	await scene_changed
	_progress.persistence_enabled = true
	_progress.restore_enabled = true
	_progress.set_flag("field_origin", "keep", false)
	if not _check(_progress.save_autosave(), "write isolated origin autosave"):
		return
	var origin_save := _progress.autosave_path()
	var save_hash := FileAccess.get_sha256(origin_save)
	Dungeon.next_seed = 8
	if not _check(EmberMapTransition.visit_test_location(self, _progress, MAP_ID) == OK, "visit dungeon through common map route"):
		return
	await scene_changed
	for test in [{"seed": 8, "mode": "player"}, {"seed": 72, "mode": "rear"}, {"seed": 101, "mode": "enemy"}, {"seed": 64, "mode": "race"}]:
		if not await _case(int(test.seed), str(test.mode)):
			return
	if not _check(_battle_count == 4 and FileAccess.get_sha256(origin_save) == save_hash, "one battle per entry and no leaked save writes"):
		return
	if not _check(EmberMapTransition.return_from_dungeon(self, _progress) == OK, "return through common map route"):
		return
	await scene_changed
	if not _check(current_scene.scene_file_path == origin.resource_path and _progress.flags.get("field_origin") == "keep"
			and FileAccess.get_sha256(origin_save) == save_hash and _progress.persistence_enabled and not _progress.combat_party_locked,
			"original map, flags, save bytes and control restored"):
		return
	_progress.persistence_enabled = false
	print("DUNGEON_LIVE_ENCOUNTER PASS ", _directory)
	quit()

func _case(seed: int, mode: String) -> bool:
	if current_scene.run_seed != seed:
		current_scene._restart(seed)
		await scene_changed
	_dungeon = current_scene as Dungeon
	_host = _dungeon.hosts[0]
	_player = _dungeon._player
	_boar = _host.get_node_or_null("Member0") as FieldEnemy
	if not _check(_host.encounter_id == ENCOUNTER and _host.get_node_or_null("BattleEntry") == null and _boar != null, "live boar and no entry trigger"):
		return false
	var room: Dictionary = _dungeon.plan.rooms[1]
	var west: Vector2i = room.west
	var door := Vector3(room.bounds.position.x, 0.0, west.y + 0.5)
	# Stage the approach in the connected west passage. Cross the threshold using movement input.
	_place_player(door + Vector3.LEFT * 1.15)
	for frame in 5:
		await physics_frame
	var patrol_start := _boar.global_position
	if not await _walk_until(func(): return door + Vector3.RIGHT * 0.9, func(): return _player.global_position.x > door.x + 0.55):
		return _check(false, "walk through west door")
	if not _check(_host.battle == null and _boar.visible and _boar.global_position.distance_to(patrol_start) > 0.15,
			"walked into room freely while the visible boar patrols"):
		return false
	for point in _boar._generated_route:
		var cell := Vector2i(floori(point.x), floori(point.z))
		if not _check(room.bounds.has_point(cell) and _dungeon.plan.floor.has(cell), "patrol point on carved room floor"):
			return false
	if not _check(_door_has_legal_placement(door), "live grid near the entrance respects the door jambs"):
		return false
	if not _check(_central_grid_has_walk_edges(), "both axes are traversable across the generated floor seams"):
		return false
	print("FIELD_ROOM ", JSON.stringify({"seed":seed, "size":str(room.size), "shape":room.shape,
		"west":room.west_offset, "east":room.east_offset, "mode":mode}))
	if mode == "player":
		await _capture("01-free-entry")
	if mode in ["player", "rear", "race"]:
		if not _check(_player.cycle_controlled_hero() == KAI, "switch to Kai for melee input"):
			return false
		if _progress.party_member_view(KAI).equipment.get("weapon") != null:
			_progress.unequip_slot_for_member(KAI, "weapon")
	var base: Dictionary = _host.encounter_definition().initial_state(_progress.combat_party_snapshot(), _host.battle_seed, _progress.active_hero_ids)
	if mode == "enemy":
		if not await _enemy_approach(door):
			return false
	else:
		# Hold the patrol at its current point after verifying its generated route,
		# so approach directions are reproducible even when the route varies.
		_boar.set_patrol_route(PackedVector3Array([_boar.global_position]))
		var direction := _boar._facing.cross(Vector3.UP) if mode != "rear" else -_boar._facing
		_place_player(_boar.global_position + direction * 3.15)
		var reach := 1.0 if mode == "race" else 1.63
		var target := func(): return _boar.global_position + direction * (reach - 0.15)
		var in_reach := func(): return _flat(_player.global_position - _boar.global_position).length() <= reach
		if not await _walk_until(target, in_reach):
			return _check(false, "walked into melee range on the intended side")
		var side := _boar._facing.dot(_flat(_player.global_position - _boar.global_position).normalized())
		if mode != "race" and not _check((side < -0.5) == (mode == "rear"), "correct strike side from real positions"):
			return false
		if mode == "race":
			print("FIELD_RACE ", JSON.stringify({"distance":_flat(_player.global_position - _boar.global_position).length(),
				"contact_pending":_boar._engaging, "battle_already_opening":_host.battle != null}))
		if mode == "player":
			await _capture("02-approach")
		_click()
		_click()
	var hud := await _opening()
	if hud == null:
		return false
	var expected: String = mode if mode != "race" else str(hud.in_place_context.initiative)
	if mode == "race" and not _check(expected in ["player", "rear", "enemy"], "contact with competing clicks has one winning initiative"):
		return false
	if not _check(_check_opening(hud, base, expected), "initiative, timeline, roster and spatial projection " + mode):
		return false
	for frame in 180:
		if _host.presentation_complete:
			break
		await physics_frame
	if not _check(_host.presentation_complete and not hud.deployment_snapshot().active and _count_battles() == 1,
			"one battle and the shared live deployment has no manual phase"):
		return false
	await _wait_for_combat_show(hud)
	_click()
	if mode == "enemy":
		return await _retry_and_restart(hud, seed)
	if mode == "rear":
		await _capture("03-live-battle")
	if mode == "player" and not await _win_with_actions(hud):
		return false
	return await _win(hud, mode)

func _door_has_legal_placement(door: Vector3) -> bool:
	var footprint := (_player.get_node("Shape") as CollisionShape3D).shape as CapsuleShape3D
	var field := EmberEncounterCatalog.definition(ENCOUNTER).battlefield
	var positions := {KAI: door + Vector3.LEFT * 1.5, "mira": door + Vector3(-0.5, 0.0, 1.0), ENEMY: door + Vector3.RIGHT * 0.5}
	var placement := Geometry.find_actor_placement(_player.get_world_3d().direct_space_state, _host.field_corner, field, footprint, positions, _host.cell_size)
	if placement.is_empty() or placement.geometry.blocked.is_empty():
		return false
	return placement.actorCells.size() == positions.size() and placement.actorCells.values().all(
		func(cell: Vector2i): return not placement.geometry.blocked.has(cell))

func _central_grid_has_walk_edges() -> bool:
	var footprint := (_player.get_node("Shape") as CollisionShape3D).shape as CapsuleShape3D
	var field := EmberEncounterCatalog.definition(ENCOUNTER).battlefield
	var size := Vector2i(field.width, field.height)
	var offset_corner := _host.field_corner + Vector3.UP * 0.1
	var sampled := Geometry.sample(_player.get_world_3d().direct_space_state, offset_corner, size, footprint, [], _host.cell_size)
	return sampled.blocked.is_empty() and sampled.edges.is_empty() \
		and sampled.walkEdges.size() == (size.x - 1) * size.y + (size.y - 1) * size.x

func _enemy_approach(door: Vector3) -> bool:
	# Approach from the cone's side, then retreat down the west passage before contact.
	var side := Vector3(door.x + 2.6, 0.0, door.z - 1.1)
	_place_player(side)
	if not await _walk_until(func(): return _boar.global_position + _boar._facing * 2.0,
			func(): return _boar._patrol_state == FieldEnemy.PatrolState.PURSUIT):
		return _check(false, "boar detects player in the cone")
	await _capture("02-detected")
	var retreat_path := [Vector3(door.x + 1.1, 0.0, door.z), Vector3(door.x - 3.0, 0.0, door.z)]
	for point: Vector3 in retreat_path:
		if not await _walk_until(func(): return point, func(): return _flat(point - _player.global_position).length() < 0.23):
			return _check(false, "retreat through the door before contact")
	for frame in 100:
		if _boar._patrol_state == FieldEnemy.PatrolState.RETURN:
			break
		await physics_frame
	if not _check(_host.battle == null and _boar._patrol_state != FieldEnemy.PatrolState.PURSUIT, "breaking away ends pursuit without a battle"):
		return false
	for frame in 180:
		if _boar._patrol_state == FieldEnemy.PatrolState.PATROL:
			break
		await physics_frame
	_place_player(_boar.global_position + _boar._facing * 3.7)
	await _walk_until(func(): return _boar.global_position, func(): return _host.battle != null)
	return _check(_host.battle != null, "natural pursuit makes enemy contact")

func _opening() -> Node:
	for frame in 170:
		if is_instance_valid(_host.battle) and _host.battle.is_inside_tree():
			var hud := _host.battle.get_node("CombatHUDLayer/CombatHUD")
			if hud.state_snapshot().get("units", {}).has(ENEMY):
				return hud
		await physics_frame
	_check(false, "battle did not open: " + _host.last_error)
	return null

func _check_opening(hud: Node, base: Dictionary, mode: String) -> bool:
	var context: Dictionary = hud.in_place_context
	var opening: Dictionary = hud.state_snapshot()
	var expected_first := ENEMY if mode == "enemy" else KAI
	var delayed_ids := [KAI, "mira"] if mode == "enemy" else [ENEMY]
	var delay := 40.0 if mode == "rear" else 20.0
	var timeline := Combat.timeline(opening, 4)
	var cells: Dictionary = context.fieldActorCells
	var expected_ids := [KAI, "mira", ENEMY]
	print("FIELD_OPENING ", JSON.stringify({"mode":mode, "initiative":context.initiative, "first":Combat.current_unit_id(opening),
		"timeline":timeline, "cells":str(cells), "blocked":context.fieldGeometry.blocked.size(), "actor_ids":context.worldActorIds}))
	if _host.presentation_complete or context.initiative != mode or Combat.current_unit_id(opening) != expected_first or timeline.is_empty() or timeline[0].unitId != expected_first \
			or cells.size() != expected_ids.size() or context.worldActorIds.size() != expected_ids.size() \
			or hud._authored_encounter != _host.encounter_definition() or _host._world_actors.get(ENEMY) != _boar:
		return false
	for id: String in delayed_ids:
		if not is_equal_approx(float(opening.units[id].nextAt) - float(base.units[id].nextAt), delay):
			return false
	var origin: Vector3 = context.transform.origin
	for id: String in expected_ids:
		var cell: Vector2i = cells.get(id, Vector2i(-1, -1))
		var at := origin + Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) * _host.cell_size
		if not opening.units.has(id) or opening.units[id].cell != cell or cells.values().count(cell) != 1 \
				or context.fieldGeometry.blocked.has(cell) or not opening.grid.cells.has(Terrain.cell_key(cell)) \
				or _flat(at - _host._world_actors[id].global_position).length() >= 1.55:
			return false
	return true

func _retry_and_restart(hud: Node, seed: int) -> bool:
	var locals := _progress.combat_party_snapshot()
	var opening: Dictionary = hud.state_snapshot()
	var cells: Dictionary = hud.in_place_context.fieldActorCells.duplicate()
	var battle: Node = _host.battle
	_finish_as(hud, "hero")
	var retry := hud.find_child("CombatResultRetry", true, false) as Button
	if not _check(retry != null and retry.is_visible_in_tree() and _progress.combat_party_snapshot() == locals, "defeat exposes Retry without committing progress"):
		return false
	retry.pressed.emit()
	var retried: Dictionary = hud.state_snapshot()
	if not _check(_host.battle == battle and hud.in_place_context.fieldActorCells == cells and retried.rngSeed == _host.battle_seed
			and retried.units == opening.units and retried.turn == opening.turn and not hud.deployment_snapshot().active,
			"Retry restores units, health and projected positions in the same battle"):
		return false
	_finish_as(hud, "hero")
	var restart := hud.find_child("CombatResultLoad", true, false) as Button
	if not _check(restart != null and restart.is_visible_in_tree(), "defeat offers restart of the same seed"):
		return false
	var plan: Dictionary = _dungeon.plan
	restart.pressed.emit()
	await scene_changed
	await physics_frame
	await physics_frame
	return _check(current_scene.run_seed == seed and current_scene.plan == plan and current_scene.cleared_count == 0
		and current_scene.hosts[0].get_node("Member0").visible and not _progress.combat_party_locked, "same seed restores a live patrol after defeat")

func _win(hud: Node, mode: String) -> bool:
	var xp_before := int(_progress.party_member_view("mira").xp)
	if Combat.outcome(hud.state_snapshot()) != "victory":
		_finish_as(hud, "enemy")
	var finish := hud.find_child("CombatResultContinue", true, false) as Button
	if not _check(finish != null and not finish.is_visible_in_tree(), "a field victory requires no Continue"):
		return false
	finish.pressed.emit()
	finish.pressed.emit()
	for frame in 110:
		if _host.battle == null and _player.can_process() and _dungeon.cleared_count == 1 and not is_instance_valid(_dungeon.gates[0]):
			break
		await physics_frame
	if not _check(_host.battle == null and _dungeon.cleared_count == 1 and not is_instance_valid(_dungeon.gates[0])
			and not _boar.visible and not _host.field_spawn_is_open() and not _progress.combat_party_locked
			and int(_progress.party_member_view("mira").xp) - xp_before == EmberEncounterCatalog.definition(ENCOUNTER).victory_xp
			and _dungeon.hosts[_dungeon._fight_slots.find(3)].field_spawn_is_open(), "victory pays once, removes the boar and opens the next stage"):
		return false
	var won := _progress.combat_party_snapshot()
	var bag := _progress.inventory.duplicate()
	_place_player(_boar.global_position + Vector3.LEFT * 0.85)
	_click()
	for frame in 20:
		await physics_frame
	if mode == "rear":
		await _capture("04-returned")
	return _check(_host.battle == null and _progress.combat_party_snapshot() == won and _progress.inventory == bag,
		"contact and attacks cannot replay the defeated encounter or pay twice")

func _win_with_actions(hud: Node) -> bool:
	for turn in 28:
		var snapshot: Dictionary = hud.state_snapshot()
		if Combat.outcome(snapshot) != "active":
			break
		var actor := Combat.unit_definition(snapshot, Combat.current_unit_id(snapshot))
		if actor.team == "enemy":
			hud._advance_enemy_turns()
			hud._refresh()
			continue
		var command := {}
		for action: String in actor.actions:
			if action == "defend":
				continue
			var preview := Grid.approach_command_preview(snapshot, action, ENEMY)
			if preview.get("ok", false):
				command = preview
				break
		if command.is_empty():
			command = Grid.command_preview(snapshot, "defend", actor.id, actor.cell)
		hud._current_preview = command
		hud._confirm_action()
		await _wait_for_combat_show(hud)
	return _check(Combat.outcome(hud.state_snapshot()) == "victory", "shared action resolver and enemy AI reach victory")


func _wait_for_combat_show(hud: Node) -> void:
	for frame in 360:
		if not is_instance_valid(hud) or not hud._action_presenting():
			return
		await process_frame

func _finish_as(hud: Node, losing_team: String) -> void:
	for unit: Dictionary in hud._state.units.values():
		if unit.team == losing_team:
			unit.hp = 0
	hud._refresh()

func _place_player(at: Vector3) -> void:
	_player.global_position = Vector3(at.x, 0.10, at.z)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_dungeon._party_followers.reset_to_leader()

func _walk_until(target: Callable, reached: Callable) -> bool:
	for frame in 220:
		if reached.call() or _host.battle != null:
			break
		var delta := (_flat(target.call() - _player.global_position).normalized()).rotated(Vector3.UP, -_player.camera_rig.movement_yaw())
		for i in ACTIONS.size():
			var strength: float = [-delta.x, delta.x, -delta.z, delta.z][i]
			if strength > 0.0:
				Input.action_press(ACTIONS[i], strength)
			else:
				Input.action_release(ACTIONS[i])
		await physics_frame
	for action in ACTIONS:
		Input.action_release(action)
	return reached.call()

func _click() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = Vector2(root.size) * 0.5
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)

func _count_battles() -> int:
	return current_scene.get_children().filter(func(node: Node): return node.scene_file_path == EmberCombatTransition.COMBAT_SCENE).size()

func _capture(label: String) -> void:
	if not _capture_frames or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_directory.path_join(label + ".png"))

func _flat(value: Vector3) -> Vector3:
	return value.slide(Vector3.UP)

func _check(ok: bool, label: String) -> bool:
	print("FIELD_CHECK ", "PASS " if ok else "FAIL ", label)
	if not ok:
		quit(1)
	return ok
