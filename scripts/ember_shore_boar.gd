extends "res://scripts/ember_field_animal.gd"
## Field movement and first contact only; the encounter owns actual combat.
@export var home := Vector3(-248,12,312)
@export var home_is_local := false
@export var available_flag_id := "shore_shells_delivered"
@export var defeat_flag_id := "shore_boar_defeated"
@export var combat_unit_id := "shore_boar"
@export var encounter_member_index := -1
@export var encounter_member_key := ""
@export var field_display_name := "Кабан"
@export_group("Патруль")
@export var patrol_points: Array[NodePath] = []
@export_range(0.1, 8.0, 0.1, "suffix:m/s") var patrol_speed := 1.25
@export_range(0.1, 12.0, 0.1, "suffix:m/s") var pursuit_speed := 4.1
@export_range(1.0, 40.0, 0.1, "suffix:m") var sight_distance := 5.5
@export_range(1.0, 50.0, 0.1, "suffix:m") var pursuit_radius := 8.0
@export_range(0.1, 5.0, 0.1, "suffix:s") var lose_sight_seconds := 0.8

enum PatrolState { PATROL, PURSUIT, RETURN }

var _patrol_state := PatrolState.PATROL
var _route: Array[Marker3D] = []
var _route_index := 0
var _route_step := 1
var _last_seen := Vector3.ZERO
var _unseen_time := 0.0
var _stalled_time := 0.0
var _pursuit_trail: Array[Vector3] = []
var _contact_retry := 0.0
var _field_scale := 1.0
var _phase := 0.0
var _target := Vector3.ZERO
var _engaging := false
var _facing := Vector3.FORWARD
var _respawn_key := ""
var _respawn_at_msec := 0
var _respawn_loaded := false

func _ready() -> void:
	_field_scale = get_parent().cell_size / 16.0
	if encounter_member_index >= 0:
		home = global_position
	elif home_is_local:
		home = get_parent().to_global(home)
	for path in patrol_points:
		var point := get_node_or_null(path) as Marker3D
		if point != null:
			_route.append(point)
	if $Visual.get_child_count() == 0:
		_setup_presentation()
	else:
		var model := $Visual.get_child(0)
		_bind_gait(model)
	$Prompt.text = field_display_name
	visible = false
	collision_layer = 0
	collision_mask = 1
	_target = home
	var slot_id := str(get_parent().get("respawn_slot_id")).strip_edges()
	if not slot_id.is_empty():
		_respawn_key = "field_respawn_at." + slot_id
		if not encounter_member_key.is_empty():
			_respawn_key += "." + encounter_member_key
	add_to_group("ember_field_enemies")

func _world() -> Node:
	return get_tree().current_scene

func _available() -> bool:
	var state := get_node("/root/EmberExploreProgress") as EmberExploreState
	return (
		_respawn_at_msec == 0 and get_parent().field_spawn_is_open()
		and (available_flag_id.is_empty() or bool(state.flags.get(available_flag_id, false)))
		and not bool(state.flags.get(defeat_flag_id, false))
	)


func field_ready_for_battle() -> bool:
	return _respawn_loaded and _available()

