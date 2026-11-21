class_name EmberLights
extends RefCounted
## OmniLight3D / DirectionalLight3D from Ember authored fields.
## Energy / fog follow JOI `threeLighting.ts` + `fogDensity.ts` so the night
## village is readable. Not a second schema.

const FOG_EXP2_DENSITY_AT_ONE := 0.02
const FOG_HAZE_AS_FOG := 0.28
const FOG_HAZE_DENSITY := 0.003
const TOON_SHADER: Shader = preload("res://shaders/ember_voxel_toon.gdshader")
const TOON_TRANSPARENT_SHADER: Shader = preload("res://shaders/ember_voxel_transparent.gdshader")
const SKY_SHADER: Shader = preload("res://shaders/ember_night_sky.gdshader")
## Layer 1 = world casters (terrain, props, player). Layer 2 = lamp ShadowBody
## so Omni cube maps do not eat their own host cage (fill stays on the street).
const SHADOW_LAYER_WORLD := 1
const SHADOW_LAYER_LAMP_HOST := 2
## Explicit stress ceiling. Production remains 8 until populated-scene retesting.
const MAX_OMNI_SHADOWS := 16
## UI metadata only; the existing DirectionalLight3D remains the saved owner.
const SUN_LOOK_VALUES := {
	"sun_azimuth": ["Поворот солнца", "_sun_azimuth", -180.0, 180.0, 1.0],
	"sun_elevation": ["Высота солнца", "_sun_elevation", -89.0, 89.0, 1.0],
	"sun_energy": ["Сила солнца", "light_energy", 0.0, 2.0, 0.01],
	"shadow_softness": ["Размер солнца / мягкость теней", "light_angular_distance", 0.0, 5.0, 0.1],
}

## Stable IDs shared by authored maps, the location tester and material studies.
const MAP_LIGHT := -1
const NIGHT_LIGHT := 2
const WORLD_LIGHT_ORDER := [3, 1, 0, 2]
const MATERIAL_LIGHT_PRESETS := [
	{"name":"Вечер","sun_color":Color(1,0.87,0.65),"sun_energy":1.3,"elevation":32.0,"azimuth":-122.0,"ambient_color":Color(0.58,0.67,0.85),"ambient_energy":0.45,"background_color":Color(0.22,0.27,0.25)},
	{"name":"День","sun_color":Color(1,0.98,0.94),"sun_energy":1.15,"elevation":62.0,"azimuth":-32.0,"ambient_color":Color(0.72,0.82,1),"ambient_energy":0.55,"background_color":Color(0.35,0.47,0.54)},
	{"name":"Ночь","sun_color":Color(0.56,0.68,1),"sun_energy":0.22,"elevation":38.0,"azimuth":35.0,"ambient_color":Color(0.36,0.46,0.72),"ambient_energy":0.16,"background_color":Color(0.035,0.05,0.085)},
	{"name":"Утро","sun_color":Color(1,0.90,0.75),"sun_energy":0.95,"elevation":22.0,"azimuth":58.0,"ambient_color":Color(0.66,0.77,1),"ambient_energy":0.48,"background_color":Color(0.38,0.52,0.67)},
]
const WORLD_LIGHT_SKIES: Array[Sky] = [
	preload("res://content/world_presets/sky_evening.tres"),
	preload("res://world_look/day_environment.tres").sky,
	preload("res://content/world_presets/sky_night.tres"),
	preload("res://content/world_presets/sky_morning.tres"),
]
const CLOUD_LIGHT_GRADES := [
	[Vector3(1.08, 0.59, 0.36), Vector3(0.79, 0.53, 0.70)],
	[Vector3.ONE, Vector3.ONE],
	[Vector3(0.031, 0.051, 0.102), Vector3(0.021, 0.037, 0.075)],
	[Vector3(1.05, 0.83, 0.69), Vector3(0.72, 0.90, 1.05)],
]

static func world_light_sky(index: int) -> Sky:
	return WORLD_LIGHT_SKIES[index]

static func apply_material_light_preset(sun: DirectionalLight3D, environment: Environment, index: int) -> void:
	if sun==null or environment==null or index<0 or index>=MATERIAL_LIGHT_PRESETS.size():return
	var preset: Dictionary=MATERIAL_LIGHT_PRESETS[index]
	sun.light_color=preset.sun_color;sun.light_energy=preset.sun_energy
	apply_sun_look_value(sun,"_sun_elevation",preset.elevation)
	environment.ambient_light_color=preset.ambient_color;environment.ambient_light_energy=preset.ambient_energy
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.background_color=preset.background_color

static func sun_look_value(sun: DirectionalLight3D, property: String) -> float:
	if property == "_sun_azimuth": return wrapf(sun.rotation_degrees.y, -180.0, 180.0)
	if property == "_sun_elevation": return -sun.rotation_degrees.x
	return float(sun.get(property))

