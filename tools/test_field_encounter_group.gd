extends SceneTree
## Native input, the existing map placement path, and stable encounter member IDs.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]
const MARKSMAN := "lake_marksman"
const WISP := "lake_storm_wisp"
const KAI := "protagonist"

var _directory: String
var _setup: Dictionary
var _progress: EmberExploreState
var _player: EmberPlayer
var _host: Node3D
var _openings := 0


func _init() -> void:
	_directory = "user://ember-tests/field-group-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_setup = Fixture.prepare(self, _directory)
	_run.call_deferred()


func _run() -> void:
	create_timer(125.0, true).timeout.connect(func(): _check(false, "time limit"))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated progress"):
		return
	var scene := Fixture.save_map("field_group_map", _directory, [], [], [], 1.0)
	if not _check(scene != null, "saved scene for authored placement"):
		return
	node_added.connect(func(node: Node):
		if node.scene_file_path == EmberCombatTransition.COMBAT_SCENE:
			_openings += 1)
	var mixed := PackedStringArray([MARKSMAN, WISP])
	var repeated := PackedStringArray([MARKSMAN, MARKSMAN])
	for mode in ["player", "rear", "enemy"]:
		if not await _case(scene, mixed, mode, false, false):
			return
	if not await _case(scene, repeated, "enemy", true, false):
		return
	if not await _case(scene, repeated, "race", false, false):
		return
	if not await _case(scene, mixed, "player", false, true):
		return
	if not _check(_openings == 6, "one combat scene per group contact"):
		return
	print("FIELD_GROUP PASS ", _directory)
	quit()


