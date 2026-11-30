@tool
extends EmberInteract
## A tracked descent with steering around the tube axis. Route samples also
## let companions follow the same successful line through the obstacles.

const RIDER_CLEARANCE := Vector3(0, 0.5, 0)
const LEGACY_CABLE_HEIGHT := 25.0
const FOLLOW_DELAY := 0.38
const EXIT_BLEND_START := 0.86
enum Mode { CABLE, VINE, PIPE, CLIMB_ROPE, ICE }
@export_enum("Канат", "Лиана", "Труба", "Спускаемая верёвка", "Ледяной спуск") var route_mode: int = Mode.CABLE
@export var rope_flag := ""
@export_node_path("Marker3D") var climb_anchor_path: NodePath
@export_range(1.0, 180.0, 1.0) var speed := 38.0
@export_group("Переходы между ветками")
@export_node_path("Area3D") var left_vine: NodePath
@export_node_path("Area3D") var right_vine: NodePath
@export_range(0.05, 0.95, 0.01) var transfer_start := 0.25
@export_range(0.05, 0.95, 0.01) var transfer_end := 0.65
@export var carry_transfer_speed := false
@export_node_path("Area3D") var next_route: NodePath
@export var launch_at_exit := false
@export_group("")
@onready var landing := get_node_or_null("Landing") as Marker3D
@export_enum("Полутруба", "Закрытая труба") var cross_section := 0
@export_range(12.0, 80.0, 0.5) var radius := 25.0
@export_range(1, 32) var segment_count := 6
@export_range(0.5, 4.0, 0.05) var steer_rate := 1.65
@export_group("Ледяной спуск")
@export_range(8.0, 96.0, 1.0) var ice_width := 34.0
@export_range(0.0, 400.0, 1.0) var ice_acceleration := 175.0
@export_range(0.0, 60.0, 1.0) var ice_steering := 29.0
@export_group("")
@export_storage var point_widths := PackedFloat32Array()
@export_tool_button("Редактировать точки маршрута", "Path3D") var edit_route_points := _edit_route_points
const Obstacle := preload("res://scripts/ember_pipe_obstacle.gd")
const RopeSpan := preload("res://scripts/ember_rope_span.gd")
const RopeTube := preload("res://scripts/ember_rope_tube.gd")
const CLIMB_RADIUS := 0.0275
# The long, hanging span needs more passes to hold its length under a rider.
const CLIMB_CONSTRAINT_PASSES := 60
const RopeShader := preload("res://shaders/ember_route_rope.gdshader")
var _angle := 0.0
var _samples: Array[Vector2] = []
var _shell: MeshInstance3D
var _ice_body: StaticBody3D
var _ice_visual: MeshInstance3D
var _ice_shape: CollisionShape3D
var _line: MeshInstance3D
var _transfer_sign: Label3D
var _air_samples: Array[Vector3] = []
var _air_step := 0.0
var _preview_key: Array = []
var _width_stations := PackedFloat32Array()
var _climb_reverse := false
var _rope_material: ShaderMaterial
var _rope_load := 0.0
var _rope_phase := 0.0
var _rope_amount := 0.0
var _rope_active := false
var _climb_span := RopeSpan.new()
var _climb_mesh := ImmediateMesh.new()
var _climb_seed := PackedVector3Array()
var _climb_unit := 16.0
var _climb_reach := 18.0
var _climb_quiet := 0.0
var _climb_rendered := PackedVector3Array()


func _ready() -> void:
	super._ready()
	_refresh_geometry()
	if Engine.is_editor_hint():
		set_process(true)
	else:
		set_physics_process(is_climb_rope() and _rope_deployed())
		var approach := get_node_or_null("ApproachView") as Area3D
		if approach != null and is_pipe():
			approach.body_entered.connect(_on_approach_entered)
			approach.body_exited.connect(_on_approach_exited)


