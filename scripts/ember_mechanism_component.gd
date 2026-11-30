@tool
extends Node
## One authored scene component; transforms/items remain owned by the bound object.
@export var component_id := ""
@export var label := "Компонент"
@export_enum("plate", "lever", "all", "any", "not", "door", "lamp", "hold", "latch", "shot_target", "socket", "presence", "delay", "counter", "impact", "drive", "stop", "destroyed", "release_rope", "attract", "camera", "threshold", "sequence", "pulse", "light_receiver", "elemental_tray", "property_charger", "property_socket", "quest_stage", "quest_goal") var kind := "all"
@export_range(0.05, 120.0, 0.05) var hold_seconds := 3.0
@export_range(1, 999) var pulse_count := 3
@export_range(2, 8) var input_count := 3
@export_range(1, 8) var active_required := 2
@export var reset_on_wrong := true
## Optional Godot group on the detected body.
@export var presence_tag := ""
@export_node_path("Node3D") var target_path := NodePath("")
@export_node_path("RigidBody3D") var crate_path := NodePath("")
@export_node_path("Area3D") var clearance_path := NodePath("")
@export_node_path("Marker3D") var stop_path := NodePath("")
@export var waypoint_paths: Array[NodePath] = []
@export var return_on_off := true
@export_range(1.0, 80.0, 0.5) var pull_acceleration := 12.0
@export var open_offset := Vector3(0, 40, 0)
@export var start_closed := false
@export var ease_door_motion := false
@export_range(0.1, 3.0, 0.05) var move_seconds := 0.6
@export_range(0.0, 3.0, 0.05) var settle_seconds := 0.35
## Zero preserves legacy any-body plates. Character contribution is explicit.
@export_range(0.0, 1000.0, 0.25) var required_weight := 0.0
@export_range(0.0, 1000.0, 0.25) var character_weight := 1.0
## Optional momentary lever operated by a follower instead of a saved toggle.
@export var pending_binding := false
@export var companion_hero_id := ""
@export var companion_completion_flag := ""
@export var companion_latch_id := ""
@export_node_path("Area3D") var companion_recovery_area_path := NodePath("")
@export_node_path("Marker3D") var companion_recovery_start_path := NodePath("")
@export var socket_item_id := ""
@export var property_rule: Dictionary = {}
@export var quest_binding: Dictionary = {}
var sensed_weight := 0.0
var value := false
var blocked := false
var openness := 1.0
const SHOT_PULSE_SECONDS := 0.35
var _settled := 0.0
var _drive_start := Transform3D.IDENTITY
var _drive_started := false
var _drive_points: Array[Marker3D] = []
var _impact_touching := false
var _shot_remaining := 0.0
var _closed := Vector3.ZERO
var _target: Node3D
var _adapter: Area3D
var _material: StandardMaterial3D
var _original_material: Material
var _original_visible := true
var _quest_state: EmberExploreState
var _quest_stage_active := false
const Rules = preload("res://scripts/ember_object_zone_rules.gd")
const Socket = preload("res://scripts/ember_mechanism_socket.gd")
const ShotTarget = preload("res://scripts/ember_mechanism_shot_target.gd")
const Geometry = preload("res://scripts/ember_mechanism_role_geometry.gd")
var _clearance_transform := Transform3D.IDENTITY
var _auto_clearance: Area3D
var _disabled_shapes: Array[Dictionary] = []
var authored_helper: Node3D
var authored_parent: Node3D
func binding(path: NodePath) -> Node:
	return get_node_or_null(path) if not path.is_empty() else null
func companion_completion_key() -> String:
	if not companion_latch_id.is_empty():
		return get_parent().latch_flag_key(companion_latch_id)
	return companion_completion_flag

