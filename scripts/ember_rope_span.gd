extends RefCounted
## Inextensible rope span with Verlet integration and position constraints.
## The first point is anchored. The other end can be fixed or hang freely.
## A load can change the mass and acceleration of a point along the span.

const ITERATIONS := 22
const SELF_CONTACT_PASSES := 4
var points := PackedVector3Array()
var _previous := PackedVector3Array()
var _floors := PackedFloat32Array()
var _collision_normals := PackedVector3Array()
var _collision_offsets := PackedFloat32Array()
var _length := 0.0
var _step := 0.0
var _inverse_mass := PackedFloat32Array()
var _free_end := false

func update(space: PhysicsDirectSpaceState3D, route: PackedVector3Array, length: float, radius: float, unit: float, dt: float, free_end := false, load_at := -1.0, load_acceleration := Vector3.ZERO, constraint_passes := ITERATIONS) -> PackedVector3Array:
	var first := route[0]
	var last := route[-1]
	var edges := clampi(ceili(length / maxf(unit * 0.16, radius * 2.4)), 8, 64)
	if points.size() != edges + 1 or not is_equal_approx(length, _length) or _free_end != free_end:
		_seed(route, length, edges, unit)
	elif points[0].distance_to(first) > unit * 1.4 or (not free_end and points[-1].distance_to(last) > unit * 1.4):
		_seed(route, length, edges, unit)
	_free_end = free_end
	var moving_end := edges + int(free_end)
	_inverse_mass.resize(edges + 1)
	_inverse_mass.fill(1.0)
	_inverse_mass[0] = 0.0
	if not free_end:
		_inverse_mass[edges] = 0.0
	var load_index := clampi(roundi(load_at * edges), 1, moving_end - 1) if load_at >= 0.0 else -1
	if load_index >= 0:
		_inverse_mass[load_index] = 0.24
	var minimum_distance := radius * 2.05
	var chord := _step * 1.38
	var sweep := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	for i in range(1, moving_end):
		var current := points[i]
		var velocity := (current - _previous[i]).limit_length(unit * 0.18)
		var acceleration := Vector3.DOWN * unit * 9.8
		if i == load_index: acceleration += load_acceleration
		points[i] += velocity * 0.96 + acceleration * dt * dt
		_previous[i] = current
		_collision_normals[i] = Vector3.ZERO
		sweep.from = current
		sweep.to = points[i]
		if sweep.from.distance_squared_to(sweep.to) > 0.000001:
			var hit := space.intersect_ray(sweep)
			if not hit.is_empty():
				points[i] = hit.position + hit.normal * radius
				_collision_normals[i] = hit.normal
				_collision_offsets[i] = points[i].dot(hit.normal)
		sweep.from = points[i] + Vector3.UP * unit * 0.22
		sweep.to = points[i] - Vector3.UP * unit * 0.55
		var floor_hit := space.intersect_ray(sweep)
		_floors[i] = floor_hit.position.y + radius if not floor_hit.is_empty() else -INF

	for iteration in constraint_passes:
		points[0] = first
		if not free_end: points[edges] = last
		var reversed := iteration % 2 == 1
		for j in edges:
			var i := edges - j - 1 if reversed else j
			_distance(i, i + 1, _step, 1.0, false)
		for i in range(edges - 1):
			_distance(i, i + 2, chord, 0.60, true)
		if iteration % SELF_CONTACT_PASSES == 0:
			_separate_segments(minimum_distance)
		for i in range(1, moving_end):
			var normal := _collision_normals[i]
			var penetration := _collision_offsets[i] - points[i].dot(normal)
			if penetration > 0.0: points[i] += normal * penetration
			if points[i].y < _floors[i]:
				points[i].y = _floors[i]
				_previous[i].x = lerpf(_previous[i].x, points[i].x, 0.5)
				_previous[i].z = lerpf(_previous[i].z, points[i].z, 0.5)
		if (free_end or route.size() > 2) and (iteration % 6 == 5 or iteration == constraint_passes - 1):
			_resolve_link_contacts(space, sweep, radius)
	return points

