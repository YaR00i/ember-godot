extends RefCounted
## Places one room's encounter roster on the same cells that build the dungeon floor.

const PATROL_DIRECTIONS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const PATROL_STEPS := 2
const NEIGHBOUR_CLEARANCE := 0.15


static func place(
	room: Dictionary, floor_cells: Dictionary, host: Node3D, pool: Rect2,
	radii: PackedFloat32Array, seed_value: int
) -> Array[PackedVector3Array]:
	var active_area: Rect2i = room.bounds.grow(-2)
	var center: Vector2i = room.center
	var cover: Array[Rect2] = []
	_collect_cover(host, Transform3D.IDENTITY, cover)
	if pool.has_area():
		cover.append(pool)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[PackedVector3Array] = []
	var reserved: Array[Dictionary] = []
	for index in radii.size():
		var radius := radii[index]
		var lane := (index % 2 * 2 - 1) * (1 + index / 2) if radii.size() > 1 else 0
		var preferred := center + Vector2i(rng.randi_range(-1, 0), lane)
		var start := _nearest_spawn(active_area, floor_cells, cover, reserved, preferred, radius)
		if not active_area.has_point(start):
			return []
		var order := rng.randi_range(0, PATROL_DIRECTIONS.size() - 1)
		var path := _patrol(active_area, floor_cells, cover, reserved, start, radius, order)
		var route := PackedVector3Array([_point(start)])
		reserved.append({"point": _point_2d(start), "radius": radius})
		for cell: Vector2i in path:
			route.append(_point(cell))
			reserved.append({"point": _point_2d(cell), "radius": radius})
		result.append(route)
	return result


static func reward_cell(room: Dictionary, floor_cells: Dictionary, props: Node3D,
		regions: Node3D, reserved: Array[Dictionary], preferred := Vector2i(-2000000, -2000000)) -> Vector2i:
	var area: Rect2i = room.bounds.grow(-2)
	var cover: Array[Rect2] = []
	_collect_cover(props, Transform3D.IDENTITY, cover)
	_collect_cover(regions, Transform3D.IDENTITY, cover)
	var pool: Rect2 = room.get("pool", Rect2())
	if pool.has_area():
		cover.append(pool)
	var desired := preferred if (room.bounds as Rect2i).has_point(preferred) else area.get_center()
	var best := area.position - Vector2i.ONE
	var distance := INF
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var score := float((cell - desired).length_squared())
			if score >= distance or not _is_clear(cell, 0.53, floor_cells, cover, reserved):
				continue
			var neighbours := 0
			for step in PATROL_DIRECTIONS:
				if _is_clear(cell + step, 0.38, floor_cells, cover, reserved):
					neighbours += 1
			if neighbours >= 2:
				best = cell
				distance = score
	return best


static func _nearest_spawn(
	area: Rect2i, floor_cells: Dictionary, cover: Array[Rect2],
	reserved: Array[Dictionary], preferred: Vector2i, radius: float
) -> Vector2i:
	var best := area.position - Vector2i.ONE
	var distance := INF
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var d := float((cell - preferred).length_squared())
			if d < distance and _is_clear(cell, radius, floor_cells, cover, reserved):
				best = cell
				distance = d
	return best


static func _patrol(
	area: Rect2i, floor_cells: Dictionary, cover: Array[Rect2], reserved: Array[Dictionary],
	start: Vector2i, radius: float, first_direction: int
) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for index in PATROL_DIRECTIONS.size():
		var step: Vector2i = PATROL_DIRECTIONS[(first_direction + index) % PATROL_DIRECTIONS.size()]
		var path: Array[Vector2i] = []
		for length in range(1, PATROL_STEPS + 1):
			var next := start + step * length
			var from := _point_2d(next - step)
			if not area.has_point(next) or not _segment_is_clear(from, _point_2d(next), radius, floor_cells, cover, reserved):
				break
			path.append(next)
		if path.size() > best.size():
			best = path
		if best.size() == PATROL_STEPS:
			break
	return best


static func _is_clear(
	cell: Vector2i, radius: float, floor_cells: Dictionary, cover: Array[Rect2], reserved: Array[Dictionary]
) -> bool:
	var point := _point_2d(cell)
	return _segment_is_clear(point, point, radius, floor_cells, cover, reserved)


static func _segment_is_clear(
	start: Vector2, finish: Vector2, radius: float, floor_cells: Dictionary,
	cover: Array[Rect2], reserved: Array[Dictionary]
) -> bool:
	# Patrols follow the axes of the floor grid. This sweeps a conservative
	# footprint around the entire segment, including between tile centers.
	var swept := Rect2(start.min(finish), (finish - start).abs()).grow(radius)
	var floor_min := Vector2i(swept.position.floor())
	var floor_max := Vector2i(swept.end.floor())
	for y in range(floor_min.y, floor_max.y + 1):
		for x in range(floor_min.x, floor_max.x + 1):
			if not floor_cells.has(Vector2i(x, y)):
				return false
	for obstacle in cover:
		if obstacle.grow(NEIGHBOUR_CLEARANCE).intersects(swept, true):
			return false
	for member in reserved:
		var other: Vector2 = member.point
		var closest := start if start == finish else Geometry2D.get_closest_point_to_segment(other, start, finish)
		if closest.distance_to(other) < radius + float(member.radius) + NEIGHBOUR_CLEARANCE:
			return false
	return true


static func _collect_cover(node: Node, parent_transform: Transform3D, cover: Array[Rect2]) -> void:
	var world := parent_transform
	if node is Node3D:
		world *= node.transform
	var collider := node as CollisionShape3D
	if collider != null and node.get_parent() is StaticBody3D and not collider.disabled:
		var body := node.get_parent() as StaticBody3D
		if (body.collision_layer & 1) != 0 and collider.shape != null:
			var box := collider.shape as BoxShape3D
			var local_bounds := AABB(-box.size * 0.5, box.size) if box != null else collider.shape.get_debug_mesh().get_aabb()
			var bounds := world * local_bounds
			if bounds.end.y > 0.05:
				cover.append(Rect2(Vector2(bounds.position.x, bounds.position.z),
					Vector2(bounds.size.x, bounds.size.z)))
	for child in node.get_children():
		_collect_cover(child, world, cover)


static func _point_2d(cell: Vector2i) -> Vector2:
	return Vector2(cell) + Vector2(0.5, 0.5)


static func _point(cell: Vector2i) -> Vector3:
	var flat := _point_2d(cell)
	return Vector3(flat.x, 0.0, flat.y)