func prepare() -> void:
	if kind == "quest_stage":
		_quest_state = get_parent().progress_state
		if is_instance_valid(_quest_state):
			_quest_state.progress_changed.connect(_update_quest_stage)
			_update_quest_stage()
	_target = binding(target_path) as Node3D
	if _target == null or kind in ["presence", "impact", "stop", "destroyed", "release_rope", "attract", "camera"]: return
	if kind == "drive":
		_drive_start = _target.transform
		_drive_started = false
		_drive_points.clear()
		for path in waypoint_paths:
			_drive_points.append(binding(path) as Marker3D)
		_drive_points.append(binding(stop_path) as Marker3D)
		openness = 0.0
		return
	_original_visible = _target.visible
	if kind == "lamp" and _target is Light3D:
		_target.hide()
	var helper := Geometry.helper_for(_target, component_id)
	if helper != null and kind in ["door", "plate"]:
		var object := Geometry.object_for(_target)
		var previous_shapes := _disabled_shapes.duplicate()
		_disabled_shapes.clear()
		for node in object.find_children("*", "CollisionShape3D", true, false):
			if helper.is_ancestor_of(node) or not node.get_parent() is StaticBody3D: continue
			var original_disabled: bool = node.disabled
			for previous in previous_shapes:
				if is_instance_valid(previous.node) and previous.node == node: original_disabled = previous.disabled; break
			_disabled_shapes.append({"node": node, "disabled": original_disabled}); node.set_deferred("disabled", true)
	if kind == "door":
		if helper != null:
			_auto_clearance = binding(clearance_path) as Area3D
			if _auto_clearance:
				_clearance_transform = _auto_clearance.transform
				var world := _auto_clearance.global_transform
				_auto_clearance.top_level = true; _auto_clearance.global_transform = world
		_closed = _target.position
		openness = 0.0 if start_closed else 1.0
		_target.position = _closed + open_offset * openness
	elif kind == "socket" and _target is Marker3D:
		var socket := Socket.new()
		socket.name = "SocketInteraction"
		socket.kind = "custom"
		socket.component = self
		_adapter = socket
		_target.add_child(socket)
	elif kind in ["property_charger", "property_socket"] and _target is Marker3D:
		_adapter = preload("res://scripts/ember_property_station.gd").new()
		_adapter.name = "PropertyStation"
		_adapter.kind = "custom"
		_adapter.component = self
		_target.add_child(_adapter)
	elif kind == "shot_target" and _target.get_script() == ShotTarget:
		_target.component = self
		_target.add_to_group("ember_mechanism_shot_targets")
	elif kind == "lever":
		_adapter = preload("res://scripts/ember_mechanism_lever_interact.gd").new()
		_adapter.name = "MechanismLeverInput"
		_adapter.component = self
		_adapter.kind = "custom"
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		shape.shape = SphereShape3D.new()
		var map := get_parent().binding_scene().get_node_or_null("Map") as EmberMapLoader
		var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
		shape.shape.radius = tile_size * 0.5
		shape.position.y = tile_size * 0.5
		_adapter.add_child(shape)
		_target.add_child(_adapter)
	if _target is MeshInstance3D:
		_original_material = _target.material_override
		if kind != "door":
			_material = _original_material.duplicate() as StandardMaterial3D if _original_material is StandardMaterial3D else StandardMaterial3D.new()
			_target.material_override = _material
	elif kind in ["plate", "lever"]:
		var visual := _target.get_node_or_null("Visual") as MeshInstance3D
		if visual:
			_original_material = visual.material_override
			_material = _original_material.duplicate() as StandardMaterial3D if _original_material is StandardMaterial3D else StandardMaterial3D.new()
			visual.material_override = _material
func release() -> void:
	if is_instance_valid(_quest_state):
		_quest_state.progress_changed.disconnect(_update_quest_stage)
	_quest_state = null
	_quest_stage_active = false
	if kind == "camera" and is_instance_valid(_target):
		_target.apply_signal(self, false)
		value = false
	_shot_remaining = 0.0
	_impact_touching = false
	if is_instance_valid(_target) and _target.get_script() == ShotTarget and _target.component == self:
		_target.component = null
		_target.remove_from_group("ember_mechanism_shot_targets")
	for entry in _disabled_shapes:
		if is_instance_valid(entry.node): entry.node.set_deferred("disabled", entry.disabled)
	if is_instance_valid(_auto_clearance):
		_auto_clearance.top_level = false; _auto_clearance.transform = _clearance_transform
	_auto_clearance = null
	if is_instance_valid(_adapter):
		if kind == "socket":
			_adapter.cancel_insertion()
		_adapter.get_parent().remove_child(_adapter)
		_adapter.free()
	_adapter = null
	if kind == "elemental_tray" and is_instance_valid(_target): _target.apply_supply(false, false, 0.0)
	if not is_instance_valid(_target) or kind in ["presence", "impact", "stop", "destroyed", "release_rope", "attract", "camera"]: return
	if kind == "drive":
		_target.transform = _drive_start
		return
	if kind == "door": _target.position = _closed
	if _target is MeshInstance3D: _target.material_override = _original_material
	elif kind in ["plate", "lever"]:
		var visual := _target.get_node_or_null("Visual") as MeshInstance3D
		if visual: visual.material_override = _original_material
	if _target is Light3D: _target.visible = _original_visible
