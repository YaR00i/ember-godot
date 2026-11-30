@tool
extends RefCounted

const FLAT := 0
const GABLE := 1
const HIPPED := 2
const AREA_EPSILON := 0.000001
const DORMER_SIZE := Vector2(1.16, 1.34)
const DORMER_CLEARANCE := 0.12


static func slopes(outline: PackedVector2Array, form: int, across_x: bool, pitch: float,
		rise: float, cut: float, shared: bool) -> Dictionary:
	var roof := plan(outline, form, across_x, shared)
	var top: Array[PackedVector2Array] = []
	if rise > 0.0:
		var peak := peak_run(roof.faces)
		if peak <= 0.001: return {}
		pitch = rise / peak
	if is_finite(cut):
		var sections := cut_faces(roof.faces, cut / pitch)
		roof.faces = sections.sides
		top = sections.top
	roof["top"] = top
	roof["pitch"] = pitch
	return roof


static func plan(outline: PackedVector2Array, form: int, across_x: bool, shared_ridge := false) -> Dictionary:
	var triangles := Geometry2D.triangulate_polygon(outline)
	var faces: Array[Dictionary] = []
	var gable := PackedVector3Array()
	var edges: Array[PackedVector3Array] = []
	if form == GABLE:
		var axis := Vector2.RIGHT if across_x else Vector2.DOWN
		var low := INF
		var high := -INF
		for point in outline:
			low = minf(low, axis.dot(point))
			high = maxf(high, axis.dot(point))
		gable = PackedVector3Array([Vector3(axis.x, axis.y, -low), Vector3(-axis.x, -axis.y, high)])
	elif shared_ridge:
		var parts := _shared_ridge_parts(outline)
		edges = parts.get("planes", edges)
	else:
		for i in outline.size(): edges.append(_distance_planes(outline[i], outline[(i + 1) % outline.size()]))
	for i in range(0, triangles.size(), 3):
		var face := PackedVector2Array([outline[triangles[i]], outline[triangles[i + 1]], outline[triangles[i + 2]]])
		if form == GABLE:
			_add_face(faces, _clip(face, gable[1] - gable[0]), gable[0])
			_add_face(faces, _clip(face, gable[0] - gable[1]), gable[1])
		else:
			_envelope_faces(face, edges, faces, -1.0 if shared_ridge else 1.0)
	return {"faces": faces, "gable": gable}


static func is_right_angled(outline: PackedVector2Array) -> bool:
	if outline.size() < 4: return false
	for i in outline.size():
		var edge := (outline[(i + 1) % outline.size()] - outline[i]).abs()
		if minf(edge.x, edge.y) > 0.0001: return false
	return true


static func _shared_ridge_parts(outline: PackedVector2Array) -> Dictionary:
	if not is_right_angled(outline): return {}
	var rectangles := _maximal_rectangles(outline)
	var planes: Array[PackedVector3Array] = []
	var ridges: Array[PackedVector2Array] = []
	for rect in rectangles:
		var axis := 0 if rect.size.x >= rect.size.y else 1
		var center := rect.get_center()
		var half_width := rect.size[1 - axis] * 0.5
		var start_run := half_width
		var end_run := half_width
		for other in rectangles:
			var other_axis := 0 if other.size.x >= other.size.y else 1
			if axis == other_axis: continue
			var contact := center
			contact[axis] = other.get_center()[axis]
			if not rect.grow(-0.001).has_point(contact) or not other.grow(-0.001).has_point(contact): continue
			# Extend a short end of the ridge far enough to meet the crossing wing.
			start_run = minf(start_run, contact[axis] - rect.position[axis])
			end_run = minf(end_run, rect.end[axis] - contact[axis])
		var start := center
		var end := center
		start[axis] = rect.position[axis] + start_run
		end[axis] = rect.end[axis] - end_run
		ridges.append(PackedVector2Array([start, end]))
		var low := Vector2(half_width, half_width)
		var high := low
		low[axis] = start_run
		high[axis] = end_run
		planes.append(PackedVector3Array([
			Vector3(1, 0, -rect.position.x) / low.x, Vector3(-1, 0, rect.end.x) / high.x,
			Vector3(0, 1, -rect.position.y) / low.y, Vector3(0, -1, rect.end.y) / high.y]))
	return {"planes": planes} if _ridges_connected(ridges) else {}