func _physics_process(dt: float) -> void:
	var world := _world()
	if world == null or world.get("_player") == null: return
	if world.has_method("_startup_status") and not world.get("_startup_complete"): return
	var state := get_node("/root/EmberExploreProgress") as EmberExploreState
	if not _respawn_loaded:
		_respawn_loaded = true
		var saved: Variant = state.flags.get(_respawn_key, 0)
		if typeof(saved) in [TYPE_INT, TYPE_FLOAT]:
			_respawn_at_msec = int(saved)
	if _respawn_at_msec > 0:
		if state.combat_party_locked or Time.get_unix_time_from_system() * 1000.0 < _respawn_at_msec:
			return
		if not _return_to_home(world):
			return
		_respawn_at_msec = 0
		state.clear_flags([_respawn_key], false)
	if _engaging and not state.combat_party_locked and get_parent().battle == null:
		_engaging = false
	visible = _available() and not _engaging
	if _gait != null: _gait.active = visible
	if not visible or _engaging: return
	var player := world.get("_player") as EmberPlayer
	if state.combat_party_locked or player._ui_blocks_movement():
		_animate_gait(0.0)
		return
	var map := world.get("_map") as EmberMapLoader
	if is_instance_valid(map) and is_instance_valid(map.authored_terrain3d) and not _has_terrain_support(map):
		velocity = Vector3.ZERO
		_animate_gait(0.0)
		return
	_phase += dt
	if not _route.is_empty():
		_update_patrol(player, map, dt)
		return
	var delta := player.global_position - global_position
	delta.y = 0
	var sees := delta.length() < 64 * _field_scale and _facing.dot(delta.normalized()) > 0.35
	if sees:
		var ray := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP * 8 * _field_scale,player.global_position+Vector3.UP * 8 * _field_scale,1)
		sees = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	_target = player.global_position if sees else home + Vector3(sin(_phase*0.4),0,cos(_phase*0.4)) * 16 * _field_scale
	var corner: Vector3 = get_parent().field_corner
	_target.x = clampf(_target.x, corner.x + 12 * _field_scale, corner.x + 68 * _field_scale)
	_target.z = clampf(_target.z, corner.z + 12 * _field_scale, corner.z + 68 * _field_scale)
	var direction := _target-global_position
	direction.y = 0
	if direction.length() > 2 * _field_scale:
		_facing = direction.normalized()
		$Visual.rotation.y = atan2(-_facing.x,-_facing.z)
	var speed := profile.retreat_speed if sees else profile.walk_speed
	velocity.x = _facing.x * speed * _field_scale
	velocity.z = _facing.z * speed * _field_scale
	velocity.y -= 150 * _field_scale * dt
	move_and_slide()
	var travel := get_real_velocity().slide(Vector3.UP).length()
	_animate_gait(travel / _field_scale)
	for leg in ["LegFL","LegFR","LegBL","LegBR"]:
		var node := $Visual.get_node_or_null(leg)
		if node != null: node.rotation.x = sin(_phase*(12 if sees else 5) + (0 if leg in ["LegFL","LegBR"] else PI))*0.25
	$Prompt.text = "%s · ЛКМ — ударить\nСо спины преимущество сильнее" % field_display_name if delta.length() < 48 * _field_scale else field_display_name
	if sees and delta.length() < 17 * _field_scale:
		_engaging = true
		_enter_battle.call_deferred("enemy")

func _update_patrol(player: EmberPlayer, map: EmberMapLoader, dt: float) -> void:
	_contact_retry = maxf(0.0, _contact_retry - dt)
	if _patrol_state == PatrolState.RETURN:
		_return_along_trail(map, dt)
		_refresh_patrol_prompt(player)
		return
	var player_offset := (player.global_position - global_position).slide(Vector3.UP)
	var within_territory := (player.global_position - home).slide(Vector3.UP).length() <= pursuit_radius
	var distance := player_offset.length()
	var height_gap := absf(player.global_position.y - global_position.y)
	var in_cone := _patrol_state == PatrolState.PURSUIT or _facing.dot(player_offset.normalized()) > 0.25
	# Contact is valid from any direction, but cannot pass through a wall.
	var contact := distance <= 1.0 and height_gap < 0.75
	var detected := distance <= sight_distance and height_gap < 1.5 and in_cone
	var clear := within_territory and (detected or contact) and _clear_sight(player)
	contact = contact and clear
	if clear:
		if _patrol_state == PatrolState.PATROL:
			_patrol_state = PatrolState.PURSUIT
			_pursuit_trail.assign([global_position])
			_stalled_time = 0.0
		_last_seen = player.global_position
		_unseen_time = 0.0
	elif _patrol_state == PatrolState.PURSUIT:
		_unseen_time += dt
		if not within_territory or _unseen_time >= lose_sight_seconds:
			_patrol_state = PatrolState.RETURN

	match _patrol_state:
		PatrolState.PATROL:
			var point := _route[_route_index].global_position
			if _route.size() > 1 and (point - global_position).slide(Vector3.UP).length() < 0.13:
				if _route_index == _route.size() - 1:
					_route_step = -1
				elif _route_index == 0:
					_route_step = 1
				_route_index += _route_step
				point = _route[_route_index].global_position
			_walk_patrol_step(map, point, patrol_speed, dt)
		PatrolState.PURSUIT:
			if contact and _contact_retry <= 0.0:
				_contact_retry = 0.5
				_engaging = true
				_enter_battle.call_deferred("enemy")
				return
			var previous := global_position
			_walk_patrol_step(map, _last_seen, pursuit_speed, dt)
			if global_position.distance_to(previous) < dt * 0.1:
				_stalled_time += dt
				if not contact and _stalled_time >= lose_sight_seconds:
					_patrol_state = PatrolState.RETURN
			else:
				_stalled_time = 0.0
				if _pursuit_trail[-1].distance_to(global_position) >= 0.32:
					_pursuit_trail.append(global_position)
				if (global_position - home).slide(Vector3.UP).length() >= pursuit_radius:
					_patrol_state = PatrolState.RETURN
		PatrolState.RETURN:
			_return_along_trail(map, dt)
	_refresh_patrol_prompt(player)