static func apply_sun_look_value(sun: DirectionalLight3D, property: String, value: float) -> void:
	if property == "_sun_azimuth" or property == "_sun_elevation":
		var rotation := sun.rotation_degrees
		if property == "_sun_azimuth": rotation.y = value
		else: rotation.x = -value
		sun.rotation_degrees = rotation
	else: sun.set(property, value)

static func sun_look_snapshot(sun: DirectionalLight3D) -> Dictionary:
	var values := {}
	if sun == null: return values
	for key in SUN_LOOK_VALUES: values[key] = sun_look_value(sun, SUN_LOOK_VALUES[key][1])
	return values

## Weak, renderer-only overrides. No Node/Resource fields or saved scene state.
static var _diorama_environments: Dictionary = {}
static var _diorama_reentry: Dictionary = {}


static func apply_diorama_environment(environment: Environment, sun: DirectionalLight3D) -> void:
	if environment == null:
		return
	var key := environment.get_instance_id()
	_cancel_diorama_reentry(key)
	if sun == null or not sun.is_inside_tree():
		_write_diorama_ambient(environment,false)
		_diorama_environments.erase(key)
		_refresh_diorama_environments()
		return
	_diorama_environments[key] = {
		"environment": weakref(environment),
		"sun": weakref(sun) if sun != null else null,
		"signature": [],
	}
	_refresh_diorama_environments()
	# Inspector edits, visibility/energy changes and target removal restore the
	# authored ambient automatically. Detached targets use one-shot reentry;
	# no Save hooks, scene state or new nodes.
	if not _diorama_environments.is_empty() and not RenderingServer.frame_pre_draw.is_connected(_refresh_diorama_environments):
		RenderingServer.frame_pre_draw.connect(_refresh_diorama_environments)


static func _refresh_diorama_environments() -> void:
	for key in _diorama_reentry.keys():
		var pending: Dictionary = _diorama_reentry[key]
		if pending.environment.get_ref() == null or pending.sun.get_ref() == null:
			_cancel_diorama_reentry(key)
	for key in _diorama_environments.keys():
		var state: Dictionary = _diorama_environments[key]
		var environment := (state.environment as WeakRef).get_ref() as Environment
		var sun := (state.sun as WeakRef).get_ref() as DirectionalLight3D
		if environment == null:
			_diorama_environments.erase(key)
			continue
		if sun == null or not sun.is_inside_tree():
			_write_diorama_ambient(environment,false)
			if sun != null and not sun.is_queued_for_deletion():
				var callback := _resume_diorama_environment.bind(key)
				_diorama_reentry[key] = {"environment":weakref(environment),"sun":weakref(sun),"callback":callback}
				sun.tree_entered.connect(callback,CONNECT_ONE_SHOT)
			_diorama_environments.erase(key)
			continue
		var moon := sun.get_parent().get_node_or_null("Moon") as DirectionalLight3D
		var moon_active := moon != null and moon.is_visible_in_tree() and moon.light_energy > 0.0
		var active := sun.is_visible_in_tree() and not moon_active
		if active:
			active = (sun.light_energy > 0.0 and not sun.light_negative
				and sun.light_color.r > sun.light_color.b + 0.035
				and (-sun.global_basis.z).y < -0.15
				and environment.ambient_light_energy >= 0.08)
		var signature := [active,environment.ambient_light_color,environment.ambient_light_energy,
			environment.ambient_light_source,environment.ambient_light_sky_contribution,
			environment.reflected_light_source]
		if signature == state.signature:
			continue
		state.signature = signature
		_write_diorama_ambient(environment,active)
	if _diorama_environments.is_empty() and RenderingServer.frame_pre_draw.is_connected(_refresh_diorama_environments):
		RenderingServer.frame_pre_draw.disconnect(_refresh_diorama_environments)


static func _cancel_diorama_reentry(key: int) -> void:
	if not _diorama_reentry.has(key): return
	var pending: Dictionary = _diorama_reentry[key]
	var sun := (pending.sun as WeakRef).get_ref() as DirectionalLight3D
	if sun != null and sun.tree_entered.is_connected(pending.callback):
		sun.tree_entered.disconnect(pending.callback)
	_diorama_reentry.erase(key)


static func _resume_diorama_environment(key: int) -> void:
	if not _diorama_reentry.has(key): return
	var pending: Dictionary = _diorama_reentry[key]
	_diorama_reentry.erase(key)
	var environment := (pending.environment as WeakRef).get_ref() as Environment
	var sun := (pending.sun as WeakRef).get_ref() as DirectionalLight3D
	if environment != null and sun != null: apply_diorama_environment(environment,sun)


