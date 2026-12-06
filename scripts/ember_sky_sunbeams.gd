@tool
extends Node3D
## The sky and the fog project the same cloud field in world space.
const CLOUDS := preload("res://shaders/ember_day_clouds.gdshader")
const SUNLIGHT := preload("res://shaders/ember_cloud_sunlight.gdshader")
const SHADOWS := preload("res://shaders/ember_cloud_shadows.gdshader")
const WIND := Vector2(0.894427, 0.447214)

var _sun: DirectionalLight3D
var _sky: MeshInstance3D
var _shafts: FogVolume
var _shadow: MeshInstance3D
var _sky_material: ShaderMaterial
var _fog_material: ShaderMaterial
var _shadow_material: ShaderMaterial
var _water_material: ShaderMaterial
var _visible := false
var _shaft_strength := 0.0
var _shadow_strength := 0.0
var _speed := 0.0
var _offset := Vector2.ZERO
var _last_direction := Vector3.ZERO
var _last_color := Color.BLACK
var _last_energy := -1.0
var _night_blend := 0.0


func configure(sun: DirectionalLight3D, anchor: Vector3, unit: float, enabled: bool, cover: float,
		speed: float, strength: float, density: float, shadow_strength: float) -> void:
	_sun = sun
	_visible = enabled and is_instance_valid(sun)
	_shaft_strength = strength
	_shadow_strength = shadow_strength
	_speed = speed
	set_process(_visible)
	if _sky == null:
		_sky = _create_quad("Clouds", CLOUDS, Material.RENDER_PRIORITY_MIN)
		_sky_material = _sky.material_override as ShaderMaterial
	if _shadow == null and _visible and shadow_strength > 0.0:
		_shadow = _create_quad("CloudShadows", SHADOWS, Material.RENDER_PRIORITY_MIN + 1)
		_shadow_material = _shadow.material_override as ShaderMaterial
	if _fog_material == null and strength > 0.0 and _visible:
		_create_fog()
	for material: ShaderMaterial in [_sky_material, _fog_material, _shadow_material]:
		if material == null: continue
		material.set_shader_parameter("cloud_origin", anchor)
		material.set_shader_parameter("cloud_unit", unit)
		material.set_shader_parameter("cloud_cover", cover)
		material.set_shader_parameter("cloud_offset", _offset)
	if _fog_material != null:
		_fog_material.set_shader_parameter("shaft_strength", strength * 1.8)
		_fog_material.set_shader_parameter("shaft_density", density / unit)
	if _shadow_material != null:
		_shadow_material.set_shader_parameter("cloud_shadow_strength", shadow_strength)
	_update_sun()


func set_colors(highlight: Color, shade: Color, fog_tint: Color, profile: int) -> void:
	_sky_material.set_shader_parameter("cloud_highlight", highlight)
	_sky_material.set_shader_parameter("cloud_shade", shade)
	if _fog_material != null:
		_fog_material.set_shader_parameter("fog_tint", fog_tint)
	var light_profile := profile if profile >= 0 else 1
	blend_light_profiles(light_profile, light_profile, 0.0)


func blend_light_profiles(from: int, to: int, weight: float) -> void:
	var start_grade: Array = EmberLights.CLOUD_LIGHT_GRADES[from]
	var end_grade: Array = EmberLights.CLOUD_LIGHT_GRADES[to]
	var highlight: Vector3 = start_grade[0]
	var shade: Vector3 = start_grade[1]
	_sky_material.set_shader_parameter("cloud_highlight_grade", highlight.lerp(end_grade[0], weight))
	_sky_material.set_shader_parameter("cloud_shade_grade", shade.lerp(end_grade[1], weight))
	_night_blend = lerpf(float(from == EmberLights.NIGHT_LIGHT), float(to == EmberLights.NIGHT_LIGHT), weight)
	_update_sun()
	_sync_water_sky()


func bind_water_material(material: ShaderMaterial) -> void:
	_water_material = material
	_sync_water_sky()


func _sync_water_sky() -> void:
	if _water_material == null or _sky_material == null: return
	for parameter: StringName in [&"cloud_origin", &"cloud_unit", &"cloud_cover", &"cloud_offset",
			&"cloud_sun_direction", &"cloud_sun_tint", &"cloud_daylight", &"cloud_highlight",
			&"cloud_shade", &"cloud_highlight_grade", &"cloud_shade_grade"]:
		_water_material.set_shader_parameter(parameter, _sky_material.get_shader_parameter(parameter))
	_water_material.set_shader_parameter("water_cloud_active", _sky.visible)


func _create_quad(node_name: String, shader: Shader, priority: int) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var pass_mesh := MeshInstance3D.new()
	pass_mesh.name = node_name
	pass_mesh.mesh = quad
	pass_mesh.material_override = material
	pass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pass_mesh.extra_cull_margin = 16384.0
	add_child(pass_mesh)
	return pass_mesh


func _create_fog() -> void:
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = SUNLIGHT
	_shafts = FogVolume.new()
	_shafts.name = "CloudSunlight"
	_shafts.shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD
	_shafts.material = _fog_material
	add_child(_shafts)


func _process(delta: float) -> void:
	if not is_instance_valid(_sun):
		_visible = false
		_update_sun()
		set_process(false)
		return
	if _speed > 0.0:
		_offset += WIND * (_speed * delta)
		_sky_material.set_shader_parameter("cloud_offset", _offset)
		if _water_material != null:
			_water_material.set_shader_parameter("cloud_offset", _offset)
		if _shafts != null and _shafts.visible:
			_fog_material.set_shader_parameter("cloud_offset", _offset)
		if _shadow != null and _shadow.visible:
			_shadow_material.set_shader_parameter("cloud_offset", _offset)
	var energy := _sun.light_energy if _sun.is_visible_in_tree() else 0.0
	if _sun.global_basis.z != _last_direction or _sun.light_color != _last_color or energy != _last_energy:
		_update_sun()
		_sync_water_sky()


func _update_sun() -> void:
	var daylight := 0.0
	if _visible:
		_last_direction = _sun.global_basis.z
		_last_color = _sun.light_color
		_last_energy = _sun.light_energy if _sun.is_visible_in_tree() else 0.0
		daylight = smoothstep(0.03, 0.22, _last_direction.normalized().y) * smoothstep(0.0, 0.3, _last_energy)
	var sky_opacity := lerpf(daylight, 0.82, _night_blend) if _visible else 0.0
	daylight *= lerpf(1.0, 0.42, _night_blend)
	_sky.visible = sky_opacity > 0.0
	if _shadow != null:
		_shadow.visible = daylight > 0.0 and _shadow_strength > 0.0
		if _shadow.visible:
			_shadow_material.set_shader_parameter("cloud_offset", _offset)
	if _shafts != null:
		_shafts.visible = daylight > 0.0 and _shaft_strength > 0.0
		if _shafts.visible:
			_fog_material.set_shader_parameter("cloud_offset", _offset)
	for material: ShaderMaterial in [_sky_material, _fog_material, _shadow_material]:
		if material == null: continue
		material.set_shader_parameter("cloud_sun_direction", _last_direction.normalized())
		material.set_shader_parameter("cloud_sun_tint", Vector3(_last_color.r, _last_color.g, _last_color.b))
		material.set_shader_parameter("cloud_daylight", sky_opacity if material == _sky_material else daylight)
