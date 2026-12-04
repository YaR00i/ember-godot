class_name EmberPartyFollowers
extends Node3D
## Lightweight exploration-only projection of the persistent party.
## The leader remains the sole CharacterBody/controller. The trail guides companions
## through bottlenecks and supplies a fallback for their individual routes.

signal mode_changed(mode: String, label: String)

const ZoneRules := preload("res://scripts/ember_object_zone_rules.gd")
const PartyState := preload("res://scripts/ember_party_state.gd")
const HeroScale := preload("res://scripts/ember_exploration_hero_scale.gd")
const WaterContact := preload("res://scripts/ember_water_contact_3d.gd")
const HeroVisual := preload("res://scripts/ember_hoshi_visual.gd")
const ActorFacing := preload("res://scripts/ember_actor_facing.gd")

const FORMATION_SPACING := 0.56
const REST_DELAY := 0.8
const REST_COVER_DELAY := 0.9
const SAME_LEVEL_MARGIN := 0.38
const REST_APPROACH_TIMEOUT := 2.6
const INTEREST_GROUP := &"ember_party_interest"
const INTEREST_DELAY := 2.8
const INTEREST_COOLDOWN := 20.0
const INTEREST_RANGE := 3.8
const INTEREST_DURATION := 4.8
const WALK_SIDES := [-1.0, 1.0, -1.0]
const WALK_LAGS := [0.76, 1.08, 1.85]
const MODE_TRAIN := "train"
const MODE_FORMATION := "formation"
const MODES: Array[String] = [MODE_FORMATION, MODE_TRAIN]
const HERO_COLORS := {
	"protagonist": Color("ffac5a"),
	"mira": Color("65cfe1"),
	"orik": Color("7ad9b0"),
	"sena": Color("c9a4ff"),
}

var leader: Node3D
var progress_state: EmberExploreState
var tile_size := 16.0
var mode := MODE_FORMATION
var active_hero_id := PartyState.LEADER_ID

var _followers: Array[Node3D] = []
var _visuals: Dictionary = {}
var _trail: Array[Vector3] = []
var _last_sample_position := Vector3.ZERO
var _last_leader_position := Vector3.ZERO
var _last_forward := Vector3(0.0, 0.0, -1.0)
var _elapsed := 0.0
var _formation_forward := Vector3.FORWARD
var _last_motion_time := 0.0
var _rest_number := -1
var _resting := false
var _rest_targets: Dictionary[Node3D, Vector3] = {}
var _rest_steps: Dictionary[Node3D, float] = {}
var _rest_target_since: Dictionary[Node3D, float] = {}
var _rest_retry_at: Dictionary[Node3D, float] = {}
var _covered_since: Dictionary[Node3D, float] = {}
var _try_interest_at := INF
var _next_interest_at := 0.0
var _interest_visitor: Node3D
var _interest_marker: Marker3D
var _interest_destination := Vector3.ZERO
var _interest_until := 0.0
var _settle_after_switch := 0.0
var _hold_anchor: WeakRef
var _hold_hero_id := ""
var _hold_completion_flag := ""
var _hold_recovery_area: WeakRef
var _hold_position: Variant = null
var _rejoin_hero_id := ""
var _rejoin_area: WeakRef
var _pipe_follower_basis: Dictionary = {}


func _ready() -> void:
	if progress_state == null:
		progress_state = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if progress_state != null:
		mode = normalized_mode(progress_state.party_follow_mode)
		active_hero_id = _normalized_hero_id(progress_state.exploration_leader_id)
		if not progress_state.progress_changed.is_connected(_refresh_labels):
			progress_state.progress_changed.connect(_refresh_labels)
		if not progress_state.exploration_leader_changed.is_connected(_on_exploration_leader_changed):
			progress_state.exploration_leader_changed.connect(_on_exploration_leader_changed)
	_build_followers()
	reset_to_leader()
	mode_changed.emit(mode, mode_label())


