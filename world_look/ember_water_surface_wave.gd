extends RefCounted
## CPU query of the Nature vertex wave, using its live parameters and wave maps.
## The runoff solver still owns water volume, flow, shore conditions and contacts.

const SEA_REGION := 1
const RIVERS_REGION := 3
const LAKE_REGION := 4
const UINT_MASK := 0xffffffff

var _material: ShaderMaterial
var _images: Array[Image] = []
var _course_field: Image
var _grid_origin: Vector2
var _cell: float


func _init(material: ShaderMaterial, grid_origin: Vector2, cell: float) -> void:
	_material = material
	_grid_origin = grid_origin
	_cell = cell


func displacement(point: Vector2, marine: float, depth: float, region: int, camera: Vector2,
		model_time: float) -> float:
	if _images.is_empty() and not _read_images(): return 0.0
	if _material.get_shader_parameter("ember_water_diagnostic") == 1: return 0.0
	var motion_rows: PackedVector4Array = _material.get_shader_parameter("ember_region_motion")
	if region * 4 >= motion_rows.size(): return 0.0
	var pinned: Variant = _material.get_shader_parameter("ember_river_probe_time")
	var seconds := float(pinned) if pinned is float and pinned >= 0.0 else model_time
	# Match surface_height() and watercourse_wave() in island_water.gdshader.
	var sea_blend := smoothstep(0.55, 0.98, marine)
	var depth_gain := smoothstep(0.11, 0.95, depth)
	var pattern: float
	var course := 0.0
	var base_gain := 1.0
	if region == SEA_REGION or sea_blend >= 1.0:
		pattern = _sea_pattern(point, motion_rows[SEA_REGION * 4], seconds)
	else:
		var motion := motion_rows[region * 4]
		var stock := bool(_material.get_shader_parameter("ember_scatter_stock_optics"))
		if stock and region == LAKE_REGION:
			pattern = _standing_pattern(point, motion, seconds, 2.7)
		else:
			pattern = _wave_pattern(point, motion, seconds)
			if stock and (region == RIVERS_REGION or region >= 5) and depth > 0.10:
				var field := course_at(point)
				var coverage := Vector2(field.b, field.a).length()
				if coverage > 0.015:
					var station := field.g / coverage
					var lake_mix := _course_lake_mix(point, station)
					var current := _watercourse_swell(point, station, seconds,
						motion_rows[RIVERS_REGION * 4], motion.x, motion_rows[RIVERS_REGION * 4 + 1].w)
					current *= smoothstep(0.10, 0.70, depth) * smoothstep(0.015, 0.26, coverage)
					var lake := 0.0
					if lake_mix > 0.0:
						lake = _standing_pattern(point, motion_rows[LAKE_REGION * 4], seconds, 2.7) * depth_gain
					course = lerpf(current, lake, lake_mix) * (1.0 - sea_blend)
					# The vertex shader fades the original displacement at the inlet.
					base_gain = 1.0 - lake_mix * (1.0 - sea_blend)
		if sea_blend > 0.0:
			pattern = lerpf(pattern, _sea_pattern(point, motion_rows[SEA_REGION * 4], seconds), sea_blend)
	var amplitude := float(_material.get_shader_parameter("wave_height_scale")) * lerpf(0.14, 0.87, marine)
	var fade := 1.0 - smoothstep(23.0, 53.0, camera.distance_to(point)) * marine
	return (pattern * depth_gain * base_gain + course) * amplitude * fade


func course_at(point: Vector2) -> Color:
	if _course_field == null:
		var texture: Texture2D = _material.get_shader_parameter("ember_river_optics_mask")
		if texture == null: return Color(0.0, 0.0, 0.0, 0.0)
		_course_field = texture.get_image()
	if _course_field == null or _course_field.is_empty(): return Color(0.0, 0.0, 0.0, 0.0)
	var last := _course_field.get_size() - Vector2i.ONE
	var cell_at := ((point - _grid_origin) / _cell).clamp(Vector2.ZERO, Vector2(last))
	var lo := Vector2i(cell_at.floor())
	var hi := (lo + Vector2i.ONE).min(last)
	var mix_at := cell_at - Vector2(lo)
	var top := _course_field.get_pixel(lo.x, lo.y).lerp(_course_field.get_pixel(hi.x, lo.y), mix_at.x)
	var bottom := _course_field.get_pixel(lo.x, hi.y).lerp(_course_field.get_pixel(hi.x, hi.y), mix_at.x)
	return top.lerp(bottom, mix_at.y)


func _course_lake_mix(point: Vector2, station: float) -> float:
	var lake: Vector4 = _material.get_shader_parameter("ember_lake_bounds")
	if lake.z <= lake.x or lake.w <= lake.y: return 0.0
	var distance := maxf(maxf(lake.x - point.x, point.x - lake.z), maxf(lake.y - point.y, point.y - lake.w))
	return (1.0 - smoothstep(0.0, 4.4, station)) * (1.0 - smoothstep(0.0, 4.4, distance))


