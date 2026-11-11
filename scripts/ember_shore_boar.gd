extends "res://scripts/ember_field_animal.gd"
## Field movement and first contact only; the encounter owns actual combat.
@export var home := Vector3(-248,12,312)
@export var home_is_local := false
@export var available_flag_id := "shore_shells_delivered"
@export var defeat_flag_id := "shore_boar_defeated"
@export var combat_unit_id := "shore_boar"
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
	if home_is_local:
		home = get_parent().to_global(home)
	_setup_presentation()
	visible = false
	collision_layer = 0
	collision_mask = 1
	_target = home
	var slot_id := str(get_parent().get("respawn_slot_id")).strip_edges()
	if not slot_id.is_empty():
		_respawn_key = "field_respawn_at." + slot_id
	add_to_group("ember_field_enemies")

func _world() -> Node:
	return get_tree().current_scene

func _available() -> bool:
	var state := get_node("/root/EmberExploreProgress") as EmberExploreState
	return (
		_respawn_at_msec <= 0 and bool(state.flags.get(available_flag_id, false))
		and not bool(state.flags.get(defeat_flag_id, false))
	)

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
	$Prompt.text = "Кабан · ЛКМ — ударить\nСо спины преимущество сильнее" if delta.length() < 48 * _field_scale else "Кабан"
	if sees and delta.length() < 17 * _field_scale:
		_engaging = true
		_enter_battle.call_deferred("enemy")

func schedule_field_respawn(state: EmberExploreState) -> void:
	if _respawn_key.is_empty():
		return
	var delay := float(get_parent().respawn_delay_seconds)
	_respawn_at_msec = ceili((Time.get_unix_time_from_system() + delay) * 1000.0)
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
	var error: Error = host.engage(advantage, attacker_id, impact)
	if error != OK:
		_engaging = false
		_world().get("_hud").text = host.last_error
	return error