func _exit_tree() -> void:
	if progress_state != null and progress_state.progress_changed.is_connected(_refresh_labels):
		progress_state.progress_changed.disconnect(_refresh_labels)
	if progress_state != null and progress_state.exploration_leader_changed.is_connected(_on_exploration_leader_changed):
		progress_state.exploration_leader_changed.disconnect(_on_exploration_leader_changed)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(leader) or _followers.is_empty():
		return
	if is_instance_valid(leader.get("zipline")) or leader.get("flight_motion") != null:
		return
	_elapsed += maxf(0.0, delta)
	_settle_after_switch = maxf(0.0, _settle_after_switch - delta)
	_record_leader_position()
	_update_formation(delta)
	var completed := (
		_hold_recovery_area != null and progress_state != null
		and bool(progress_state.flags.get(_hold_completion_flag, false))
	)
	if completed:
		_rejoin_hero_id = _hold_hero_id
		_rejoin_area = _hold_recovery_area
	var hold_target := _valid_hold_target()
	if hold_target == null:
		release_hold()
	_update_interest(hold_target)
	var occupied: Array[Vector3] = []
	if is_instance_valid(_interest_visitor):
		occupied.append(_interest_destination)
	for index in _followers.size():
		var follower := _followers[index]
		var previous := follower.global_position
		if hold_target != null and follower.get_meta("hero_id") == _hold_hero_id:
			var destination: Vector3 = _hold_position if _hold_position is Vector3 else hold_target.global_position
			if _formation_path_is_clear(follower.global_position, destination):
				var moving := follower.global_position.distance_to(destination) > 0.25
				follower.global_position = follower.global_position.move_toward(destination, tile_size * 3.2 * delta)
				_face_motion(follower, previous, delta)
				_animate_visual(follower, index, moving, delta, previous)
				occupied.append(follower.global_position)
				continue
			release_hold()
		var visiting := follower == _interest_visitor
		var target := _interest_destination if visiting else target_for(index, occupied)
		var rejoining := false
		if follower.get_meta("hero_id") == _rejoin_hero_id:
			var bank_target := _grounded(leader.global_position)
			var area := _rejoin_area.get_ref() as Area3D
			var crossed := ZoneRules.in_companion_recovery_area(area, follower.global_position)
			if (area == null or crossed) and _horizontal_distance(follower.global_position, leader.global_position) <= tile_size * 0.68:
				_rejoin_hero_id = ""
				_rejoin_area = null
			elif bank_target.is_finite() and _formation_path_is_clear(follower.global_position, bank_target):
				target = bank_target
				rejoining = true
		var separation := _horizontal_distance(previous, leader.global_position) / tile_size
		if separation > 10.0 and _settle_after_switch <= 0.0:
			follower.global_position = target
			follower.reset_physics_interpolation()
			previous = target
		else:
			var use_rest_pace := (visiting or _rest_targets.has(follower)) and not rejoining
			_walk_toward(follower, target, _lag_for(index), delta, use_rest_pace)
		_face_motion(follower, previous, delta)
		if visiting and _horizontal_distance(follower.global_position, target) < tile_size * 0.12:
			var look := -_interest_marker.global_basis.z
			follower.rotation.y = lerp_angle(follower.rotation.y, atan2(look.x, look.z), 1.0 - exp(-6.0 * delta))
		_animate_visual(follower, index, _horizontal_distance(previous, follower.global_position) > tile_size * 0.0006, delta, previous)
		if not visiting:
			occupied.append(target)


func ride_zipline(route: Node3D, elapsed: float) -> int:
	for index in _followers.size():
		var rider_time := elapsed - float(index + 1) * float(route.follower_delay())
		if rider_time >= 0.0:
			var follower := _followers[index]
			follower.global_position = route.rider_position(rider_time)
			if route.is_pipe():
				if not _pipe_follower_basis.has(follower):
					_pipe_follower_basis[follower] = follower.global_basis
				follower.global_basis = route.rider_basis(rider_time)
	return _followers.size()


func ride_vine_trail(samples: Array[Vector3], follow_delay: float) -> int:
	for index in _followers.size():
		var lag := roundi(float(index + 1) * follow_delay * Engine.physics_ticks_per_second)
		var sample_index := samples.size() - 1 - lag
		if sample_index >= 0:
			_followers[index].global_position = samples[sample_index]
	return _followers.size()


func request_hold(anchor: Node3D, hero_id: String, completion_flag: String, recovery_area: Area3D = null) -> bool:
	if not can_interrupt_hold() or progress_state == null or not is_instance_valid(anchor):
		return false
	if (hero_id not in progress_state.active_hero_ids or progress_state.combat_party_locked
			or bool(progress_state.flags.get(completion_flag, false))):
		return false
	var direct := hero_id == active_hero_id
	if direct:
		if not is_instance_valid(leader) or leader.global_position.distance_to(anchor.global_position) > tile_size * 1.25:
			return false
	else:
		var follower := _visuals.get(hero_id) as Node3D
		if not is_instance_valid(follower) or follower not in _followers:
			return false
		if (follower.global_position.distance_to(anchor.global_position) > tile_size * 4.0
				or not _formation_path_is_clear(follower.global_position, anchor.global_position)):
			return false
		_forget_rest_position(follower)
	_hold_anchor = weakref(anchor)
	_hold_hero_id = hero_id
	_hold_completion_flag = completion_flag
	_hold_recovery_area = weakref(recovery_area) if recovery_area != null else null
	_hold_position = leader.global_position if direct else null
	return true


func assigned_to(anchor: Node3D) -> bool:
	return anchor != null and _valid_hold_target() == anchor


func holding_at(anchor: Node3D) -> bool:
	if not assigned_to(anchor):
		return false
	if _hold_hero_id == active_hero_id:
		return true
	var follower := _visuals.get(_hold_hero_id) as Node3D
	var destination: Vector3 = _hold_position if _hold_position is Vector3 else anchor.global_position
	return is_instance_valid(follower) and follower.global_position.distance_to(destination) <= 0.25


