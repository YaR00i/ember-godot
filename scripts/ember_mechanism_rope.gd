@tool
extends Area3D
## Two scene anchors and one optional portable load. The save owner remains ExploreState.
@export_node_path("Node3D") var start_path: NodePath
@export_node_path("Node3D") var end_path: NodePath
@export_node_path("Node3D") var recovery_path: NodePath
@export_node_path("Node3D") var guide_path: NodePath
## Ordered from the tied end towards the load.
@export var guide_paths: Array[NodePath] = []
@export_node_path("Node3D") var cut_hint_path: NodePath
@export var cut_flag := ""
@export var allow_direct_cut := true
@export_range(0.05, 0.95, 0.01) var cut_position := 0.65
@export_range(0.01, 4.0, 0.01) var radius := 0.035
@export var end_offset := Vector3.ZERO
@export var guide_exit_offset := Vector3.ZERO
@export var towable := false
@export var auto_wrap := true
@export_range(0.1, 100.0, 0.1, "or_greater") var rope_length := 3.0
@export var available_flag := ""

var _start: Node3D
var _end: Node3D
var _load: RigidBody3D
var _state: EmberExploreState
const ContactPath := preload("res://scripts/ember_rope_contact_path.gd")
const RopeSpan := preload("res://scripts/ember_rope_span.gd")
const RopeTube := preload("res://scripts/ember_rope_tube.gd")
var _contact_path := ContactPath.new()
var _slack := RopeSpan.new()
var _tube: ImmediateMesh
var _stub: ImmediateMesh
var _unit := 1.0
var _last_rendered := PackedVector3Array()
var _last_stub := PackedVector3Array()
var _slack_points := PackedVector3Array()
var _slack_first := Vector3.ZERO
var _slack_last := Vector3.ZERO
var _cut_shape: CollisionShape3D
var _anchor_offset := Vector3.ZERO
var _cut := false
var _holder: WeakRef
var _handle: Area3D
var _release_path := PackedVector3Array()
var _release_length := 0.0
var _release_slide := 0.0
var _release_elapsed := 0.0
var _pull_exclusions: Array[RID] = []
var _release_side := Vector3.RIGHT
var _remaining_length := 0.0
var _stub_length := 0.0
var _loose_tip := Vector3.INF
var _detached_hook := Vector3.INF
var _held_hero := ""
var _tow_demand := 0.0
var _drawn_length := 0.0
var _last_load_point := Vector3.INF

func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	var fibre := StandardMaterial3D.new()
	fibre.albedo_color = Color("a37b49")
	fibre.roughness = 0.92
	fibre.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tube = _new_mesh(fibre)
	_stub = _new_mesh(fibre)
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is EmberMapLoader:
			_unit = maxf(0.1, ancestor.imported_tile_size)
			break
		ancestor = ancestor.get_parent()
	_cut_shape = CollisionShape3D.new()
	_cut_shape.name = "BodyShape"
	var shape := SphereShape3D.new()
	shape.radius = maxf(radius * 2.5, 0.08)
	_cut_shape.shape = shape
	add_child(_cut_shape)
	if Engine.is_editor_hint():
		set_process(true)
		return
	_state = get_node_or_null("/root/EmberExploreProgress")
	_bind()

func reset_flag_keys() -> PackedStringArray:
	if cut_flag.is_empty():
		return PackedStringArray()
	return PackedStringArray([cut_flag, cut_flag + "_end", cut_flag + "_untied", cut_flag + "_anchor"])

func _new_mesh(fibre: StandardMaterial3D) -> ImmediateMesh:
	var instance := MeshInstance3D.new()
	var tube := ImmediateMesh.new()
	instance.mesh = tube
	instance.material_override = fibre
	add_child(instance)
	instance.top_level = true
	instance.global_transform = Transform3D.IDENTITY
	return tube