func _process(_dt: float) -> void:
	if not Engine.is_editor_hint():
		if not _rope_active:
			_rope_amount = move_toward(_rope_amount, 0.0, _dt * 1.8)
			_rope_phase += _dt * 8.0
			_sync_rope_shader()
			if _rope_amount <= 0.0:
				set_process(false)
		return
	var key := [_local_point(1.0), route_mode, radius, cross_section, segment_count,
		left_vine, right_vine, transfer_start, transfer_end, _climb_anchor(), ice_width, point_widths]
	var path := _route_path()
	if path != null:
		key.append_array([path.transform, path.curve.bake_interval])
		for i in path.curve.point_count:
			key.append_array([path.curve.get_point_position(i), path.curve.get_point_in(i), path.curve.get_point_out(i)])
	for child in get_children():
		if child is Obstacle:
			key.append_array([child.get_instance_id(), child.segment, child.segment_offset, child.wall_angle])
	if key != _preview_key:
		_preview_key = key
		_refresh_geometry()


func _on_approach_entered(body: Node3D) -> void:
	if body is EmberPlayer and is_instance_valid(body.camera_rig):
		body.camera_rig.set_pipe_approach(self)


func _on_approach_exited(body: Node3D) -> void:
	if body is EmberPlayer and is_instance_valid(body.camera_rig):
		body.camera_rig.clear_pipe_approach(self)


func refresh_runtime_binding() -> void:
	if not Engine.is_editor_hint():
		if route_mode == Mode.ICE:
			remove_from_group("ember_interact")
			return
		add_to_group("ember_interact")
		if route_mode == Mode.CLIMB_ROPE and is_instance_valid(_line):
			_line.visible = _rope_deployed()
			if _line.visible and _climb_span.points.is_empty():
				set_physics_process(true)


func can_mount(actor: CharacterBody3D) -> bool:
	if route_mode == Mode.ICE or route_length() < 1.0:
		return false
	if route_mode == Mode.CLIMB_ROPE and not _rope_deployed():
		return false
	var entrance := _entry_for(actor.global_position)
	if actor.global_position.distance_to(entrance) > 8.0:
		return false
	if absf(actor.global_position.y - entrance.y) > 2.0:
		return false
	if linked_route() != null or (is_pipe() and launch_at_exit):
		return true
	var exit := route_point(1.0)
	var ray := PhysicsRayQueryParameters3D.create(
		exit + Vector3.UP * 2.0, exit - Vector3.UP * 2.0, 1
	)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func duration() -> float:
	return maxf(0.001, route_length() / maxf(1.0, speed))


func _edit_route_points() -> void:
	var path := get_node_or_null("RoutePath") as Path3D
	var target: Node3D = path if path != null else landing
	if is_instance_valid(target):
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(target)
		EditorInterface.edit_node(target)


func _route_path() -> Path3D:
	var path := get_node_or_null("RoutePath") as Path3D
	return path if path != null and path.curve != null and path.curve.point_count >= 2 else null


func route_length() -> float:
	var path := _route_path()
	if path != null:
		return path.curve.get_baked_length()
	return landing.position.length() if is_instance_valid(landing) else 0.0


func default_width() -> float:
	match route_mode:
		Mode.PIPE: return radius * 2.0
		Mode.ICE: return ice_width
		Mode.VINE: return 7.0
		Mode.CABLE: return 1.2
	return 0.0


func _refresh_width_stations() -> void:
	_width_stations.clear()
	var path := _route_path()
	if path == null or path.curve.point_count != point_widths.size(): return
	var curve := path.curve
	var length := curve.get_baked_length()
	if length <= 0.0: return
	_width_stations.append(0.0)
	for index in range(1, curve.point_count - 1):
		var station := curve.get_closest_offset(curve.get_point_position(index)) / length
		_width_stations.append(maxf(_width_stations[-1], station))
	_width_stations.append(1.0)


func width_at(progress: float) -> float:
	var fallback := default_width()
	if _width_stations.is_empty() or _width_stations.size() != point_widths.size(): return fallback
	var at := clampf(progress, 0.0, 1.0)
	var index := clampi(_width_stations.bsearch(at), 1, _width_stations.size() - 1)
	var start := _width_stations[index - 1]
	var end := _width_stations[index]
	var left := point_widths[index - 1]
	var right := point_widths[index]
	return lerpf(left if left > 0.0 else fallback, right if right > 0.0 else fallback,
		inverse_lerp(start, end, at) if end > start else 0.0)


func _local_point(progress: float) -> Vector3:
	var path := _route_path()
	var t := clampf(progress, 0.0, 1.0)
	if path != null:
		return path.transform * path.curve.sample_baked(t * path.curve.get_baked_length())
	return landing.position * t if is_instance_valid(landing) else Vector3.ZERO