func leader_holds(anchor: Node3D) -> bool:
	return _hold_hero_id == active_hero_id and assigned_to(anchor)


func interrupt_leader_hold() -> bool:
	if _hold_hero_id != active_hero_id or _valid_hold_target() == null:
		return true
	if not can_interrupt_hold():
		return false
	release_hold()
	return true


func release_hold() -> void:
	_hold_anchor = null
	_hold_hero_id = ""
	_hold_completion_flag = ""
	_hold_recovery_area = null
	_hold_position = null


func can_interrupt_hold() -> bool:
	if _hold_recovery_area == null or not is_instance_valid(leader) or not is_instance_valid(progress_state):
		return true
	if bool(progress_state.flags.get(_hold_completion_flag, false)):
		return true
	var area := _hold_recovery_area.get_ref() as Area3D
	return not ZoneRules.in_companion_recovery_area(area, leader.global_position)


func _valid_hold_target() -> Node3D:
	if _hold_anchor == null or not is_instance_valid(leader) or progress_state == null:
		return null
	var anchor := _hold_anchor.get_ref() as Node3D
	if anchor == null or not anchor.is_inside_tree() or progress_state.combat_party_locked:
		return null
	if _hold_hero_id not in progress_state.active_hero_ids:
		return null
	if bool(progress_state.flags.get(_hold_completion_flag, false)):
		return null
	if _hold_hero_id == active_hero_id:
		if _hold_position is Vector3 and leader.global_position.distance_to(_hold_position) <= tile_size * 0.5:
			return anchor
		return null
	return anchor if not can_interrupt_hold() or leader.global_position.distance_to(anchor.global_position) <= tile_size * 8.0 else null


func toggle_mode() -> String:
	return set_mode(MODE_TRAIN if mode == MODE_FORMATION else MODE_FORMATION)


func set_mode(value: String) -> String:
	var normalized := normalized_mode(value)
	if normalized == mode:
		return mode
	mode = normalized
	_clear_rest()
	_last_motion_time = _elapsed
	if progress_state != null:
		progress_state.set_party_follow_mode(mode)
	mode_changed.emit(mode, mode_label())
	return mode


func set_active_hero(hero_id: String) -> String:
	var clean_id := _normalized_hero_id(hero_id)
	if clean_id == active_hero_id:
		return active_hero_id
	_rejoin_hero_id = ""
	_rejoin_area = null
	var previous_id := active_hero_id
	var incoming := _visuals.get(clean_id) as Node3D
	var outgoing_position := leader.global_position
	var outgoing_yaw: float = atan2(_last_forward.x, _last_forward.z)
	var can_transfer := is_instance_valid(incoming) and incoming.visible
	can_transfer = can_transfer and (progress_state == null or not progress_state.has_pending_spawn_restore())
	var hold_target := _valid_hold_target()
	if not can_transfer or hold_target == null or (clean_id == _hold_hero_id and not holding_at(hold_target)):
		release_hold()
	elif previous_id == _hold_hero_id:
		_hold_position = outgoing_position
	elif clean_id == _hold_hero_id:
		_hold_position = incoming.global_position
	if leader is EmberPlayer:
		var player := leader as EmberPlayer
		outgoing_yaw = atan2(player.interaction_forward().x, player.interaction_forward().z)
		if can_transfer and player.can_take_over_companion():
			player.take_over_companion(incoming.global_position, incoming.global_basis.z.normalized())
			_last_forward = incoming.global_basis.z.normalized()
			_seed_trail()
			_settle_after_switch = 0.9
	active_hero_id = clean_id
	_sync_active_roster()
	var outgoing := _visuals.get(previous_id) as Node3D
	if is_instance_valid(outgoing) and outgoing.visible:
		outgoing.global_position = outgoing_position
		outgoing.rotation.y = outgoing_yaw
		outgoing.reset_physics_interpolation()
	return active_hero_id


func mode_label() -> String:
	return "Паровозик" if mode == MODE_TRAIN else "Живая формация"


func combat_world_actors() -> Dictionary:
	# Read-only identities for the existing in-world battle presentation.
	var result := {}
	for follower in _followers:
		if is_instance_valid(follower) and follower.visible:
			result[str(follower.get_meta("hero_id", ""))] = follower
	return result


