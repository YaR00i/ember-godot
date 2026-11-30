@tool
extends RefCounted
## Stone paving around the exterior walls, interrupted where a path meets it.

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const Road = preload("res://scripts/ember_native_road_finish.gd")
const Paving = preload("res://addons/ember_import/ember_paving_finish.gd")
const FINISH := &"apron_paving"
const CURBS := &"Бордюры"
const ENTRY_WIDTH := 1.2
const JOINT := 0.006
const NAME := &"КаменнаяОтмостка"
const PROFILE := &"_ember_apron_outline"
const WIDTH := 0.86

static func make(house: Node3D, polygon: PackedVector2Array, lot: PackedVector2Array,
		grade: Callable, floor_y: float, options: Dictionary) -> Node3D:
	if polygon.size() < 3: return null
	var outline := polygon.duplicate()
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	# Cover the wall/foundation joint and keep the apron inside the lot.
	var outer := PackedVector2Array()
	for w in [WIDTH, WIDTH * 0.75, WIDTH * 0.5]:
		outer = _offset(outline, w)
		if outer.size() == outline.size() and Geometry2D.triangulate_polygon(outer).size() > 0 \
				and (lot.is_empty() or Geometry2D.clip_polygons(outer, lot).is_empty()):
			break
		outer.clear()
	if outer.is_empty(): return null
	var low := INF
	var high := -INF
	for i in outer.size():
		for t in [0.0, 0.5]:
			var at := outer[i].lerp(outer[(i + 1) % outer.size()], t)
			var ground: Vector3 = grade.call(at)
			if not ground.is_finite(): return null
			low = minf(low, ground.y)
			high = maxf(high, ground.y)
	var top := minf(high + 0.036, floor_y - 0.018)
	if top < high - 0.03: return null
	var apron := Node3D.new()
	apron.name = NAME
	apron.transform = house.transform.affine_inverse()
	var finish: Dictionary = options.finish
	var paving := Paving.paving_material(finish.paving, finish.paving_scale)
	paving.uv1_triplanar = false
	paving.uv1_world_triplanar = false
	var axis := polygon[0].direction_to(polygon[1])
	var across := -axis.orthogonal()
	var turn := -deg_to_rad(float(finish.paving_angle_deg))
	var uv := func(at: Vector2) -> Vector2:
		var offset := at - polygon[0]
		return Vector2(offset.dot(axis), offset.dot(across)).rotated(turn)
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var strip := PackedVector2Array([outline[i], outline[j], outer[j], outer[i]])
		var surface := Plot.make_polygon_slab("Плитка", strip, minf(low - 0.08, top - 0.08), top, paving, uv)
		if surface == null:
			apron.free()
			return null
		apron.add_child(surface, true)
	var entry := _entry_outline(apron, options.approach)
	var route := _route_openings(options.route, options.entry)
	Road._add_finish(apron, CURBS, _curb_mesh(outer, top, entry, route), true)
	return apron


static func _offset(outline: PackedVector2Array, width: float) -> PackedVector2Array:
	var outer := PackedVector2Array()
	for i in outline.size():
		var point := outline[i]
		var before := outline[posmod(i - 1, outline.size())].direction_to(point)
		var after := point.direction_to(outline[(i + 1) % outline.size()])
		var a := point + before.rotated(-PI * 0.5) * width
		var b := point + after.rotated(-PI * 0.5) * width
		var miter: Variant = Geometry2D.line_intersects_line(a, before, b, after)
		if miter == null: miter = a
		if point.distance_to(miter) > width * 3.0: return PackedVector2Array()
		outer.append(miter)
	return outer


static func _entry_outline(apron: Node3D, approach: Node3D) -> PackedVector2Array:
	var stairs := approach.get_node_or_null("Лестница") as Node3D if approach != null else null
	if stairs == null: return PackedVector2Array()
	var bounds := AABB()
	for child in stairs.get_children():
		var tread := child as CollisionShape3D
		if tread == null or tread.disabled or not tread.shape is BoxShape3D: continue
		var size: Vector3 = tread.shape.size
		var box := tread.transform * AABB(-size * 0.5, size)
		bounds = box if not bounds.has_volume() else bounds.merge(box)
	if not bounds.has_volume(): return PackedVector2Array()
	var pose := apron.transform.affine_inverse() * approach.transform * stairs.transform
	var result := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
		var at := pose * (bounds.position + Vector3(bounds.size.x * corner.x, 0.0, bounds.size.z * corner.y))
		result.append(Vector2(at.x, at.z))
	return result


