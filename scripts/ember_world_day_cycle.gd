@tool
extends Node
## The map's clock drives its existing light, sky and environment.
signal updated

const NIGHT := EmberLights.NIGHT_LIGHT
const PALETTE_KEYS := [
	Vector2(0.0, NIGHT), Vector2(4.4, NIGHT), Vector2(6.7, 3), Vector2(9.4, 1),
	Vector2(15.1, 1), Vector2(17.7, 0), Vector2(19.8, NIGHT), Vector2(24.0, NIGHT),
]
const SKY_COLORS := [&"sky_horizon_color", &"sky_top_color", &"ground_horizon_color", &"ground_bottom_color"]

var hour := 12.0
var minutes_per_day := 6.0
var path_rotation := -32.0
var noon_elevation := 64.0
var solar_elevation := 0.0
var active := false
var running := false

var _map: EmberMapLoader
var _world: WorldEnvironment
var _light: DirectionalLight3D
var _sky_material: ProceduralSkyMaterial
var _previous_environment: Environment
var _previous_basis: Basis
var _previous_color: Color
var _previous_energy: float
var _clock := 0.0


func setup(map: EmberMapLoader) -> void:
	_map = map
	_world = map.world_environment_node()
	_light = map.world_sun_node()
	_map.world_light_will_change.connect(stop)
	set_process(false)


func seek(value: float) -> void:
	hour = fposmod(value, 24.0)
	if not is_instance_valid(_world) or _world.environment == null or not is_instance_valid(_light): return
	if not active:
		_previous_environment = _world.environment
		_previous_basis = _light.global_basis
		_previous_color = _light.light_color
		_previous_energy = _light.light_energy
		var environment: Environment = _previous_environment.duplicate()
		var sky := Sky.new()
		sky.process_mode = Sky.PROCESS_MODE_REALTIME
		sky.radiance_size = Sky.RADIANCE_SIZE_256
		var daytime_sky := EmberLights.world_light_sky(1).sky_material as ProceduralSkyMaterial
		_sky_material = daytime_sky.duplicate() as ProceduralSkyMaterial
		sky.sky_material = _sky_material
		environment.sky = sky
		environment.background_mode = Environment.BG_SKY
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_sky_contribution = 0.0
		_world.environment = environment
		active = true
	refresh()


func play(enabled: bool) -> void:
	running = enabled
	if running and not active: seek(hour)
	_clock = 0.0
	set_process(running)
	updated.emit()


func stop() -> void:
	if not active: return
	running = false
	active = false
	set_process(false)
	if is_instance_valid(_world) and is_instance_valid(_light) and is_instance_valid(_map):
		_world.environment = _previous_environment
		_light.global_basis = _previous_basis
		_light.light_color = _previous_color
		_light.light_energy = _previous_energy
		_map.apply_authored_atmosphere()
		_map.world_light_changed.emit()
	_previous_environment = null
	updated.emit()


func refresh() -> void:
	if not active: return
	var phase := (hour - 6.0) * TAU / 24.0
	var altitude := deg_to_rad(noon_elevation)
	var path := Basis(Vector3.UP, deg_to_rad(path_rotation))
	var solar_direction := path * Vector3(cos(phase), sin(phase) * sin(altitude), sin(phase) * cos(altitude))
	solar_elevation = rad_to_deg(asin(clampf(solar_direction.y, -1.0, 1.0)))
	var moon := solar_elevation < -6.0
	var direction := -solar_direction if moon else solar_direction
	_light.global_basis = Basis.looking_at(-direction, Vector3.UP)

	var key := 1
	while hour > PALETTE_KEYS[key].x: key += 1
	var before: Vector2 = PALETTE_KEYS[key - 1]
	var after: Vector2 = PALETTE_KEYS[key]
	var weight := smoothstep(before.x, after.x, hour)
	var from := int(before.y)
	var to := int(after.y)
	var from_preset: Dictionary = EmberLights.MATERIAL_LIGHT_PRESETS[from]
	var to_preset: Dictionary = EmberLights.MATERIAL_LIGHT_PRESETS[to]
	var key_energy := lerpf(from_preset.sun_energy, to_preset.sun_energy, weight)
	var twilight := smoothstep(-1.0, 13.0, solar_elevation)
	var moon_rise := smoothstep(6.0, 25.0, -solar_elevation)
	_light.light_energy = EmberLights.MATERIAL_LIGHT_PRESETS[NIGHT].sun_energy * moon_rise if moon else key_energy * twilight
	_light.light_color = _blend_color(from_preset.sun_color, to_preset.sun_color, weight)

	var from_sky := EmberLights.world_light_sky(from).sky_material as ProceduralSkyMaterial
	var to_sky := EmberLights.world_light_sky(to).sky_material as ProceduralSkyMaterial
	for property: StringName in SKY_COLORS:
		_sky_material.set(property, _blend_color(from_sky.get(property), to_sky.get(property), weight))
	_sky_material.sun_angle_max = lerpf(from_sky.sun_angle_max, to_sky.sun_angle_max, weight)
	var environment := _world.environment
	environment.ambient_light_color = _blend_color(from_preset.ambient_color, to_preset.ambient_color, weight)
	environment.ambient_light_energy = lerpf(from_preset.ambient_energy, to_preset.ambient_energy, weight)
	var night_weight := lerpf(float(from == NIGHT), float(to == NIGHT), weight)
	environment.fog_sky_affect = lerpf(_map.fog_sky_affect, minf(_map.fog_sky_affect, 0.08), night_weight)
	var clouds := _map.get_node_or_null("EmberSkySunbeams")
	if clouds != null:
		clouds.blend_light_profiles(from, to, weight)
	_map.world_light_changed.emit()
	updated.emit()


func _blend_color(from: Color, to: Color, weight: float) -> Color:
	return from.srgb_to_linear().lerp(to.srgb_to_linear(), weight).linear_to_srgb()


func _process(delta: float) -> void:
	hour = fposmod(hour + delta * 24.0 / (minutes_per_day * 60.0), 24.0)
	_clock += delta
	if _clock < 0.05: return
	_clock = 0.0
	refresh()


func _exit_tree() -> void:
	stop()