func target_for(index: int, occupied: Array[Vector3] = []) -> Vector3:
	if not is_instance_valid(leader):
		return Vector3.ZERO
	var clean_index := clampi(index, 0, maxi(0, _followers.size() - 1))
	var lag := _lag_for(clean_index)
	if mode == MODE_TRAIN:
		return _trail_point(tile_size * lag)
	if _followers.is_empty():
		return leader.global_position
	var follower := _followers[clean_index]
	if _resting:
		var rest_target := _rest_target_for(follower, clean_index, occupied)
		if rest_target.is_finite():
			return rest_target

	var anchor := _trail_point(lag * tile_size)
	var right := _formation_right()
	var side := float(WALK_SIDES[clean_index])
	var width := 1.00 + 0.11 * _hero_index(follower)
	if _trail.size() == 1 or _horizontal_distance(anchor, leader.global_position) < tile_size * 0.48:
		anchor = leader.global_position - _formation_forward * tile_size * lag
	for offset in [width, width * 0.58, 0.0]:
		var candidate := _grounded(anchor + right * side * tile_size * offset)
		var near_seed_height := _trail.size() > 1 or absf(candidate.y - leader.global_position.y) <= tile_size * SAME_LEVEL_MARGIN
		if near_seed_height and _formation_space_available(candidate, occupied):
			if _formation_path_is_clear(anchor, candidate):
				if _trail.size() > 1 or _formation_path_is_clear(leader.global_position, candidate):
					return candidate
	# At spawn, check both shoulders and the forward bank before falling back to the trail.
	if _trail.size() == 1:
		for offset in [right * side, -right * side, _formation_forward + right * side, _formation_forward - right * side]:
			var candidate := _grounded(leader.global_position + offset * tile_size * 0.83)
			if _valid_rest_position(candidate, leader.global_position, occupied):
				return candidate
	else:
		for step in range(7):
			var candidate := _grounded(_trail_point((lag + step * FORMATION_SPACING) * tile_size))
			if _formation_space_available(candidate, occupied):
				return candidate

	return follower.global_position


func _update_formation(delta: float) -> void:
	if mode == MODE_TRAIN:
		return
	# Turns are shared by the group and blend over several steps.
	var yaw := lerp_angle(atan2(_formation_forward.x, _formation_forward.z), atan2(_last_forward.x, _last_forward.z), 1.0 - exp(-5.0 * delta))
	_formation_forward = Vector3(sin(yaw), 0.0, cos(yaw))
	if _resting or _settle_after_switch > 0.0 or _elapsed - _last_motion_time < REST_DELAY:
		return
	_resting = true
	_rest_number += 1
	_try_interest_at = maxf(_elapsed + INTEREST_DELAY, _next_interest_at)


func _update_interest(hold_target: Node3D) -> void:
	if not _resting:
		return
	var unavailable := hold_target != null or not _rejoin_hero_id.is_empty()
	if leader is EmberPlayer:
		var player := leader as EmberPlayer
		unavailable = unavailable or not player.is_on_floor() or player._ui_blocks_movement()
	if progress_state != null:
		unavailable = unavailable or progress_state.combat_party_locked
	if unavailable or _elapsed > _interest_until or not _interest_is_available(_interest_marker):
		_end_interest()
	if unavailable or _elapsed < _try_interest_at:
		return
	_try_interest_at = INF
	if _elapsed - _last_motion_time > 6.0:
		return

	var best_distance := INF
	for node in get_tree().get_nodes_in_group(INTEREST_GROUP):
		var marker := node as Marker3D
		if not _interest_is_available(marker):
			continue
		var distance := _horizontal_distance(leader.global_position, marker.global_position)
		if distance > tile_size * INTEREST_RANGE or absf(marker.global_position.y - leader.global_position.y) > tile_size * SAME_LEVEL_MARGIN:
			continue
		var destination := _grounded(marker.global_position)
		if not destination.is_finite():
			continue
		for follower in _followers:
			var at := follower.global_position
			var travel := _horizontal_distance(at, destination)
			if not _rest_targets.has(follower) or _horizontal_distance(at, _rest_targets[follower]) > tile_size * 0.20:
				continue
			if travel < tile_size * 0.50 or travel > tile_size * INTEREST_RANGE:
				continue
			var score := distance + travel * 0.40
			if score >= best_distance:
				continue
			var others: Array[Vector3] = []
			for other in _followers:
				if other != follower:
					others.append(other.global_position)
					if _rest_targets.has(other):
						others.append(_rest_targets[other])
			if not _valid_rest_position(destination, at, others):
				continue
			var path_clear := true
			for fraction in [0.25, 0.75]:
				var probe := at.lerp(destination, fraction)
				var floor_at := _grounded(probe)
				if not floor_at.is_finite() or absf(floor_at.y - probe.y) > tile_size * SAME_LEVEL_MARGIN:
					path_clear = false
					break
			if path_clear:
				best_distance = score
				_interest_visitor = follower
				_interest_marker = marker
				_interest_destination = destination
	if is_instance_valid(_interest_visitor):
		_interest_until = _elapsed + INTEREST_DURATION
		_next_interest_at = _elapsed + INTEREST_COOLDOWN
		_rest_steps.clear()


func _interest_is_available(marker: Marker3D) -> bool:
	return is_instance_valid(marker) and marker.is_visible_in_tree() and (
		not marker.has_method("can_visit") or bool(marker.can_visit(progress_state))
	)