func route_point(progress: float) -> Vector3:
	return to_global(_local_point(progress))


func distance_to_world(world: Vector3) -> float:
	return world.distance_to(_entry_for(world))


func _entry_for(world: Vector3) -> Vector3:
	var top := route_point(0.0)
	var bottom := route_point(1.0)
	if is_climb_rope() and _rope_deployed() and world.distance_squared_to(bottom) < world.distance_squared_to(top):
		return bottom
	return top


func _rope_deployed() -> bool:
	var progress := _progress()
	return progress != null and bool(progress.flags.get(rope_flag, false))


func _local_forward(progress: float) -> Vector3:
	var t := clampf(progress, 0.0, 1.0)
	var delta := 0.5 / maxf(1.0, route_length())
	return (_local_point(t + delta) - _local_point(t - delta)).normalized()


func _local_right(progress: float) -> Vector3:
	var right := _local_forward(progress).cross(Vector3.UP).normalized()
	return right if not right.is_zero_approx() else Vector3.BACK


func is_pipe() -> bool:
	return route_mode == Mode.PIPE


func is_vine() -> bool:
	return route_mode == Mode.VINE

func is_climb_rope() -> bool:
	return route_mode == Mode.CLIMB_ROPE

func follower_delay() -> float:
	# Leave room for the next body and its overhead grip on a vertical line.
	return maxf(FOLLOW_DELAY, _climb_unit * 1.25 / maxf(speed, 1.0)) if is_climb_rope() else FOLLOW_DELAY

func is_cable() -> bool:
	return route_mode == Mode.CABLE

func cable_grip_at(elapsed: float, spacing: float) -> Dictionary:
	if is_climb_rope():
		return _climb_grip_at(elapsed, spacing)
	var length := route_length()
	if not is_cable() or length <= spacing * 2.0 or elapsed >= duration():
		return {}
	var progress := clampf(elapsed / duration(), 0.0, 1.0)
	var offset := spacing / length
	var center := clampf(progress, offset, 1.0 - offset)
	var left := _cable_point(center - offset)
	var right := _cable_point(center + offset)
	return {
		"points": PackedVector3Array([left, right]),
		"tangent": left.direction_to(right),
		"weight": smoothstep(0.0, 0.16, elapsed) * smoothstep(0.0, 0.22, duration() - elapsed),
	}

func _line_height() -> float:
	# Platform prefabs place the rider on a deck and build the line relative to it.
	# Construction routes store the line itself as RoutePath and have no Landing marker.
	if not is_instance_valid(landing):
		return 0.0
	return -3.0 if is_vine() else LEGACY_CABLE_HEIGHT


func _cable_point(progress: float) -> Vector3:
	return to_global(_local_point(progress) + Vector3.UP * _line_height()) + rope_offset(progress)


func supports_transfers() -> bool:
	return route_mode in [Mode.VINE, Mode.CABLE]


func linked_route() -> Node3D:
	if next_route.is_empty() or route_mode not in [Mode.CABLE, Mode.VINE, Mode.PIPE]:
		return null
	var target := get_node_or_null(next_route)
	if target == self or not target is EmberInteract or target.get_script() != get_script():
		return null
	if target.route_mode not in [Mode.CABLE, Mode.VINE, Mode.PIPE] or target.route_length() < 1.0:
		return null
	return target if route_point(1.0).distance_to(target.route_point(0.0)) <= 1.0 else null


func vine_transfer_target(elapsed: float, direction: int) -> Node3D:
	if not supports_transfers():
		return null
	var progress := elapsed / duration()
	if progress < transfer_start or progress > transfer_end:
		return null
	var path := left_vine if direction < 0 else right_vine
	var target := get_node_or_null(path) as Node3D if not path.is_empty() else null
	if target == self or not target is EmberInteract or target.get_script() != get_script():
		return null
	if not target.supports_transfers() or (target.route_mode != route_mode and not carry_transfer_speed):
		return null
	return target


func distance_to_ride_line(at: Vector3) -> float:
	var path := _route_path()
	if path != null:
		return at.distance_to(path.to_global(path.curve.get_closest_point(path.to_local(at))))
	return at.distance_to(Geometry3D.get_closest_point_to_segment(at, route_point(0.0), route_point(1.0)))



