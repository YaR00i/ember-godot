extends MeshInstance3D
## Optional colour and refraction when the study camera is below the water.

const Underwater := preload("res://world_look/ember_stylized_underwater.gdshader")

var _surface: ShaderMaterial
var _filter := ShaderMaterial.new()


func _init(surface: ShaderMaterial) -> void:
	_surface = surface
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_filter.shader = Underwater
	_filter.render_priority = 126
	material_override = _filter
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 4.0
	hide()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not _surface.get_shader_parameter("ember_stylized_water_study"):
		hide()
		return
	var point := camera.global_position
	var runoff := get_parent()
	var water: Vector4 = runoff.sample_visible_flotation(Vector2(point.x, point.z))
	var depth := water.x - point.y
	if not is_finite(depth) or depth <= 0.015 or depth >= water.w:
		hide()
		return
	global_position = point
	_filter.set_shader_parameter("camera_water_depth", depth)
	_filter.set_shader_parameter("water_tint", _surface.get_shader_parameter("color_deep"))
	show()