static func _write_diorama_ambient(environment: Environment, active: bool) -> void:
	var color := environment.ambient_light_color
	var energy := environment.ambient_light_energy
	if active:
		color = Color(color.r * 0.50,color.g * 0.85,color.b * 1.02,color.a)
		energy *= 0.8
	RenderingServer.environment_set_ambient_light(environment.get_rid(),color,
		environment.ambient_light_source as RenderingServer.EnvironmentAmbientSource,
		energy,environment.ambient_light_sky_contribution,
		environment.reflected_light_source as RenderingServer.EnvironmentReflectionSource)


static func fog_density(fog: float, haze := 0.0) -> float:
	var f := clampf(fog, 0.0, 1.0)
	var h := clampf(haze, 0.0, 1.0)
	var amt := minf(1.0, f + h * FOG_HAZE_AS_FOG)
	if amt <= 0.0 and h <= 0.0:
		return 0.0
	return amt * FOG_EXP2_DENSITY_AT_ONE + h * FOG_HAZE_DENSITY


static func night_ambient_energy(fill_intensity: float, ambient_alpha: float) -> float:
	var night := clampf(ambient_alpha, 0.0, 1.0)
	return maxf(0.012, (0.18 - night * 0.12) * fill_intensity * 0.28)


static func lamp_point_color(lamp_color: Color, face_color: Color) -> Color:
	return Color(
		lamp_color.r * 0.62 + face_color.r * 0.38,
		lamp_color.g * 0.62 + face_color.g * 0.38,
		lamp_color.b * 0.62 + face_color.b * 0.38,
	)


static func omni_energy(strength0: float, falloff: float, lamp_power: float, night: float) -> float:
	var s0 := clampf(strength0, 0.0, 1.0)
	var fo := clampf(falloff, 0.0, 1.0)
	var night_boost := 1.0 + clampf(night, 0.0, 1.0) * 0.55
	var joi := (7.0 + s0 * 16.0) * (0.7 + fo * 0.55) * maxf(0.35, lamp_power) * night_boost
	return maxf(6.0, joi * 0.92)


static func moon_energy(sun_intensity: float, fill_intensity: float, night: float, scale := 1.0) -> float:
	var n := clampf(night, 0.0, 1.0)
	return maxf(0.5, (1.05 + n * 0.35) * maxf(0.4, sun_intensity) * (0.45 + fill_intensity) * scale)


static func night_sun_energy(sun_intensity: float, fill_intensity: float, ambient_alpha: float) -> float:
	var night := clampf(ambient_alpha, 0.0, 1.0)
	return maxf(0.02, (2.55 - night * 0.45) * fill_intensity * maxf(0.0, sun_intensity))


static func make_sky_material(
	night: float,
	fog: float,
	fog_col: Color,
	moon_dir: Vector3,
	moon_col: Color,
	star_amount: float,
	moon_size: float,
	fog_mix: float,
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	var n := clampf(night, 0.0, 1.0)
	var zenith := Color(0.031, 0.039, 0.11).lerp(Color(0.43, 0.67, 0.9), 1.0 - n)
	var horizon := Color(0.071, 0.086, 0.188).lerp(Color(0.75, 0.82, 0.92), 1.0 - n)
	mat.set_shader_parameter("zenith_color", zenith)
	mat.set_shader_parameter("horizon_color", horizon)
	mat.set_shader_parameter("fog_color", fog_col)
	mat.set_shader_parameter("fog_mix", clampf(fog * 0.55 + fog_mix, 0.0, 0.7))
	mat.set_shader_parameter("moon_dir", moon_dir.normalized())
	mat.set_shader_parameter("moon_color", moon_col)
	mat.set_shader_parameter("moon_size", moon_size)
	mat.set_shader_parameter("stars", star_amount * n)
	return mat


static func voxel_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOON_SHADER
	mat.set_shader_parameter("toon_steps", 4)
	mat.set_shader_parameter("band_floor", 0.19)
	mat.set_shader_parameter("local_light_softness", 1.0)
	mat.set_shader_parameter("shadow_tint_strength", 0.42)
	mat.set_shader_parameter("shadow_tint", Color(0.48, 0.76, 0.82))
	mat.set_shader_parameter("band_softness", 0.065)
	return mat


static func voxel_transparent_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOON_TRANSPARENT_SHADER
	mat.render_priority = 1
	mat.set_shader_parameter("toon_steps", 4)
	mat.set_shader_parameter("band_floor", 0.19)
	mat.set_shader_parameter("local_light_softness", 1.0)
	mat.set_shader_parameter("shadow_tint_strength", 0.30)
	mat.set_shader_parameter("shadow_tint", Color(0.48, 0.76, 0.82))
	mat.set_shader_parameter("band_softness", 0.065)
	return mat


static func sun_direction(azimuth_deg: float, elevation_deg: float) -> Vector3:
	var az := deg_to_rad(azimuth_deg)
	var el := deg_to_rad(clampf(elevation_deg, 5.0, 85.0))
	var cos_el := cos(el)
	return Vector3(cos_el * cos(az), sin(el), cos_el * sin(az))


static func make_sun(
	azimuth_deg: float,
	elevation_deg: float,
	color: Color,
	intensity: float,
	cast_shadows := true,
) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "Moon"
	light.light_color = color
	light.light_energy = maxf(0.05, intensity)
	light.light_specular = 0.0
	light.light_angular_distance = 0.1
	light.shadow_enabled = cast_shadows
	tune_moon_shadows(light, 520.0)
	var dir := sun_direction(azimuth_deg, elevation_deg)
	# Detached nodes cannot look_at() in 4.x; -Z is the light direction.
	light.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), dir * 80.0)
	return light