func _end_interest() -> void:
	if is_instance_valid(_interest_visitor):
		_forget_rest_position(_interest_visitor)
	_interest_visitor = null
	_interest_marker = null


func _clear_rest() -> void:
	_end_interest()
	_resting = false
	_try_interest_at = INF
	_rest_targets.clear()
	_rest_steps.clear()
	_rest_target_since.clear()
	_rest_retry_at.clear()
	_covered_since.clear()


func _forget_rest_position(follower: Node3D) -> void:
	_rest_targets.erase(follower)
	_rest_steps.erase(follower)
	_rest_target_since.erase(follower)
	_covered_since.erase(follower)


func _formation_right() -> Vector3:
	return Vector3(-_formation_forward.z, 0.0, _formation_forward.x)


func _rest_target_for(follower: Node3D, index: int, occupied: Array[Vector3]) -> Vector3:
	var at := follower.global_position
	if not _rest_targets.has(follower):
		if _elapsed < _rest_retry_at.get(follower, 0.0):
			return Vector3.INF
		var spot := _choose_rest_position(follower, index, occupied)
		if not spot.is_finite():
			# A companion still rounding the corner needs the trail, even after
			# the player has stopped on the other side.
			_rest_retry_at[follower] = _elapsed + 0.45
			return Vector3.INF
		_rest_targets[follower] = spot
		_rest_target_since[follower] = _elapsed
		if _elapsed >= _next_interest_at:
			if _followers.size() > 1 and index != posmod(_rest_number + 1, _followers.size()):
				_rest_steps[follower] = _elapsed + 4.0 + 1.35 * _hero_index(follower)
			elif _followers.size() == 1 and posmod(_rest_number, 2) == 0:
				_rest_steps[follower] = _elapsed + 5.0
		return _rest_targets[follower]

	var target := _rest_targets[follower]
	if _horizontal_distance(at, target) > tile_size * 0.09:
		if _elapsed - _rest_target_since[follower] < REST_APPROACH_TIMEOUT:
			return target
		_forget_rest_position(follower)
		_rest_retry_at[follower] = _elapsed + 0.45
		return Vector3.INF
	if _covers_leader(at):
		if not _covered_since.has(follower):
			_covered_since[follower] = _elapsed
	else:
		_covered_since.erase(follower)
	var covering: bool = _elapsed - _covered_since.get(follower, _elapsed) >= REST_COVER_DELAY
	var timed_step: bool = _elapsed >= _rest_steps.get(follower, INF)
	if covering or timed_step:
		_rest_steps.erase(follower)
		# Hold off before reconsidering a spot during a long camera orbit.
		if covering:
			_covered_since[follower] = _elapsed + 2.0
		var new_spot := _rest_step(at, index, occupied, covering)
		_rest_targets[follower] = new_spot
		_rest_target_since[follower] = _elapsed
		return new_spot
	return target


func _choose_rest_position(follower: Node3D, index: int, occupied: Array[Vector3]) -> Vector3:
	var at := follower.global_position
	var origin := leader.global_position
	var side := _formation_right() * float(WALK_SIDES[index])
	var forward := _formation_forward
	# Only one companion picks a place slightly ahead. Others can keep their
	# current place or find a nearby shoulder.
	var leads_at_rest := index == posmod(_rest_number, _followers.size())
	if leads_at_rest:
		for offset in [0.97, 1.35]:
			var ahead := _grounded(origin + (side * offset + forward * 0.61) * tile_size)
			if _valid_rest_position(ahead, at, occupied):
				return ahead
	if _horizontal_distance(at, origin) <= tile_size * 1.72 and _valid_rest_position(at, at, occupied):
		return at

	var depth := -0.22 if index < 2 else -1.18
	var offsets := [side * 1.25 + forward * depth, side * 0.90 - forward * 0.80, side * 1.18 + forward * 0.25, -forward * (1.30 + index * 0.44)]
	for offset: Vector3 in offsets:
		var candidate := _grounded(origin + offset * tile_size)
		if _valid_rest_position(candidate, at, occupied):
			return candidate
	# At a dead end keep a reachable point on the trail or wait on this side.
	for step in range(7):
		var waypoint := _grounded(_trail_point(tile_size * (_lag_for(index) + step * FORMATION_SPACING)))
		if _valid_rest_position(waypoint, at, occupied):
			return waypoint
	return Vector3.INF


func _rest_step(at: Vector3, index: int, occupied: Array[Vector3], covering: bool) -> Vector3:
	var side := _formation_right() * float(WALK_SIDES[index])
	if covering:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			side = camera.global_basis.x
			if side.dot(at - leader.global_position) < 0.0:
				side = -side
	var forward := _formation_forward
	for shift: Vector3 in [side * 0.52 + forward * 0.19, side * 0.20 - forward * 0.50, forward * 0.54]:
		var candidate := _grounded(at + shift * tile_size)
		if _horizontal_distance(candidate, leader.global_position) < tile_size * 2.05 and _valid_rest_position(candidate, at, occupied):
			return candidate
	return at