func receive_projectile() -> bool:
	var circuit := get_parent()
	if kind != "shot_target" or circuit == null or not circuit.diagnostics.is_empty():
		return false
	var state: EmberExploreState = circuit.progress_state
	if state == null or state.combat_party_locked or (state.restore_enabled and state.has_pending_spawn_restore()):
		return false
	_shot_remaining = SHOT_PULSE_SECONDS
	return true

func sense(delta: float, state: EmberExploreState, circuit_id: String) -> bool:
	if kind == "quest_stage":
		return state != null and not state.combat_party_locked and _quest_stage_active
	if kind == "elemental_tray":
		return is_instance_valid(_target) and _target.frozen
	if kind == "destroyed":
		return is_instance_valid(_target) and _target.is_destroyed()
	if kind in ["socket", "property_socket"]:
		if not is_instance_valid(_adapter) or state == null:
			return false
		return _adapter.sync_inserted_item()
	if kind == "impact":
		var body := binding(crate_path) as RigidBody3D
		var touching := body != null and is_instance_valid(_target) and _target in body.get_colliding_bodies()
		if touching and not _impact_touching:
			_shot_remaining = SHOT_PULSE_SECONDS
		_impact_touching = touching
	if kind in ["shot_target", "impact"]:
		var active := _shot_remaining > 0.0
		_shot_remaining = maxf(0.0, _shot_remaining - delta)
		return active
	if kind == "door":
		return is_instance_valid(_target) and openness >= 1.0
	if kind == "drive":
		return openness >= 1.0 and drive_path_available() and _target.global_transform.is_equal_approx(_drive_points.back().global_transform)
	if kind == "stop":
		var stop := binding(stop_path) as Marker3D
		return is_instance_valid(_target) and stop != null and _target.global_transform.is_equal_approx(stop.global_transform)
	if kind == "lever":
		if not companion_hero_id.is_empty():
			return is_instance_valid(_adapter) and _adapter.call("companion_holding")
		return bool(state.flags.get("mechanism_%s_%s" % [circuit_id, component_id], false)) if state != null else false
	if not is_instance_valid(_target) or not _target is Area3D: return false
	if kind == "presence":
		for body in _target.get_overlapping_bodies():
			if body.is_ancestor_of(_target) or not (body is CharacterBody3D or body is RigidBody3D):
				continue
			if presence_tag.is_empty() or body.is_in_group(presence_tag):
				return true
		return false
	if kind != "plate": return false
	var valid := false
	sensed_weight = 0.0
	if crate_path.is_empty():
		for body in _target.get_overlapping_bodies():
			if body is CharacterBody3D: sensed_weight += character_weight; valid = true
			if body is RigidBody3D and body.linear_velocity.length() <= 1.0 and body.angular_velocity.length() <= 0.15:
				if not body.has_method("is_carried") or not body.is_carried(): sensed_weight += body.mass; valid = true
	var crate := binding(crate_path) as RigidBody3D
	if crate != null:
		for body in _target.get_overlapping_bodies():
			if body == crate and Rules.accepts_rigid_body(_target, crate): sensed_weight = crate.mass; valid = true; break
	valid = preload("res://scripts/ember_mechanism_graph.gd").plate_weight_met(valid, sensed_weight, required_weight)
	_settled = _settled + delta if valid else 0.0
	return valid and _settled >= settle_seconds
func _update_quest_stage() -> void:
	var objective := EmberQuestCatalog.objective_state(quest_binding.get("quest", ""), quest_binding.get("objective", ""),
		_quest_state.flags, _quest_state.inventory)
	_quest_stage_active = bool(objective.get("available", false))


func sense_spotlight(light: SpotLight3D) -> bool:
	if not is_instance_valid(light) or not light.is_visible_in_tree() or not is_instance_valid(_target) or not _target.is_visible_in_tree():
		return false
	if light.light_energy <= 0.0:
		return false
	var mesh := _target as MeshInstance3D
	var point := mesh.to_global(mesh.get_aabb().get_center())
	var origin := light.global_position
	var offset := point - origin
	var distance := offset.length()
	if distance < 0.01 or distance > light.spot_range:
		return false
	if (-light.global_basis.z.normalized()).dot(offset / distance) < cos(deg_to_rad(light.spot_angle)):
		return false
	var query := PhysicsRayQueryParameters3D.create(origin, point)
	query.hit_from_inside = true
	var hit := light.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return true
	var body := hit.collider as Node
	return body != null and (body.is_ancestor_of(mesh) or mesh.is_ancestor_of(body))