func vine_arrival_time(at: Vector3, advance: float, incoming_speed := 0.0) -> float:
	var advance_on_route := advance * incoming_speed / speed if incoming_speed > 0.0 else advance
	var path := _route_path()
	if path != null:
		var arrival := path.curve.get_closest_offset(path.to_local(at)) / maxf(1.0, speed) + advance_on_route
		return arrival if arrival > 0.0 and arrival < duration() - 0.15 else -1.0
	var axis := route_point(1.0) - route_point(0.0)
	if axis.length_squared() < 1.0:
		return -1.0
	var progress := (at - global_position).dot(axis) / axis.length_squared()
	var arrival := progress * duration() + advance_on_route
	return arrival if arrival > 0.0 and arrival < duration() - 0.15 else -1.0


func vine_hint(elapsed: float) -> String:
	var sides := PackedStringArray()
	if vine_transfer_target(elapsed, -1) != null:
		sides.append("A — влево")
	var right := vine_transfer_target(elapsed, 1)
	if right != null:
		sides.append("D — на лиану" if not is_vine() and right.is_vine() else "D — вправо")
	return "Прыжок · " + "  /  ".join(sides) if not sides.is_empty() else prompt()


func prompt() -> String:
	match route_mode:
		Mode.PIPE: return "Спуститься по трубе"
		Mode.VINE: return "Спуститься по лиане"
		Mode.CLIMB_ROPE: return "Подняться / спуститься по верёвке" if _rope_deployed() else "Спустить верёвку"
	return "Спуститься по канату"


func activate_from(actor: Node3D) -> String:
	if route_mode == Mode.CLIMB_ROPE and not _rope_deployed():
		if rope_flag.is_empty() or actor.global_position.distance_to(route_point(0.0)) > 8.0:
			return "До верёвки нужно добраться сверху."
		var progress := _progress()
		if progress != null:
			progress.set_flag(rope_flag, true)
			refresh_runtime_binding()
			_climb_quiet = 0.0
			set_physics_process(true)
		return "Верёвка спущена. Теперь по ней можно подняться."
	if actor.begin_zipline(self):
		return ride_hint()
	return "Подойди к началу маршрута и освободи руки."


func ride_hint() -> String:
	return "Спуск по трубе · A / D — смещение по стенке" if is_pipe() else prompt()


func start_ride(at: Vector3) -> void:
	_climb_reverse = route_mode == Mode.CLIMB_ROPE and _entry_for(at).is_equal_approx(route_point(1.0))
	_angle = 0.0
	_air_samples.clear()
	_samples.assign([Vector2.ZERO])


func advance_rope_load(elapsed: float, dt: float) -> void:
	var progress := clampf(elapsed / duration(), 0.0, 1.0)
	_rope_load = 1.0 - progress if _climb_reverse else progress
	if is_climb_rope():
		_rope_active = _climb_contact_weight(_rope_load) > 0.0
		return
	if _rope_material == null:
		return
	_rope_active = true
	_rope_amount = move_toward(_rope_amount, 1.0, dt * 5.0)
	_rope_phase += dt * 8.0
	_sync_rope_shader()


func release_rope_load() -> void:
	_rope_active = false
	if is_climb_rope():
		_climb_quiet = 0.0
		return
	if _rope_material != null:
		set_process(true)


func _sync_rope_shader() -> void:
	if _rope_material == null:
		return
	_rope_material.set_shader_parameter("load_progress", _rope_load)
	_rope_material.set_shader_parameter("load_amount", _rope_amount)
	_rope_material.set_shader_parameter("phase", _rope_phase)


func rope_offset(progress: float) -> Vector3:
	if _rope_material == null:
		return Vector3.ZERO
	var wave := sin(_rope_phase - progress * 5.0)
	# Keep the shader and the rider's CPU sample on the same curve.
	var sag := minf(progress, _rope_load) * (1.0 - maxf(progress, _rope_load))
	var sway := wave * 0.65 * 4.0 * progress * (1.0 - progress)
	return global_basis * Vector3(0.0, -10.0 * sag, sway) * _rope_amount


func steer_ride(elapsed: float, dt: float, steering: float) -> void:
	if not is_pipe() or elapsed >= duration() * (1.0 if cross_section == 1 else EXIT_BLEND_START):
		return
	_angle += steering * steer_rate * dt
	if cross_section == 0:
		_angle = clampf(_angle, -1.18, 1.18)
	_samples.append(Vector2(elapsed, _angle))


