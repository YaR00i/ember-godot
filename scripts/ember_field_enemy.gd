@tool
class_name EmberFieldEnemy
extends CharacterBody3D

const ActorFacing = preload("res://scripts/ember_actor_facing.gd")
## An exploration actor. Its unit supplies battle data, and the parent
## EmberFieldEncounter owns group entry, combat and the result.

const Animations := preload("res://scripts/ember_actor_animations.gd")
const Appearance := preload("res://addons/ember_animation/act_preview_bridge.gd")
const WORLD_LAYER := 1
# Field bodies avoid one another without blocking player movement or sight rays.
const FIELD_ENEMY_LAYER := 1 << 8
const ARRIVAL_DISTANCE := 0.13
const CONTACT_RETRY_SECONDS := 0.5
const PATH_RETRY_SECONDS := 0.35

enum PatrolState { PATROL, PURSUIT, RETURN, SEARCH, ATTACK }

@export var unit: EmberCombatUnitResource:
	set(value):
		unit = value
		if Engine.is_editor_hint() and is_node_ready():
			refresh_field_preview.call_deferred()
			update_configuration_warnings()
@export var encounter_member_index := -1
@export var encounter_member_key := ""
@export var available_flag_id := ""
@export var defeat_flag_id := ""
@export var patrol_points: Array[NodePath] = []
## Old authored maps use scaled physical units. New scenes use meters.
@export_range(0.1, 32.0, 0.1) var field_scale := 1.0
## Preserve authored scene adjustments when migrating an existing placement.
@export var body_shape_override: BoxShape3D
@export var model_yaw_offset_degrees := 0.0
@export var attack_windup_override := -1.0

var combat_unit_id: String:
	get:
		return unit.unit_id if unit != null else ""
var field_display_name: String:
	get:
		return unit.display_name if unit != null else ""

var _profile: EmberFieldEnemyProfile
var _route: Array[Marker3D] = []
var _generated_route := PackedVector3Array()
var _route_index := 0
var _route_step := 1
var _patrol_state := PatrolState.PATROL
var _home := Vector3.ZERO
var _return_target := Vector3.ZERO
var _facing := Vector3.FORWARD
var _original_facing := Vector3.FORWARD
var _last_seen := Vector3.ZERO
var _unseen_time := 0.0
var _search_remaining := 0.0
var _attack_remaining := 0.0
var _contact_retry := 0.0
var _path_retry := 0.0
var _path_hint := PackedVector3Array()
var _pursuit_trail: Array[Vector3] = []
var _spawn_placed := false
var _engaging := false
var _respawn_key := ""
var _respawn_at_msec := 0
var _respawn_loaded := false
var _model: Node3D
var _motion: AnimationPlayer
var _clips: Dictionary = {}

@onready var _visual: Node3D = $Visual
@onready var _shape: CollisionShape3D = $Shape
@onready var _label: Label3D = $Prompt


func _ready() -> void:
	refresh_field_preview()
	if Engine.is_editor_hint():
		return
	collision_mask = WORLD_LAYER | FIELD_ENEMY_LAYER
	_set_field_visible(false)
	_home = global_position
	_original_facing = (-global_basis.z).slide(Vector3.UP).normalized()
	_facing = _original_facing
	for path in patrol_points:
		var marker := get_node_or_null(path) as Marker3D
		if marker != null:
			_route.append(marker)
	if _host_is_valid():
		var slot_id := str(get_parent().get("respawn_slot_id")).strip_edges()
		if not slot_id.is_empty():
			_respawn_key = "field_respawn_at." + slot_id
			if not encounter_member_key.is_empty():
				_respawn_key += "." + encounter_member_key
	add_to_group("ember_field_enemies")
	add_to_group(EmberMapLoader.WORLD_NPC_GROUP)


func set_patrol_route(points: PackedVector3Array) -> void:
	_generated_route = points.duplicate()
	_route_index = 0
	_route_step = 1