func _bind() -> void:
	_start = get_node_or_null(start_path) as Node3D if not start_path.is_empty() else null
	_end = get_node_or_null(end_path) as Node3D if not end_path.is_empty() else null
	_load = _end as RigidBody3D
	if not is_instance_valid(_start) or not is_instance_valid(_end) or _state == null:
		return
	_anchor_offset = _end.suspension_origin() if _end.has_method("suspension_origin") else _end.global_position
	_cut = not cut_flag.is_empty() and bool(_state.flags.get(cut_flag, false))
	_stub_length = 0.0 if _cut and _state.flags.get(cut_flag + "_anchor", false) else _cut_distance()
	_remaining_length = maxf(0.1, rope_length - _stub_length)
	if _cut and is_instance_valid(_load) and _load.has_method("restore_suspension_release"):
		_load.restore_suspension_release(_recovery(), _anchor_offset)
		_loose_tip = _read_offset("_end", Vector3.INF)
		_detached_hook = _read_offset("_untied", Vector3.INF)
		_make_handle()
	elif not towable and is_instance_valid(_load) and _load.has_method("attach_suspension"):
		_load.attach_suspension(self)
	if is_instance_valid(_load) and _load.has_method("bind_rope") and not _detached_hook.is_finite():
		_load.bind_rope(self)
	if towable and not _cut and is_instance_valid(_load):
		_loose_tip = _start.global_position
		_make_handle()
	collision_layer = 4 if allow_direct_cut and not towable and not _cut and not cut_flag.is_empty() else 0
	_sync_cut_hint()
	_update_span()

func _process(dt: float) -> void:
	if Engine.is_editor_hint():
		_start = get_node_or_null(start_path) as Node3D if not start_path.is_empty() else null
		_end = get_node_or_null(end_path) as Node3D if not end_path.is_empty() else null
	if not _release_path.is_empty():
		_release_elapsed += dt
	_update_span()

func _update_span() -> void:
	if not is_instance_valid(_start) or not is_instance_valid(_end):
		_draw_path([])
		return
	if towable and not _cut and not Engine.is_editor_hint() and not is_available():
		_draw_path([])
		return
	var first := _start_point()
	var last := _hook()
	if _cut:
		_draw_release(first, last)
		return
	var points := _rope_path(first, last)
	if not towable:
		_cut_shape.global_position = first.lerp(points[1], cut_position)
	points = _slack_path(points, rope_length)
	_draw_path(points)

