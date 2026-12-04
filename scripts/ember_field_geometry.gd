extends RefCounted
## A bounded snapshot of exploration collision for a single in-place encounter.

const TILE_SIZE := 16.0
const FLOOR_TOLERANCE := 2.0
const HEIGHT_BAND := 24.0
const LEVEL_HEIGHT := 0.52 * TILE_SIZE / 1.2
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")


static func find_placement(
	space: PhysicsDirectSpaceState3D, origin: Vector3, field: EmberBattlefieldResource,
	footprint: CapsuleShape3D, excluded: Array[RID], enemy_cells: Array[Vector2i],
	party_count: int, fixed: bool, cell_size: float = TILE_SIZE, ground_band_cells := 0.125,
) -> Dictionary:
	var candidates := [Vector3.ZERO]
	if not fixed:
		candidates.append_array([Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK])
	var size := Vector2i(field.width, field.height)
	for offset: Vector3 in candidates:
		var corner := origin + offset * cell_size
		var geometry := sample(space, corner, size, footprint, excluded, cell_size, ground_band_cells * TILE_SIZE)
		var slots := Array(field.party_deployment_cells).filter(
			func(cell): return not geometry.blocked.has(cell)
		)
		if slots.size() < party_count:
			continue
		if enemy_cells.any(func(cell): return geometry.blocked.has(cell)):
			continue
		return {"corner": corner, "geometry": geometry, "partySlots": slots}
	return {}


static func find_actor_placement(
	space: PhysicsDirectSpaceState3D, origin: Vector3, field: EmberBattlefieldResource,
	footprint: CapsuleShape3D, positions: Dictionary, cell_size: float, reinforcement_cells := {},
	anchor_authored_field := false,
) -> Dictionary:
	if positions.is_empty():
		return {}
	var first: Vector3 = positions.values()[0]
	var bounds := AABB(first, Vector3.ZERO)
	for point: Vector3 in positions.values():
		bounds = bounds.expand(point)
	var field_size := Vector2i(field.width, field.height)
	var size := Vector2i(
		_entry_extent(field.width, bounds.size.x / cell_size),
		_entry_extent(field.height, bounds.size.z / cell_size))
	var map_offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
		Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]
	var authored_offset := Vector2i.ZERO
	var corner := bounds.get_center() - Vector3(size.x, 0, size.y) * cell_size * 0.5
	var resize_offset: Variant = null
	if anchor_authored_field:
		var first_cell := Vector2i((Vector2(bounds.position.x - origin.x, bounds.position.z - origin.z) / cell_size).floor())
		var last_cell := Vector2i((Vector2(bounds.end.x - origin.x, bounds.end.z - origin.z) / cell_size).floor())
		# Keep the entire authored pattern (including tactical cells) in its
		# world coordinates. Extend only the edges reached by live actors.
		var min_cell := first_cell.min(Vector2i.ZERO)
		var end_cell := field_size.max(last_cell + Vector2i.ONE * 2)
		size = end_cell - min_cell
		corner.x = origin.x + min_cell.x * cell_size
		corner.z = origin.z + min_cell.y * cell_size
		resize_offset = -min_cell
		map_offsets = [Vector2i.ZERO]
	else:
		corner.x = origin.x + snappedf(corner.x - origin.x, cell_size)
		corner.z = origin.z + snappedf(corner.z - origin.z, cell_size)
	var active_field := field
	if size != field_size:
		var resized := field.resize_preview(size.x, size.y, EmberBattlefieldResource.ResizeAnchor.CENTER, resize_offset)
		if not resized.get("ok", false):
			return {}
		authored_offset = resized.offset
		active_field = field.duplicate()
		for property in resized.snapshot:
			active_field.set(property, resized.snapshot[property])

	for offset in map_offsets:
		var candidate := corner + Vector3(offset.x, 0, offset.y) * cell_size
		var geometry := sample(space, candidate, size, footprint, [], cell_size, HEIGHT_BAND)
		var cells := _nearby_actor_cells(space, candidate, active_field, footprint, geometry, positions, cell_size)
		if not cells.is_empty() and _place_reinforcements(cells, reinforcement_cells, authored_offset, active_field, geometry):
			return {"corner": candidate, "geometry": geometry, "actorCells": cells, "battlefield": active_field,
				"authoredOffset": authored_offset}
	return {}