func refresh_field_preview() -> void:
	if not is_node_ready() and _visual == null:
		return
	_profile = unit.field_profile if unit != null else null
	if is_instance_valid(_model):
		_visual.remove_child(_model)
		_model.queue_free()
		_model = null
	_motion = null
	_clips.clear()
	_shape.shape = null
	_label.text = field_display_name
	if _profile == null:
		return
	var capsule := CapsuleShape3D.new()
	capsule.radius = _profile.body_radius * field_scale
	capsule.height = _profile.body_height * field_scale
	_shape.shape = body_shape_override if body_shape_override != null else capsule
	var body_height := body_shape_override.size.y if body_shape_override != null else capsule.height
	_shape.position.y = body_height * 0.5
	_label.position.y = capsule.height + 0.45 * field_scale
	_label.pixel_size = 0.004 * field_scale
	if _profile.visual_scene != null:
		var node := _profile.visual_scene.instantiate()
		_model = node as Node3D
		if _model == null:
			node.free()
			return
		_model.scale *= _profile.model_scale * field_scale
		_model.rotation.y += deg_to_rad(_profile.model_yaw_degrees + model_yaw_offset_degrees)
	elif _profile.use_combat_marker:
		var marker := MeshInstance3D.new()
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.19
		mesh.height = 0.72
		var surface := StandardMaterial3D.new()
		surface.albedo_color = unit.battle_color
		mesh.material = surface
		marker.mesh = mesh
		marker.scale = Vector3.ONE * field_scale
		marker.position.y = 0.36 * field_scale
		_model = marker
	if _model == null:
		return
	_visual.add_child(_model)
	if Engine.is_editor_hint():
		return
	Appearance.apply_native(_model)
	_motion = Animations.player_in(_model)
	_clips = {
		"idle": _profile.idle_animation,
		"walk": _profile.walk_animation,
		"run": _profile.run_animation,
		"attack": _profile.attack_animation,
	}
	_prepare_locomotion_loops()
	_play_animation("idle")


func _prepare_locomotion_loops() -> void:
	if _motion == null:
		return
	var library := AnimationLibrary.new()
	for slot in ["idle", "walk", "run"]:
		var clip: StringName = _clips[slot]
		if clip.is_empty() or not _motion.has_animation(clip):
			continue
		var source := _motion.get_animation(clip)
		if source.loop_mode != Animation.LOOP_NONE:
			continue
		# Imported clips belong to the shared model. Modify an actor-local copy.
		var loop := source.duplicate() as Animation
		loop.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(slot, loop)
		_clips[slot] = StringName("ember_field_loops/" + slot)
	if not library.get_animation_list().is_empty():
		_motion.add_animation_library(&"ember_field_loops", library)


func _physics_process(dt: float) -> void:
	if Engine.is_editor_hint() or _profile == null or _model == null or not _host_is_valid():
		return
	var world := get_tree().current_scene
	if world == null or (world.has_method("is_world_preparation_complete") and not world.is_world_preparation_complete()):
		return
	var player := world.get("_player") as EmberPlayer
	var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if player == null or progress == null:
		return
	if not _respawn_loaded:
		_respawn_loaded = true
		_respawn_at_msec = int(progress.flags.get(_respawn_key, 0))
	if _respawn_at_msec > 0 and not progress.combat_party_locked:
		_try_respawn(player, progress)
	if _engaging and not progress.combat_party_locked and get_parent().get("battle") == null:
		_engaging = false
	if not _available(progress) or _engaging:
		_set_field_visible(false)
		return
	if not _spawn_placed:
		var floor: Variant = _floor_at(_home, maxf(0.65 * field_scale, _step_height()))
		if floor == null:
			return
		_home = floor
		global_position = floor
		reset_physics_interpolation()
		_spawn_placed = true
	_set_field_visible(true)
	if progress.combat_party_locked or player._ui_blocks_movement():
		if _patrol_state != PatrolState.ATTACK:
			_play_animation("idle")
		return
	_contact_retry = maxf(0.0, _contact_retry - dt)
	_path_retry = maxf(0.0, _path_retry - dt)
	_update_patrol(player, dt)
	_refresh_prompt(player)