func _rope_path(first: Vector3, last: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array([first])
	if not _cut and (not guide_paths.is_empty() or not guide_path.is_empty()):
		points.append_array(_guide_points())
	elif towable or _cut:
		points.append_array(_contact_path.contacts)
	points.append(last)
	return points

func _guide_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	for path in guide_paths:
		var guide := get_node_or_null(path) as Node3D
		if guide != null: points.append(guide.global_position)
	if points.is_empty() and not guide_path.is_empty():
		var guide := get_node_or_null(guide_path) as Node3D
		if guide != null:
			points.append(guide.global_position)
			if not guide_exit_offset.is_zero_approx():
				points.append(guide.to_global(guide_exit_offset))
	return points

func _draw_path(points: PackedVector3Array, stub := false) -> void:
	var mesh := _stub if stub else _tube
	if points == (_last_stub if stub else _last_rendered): return
	if stub:
		_last_stub = points
	else:
		_last_rendered = points
	mesh.clear_surfaces()
	RopeTube.draw(mesh, points, radius)

func _draw_release(first: Vector3, last: Vector3) -> void:
	var knot := _start.global_position
	if _release_path.is_empty():
		if _stub_length > 0.0:
			_draw_path(PackedVector3Array([knot, knot + Vector3.DOWN * _stub_length]), true)
		if _loose_tip.is_finite():
			var path := _slack_path(_rope_path(first, last), _remaining_length)
			_drawn_length = _path_length(path)
			_draw_path(path)
		else:
			_draw_path([])
		return
	var cut_at := _release_path[0]
	var stub_direction := (cut_at - knot).normalized().lerp(Vector3.DOWN, smoothstep(0.0, 0.40, _release_elapsed)).normalized()
	if _stub_length > 0.0:
		_draw_path(PackedVector3Array([knot, knot + stub_direction * knot.distance_to(cut_at)]), true)
	var path := _release_path.duplicate()
	path[path.size() - 1] = last
	var displacement := maxf(0.0, _path_length(path) - _release_length)
	var follow_through := smoothstep(0.22, 0.88, _release_elapsed) * (_release_length - _release_path[-2].distance_to(_release_path[-1]))
	_release_slide = maxf(_release_slide, displacement + follow_through)
	var remaining := _release_slide
	while path.size() > 1:
		var span := path[0].distance_to(path[1])
		if span > remaining:
			path[0] = path[0].lerp(path[1], remaining / span)
			break
		remaining -= span
		path.remove_at(0)
	if path.size() > 1:
		# Once the cut end has passed the beam, give the loose tip a small
		# damped flick while its other end continues to follow the falling load.
		var slack := smoothstep(0.28, 0.52, _release_elapsed)
		path[0] += _release_side * sin(_release_elapsed * 18.0) * exp(-_release_elapsed * 3.0) * slack * radius * 9.0
	if path.size() > 1:
		_draw_path(path)
	if _release_elapsed >= 0.88:
		if path.size() > 1:
			_loose_tip = _ground_point(path[0])
			var reach_side := Vector2(_loose_tip.x - last.x, _loose_tip.z - last.z)
			if reach_side.length() < radius * 15.0:
				_loose_tip = _rest_tip(last)
			_write_point("_end", _loose_tip)
		_release_path.clear()
		_make_handle()

func _path_length(points: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length

func _usable_length() -> float:
	return _remaining_length if _cut else rope_length

func _slack_path(points: PackedVector3Array, material_length: float) -> PackedVector3Array:
	if _slack_points.size() < 2: return points
	if material_length - _path_length(points) < _unit * 0.035: return points
	var full_span := _uses_full_slack_span()
	var last := points[-1] if full_span else points[1]
	var result := _slack_points.duplicate()
	# Keep the tube attached between physics frames as the endpoints move.
	for i in result.size():
		var t := float(i) / (result.size() - 1)
		result[i] += (points[0] - _slack_first).lerp(last - _slack_last, t)
	if not full_span:
		for i in range(2, points.size()):
			result.append(points[i])
	return result

func _simulate_slack(dt: float) -> void:
	if not is_instance_valid(_start) or not is_instance_valid(_end): return
	if not _release_path.is_empty() or (_cut and not _loose_tip.is_finite()): return
	var points := _rope_path(_start_point(), _hook())
	var path_length := _path_length(points)
	var spare_length := _usable_length() - path_length
	if spare_length < _unit * 0.035:
		_slack_points.clear()
		_slack.reset()
		return
	# Fixed, authored guides are supports. Automatic bends only describe
	# where a taut rope would run. Use them to seed the loose chain, then let
	# its own contacts and gravity move every point between hand and hook.
	var full_span := _uses_full_slack_span()
	var route := points if full_span else points.slice(0, 2)
	var length := _usable_length() if full_span else spare_length + route[0].distance_to(route[1])
	_slack_first = route[0]
	_slack_last = route[-1]
	_slack_points = _slack.update(get_world_3d().direct_space_state, route, length, radius, _unit, dt)

func _uses_full_slack_span() -> bool:
	return _cut or (towable and (guide_paths.is_empty() and guide_path.is_empty()))

func _recovery() -> Vector3:
	var marker := get_node_or_null(recovery_path) as Node3D if not recovery_path.is_empty() else null
	return marker.global_position if marker != null else _anchor_offset

func _sync_cut_hint() -> void:
	if cut_hint_path.is_empty(): return
	var hint := get_node_or_null(cut_hint_path) as Node3D
	if hint != null: hint.visible = not _cut

func _start_point() -> Vector3:
	var actor := _holder.get_ref() as EmberPlayer if _holder != null else null
	if is_instance_valid(actor):
		return actor.global_position + _hand_offset(actor)
	if _loose_tip.is_finite():
		return _loose_tip
	return _start.global_position

func _hand_offset(actor: EmberPlayer) -> Vector3:
	return Vector3.UP * (actor.tile_size * 0.68)

func _hook() -> Vector3:
	return _detached_hook if _detached_hook.is_finite() else _end.to_global(end_offset)

func _cut_distance() -> float:
	var guides := _guide_points()
	var next := _end.to_global(end_offset) if guides.is_empty() else guides[0]
	return _start.global_position.distance_to(next) * cut_position

func _make_handle() -> void:
	if not is_instance_valid(_load) or _detached_hook.is_finite() or is_instance_valid(_handle): return
	var handle := preload("res://scripts/ember_mechanism_rope_handle.gd").new()
	handle.rope = self
	add_child(handle)
	handle.global_position = _start_point()
	_handle = handle

func _read_offset(suffix: String, fallback: Vector3) -> Vector3:
	var values := str(_state.flags.get(cut_flag + suffix, "")).split_floats(",")
	return Vector3(values[0], values[1], values[2]) if values.size() == 3 else fallback

func _write_point(suffix: String, point: Vector3) -> void:
	if not cut_flag.is_empty() and point.is_finite():
		_state.set_flag(cut_flag + suffix, "%s,%s,%s" % [point.x, point.y, point.z], false)

func _ground_point(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at - Vector3.UP * 12.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position + Vector3.UP * radius if not hit.is_empty() else at

func _rest_tip(hook: Vector3) -> Vector3:
	var side := _start.global_basis.z
	side.y = 0.0
	if side.length_squared() < 0.01: side = _start.global_basis.x
	return _ground_point(hook + side.normalized() * minf(radius * 18.0, _remaining_length * 0.40))

func held_by(actor: Node3D) -> bool:
	return _holder != null and _holder.get_ref() == actor

func is_available() -> bool:
	if _cut:
		return _release_path.is_empty() and _loose_tip.is_finite() and not _detached_hook.is_finite() and is_instance_valid(_load) \
			and (not _load.has_method("can_pick_up") or _load.can_pick_up())
	return towable and (available_flag.is_empty() or (_state != null and bool(_state.flags.get(available_flag, false))))

func grab(actor: Node3D) -> String:
	if not actor is EmberPlayer or not is_available() or not is_instance_valid(_load):
		return "Верёвка недоступна"
	if held_by(actor):
		_release_holder()
		_state.save_autosave()
		return "Верёвка отпущена"
	if _holder != null or actor.has_meta("ember_held_rope") or actor.has_meta("ember_carried_item"):
		return "Освободи руки"
	if _load.has_method("is_carried") and _load.is_carried():
		return "Груз уже несут"
	if _load.has_method("can_pick_up") and not _load.can_pick_up():
		return "Дождись, пока груз опустится"
	var hand := actor.global_position + _hand_offset(actor)
	if _path_length(_rope_path(hand, _hook())) > _usable_length():
		return "Подойди ближе к концу верёвки"
	_holder = weakref(actor)
	_held_hero = actor.controlled_hero_id
	_pull_exclusions.assign([actor.get_rid(), _load.get_rid()])
	actor.set_meta("ember_held_rope", weakref(self))
	return "Верёвка в руках · отойди, чтобы натянуть"

func _release_holder() -> void:
	var actor := _holder.get_ref() as Node3D if _holder != null else null
	if is_instance_valid(actor):
		actor.remove_meta("ember_held_rope")
		if _cut and is_instance_valid(_load) and not _detached_hook.is_finite():
			_loose_tip = _ground_point(actor.global_position + Vector3.UP * 0.2)
			_write_point("_end", _loose_tip)
	_holder = null
	_tow_demand = 0.0
	_contact_path.clear()
	_pull_exclusions.clear()

func _exit_tree() -> void:
	var actor := _holder.get_ref() as Node3D if _holder != null else null
	if is_instance_valid(actor): actor.remove_meta("ember_held_rope")

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint(): return
	if _cut and _release_path.is_empty() and is_instance_valid(_load) and not _detached_hook.is_finite():
		if _load.has_method("can_pick_up") and not _load.can_pick_up(): return
		var hook_at := _hook()
		if _holder == null and _last_load_point.is_finite() and _loose_tip.is_finite() \
			and _loose_tip.distance_to(hook_at) > _remaining_length:
			# A loose end trails after a displaced load instead of jumping
			# back to the post. This also keeps the grounded span bounded.
			_loose_tip = _ground_point(hook_at + (_loose_tip - hook_at).limit_length(_remaining_length - radius))
			_write_point("_end", _loose_tip)
		if not _loose_tip.is_finite() or _loose_tip.distance_to(_hook()) > _remaining_length:
			_loose_tip = _rest_tip(_hook())
			_write_point("_end", _loose_tip)
		_last_load_point = hook_at
		if is_instance_valid(_handle):
			_handle.global_position = _loose_tip
	if _holder == null:
		_simulate_slack(delta)
		return
	var actor := _holder.get_ref() as EmberPlayer
	if not is_instance_valid(actor) or not is_instance_valid(_load) or not is_available() or _state.combat_party_locked \
		or actor.is_defeated() or actor.controlled_hero_id != _held_hero or (_load.has_method("is_carried") and _load.is_carried()):
		_release_holder()
		return
	var hand := _start_point()
	var hook := _load.to_global(end_offset)
	if (_cut or _guide_points().is_empty()) and auto_wrap:
		_contact_path.update(get_world_3d().direct_space_state, hand, hook, radius, _pull_exclusions)
	_simulate_slack(delta)
	if _contact_path.blocked: return
	var path := _rope_path(hand, hook)
	var length := _path_length(path)
	var demand := maxf(_tow_demand, length - _usable_length() + 0.035)
	_tow_demand = 0.0
	if demand <= 0.0 or _load.freeze: return
	var pull_toward := path[path.size() - 2]
	var direction := pull_toward - hook
	# The contact traces the thin rope. Pull a ground load toward a parallel
	# line with enough room for its physical body to clear the same corner.
	if not _contact_path.contacts.is_empty():
		var previous := path[path.size() - 3]
		var incoming := Vector3(direction.x, 0.0, direction.z).normalized()
		var outgoing := previous - pull_toward
		outgoing.y = 0.0
		var outward := (incoming - outgoing.normalized()).normalized()
		var box := _load.get_node_or_null("BodyShape") as CollisionShape3D
		if box != null and box.shape is BoxShape3D:
			var width: Vector3 = box.shape.size
			direction += outward * (Vector2(width.x, width.z).length() * 0.60)
	direction = direction.normalized()
	# Held input supplies tension even when the length constraint prevents
	# the carrier from moving any farther away in this physics frame.
	var force := clampf(demand * 440.0 - _load.linear_velocity.dot(direction) * 8.0, 0.0, 45.0)
	_load.apply_central_force(direction * force * _load.mass)

func limit_player_motion(actor: EmberPlayer, motion: Vector3) -> Vector3:
	if not held_by(actor) or not is_instance_valid(_load): return motion
	var hand := actor.global_position + _hand_offset(actor)
	var path := _rope_path(hand, _hook())
	var first_contact := path[1]
	var length := _path_length(path)
	var allowed := maxf(0.0, _usable_length() - length + hand.distance_to(first_contact))
	var proposed := hand + motion
	var increase := proposed.distance_to(first_contact) - hand.distance_to(first_contact)
	if increase <= 0.0 and not motion.is_zero_approx(): return motion
	_tow_demand = maxf(0.0, proposed.distance_to(first_contact) - allowed)
	if _tow_demand <= 0.0: return motion
	var radial := proposed - first_contact
	var vertical := radial.y
	var flat := Vector3(radial.x, 0.0, radial.z)
	var horizontal_limit := sqrt(maxf(0.0, allowed * allowed - vertical * vertical))
	var limited := first_contact + flat.limit_length(horizontal_limit) + Vector3.UP * vertical
	return limited - hand

func untie_for_pickup() -> void:
	if not (_cut or towable) or _detached_hook.is_finite(): return
	_release_holder()
	_detached_hook = _ground_point(_hook())
	_write_point("_untied", _detached_hook)
	if is_instance_valid(_handle): _handle.queue_free()

func receive_world_hit(_actor: Node3D, _direction: Vector3) -> bool:
	return allow_direct_cut and _release_span(false)

func release_anchor() -> bool:
	return _release_span(true)

func _release_span(at_anchor: bool) -> bool:
	if _cut or _state == null or cut_flag.is_empty() or not is_instance_valid(_start) or not is_instance_valid(_end):
		return false
	_release_path = _rope_path(_start_point(), _end.to_global(end_offset))
	if not at_anchor:
		_release_path[0] = _release_path[0].lerp(_release_path[1], cut_position)
	_release_side = _start.global_basis.x.normalized()
	_release_length = _path_length(_release_path)
	_stub_length = 0.0 if at_anchor else _cut_distance()
	_remaining_length = maxf(0.1, rope_length - _stub_length)
	_release_elapsed = 0.0
	_release_slide = 0.0
	_cut = true
	_release_holder()
	if is_instance_valid(_handle): _handle.queue_free()
	set_deferred("collision_layer", 0)
	if is_instance_valid(_load) and _load.has_method("release_suspension"):
		_load.release_suspension(self, _recovery())
	if at_anchor:
		_state.set_flags_batch({cut_flag: true, cut_flag + "_anchor": true})
	else:
		_state.set_flag(cut_flag, true)
	_sync_cut_hint()
	_update_span()
	return true

func world_hit_feedback() -> String:
	return "Верёвка перерезана"
