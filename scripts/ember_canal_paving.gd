@tool
extends RefCounted
## Bake one UV field into both street meshes and the adjoining quay.
const GRID_M := 1.5
const BLOCK_CELLS := 4
const AFFINE_TOLERANCE := 0.0002
const EPSILON := 0.00001
const MAX_STONE_SCALE_CHANGE := 0.20
const MIN_ARC_LENGTH_CHANGE_M := 0.40


static func needs_scale_joint(angle: float, radius: float, edge_distance: float) -> bool:
	# The inside and outside arcs have radii R ± d. Close very short bends continuously.
	return radius > 0.0 and edge_distance / radius > MAX_STONE_SCALE_CHANGE \
		and edge_distance * absf(angle) >= MIN_ARC_LENGTH_CHANGE_M


static func section(axis: Curve2D) -> Dictionary:
	var start := axis.get_point_position(0)
	var end := axis.get_point_position(axis.point_count - 1)
	return {"axis": axis, "start": start, "forward": start.direction_to(end),
		"curved": axis.get_baked_length() - start.distance_to(end) > 0.001, "samples": {}, "blocks": {}}


static func map_mesh(source: Mesh, pose: Transform3D, profile: Dictionary, material: Material) -> ArrayMesh:
	var output := SurfaceTool.new()
	output.begin(Mesh.PRIMITIVE_TRIANGLES)
	output.set_material(material)
	var axis: Curve3D = profile.axis
	var inverse := pose.affine_inverse()
	var cuts := PackedVector3Array()
	for cut: Transform3D in profile.seams:
		cuts.append(Vector3(cut.basis.z.x, cut.basis.z.z, -_xz(cut.basis.z).dot(_xz(cut.origin))))
	var faces := source.get_faces()
	for i in range(0, faces.size(), 3):
		var face := PackedVector3Array([pose * faces[i], pose * faces[i + 1], pose * faces[i + 2]])
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		if normal.is_zero_approx(): continue
		var pieces: Array[PackedVector3Array] = [face]
		for cut in cuts:
			var split: Array[PackedVector3Array] = []
			for piece in pieces:
				split.append_array(_split(piece, cut))
			pieces = split
		for piece in pieces:
			var index := 0
			if not cuts.is_empty():
				var point := Vector3.ZERO
				for vertex in piece: point += vertex
				point /= piece.size()
				point.y = axis.get_point_position(0).y
				var station := axis.get_closest_offset(point)
				for seam_station: float in profile.stations:
					if station <= seam_station: break
					index += 1
				# A rounded centerline can classify a piece on the wrong side near a joint.
				# Use the same separator that cuts the geometry to choose the adjoining UV field.
				if index > 0 and _distance(point, cuts[index - 1]) > 0.0:
					index -= 1
				elif index < cuts.size() and _distance(point, cuts[index]) < 0.0:
					index += 1
			var field: Dictionary = profile.sections[index]
			if field.curved:
				_emit_grid(output, piece, inverse, field, normal)
			else:
				_emit(output, piece, inverse, normal, func(at: Vector2) -> Vector2:
					return _straight_uv(field, at))
	output.index()
	return output.commit()


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func _straight_uv(field: Dictionary, at: Vector2) -> Vector2:
	var delta: Vector2 = at - field.start
	var forward: Vector2 = field.forward
	return Vector2(delta.dot(forward.orthogonal()), delta.dot(forward))


static func _station_uv(field: Dictionary, key: Vector2i) -> Vector2:
	var samples: Dictionary = field.samples
	if samples.has(key): return samples[key]
	var axis: Curve2D = field.axis
	var at := Vector2(key) * GRID_M
	var along := axis.get_closest_offset(at)
	var length := axis.get_baked_length()
	var center := axis.sample_baked(along)
	var tangent := axis.sample_baked(maxf(0.0, along - 0.25)).direction_to(axis.sample_baked(minf(length, along + 0.25)))
	var delta := at - center
	var uv := Vector2(delta.dot(tangent.orthogonal()), along + delta.dot(tangent))
	samples[key] = uv
	return uv


static func _emit_grid(tool: SurfaceTool, polygon: PackedVector3Array, inverse: Transform3D,
		field: Dictionary, normal: Vector3) -> void:
	# Reuse one affine patch wherever the fine UV samples form a plane.
	var size := BLOCK_CELLS * GRID_M
	var bounds := _bounds(polygon)
	var low := Vector2i((bounds.position / size).floor())
	var high := Vector2i((bounds.end / size).floor())
	for x in range(low.x, high.x + 1):
		var left := x * size
		var column := _clip(_clip(polygon, Vector3(1, 0, -left)), Vector3(-1, 0, left + size))
		if column.size() < 3: continue
		var extent := _bounds(column)
		for z in range(floori(extent.position.y / size), floori(extent.end.y / size) + 1):
			var near := z * size
			var cell := _clip(_clip(column, Vector3(0, 1, -near)), Vector3(0, -1, near + size))
			if cell.size() < 3: continue
			var patch := _affine_block(field, Vector2i(x, z))
			if patch.is_empty():
				_emit_cells(tool, cell, inverse, field, normal)
			else:
				var origin := Vector2(left, near)
				_emit(tool, cell, inverse, normal, func(at: Vector2) -> Vector2:
					var offset := (at - origin) / size
					return patch[0] + patch[1] * offset.x + patch[2] * offset.y)


