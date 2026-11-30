@tool
extends RefCounted
## Compose coplanar paving surfaces while retaining the host's texture coordinates.

const PlanMath = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const INSET_META := &"_ember_paving_inset_uv"
const INSET_SURFACE := &"_ember_paving_inset_surface"


static func inset_radius_limit(points: PackedVector2Array, index: int) -> float:
	if points.size() < 3 or index < 0 or index >= points.size(): return 0.0
	var before := points[index] - points[posmod(index - 1, points.size())]
	var after := points[(index + 1) % points.size()] - points[index]
	var turn := absf(before.angle_to(after))
	if turn < deg_to_rad(2.0) or turn > deg_to_rad(178.0): return 0.0
	return minf(before.length(), after.length()) * 0.49 / tan(turn * 0.5)


static func inset_shape(zone: Dictionary) -> Dictionary:
	var points: PackedVector2Array = zone.get("points", PackedVector2Array())
	var radii: PackedFloat32Array = zone.get("corner_radii_m", PackedFloat32Array())
	var outline := PackedVector2Array()
	var sharp := PackedInt32Array()
	for i in points.size():
		var radius := minf(radii[i], inset_radius_limit(points, i)) if i < radii.size() else 0.0
		if radius < 0.01:
			sharp.append(outline.size())
			outline.append(points[i])
			continue
		var curve := Curve2D.new()
		var incoming := points[posmod(i - 1, points.size())].direction_to(points[i])
		var outgoing := points[i].direction_to(points[(i + 1) % points.size()])
		PlanMath.append_corner_fillet(curve, points[i], incoming, outgoing, radius)
		outline.append_array(curve.tessellate(4, 6.0))
	return {"points": outline, "sharp": sharp}


static func insert(base: ArrayMesh, patch: ArrayMesh, outline: PackedVector2Array, y: float) -> ArrayMesh:
	var cutters := triangles(outline)
	var bounds: Array[Rect2] = []
	for cutter in cutters: bounds.append(_polygon_bounds(cutter))
	var result := ArrayMesh.new()
	for i in base.get_surface_count(): clip_surface(result, base, i, _outside_zone.bind(cutters, bounds), y)
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, patch.surface_get_arrays(0))
	result.surface_set_material(result.get_surface_count() - 1, patch.surface_get_material(0))
	for key in base.get_meta_list(): result.set_meta(key, base.get_meta(key))
	result.set_meta(INSET_META, true)
	return result


static func _outside_zone(triangle: PackedVector2Array, cutters: Array[PackedVector2Array],
		bounds: Array[Rect2]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [triangle]
	var area := _polygon_bounds(triangle)
	for i in cutters.size():
		if not area.intersects(bounds[i]): continue
		var rest: Array[PackedVector2Array] = []
		for piece in pieces: rest.append_array(outside_convex(piece, cutters[i]))
		pieces = rest
		if pieces.is_empty(): break
	return pieces


static func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: bounds = bounds.expand(point)
	return bounds


static func triangles(outline: PackedVector2Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var indices := Geometry2D.triangulate_polygon(outline)
	for i in range(0, indices.size(), 3):
		var points := PackedVector2Array([outline[indices[i]], outline[indices[i + 1]], outline[indices[i + 2]]])
		if (points[1] - points[0]).cross(points[2] - points[0]) < 0.0: points.reverse()
		result.append(points)
	return result


static func partition(pieces: Array[PackedVector2Array], outline: PackedVector2Array) -> Dictionary:
	var inside: Array[PackedVector2Array] = []
	var outside: Array[PackedVector2Array] = []
	var cutters := triangles(outline)
	var bounds: Array[Rect2] = []
	for cutter in cutters: bounds.append(_polygon_bounds(cutter))
	for piece in pieces:
		if not cutters.is_empty():
			for polygon in Geometry2D.intersect_polygons(piece, outline):
				inside.append_array(triangles(polygon))
		outside.append_array(_outside_zone(piece, cutters, bounds))
	return {"inside": inside, "outside": outside}


static func outside_path(path: PackedVector3Array, outline: PackedVector2Array) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var start := Vector2(a.x, a.z)
		var finish := Vector2(b.x, b.z)
		var delta := finish - start
		if delta.length_squared() < 0.000001: continue
		var cuts := PackedFloat32Array([0.0, 1.0])
		for j in outline.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(start, finish, outline[j], outline[(j + 1) % outline.size()])
			if hit is Vector2: cuts.append(clampf((Vector2(hit) - start).dot(delta) / delta.length_squared(), 0.0, 1.0))
		cuts.sort()
		for j in range(1, cuts.size()):
			var from := cuts[j - 1]
			var to := cuts[j]
			if to - from < 0.00001 or Geometry2D.is_point_in_polygon(start.lerp(finish, (from + to) * 0.5), outline): continue
			var first := a.lerp(b, from)
			var last := a.lerp(b, to)
			if result.is_empty() or not result[-1][-1].is_equal_approx(first):
				result.append(PackedVector3Array([first, last]))
			else:
				var piece := result[-1]
				piece.append(last)
				result[-1] = piece
	return result


static func clip_surface(result: ArrayMesh, base: ArrayMesh, index: int, clip: Callable, height: float) -> void:
	var arrays := base.surface_get_arrays(index)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := vertices.size() if order.is_empty() else order.size()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(base.surface_get_material(index))
	var emitted := false
	for first in range(0, count, 3):
		var ids := Vector3i(first, first + 1, first + 2)
		if not order.is_empty(): ids = Vector3i(order[first], order[first + 1], order[first + 2])
		var tri := PackedVector2Array()
		for vertex in [vertices[ids.x], vertices[ids.y], vertices[ids.z]]:
			tri.append(Vector2(vertex.x, vertex.z))
		var pieces: Array[PackedVector2Array] = clip.call(tri)
		var a := tri[1] - tri[0]
		var b := tri[2] - tri[0]
		var area := a.cross(b)
		if absf(area) < 0.000001: continue
		for polygon in pieces:
			for j in range(1, polygon.size() - 1):
				for point: Vector2 in [polygon[0], polygon[j], polygon[j + 1]]:
					var delta := point - tri[0]
					var tex := uv[ids.x] + (uv[ids.y] - uv[ids.x]) * (delta.cross(b) / area) \
						+ (uv[ids.z] - uv[ids.x]) * (a.cross(delta) / area)
					surface.set_normal(Vector3.UP)
					surface.set_uv(tex)
					surface.add_vertex(Vector3(point.x, height, point.y))
				emitted = true
	if emitted: surface.commit(result)


static func outside_convex(polygon: PackedVector2Array, hull: PackedVector2Array) -> Array[PackedVector2Array]:
	var outside: Array[PackedVector2Array] = []
	var inside := polygon
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		var piece := half_plane(inside, a, b, false)
		if piece.size() >= 3: outside.append(piece)
		inside = half_plane(inside, a, b, true)
		if inside.size() < 3: break
	return outside


static func half_plane(points: PackedVector2Array, start: Vector2, end: Vector2, positive: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	var edge := end - start
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var near := edge.cross(a - start)
		var far := edge.cross(b - start)
		if (near >= 0.0 if positive else near <= 0.0): result.append(a)
		if (near < 0.0 and far > 0.0) or (near > 0.0 and far < 0.0):
			result.append(a.lerp(b, near / (near - far)))
	return result
