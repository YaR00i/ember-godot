extends RefCounted
## Build one continuous tube per physical piece using a transported frame.
const SIDES := 8
const SUBDIVISIONS := 3

static func draw(mesh: ImmediateMesh, path: PackedVector3Array, radius: float) -> void:
	if path.size() < 2: return
	var curve := PackedVector3Array()
	var last_index := path.size() - 1
	for i in last_index:
		var a := path[i]
		var b := path[i + 1]
		if a.distance_squared_to(b) < 0.000001: continue
		var before := path[maxi(i - 1, 0)]
		var after := path[mini(i + 2, last_index)]
		for k in SUBDIVISIONS:
			var t := float(k) / SUBDIVISIONS
			var linear := a.lerp(b, t)
			# Keep the interpolated centreline near its simulated contacts.
			var smooth := a.cubic_interpolate(b, before, after, t)
			curve.append(linear + (smooth - linear).limit_length(radius * 0.35))
	curve.append(path[-1])
	if curve.size() < 2: return
	var ring := PackedVector3Array()
	var next_ring := PackedVector3Array()
	var axis := Vector3.UP
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in curve.size():
		var tangent := (curve[mini(i + 1, curve.size() - 1)] - curve[maxi(0, i - 1)]).normalized()
		if tangent.is_zero_approx(): tangent = Vector3.FORWARD
		axis = axis.slide(tangent).normalized()
		if axis.length_squared() < 0.1:
			var fallback := Vector3.RIGHT if absf(tangent.x) < 0.8 else Vector3.FORWARD
			axis = fallback.slide(tangent).normalized()
		var across := tangent.cross(axis)
		next_ring.resize(SIDES)
		for side in SIDES:
			var angle := TAU * float(side) / SIDES
			next_ring[side] = cos(angle) * axis + sin(angle) * across
		if not ring.is_empty():
			for side in SIDES:
				var next_side := (side + 1) % SIDES
				_vertex(mesh, curve[i - 1], ring[side], radius)
				_vertex(mesh, curve[i], next_ring[side], radius)
				_vertex(mesh, curve[i - 1], ring[next_side], radius)
				_vertex(mesh, curve[i - 1], ring[next_side], radius)
				_vertex(mesh, curve[i], next_ring[side], radius)
				_vertex(mesh, curve[i], next_ring[next_side], radius)
		ring = next_ring.duplicate()
	mesh.surface_end()

static func _vertex(mesh: ImmediateMesh, centre: Vector3, normal: Vector3, radius: float) -> void:
	mesh.surface_set_normal(normal)
	mesh.surface_add_vertex(centre + normal * radius)