static func _bounds(polygon: PackedVector3Array) -> Rect2:
	var bounds := Rect2(_xz(polygon[0]), Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(_xz(point))
	return bounds


static func _affine_block(field: Dictionary, block: Vector2i) -> PackedVector2Array:
	var cache: Dictionary = field.blocks
	if cache.has(block): return cache[block]
	var base := block * BLOCK_CELLS
	var a := _station_uv(field, base)
	var dx := _station_uv(field, base + Vector2i(BLOCK_CELLS, 0)) - a
	var dz := _station_uv(field, base + Vector2i(0, BLOCK_CELLS)) - a
	for x in BLOCK_CELLS + 1:
		for z in BLOCK_CELLS + 1:
			var expected := a + (dx * x + dz * z) / BLOCK_CELLS
			if expected.distance_to(_station_uv(field, base + Vector2i(x, z))) > AFFINE_TOLERANCE:
				cache[block] = PackedVector2Array()
				return cache[block]
	var patch := PackedVector2Array([a, dx, dz])
	cache[block] = patch
	return patch


static func _emit_cells(tool: SurfaceTool, polygon: PackedVector3Array, inverse: Transform3D,
		field: Dictionary, normal: Vector3) -> void:
	# Curved blocks share one triangulated field across every adjacent surface.
	var bounds := _bounds(polygon)
	var low := Vector2i((bounds.position / GRID_M).floor())
	var high := Vector2i((bounds.end / GRID_M).floor())
	for x in range(low.x, high.x + 1):
		var left := x * GRID_M
		var column := _clip(_clip(polygon, Vector3(1, 0, -left)), Vector3(-1, 0, left + GRID_M))
		if column.size() < 3: continue
		var z_bounds := Vector2(column[0].z, column[0].z)
		for p in column: z_bounds = Vector2(minf(z_bounds.x, p.z), maxf(z_bounds.y, p.z))
		for z in range(floori(z_bounds.x / GRID_M), floori(z_bounds.y / GRID_M) + 1):
			var near := z * GRID_M
			var cell := _clip(_clip(column, Vector3(0, 1, -near)), Vector3(0, -1, near + GRID_M))
			if cell.size() < 3: continue
			var key := Vector2i(x, z)
			var a := _station_uv(field, key)
			var b := _station_uv(field, key + Vector2i(1, 0))
			var c := _station_uv(field, key + Vector2i.ONE)
			var d := _station_uv(field, key + Vector2i(0, 1))
			var origin := Vector2(left, near)
			var diagonal := Vector3(1, -1, near - left)
			_emit(tool, _clip(cell, diagonal), inverse, normal, func(at: Vector2) -> Vector2:
				var uv := (at - origin) / GRID_M
				return a + (b - a) * uv.x + (c - b) * uv.y)
			_emit(tool, _clip(cell, -diagonal), inverse, normal, func(at: Vector2) -> Vector2:
				var uv := (at - origin) / GRID_M
				return a + (c - d) * uv.x + (d - a) * uv.y)


static func _split(polygon: PackedVector3Array, plane: Vector3) -> Array[PackedVector3Array]:
	var side := Vector2.ZERO
	for point in polygon:
		var distance := _distance(point, plane)
		side = Vector2(minf(side.x, distance), maxf(side.y, distance))
	if side.x >= -EPSILON or side.y <= EPSILON: return [polygon]
	return [_clip(polygon, plane), _clip(polygon, -plane)]


static func _distance(point: Vector3, plane: Vector3) -> float:
	return point.x * plane.x + point.z * plane.y + plane.z


static func _clip(polygon: PackedVector3Array, plane: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	if polygon.is_empty(): return result
	var last := polygon[-1]
	var previous := _distance(last, plane)
	for point in polygon:
		var next := _distance(point, plane)
		if (previous >= 0.0) != (next >= 0.0):
			result.append(last.lerp(point, previous / (previous - next)))
		if next >= 0.0: result.append(point)
		last = point
		previous = next
	return result


static func _emit(tool: SurfaceTool, polygon: PackedVector3Array, inverse: Transform3D,
		normal: Vector3, uv: Callable) -> void:
	for i in range(1, polygon.size() - 1):
		var a := polygon[0]
		var b := polygon[i]
		var c := polygon[i + 1]
		if (b - a).cross(c - a).length_squared() < EPSILON * EPSILON: continue
		for at in [a, b, c]:
			tool.set_normal(normal)
			tool.set_uv(uv.call(_xz(at)))
			tool.add_vertex(inverse * at)

