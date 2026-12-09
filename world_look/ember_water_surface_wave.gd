extends RefCounted
## CPU query of the Nature vertex wave, using its live parameters and wave maps.
## The runoff solver still owns water volume, flow, shore conditions and contacts.

const SEA_REGION := 1

var _material: ShaderMaterial
var _images: Array[Image] = []


func _init(material: ShaderMaterial) -> void:
	_material = material


func displacement(point: Vector2, marine: float, depth: float, region: int, camera: Vector2,
		model_time: float) -> float:
	if _images.is_empty() and not _read_images(): return 0.0
	if _material.get_shader_parameter("ember_water_diagnostic") == 1: return 0.0
	var motion_rows: PackedVector4Array = _material.get_shader_parameter("ember_region_motion")
	if region * 4 >= motion_rows.size(): return 0.0
	var pinned: Variant = _material.get_shader_parameter("ember_river_probe_time")
	var seconds := float(pinned) if pinned is float and pinned >= 0.0 else model_time
	# Match surface_height() in island_water.gdshader.
	var sea_blend := smoothstep(0.55, 0.98, marine)
	var pattern: float
	if region == SEA_REGION or sea_blend >= 1.0:
		pattern = _wave_pattern(point, motion_rows[SEA_REGION * 4], seconds)
	else:
		pattern = _wave_pattern(point, motion_rows[region * 4], seconds)
		if sea_blend > 0.0:
			pattern = lerpf(pattern, _wave_pattern(point, motion_rows[SEA_REGION * 4], seconds), sea_blend)
	var amplitude := float(_material.get_shader_parameter("wave_height_scale")) * lerpf(0.14, 0.87, marine)
	var fade := 1.0 - smoothstep(23.0, 53.0, camera.distance_to(point)) * marine
	return pattern * amplitude * smoothstep(0.11, 0.95, depth) * fade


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