static func _maximal_rectangles(outline: PackedVector2Array) -> Array[Rect2]:
	var x := PackedFloat32Array()
	var y := PackedFloat32Array()
	for point in outline:
		if not x.has(point.x): x.append(point.x)
		if not y.has(point.y): y.append(point.y)
	x.sort()
	y.sort()
	var columns := x.size() - 1
	var cells: Array[PackedByteArray] = []
	for row in y.size() - 1:
		var filled := PackedByteArray()
		for col in columns:
			var center := Vector2((x[col] + x[col + 1]) * 0.5, (y[row] + y[row + 1]) * 0.5)
			filled.append(int(Geometry2D.is_point_in_polygon(center, outline)))
		cells.append(filled)
	var rectangles: Array[Rect2] = []
	for top in cells.size():
		var active := cells[top].duplicate()
		for bottom in range(top, cells.size()):
			var run := -1
			for col in columns + 1:
				if col < columns:
					active[col] &= cells[bottom][col]
					if active[col] == 1:
						if run < 0: run = col
						continue
				if run < 0: continue
				if not _filled_span(cells, top - 1, run, col) and not _filled_span(cells, bottom + 1, run, col):
					var origin := Vector2(x[run], y[top])
					rectangles.append(Rect2(origin, Vector2(x[col], y[bottom + 1]) - origin))
				run = -1
	return rectangles


static func _filled_span(cells: Array[PackedByteArray], row: int, first: int, last: int) -> bool:
	if row < 0 or row >= cells.size(): return false
	for col in range(first, last):
		if cells[row][col] == 0: return false
	return true


static func _ridges_connected(lines: Array[PackedVector2Array]) -> bool:
	if lines.is_empty(): return false
	var reached := {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var a := lines[queue.pop_back()]
		for i in lines.size():
			if reached.has(i): continue
			var b := lines[i]
			if Geometry2D.segment_intersects_segment(a[0], a[1], b[0], b[1]) == null:
				if not _on_ridge(a[0], b) and not _on_ridge(a[1], b) \
						and not _on_ridge(b[0], a) and not _on_ridge(b[1], a):
					continue
			reached[i] = true
			queue.append(i)
	return reached.size() == lines.size()


static func _on_ridge(point: Vector2, line: PackedVector2Array) -> bool:
	if line[0].is_equal_approx(line[1]): return point.distance_to(line[0]) < 0.001
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, line[0], line[1])) < 0.001


static func peak_run(faces: Array[Dictionary]) -> float:
	var peak := 0.0
	for face in faces:
		var points: PackedVector2Array = face.points
		# Tangential scraps from clipping do not contribute to the visible mesh.
		for i in range(1, points.size() - 1):
			if (points[i] - points[0]).cross(points[i + 1] - points[0]) <= AREA_EPSILON: continue
			for point: Vector2 in [points[0], points[i], points[i + 1]]:
				peak = maxf(peak, height(face.plane, point))
	return peak


static func cut_faces(faces: Array[Dictionary], limit: float) -> Dictionary:
	var sides: Array[Dictionary] = []
	var top: Array[PackedVector2Array] = []
	for face in faces:
		var plane: Vector3 = face.plane
		var fence := plane - Vector3(0, 0, limit)
		_add_face(sides, _clip(face.points, -fence), plane)
		var flat := _clip(face.points, fence)
		if _has_area(flat): top.append(flat)
	return {"sides": sides, "top": top}