func _return_along_trail(map: EmberMapLoader, dt: float) -> void:
	while not _pursuit_trail.is_empty():
		var point := _pursuit_trail[-1]
		if (point - global_position).slide(Vector3.UP).length() >= 0.13:
			_walk_patrol_step(map, point, patrol_speed, dt)
			return
		_pursuit_trail.pop_back()
	_patrol_state = PatrolState.PATROL


func _refresh_patrol_prompt(player: EmberPlayer) -> void:
	var label: Label3D = $Prompt
	var close := (player.global_position - global_position).slide(Vector3.UP).length() < pursuit_radius + 2.0
	match _patrol_state:
		PatrolState.PURSUIT:
			label.text = "%s · заметил тебя" % field_display_name
			label.modulate = Color("ffab72")
		PatrolState.RETURN:
			label.text = "%s · возвращается" % field_display_name if close else field_display_name
			label.modulate = Color.WHITE
		_:
			label.text = "%s · %s" % [field_display_name, "патруль" if _route.size() > 1 else "на страже"] if close else field_display_name
			label.modulate = Color.WHITE


func _clear_sight(player: EmberPlayer) -> bool:
	var eye := Vector3.UP * 8.0 * _field_scale
	var ray := PhysicsRayQueryParameters3D.create(global_position + eye, player.global_position + eye, collision_mask)
	ray.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _walk_patrol_step(map: EmberMapLoader, point: Vector3, speed: float, dt: float) -> void:
	var offset := (point - global_position).slide(Vector3.UP)
	var travel := offset.limit_length(speed * dt)
	var previous := global_position
	if not travel.is_zero_approx():
		_facing = travel.normalized()
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-travel.x, -travel.z), minf(1.0, 14.0 * dt))
	if is_instance_valid(map) and is_instance_valid(map.authored_terrain3d):
		var support := map.surface_floor_sample(global_position + travel)
		if support.get("solid", false):
			var feet: Vector3 = support.position
			var motion := feet - global_position
			# The low box overlaps gentle slopes when swept at ground height.
			# Test the step with clearance and land on the same surface used by battle.
			var probe := global_transform.translated(Vector3.UP * 0.09)
			if absf(motion.y) <= 0.24 and not test_move(probe, motion):
				global_position = feet
		velocity = Vector3.ZERO
	else:
		velocity.x = travel.x / dt
		velocity.z = travel.z / dt
		velocity.y -= 150.0 * _field_scale * dt
		move_and_slide()
	_animate_gait((global_position - previous).slide(Vector3.UP).length() / (dt * _field_scale))


func schedule_field_respawn(state: EmberExploreState) -> void:
	if _respawn_key.is_empty():
		return
	var delay := float(get_parent().respawn_delay_seconds)
	_respawn_at_msec = ceili((Time.get_unix_time_from_system() + delay) * 1000.0) if get_parent().field_respawn_enabled else -1
	_respawn_loaded = true
	state.set_flag(_respawn_key, _respawn_at_msec, false)
	_engaging = false
	velocity = Vector3.ZERO
	if _gait != null:
		_gait.active = false
	hide()