func _valid_rest_position(candidate: Vector3, from: Vector3, occupied: Array[Vector3]) -> bool:
	if not _formation_space_available(candidate, occupied) or _covers_leader(candidate):
		return false
	if absf(candidate.y - leader.global_position.y) > tile_size * SAME_LEVEL_MARGIN:
		return false
	# Check the actual approach as well as the space around the leader. An
	# open-looking opposite bank or a place behind a rock is not a rest spot.
	if not _formation_path_is_clear(leader.global_position, candidate) or not _formation_path_is_clear(from, candidate):
		return false
	if _horizontal_distance(from, candidate) <= tile_size * 0.12:
		return true
	var midpoint := _grounded(from.lerp(candidate, 0.5))
	if not midpoint.is_finite() or absf(midpoint.y - (from.y + candidate.y) * 0.5) > tile_size * SAME_LEVEL_MARGIN:
		return false
	return _keeps_clear(from, midpoint, leader.global_position, FORMATION_SPACING)


func _formation_space_available(candidate: Vector3, occupied: Array[Vector3]) -> bool:
	if not candidate.is_finite() or _horizontal_distance(candidate, leader.global_position) < tile_size * FORMATION_SPACING:
		return false
	for other in occupied:
		if _horizontal_distance(candidate, other) < tile_size * FORMATION_SPACING:
			return false
	return true


func _hero_index(follower: Node3D) -> int:
	return PartyState.HERO_IDS.find(str(follower.get_meta("hero_id")))


func _lag_for(index: int) -> float:
	if mode == MODE_TRAIN:
		return 0.78 + float(index) * 0.72
	return WALK_LAGS[index]