func apply_tray(actions: Array, delta: float) -> void:
	if not is_instance_valid(_target): return
	_target.apply_supply(bool(actions[0]), bool(actions[1]), delta)
	value = _target.frozen


func apply(next_value: bool, delta: float, output_value := false) -> void:
	if kind == "quest_goal":
		var rising := next_value and not value
		value = next_value
		var state: EmberExploreState = get_parent().progress_state
		if rising and state != null and not state.combat_party_locked:
			state.complete_mechanism_objective(quest_binding.get("quest", ""), quest_binding.get("objective", ""))
		return
	if kind == "camera":
		if value != next_value and is_instance_valid(_target):
			_target.apply_signal(self, next_value)
		value = next_value
		return
	value = next_value
	if not is_instance_valid(_target): return
	if kind == "attract":
		if value: _pull_body()
		return
	if kind == "release_rope":
		if value: _target.release_anchor()
		return
	if kind == "drive":
		_advance_drive(delta)
		return
	if kind == "door":
		var clearance := binding(clearance_path) as Area3D
		blocked = clearance == null
		# Only a passage that has started opening can be held open by a body.
		if clearance and openness > 0.0:
			for body in clearance.get_overlapping_bodies():
				if body != _target and not _target.is_ancestor_of(body): blocked = true; break
		openness = move_toward(openness, 1.0 if value or blocked else 0.0, delta / maxf(0.1, move_seconds))
		_update_door_pose()
	elif kind == "lamp" and _target is Light3D: _target.visible = value
	if _material:
		if kind == "light_receiver":
			var glow := Color("ffda85") if output_value else Color("67d6bd")
			_material.albedo_color = glow if value else Color("46515f")
			_material.emission_enabled = value
			_material.emission = glow
			return
		_material.albedo_color = Color("67d6bd") if value else Color("c79746") if kind == "plate" else Color("46515f")
		_material.emission_enabled = kind == "lamp" and value
		_material.emission = Color("67d6bd") if value else Color.BLACK


func present_battle_door(open: bool) -> void:
	if kind != "door" or not is_instance_valid(_target):
		return
	var target_openness := 1.0 if open else 0.0
	if openness == target_openness:
		return
	openness = target_openness
	_update_door_pose()


func _update_door_pose() -> void:
	var travel := smoothstep(0.0, 1.0, openness) if ease_door_motion else openness
	_target.position = _closed + open_offset * travel


func drive_path_available() -> bool:
	return is_instance_valid(_target) and not _drive_points.is_empty() and _drive_points.all(
		func(point): return is_instance_valid(point) and point.is_inside_tree()
	)

func _advance_drive(delta: float) -> void:
	if not drive_path_available(): return
	_drive_started = _drive_started or value
	var active := value if return_on_off else _drive_started
	openness = move_toward(openness, 1.0 if active else 0.0, delta / maxf(0.1, move_seconds))
	var route_position := openness * _drive_points.size()
	var segment := mini(floori(route_position), _drive_points.size() - 1)
	var parent := _target.get_parent() as Node3D
	var inverse := parent.global_transform.affine_inverse() if parent != null and not _target.top_level else Transform3D.IDENTITY
	var begin := _drive_start if segment == 0 else inverse * _drive_points[segment - 1].global_transform
	var end := inverse * _drive_points[segment].global_transform
	var weight := route_position - segment
	_target.transform = end if weight >= 1.0 else begin.interpolate_with(end, weight)


func _pull_body() -> void:
	var body := _target as RigidBody3D
	var destination := binding(stop_path) as Marker3D
	var circuit := get_parent()
	var state: EmberExploreState = circuit.progress_state
	if destination == null or body == null or body.freeze or (state != null and state.combat_party_locked):
		return
	if body.has_method("is_carried") and body.is_carried(): return
	var offset := destination.global_position - body.global_position
	offset.y = 0.0
	var velocity := body.linear_velocity
	velocity.y = 0.0
	if offset.length_squared() < 0.0016 and velocity.length_squared() < 0.01: return
	var desired_velocity := (offset * 5.0).limit_length(2.8)
	var acceleration := ((desired_velocity - velocity) * 12.0).limit_length(pull_acceleration)
	if acceleration.length_squared() < 0.0001: return
	body.sleeping = false
	body.apply_central_force(acceleration * body.mass)