func _climb_anchor() -> Vector3:
	if not is_climb_rope():
		return Vector3.ZERO
	var anchor := get_node_or_null(climb_anchor_path) as Marker3D if not climb_anchor_path.is_empty() else null
	if anchor != null:
		return anchor.global_position
	var bottom := route_point(1.0)
	return Vector3(bottom.x, route_point(0.0).y + _climb_unit * 1.3, bottom.z)


func _climb_outward() -> Vector3:
	var side := _climb_anchor() - route_point(0.0)
	side.y = 0.0
	return global_basis.x.normalized() if side.is_zero_approx() else side.normalized()


func _climb_contact_weight(progress: float) -> float:
	var length := route_length()
	var distance := length * progress
	var from_ground := length - distance
	return smoothstep(0.20, 0.64, distance / _climb_unit) * smoothstep(0.02, 0.55, from_ground / _climb_unit)


func _climb_grip_progress(progress: float) -> float:
	var rope_length := _climb_seed[0].distance_to(_climb_seed[-1])
	var fraction := 1.0 - clampf(_climb_reach / maxf(rope_length, 0.001), 0.0, 0.9)
	return progress * fraction


func set_climb_reach(height: float) -> void:
	_climb_reach = height
	_climb_quiet = 0.0
	set_physics_process(true)


func _climb_grip_at(elapsed: float, spacing: float) -> Dictionary:
	if _climb_span.points.is_empty():
		return {}
	var t := clampf(elapsed / duration(), 0.0, 1.0)
	var progress := 1.0 - t if _climb_reverse else t
	var weight := _climb_contact_weight(progress)
	if weight <= 0.0:
		return {}
	var rope_length := _climb_seed[0].distance_to(_climb_seed[-1])
	var center := _climb_grip_progress(progress) * rope_length
	var travel := _climb_grip_progress(t) * rope_length
	var stride := spacing * 4.8
	var direction := -1.0 if _climb_reverse else 1.0
	var points := PackedVector3Array()
	var opening := PackedFloat32Array()
	var distances := PackedFloat32Array()
	for hand in 2:
		var phase := fposmod(travel / stride + hand * 0.5, 1.0)
		var reach := smoothstep(0.54, 0.98, phase)
		# During the hold, phase cancels the rider's travel along the rope.
		var distance := clampf(center + direction * stride * (0.5 - phase + reach), 0.0, rope_length)
		var release := smoothstep(0.54, 0.67, phase) * (1.0 - smoothstep(0.84, 0.98, phase))
		points.append(_climb_span.sample(distance / rope_length))
		opening.append(release)
		distances.append(distance)
	var grip := center / rope_length
	var tangent := _climb_span.sample(grip - 0.01).direction_to(_climb_span.sample(grip + 0.01))
	return {"points": points, "tangent": tangent, "weight": weight,
		"climb_outward": _climb_outward(), "opening": opening, "distances": distances}


func _physics_process(dt: float) -> void:
	if Engine.is_editor_hint() or not is_climb_rope() or not _rope_deployed():
		set_physics_process(false)
		return
	var bottom := route_point(1.0) + Vector3.UP * CLIMB_RADIUS * _climb_unit
	_climb_seed = PackedVector3Array([_climb_anchor(), bottom])
	var weight := _climb_contact_weight(_rope_load) if _rope_active else 0.0
	var grip := _climb_grip_progress(_rope_load) if weight > 0.0 else -1.0
	var acceleration := (Vector3.DOWN * 18.0 + _climb_outward() * 7.5) * (_climb_unit * weight)
	var points := _climb_span.update(get_world_3d().direct_space_state, _climb_seed, _climb_seed[0].distance_to(bottom),
		CLIMB_RADIUS * _climb_unit, _climb_unit, dt, true, grip, acceleration, CLIMB_CONSTRAINT_PASSES)
	if _climb_rendered.size() == points.size() and not _rope_active:
		var movement := 0.0
		for i in points.size():
			movement = maxf(movement, points[i].distance_squared_to(_climb_rendered[i]))
		_climb_quiet = _climb_quiet + dt if movement < pow(_climb_unit * 0.0008, 2) else 0.0
		if _climb_quiet >= 0.50: set_physics_process(false)
	if _climb_rendered != points:
		# The solver mutates its point buffer in place. Keep the last drawn pose independent.
		_climb_rendered = points.duplicate()
		_draw_climb(points)