static func straightened_outline(outline: PackedVector2Array, first: int, last: int) -> PackedVector2Array:
	if first < 0 or last < 0 or first >= outline.size() or last >= outline.size() or first == last:
		return PackedVector2Array()
	for indices: Vector2i in [Vector2i(first, last), Vector2i(last, first)]:
		var steps := posmod(indices.y - indices.x, outline.size())
		if steps < 2 or steps >= outline.size() - 1: continue
		var part := PackedVector2Array()
		for step in steps + 1: part.append(outline[(indices.x + step) % outline.size()])
		if not _has_area(part): continue
		if Geometry2D.clip_polygons(outline, part).is_empty() \
				and not Geometry2D.clip_polygons(part, outline).is_empty():
			return part
	return PackedVector2Array()


# The inward wavefront is the largest axis-aligned square centred at each point
# that fits within the outline. Distance to a segment in this metric is the max
# of its axis and normal planes. The roof takes the min across the boundary.
static func _distance_planes(a: Vector2, b: Vector2) -> PackedVector3Array:
	var edge := b - a
	var normal := edge.orthogonal() / (absf(edge.x) + absf(edge.y))
	var cross_section := Vector3(normal.x, normal.y, -normal.dot(a))
	var planes := PackedVector3Array()
	for plane in [Vector3(1, 0, -maxf(a.x, b.x)), Vector3(-1, 0, minf(a.x, b.x)),
			Vector3(0, 1, -maxf(a.y, b.y)), Vector3(0, -1, minf(a.y, b.y)), cross_section, -cross_section]:
		if not Array(planes).any(func(other: Vector3): return plane.is_equal_approx(other)): planes.append(plane)
	return planes


static func _envelope_faces(triangle: PackedVector2Array, edges: Array[PackedVector3Array],
		faces: Array[Dictionary], sign: float) -> void:
	for edge in edges.size():
		for plane in edges[edge]:
			var region := _clip(triangle, plane) if sign < 0.0 else triangle
			for own in edges[edge]:
				if plane.is_equal_approx(own): continue
				region = _clip(region, (plane - own) * sign)
				if region.is_empty(): break
			if region.is_empty(): continue
			var parts: Array[PackedVector2Array] = [region]
			for other in edges.size():
				if edge == other: continue
				# In a coplanar tie only the earlier edge contributes geometry.
				if edge < other and Array(edges[other]).any(func(candidate: Vector3): return plane.is_equal_approx(candidate)):
					continue
				var remaining: Array[PackedVector2Array] = []
				for part in parts: _subtract_winning_planes(part, plane, edges[other], remaining, sign)
				parts = remaining
				if parts.is_empty(): break
			for part in parts: _add_face(faces, part, plane)


static func _subtract_winning_planes(part: PackedVector2Array, plane: Vector3, other: PackedVector3Array,
		kept: Array[PackedVector2Array], sign: float) -> void:
	var overlap := part
	for candidate in other:
		if plane.is_equal_approx(candidate): continue
		overlap = _clip(overlap, (plane - candidate) * sign)
		if not _has_area(overlap):
			kept.append(part)
			return
	# Subtract the intersection as disjoint convex pieces, preserving winding.
	var rest := part
	for candidate in other:
		if plane.is_equal_approx(candidate): continue
		var outside := _clip(rest, (candidate - plane) * sign)
		if _has_area(outside): kept.append(outside)
		rest = _clip(rest, (plane - candidate) * sign)


static func _clip(polygon: PackedVector2Array, plane: Vector3) -> PackedVector2Array:
	var result := PackedVector2Array()
	if polygon.is_empty(): return result
	var previous := polygon[-1]
	var from := height(plane, previous)
	for point in polygon:
		var to := height(plane, point)
		if (from < 0.0) != (to < 0.0):
			result.append(previous.lerp(point, from / (from - to)))
		if to >= 0.0: result.append(point)
		previous = point
		from = to
	return result


static func height(plane: Vector3, point: Vector2) -> float:
	return plane.x * point.x + plane.y * point.y + plane.z


