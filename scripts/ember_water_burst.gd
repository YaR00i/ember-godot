extends MeshInstance3D
## Short surface contacts draw a crown, airborne droplets and foam over the same water sample.

const MAX_BURSTS := 4
const LIFETIME := 0.82
const CROWN_SIDES := 14
const FOAM_COLOR := Color(0.94, 0.99, 0.94)
const WATER_COLOR := Color(0.60, 0.86, 0.87)

var _surface: Node3D
var _geometry := ImmediateMesh.new()
var _bursts: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_surface = get_parent() as Node3D
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.render_priority = 8
	look.vertex_color_use_as_albedo = true
	material_override = look
	mesh = _geometry
	_rng.randomize()
	set_process(false)


func burst(at: Vector3, direction: Vector3, size: float, intensity: float, flow: Vector2) -> void:
	if _bursts.size() >= MAX_BURSTS: _bursts.pop_front()
	var axis := direction.slide(Vector3.UP).normalized()
	var sparks: Array[Vector4] = []
	var angle := _rng.randf_range(0.0, TAU)
	for i in (12 if intensity > 0.6 else 5):
		var bearing := angle + TAU * float(i) / (12.0 if intensity > 0.6 else 5.0) + _rng.randf_range(-0.15, 0.15)
		sparks.append(Vector4(cos(bearing), sin(bearing), _rng.randf_range(0.66, 1.21), _rng.randf_range(0.65, 1.1)))
	_bursts.append({"at": at, "axis": axis, "size": size, "intensity": intensity, "age": 0.0,
		"angle": angle, "sparks": sparks, "flow": Vector3(flow.x, 0, flow.y)})
	set_process(true)


func _process(dt: float) -> void:
	_geometry.clear_surfaces()
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i].age += dt
		if _bursts[i].age >= LIFETIME: _bursts.remove_at(i)
	if _bursts.is_empty():
		set_process(false)
		return
	_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for spray in _bursts: _draw_burst(spray)
	_geometry.surface_end()


func _draw_burst(spray: Dictionary) -> void:
	var age: float = spray.age
	var radius: float = spray.size
	var direction: Vector3 = spray.axis
	var origin: Vector3 = spray.at
	origin += (spray.flow as Vector3).limit_length(2.0) * age * 0.37
	var level: Vector4 = _surface.sample_visible_flotation(Vector2(origin.x, origin.z))
	if is_finite(level.x): origin.y = level.x
	origin.y += 0.038
	var fade := smoothstep(LIFETIME, 0.19, age)
	var intensity: float = spray.intensity
	var offset := direction * radius * (0.20 + age * 0.68)
	var spread := radius * lerpf(0.57, 1.78, smoothstep(0.0, LIFETIME, age))
	var phase: float = spray.angle
	_draw_foam(origin + offset * 0.5, spread, phase, fade * intensity)
	if age < 0.39:
		var rise := sin(PI * clampf(age / 0.39, 0.0, 1.0))
		_draw_crown(origin + offset, spread, radius * rise * intensity, phase, fade * intensity)
	for dart: Vector4 in spray.sparks:
		var outward := Vector3(dart.x, 0.0, dart.y)
		var vertical := (radius * 4.1 + intensity * 1.25) * dart.z * age - 4.85 * age * age
		if vertical <= 0.0: continue
		var point := origin + outward * radius * (0.30 + age * 3.1 * dart.w) + offset + Vector3.UP * vertical
		_draw_drop(point, radius * 0.091 * dart.w, fade * intensity)


func _draw_foam(at: Vector3, spread: float, phase: float, opacity: float) -> void:
	for i in CROWN_SIDES:
		if i % 4 == 2 or i % 7 == 4: continue
		var angle := phase + TAU * float(i) / CROWN_SIDES
		var finish := angle + TAU * 0.84 / CROWN_SIDES
		var r := spread * (0.88 + 0.13 * sin(float(i) * 2.4 + phase))
		var a := at + _radial(angle) * r
		var b := at + _radial(finish) * r * 0.95
		var inner_radius := r * (0.56 + 0.12 * cos(float(i)))
		var inside := at + _radial(angle + 0.038) * inner_radius
		var inner_end := at + _radial(finish - 0.031) * inner_radius * 0.98
		var edge := Color(FOAM_COLOR, opacity * 0.14)
		var foam := Color(FOAM_COLOR, opacity * 0.89)
		_triangle(a, b, inside, edge, edge, foam)
		_triangle(b, inner_end, inside, edge, foam, foam)


func _draw_crown(at: Vector3, spread: float, height: float, phase: float, opacity: float) -> void:
	var water := Color(WATER_COLOR, opacity * 0.46)
	var crest := Color(FOAM_COLOR, opacity * 0.95)
	for i in CROWN_SIDES:
		if i % 4 == 2: continue
		var angle := phase + TAU * float(i) / CROWN_SIDES
		var finish := angle + TAU * 0.9 / CROWN_SIDES
		var a := at + _radial(angle) * spread * 0.43
		var b := at + _radial(finish) * spread * 0.43
		var collar := at + _radial((angle + finish) * 0.5) * spread * 0.72 + Vector3.UP * height * 0.33
		var peak := collar + Vector3.UP * height * (0.31 + 0.24 * sin(float(i) * 2.3 + phase))
		var curve := (b - a).normalized() * spread * 0.11
		var upper_a := peak - curve - Vector3.UP * height * 0.12
		var upper_b := peak + curve - Vector3.UP * height * 0.15
		_triangle(a, b, upper_a, water, water, crest)
		_triangle(b, upper_b, upper_a, water, crest, crest)
		_triangle(upper_a, upper_b, peak, crest, crest, Color(FOAM_COLOR, opacity * 0.74))


func _draw_drop(at: Vector3, size: float, opacity: float) -> void:
	var top := at + Vector3.UP * size * 1.55
	var bottom := at - Vector3.UP * size * 0.75
	var color := Color(FOAM_COLOR, opacity * 0.91)
	var shadow := Color(WATER_COLOR, opacity * 0.54)
	for i in 6:
		var a := at + _radial(float(i) * TAU / 6.0) * size
		var b := at + _radial(float(i + 1) * TAU / 6.0) * size
		_triangle(a, b, top, shadow, shadow, color)
		_triangle(b, a, bottom, shadow, shadow, shadow)


func _radial(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func _triangle(a: Vector3, b: Vector3, c: Vector3, color_a: Color, color_b: Color, color_c: Color) -> void:
	_geometry.surface_set_color(color_a)
	_geometry.surface_add_vertex(a)
	_geometry.surface_set_color(color_b)
	_geometry.surface_add_vertex(b)
	_geometry.surface_set_color(color_c)
	_geometry.surface_add_vertex(c)
