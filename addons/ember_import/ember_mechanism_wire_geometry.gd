@tool
extends RefCounted
## Authoring geometry for a wire. Both draft and saved routes use these spans.

const METADATA := &"mechanism_wire_routes"
const MAX_POINTS := 24
const RADIUS := 0.022
const CLEARANCE := 0.042
const SIDES := 6


static func key(link: Dictionary) -> String:
	return "%s:%s:%d" % [link.from, link.to, link.port]


static func valid_route(route: Array) -> bool:
	if route.size() > MAX_POINTS:
		return false
	for point in route:
		if not point is Dictionary or not point.get("host") is NodePath:
			return false
		if point.host.is_empty() or point.host.is_absolute():
			return false
		if not point.get("position") is Vector3 or not point.position.is_finite():
			return false
		if not point.get("normal") is Vector3 or not point.normal.is_finite() or not is_equal_approx(point.normal.length_squared(), 1.0):
			return false
	return true


static func sample(anchors: Array, terrain_height: Callable) -> PackedVector3Array:
	var path := PackedVector3Array()
	for index in range(1, anchors.size()):
		var start: Dictionary = anchors[index - 1]
		var finish: Dictionary = anchors[index]
		var first: Vector3 = start.position
		var last: Vector3 = finish.position
		var distance := first.distance_to(last)
		if distance < 0.001:
			continue
		var on_terrain: bool = start.get("terrain", false) and finish.get("terrain", false) and terrain_height.is_valid()
		var in_plane := _same_plane(start, finish)
		var steps := clampi(ceili(distance / (0.28 if on_terrain else 0.14)), 10, 160 if on_terrain else 64)
		var on_ground := PackedVector3Array()
		if on_terrain:
			for step in range(1, steps):
				var point := first.lerp(last, float(step) / steps)
				var height: float = terrain_height.call(point)
				if not is_finite(height):
					on_ground.clear()
					break
				point.y = height + CLEARANCE
				on_ground.append(point)
		if path.is_empty():
			path.append(first)
		if not on_ground.is_empty():
			path.append_array(on_ground)
		elif not in_plane:
			var horizontal := Vector2(last.x - first.x, last.z - first.z).length()
			var sag := minf(horizontal * 0.13, 0.55)
			var first_normal: Vector3 = start.get("normal", Vector3.ZERO)
			var last_normal: Vector3 = finish.get("normal", Vector3.ZERO)
			var pull := minf(distance * 0.36, 0.70)
			for step in range(1, steps):
				var t := float(step) / steps
				var u := 1.0 - t
				# Smoothly leave nearby surfaces and soften unsupported spans.
				var point := first.lerp(last, t) + 3.0 * pull * (first_normal * t * u * u + last_normal * u * t * t)
				point.y -= sag * 16.0 * t * t * u * u
				if start.get("terrain", false) or finish.get("terrain", false):
					point.y = maxf(point.y, minf(first.y, last.y))
				path.append(point)
		path.append(last)
	return path


static func _same_plane(first: Dictionary, last: Dictionary) -> bool:
	if first.get("host") == null or first.get("host") != last.get("host") or first.get("terrain", false):
		return false
	var normal: Vector3 = first.normal
	var along: Vector3 = last.position - first.position
	return normal.dot(last.normal) > 0.995 and absf(along.dot(normal)) < 0.024


static func mesh(path: PackedVector3Array) -> ArrayMesh:
	if path.size() < 2:
		return null
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var sideways := Vector3.ZERO
	for index in path.size():
		var before := path[maxi(0, index - 1)].direction_to(path[index])
		var after := path[index].direction_to(path[mini(path.size() - 1, index + 1)])
		var tangent := (before + after).normalized()
		if tangent.is_zero_approx():
			tangent = after if not after.is_zero_approx() else before
		sideways = (sideways - tangent * tangent.dot(sideways)).normalized()
		if sideways.is_zero_approx():
			sideways = tangent.cross(Vector3.UP if absf(tangent.y) < 0.9 else Vector3.RIGHT).normalized()
		var upright := tangent.cross(sideways)
		for side in SIDES:
			var angle := TAU * side / SIDES
			vertices.append(path[index] + (sideways * cos(angle) + upright * sin(angle)) * RADIUS)
			if index == 0:
				continue
			var previous := (index - 1) * SIDES + side
			var next_previous := (index - 1) * SIDES + ((side + 1) % SIDES)
			indices.append_array(PackedInt32Array([previous, previous + SIDES, next_previous,
				next_previous, previous + SIDES, next_previous + SIDES]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