static func _place_reinforcements(
	cells: Dictionary, reinforcements: Dictionary, offset: Vector2i, field: EmberBattlefieldResource, geometry: Dictionary,
) -> bool:
	if reinforcements.is_empty():
		return true
	var reachable := {}
	var frontier := cells.values()
	for cell: Vector2i in frontier:
		reachable[cell] = true
	var index := 0
	while index < frontier.size():
		var cell: Vector2i = frontier[index]
		index += 1
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor := cell + direction
			if (
				not reachable.has(neighbor) and not field.cell_definition(neighbor).get("blocked", true)
				and geometry.walkEdges.has(Terrain.world_edge_key(cell, neighbor))
			):
				reachable[neighbor] = true
				frontier.append(neighbor)
	var occupied := cells.values()
	for id: String in reinforcements:
		var preferred: Vector2i = reinforcements[id] + offset
		var best := Vector2i(-1, -1)
		var best_distance := INF
		for cell: Vector2i in reachable:
			var distance := cell.distance_squared_to(preferred)
			if cell not in occupied and distance < best_distance:
				best = cell
				best_distance = distance
		if best.x < 0:
			return false
		cells[id] = best
		occupied.append(best)
	return true


static func _entry_extent(authored: int, span: float) -> int:
	if span <= authored - 1:
		return authored
	# Leave one spare cell at each end of a stretched field.
	return clampi(ceili(span) + 2, authored, maxi(authored, 16))


