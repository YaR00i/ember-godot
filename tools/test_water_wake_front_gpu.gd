extends SceneTree
## Forward+ regression for the real foot and hull shader at deterministic world points.

const FIELD_M := 8.0
const SIZE := 192
var _viewport := SubViewport.new()
var _material := ShaderMaterial.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\n" + FileAccess.get_file_as_string(
		"res://world_look/ember_step_ripples.gdshaderinc") + """
uniform float age;
void fragment() {
	vec4 wave = ember_step_wave((UV - 0.5) * 8.0, age);
	COLOR = vec4(length(wave.xy), wave.z, wave.w, 1.0);
}
"""
	_material.shader = shader
	_viewport.size = Vector2i(SIZE, SIZE)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var rect := ColorRect.new()
	rect.size = Vector2.ONE * SIZE
	rect.material = _material
	_viewport.add_child(rect)
	_material.set_shader_parameter(&"ember_step_area", Vector4(-4, -4, 4, 4))
	_material.set_shader_parameter(&"ember_step_count", 1)
	var marks := PackedVector4Array()
	var headings := PackedVector2Array()
	marks.resize(8)
	headings.resize(8)
	marks[0] = Vector4(0, 0, 0.36, 0.80)
	headings[0] = Vector2.RIGHT
	_material.set_shader_parameter(&"ember_step_marks", marks)
	_material.set_shader_parameter(&"ember_step_heading", headings)

	var errors: Array[String] = []
	var bow := await _frame(Vector4(0, 0, 0, -0.8), 0.18)
	var bow_strength := _peak(bow, Rect2(0.08, -0.11, 0.52, 0.22), 1)
	if bow_strength < 0.14:
		errors.append("a moving hull has no close bow foam at the surface contact")
	var stopped := await _frame(Vector4(0, 0, 0, -0.8), 2.50)
	if _peak(stopped, Rect2(-3, -3, 6, 6), 1) > 0.01:
		errors.append("a stopped hull leaves persistent foam")

	var foot := await _frame(Vector4(0, 0, 0, 1.15), 0.43)
	var current := await _frame(Vector4(1, 0, 0, 1.15), 0.43)
	var still_center := _slope_centroid(foot)
	var downstream := _slope_centroid(current) - still_center
	if _peak(foot, Rect2(-1, -1, 2, 2), 0) < 0.14 or absf(downstream - 0.43) > 0.06:
		errors.append("the foot wave no longer expands or travels downstream")
	var faded := await _frame(Vector4(0, 0, 0, 1.15), 1.28)
	if _peak(faded, Rect2(-3, -3, 6, 6), 1) > 0.01:
		errors.append("a stationary foot leaves persistent foam")
	print("WATER_WAKE_FRONT bow=", bow_strength, " foot_drift_m=", downstream, " failures=", errors)
	_viewport.free()
	quit(0 if errors.is_empty() else 1)


func _frame(motion: Vector4, age: float) -> Image:
	var motions := PackedVector4Array()
	motions.resize(8)
	motions[0] = motion
	_material.set_shader_parameter(&"ember_step_motion", motions)
	_material.set_shader_parameter(&"age", age)
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _peak(image: Image, area: Rect2, channel: int) -> float:
	var first := Vector2i((area.position / FIELD_M + Vector2.ONE * 0.5) * SIZE)
	var last := Vector2i((area.end / FIELD_M + Vector2.ONE * 0.5) * SIZE)
	var peak := 0.0
	for y in range(first.y, last.y):
		for x in range(first.x, last.x):
			peak = maxf(peak, image.get_pixel(x, y)[channel])
	return peak


func _slope_centroid(image: Image) -> float:
	var weighted := 0.0
	var mass := 0.0
	for y in SIZE:
		for x in SIZE:
			var strength := image.get_pixel(x, y).r
			weighted += ((x + 0.5) * FIELD_M / SIZE - FIELD_M * 0.5) * strength
			mass += strength
	return weighted / maxf(mass, 0.0001)