func _return_to_home(world: Node) -> bool:
	var player := world.get("_player") as EmberPlayer
	var clearance := 2.5 * float(get_parent().cell_size)
	var player_distance := (player.global_position - home).slide(Vector3.UP).length_squared()
	if player_distance < clearance * clearance:
		return false
	var point := home
	var map := world.get("_map") as EmberMapLoader
	if is_instance_valid(map) and is_instance_valid(map.authored_terrain3d):
		var sample := map.surface_floor_sample(home)
		if not sample.get("solid", false):
			return false
		point = sample.position
	global_position = point + Vector3.UP * 0.02
	velocity = Vector3.ZERO
	_phase = 0.0
	_patrol_state = PatrolState.PATROL
	_route_index = 0
	_route_step = 1
	_pursuit_trail.clear()
	_contact_retry = 0.0
	_facing = Vector3.FORWARD
	$Visual.rotation.y = 0.0
	return true


func _has_terrain_support(map: EmberMapLoader) -> bool:
	var sample := map.surface_floor_sample(global_position)
	if not sample.get("solid", false):
		sample = map.surface_floor_sample(home)
		if not sample.get("solid", false):
			hide()
			return false
		global_position = sample.position
	var floor_point: Vector3 = sample.position
	# Terrain3D streams physical ground around the player. Park on the
	# authored surface while the boar is outside that collision area.
	var ray := PhysicsRayQueryParameters3D.create(
		floor_point + Vector3.UP * 0.25, floor_point - Vector3.UP * 0.25, collision_mask
	)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		global_position.y = floor_point.y
		return false
	if global_position.y < floor_point.y - 0.08:
		global_position.y = floor_point.y + 0.02
		velocity.y = 0.0
	return true


func can_receive_field_strike(player: EmberPlayer) -> bool:
	if not is_visible_in_tree() or _engaging or player == null or player.global_position.distance_to(global_position) > 32 * _field_scale:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP * 8 * _field_scale,global_position+Vector3.UP * 8 * _field_scale,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func strike() -> Error:
	var player := _world().get("_player") as EmberPlayer
	if not can_receive_field_strike(player): return ERR_UNAVAILABLE
	return receive_field_spell(player)

func field_spell_aim_point() -> Vector3:
	return global_position + Vector3.UP * 8.0 * _field_scale

func receive_field_spell(player: EmberPlayer, attacker_id := "") -> Error:
	if not is_visible_in_tree() or _engaging or not is_instance_valid(player):
		return ERR_UNAVAILABLE
	var direction := player.global_position-global_position
	direction.y = 0
	return start_battle("rear" if _facing.dot(direction.normalized()) < -0.5 else "player", attacker_id)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var player := _world().get("_player") as EmberPlayer
		if player != null and not player.uses_trial_staff() and not player._ui_blocks_movement() and strike() == OK:
			get_viewport().set_input_as_handled()

func start_battle(advantage: String, attacker_id := "") -> Error:
	if _engaging or not _available(): return ERR_UNAVAILABLE
	_engaging = true
	return _enter_battle(advantage, attacker_id)

func _enter_battle(advantage: String, attacker_id := "") -> Error:
	var state := get_node("/root/EmberExploreProgress") as EmberExploreState
	if state.combat_party_locked:
		_engaging = false
		return ERR_BUSY
	var host := get_parent()
	var player := _world().get("_player") as EmberPlayer
	if advantage == "enemy":
		attacker_id = combat_unit_id
	elif attacker_id.is_empty():
		attacker_id = player.controlled_hero_id
	var impact := player.global_position if advantage == "enemy" else global_position
	var error: Error = host.engage(advantage, attacker_id, impact, self if advantage == "enemy" else null)
	if error != OK:
		_engaging = false
		if error != ERR_BUSY:
			_world().get("_hud").text = host.last_error
	return error
