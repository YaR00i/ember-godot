extends RefCounted
## Taut path between moving endpoints. Retains contacts until a shortcut is clear.
const MAX_CONTACTS := 16
const MAX_NEW_OBSTACLES := 4
const MIN_CLEARANCE := 0.045

var contacts := PackedVector3Array()
var contact_bodies: Array[int] = []
var blocked := false
var _outlines := {}

func update(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3, radius: float, excluded: Array[RID]) -> void:
	var query := PhysicsRayQueryParameters3D.create(start, finish, 1, excluded)
	blocked = false
	# Release from either moving end. A shortcut can clear an entire obstacle.
	while not contacts.is_empty():
		var next := contacts[1] if contacts.size() > 1 else finish
		if not _ray(space, query, start, next).is_empty(): break
		contacts.remove_at(0)
		contact_bodies.remove_at(0)
	while not contacts.is_empty():
		var previous := contacts[contacts.size() - 2] if contacts.size() > 1 else start
		if not _ray(space, query, previous, finish).is_empty(): break
		contacts.remove_at(contacts.size() - 1)
		contact_bodies.remove_at(contact_bodies.size() - 1)

	var inserted := 0
	var index := 0
	while index <= contacts.size():
		var from := start if index == 0 else contacts[index - 1]
		var to := finish if index == contacts.size() else contacts[index]
		var hit := _ray(space, query, from, to)
		if hit.is_empty():
			index += 1
			continue
		if inserted >= MAX_NEW_OBSTACLES:
			blocked = true
			return
		var around := _detour(from, to, hit, radius)
		if around.is_empty() or contacts.size() + around.size() > MAX_CONTACTS:
			blocked = true
			return
		for offset in around.size():
			contacts.insert(index + offset, around[offset])
			contact_bodies.insert(index + offset, hit.collider.get_instance_id())
		inserted += 1

func clear() -> void:
	contacts.clear()
	contact_bodies.clear()
	_outlines.clear()
	blocked = false

func _ray(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D, from: Vector3, to: Vector3) -> Dictionary:
	if from.distance_squared_to(to) < 0.000001: return {}
	query.from = from
	query.to = to
	return space.intersect_ray(query)

func _detour(from: Vector3, to: Vector3, hit: Dictionary, radius: float) -> PackedVector3Array:
	var body := hit.collider as CollisionObject3D
	if body == null: return []
	var outline := _outline(body, int(hit.shape), radius)
	if outline.size() < 3: return []

	var start := Vector2(from.x, from.z)
	var finish := Vector2(to.x, to.z)
	var axis := finish - start
	if axis.length_squared() < 0.00001: return []
	var vertices := PackedVector3Array()
	var entry: Array[int] = []
	var exit: Array[int] = []
	for point in outline:
		var t := clampf((point - start).dot(axis) / axis.length_squared(), 0.0, 1.0)
		vertices.append(Vector3(point.x, lerpf(from.y, to.y, t), point.y))
	for i in outline.size():
		if _outside(start, outline, i): entry.append(i)
		if _outside(finish, outline, i): exit.append(i)
	var best := PackedVector3Array()
	var best_length := INF
	for a in entry:
		for b in exit:
			for direction in [-1, 1]:
				var path := PackedVector3Array([vertices[a]])
				var length := from.distance_to(vertices[a])
				var current := a
				while current != b:
					var next := posmod(current + direction, outline.size())
					length += vertices[current].distance_to(vertices[next])
					path.append(vertices[next])
					current = next
				length += vertices[b].distance_to(to)
				if length < best_length:
					best = path
					best_length = length
	# A 2D hull gives the local route. The outer loop checks every resulting
	# span in 3D and adds contacts for other colliders along that route.
	return best

func _outside(point: Vector2, outline: PackedVector2Array, index: int) -> bool:
	var vertex := outline[index]
	var prev := outline[posmod(index - 1, outline.size())]
	var next := outline[(index + 1) % outline.size()]
	return (vertex - prev).cross(point - prev) <= 0.0001 or (next - vertex).cross(point - vertex) <= 0.0001

func _outline(body: CollisionObject3D, index: int, radius: float) -> PackedVector2Array:
	var owner_id := body.shape_find_owner(index)
	var shape_index := index
	for other_owner in body.get_shape_owners():
		if other_owner == owner_id: break
		shape_index -= body.shape_owner_get_shape_count(other_owner)
	if shape_index < 0 or shape_index >= body.shape_owner_get_shape_count(owner_id): return []
	var shape := body.shape_owner_get_shape(owner_id, shape_index)
	if shape is HeightMapShape3D or shape is WorldBoundaryShape3D: return []
	var pose := body.global_transform * body.shape_owner_get_transform(owner_id)
	var key := "%d:%d" % [body.get_instance_id(), index]
	var cached: Dictionary = _outlines.get(key, {})
	if cached.get("pose") == pose and cached.get("shape") == shape and cached.get("radius") == radius:
		return cached.outline
	var points := PackedVector2Array()
	var vertices: PackedVector3Array
	if shape is ConvexPolygonShape3D:
		vertices = shape.points
	elif shape is ConcavePolygonShape3D:
		vertices = shape.get_faces()
	else:
		var debug := shape.get_debug_mesh()
		if debug == null or debug.get_surface_count() == 0: return []
		vertices = debug.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if vertices.size() > 32768: return []
	for local in vertices:
		var point := pose * local
		points.append(Vector2(point.x, point.z))
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4: return []
	hull.resize(hull.size() - 1)
	var winding := 0.0
	for i in hull.size():
		winding += hull[i].cross(hull[(i + 1) % hull.size()])
	if winding < 0.0: hull.reverse()
	var inflated := PackedVector2Array()
	var clearance := maxf(radius * 1.6, MIN_CLEARANCE)
	for i in hull.size():
		var vertex := hull[i]
		var before := (vertex - hull[posmod(i - 1, hull.size())]).normalized()
		var after := (hull[(i + 1) % hull.size()] - vertex).normalized()
		var normal := Vector2(before.y + after.y, -before.x - after.x).normalized()
		inflated.append(vertex + normal * (clearance / maxf(normal.dot(Vector2(before.y, -before.x)), 0.35)))
	if _outlines.size() >= 24: _outlines.clear()
	_outlines[key] = {"pose": pose, "shape": shape, "radius": radius, "outline": inflated}
	return inflated