func shore_lift(point: Vector2, reference_depth: float, rise: Vector2, signed_depth: float,
		region: int, model_time: float, cell: float) -> float:
	if not _material.get_shader_parameter("ember_scatter_stock_optics"):
		return 0.0
	if _material.get_shader_parameter("ember_water_diagnostic") != 0:
		return 0.0
	var rows: PackedVector4Array = _material.get_shader_parameter("ember_region_motion")
	if region * 4 >= rows.size():
		return 0.0
	var motion := rows[region * 4]
	var pinned: Variant = _material.get_shader_parameter("ember_river_probe_time")
	var clock := float(pinned) if pinned is float and pinned >= 0.0 else model_time
	var lake := region == 4
	var bank := smoothstep(-0.49, -0.07, reference_depth) * (1.0 - smoothstep(0.38, 1.27, reference_depth))
	var exposure := (1.0 - smoothstep(0.28, 0.86, absf(reference_depth))) * (1.0 - smoothstep(0.24, 0.68, rise.length()))
	var support := lerpf(0.65, 1.0, smoothstep(-0.25, -0.02, signed_depth))
	# Keep the flotation query on the same small shore excursion as ember_swash().
	var grade := rise.length() / maxf(2.0 * cell, 0.1)
	var heading := _ocean_heading(motion)
	var uphill := rise / maxf(rise.length(), 0.001)
	var known_bank := smoothstep(0.04, 0.19, grade)
	var direction := heading.lerp(uphill, known_bank)
	var shoreward := uphill if direction.length() < 0.03 else direction.normalized()
	var exposed := smoothstep(-0.29, 0.73, heading.dot(uphill))
	bank *= lerpf(1.0, lerpf(0.71 if lake else 0.34, 1.0, exposed), known_bank)
	var distance := clampf(reference_depth / maxf(grade, 0.16), -2.0, 7.0)
	var boundary := point + shoreward * distance
	var side := boundary.dot(Vector2(-heading.y, heading.x))
	var k := TAU / (8.4 * maxf(motion.y, 0.5)) * (1.45 if lake else 1.0)
	var omega := 0.73 * sqrt(9.81 * k) * motion.w
	var bend := 0.60 * sin(side * 0.27 + clock * 0.14) + 0.22 * sin(boundary.dot(heading) * 0.19 - clock * 0.19)
	if not lake:
		bend += 0.29 * sin(side * 1.16 + sin(side * 0.43) - clock * 0.32) \
			+ 0.14 * sin(side * 2.37 + boundary.dot(heading) * 0.31 + clock * 0.16)
	var crowd := 1.13 + 0.33 * (1.0 - smoothstep(0.0, 3.2, distance))
	var phase := k * (boundary.dot(heading) - distance * crowd) - clock * omega + bend
	var crossing := phase * 1.62 + side * 0.32 + 1.2
	var swell := 0.83 * sin(phase) + 0.17 * sin(crossing)
	var groups := 0.68 + 0.32 * sin(side * 0.19 - clock * 0.41 + 0.4)
	if not lake: groups *= 0.84 + 0.16 * sin(side * 0.78 + sin(side * 0.21))
	return swell * (0.075 if lake else 0.213) * sqrt(motion.x) * bank * exposure * support * groups


func _ocean_heading(motion: Vector4) -> Vector2:
	var wind: Vector2 = _material.get_shader_parameter("wave_move_direction_a")
	return (wind.rotated(motion.z) + Vector2(0.0001, 0.0)).normalized()


func _sea_pattern(point: Vector2, motion: Vector4, clock: float) -> float:
	if not _material.get_shader_parameter("ember_scatter_stock_optics"):
		return _wave_pattern(point, motion, clock)
	return _standing_pattern(point, motion, clock, 4.7)


func _watercourse_swell(point: Vector2, station: float, clock: float,
		shared_motion: Vector4, height: float, flow_speed: float) -> float:
	var lateral := 0.68 * sin(point.dot(Vector2(0.34, 0.23)) + 1.2) + 0.58 * sin(point.dot(Vector2(-0.21, 0.31)))
	var length_scale := maxf(shared_motion.y, 0.5)
	var scale := Vector2(1.0, 1.18) / (4.5 * length_scale)
	var travel := clock * 2.15 * shared_motion.w * flow_speed
	var lattice := Vector2(station - travel, lateral) * scale
	var clock_local := clock * 0.36 * shared_motion.w / sqrt(length_scale)
	return _lattice_pattern(lattice, clock_local) * minf(1.65, 10.8 * height)