func _resolve_link_contacts(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, radius: float) -> void:
	var end := points.size() - 1
	for i in end:
		ray.from = points[i]
		ray.to = points[i + 1]
		if ray.from.distance_squared_to(ray.to) < 0.000001: continue
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): continue
		var normal: Vector3 = hit.normal
		var plane := normal.dot(hit.position) + radius
		# A short link can cross a corner even if both of its points are
		# outside. Keep the link on the entry side of that surface.
		for point_index in range(maxi(1, i), mini(end + int(_free_end), i + 2)):
			var depth := plane - points[point_index].dot(normal)
			if depth > 0.0: points[point_index] += normal * depth

func _separate_segments(diameter: float) -> void:
	var broadphase := diameter + _step * 2.2
	var broadphase_squared := broadphase * broadphase
	for a in range(points.size() - 3):
		var first := points[a]
		var end := points[a + 1]
		for b in range(a + 3, points.size() - 1):
			var other := points[b]
			if first.distance_squared_to(other) > broadphase_squared: continue
			var closest := Geometry3D.get_closest_points_between_segments(first, end, other, points[b + 1])
			var difference := closest[0] - closest[1]
			var distance := difference.length()
			if distance >= diameter: continue
			var direction := difference / distance if distance > 0.00001 else Vector3.UP
			var correction := direction * (diameter - distance) * 0.48
			if a > 0: points[a] += correction
			points[a + 1] += correction
			points[b] -= correction
			if _inverse_mass[b + 1] > 0.0: points[b + 1] -= correction

func sample(progress: float) -> Vector3:
	if points.is_empty(): return Vector3.ZERO
	var along := clampf(progress, 0.0, 1.0) * (points.size() - 1)
	var index := floori(along)
	return points[index].lerp(points[mini(index + 1, points.size() - 1)], along - index)

func reset() -> void:
	points.clear()

func _distance(a: int, b: int, length: float, weight: float, minimum_only: bool) -> void:
	var delta := points[b] - points[a]
	var distance := delta.length()
	if distance < 0.00001 or (minimum_only and distance >= length): return
	var correction := delta * ((distance - length) * weight / distance)
	var total := _inverse_mass[a] + _inverse_mass[b]
	if total <= 0.0: return
	points[a] += correction * (_inverse_mass[a] / total)
	points[b] -= correction * (_inverse_mass[b] / total)

func _seed(route: PackedVector3Array, length: float, edges: int, unit: float) -> void:
	_length = length
	_step = length / float(edges)
	points.resize(edges + 1)
	_floors.resize(edges + 1)
	_collision_normals.resize(edges + 1)
	_collision_offsets.resize(edges + 1)
	var shape := route
	if route.size() == 2:
		var first := route[0]
		var last := route[1]
		var planar := Vector3(last.x - first.x, 0.0, last.z - first.z).normalized()
		if planar.is_zero_approx(): planar = Vector3.FORWARD
		var across := Vector3.UP.cross(planar)
		# An open S shape gives gravity and friction something to settle.
		shape = PackedVector3Array()
		var amplitude := maxf(unit * 0.04, (length - first.distance_to(last)) * 0.28)
		for i in 65:
			var t := float(i) / 64.0
			var wave := sin(TAU * t) * amplitude
			var drop := sin(PI * t) * minf(unit * 0.60, amplitude)
			shape.append(first.lerp(last, t) + across * wave + Vector3.DOWN * drop)
	# Sample by distance so the chain starts with comparable link lengths.
	var distances := PackedFloat32Array([0.0])
	for i in range(1, shape.size()):
		distances.append(distances[-1] + shape[i - 1].distance_to(shape[i]))
	var segment := 1
	for i in edges + 1:
		var along := distances[-1] * float(i) / edges
		while segment < shape.size() - 1 and distances[segment] < along:
			segment += 1
		var fraction := (along - distances[segment - 1]) / maxf(0.00001, distances[segment] - distances[segment - 1])
		points[i] = shape[segment - 1].lerp(shape[segment], clampf(fraction, 0.0, 1.0))
	_previous = points.duplicate()
