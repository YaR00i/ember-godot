@tool
extends RefCounted

const MeshPaving = preload("res://scripts/ember_paving_mesh.gd")
const SEGMENTS := 96
const MIN_INNER := 0.25
const MIN_BAND := 0.25
const META := &"_ember_paving_ring_uv"
const UV_REVISION := 3
const MIN_VISIBLE_BAND := 0.10
# These two atlases have mortar joints at every quarter tile.
const MASONRY_COURSES := {"rectangular_setts": 4, "brick_paving": 4}
const MATERIAL_META := &"_ember_paving_ring_material"


static func circle(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in SEGMENTS:
		points.append(center + Vector2.from_angle(TAU * float(i) / SEGMENTS) * radius)
	return points


static func error(ring: Dictionary, outline: PackedVector2Array) -> String:
	var center: Vector2 = ring.center
	var inner: float = ring.inner_m
	var outer: float = ring.outer_m
	if not center.is_finite() or not is_finite(inner) or not is_finite(outer):
		return "Задайте центр и радиусы мощения."
	if inner < MIN_INNER or outer < inner + MIN_BAND - 0.001:
		return "Внешний радиус должен быть больше внутреннего минимум на 0,25 м."
	var boundary := circle(center, outer + curb_half_width(ring) + 0.005)
	return "" if Geometry2D.clip_polygons(boundary, outline).is_empty() else "Весь круг должен поместиться внутри площадки."


static func curb_half_width(ring: Dictionary) -> float:
	if ring.get("curb", "none") == "none": return 0.0
	return clampf(float(ring.width), 0.0, maxf(0.0, ring.outer_m - ring.inner_m - MIN_VISIBLE_BAND)) * 0.5


static func outside_path(path: PackedVector3Array, center: Vector2, radius: float) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var offset := Vector2(a.x, a.z) - center
		var axis := Vector2(b.x - a.x, b.z - a.z)
		var length := axis.length_squared()
		if length < 0.000001: continue
		var along := offset.dot(axis)
		var discriminant := along * along - length * (offset.length_squared() - radius * radius)
		var spans := [Vector2(0, 1)]
		if discriminant > 0.0:
			var reach := sqrt(discriminant)
			spans = [Vector2(0, clampf((-along - reach) / length, 0, 1)),
				Vector2(clampf((-along + reach) / length, 0, 1), 1)]
		for span: Vector2 in spans:
			if span.y - span.x < 0.0001: continue
			var first := a.lerp(b, span.x)
			var last := a.lerp(b, span.y)
			if result.is_empty() or not result[-1][-1].is_equal_approx(first):
				result.append(PackedVector3Array([first, last]))
			else:
				var line := result[-1]
				line.append(last)
				result[-1] = line
	return result


static func rebuild(base: ArrayMesh, center: Vector3, ring: Dictionary, material: StandardMaterial3D) -> ArrayMesh:
	var at := Vector2(center.x, center.z)
	var inner := circle(at, ring.inner_m)
	var outer := circle(at, ring.outer_m)
	var reach := Vector2.ONE * float(ring.outer_m)
	var bounds := Rect2(at - reach, reach * 2.0)
	var mesh := ArrayMesh.new()
	for i in base.get_surface_count():
		MeshPaving.clip_surface(mesh, base, i, _ring_clip.bind(inner, outer, bounds), center.y)
	_add_annulus(mesh, at, center.y, ring, material)
	for key in base.get_meta_list(): mesh.set_meta(key, base.get_meta(key))
	mesh.set_meta(META, UV_REVISION)
	return mesh


static func _ring_clip(triangle: PackedVector2Array, inner: PackedVector2Array,
		outer: PackedVector2Array, disk: Rect2) -> Array[PackedVector2Array]:
	var bounds := Rect2(triangle[0], Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
	if not disk.intersects(bounds): return [triangle]
	var pieces := MeshPaving.outside_convex(triangle, outer)
	var inside := triangle
	for i in inner.size():
		inside = MeshPaving.half_plane(inside, inner[i], inner[(i + 1) % inner.size()], true)
		if inside.size() < 3: return pieces
	pieces.append(inside)
	return pieces


static func _add_annulus(mesh: ArrayMesh, center: Vector2, height: float, ring: Dictionary,
		material: StandardMaterial3D) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	strip.set_material(material)
	var inner: float = ring.inner_m
	var outer: float = ring.outer_m
	var rim := curb_half_width(ring)
	var visible_width := outer - inner - 2.0 * rim
	var repeat := 1.0 / maxf(0.001, material.uv1_scale.x)
	var rings: bool = ring.layout == "rings"
	var courses: int = MASONRY_COURSES.get(ring.paving, 0)
	var band_count := 1
	var uv_band := visible_width
	if courses > 0:
		if rings:
			uv_band = repeat / courses
			band_count = maxi(1, roundi(visible_width / uv_band))
		else:
			# Radial masonry ends on a whole or half brick in the running bond.
			var half_brick := repeat * 0.25
			uv_band = half_brick * maxi(1, roundi(visible_width / half_brick))
	var turn := float(ring.paving_angle_deg) / 360.0
	for band in band_count:
		var low := inner + rim + visible_width * float(band) / band_count
		var high := inner + rim + visible_width * float(band + 1) / band_count
		var cycle := maxi(1, roundi(TAU * (low + high) * 0.5 / repeat)) * repeat
		var from := Vector2(low, band * uv_band)
		var to := Vector2(high, (band + 1) * uv_band)
		_add_band(strip, center, height, from, to, Vector2(cycle, turn), rings)
		# The paving still fills the footprint beneath the stones. Hold the
		# edge UV there, so the joints between curb stones show no cut brick.
		if rim > 0.0 and band == 0:
			_add_band(strip, center, height, Vector2(inner, from.y), from, Vector2(cycle, turn), rings)
		if rim > 0.0 and band == band_count - 1:
			_add_band(strip, center, height, to, Vector2(outer, to.y), Vector2(cycle, turn), rings)
	strip.commit(mesh)


static func _add_band(strip: SurfaceTool, center: Vector2, height: float, from: Vector2, to: Vector2,
		local_wrap: Vector2, rings: bool) -> void:
	for i in SEGMENTS:
		var a := float(i) / SEGMENTS
		var b := float(i + 1) / SEGMENTS
		for corner: Vector2 in [Vector2(a, 0), Vector2(a, 1), Vector2(b, 1),
				Vector2(a, 0), Vector2(b, 1), Vector2(b, 0)]:
			var radial := from.lerp(to, corner.y)
			var point := center + Vector2.from_angle(corner.x * TAU) * radial.x
			var around := (corner.x + local_wrap.y) * local_wrap.x
			var tex := Vector2(around, radial.y) if rings else Vector2(radial.y, around)
			_vertex(strip, point, height, tex)


static func _vertex(surface: SurfaceTool, at: Vector2, height: float, uv: Vector2) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv)
	surface.add_vertex(Vector3(at.x, height, at.y))