func _draw_climb(points: PackedVector3Array) -> void:
	var local := PackedVector3Array()
	for point in points:
		local.append(_line.to_local(point))
	_climb_mesh.clear_surfaces()
	RopeTube.draw(_climb_mesh, local, CLIMB_RADIUS * _climb_unit)


func rider_position(elapsed: float) -> Vector3:
	var total := duration()
	if elapsed > total and not _air_samples.is_empty():
		var sample := clampf((elapsed - total) / _air_step, 0.0, _air_samples.size() - 1)
		var index := floori(sample)
		return _air_samples[index].lerp(_air_samples[mini(index + 1, _air_samples.size() - 1)], sample - index)
	var t := clampf(elapsed / total, 0.0, 1.0)
	var progress := 1.0 - t if _climb_reverse else t
	var baseline := route_point(progress) + RIDER_CLEARANCE + rope_offset(progress)
	if is_climb_rope() and not _climb_span.points.is_empty():
		var grip := _climb_span.sample(_climb_grip_progress(progress))
		var hanging := grip - Vector3.UP * _climb_reach + _climb_outward() * _climb_unit * 0.22
		return baseline.lerp(hanging, _climb_contact_weight(progress))
	return baseline + global_basis * _wall_offset(_rider_angle(elapsed), _local_right(t), t) if is_pipe() else baseline


func begin_air_exit(step: float, at: Vector3) -> void:
	_air_step = step
	_air_samples.assign([at])


func record_air_exit(at: Vector3) -> void:
	_air_samples.append(at)


func rider_basis(elapsed: float) -> Basis:
	var progress := clampf(elapsed / duration(), 0.0, 1.0)
	var forward := pipe_forward(elapsed)
	var up := global_basis * _surface_normal(_rider_angle(elapsed), _local_forward(progress), _local_right(progress))
	var wall_pose := Basis(up.cross(forward).normalized(), up, forward)
	if elapsed <= duration():
		return wall_pose
	var flat_forward := Vector3(forward.x, 0.0, forward.z).normalized()
	var upright := Basis(Vector3.UP.cross(flat_forward), Vector3.UP, flat_forward)
	return wall_pose.slerp(upright, smoothstep(0.0, 0.45, elapsed - duration()))


func pipe_forward(elapsed: float = 0.0) -> Vector3:
	return (global_basis * _local_forward(elapsed / duration())).normalized()


func _rider_angle(elapsed: float) -> float:
	var t := clampf(elapsed / duration(), 0.0, 1.0)
	var angle := _sample_angle(elapsed)
	return angle if cross_section == 1 or t < EXIT_BLEND_START else lerp_angle(angle, 0.0, smoothstep(EXIT_BLEND_START, 1.0, t))


func _surface_normal(angle: float, forward: Vector3, right: Vector3) -> Vector3:
	return (Vector3.UP * sin(angle) + right * cos(angle)).cross(forward).normalized()


func _sample_angle(elapsed: float) -> float:
	if _samples.is_empty():
		return 0.0
	for index in range(_samples.size() - 1, 0, -1):
		var next := _samples[index]
		var previous := _samples[index - 1]
		if elapsed >= previous.x:
			return lerpf(previous.y, next.y, clampf(inverse_lerp(previous.x, next.x, elapsed), 0.0, 1.0))
	return 0.0


func _wall_offset(angle: float, right: Vector3, progress: float) -> Vector3:
	return width_at(progress) * 0.5 * (Vector3.UP * (1.0 - cos(angle)) + right * sin(angle))


func _place_obstacles() -> void:
	for child in get_children():
		if child is Obstacle:
			var segment := clampi(child.segment, 1, segment_count)
			var progress: float = (segment - 1 + child.segment_offset) / float(segment_count)
			var angle := deg_to_rad(child.wall_angle)
			var forward := _local_forward(progress)
			var right := _local_right(progress)
			child.position = _local_point(progress) + _wall_offset(angle, right, progress)
			if not forward.is_zero_approx():
				var up := _surface_normal(angle, forward, right)
				child.basis = Basis(forward, up, forward.cross(up)).orthonormalized()