func _update_patrol(player: EmberPlayer, dt: float) -> void:
	if _patrol_state == PatrolState.RETURN:
		_return_along_trail(dt)
		return
	var offset := (player.global_position - global_position).slide(Vector3.UP)
	var distance := offset.length()
	var height_gap := absf(player.global_position.y - global_position.y)
	var within_leash := _inside_leash(player.global_position)
	var in_cone := (
		_patrol_state in [PatrolState.PURSUIT, PatrolState.ATTACK] or distance <= 0.001
		or _facing.dot(offset / distance) >= cos(deg_to_rad(_profile.sight_angle_degrees * 0.5))
	)
	var height_limit := _profile.maximum_height_difference * field_scale
	var detected := distance <= _profile.sight_distance * field_scale and height_gap <= height_limit and in_cone
	# Physical contact can alert an aggressive guard from any side.
	var in_reach := distance <= _profile.attack_distance * field_scale and height_gap <= minf(height_limit, 0.75 * field_scale)
	var clear := _profile.aggressive and within_leash and (detected or in_reach) and _clear_sight(player)
	if clear:
		if _patrol_state == PatrolState.PATROL:
			_return_target = global_position if _profile.return_to_route else _home
			_pursuit_trail.assign([global_position])
			_change_state(PatrolState.PURSUIT)
		elif _patrol_state == PatrolState.SEARCH:
			_change_state(PatrolState.PURSUIT)
		_last_seen = player.global_position
		_unseen_time = 0.0
	elif not within_leash and _patrol_state != PatrolState.PATROL:
		_change_state(PatrolState.RETURN)
	elif _patrol_state == PatrolState.PURSUIT:
		_unseen_time += dt
		if _unseen_time >= _profile.lose_sight_seconds:
			_search_remaining = _profile.search_seconds
			_change_state(PatrolState.SEARCH if _search_remaining > 0.0 else PatrolState.RETURN)

	match _patrol_state:
		PatrolState.PATROL:
			_follow_route(dt)
		PatrolState.PURSUIT:
			if clear and in_reach and _contact_retry <= 0.0:
				_begin_contact(offset, dt)
			else:
				_pursue(_last_seen, dt)
		PatrolState.ATTACK:
			if not clear or not in_reach:
				_contact_retry = CONTACT_RETRY_SECONDS
				_change_state(PatrolState.PURSUIT)
				_play_animation("idle")
			else:
				_face(offset, dt)
				_attack_remaining -= dt
				if _attack_remaining <= 0.0:
					_request_contact()
		PatrolState.SEARCH:
			_search_remaining -= dt
			if _search_remaining <= 0.0:
				_change_state(PatrolState.RETURN)
			elif _arrived(_last_seen):
				_face(_facing.rotated(Vector3.UP, 1.6 * dt), dt)
				_play_animation("idle")
			else:
				_pursue(_last_seen, dt)
		PatrolState.RETURN:
			_return_along_trail(dt)


func _follow_route(dt: float) -> void:
	var size := _generated_route.size() if not _generated_route.is_empty() else _route.size()
	if size == 0:
		_play_animation("idle")
		return
	var target := _route_point(_route_index)
	if size > 1 and _arrived(target):
		if _route_index == size - 1:
			_route_step = -1
		elif _route_index == 0:
			_route_step = 1
		_route_index += _route_step
		target = _route_point(_route_index)
		_path_hint.clear()
	_walk_toward(target, _profile.patrol_speed, dt)


func _route_point(index: int) -> Vector3:
	if not _generated_route.is_empty():
		return _generated_route[index]
	return _route[index].global_position if is_instance_valid(_route[index]) else _home


func _pursue(target: Vector3, dt: float) -> void:
	_walk_toward(target, _profile.pursuit_speed, dt)
	if not _pursuit_trail.is_empty() and global_position.distance_to(_pursuit_trail[-1]) >= 0.32 * field_scale:
		if _pursuit_trail.size() >= 128:
			_pursuit_trail.remove_at(1)
		_pursuit_trail.append(global_position)


func _return_along_trail(dt: float) -> void:
	var return_speed := _profile.patrol_speed if _profile.patrol_speed > 0.0 else _profile.pursuit_speed
	while not _pursuit_trail.is_empty() and _arrived(_pursuit_trail[-1]):
		_pursuit_trail.pop_back()
		_path_hint.clear()
	if not _pursuit_trail.is_empty():
		_walk_toward(_pursuit_trail[-1], return_speed, dt)
	elif not _arrived(_return_target):
		_walk_toward(_return_target, return_speed, dt)
	else:
		_change_state(PatrolState.PATROL)
		_play_animation("idle")


func _change_state(value: PatrolState) -> void:
	_patrol_state = value
	_path_hint.clear()
	_path_retry = 0.0


func _inside_leash(point: Vector3) -> bool:
	return (point - _home).slide(Vector3.UP).length_squared() <= pow(_profile.pursuit_radius * field_scale, 2)


func _arrived(point: Vector3) -> bool:
	return (point - global_position).slide(Vector3.UP).length_squared() <= pow(ARRIVAL_DISTANCE * field_scale, 2)


