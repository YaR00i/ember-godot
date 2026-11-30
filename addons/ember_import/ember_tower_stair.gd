@tool
extends RefCounted

const Plot := preload("res://addons/ember_import/ember_plot_construction.gd")
const StairFlight := preload("res://scripts/ember_stair_flight.gd")
const DEFAULT_RADIUS := 1.95
const WIDTH := 1.10
const LANDING_HALF_ANGLE := PI / 4.0
const SWEEP := TAU - 2.0 * LANDING_HALF_ANGLE
const EDGE_CLEARANCE := 0.07


static func stations(profile: Dictionary, radius: float) -> PackedVector2Array:
	var center: Vector2 = profile.center
	var facing: Vector2 = profile.facing
	var line := Plot.radial_path(radius, facing.angle() + LANDING_HALF_ANGLE, SWEEP)
	for i in line.size(): line[i] += center
	return line


static func landing_edge(profile: Dictionary) -> PackedVector2Array:
	return stations(profile, float(profile.radius) + EDGE_CLEARANCE)


static func opening(profile: Dictionary) -> PackedVector2Array:
	var path := landing_edge(profile)
	path.append(profile.center)
	return path


static func floor_parts(points: PackedVector2Array, profile: Dictionary) -> Array[PackedVector2Array]:
	var cut := opening(profile)
	if Geometry2D.intersect_polygons(points, cut).is_empty(): return [points]
	var center: Vector2 = profile.center
	var bounds := Rect2(center, Vector2.ZERO)
	for at in points: bounds = bounds.expand(at)
	var extent := bounds.size.length() + 1.0
	var parts: Array[PackedVector2Array] = []
	# Splitting through the centre opens the shaft to the edge of each half.
	# This gives slabs with simple contours even when the shaft is fully enclosed.
	for sign_x: float in [-1.0, 1.0]:
		var half := PackedVector2Array([center + Vector2(0, -extent), center + Vector2(sign_x * extent, -extent),
			center + Vector2(sign_x * extent, extent), center + Vector2(0, extent)])
		for piece in Geometry2D.intersect_polygons(points, half):
			parts.append_array(Geometry2D.clip_polygons(piece, cut))
	return parts


static func flight(profile: Dictionary, floor_y: float, rise: float) -> StairFlight:
	var root := StairFlight.new()
	root.name = "ВинтовойМарш"
	var center: Vector2 = profile.center
	root.position = Vector3(center.x, floor_y, center.y)
	var radius: float = profile.radius
	var inner := radius - WIDTH
	var facing: Vector2 = profile.facing
	var start := facing.angle() + LANDING_HALF_ANGLE
	var count := ceili(rise / 0.18)
	var step_angle := SWEEP / count
	var steps := SurfaceTool.new()
	steps.begin(Mesh.PRIMITIVE_TRIANGLES)
	steps.set_material(Plot.wall_finish(Color("9b7253"), 14, 1.0))
	steps.set_smooth_group(-1)
	for i in count:
		var a := Vector2.from_angle(start + step_angle * i)
		var b := Vector2.from_angle(start + step_angle * (i + 1))
		var top := rise * (i + 1) / count
		var ia := _vertex(a * inner, top)
		var oa := _vertex(a * radius, top)
		var ob := _vertex(b * radius, top)
		var ib := _vertex(b * inner, top)
		_quad(steps, ia, oa, ob, ib)
		_quad(steps, ia - Vector3.UP * 0.09, oa - Vector3.UP * 0.09, oa, ia)
		_quad(steps, oa - Vector3.UP * 0.09, ob - Vector3.UP * 0.09, ob, oa)
		_quad(steps, ib - Vector3.UP * 0.09, ia - Vector3.UP * 0.09, ia, ib)
	Plot.finish_arc_mesh(root, "ДеревянныеСтупени", steps)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations_count := ceili(SWEEP / deg_to_rad(5.0))
	for i in stations_count:
		var a := Vector2.from_angle(start + SWEEP * i / stations_count)
		var b := Vector2.from_angle(start + SWEEP * (i + 1) / stations_count)
		var y0 := rise * minf(1.0, float(i) / (stations_count - 2))
		var y1 := rise * minf(1.0, float(i + 1) / (stations_count - 2))
		Plot.add_arc_quad(surface, _vertex(a * inner, y0), _vertex(a * radius, y0),
			_vertex(b * radius, y1), _vertex(b * inner, y1))
	Plot.add_arc_collision(root, "ОпораХодьбы", surface.commit())
	for edge: float in [inner, radius]:
		_rail(root, edge, start, rise, count)
	return root


static func _rail(root: Node3D, radius: float, start: float, rise: float, count: int) -> void:
	var metal := Plot.wall_material(Color("505653"))
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	rails.set_material(metal)
	rails.set_smooth_group(-1)
	var barrier := SurfaceTool.new()
	barrier.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var a := Vector2.from_angle(start + SWEEP * i / count)
		var b := Vector2.from_angle(start + SWEEP * (i + 1) / count)
		var y0 := rise * i / count
		var y1 := rise * (i + 1) / count
		var low := _vertex(a * radius, y0)
		var high := _vertex(b * radius, y1)
		Plot.add_arc_quad(barrier, low, high, high + Vector3.UP, low + Vector3.UP)
		Plot.add_arc_quad(barrier, high, low, low + Vector3.UP, high + Vector3.UP)
		for h: float in [0.15, 0.94]:
			_quad(rails, _vertex(a * (radius - 0.03), y0 + h), _vertex(a * (radius + 0.03), y0 + h),
				_vertex(b * (radius + 0.03), y1 + h), _vertex(b * (radius - 0.03), y1 + h))
			_quad(rails, low + Vector3.UP * h, high + Vector3.UP * h, high + Vector3.UP * (h - 0.04), low + Vector3.UP * (h - 0.04))
		var post := a * radius
		Plot.add_wall_box(root, "Стойка", _vertex(post - Vector2.ONE * 0.025, y0 + 0.05),
			_vertex(post + Vector2.ONE * 0.025, y0 + 0.94), metal, 1.0, false)
	Plot.finish_arc_mesh(root, "Поручень", rails)
	Plot.add_arc_collision(root, "ОграждениеМарша", barrier.commit())


static func _vertex(point: Vector2, height: float) -> Vector3:
	return Vector3(point.x, height, point.y)


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		surface.set_uv(Vector2(vertex.x + vertex.y * 0.25, vertex.z + vertex.y))
		surface.add_vertex(vertex)