func ride_camera_origin(elapsed: float, torso: Vector3) -> Vector3:
	var forward := pipe_forward(elapsed)
	var horizontal := Vector3(forward.x, 0.0, forward.z).normalized()
	if cross_section == 0:
		return torso + Vector3.UP * 37.0 - horizontal * 56.0
	var progress := clampf(elapsed / duration(), 0.0, 1.0)
	var center := route_point(progress)
	var behind := progress - 56.0 / maxf(1.0, route_length() * Vector2(forward.x, forward.z).length())
	var camera_center := route_point(behind)
	if behind < 0.0:
		camera_center += pipe_forward() * (behind * route_length())
	var right := global_basis * _local_right(maxf(behind, 0.0))
	var lateral := right * (torso - center).dot(right)
	return camera_center + Vector3.UP * width_at(behind) * 0.5 + lateral * 0.4


func ride_camera_target(elapsed: float, torso: Vector3) -> Vector3:
	if cross_section == 0:
		return torso + pipe_forward(elapsed) * 24.0
	var progress := clampf(elapsed / duration(), 0.0, 1.0)
	var center := route_point(progress)
	var ahead := progress + 24.0 / maxf(1.0, route_length())
	var lead := route_point(ahead) - center
	if ahead > 1.0:
		lead += pipe_forward(duration()) * ((ahead - 1.0) * route_length())
	return (center + Vector3.UP * width_at(progress) * 0.375).lerp(torso, 0.55) + lead


func _refresh_geometry() -> void:
	_refresh_width_stations()
	if route_mode == Mode.ICE and route_length() >= 1.0:
		_build_ice()
	elif is_instance_valid(_ice_body):
		remove_child(_ice_body)
		_ice_body.queue_free()
		_ice_body = null
	if is_pipe():
		_build_shell()
		_place_obstacles()
	elif route_mode != Mode.ICE and route_length() > 0.0:
		_build_line()
	if is_instance_valid(_shell):
		_shell.visible = is_pipe() and route_length() >= 1.0
	if is_instance_valid(_line):
		_line.visible = not is_pipe() and route_mode != Mode.ICE and route_length() > 0.0 and (
			route_mode != Mode.CLIMB_ROPE or Engine.is_editor_hint() or _rope_deployed()
		)
	if is_instance_valid(_transfer_sign):
		_transfer_sign.visible = supports_transfers() and (not left_vine.is_empty() or not right_vine.is_empty())
	for child in get_children():
		if child is Obstacle:
			child.visible = is_pipe()
			child.process_mode = Node.PROCESS_MODE_INHERIT if is_pipe() else Node.PROCESS_MODE_DISABLED


func _build_ice() -> void:
	if not is_instance_valid(_ice_body):
		_ice_body = StaticBody3D.new()
		_ice_body.name = "IceSurface"
		add_child(_ice_body)
		_ice_body.add_to_group("ember_ice_surface")
		_ice_body.add_to_group("ember_free_ice")
		_ice_shape = CollisionShape3D.new()
		_ice_body.add_child(_ice_shape)
		_ice_visual = MeshInstance3D.new()
		_ice_body.add_child(_ice_visual)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.23
		_ice_visual.material_override = material
	var strips := clampi(ceili(route_length() / 3.0), 2, 256)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in strips:
		var t0 := float(index) / strips
		var t1 := float(index + 1) / strips
		var edge0 := _local_right(t0) * width_at(t0) * 0.5
		var edge1 := _local_right(t1) * width_at(t1) * 0.5
		var a := _local_point(t0) - edge0
		var b := _local_point(t0) + edge0
		var c := _local_point(t1) - edge1
		var d := _local_point(t1) + edge1
		var middle0 := (a + b) * 0.5
		var middle1 := (c + d) * 0.5
		for point in [a, c, middle0, middle0, c, middle1, middle0, middle1, b, b, middle1, d]:
			var middle: bool = point == middle0 or point == middle1
			surface.set_color(Color(0.39, 0.74, 0.83) if middle else Color(0.68, 0.88, 0.92))
			surface.add_vertex(point)
	surface.generate_normals()
	var ice_mesh := surface.commit()
	_ice_visual.mesh = ice_mesh
	_ice_shape.shape = ice_mesh.create_trimesh_shape()