static func pick_dormer(surface: Dictionary, origin: Vector3, direction: Vector3, far: float) -> Dictionary:
	var at := Vector2(origin.x, origin.z)
	var step := Vector2(direction.x, direction.z)
	var pitch: float = surface.pitch
	var eave: float = surface.eave
	var cut: float = surface.cut
	var center := Vector2.INF
	var hit_plane := Vector3.ZERO
	for face: Dictionary in surface.faces:
		var plane: Vector3 = face.plane
		var approach := direction.y - pitch * Vector2(plane.x, plane.y).dot(step)
		if approach >= -0.0001: continue
		var travel := (eave + pitch * height(plane, at) - origin.y) / approach
		if travel <= 0.0 or travel >= far: continue
		var point := at + step * travel
		if not Geometry2D.is_point_in_polygon(point, face.points): continue
		far = travel
		center = point
		hit_plane = plane
	if not center.is_finite(): return {}
	if is_finite(cut) and direction.y < -0.0001:
		var travel := (eave + cut - origin.y) / direction.y
		if travel > 0.0 and travel < far:
			for cap: PackedVector2Array in surface.top:
				if Geometry2D.is_point_in_polygon(at + step * travel, cap): return {}
	var layout := dormer_layout(surface.faces, center)
	return {"blocked": center, "plane": hit_plane} if layout.is_empty() else layout


static func dormer_outline(layout: Dictionary) -> PackedVector2Array:
	var center: Vector2 = layout.center
	var side: Vector2 = layout.side * DORMER_SIZE.x * 0.5
	var uphill: Vector2 = layout.uphill * DORMER_SIZE.y * 0.5
	return PackedVector2Array([center - side - uphill, center + side - uphill,
		center + side + uphill, center - side + uphill])


static func dormer_layout(faces: Array[Dictionary], center: Vector2) -> Dictionary:
	for face in faces:
		if not Geometry2D.is_point_in_polygon(center, face.points): continue
		var plane: Vector3 = face.plane
		var uphill := Vector2(plane.x, plane.y).normalized()
		if uphill.is_zero_approx(): return {}
		var side := uphill.orthogonal()
		var half := DORMER_SIZE * 0.5 + Vector2.ONE * DORMER_CLEARANCE
		var width := _dormer_band(side, center, half.x)
		var depth := _dormer_band(uphill, center, half.y)
		var area := 0.0
		for section in faces:
			if not plane.is_equal_approx(section.plane): continue
			var clipped := _clip(_clip(_clip(_clip(section.points, width[0]), width[1]), depth[0]), depth[1])
			area += _area_twice(clipped)
		if absf(area - 8.0 * half.x * half.y) > 0.002: return {}
		return {"center": center, "plane": plane, "uphill": uphill, "side": side}
	return {}


static func cut_dormer(faces: Array[Dictionary], layout: Dictionary) -> Array[Dictionary]:
	var width := _dormer_band(layout.side, layout.center, DORMER_SIZE.x * 0.5)
	var depth := _dormer_band(layout.uphill, layout.center, DORMER_SIZE.y * 0.5)
	var plane: Vector3 = layout.plane
	var result: Array[Dictionary] = []
	for face in faces:
		if not plane.is_equal_approx(face.plane):
			result.append(face)
			continue
		var points: PackedVector2Array = face.points
		for limit in width: _add_face(result, _clip(points, -limit), plane)
		var middle := _clip(_clip(points, width[0]), width[1])
		for limit in depth: _add_face(result, _clip(middle, -limit), plane)
	return result


static func _dormer_band(axis: Vector2, center: Vector2, half: float) -> PackedVector3Array:
	var station := axis.dot(center)
	return PackedVector3Array([Vector3(axis.x, axis.y, half - station), Vector3(-axis.x, -axis.y, half + station)])


static func _has_area(polygon: PackedVector2Array) -> bool:
	return _area_twice(polygon) > AREA_EPSILON


static func _area_twice(polygon: PackedVector2Array) -> float:
	if polygon.size() < 3: return 0.0
	var area := 0.0
	var first := polygon[0]
	for i in range(1, polygon.size() - 1): area += (polygon[i] - first).cross(polygon[i + 1] - first)
	return absf(area)


static func _add_face(faces: Array[Dictionary], polygon: PackedVector2Array, plane: Vector3) -> void:
	if _has_area(polygon): faces.append({"points": polygon, "plane": plane})