func _walk_toward(target: Vector3, speed: float, dt: float) -> void:
	while not _path_hint.is_empty() and _arrived(_path_hint[0]):
		_path_hint.remove_at(0)
	var destination := target if _path_hint.is_empty() else _path_hint[0]
	var offset := (destination - global_position).slide(Vector3.UP)
	if speed <= 0.0 or offset.length_squared() <= 0.0001:
		_play_animation("idle")
		return
	var step := offset.limit_length(speed * field_scale * dt)
	var floor: Variant = _walkable_end(global_position, step)
	if floor != null and (_patrol_state not in [PatrolState.PURSUIT, PatrolState.SEARCH] or _inside_leash(floor)):
		global_position = floor
		_face(step, dt)
		_play_walk(speed)
	else:
		_play_animation("idle")
		_path_hint.clear()
		if _path_retry <= 0.0:
			_path_retry = PATH_RETRY_SECONDS
			_path_hint = _path_around(target)


func _path_around(target: Vector3) -> PackedVector3Array:
	var navigation_map := get_world_3d().navigation_map
	if (
		NavigationServer3D.map_get_iteration_id(navigation_map) > 0
		and not NavigationServer3D.map_get_regions(navigation_map).is_empty()
	):
		var points := NavigationServer3D.map_get_path(navigation_map, global_position, target, true)
		while not points.is_empty() and _arrived(points[0]):
			points.remove_at(0)
		if not points.is_empty():
			return points
	# Unbaked maps use the same collidable surface as regular movement.
	# Look around the near obstacle only, at a bounded cadence when blocked.
	var forward := (target - global_position).slide(Vector3.UP).normalized()
	var right := forward.cross(Vector3.UP)
	var stride := maxf(_profile.body_radius * 2.2, 0.48) * field_scale
	var best := PackedVector3Array()
	var best_cost := INF
	for distance: float in [stride, stride * 2.0, stride * 3.0]:
		for side: float in [-1.0, 1.0]:
			var first: Variant = _walkable_end(global_position, right * side * distance, true)
			if first == null:
				continue
			for forward_distance: float in [stride, stride * 2.0, stride * 3.0]:
				var second: Variant = _walkable_end(first, forward * forward_distance, true)
				if second == null:
					continue
				var onward := (target - (second as Vector3)).slide(Vector3.UP)
				if _walkable_end(second, onward.limit_length(stride), true) == null:
					continue
				var cost := distance + forward_distance + onward.length()
				if cost < best_cost:
					best_cost = cost
					best = PackedVector3Array([first, second])
	return best


func _step_height() -> float:
	return _profile.maximum_step_height * field_scale


func _walkable_end(from: Vector3, step: Vector3, inspect_middle := false) -> Variant:
	var step_height := _step_height()
	var floor: Variant = _floor_at(from + step, step_height + 0.035 * field_scale)
	if floor == null or absf(floor.y - from.y) > step_height:
		return null
	if inspect_middle:
		var middle: Variant = _floor_at(from + step * 0.5, step_height + 0.035 * field_scale)
		if middle == null or absf(middle.y - from.y) > step_height or absf(floor.y - middle.y) > step_height:
			return null
	# Full-body sweep above the short rise, then land on the checked floor.
	var rise := maxf(0.0, floor.y - from.y)
	var raised := from + Vector3.UP * (rise + 0.035 * field_scale)
	if test_move(Transform3D(global_basis, raised), step):
		return null
	if rise > 0.0:
		# Confirm enough room to step up underneath a shelf or low ceiling.
		var origin := Transform3D(global_basis, from + Vector3.UP * 0.035 * field_scale)
		if test_move(origin, Vector3.UP * rise):
			return null
	if absf(floor.y - from.y) > 0.02 * field_scale:
		var destination := Transform3D(global_basis, floor + Vector3.UP * 0.035 * field_scale)
		if test_move(destination, Vector3.ZERO, null, safe_margin, true):
			return null
	return floor


func _floor_at(at: Vector3, tolerance: float) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * tolerance, at - Vector3.UP * tolerance, WORLD_LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.normal.y >= cos(floor_max_angle):
		return hit.position
	# A ray on a coplanar box seam may return its side. Require matching support
	# on both sides, as with the field projection's midpoint check.
	var offset := Vector3(0.001, 0.0, 0.001) * field_scale
	query.from += offset
	query.to += offset
	var near := get_world_3d().direct_space_state.intersect_ray(query)
	if near.is_empty() or near.normal.y < cos(floor_max_angle):
		return null
	query.from -= offset * 2.0
	query.to -= offset * 2.0
	var far := get_world_3d().direct_space_state.intersect_ray(query)
	if far.is_empty() or far.normal.y < cos(floor_max_angle) or not is_equal_approx(near.position.y, far.position.y):
		return null
	return Vector3(at.x, near.position.y, at.z)