func _standing_pattern(point: Vector2, motion: Vector4, clock: float, spacing: float) -> float:
	var heading := _ocean_heading(motion)
	var length_scale := maxf(motion.y, 0.5)
	var scale := Vector2(1.0, 1.18) / (length_scale * spacing)
	var lattice := Vector2(point.dot(heading), point.dot(Vector2(-heading.y, heading.x))) * scale
	return _lattice_pattern(lattice, clock * motion.w / sqrt(length_scale)) * motion.x


func _lattice_pattern(lattice: Vector2, clock: float) -> float:
	# Match the fixed spatial bend in ember_standing_wave().
	var phase_a := lattice.dot(Vector2(0.82, 1.77)) + 1.1
	var phase_b := lattice.dot(Vector2(-1.51, 0.63)) + 2.4
	var local := lattice + Vector2(0.38, -0.21) * sin(phase_a) + Vector2(0.19, 0.35) * sin(phase_b)
	const SKEW := 0.3660254
	const UNSKEW := 0.2113249
	var cell := Vector2i((local + Vector2.ONE * (local.x + local.y) * SKEW).floor())
	var at := local - Vector2(cell) + Vector2.ONE * (cell.x + cell.y) * UNSKEW
	var middle := Vector2i.RIGHT if at.x >= at.y else Vector2i.DOWN
	var height := _standing_patch(cell, at, clock)
	height += _standing_patch(cell + middle, at - Vector2(middle) + Vector2.ONE * UNSKEW, clock)
	height += _standing_patch(cell + Vector2i.ONE, at - Vector2.ONE * (1.0 - 2.0 * UNSKEW), clock)
	return height


func _standing_patch(cell: Vector2i, offset: Vector2, clock: float) -> float:
	# Keep the unsigned 32-bit results in sync with ember_standing_seed().
	var seed := ((cell.x * 0x27d4eb2d) ^ (cell.y * 0x165667b1)) & UINT_MASK
	seed = ((seed ^ (seed >> 16)) * 0x7feb352d) & UINT_MASK
	seed = ((seed ^ (seed >> 15)) * 0x45d9f3b) & UINT_MASK
	seed ^= seed >> 16
	var jitter := Vector2(seed & 255, (seed >> 8) & 255) / 255.0
	var delta := offset - (jitter - Vector2.ONE * 0.5) * 0.09
	var radius := lerpf(0.52, 0.63, float((seed >> 16) & 15) / 15.0)
	var support := maxf(0.0, 1.0 - delta.length_squared() / (radius * radius))
	var rhythm := lerpf(1.63, 2.73, float((seed >> 20) & 15) / 15.0)
	var phase := float(seed >> 24) * (TAU / 256.0)
	return 0.48 * sin(clock * rhythm + phase) * support * support * support


func _wave_pattern(point: Vector2, motion: Vector4, seconds: float) -> float:
	var ua := _wave_uv(point, &"a", motion, seconds)
	var ub := _wave_uv(point, &"b", motion, seconds)
	return ((_repeat_linear(_images[0], ua) + _repeat_linear(_images[1], ub)) * 0.5 - 0.5) * motion.x


func _read_images() -> bool:
	var a: Texture2D = _material.get_shader_parameter("wave_a")
	var b: Texture2D = _material.get_shader_parameter("wave_b")
	if a == null or b == null: return false
	var image_a := a.get_image()
	var image_b := b.get_image()
	if image_a == null or image_b == null or image_a.is_empty() or image_b.is_empty(): return false
	_images.assign([image_a, image_b])
	return true


func _wave_uv(point: Vector2, band: StringName, motion: Vector4, seconds: float) -> Vector2:
	var scale := float(_material.get_shader_parameter("wave_noise_scale_" + band))
	var speed := float(_material.get_shader_parameter("wave_time_scale_" + band))
	var direction: Vector2 = _material.get_shader_parameter("wave_move_direction_" + band)
	return point / maxf(scale * motion.y, 0.001) + direction.rotated(motion.z) * seconds * speed * motion.w


func _repeat_linear(image: Image, uv: Vector2) -> float:
	var size := image.get_size()
	var texel := uv * Vector2(size) - Vector2.ONE * 0.5
	var base := Vector2i(texel.floor())
	var ratio := texel - Vector2(base)
	var x0 := posmod(base.x, size.x)
	var x1 := posmod(base.x + 1, size.x)
	var y0 := posmod(base.y, size.y)
	var y1 := posmod(base.y + 1, size.y)
	var row_0 := lerpf(image.get_pixel(x0, y0).g, image.get_pixel(x1, y0).g, ratio.x)
	var row_1 := lerpf(image.get_pixel(x0, y1).g, image.get_pixel(x1, y1).g, ratio.x)
	return lerpf(row_0, row_1, ratio.y)