static func make_omni(
	id: String,
	world: Vector3,
	color: Color,
	range_tiles: float,
	strength: float,
	cast_shadows: bool,
	tile_size: float,
	lamp_power := 1.0,
	night := 0.5,
	strength0 := 0.62,
	falloff := 0.42,
) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = id
	light.position = world
	light.light_color = color
	light.omni_range = maxf(tile_size, range_tiles * tile_size)
	light.light_energy = omni_energy(strength0, falloff, lamp_power, night) * (0.7 + clampf(strength, 0.0, 1.2) * 0.4)
	light.light_specular = 0.0
	light.omni_attenuation = 1.05
	light.shadow_enabled = cast_shadows
	if cast_shadows:
		tune_omni_shadows(light)
	return light


static func omni_casts_world_shadow(model_id: String) -> bool:
	return model_id.find("lantern") >= 0


static func tune_moon_shadows(
	light: DirectionalLight3D,
	max_distance: float,
	splits := 4,
	bias := 0.14,
	normal_bias := 2.4,
	blur := 1.35,
) -> void:
	light.shadow_bias = bias
	light.shadow_normal_bias = normal_bias
	light.shadow_blur = blur
	light.light_angular_distance = 1.6
	if splits <= 2:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		light.directional_shadow_split_1 = 0.1
	else:
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		light.directional_shadow_split_1 = 0.07
		light.directional_shadow_split_2 = 0.2
		light.directional_shadow_split_3 = 0.45
	light.directional_shadow_blend_splits = splits > 2
	light.directional_shadow_max_distance = maxf(80.0, max_distance)
	light.directional_shadow_fade_start = 0.82
	light.directional_shadow_pancake_size = 36.0


static func apply_shadow_atlas(dir_size: int, _lamp_size: int, dir_filter: int, lamp_filter: int) -> void:
	var ds := clampi(dir_size, 1024, 8192)
	if RenderingServer.has_method("directional_shadow_atlas_set_size"):
		RenderingServer.directional_shadow_atlas_set_size(ds, false)
	if RenderingServer.has_method("directional_soft_shadow_filter_set_quality"):
		RenderingServer.directional_soft_shadow_filter_set_quality(dir_filter)
	if RenderingServer.has_method("positional_soft_shadow_filter_set_quality"):
		RenderingServer.positional_soft_shadow_filter_set_quality(lamp_filter)


static func tune_omni_shadows(
	light: OmniLight3D,
	bias := 0.18,
	normal_bias := 1.8,
	blur := 0.25,
) -> void:
	light.shadow_bias = bias
	light.shadow_normal_bias = normal_bias
	light.shadow_blur = blur
	light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	light.shadow_caster_mask = SHADOW_LAYER_WORLD


static func hex_color(hex: String, fallback: Color = Color(1, 0.69, 0.34)) -> Color:
	var h := hex.strip_edges().trim_prefix("#")
	if h.length() == 3:
		h = "%s%s%s%s%s%s" % [h[0], h[0], h[1], h[1], h[2], h[2]]
	if h.length() < 6:
		return fallback
	return Color(
		h.substr(0, 2).hex_to_int() / 255.0,
		h.substr(2, 2).hex_to_int() / 255.0,
		h.substr(4, 2).hex_to_int() / 255.0,
	)


static func brightest_palette(pal: Array, fallback: Color) -> Color:
	var best := fallback
	var best_luma := fallback.r * 0.3 + fallback.g * 0.59 + fallback.b * 0.11
	for item in pal:
		var hex := str(item)
		if not hex.begins_with("#") or hex.length() < 7:
			continue
		var c := hex_color(hex, fallback)
		var luma := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
		if luma > best_luma:
			best_luma = luma
			best = c
	return best