static func _nearby_actor_cells(
	space: PhysicsDirectSpaceState3D, corner: Vector3, field: EmberBattlefieldResource,
	footprint: CapsuleShape3D, geometry: Dictionary, positions: Dictionary, cell_size: float,
) -> Dictionary:
	var placements := {}
	var occupied := {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = footprint
	query.collision_mask = 1
	var clearance := Vector3.UP * (footprint.height * 0.5 + 0.04 * cell_size)
	for id: String in positions:
		var start: Vector3 = positions[id]
		var best := Vector2i(-1, -1)
		var best_distance := pow(1.5 * cell_size, 2)
		query.transform = Transform3D(Basis.IDENTITY, start + clearance)
		for cell: Vector2i in geometry.offsets:
			if occupied.has(cell) or field.cell_definition(cell).get("blocked", false):
				continue
			var destination := corner + Vector3(cell.x + 0.5, 0, cell.y + 0.5) * cell_size
			var delta := destination - start
			var distance := delta.x * delta.x + delta.z * delta.z
			if distance >= best_distance:
				continue
			destination.y = float(geometry.ground) + float(geometry.offsets[cell])
			query.motion = destination - start
			var sweep := space.cast_motion(query)
			if sweep.size() < 2 or sweep[0] < 0.999:
				continue
			best = cell
			best_distance = distance
		if best.x < 0:
			return {}
		placements[id] = best
		occupied[best] = true
	return placements


static func sample(
	space: PhysicsDirectSpaceState3D, corner: Vector3, size: Vector2i,
	footprint: CapsuleShape3D, excluded: Array[RID], cell_size: float = TILE_SIZE,
	floor_tolerance: float = FLOOR_TOLERANCE,
) -> Dictionary:
	var world_scale := cell_size / TILE_SIZE
	var open_centers := {}
	var blocked := {}
	var edges := {}
	var walk_edges := {}
	var floors := {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = footprint
	query.collision_mask = 1
	query.exclude = excluded
	var footprint_sample := footprint.radius * 0.7
	var samples := [Vector3.ZERO, Vector3.LEFT * footprint_sample, Vector3.RIGHT * footprint_sample,
		Vector3.FORWARD * footprint_sample, Vector3.BACK * footprint_sample]
	for z in size.y:
		for x in size.x:
			var cell := Vector2i(x, z)
			var center := corner + Vector3(x + 0.5, 0, z + 0.5) * cell_size
			var floor_y := center.y
			var supported := true
			for offset: Vector3 in samples:
				var point := center + offset
				var hit := _support(space, point, corner.y, excluded, world_scale, floor_tolerance)
				if hit.is_empty():
					supported = false
					break
				if offset == Vector3.ZERO:
					floor_y = hit.position.y
				elif absf(float(hit.position.y) - floor_y) > 2.5 * world_scale:
					supported = false
					break
			center.y = floor_y + footprint.height * 0.5 + 0.45 * world_scale
			query.transform = Transform3D(Basis.IDENTITY, center)
			if supported and space.intersect_shape(query, 1).is_empty():
				open_centers[cell] = center
				floors[cell] = floor_y
			else:
				blocked[cell] = true
	for cell: Vector2i in open_centers:
		var center: Vector3 = open_centers[cell]
		for offset in [Vector2i.RIGHT, Vector2i.DOWN]:
			var neighbor: Vector2i = cell + offset
			if not open_centers.has(neighbor):
				continue
			query.transform = Transform3D(Basis.IDENTITY, center)
			var next: Vector3 = open_centers[neighbor]
			var middle := (center + next) * 0.5
			var hit := _support(space, middle, corner.y, excluded, world_scale, floor_tolerance)
			if hit.is_empty() or float(hit.position.y) < minf(floors[cell], floors[neighbor]) - 0.5 * world_scale \
					or float(hit.position.y) > maxf(floors[cell], floors[neighbor]) + 0.5 * world_scale:
				edges[Terrain.world_edge_key(cell, neighbor)] = true
				continue
			if absf(center.y - next.y) > 2.5 * world_scale:
				# Check the air above the lip, then the vertical space at the landing.
				var high_y := maxf(center.y, next.y)
				var low := next if next.y < center.y else center
				query.transform = Transform3D(Basis.IDENTITY, Vector3(low.x, high_y, low.z))
				if not space.intersect_shape(query, 1).is_empty():
					edges[Terrain.world_edge_key(cell, neighbor)] = true
					continue
				query.motion = Vector3.DOWN * (high_y - low.y)
				var drop := space.cast_motion(query)
				if drop.size() < 2 or drop[0] < 0.999:
					edges[Terrain.world_edge_key(cell, neighbor)] = true
					continue
				query.transform = Transform3D(Basis.IDENTITY, Vector3(center.x, high_y, center.z))
				query.motion = Vector3(next.x - center.x, 0, next.z - center.z)
			else:
				query.motion = next - center
			var motion := space.cast_motion(query)
			if motion.size() < 2 or motion[0] < 0.999:
				edges[Terrain.world_edge_key(cell, neighbor)] = true
			elif absf(float(hit.position.y) - (float(floors[cell]) + float(floors[neighbor])) * 0.5) <= 0.75 * world_scale:
				walk_edges[Terrain.world_edge_key(cell, neighbor)] = true
	var ground := corner.y
	var levels := {}
	var offsets := {}
	if not floors.is_empty():
		var heights := floors.values()
		ground = float(heights.min())
		for cell in floors:
			offsets[cell] = float(floors[cell]) - ground
			levels[cell] = roundi(float(offsets[cell]) / (LEVEL_HEIGHT * world_scale))
	return {"blocked": blocked, "edges": edges, "walkEdges": walk_edges,
		"ground": ground, "cellSize": cell_size, "levels": levels, "offsets": offsets}


## Uses the same floor normal, seam checks and collision mask as deployment.
static func return_support(
	space: PhysicsDirectSpaceState3D, at: Vector3,
	footprint: CapsuleShape3D, excluded: Array[RID], cell_size: float,
) -> Vector3:
	var scale := cell_size / TILE_SIZE
	var hit := _support(space, at, at.y, excluded, scale, FLOOR_TOLERANCE)
	if hit.is_empty():
		return Vector3.INF
	var ground := Vector3(at.x, hit.position.y, at.z)
	var radius := footprint.radius * 0.7
	for axis in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var edge := _support(space, ground + axis * radius, ground.y, excluded, scale, FLOOR_TOLERANCE)
		if edge.is_empty() or absf(float(edge.position.y) - ground.y) > 2.5 * scale:
			return Vector3.INF
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = footprint
	query.collision_mask = 1
	query.exclude = excluded
	query.transform = Transform3D(Basis.IDENTITY, ground + Vector3.UP * (footprint.height * 0.5 + 0.45 * scale))
	return ground if space.intersect_shape(query, 1).is_empty() else Vector3.INF


static func _support(
	space: PhysicsDirectSpaceState3D, point: Vector3, baseline: float, excluded: Array[RID],
	world_scale: float, floor_tolerance: float,
) -> Dictionary:
	var column := Vector3(point.x, baseline, point.z)
	var ray := PhysicsRayQueryParameters3D.create(
		column + Vector3.UP * HEIGHT_BAND * world_scale, column - Vector3.UP * HEIGHT_BAND * world_scale, 1, excluded
	)
	var tolerance := floor_tolerance * world_scale
	var hit := _walkable_hit(space.intersect_ray(ray), baseline, tolerance)
	if not hit.is_empty():
		return hit
	# Jolt can return a vertical face exactly on a coplanar box seam. Both
	# samples must find walkable support at the same height before accepting it.
	# A diagonal probe also clears intersections of seams along both grid axes.
	var seam := Vector3(1.0, 0.0, 1.0) * (TILE_SIZE * world_scale * 0.001)
	ray.from += seam
	ray.to += seam
	var near := _walkable_hit(space.intersect_ray(ray), baseline, tolerance)
	if near.is_empty():
		return {}
	ray.from -= seam * 2.0
	ray.to -= seam * 2.0
	var far := _walkable_hit(space.intersect_ray(ray), baseline, tolerance)
	return near if not far.is_empty() and is_equal_approx(float(near.position.y), float(far.position.y)) else {}


static func _walkable_hit(hit: Dictionary, baseline: float, tolerance: float) -> Dictionary:
	if hit.is_empty() or (hit.normal as Vector3).y < 0.82:
		return {}
	var collider := hit.collider as Node
	if absf(float(hit.position.y) - baseline) > tolerance:
		if collider == null or not collider.is_in_group("ember_battle_walkable"):
			return {}
	return hit