func _clear_sight(player: EmberPlayer) -> bool:
	var eye := Vector3.UP * _profile.eye_height * field_scale
	var ray := PhysicsRayQueryParameters3D.create(global_position + eye, player.global_position + eye, WORLD_LAYER, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _face(direction: Vector3, dt: float) -> void:
	if direction.length_squared() <= 0.0001:
		return
	_facing = direction.normalized()
	_visual.rotation.y = lerp_angle(_visual.rotation.y,
		ActorFacing.local_yaw(_visual, _facing, -1.0), minf(1.0, 14.0 * dt))


func _play_walk(speed: float) -> void:
	var pursuit := _patrol_state in [PatrolState.PURSUIT, PatrolState.SEARCH]
	var has_run := _motion != null and _motion.has_animation(_clips.get("run", &""))
	var rate := speed / maxf(0.1, _profile.patrol_speed)
	_play_animation("run" if pursuit and has_run else "walk", 1.0 if pursuit and has_run else clampf(rate, 0.5, 2.0))


func _play_animation(slot: String, speed := 1.0) -> void:
	if _motion == null:
		return
	var clip: StringName = _clips.get(slot, &"")
	if clip.is_empty() or not _motion.has_animation(clip):
		if _motion.is_playing():
			_motion.pause()
		return
	_motion.speed_scale = speed
	if _motion.current_animation != clip or not _motion.is_playing():
		_motion.play(clip, 0.12)


var _combat_motion_mode := Node.PROCESS_MODE_INHERIT
var _combat_visual_yaw := 0.0


func enter_combat_pose() -> void:
	_combat_visual_yaw = _visual.rotation.y
	if not is_instance_valid(_motion):
		return
	_combat_motion_mode = _motion.process_mode
	_motion.process_mode = Node.PROCESS_MODE_ALWAYS
	play_combat_clip(&"idle")


func leave_combat_pose() -> void:
	_visual.rotation.y = _combat_visual_yaw
	if is_instance_valid(_motion):
		_motion.process_mode = _combat_motion_mode


func play_combat_clip(clip: StringName, world_speed := 0.0) -> void:
	var walk_rate := clampf(world_speed / maxf(0.1, _profile.patrol_speed * field_scale), 0.65, 2.2)
	_play_animation(String(clip), 2.4 if clip == &"attack" else walk_rate if clip == &"walk" else 1.0)
	if is_instance_valid(_motion):
		_motion.advance(0.0)


func face_combat_direction(direction: Vector3) -> void:
	_visual.rotation.y = ActorFacing.local_yaw(_visual, direction, -1.0)


func combat_forward() -> Vector3:
	return ActorFacing.world_forward(_visual, -1.0)


func _refresh_prompt(player: EmberPlayer) -> void:
	var close := (player.global_position - global_position).slide(Vector3.UP).length() < (_profile.sight_distance + 2.0) * field_scale
	var action := ""
	if close:
		match _patrol_state:
			PatrolState.PURSUIT: action = "заметил тебя"
			PatrolState.ATTACK: action = "атакует"
			PatrolState.RETURN: action = "возвращается"
			PatrolState.SEARCH: action = "ищет"
			_: action = "патруль" if _generated_route.size() > 1 or _route.size() > 1 else "на страже"
	var text := field_display_name if action.is_empty() else "%s · %s" % [field_display_name, action]
	if _label.text != text:
		_label.text = text
	_label.modulate = Color("ffab72") if _patrol_state in [PatrolState.PURSUIT, PatrolState.ATTACK] else Color.WHITE


func _begin_contact(offset: Vector3, dt: float) -> void:
	_change_state(PatrolState.ATTACK)
	_face(offset, dt)
	_play_animation("attack")
	_attack_remaining = attack_windup_override if attack_windup_override >= 0.0 else _profile.attack_windup_seconds
	if _attack_remaining <= 0.0:
		_request_contact()


func _request_contact() -> void:
	_contact_retry = CONTACT_RETRY_SECONDS
	_engaging = true
	_enter_battle.call_deferred("enemy")


func _host_is_valid() -> bool:
	var host := get_parent()
	return host != null and host.has_method("field_spawn_is_open") and host.has_method("engage")


func _available(progress: EmberExploreState) -> bool:
	return (
		_respawn_at_msec == 0 and _host_is_valid() and get_parent().field_spawn_is_open()
		and (available_flag_id.is_empty() or bool(progress.flags.get(available_flag_id, false)))
		and (defeat_flag_id.is_empty() or not bool(progress.flags.get(defeat_flag_id, false)))
	)


func _set_field_visible(enabled: bool) -> void:
	if visible != enabled:
		visible = enabled
	var layer := FIELD_ENEMY_LAYER if enabled else 0
	if collision_layer != layer:
		collision_layer = layer
	if _motion != null and _motion.active != enabled:
		_motion.active = enabled


func field_ready_for_battle() -> bool:
	var progress := get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	return progress != null and _spawn_placed and _respawn_loaded and _available(progress)


func schedule_field_respawn(progress: EmberExploreState) -> void:
	var delay := float(get_parent().get("respawn_delay_seconds"))
	var respawns := not _respawn_key.is_empty() and bool(get_parent().get("field_respawn_enabled"))
	_respawn_at_msec = ceili((Time.get_unix_time_from_system() + delay) * 1000.0) if respawns else -1
	_respawn_loaded = true
	if not _respawn_key.is_empty():
		progress.set_flag(_respawn_key, _respawn_at_msec, false)
	_engaging = false
	_set_field_visible(false)


func _try_respawn(player: EmberPlayer, progress: EmberExploreState) -> void:
	var player_distance := (player.global_position - _home).slide(Vector3.UP).length()
	if Time.get_unix_time_from_system() * 1000.0 < _respawn_at_msec or player_distance < 2.5 * field_scale:
		return
	if _floor_at(_home, _step_height() + 0.035 * field_scale) == null:
		return
	global_position = _home
	reset_physics_interpolation()
	_respawn_at_msec = 0
	progress.clear_flags([_respawn_key], false)
	_change_state(PatrolState.PATROL)
	_route_index = 0
	_route_step = 1
	_pursuit_trail.clear()
	_contact_retry = 0.0
	_facing = _original_facing
	_visual.rotation.y = 0.0


func can_receive_field_strike(player: EmberPlayer) -> bool:
	return (
		is_visible_in_tree() and not _engaging and is_instance_valid(player)
		and player.global_position.distance_to(global_position) <= float(get_parent().get("cell_size")) * 2.0
		and _clear_sight(player)
	)


func strike() -> Error:
	var player := get_tree().current_scene.get("_player") as EmberPlayer
	return receive_field_spell(player) if can_receive_field_strike(player) else ERR_UNAVAILABLE


func field_spell_aim_point() -> Vector3:
	return global_position + Vector3.UP * _profile.eye_height * field_scale


func receive_field_spell(player: EmberPlayer, attacker_id := "") -> Error:
	if not is_visible_in_tree() or _engaging or not is_instance_valid(player):
		return ERR_UNAVAILABLE
	var direction := (player.global_position - global_position).slide(Vector3.UP).normalized()
	return start_battle("rear" if _facing.dot(direction) < -0.5 else "player", attacker_id)


func start_battle(advantage: String, attacker_id := "") -> Error:
	if _engaging or not field_ready_for_battle():
		return ERR_UNAVAILABLE
	_engaging = true
	return _enter_battle(advantage, attacker_id)


func _enter_battle(advantage: String, attacker_id := "") -> Error:
	var world := get_tree().current_scene
	var player := world.get("_player") as EmberPlayer if world != null else null
	var host := get_parent()
	if player == null or not host.field_entry_ready() or not field_ready_for_battle():
		_engaging = false
		_change_state(PatrolState.PURSUIT if advantage == "enemy" else PatrolState.PATROL)
		return ERR_BUSY
	var enemy_opening := advantage == "enemy"
	if enemy_opening:
		attacker_id = combat_unit_id
	elif attacker_id.is_empty():
		attacker_id = player.controlled_hero_id
	_play_animation("idle")
	var impact := player.global_position if enemy_opening else global_position
	var result: Error = host.engage(advantage, attacker_id, impact, self if enemy_opening else null)
	if result != OK:
		_engaging = false
		_change_state(PatrolState.PURSUIT if enemy_opening else PatrolState.PATROL)
		var hud := world.get("_hud") as Label
		if result != ERR_BUSY and hud != null:
			hud.text = host.last_error
	return result


func _get_configuration_warnings() -> PackedStringArray:
	if unit == null or unit.field_profile == null:
		return ["Выберите боевую карточку с профилем полевого противника."]
	if not _host_is_valid():
		return ["Поместите противника внутрь его общей боевой встречи."]
	return []