func _covers_leader(at: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var gap := at - leader.global_position
	if camera.global_basis.z.dot(gap) <= 0.0:
		return false
	# Compare the bodies on the camera plane. Ground separation alone can
	# leave a foreground companion drawn directly over the controlled hero.
	return absf(camera.global_basis.x.dot(gap)) < tile_size * 0.42 and absf(camera.global_basis.y.dot(gap)) < tile_size * 0.54


func _grounded(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * tile_size * 0.37, point - Vector3.UP * tile_size * 0.62, 1,
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
		return Vector3.INF
	return hit.position


func _walk_toward(follower: Node3D, target: Vector3, trail_distance: float, delta: float, resting: bool) -> void:
	var at := follower.global_position
	var gap := _horizontal_distance(at, target)
	if gap < tile_size * (0.075 if resting else 0.10):
		return
	if not _formation_path_is_clear(at, target):
		# The leader has already proved there is a route along these points.
		# Look back along it until the follower has clear space to take a step.
		target = at
		for step in range(10):
			var waypoint := _trail_point(tile_size * (trail_distance + float(step) * 0.44))
			if _horizontal_distance(at, waypoint) > tile_size * 0.10 and _formation_path_is_clear(at, waypoint):
				target = waypoint
				break
	var acceleration := 4.7 + 0.24 * _hero_index(follower)
	var pace := clampf(gap / tile_size * acceleration, 0.4, 1.65 if resting else 4.6)
	var next := _grounded(at.move_toward(target, tile_size * pace * delta))
	if not next.is_finite() or absf(next.y - at.y) > tile_size * 0.34 or not _formation_path_is_clear(at, next):
		return
	if not _keeps_clear(at, next, leader.global_position, 0.38):
		return
	if mode == MODE_FORMATION:
		for other in _followers:
			if other != follower and not _keeps_clear(at, next, other.global_position, 0.44):
				return
	follower.global_position = next


func _keeps_clear(at: Vector3, next: Vector3, actor: Vector3, clearance: float) -> bool:
	var space := minf(tile_size * clearance, _horizontal_distance(at, actor))
	return _horizontal_distance(next, actor) + 0.0001 >= space


func _face_motion(follower: Node3D, previous: Vector3, delta: float) -> void:
	var motion := follower.global_position - previous
	if Vector2(motion.x, motion.z).length() > tile_size * 0.0006:
		var desired_yaw := ActorFacing.local_yaw(follower, motion)
		follower.rotation.y = lerp_angle(follower.rotation.y, desired_yaw, 1.0 - exp(-9.0 * delta))


func reset_to_leader() -> void:
	release_hold()
	_rejoin_hero_id = ""
	_rejoin_area = null
	for follower in _pipe_follower_basis:
		if is_instance_valid(follower):
			follower.global_basis = _pipe_follower_basis[follower]
	_pipe_follower_basis.clear()
	if not is_instance_valid(leader):
		return
	_seed_trail()
	var occupied: Array[Vector3] = []
	for index in _followers.size():
		var target := target_for(index, occupied)
		_followers[index].global_position = target
		_followers[index].reset_physics_interpolation()
		occupied.append(target)


func resume_from_battle_positions() -> void:
	if is_instance_valid(leader):
		_seed_trail()
		# A wide battlefield can leave a companion farther away than the usual
		# formation. Give it time to walk back before applying catch-up.
		_settle_after_switch = maxf(_settle_after_switch, 3.0)


func _seed_trail() -> void:
	_clear_rest()
	_formation_forward = _last_forward
	_last_motion_time = _elapsed
	_last_sample_position = leader.global_position
	_last_leader_position = leader.global_position
	_trail.clear()
	_trail.append(leader.global_position)


func view_state() -> Dictionary:
	var positions: Array[Vector3] = []
	for follower in _followers:
		positions.append(follower.global_position)
	return {
		"mode": mode,
		"modeLabel": mode_label(),
		"activeHeroId": active_hero_id,
		"count": _followers.size(),
		"positions": positions,
		"trailSamples": _trail.size(),
	}


static func normalized_mode(value: String) -> String:
	return value if value in MODES else MODE_FORMATION


func _build_followers() -> void:
	if not _visuals.is_empty():
		return
	var scale_factor := tile_size / 16.0
	for hero_id in PartyState.HERO_IDS:
		var follower := Node3D.new()
		follower.name = "PartyFollower_%s" % hero_id
		follower.add_to_group(&"ember_vegetation_actor")
		follower.set_meta("hero_id", hero_id)
		add_child(follower)
		var contact := WaterContact.new()
		contact.name = "WaterContact"
		contact.radius_blocks = 0.25
		follower.add_child(contact)

		var mesh := MeshInstance3D.new()
		mesh.name = "Body"
		var capsule := CapsuleMesh.new()
		capsule.radius = HeroScale.radius(hero_id, tile_size)
		capsule.height = HeroScale.height(hero_id, tile_size)
		mesh.mesh = capsule
		mesh.position.y = capsule.height * 0.5
		var material := StandardMaterial3D.new()
		material.albedo_color = _hero_color(hero_id)
		material.roughness = 0.7
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		follower.add_child(mesh)

		var facing := MeshInstance3D.new()
		facing.name = "Facing"
		var marker := SphereMesh.new()
		marker.radius = capsule.radius * 0.21
		marker.height = capsule.radius * 0.42
		facing.mesh = marker
		facing.position = Vector3(0.0, capsule.height * 0.66, capsule.radius * 0.93)
		var face_material := StandardMaterial3D.new()
		face_material.albedo_color = Color("fff2d8")
		face_material.emission_enabled = true
		face_material.emission = _hero_color(hero_id) * 0.28
		facing.material_override = face_material
		follower.add_child(facing)

		var label := Label3D.new()
		label.name = "Status"
		label.position.y = capsule.height + 2.3 * scale_factor
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = false
		label.font_size = 28
		label.outline_size = 7
		label.pixel_size = 0.028 * scale_factor
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.modulate = Color("f5f8ff")
		follower.add_child(label)
		_visuals[hero_id] = follower
	_sync_active_roster()
	_refresh_labels()


func _refresh_labels() -> void:
	# Membership can change while the current leader stays the same.
	_sync_active_roster()
	var views_by_id := {}
	if progress_state != null:
		for view in progress_state.party_view():
			views_by_id[str(view.get("heroId", ""))] = view
	for raw_follower in _visuals.values():
		var follower := raw_follower as Node3D
		if follower == null:
			continue
		var hero_id := str(follower.get_meta("hero_id", ""))
		var view: Dictionary = views_by_id.get(hero_id, {})
		var model := follower.get_node_or_null("HeroVisual") as HeroVisual
		if model != null and progress_state != null:
			model.sync_animation_equipment(view.get("equipment", {}), progress_state.inventory)
		var label := follower.get_node_or_null("Status") as Label3D
		if label == null:
			continue
		var hp := int(view.get("hp", 0))
		var max_hp := int(view.get("maxHp", 0))
		label.text = "%s\nHP %d/%d" % [str(view.get("nameRu", hero_id)), hp, max_hp]
		label.modulate = Color("f0a0a0") if hp <= 0 else Color("f5f8ff")


func _on_exploration_leader_changed(hero_id: String) -> void:
	set_active_hero(hero_id)


func set_exploration_diagnostics(enabled: bool) -> void:
	for follower in _visuals.values():
		var status := follower.get_node_or_null("Status") as Label3D
		if status != null:
			status.visible = enabled


func _sync_active_roster() -> void:
	var previous_roster := _followers.duplicate()
	_followers.clear()
	for hero_id in PartyState.HERO_IDS:
		var visual := _visuals.get(hero_id) as Node3D
		if visual == null:
			continue
		var was_visible := visual.visible
		visual.visible = hero_id != active_hero_id and (progress_state == null or hero_id in progress_state.active_hero_ids)
		if visual.visible:
			_followers.append(visual)
			if not was_visible and is_instance_valid(leader):
				visual.global_position = leader.global_position
	if previous_roster != _followers:
		_clear_rest()
	refresh_hero_models()


func refresh_hero_models() -> void:
	if not is_instance_valid(leader) or not leader.has_method("mira_outfit_selected"):
		return
	var roster := progress_state.active_hero_ids if progress_state != null else PartyState.HERO_IDS
	if leader is EmberPlayer:
		(leader as EmberPlayer).prepare_party_visuals(roster)
	for hero_id: String in _visuals:
		var follower := _visuals.get(hero_id) as Node3D
		if follower == null:
			continue
		var model := follower.get_node_or_null("HeroVisual") as HeroVisual
		var outfit: bool = hero_id == "mira" and leader.mira_outfit_selected()
		var avatar_scene := HeroVisual.party_avatar(hero_id) if hero_id != "mira" else null
		var eligible: bool = hero_id == "mira" or avatar_scene != null
		if model != null and (not eligible or model.get_meta("mira_outfit") != outfit):
			follower.remove_child(model)
			model.queue_free()
			model = null
		if eligible and hero_id in roster and model == null:
			model = HeroVisual.new()
			model.name = "HeroVisual"
			model.set_meta("mira_outfit", outfit)
			follower.add_child(model)
			if not model.setup(follower, tile_size, null, outfit, avatar_scene, hero_id):
				follower.remove_child(model)
				model.queue_free()
				model = null
		if model != null:
			if progress_state != null:
				model.sync_animation_equipment(progress_state.party_member_view(hero_id).get("equipment", {}), progress_state.inventory)
			model.follower_velocity = Vector3.ZERO
			model.set_process(follower.visible)
		follower.get_node("Body").visible = model == null
		follower.get_node("Facing").visible = model == null


func _normalized_hero_id(hero_id: String) -> String:
	var ids := progress_state.active_hero_ids if progress_state != null else PartyState.HERO_IDS
	return hero_id if hero_id in ids else ids[0]


func _hero_color(hero_id: String) -> Color:
	var definition := PartyState.unit_definition(hero_id)
	return definition.get("battleColor", HERO_COLORS.get(hero_id, Color.WHITE))


func _record_leader_position() -> void:
	var current := leader.global_position
	if _horizontal_distance(current, _last_leader_position) > tile_size * 0.0008:
		_last_motion_time = _elapsed
		if _resting:
			_clear_rest()
	_last_leader_position = current
	var delta := Vector3(current.x - _last_sample_position.x, 0.0, current.z - _last_sample_position.z)
	if delta.length() < tile_size * 0.075:
		return
	_last_forward = delta.normalized()
	_trail.push_front(current)
	_last_sample_position = current
	var maximum_samples := 160
	if _trail.size() > maximum_samples:
		_trail.resize(maximum_samples)


func _trail_point(distance: float) -> Vector3:
	if _trail.is_empty():
		return leader.global_position if is_instance_valid(leader) else Vector3.ZERO
	var remaining := maxf(0.0, distance)
	var previous := _trail[0]
	for index in range(1, _trail.size()):
		var current := _trail[index]
		var segment := previous.distance_to(current)
		if segment >= remaining and segment > 0.0001:
			return previous.lerp(current, remaining / segment)
		remaining -= segment
		previous = current
	return _trail[_trail.size() - 1]


func _formation_path_is_clear(anchor: Vector3, candidate: Vector3) -> bool:
	if anchor.distance_squared_to(candidate) < 0.001 or not is_inside_tree():
		return true
	var query := PhysicsRayQueryParameters3D.create(
		anchor + Vector3.UP * tile_size * 0.32,
		candidate + Vector3.UP * tile_size * 0.32,
		1,
	)
	if leader is CollisionObject3D:
		query.exclude = [(leader as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _animate_visual(follower: Node3D, index: int, moving: bool, delta: float, previous: Vector3) -> void:
	var model := follower.get_node_or_null("HeroVisual") as HeroVisual
	if model != null:
		model.follower_velocity = ((follower.global_position - previous) / maxf(delta, 0.001)).limit_length(tile_size * 3.2)
		return
	var body := follower.get_node_or_null("Body") as MeshInstance3D
	if body == null:
		return
	var scale_factor := tile_size / 16.0
	var speed := 7.0 if moving else 1.65
	var amplitude := 0.32 if moving else 0.09
	var wave := sin(_elapsed * speed + float(index) * 1.7)
	var base_height := (body.mesh as CapsuleMesh).height * 0.5
	body.position.y = base_height + wave * amplitude * scale_factor
	body.rotation.z = lerp(body.rotation.z, wave * (0.035 if moving else 0.012), 1.0 - exp(-8.0 * delta))
	body.scale.y = lerpf(body.scale.y, 1.0 + absf(wave) * (0.035 if moving else 0.01), 1.0 - exp(-9.0 * delta))


func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
