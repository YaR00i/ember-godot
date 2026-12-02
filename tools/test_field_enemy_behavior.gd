extends SceneTree
## Native obstacle, sight, search and return through the common authored actor.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Field := preload("res://scripts/ember_field_encounter.gd")
const Actor := preload("res://prefabs/combat_fields/field_enemy.tscn")
const Boar := preload("res://content/combat/units/shore_boar.tres")

var _directory: String
var _setup: Dictionary
var _player: EmberPlayer
var _enemy: EmberFieldEnemy


func _init() -> void:
	_directory = "user://ember-tests/field-enemy-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	_setup = Fixture.prepare(self, _directory)
	_run.call_deferred()


func _run() -> void:
	create_timer(35).timeout.connect(func(): _check(false, "time limit"))
	if not _check(_setup.progress_isolated and _setup.error == OK, "isolated progress"):
		return
	var scene := Fixture.save_map("field_enemy_test", _directory, [], [], [], 1.0)
	if not _check(scene != null and change_scene_to_packed(scene) == OK, "open exploration fixture"):
		return
	await scene_changed
	_player = current_scene.get("_player") as EmberPlayer
	for tick in 240:
		if not current_scene.has_method("is_world_preparation_complete") or current_scene.is_world_preparation_complete():
			break
		await physics_frame
	if not _check(_player != null, "ready to explore"):
		return

	var host := Field.new()
	host.encounter_id = "workshop_lakeside_boar"
	host.cell_size = 1.0
	host.position = Vector3(26.0, 6.0, 26.0)
	host.field_corner_local = true
	host.field_corner = Vector3.ZERO
	current_scene.get_node("Map/Props").add_child(host)
	_box(host, Vector3(0, -0.10, 0), Vector3(20, 0.2, 20))
	var obstacle := _box(host, Vector3(-0.5, 0.9, 0), Vector3(0.45, 1.8, 1.1))
	for row in [["Start", Vector3(-3, 0, 0)], ["Middle", Vector3(3, 0, 0)], ["End", Vector3(3, 0, 2)]]:
		var marker := Marker3D.new()
		marker.name = row[0]
		marker.position = row[1]
		host.add_child(marker)

	var unit := Boar.duplicate() as EmberCombatUnitResource
	var profile := Boar.field_profile.duplicate() as EmberFieldEnemyProfile
	unit.field_profile = profile
	profile.aggressive = false
	profile.patrol_speed = 2.0
	profile.search_seconds = 0.62
	profile.lose_sight_seconds = 0.25
	profile.sight_angle_degrees = 95.0
	profile.pursuit_radius = 8.0
	_enemy = Actor.instantiate() as EmberFieldEnemy
	_enemy.unit = unit
	_enemy.encounter_member_index = 0
	_enemy.position = Vector3(-3, 0.02, 0)
	_enemy.patrol_points.assign([NodePath("../Start"), NodePath("../Middle"), NodePath("../End")])
	host.add_child(_enemy)
	_place_player(host.to_global(Vector3(0, 0, 7)))
	var walked_around := false
	var saw_walk_clip := false
	for tick in 500:
		await physics_frame
		var step := host.to_local(_enemy.global_position)
		if absf(step.x + 0.5) < 0.24 and absf(step.z) < 0.56:
			_check(false, "actor enters the solid obstacle")
			return
		walked_around = walked_around or (absf(step.x + 0.5) < 0.50 and absf(step.z) > 0.72)
		saw_walk_clip = saw_walk_clip or (_enemy._motion != null and _enemy._motion.current_animation == profile.walk_animation)
		if step.x >= 2.87 and step.z >= 1.87:
			break
	if not _check(walked_around and _enemy._route.size() == 3 and _enemy._arrived(host.get_node("End").global_position),
			"actor navigates around the solid box and follows the three authored markers"):
		return
	if not _check(saw_walk_clip, "configured walking animation plays"):
		return
	obstacle.queue_free()

	profile.patrol_speed = 0.0
	profile.aggressive = true
	var initial := _enemy.global_position
	var facing := _enemy._facing
	_place_player(initial - 2.8 * facing)
	await _ticks(12)
	if not _check(_enemy._patrol_state == EmberFieldEnemy.PatrolState.PATROL, "outside the cone stays undetected"):
		return
	var cover := _box(host, host.to_local(initial + facing * 1.45) + Vector3.UP, Vector3(1.7, 2, 0.25))
	cover.rotation.y = atan2(facing.x, facing.z)
	_place_player(initial + facing * 3.2)
	await _ticks(12)
	if not _check(_enemy._patrol_state == EmberFieldEnemy.PatrolState.PATROL and host.battle == null,
			"cover blocks detection and contact"):
		return
	cover.queue_free()
	await _ticks(11)
	if not _check(_enemy._patrol_state == EmberFieldEnemy.PatrolState.PURSUIT and _enemy.global_position.distance_to(initial) > 0.25,
			"exposed hero is pursued without triggering a battle"):
		return
	var toward := (_player.global_position - _enemy.global_position).slide(Vector3.UP).normalized()
	var hidden := _box(host, host.to_local(_enemy.global_position + toward * 0.7) + Vector3.UP, Vector3(1.6, 2, 0.23))
	hidden.rotation.y = atan2(toward.x, toward.z)
	for tick in 40:
		if _enemy._patrol_state == EmberFieldEnemy.PatrolState.SEARCH:
			break
		await physics_frame
	if not _check(_enemy._patrol_state == EmberFieldEnemy.PatrolState.SEARCH and host.battle == null,
			"profile enters search after losing line of sight"):
		return
	_place_player(host.to_global(Vector3(-8.5, 0, -8.5)))
	hidden.queue_free()
	for tick in 160:
		if _enemy._patrol_state == EmberFieldEnemy.PatrolState.PATROL:
			break
		await physics_frame
	if not _check(_enemy._patrol_state == EmberFieldEnemy.PatrolState.PATROL
			and _enemy.global_position.distance_to(initial) < 0.22 and host.battle == null,
			"outside the pursuit radius returns to the authored patrol"):
		return
	print("FIELD_ENEMY_BEHAVIOR PASS")
	quit()


func _place_player(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.20
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


func _box(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	parent.add_child(body)
	return body


func _ticks(count: int) -> void:
	for index in count:
		await physics_frame


func _check(ok: bool, label: String) -> bool:
	if not ok:
		push_error("FIELD_ENEMY_BEHAVIOR FAIL " + label)
		quit(1)
	return ok