func _case(scene: PackedScene, ids: PackedStringArray, mode: String, second: bool, reserve: bool) -> bool:
	_progress.reset_new_game()
	_progress.set_active_hero_ids([KAI, "mira"], false)
	if change_scene_to_packed(scene) != OK:
		return _check(false, "open authored map")
	await scene_changed
	_player = current_scene.get("_player") as EmberPlayer
	for tick in 240:
		if not current_scene.has_method("is_world_preparation_complete") or current_scene.is_world_preparation_complete():
			break
		await physics_frame
	if _player.controlled_hero_id != KAI:
		_player.cycle_controlled_hero()
	if _progress.party_member_view(KAI).equipment.get("weapon") != null:
		_progress.unequip_slot_for_member(KAI, "weapon")
	var card := EmberEncounterCatalog.definition("lake_tactics").duplicate() as EmberEncounterResource
	card.encounter_id = "fixture_group"
	card.enemy_unit_ids = ids
	if reserve:
		card.field_reinforcement_indices = PackedInt32Array([1])
	var authored: Array[EmberCombatUnitResource] = []
	for index in card.field_member_indices():
		authored.append(EmberCombatUnitCatalog.resource(ids[index]))
	var offsets: Array[Vector3] = [Vector3(3.2, 0, 3.2)]
	if not reserve:
		offsets.append(Vector3(4.65 if mode == "race" else 5.2, 0, 3.2))
	_host = Placement.create({"encounter":card, "roster":authored}, offsets)
	_host.encounter_override = card
	_host.field_respawn_enabled = false
	_host.battle_seed = 903
	var props := current_scene.get_node("Map/Props")
	_host.position = Vector3(24, 6, 24)
	_add_floor(props)
	props.add_child(_host)
	var members := Placement.members(_host)
	if not _check(members.size() == authored.size() and _host.get_node_or_null("BattleEntry") == null,
			"authoring places only the visible roster from the card"):
		return false
	var target := members[1 if second else 0] as EmberFieldEnemy
	var direction := Vector3.LEFT if mode == "player" else Vector3.BACK
	var contact_attack := mode in ["enemy", "race"]
	if contact_attack:
		direction = Vector3.FORWARD
	var aim := target.global_position
	if mode == "race":
		aim = aim.lerp(members[1].global_position, 0.5)
	var start := aim + direction * 3.2
	_place_player(start)
	for tick in 5:
		await physics_frame
	if not _check(target.visible and _host.battle == null, "group is visible before contact"):
		return false
	var contact_count := _openings
	await _approach(target, direction, mode, aim)
	if not contact_attack:
		_click()
		_click()
	var hud: Node
	for tick in 180:
		if is_instance_valid(_host.battle) and _host.battle.is_inside_tree():
			hud = _host.battle.get_node("CombatHUDLayer/CombatHUD")
			if not hud.state_snapshot().get("units", {}).is_empty():
				break
		await physics_frame
	if not _check(hud != null and not hud.state_snapshot().get("units", {}).is_empty(),
			"native group combat opens: " + _host.last_error):
		return false
	var state: Dictionary = hud.state_snapshot()
	var opening := Combat.current_unit_id(state)
	if mode == "race":
		target = _host._world_actors.get(opening) as EmberFieldEnemy
		if not _check(target != null and target in members, "a real group member wins simultaneous contact"):
			return false
	var target_id: String = card.enemy_instances()[target.encounter_member_index].id
	var expected := target_id if contact_attack else KAI
	var cells: Dictionary = hud.in_place_context.fieldActorCells
	var base := card.initial_state({}, 903, _progress.active_hero_ids)
	var opposite := KAI if contact_attack else target_id
	var delay := 40.0 if mode == "rear" else 20.0
	print("FIELD_GROUP_OPEN ", JSON.stringify({"mode":mode, "units":state.units.keys(), "first":opening, "cells":str(cells), "reserve":reserve}))
	var distinct_floor := cells.values().all(func(cell: Vector2i) -> bool:
		return cells.values().count(cell) == 1 and not hud.in_place_context.fieldGeometry.blocked.has(cell))
	if not _check(hud._authored_encounter == card and _openings == contact_count + 1 and opening == expected
			and hud.in_place_context.initiative == ("enemy" if contact_attack else mode)
			and is_equal_approx(state.units[opposite].nextAt - base.units[opposite].nextAt, delay)
			and _host._world_actors.get(target_id) == target and cells.size() == state.units.size()
			and distinct_floor,
			"exact resource, initiative, instance ID and unique physical cells"):
		return false
	if reserve and not _check(WISP in cells and WISP not in hud.in_place_context.worldActorIds
			and state.log.any(func(line: String) -> bool: return line.begins_with("Подкрепление вступает в бой")),
			"explicit reinforcement joins at a free cell and gets an entry message"):
		return false
	for tick in 120:
		if _host.presentation_complete:
			break
		await physics_frame
	if not _check(_host.presentation_complete, "shared presentation completes"):
		return false
	var xp := int(_progress.party_member_view(KAI).xp)
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	hud._refresh()
	var finish := hud.find_child("CombatResultContinue", true, false) as Button
	finish.pressed.emit()
	finish.pressed.emit()
	for tick in 140:
		if _host.battle == null and _player.can_process():
			break
		await physics_frame
	return _check(_host.battle == null and int(_progress.party_member_view(KAI).xp) == xp + card.victory_xp
		and members.all(func(actor: CharacterBody3D) -> bool: return not actor.visible),
		"one result pays once and removes the entire group")


func _place_player(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.06
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	current_scene.get("_party_followers").reset_to_leader()


func _add_floor(props: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.position = Vector3(26, 5.9, 26)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(20, 0.2, 20)
	collision.shape = shape
	floor.add_child(collision)
	props.add_child(floor)


func _approach(target: EmberFieldEnemy, direction: Vector3, mode: String, center: Vector3) -> void:
	for tick in 150:
		if _host.battle != null:
			break
		var reach := 0.75 if mode in ["enemy", "race"] else 1.5
		var distance := (_player.global_position - target.global_position).slide(Vector3.UP).length()
		if mode != "race" and distance <= reach:
			break
		var destination := center if mode == "race" else target.global_position + direction * (reach - 0.15)
		var offset := (destination - _player.global_position).slide(Vector3.UP)
		var delta := offset.normalized().rotated(Vector3.UP, -_player.camera_rig.movement_yaw())
		var strengths := [-delta.x, delta.x, -delta.z, delta.z]
		for i in ACTIONS.size():
			if strengths[i] > 0.0:
				Input.action_press(ACTIONS[i], strengths[i])
			else:
				Input.action_release(ACTIONS[i])
		await physics_frame
	for action in ACTIONS:
		Input.action_release(action)


func _click() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = Vector2(root.size) * 0.5
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)


func _check(ok: bool, label: String) -> bool:
	print("FIELD_GROUP ", "PASS " if ok else "FAIL ", label)
	if not ok:
		quit(1)
	return ok