static func _route_openings(route: PackedVector2Array, entry: Transform3D) -> Array[PackedVector2Array]:
	var points := route
	if points.is_empty() and entry != Transform3D.IDENTITY:
		var start := Vector2(entry.origin.x, entry.origin.z)
		var forward := Vector2(entry.basis.z.x, entry.basis.z.z).normalized()
		points = PackedVector2Array([start, start + forward * 1.4])
	var result: Array[PackedVector2Array] = []
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if a.is_equal_approx(b): continue
		var across := a.direction_to(b).orthogonal() * ENTRY_WIDTH * 0.5
		result.append(PackedVector2Array([a - across, b - across, b + across, a + across]))
	return result


static func refresh_legacy_curbs(apron: Node3D, approach: Node3D) -> void:
	var outline := PackedVector2Array()
	var sides: Array[StaticBody3D] = []
	var slabs: Array[MeshInstance3D] = []
	for child in apron.get_children():
		if not child is StaticBody3D: continue
		if str(child.name).begins_with("Бордюр"): sides.append(child)
		var surface := child.get_node_or_null("Surface") as MeshInstance3D
		if surface != null: slabs.append(surface)
	if sides.size() < 3 or sides.size() != slabs.size(): return
	for i in sides.size():
		var center := sides[i].position
		var pose: Transform3D = slabs[i].get_parent().transform * slabs[i].transform
		# Legacy builders stored the curb center on either side of the slab edge.
		# Recover the authored edge from the slab rather than guessing its offset.
		var nearest := Vector2.INF
		var best := INF
		for face in slabs[i].mesh.get_faces():
			var vertex := pose * face
			var point := Vector2(vertex.x, vertex.z)
			var error := point.distance_squared_to(Vector2(center.x, center.z))
			if error >= best: continue
			nearest = point
			best = error
		if not nearest.is_finite(): return
		outline.append(nearest)
	var openings := []
	for i in sides.size():
		var length := outline[i].distance_to(outline[(i + 1) % outline.size()])
		openings.append(_legacy_openings(sides[i], length))
	var mesh := _curb_mesh(outline, sides[0].position.y, _entry_outline(apron, approach), [], openings)
	if mesh == null: return
	for side in sides: side.hide()
	Road._add_finish(apron, CURBS, mesh)


static func _legacy_openings(side: StaticBody3D, length: float) -> Array[Vector2]:
	var stones: Array[Vector2] = []
	for node in side.get_children():
		var stone := node as MeshInstance3D
		if stone == null: continue
		var bounds := stone.transform * stone.get_aabb()
		stones.append(Vector2(bounds.position.x, bounds.end.x))
	stones.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	stones.append(Vector2(length, length))
	var gaps: Array[Vector2] = []
	var previous := 0.0
	for stone in stones:
		if stone.x - previous > 0.04: gaps.append(Vector2(previous + JOINT, stone.x - JOINT))
		previous = maxf(previous, stone.y)
	return gaps


static func _curb_mesh(outline: PackedVector2Array, top: float, steps: PackedVector2Array,
		route: Array[PackedVector2Array], legacy := []) -> ArrayMesh:
	var profile: Dictionary = Road.CURB_PROFILES.limestone
	var insets := Road._curb_outline_insets(outline, profile.width)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	for i in outline.size():
		var next := (i + 1) % outline.size()
		var start := outline[i]
		var finish := outline[next]
		var footprint := PackedVector2Array([start, finish, insets[next], insets[i]])
		var gaps: Array[Vector2] = []
		var along := start.direction_to(finish)
		if not steps.is_empty(): _curb_gaps(gaps, footprint, steps, start, along)
		if gaps.is_empty():
			for patch in route: _curb_gaps(gaps, footprint, patch, start, along)
			if not legacy.is_empty(): gaps.append_array(legacy[i])
		count += Road._lay_outline_curb(tool, outline, insets, i, top, profile, gaps, JOINT)
	return Road._finish_setts(tool, count)


static func _curb_gaps(gaps: Array[Vector2], footprint: PackedVector2Array, opening: PackedVector2Array,
		start: Vector2, along: Vector2) -> void:
	for patch in Geometry2D.intersect_polygons(footprint, opening):
		var span := Vector2(INF, -INF)
		for point in patch:
			var at := (point - start).dot(along)
			span = Vector2(minf(span.x, at), maxf(span.y, at))
		gaps.append(span)