func _build_line() -> void:
	if not is_instance_valid(_line):
		_line = MeshInstance3D.new()
		_line.name = "RouteLine"
		add_child(_line)
	var material: Material
	_rope_material = null
	if is_climb_rope():
		var map := _map_owner()
		if map != null and map.imported_tile_size > 0.0:
			_climb_unit = map.imported_tile_size
		var rope_material := StandardMaterial3D.new()
		rope_material.albedo_color = Color(0.35, 0.20, 0.09)
		rope_material.roughness = 0.86
		_line.material_override = rope_material
		_line.mesh = _climb_mesh
		_draw_climb(PackedVector3Array([_climb_anchor(), route_point(1.0) + Vector3.UP * CLIMB_RADIUS * _climb_unit]))
		return
	_line.material_override = null
	if is_vine():
		var vine_material := StandardMaterial3D.new()
		vine_material.albedo_color = Color(0.22, 0.37, 0.11)
		vine_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material = vine_material
	else:
		_rope_material = ShaderMaterial.new()
		_rope_material.shader = RopeShader
		material = _rope_material
	_line.mesh = _build_sweep(material, PI, 8, 24 if _rope_material != null else 1, _line_height())
	if supports_transfers() and (not left_vine.is_empty() or not right_vine.is_empty()):
		if not is_instance_valid(_transfer_sign):
			_transfer_sign = Label3D.new()
			_transfer_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_transfer_sign.pixel_size = 0.085
			_transfer_sign.modulate = Color("e3ffc1")
			add_child(_transfer_sign)
		var sign_height := 29.0 if is_instance_valid(landing) else 0.4
		_transfer_sign.position = _local_point(transfer_start) + Vector3.UP * sign_height
		_transfer_sign.text = "Прыжок  A ← / → D" if not left_vine.is_empty() and not right_vine.is_empty() else (
			"← A  Прыжок" if not left_vine.is_empty() else "Прыжок  D →"
		)


func _build_shell() -> void:
	if route_length() < 1.0:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.32, 0.52, 0.57)
	material.roughness = 0.63
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not is_instance_valid(_shell):
		_shell = MeshInstance3D.new()
		_shell.name = "PipeShell"
		add_child(_shell)
	_shell.mesh = _build_sweep(material, PI if cross_section == 1 else 1.85, 24, segment_count, 0.0)


func _build_sweep(material: Material, half_arc: float, sides: int, divisions: int, center_height: float) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	if _route_path() != null:
		divisions = clampi(ceili(route_length() / 3.0), divisions, 256)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for segment in divisions:
		var t0 := float(segment) / divisions
		var t1 := float(segment + 1) / divisions
		var radius0 := width_at(t0) * 0.5
		var radius1 := width_at(t1) * 0.5
		var start := _local_point(t0) + Vector3.UP * (radius0 if is_pipe() else center_height)
		var end := _local_point(t1) + Vector3.UP * (radius1 if is_pipe() else center_height)
		var right0 := _local_right(t0)
		var right1 := _local_right(t1)
		var forward := _local_forward((t0 + t1) * 0.5)
		var up0 := Vector3.UP
		var up1 := Vector3.UP
		for side in sides:
			var a := lerpf(-half_arc, half_arc, float(side) / sides)
			var b := lerpf(-half_arc, half_arc, float(side + 1) / sides)
			var p0 := start + radius0 * (-up0 * cos(a) + right0 * sin(a))
			var p1 := end + radius1 * (-up1 * cos(a) + right1 * sin(a))
			var p2 := start + radius0 * (-up0 * cos(b) + right0 * sin(b))
			var p3 := end + radius1 * (-up1 * cos(b) + right1 * sin(b))
			var angle := (a + b) * 0.5
			var normal := ((up0 + up1).normalized() * sin(angle) + (right0 + right1).normalized() * cos(angle)).cross(forward).normalized()
			var corners := [p0, p1, p2, p2, p1, p3]
			for index in corners.size():
				mesh.surface_set_uv(Vector2(t1 if index in [1, 4, 5] else t0, 0.0))
				mesh.surface_set_normal(normal if is_pipe() else -normal)
				mesh.surface_add_vertex(corners[index])
	mesh.surface_end()
	return mesh
