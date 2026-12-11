@tool
extends Node3D
## Derived water owned by ConnectedWater. The terrain and authored lake define its inputs.

signal seed_captured(water: PackedByteArray, flux: PackedByteArray, shore_ground: PackedByteArray)
signal surface_burst_emitted(at: Vector3, intensity: float)
signal wading_footprint_emitted(at: Vector3, foot: String, strength: float)

const WaterBurst := preload("res://scripts/ember_water_burst.gd")
const ShoreFoamTransport := preload("res://world_look/ember_shore_foam_transport.gd")
const SurfaceContacts := preload("res://scripts/ember_water_surface_contacts.gd")

const KERNEL_PATH := "res://world_look/ember_runoff_compute.glsl"
const LEGACY_GRID_SHADER := "res://world_look/ember_runoff_grid.gdshader"
const SHORE_UNIFORMS := """
uniform sampler2D ember_runoff_moisture : filter_linear, repeat_disable;
uniform vec4 ember_runoff_moisture_frame;
uniform sampler2D ember_runoff_detail_moisture : filter_linear, repeat_disable;
uniform bool ember_runoff_detail_enabled = false;
uniform bool ember_runoff_show_moisture = false;
uniform bool ember_runoff_caustic_debug = false;
uniform vec4 ember_lake_blend_bounds;
uniform bool ember_beach_foam_enabled = false;
uniform sampler2D ember_beach_foam_history : filter_linear, repeat_disable, hint_default_black;
uniform vec4 ember_beach_foam_frame = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 ember_beach_foam_focus;
uniform vec3 ember_beach_foam_tint : source_color = vec3(0.91, 0.97, 0.98);
uniform float ember_beach_foam_strength = 1.0;
#include "res://world_look/ember_runoff_shore.gdshaderinc"
#include "res://world_look/ember_runoff_caustics.gdshaderinc"
"""
const SHORE_FRAGMENT := """
	if (ember_runoff_caustic_debug) {
		vec2 uv = runoff_caustic_uv(v_vertex.xz);
		float gray = 0.80;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)))) {
			vec2 state = textureLod(runoff_caustic_field, uv, 0.0).rg;
			float depth = state.x - v_vertex.y;
			if (depth > 0.0 && state.y > -0.2) {
				float submerged = smoothstep(0.0, 0.06, depth) * smoothstep(-0.2, 0.0, state.y);
				float pattern = runoff_caustic_map(v_vertex, uv, depth);
				gray = mix(gray, 0.08 + pattern * 0.92, submerged);
			}
		}
		ALBEDO = vec3(0.0);
		EMISSION = vec3(gray);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
	} else if (ember_runoff_show_moisture) {
		vec2 uv_moisture = (v_vertex.xz - ember_runoff_moisture_frame.xy) * ember_runoff_moisture_frame.zw;
		if (all(greaterThanEqual(uv_moisture, vec2(0.0))) && all(lessThanEqual(uv_moisture, vec2(1.0)))) {
			float moisture = texture(ember_runoff_moisture, uv_moisture).r;
			if (ember_runoff_detail_enabled) {
				vec2 atlas_size = vec2(textureSize(ember_runoff_detail_moisture, 0));
				vec4 page = runoff_shore_address(v_vertex.xz, atlas_size);
				if (page.z > 0.0) {
					vec2 uv_detail = page.xy;
					vec2 soften = vec2(1.04, 0.52) / atlas_size;
					vec2 across = vec2(-0.52, 1.04) / atlas_size;
					float detailed = (textureLod(ember_runoff_detail_moisture, uv_detail + soften, 0.0).r
						+ textureLod(ember_runoff_detail_moisture, uv_detail - soften, 0.0).r
						+ textureLod(ember_runoff_detail_moisture, uv_detail + across, 0.0).r
						+ textureLod(ember_runoff_detail_moisture, uv_detail - across, 0.0).r) * 0.25;
					moisture = mix(moisture, detailed, runoff_shore_wet_blend(v_vertex.xz, int(page.w)));
				}
			}
			// A submerged bed must stay evenly wet. Use the current surface above
			// this ground fragment, since the history field follows past cell edges.
			vec4 water = textureLod(runoff_caustic_field, uv_moisture, 0.0);
			float surface_support = max(smoothstep(-0.14, 0.015, water.y), smoothstep(1.70, 2.0, water.w));
			float submerged = smoothstep(0.0, 0.08, water.x - v_vertex.y) * surface_support;
			float wet_sand = mix(smoothstep(0.16, 0.52, moisture), 1.0, submerged);
			vec3 wet_tint = vec3(0.55, 0.46, 0.35);
			if (ember_beach_foam_enabled && water.w > 1.50) {
				float salt = smoothstep(1.50, 2.0, water.w);
				float shift = 0.020 * sin(dot(v_vertex.xz, vec2(2.27, 0.84)))
					+ 0.012 * sin(dot(v_vertex.xz, vec2(-0.94, 3.18)));
				float damp = smoothstep(0.13, 0.72, moisture);
				float undersea = smoothstep(-0.055, 0.12, water.x - v_vertex.y + shift) * surface_support;
				wet_sand = mix(wet_sand, mix(damp, 1.0, undersea), salt);
				wet_tint = mix(wet_tint, vec3(0.73, 0.65, 0.51), salt);
			}
			ALBEDO *= mix(vec3(1.0), wet_tint, wet_sand);
			ROUGHNESS = mix(ROUGHNESS, min(ROUGHNESS, 0.38), wet_sand);
		}
	}
	if (ember_beach_foam_enabled && !ember_runoff_caustic_debug && ember_beach_foam_strength > 0.0) {
		vec2 frame = (v_vertex.xz - ember_beach_foam_frame.xy) / ember_beach_foam_frame.zw;
		float from_focus = length(v_vertex.xz - ember_beach_foam_focus) / ember_beach_foam_frame.z;
		if (from_focus < 0.43 && all(greaterThan(frame, vec2(0.0))) && all(lessThan(frame, vec2(1.0)))) {
			vec4 shore = textureLod(ember_beach_foam_history, frame, 0.0);
			float exposed = (1.0 - smoothstep(-0.013, 0.011, shore.b)) * smoothstep(-0.104, -0.021, shore.b);
			float coverage = smoothstep(0.066, 0.49, shore.r) * exposed
				* (1.0 - smoothstep(0.30, 0.43, from_focus));
			coverage = min(0.76, coverage * ember_beach_foam_strength);
			ALBEDO = mix(ALBEDO, ember_beach_foam_tint, coverage);
			ROUGHNESS = mix(ROUGHNESS, 0.7, coverage);
		}
	}
"""
const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const NativeBake = preload("res://world_look/ember_native_water_bake.gd")
const RippleField = preload("res://scripts/prototypes/ember_compact_ripple_field.gd")
const LEGACY_RIPPLE_SLOPES := "res://art/water/runoff_ripple_slopes.res"
const CHUNK := 24
const TIME_STEP := 1.0 / 64.0
const MAX_CELLS := 385
const MIN_DRAW_DEPTH := 0.018
const SEED_VERSION := "terrain-runoff-5"
const OPEN_EDGE := -10000.0
const WAVE_COMPONENTS := 6
const WALL_CONTACT_CELLS := 2.6
const SEA_BLEND_M := 14.0
const SEA_APPROACH_M := 64.0
const SEA_REACH_M := 1024.0
const SHORE_TILE_CELLS := 8
const SHORE_TILE_HALO := 2
const SHORE_BAKE_VERSION := 1
const CAUSTIC_PARAMETERS := [
	&"runoff_caustic_line_width", &"runoff_caustic_edge_softness", &"runoff_caustic_roundness",
	&"runoff_caustic_pattern_size", &"runoff_caustic_contrast",
	&"runoff_caustic_grid_blend", &"runoff_caustic_corner_softness",
	&"runoff_caustic_cell_shape_variation", &"runoff_caustic_cell_brightness_variation",
]

var bounds: Rect2
var dimensions: Vector2i
var cell: float
var terrain_aligned := false
var source_level: float
var sea_level: float
var source_rate: float
var initialized := false
var failure := ""
var warmup_speed := 1
var active := true
var simulated_seconds := 0.0
var draw_enabled := true
var query_enabled := true
var waves_enabled := true

var _material: ShaderMaterial
var _legacy_presentation := true
const SurfaceWave := preload("res://world_look/ember_water_surface_wave.gd")
var _upstream_material: ShaderMaterial
var _surface_contacts := SurfaceContacts.new()
var _has_surface_footprints := false
var _surface_wave: SurfaceWave
var _surface_time := 0.0
var _upstream_caustics := false
var _ripple_slope_texture: ImageTexture
var _screen_shader: Shader
var _caustic_controller: Node
var _caustic_sun: DirectionalLight3D
var _reflection_environment: WorldEnvironment
var _caustic_light_poll := 0.0
var _ripple_wave_motion := PackedVector2Array()
var caustics_visible := false
var optics_visible := false
var reflection_visible := false
var aeration_visible := false
var _thickness_view := false
var _caustic_debug := false
var _levels := Texture2DRD.new()
var _floor := Texture2DRD.new()
var _surface_state := Texture2DRD.new()
var _shore_foam: Node
var _moisture := Texture2DRD.new()
var _shore_detail_ground := Texture2DRD.new()
var _shore_detail_moisture := Texture2DRD.new()
var _shore_detail_lookup := Texture2DRD.new()
var _wall_contacts := Texture2DRD.new()
var _shore_detail_grid := Vector2i.ONE
var _shore_lookup_size := Vector2i(1, 2)
var _shore_page_table := PackedFloat32Array()
var _shore_page_count := 0
var _shore_samples_in_cell := 10
var _shore_page_extent := 85
var _shore_atlas_columns := 1
var _shore_detail_size := Vector2i.ONE
var _shore_detail_step := 0.05
var _shore_detail_enabled := true
var _shore_bake_key := ""
var shore_bake_loaded := false
var _shore_terrain: Terrain3D
var _source_lake_area := Rect2()
var _dry_ground: Terrain3DMaterial
var _wet_ground: Terrain3DMaterial
var _wave_energy := PackedFloat32Array()
var _wave_period := 6.0
var _wave_edge := 1
var _rd: RenderingDevice
var _pipeline: RID
var _sets: Array[RID] = []
var _handles: Array[RID] = []
var _state0: RID
var _discharge: RID
var _barrier_texture: RID
var _profile_texture: RID
var _water_region_texture: RID
var _water_region_physics: RID
var _regional_physics_active := false
var _regional_settings := PackedFloat32Array()
var _profile_visual := PackedFloat32Array()
var _wall_contact_bounds := Rect2i()
var _banks := PackedFloat32Array()
var _barriers: Array[MeshInstance3D] = []
var _barrier_states: Array = []
var _obstacle_poll := 0.0
var _contact := Vector3.ZERO
var _contact_release := 0.7
var _surface_bursts: WaterBurst
var _burst_contact := Vector3.ZERO
var _bed_data: PackedFloat32Array
var _query: PackedFloat32Array
var _accumulator := 0.0
var _query_at := 0
var _query_in_flight := false
var _float_query_users := 0
var flotation_sample_time := 0.0
var _contact_unit := 1.0
var _closed := false
var _parts: Array[MeshInstance3D] = []
var _start_at := 0
var build_ms := 0.0
var seed_loaded := false
var starts_from_profile := false
var seed_outlet_discharge_m3_s := 0.0
var _seed_cells := 0
var _has_open_sea := false
var _seed_key := ""
var _base_initial := PackedFloat32Array()
var _second_state: RID
var _sample_generation := 0

static func replaced_surfaces(site, controller: Node, plan: Resource) -> Array[MeshInstance3D]:
	var surfaces: Array[MeshInstance3D] = []
	for path in controller.get("runoff_replaces"):
		var replaced := controller.get_node_or_null(path) as MeshInstance3D
		if replaced != null and replaced not in surfaces: surfaces.append(replaced)
	var lake := controller.get_node_or_null(controller.get("runoff_source")) as MeshInstance3D
	if plan == null or lake == null or not site.props.is_ancestor_of(lake): return surfaces
	var lake_path: NodePath = site.props.get_path_to(lake)
	var area: Rect2 = controller.get("runoff_bounds")
	if not area.has_area(): area = Rect2(site.origin, Vector2(site.extent))
	for region: Dictionary in plan.regions:
		var ends: Dictionary = region.get("native_water", {})
		if not region.get("enabled", true) or ends.get("source_path") != lake_path or ends.get("end_path") != lake_path: continue
		var reach: Node3D = site.find_piece(Watercourse.TAG, region.id)
		var mesh := reach.get_node_or_null("Вода") as MeshInstance3D if reach != null else null
		if mesh == null or mesh.mesh == null or mesh in surfaces: continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		var footprint := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		if area.encloses(footprint): surfaces.append(mesh)
	return surfaces


static func profiles_for(site, controller: Node, plan: Resource) -> Array[Dictionary]:
	var profiles: Array[Dictionary] = []
	for replaced in replaced_surfaces(site, controller, plan):
		var path_node := replaced.get_parent() as Path3D
		if path_node == null: continue
		var id := str(path_node.get_meta(Watercourse.TAG, ""))
		var index: int = plan.index_of(id) if plan != null and not id.is_empty() else -1
		var points := PackedVector2Array()
		var settings := {}
		if index >= 0:
			var region: Dictionary = plan.regions[index]
			if not region.get("enabled", true): continue
			for point in region.points_m: points.append(Vector2(point) + site.origin)
			settings = region.parameters.merged(region.native_water, true)
		elif path_node.has_meta("ember_canal_wet_width_m") and path_node.curve != null and replaced.mesh != null:
			for i in path_node.curve.point_count:
				var point := path_node.to_global(path_node.curve.get_point_position(i))
				points.append(Vector2(point.x, point.z))
			var level := replaced.to_global(replaced.mesh.get_aabb().get_center()).y
			settings = {"width_m": path_node.get_meta("ember_canal_wet_width_m"), "source_m": level, "end_m": level}
		else:
			continue
		var profile := Watercourse.starting_profile(points, settings)
		if profile.has("error"): continue
		profiles.append(profile)
	return profiles

static func build(controller: Node, map: EmberMapLoader, parent: Node,
		plan: Resource, prepared_path := "") -> Node3D:
	if map.authored_terrain3d == null or RenderingServer.get_rendering_device() == null: return null
	var site := Site.new(map)
	var lake := controller.get_node_or_null(controller.get("runoff_source")) as MeshInstance3D
	var banks: Array[MeshInstance3D] = []
	for replaced in replaced_surfaces(site, controller, plan):
		var masonry := replaced.get_parent().get_node_or_null("Берега/КаменнаяКладка") as Node3D
		if masonry == null or not masonry.is_visible_in_tree(): continue
		for name in ["ПодпорнаяСтена", "КаменныйБорт"]:
			var bank := masonry.get_node_or_null(name) as MeshInstance3D
			if bank != null: banks.append(bank)
	var barriers: Array[MeshInstance3D] = []
	for path in controller.get("runoff_barriers"):
		var barrier := controller.get_node_or_null(path) as MeshInstance3D
		if barrier != null: barriers.append(barrier)
	var area: Rect2 = controller.get("runoff_bounds")
	if not area.has_area(): area = Rect2(site.origin, Vector2(site.extent))
	var ocean := site.terrain.ocean_material as ShaderMaterial
	var sea := float(ocean.get_shader_parameter("sea_level")) if ocean != null and ocean.shader == Watercourse.WaterShader else 0.0
	var shore_roads: Array[MeshInstance3D] = []
	for child in site.props.get_children():
		var road := child as MeshInstance3D
		if road == null or not road.has_meta(Site.ROAD) or not road.is_visible_in_tree(): continue
		var masonry := road.get_node_or_null("RoadMasonry") as MeshInstance3D
		if road.mesh == null or masonry == null or not masonry.is_visible_in_tree(): continue
		var box := road.global_transform * road.get_aabb()
		var footprint := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		if box.position.y <= sea + 1.0 and footprint.intersects(area):
			shore_roads.append(road)
	var solver: Node3D = load("res://world_look/ember_runoff_terrain.gd").new()
	solver.name = "TerrainRunoff"
	solver._contact_unit = maxf(map.imported_tile_size, 0.001)
	solver.add_to_group(&"ember_water_surface_projection")
	solver.set("_caustic_controller", controller)
	if controller.has_method("uses_nature_presentation"):
		solver._legacy_presentation = not controller.uses_nature_presentation()
	parent.add_child(solver)
	solver.set("_caustic_sun", site.terrain.light_target if site.terrain.light_target is DirectionalLight3D else map.world_sun_node())
	solver.set("_reflection_environment", map.world_environment_node())
	solver.configure_waves(controller.get("runoff_wave_height"), controller.get("runoff_wave_period"),
		controller.get("runoff_wave_edge"))
	if solver.configure(site.terrain, lake, area, controller.get("runoff_spacing"), sea,
			controller.get("runoff_discharge"), banks, barriers, profiles_for(site, controller, plan),
			prepared_path, shore_roads):
		map.world_light_changed.connect(solver._sync_upstream_sky)
		return solver
	push_warning(solver.failure)
	solver.queue_free()
	return null

func configure_waves(height: float, period: float, edge: int) -> void:
	_wave_period = clampf(period, 3.0, 12.0)
	_wave_edge = clampi(edge, 0, 3)
	var amplitudes := PackedFloat32Array()
	amplitudes.resize(WAVE_COMPONENTS)
	# JONSWAP shape at equally spaced ratios of the peak frequency.
	# Normalize the sampled variance to (Hs / 4)^2.
	var total := 0.0
	for i in WAVE_COMPONENTS:
		var frequency := 0.68 + float(i) * 0.16
		var sigma := 0.07 if frequency < 1.0 else 0.09
		var peak := exp(-0.5 * pow((frequency - 1.0) / sigma, 2.0))
		var energy := pow(frequency, -5.0) * exp(-1.25 * pow(frequency, -4.0)) * pow(3.3, peak)
		amplitudes[i] = energy
		total += energy
	for i in WAVE_COMPONENTS:
		amplitudes[i] = maxf(0.0, height) * 0.25 * sqrt(2.0 * amplitudes[i] / total)
	_wave_energy = amplitudes
	if _material != null:
		_material.set_shader_parameter("runoff_wave_period", _wave_period)
		_material.set_shader_parameter("runoff_wave_amplitudes", _wave_energy)

func make_section_material(shader: Shader, from: Vector2, to: Vector2) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("levels", _levels)
	material.set_shader_parameter("floor_field", _floor)
	material.set_shader_parameter("from_uv", section_uv(from))
	material.set_shader_parameter("to_uv", section_uv(to))
	material.set_shader_parameter("sea_level", sea_level)
	return material

func section_uv(world: Vector2) -> Vector2:
	var at := ((world - bounds.position) / cell).round()
	return (at + Vector2(0.5, 0.5)) / Vector2(dimensions)

func use_upstream_surface(material: ShaderMaterial, with_caustics: bool) -> void:
	# Presentation reads the same water state as the stock renderer. The solver,
	# wall and contact data, gameplay queries and editor settings stay here.
	_upstream_material = material
	_has_surface_footprints = false
	_surface_wave = SurfaceWave.new(material, bounds.position, cell)
	var old_view := get_node_or_null("StylizedWaterView")
	if old_view != null:
		remove_child(old_view)
		old_view.queue_free()
	if material.get_shader_parameter("ember_stylized_water_study"):
		var water_view := preload("res://world_look/ember_stylized_water_view.gd").new(material)
		water_view.name = "StylizedWaterView"
		add_child(water_view)
	_surface_time = 0.0
	material.set_shader_parameter("ember_surface_time", _surface_time)
	_upstream_caustics = with_caustics
	material.set_shader_parameter("ember_levels", _levels)
	material.set_shader_parameter("ember_floor", _floor)
	material.set_shader_parameter("ember_flow", _surface_state)
	material.set_shader_parameter("ember_cell", cell)
	material.set_shader_parameter("ember_sea", sea_level)
	material.set_shader_parameter("ember_wall_contacts", _wall_contacts)
	var wall_origin := bounds.position + (Vector2(_wall_contact_bounds.position) - Vector2.ONE * 0.5) * cell
	var wall_scale := Vector2.ONE / (Vector2(_wall_contact_bounds.size) * cell)
	material.set_shader_parameter("ember_wall_frame", Vector4(wall_origin.x, wall_origin.y, wall_scale.x, wall_scale.y))
	material.set_shader_parameter("shore_detail_enabled", _shore_page_count > 0)
	material.set_shader_parameter("shore_detail_ground", _shore_detail_ground)
	apply_shore_layout(material)
	var origin := bounds.position - Vector2.ONE * cell * 0.5
	var scale := Vector2.ONE / (Vector2(dimensions) * cell)
	material.set_shader_parameter("runoff_caustic_field", _levels)
	material.set_shader_parameter("runoff_caustic_frame", Vector4(origin.x, origin.y, scale.x, scale.y))
	material.set_shader_parameter("runoff_caustic_cell", cell)
	if not Engine.is_editor_hint():
		if _shore_foam == null:
			_shore_foam = ShoreFoamTransport.new()
			_shore_foam.name = "ShoreFoamTransport"
			add_child(_shore_foam)
		_shore_foam.bind_water(material, bounds)
		if _wet_ground != null: _shore_foam.bind_ground(_wet_ground)
	for piece: MeshInstance3D in _parts:
		piece.material_override = material
	_sync_upstream_sky()
	_update_upstream_caustics()
	set_draw_enabled(draw_enabled)


func _update_upstream_caustics() -> void:
	var enabled := _upstream_caustics and caustics_visible
	_upstream_material.set_shader_parameter("runoff_caustics", enabled)
	if enabled and is_instance_valid(_caustic_controller):
		_upstream_material.set_shader_parameter("runoff_optics_visibility", _caustic_controller.runoff_optics_visibility)
		for parameter: StringName in CAUSTIC_PARAMETERS:
			_upstream_material.set_shader_parameter(parameter, _caustic_controller.get(parameter))
	var has_sun := is_instance_valid(_caustic_sun) and _caustic_sun.is_visible_in_tree()
	var direction := _caustic_sun.global_basis.z.normalized() if has_sun else Vector3(-0.4, 0.67, 0.63)
	_upstream_material.set_shader_parameter("runoff_sun_direction", direction)
	_upstream_material.set_shader_parameter("runoff_sun", _caustic_sun.light_color if has_sun else Color.WHITE)
	var energy := minf(_caustic_sun.light_energy, 1.6) if has_sun else 0.0
	_upstream_material.set_shader_parameter("runoff_sun_strength", smoothstep(0.04, 0.26, direction.y) * energy)
	var env := get_world_3d().environment
	if env != null:
		var depth_fog := env.fog_density if env.fog_enabled else 0.0
		var horizon_fog := clampf(depth_fog * env.fog_sky_affect, 0.0, 1.0)
		var volume_fog := 0.0
		if env.volumetric_fog_enabled:
			volume_fog = (1.0 - exp(-env.volumetric_fog_density * env.volumetric_fog_length)) * env.volumetric_fog_sky_affect
		var sky_visibility := (1.0 - horizon_fog) * (1.0 - volume_fog)
		_upstream_material.set_shader_parameter("water_sky_visibility", sky_visibility)
		_upstream_material.set_shader_parameter("water_sky_fog_color", env.fog_light_color)



func set_crests_visible(value: bool) -> void:
	if _material != null: _material.set_shader_parameter("show_crests", value)

func set_normal_view(value: int) -> void:
	if _material != null: _material.set_shader_parameter("normal_view", value)

func update_surface_normals(direction: Vector3) -> void:
	var settings := Vector3.ONE
	if is_instance_valid(_caustic_controller):
		settings = Vector3(_caustic_controller.runoff_normal_swell,
			_caustic_controller.runoff_normal_ripples, _caustic_controller.runoff_normal_ripple_size)
		var pattern: int = _caustic_controller.runoff_normal_ripple_pattern
		if pattern == 4 and _ripple_slope_texture == null:
			_ripple_slope_texture = RippleField.install(load(LEGACY_RIPPLE_SLOPES) as Image)
			_material.set_shader_parameter("runoff_ripple_slope_field", _ripple_slope_texture)
		_material.set_shader_parameter("runoff_ripple_pattern", pattern)
		_material.set_shader_parameter("runoff_ripple_mix_sign", Vector2(_caustic_controller.runoff_normal_ripple_cell_blend,
			-1.0 if _caustic_controller.runoff_normal_ripple_invert else 1.0))
		_material.set_shader_parameter("runoff_ripple_cell_shape", Vector4(_caustic_controller.runoff_normal_ripple_ridge_width,
			_caustic_controller.runoff_normal_ripple_corner_softness, _caustic_controller.runoff_normal_ripple_shape_variation,
			_caustic_controller.runoff_normal_ripple_height_variation))
	_material.set_shader_parameter("runoff_normal_settings", settings)
	_material.set_shader_parameter("runoff_normal_sun", direction)

func configure(terrain: Terrain3D, lake: MeshInstance3D, area: Rect2, spacing: float, mean_sea: float,
		discharge: float, banks: Array[MeshInstance3D],
		barriers: Array[MeshInstance3D], profiles: Array[Dictionary], prepared_path: String,
		shore_roads: Array[MeshInstance3D]) -> bool:
	if terrain == null or terrain.data == null or lake == null or lake.mesh == null:
		failure = "Runoff needs Terrain3D and an authored source lake."
		return false
	if not area.has_point(Vector2(lake.global_position.x, lake.global_position.z)) or not area.has_area():
		failure = "The source lake must be inside the runoff bounds."
		return false
	cell = maxf(spacing, maxf(area.size.x, area.size.y) / float(MAX_CELLS - 1))
	var native_step := terrain.vertex_spacing
	if is_equal_approx(spacing, native_step) and native_step > 0.0:
		var aligned_start := (area.position / native_step).floor() * native_step
		var aligned_end := (area.end / native_step).ceil() * native_step
		var native_size := aligned_end - aligned_start
		if maxf(native_size.x, native_size.y) <= native_step * (MAX_CELLS - 1):
			area = Rect2(aligned_start, native_size)
			cell = native_step
			terrain_aligned = true
	dimensions = Vector2i(mini(MAX_CELLS, ceili(area.size.x / cell) + 1), mini(MAX_CELLS, ceili(area.size.y / cell) + 1))
	bounds = Rect2(area.position, Vector2(dimensions - Vector2i.ONE) * cell)
	source_level = lake.global_position.y
	sea_level = mean_sea
	source_rate = maxf(0.0, discharge)
	var footprint := lake.global_transform * lake.mesh.get_aabb()
	var lake_area := Rect2(Vector2(footprint.position.x, footprint.position.z), Vector2(footprint.size.x, footprint.size.z)).abs()
	_source_lake_area = lake_area
	if not lake_area.has_area():
		failure = "The source lake needs a horizontal surface."
		return false
	_start_at = Time.get_ticks_usec()
	_shore_terrain = terrain
	_base_initial = sample_terrain(terrain, lake_area, shore_roads)
	if _seed_cells == 0:
		failure = "The source level does not cover any cells of the authored lake."
		return false
	var initial := initial_with_profiles(profiles)
	starts_from_profile = not profiles.is_empty()
	active = not starts_from_profile
	_query = initial.duplicate()
	if _legacy_presentation:
		_material = ShaderMaterial.new()
		_material.shader = load(LEGACY_GRID_SHADER)
		_material.set_shader_parameter("levels", _levels)
		_material.set_shader_parameter("runoff_floor_field", _floor)
		_material.set_shader_parameter("runoff_surface_state", _surface_state)
		_material.set_shader_parameter("sea_level", sea_level)
		_material.set_shader_parameter("lattice_spacing", cell)
		_material.set_shader_parameter("sea_blend_distance", SEA_BLEND_M)
		_material.set_shader_parameter("runoff_sea_approach", SEA_APPROACH_M)
		_material.set_shader_parameter("runoff_wave_period", _wave_period)
		_material.set_shader_parameter("runoff_wave_amplitudes", _wave_energy)
	_banks.resize(initial.size())
	_banks.fill(OPEN_EDGE)
	for bank in banks: raster_barrier(bank, _banks)
	for road in shore_roads:
		for feature in supported_road_edges(road): raster_barrier(feature, _banks)
	var wall_contact := build_wall_contact(banks)
	_barriers = barriers
	var barrier_bytes := build_barriers().to_byte_array()
	make_patches()
	var bytes := _bed_data.to_byte_array()
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(("%s|%s|%s|%s|%s|%s|%s" % [SEED_VERSION, bounds, dimensions, cell, source_level, sea_level, source_rate]).to_utf8_buffer())
	hash_context.update(bytes)
	hash_context.update(barrier_bytes)
	hash_context.update(initial.to_byte_array())
	_seed_key = hash_context.finish().hex_encode()
	# Atlas pages follow the authored wet footprint even when the seed contains advanced flow.
	var atlas_initial := initial
	var prepared_image: Image
	var initial_flux := PackedByteArray()
	if not prepared_path.is_empty() and ResourceLoader.exists(prepared_path, "Image"):
		var image := load(prepared_path) as Image
		if image != null and image.get_size() == dimensions and image.get_format() == Image.FORMAT_RGBAF and image.get_meta("runoff_key", "") == _seed_key:
			var compressed: PackedByteArray = image.get_meta("runoff_flux", PackedByteArray())
			if not compressed.is_empty():
				initial_flux = compressed.decompress(initial.size() * 4, FileAccess.COMPRESSION_ZSTD)
			if initial_flux.size() == initial.size() * 4:
				prepared_image = image
				initial = image.get_data().to_float32_array()
				_query = initial.duplicate()
				seed_loaded = true
				seed_outlet_discharge_m3_s = float(image.get_meta("runoff_sea_discharge", 0.0))
				active = false
	_shore_bake_key = shore_bake_key(terrain, shore_roads)
	var detail_ground := build_shore_detail(terrain, shore_roads, atlas_initial, prepared_image)
	RenderingServer.call_on_render_thread(_initialize_gpu.bind(bytes, initial.to_byte_array(), barrier_bytes,
		initial_flux, _profile_visual.to_byte_array(), starts_from_profile and not seed_loaded, wall_contact, detail_ground))
	return true

func initial_with_profiles(profiles: Array[Dictionary]) -> PackedFloat32Array:
	var result := _base_initial.duplicate()
	_profile_visual = PackedFloat32Array()
	_profile_visual.resize(result.size())
	for profile in profiles:
		var axis: Curve2D = profile.axis
		var region: Rect2 = bounds.intersection((profile.area as Rect2).grow(cell * 1.5))
		if not region.has_area(): continue
		var first := Vector2i(((region.position - bounds.position) / cell).ceil())
		var last := Vector2i(((region.end - bounds.position) / cell).floor()).min(dimensions - Vector2i.ONE)
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var index := (z * dimensions.x + x) * 4
				if _bed_data[index + 3] >= 0.5: continue
				var at := bounds.position + Vector2(x, z) * cell
				var offset := axis.get_closest_offset(at)
				var distance := at.distance_to(axis.sample_baked(offset))
				var half_width := Watercourse.width_at(profile, offset) * 0.5
				var shore := half_width - distance
				var level := Watercourse.level_at(profile, offset)
				var depth := level - _bed_data[index]
				var edge := smoothstep(0.0, cell * 0.5, shore)
				result[index] = maxf(result[index], depth * edge)
				var signed_depth := depth * edge if shore > 0.0 and depth > 0.0 else minf(depth, shore)
				if _base_initial[index] > 0.006 and (signed_depth <= 0.0 or depth <= _base_initial[index]): continue
				if _profile_visual[index + 3] > 0.5 and signed_depth <= _profile_visual[index + 1]: continue
				_profile_visual[index] = _bed_data[index] + signed_depth
				_profile_visual[index + 1] = signed_depth
				_profile_visual[index + 2] = maxf(0.0, signed_depth)
				_profile_visual[index + 3] = 1.0
	return result

func preview_profiles(profiles: Array[Dictionary]) -> void:
	if not initialized or _closed: return
	active = false
	simulated_seconds = 0.0
	_accumulator = 0.0
	_contact = Vector3.ZERO
	_burst_contact = Vector3.ZERO
	_sample_generation += 1
	_query = initial_with_profiles(profiles)
	RenderingServer.call_on_render_thread(_reset_water.bind(_query.to_byte_array(), _profile_visual.to_byte_array()))

func _reset_water(bytes: PackedByteArray, visual: PackedByteArray) -> void:
	_rd.texture_update(_state0, 0, bytes)
	_rd.texture_update(_second_state, 0, bytes)
	var empty := PackedByteArray()
	empty.resize(bytes.size())
	_rd.texture_update(_discharge, 0, empty)
	_rd.texture_update(_profile_texture, 0, visual)
	empty.resize(dimensions.x * dimensions.y * 4)
	_rd.texture_update(_moisture.texture_rd_rid, 0, empty)
	empty.resize(_shore_detail_size.x * _shore_detail_size.y * 4)
	_rd.texture_update(_shore_detail_moisture.texture_rd_rid, 0, empty)
	_advance(0, Vector3.ZERO, true)

func build_barriers() -> PackedFloat32Array:
	var result := _banks.duplicate()
	_barrier_states.clear()
	for barrier in _barriers:
		_barrier_states.append(barrier_state(barrier))
		if _barrier_states.back() != null: raster_barrier(barrier, result)
	return result

func barrier_state(barrier: MeshInstance3D) -> Variant:
	if not is_instance_valid(barrier) or not barrier.is_visible_in_tree() or barrier.mesh == null: return null
	return [barrier.global_transform, barrier.mesh]

func raster_barrier(barrier: MeshInstance3D, edges: PackedFloat32Array) -> void:
	if barrier_state(barrier) == null: return
	var faces := barrier.mesh.get_faces()
	var pose := barrier.global_transform
	for i in range(0, faces.size(), 3):
		var a := pose * faces[i]
		var b := pose * faces[i + 1]
		var c := pose * faces[i + 2]
		for axis in 2:
			stamp_barrier_edge(a, b, axis, edges)
			stamp_barrier_edge(b, c, axis, edges)
			stamp_barrier_edge(c, a, axis, edges)

func build_wall_contact(banks: Array[MeshInstance3D]) -> PackedByteArray:
	var walls: Array[MeshInstance3D] = []
	var area := Rect2()
	for bank in banks:
		if bank.name != &"ПодпорнаяСтена" or barrier_state(bank) == null: continue
		var world := bank.global_transform * bank.get_aabb()
		var footprint := Rect2(Vector2(world.position.x, world.position.z), Vector2(world.size.x, world.size.z))
		area = footprint if walls.is_empty() else area.merge(footprint)
		walls.append(bank)
	if walls.is_empty():
		_wall_contact_bounds = Rect2i(Vector2i(-1, -1), Vector2i.ONE)
		return PackedFloat32Array([OPEN_EDGE, OPEN_EDGE, OPEN_EDGE, OPEN_EDGE]).to_byte_array()
	var padded := area.grow(WALL_CONTACT_CELLS * cell)
	var low := Vector2i(((padded.position - bounds.position) / cell).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((padded.end - bounds.position) / cell).ceil()).min(dimensions - Vector2i.ONE)
	_wall_contact_bounds = Rect2i(low, (high - low + Vector2i.ONE).max(Vector2i.ONE))
	var contact := PackedFloat32Array()
	contact.resize(_wall_contact_bounds.get_area() * 4)
	contact.fill(OPEN_EDGE)
	for wall in walls: raster_wall_contact(wall, contact)
	return contact.to_byte_array()

func raster_wall_contact(wall: MeshInstance3D, contact: PackedFloat32Array) -> void:
	var faces := wall.mesh.get_faces()
	var pose := wall.global_transform
	for i in range(0, faces.size(), 3):
		var a := pose * faces[i]
		var b := pose * faces[i + 1]
		var c := pose * faces[i + 2]
		# Godot's clockwise retaining-wall faces point into the canal.
		var normal := (c - a).cross(b - a).normalized()
		if absf(normal.y) > 0.01: continue
		var inward := Vector2(normal.x, normal.z).normalized()
		if inward.is_zero_approx(): continue
		var start := Vector2(a.x, a.z)
		var finish := Vector2(b.x, b.z)
		var third := Vector2(c.x, c.z)
		if start.distance_squared_to(third) > start.distance_squared_to(finish): finish = third
		if Vector2(b.x, b.z).distance_squared_to(third) > start.distance_squared_to(finish):
			start = Vector2(b.x, b.z)
			finish = third
		if start.is_equal_approx(finish): continue
		stamp_wall_contact(start, finish, inward, maxf(a.y, maxf(b.y, c.y)), contact)

func stamp_wall_contact(start: Vector2, finish: Vector2, inward: Vector2, crest: float,
		contact: PackedFloat32Array) -> void:
	var reach := WALL_CONTACT_CELLS * cell
	var length := start.distance_to(finish)
	var tangent := (finish - start) / length
	var pad := Vector2.ONE * reach
	var low := Vector2i(((start.min(finish) - pad - bounds.position) / cell).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((start.max(finish) + pad - bounds.position) / cell).ceil()).min(dimensions - Vector2i.ONE)
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var point := bounds.position + Vector2(x, z) * cell
			var station := (point - start).dot(tangent)
			# The bank only clips water beside the face. Extending its sign
			# around an endpoint cuts holes in the next reach of the river.
			if station < -0.001 or station > length + 0.001: continue
			var edge := start + tangent * clampf(station, 0.0, length)
			var offset := point - edge
			var distance := offset.length()
			if distance > reach: continue
			var local := Vector2i(x, z) - _wall_contact_bounds.position
			var idx := (local.y * _wall_contact_bounds.size.x + local.x) * 4
			if distance >= absf(contact[idx + 2]): continue
			var donor := Vector2i(((edge + inward * cell * 1.9 - bounds.position) / cell).round())
			if donor != donor.clamp(Vector2i.ZERO, dimensions - Vector2i.ONE): continue
			contact[idx] = donor.x
			contact[idx + 1] = donor.y
			contact[idx + 2] = distance if offset.dot(inward) >= 0.0 else -distance
			contact[idx + 3] = crest

func stamp_barrier_edge(a: Vector3, b: Vector3, axis: int, edges: PackedFloat32Array) -> void:
	var from := (Vector2(a.x, a.z) - bounds.position) / cell
	var to := (Vector2(b.x, b.z) - bounds.position) / cell
	var delta := to[axis] - from[axis]
	if is_zero_approx(delta): return
	var other := 1 - axis
	var low := maxi(0, ceili(minf(from[axis], to[axis])))
	var high := mini(dimensions[axis] - 1, floori(maxf(from[axis], to[axis])))
	for line in range(low, high + 1):
		var weight := (line - from[axis]) / delta
		var across := floori(lerpf(from[other], to[other], weight))
		if across < 0 or across + 1 >= dimensions[other]: continue
		var pos := Vector2i.ZERO
		pos[axis] = line
		pos[other] = across
		var stride := 1 if other == 0 else dimensions.x
		var index := (pos.y * dimensions.x + pos.x) * 4 + other * 2
		var height := lerpf(a.y, b.y, weight)
		edges[index] = maxf(edges[index], height)
		edges[index + stride * 4 + 1] = maxf(edges[index + stride * 4 + 1], height)

func shore_bake_key(terrain: Terrain3D, roads: Array[MeshInstance3D]) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes([SHORE_BAKE_VERSION, _seed_key, terrain.vertex_spacing, terrain.region_size]))
	NativeBake.hash_terrain_regions(context, terrain)
	for road in roads:
		context.update(var_to_bytes(road.global_transform))
		context.update(road.mesh.get_faces().to_byte_array())
	return context.finish().hex_encode()

func build_shore_detail(terrain: Terrain3D, roads: Array[MeshInstance3D], initial: PackedFloat32Array,
		prepared: Image) -> PackedByteArray:
	_shore_detail_grid = Vector2i((Vector2(dimensions - Vector2i.ONE) / SHORE_TILE_CELLS).ceil())
	_shore_samples_in_cell = clampi(floori(cell / 0.05), 1, 10)
	_shore_detail_step = cell / _shore_samples_in_cell
	_shore_page_extent = SHORE_TILE_CELLS * _shore_samples_in_cell + SHORE_TILE_HALO * 2 + 1
	var pages: Array[Vector2i] = []
	for z in _shore_detail_grid.y:
		for x in _shore_detail_grid.x:
			var page := Vector2i(x, z)
			if shore_candidate(page, initial): pages.append(page)
	_shore_page_count = pages.size()
	_shore_lookup_size = Vector2i(maxi(_shore_detail_grid.x, _shore_page_count), _shore_detail_grid.y + 1)
	_shore_page_table.resize(_shore_lookup_size.x * _shore_lookup_size.y * 2)
	if pages.is_empty(): return PackedFloat32Array([10000.0, 10000.0]).to_byte_array()
	_shore_atlas_columns = ceili(sqrt(float(pages.size())))
	_shore_detail_size = Vector2i(_shore_atlas_columns, ceili(float(pages.size()) / _shore_atlas_columns)) * _shore_page_extent
	for slot in pages.size():
		var page := pages[slot]
		var forward := (page.y * _shore_lookup_size.x + page.x) * 2
		var reverse := (_shore_detail_grid.y * _shore_lookup_size.x + slot) * 2
		_shore_page_table[forward] = slot + 1
		_shore_page_table[reverse] = page.x
		_shore_page_table[reverse + 1] = page.y
	const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
	var page_bounds := Rect2i(Vector2i.ZERO, _shore_detail_grid)
	for page in pages:
		var absent := 0
		for i in NEIGHBORS.size():
			var neighbor: Vector2i = page + NEIGHBORS[i]
			if not page_bounds.has_point(neighbor) or _shore_page_table[(neighbor.y * _shore_lookup_size.x + neighbor.x) * 2] == 0.0:
				absent |= 1 << i
		_shore_page_table[(page.y * _shore_lookup_size.x + page.x) * 2 + 1] = absent
	var sample_count := _shore_detail_size.x * _shore_detail_size.y * 2
	if prepared != null and prepared.get_meta(&"runoff_shore_key", "") == _shore_bake_key:
		var cached: PackedByteArray = prepared.get_meta(&"runoff_shore_ground", PackedByteArray())
		if cached.size() == sample_count * 4:
			shore_bake_loaded = true
			return cached
	var heights := PackedFloat32Array()
	heights.resize(sample_count)
	for slot in pages.size():
		fill_shore_page(terrain, roads, pages[slot], slot, heights)
	return heights.to_byte_array()

func shore_candidate(page: Vector2i, initial: PackedFloat32Array) -> bool:
	var origin := page * SHORE_TILE_CELLS
	var first := (origin - Vector2i.ONE * 3).max(Vector2i.ZERO)
	var last := (origin + Vector2i.ONE * (SHORE_TILE_CELLS + 3)).min(dimensions - Vector2i.ONE)
	var shallow := false
	var exposed := false
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var index := (z * dimensions.x + x) * 4
			if _bed_data[index + 3] == 1.0: continue
			shallow = shallow or initial[index] > 0.012
			exposed = exposed or initial[index] < 0.75
	return shallow and exposed

func fill_shore_page(terrain: Terrain3D, roads: Array[MeshInstance3D], page: Vector2i,
		slot: int, heights: PackedFloat32Array) -> void:
	var start := bounds.position + Vector2(page) * (SHORE_TILE_CELLS * cell)
	start -= Vector2.ONE * (_shore_detail_step * SHORE_TILE_HALO)
	var tile := Rect2(start, Vector2.ONE * (_shore_page_extent * _shore_detail_step))
	var size := Vector2i.ONE * _shore_page_extent
	var paving := PackedFloat32Array()
	paving.resize(size.x * size.y)
	paving.fill(-INF)
	for road in roads:
		var box := road.global_transform * road.get_aabb()
		if tile.intersects(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))):
			raster_road_top(road, paving, start, _shore_detail_step, size)
	var atlas := Vector2i(slot % _shore_atlas_columns, floori(float(slot) / _shore_atlas_columns)) * _shore_page_extent
	for z in size.y:
		for x in size.x:
			var point := start + Vector2(x, z) * _shore_detail_step
			var height := terrain.data.get_surface_height(Vector3(point.x, 0.0, point.y))
			var index := (atlas.x + x + (atlas.y + z) * _shore_detail_size.x) * 2
			heights[index] = height if is_finite(height) else 10000.0
			var paving_index := z * size.x + x
			var deck := paving[paving_index]
			# Cover the last partial texel at the edge of the paving.
			if not is_finite(deck):
				if x > 0: deck = maxf(deck, paving[paving_index - 1])
				if x + 1 < size.x: deck = maxf(deck, paving[paving_index + 1])
				if z > 0: deck = maxf(deck, paving[paving_index - size.x])
				if z + 1 < size.y: deck = maxf(deck, paving[paving_index + size.x])
			heights[index + 1] = deck if is_finite(deck) else 10000.0

func apply_shore_layout(material: Resource) -> void:
	var layout := Vector4(bounds.position.x, bounds.position.y, SHORE_TILE_CELLS * cell, 1.0 / _shore_detail_step)
	var atlas := Vector2(_shore_atlas_columns, _shore_page_extent)
	if material is Terrain3DMaterial:
		material.set_shader_param(&"runoff_shore_lookup", _shore_detail_lookup)
		material.set_shader_param(&"runoff_shore_layout", layout)
		material.set_shader_param(&"runoff_shore_atlas", atlas)
	else:
		material.set_shader_parameter(&"runoff_shore_lookup", _shore_detail_lookup)
		material.set_shader_parameter(&"runoff_shore_layout", layout)
		material.set_shader_parameter(&"runoff_shore_atlas", atlas)

func set_shore_detail_visible(enabled: bool) -> void:
	_shore_detail_enabled = enabled
	var visible_detail := enabled and _shore_detail_size != Vector2i.ONE
	if _material != null:
		_material.set_shader_parameter("shore_detail_enabled", visible_detail)
	if _upstream_material != null:
		_upstream_material.set_shader_parameter("shore_detail_enabled", visible_detail)
	if _wet_ground != null:
		_wet_ground.set_shader_param(&"ember_runoff_detail_enabled", visible_detail)

func set_caustics_visible(enabled: bool) -> void:
	if enabled == caustics_visible: return
	caustics_visible = enabled
	refresh_screen_shader()

func set_optics_visible(enabled: bool) -> void:
	if enabled == optics_visible: return
	optics_visible = enabled
	refresh_screen_shader()

func set_thickness_view(enabled: bool) -> void:
	_thickness_view = enabled
	if _material != null: _material.set_shader_parameter("runoff_thickness_view", enabled)

func set_reflection_visible(enabled: bool) -> void:
	reflection_visible = enabled
	if _material == null: return
	_material.set_shader_parameter("runoff_reflection_enabled", enabled)
	if enabled: update_reflection_light()

func set_fresnel_debug(enabled: bool) -> void:
	if _material != null: _material.set_shader_parameter("runoff_show_fresnel", enabled)

func set_aeration_visible(enabled: bool) -> void:
	aeration_visible = enabled
	if _material != null: _material.set_shader_parameter("runoff_aeration_enabled", enabled)

func set_aeration_debug(enabled: bool) -> void:
	if _material != null: _material.set_shader_parameter("runoff_show_aeration", enabled)

func refresh_screen_shader() -> void:
	if _material == null:
		if _upstream_material != null: _update_upstream_caustics()
		return
	var grid_shader := load(LEGACY_GRID_SHADER) as Shader
	var needs_screen := caustics_visible or optics_visible
	if needs_screen and _screen_shader == null:
		_screen_shader = Shader.new()
		var insertion := grid_shader.code.find("\n") + 1
		_screen_shader.code = grid_shader.code.insert(insertion, "#define RUNOFF_SCREEN\n")
	var shader := _screen_shader if needs_screen else grid_shader
	if _material.shader != shader:
		var saved := {}
		for name in ["levels", "sea_level", "lattice_spacing", "sea_blend_distance", "show_crests", "show_grid",
				"normal_view", "runoff_normal_settings", "runoff_normal_sun", "runoff_ripple_wind", "runoff_surface_time", "runoff_ripple_motion",
				"runoff_ripple_wave_motion", "runoff_ripple_pattern", "runoff_ripple_mix_sign", "runoff_ripple_cell_shape", "runoff_ripple_map_time",
				"runoff_floor_field", "runoff_surface_state", "runoff_sea_approach", "runoff_wave_period", "runoff_wave_amplitudes",
				"runoff_thickness_view", "runoff_show_fresnel", "runoff_reflection_enabled", "runoff_reflection_strength",
			"runoff_sky_horizon", "runoff_sky_zenith", "runoff_reflection_sun", "runoff_reflection_sun_energy",
			"runoff_reflection_roughness",
			"runoff_aeration_enabled", "runoff_aeration_strength", "runoff_show_aeration",
				"shore_detail_ground", "shore_detail_enabled", "runoff_shore_lookup", "runoff_shore_layout", "runoff_shore_atlas"]:
			saved[name] = _material.get_shader_parameter(name)
		_material.shader = shader
		for name in saved: _material.set_shader_parameter(name, saved[name])
		if _ripple_slope_texture != null:
			_material.set_shader_parameter("runoff_ripple_slope_field", _ripple_slope_texture)
	if needs_screen:
		_material.set_shader_parameter("runoff_optics", optics_visible)
		_material.set_shader_parameter("runoff_thickness_view", _thickness_view)
		_material.set_shader_parameter("runoff_caustics", caustics_visible)
		var origin := bounds.position - Vector2.ONE * cell * 0.5
		var scale := Vector2.ONE / (Vector2(dimensions) * cell)
		_material.set_shader_parameter("runoff_caustic_field", _levels)
		_material.set_shader_parameter("runoff_caustic_frame", Vector4(origin.x, origin.y, scale.x, scale.y))
		_material.set_shader_parameter("runoff_caustic_cell", cell)
		update_caustic_light()

func set_caustic_debug(enabled: bool) -> void:
	if _wet_ground == null: return
	_caustic_debug = enabled
	_wet_ground.set_shader_param(&"ember_runoff_caustic_debug", enabled)
	if enabled: update_caustic_light()

func update_caustic_light() -> void:
	if _material == null:
		if _upstream_material != null: _update_upstream_caustics()
		return
	var has_sun := is_instance_valid(_caustic_sun)
	var direction := _caustic_sun.global_basis.z.normalized() if has_sun else Vector3(-0.4, 0.67, 0.63)
	update_surface_normals(direction)
	if reflection_visible: update_reflection_light()
	if is_instance_valid(_caustic_controller):
		if aeration_visible:
			_material.set_shader_parameter("runoff_aeration_strength", _caustic_controller.runoff_aeration_strength)
		if optics_visible:
			_material.set_shader_parameter("runoff_optics_visibility", _caustic_controller.runoff_optics_visibility)
			_material.set_shader_parameter("runoff_optics_refraction", _caustic_controller.runoff_optics_refraction)
		for parameter in CAUSTIC_PARAMETERS:
			var value: float = _caustic_controller.get(parameter)
			if _caustic_debug: _wet_ground.set_shader_param(parameter, value)
			if caustics_visible: _material.set_shader_parameter(parameter, value)
	if _caustic_debug:
		_wet_ground.set_shader_param(&"runoff_caustic_time", simulated_seconds)
		_wet_ground.set_shader_param(&"runoff_sun_direction", direction)
	if caustics_visible:
		_material.set_shader_parameter("runoff_caustic_time", simulated_seconds)
		_material.set_shader_parameter("runoff_sun_direction", direction)
		if has_sun:
			_material.set_shader_parameter("runoff_sun", _caustic_sun.light_color)
			_material.set_shader_parameter("runoff_sun_strength",
				smoothstep(0.04, 0.26, direction.y) * minf(_caustic_sun.light_energy, 1.6))

func update_reflection_light() -> void:
	if is_instance_valid(_caustic_controller):
		_material.set_shader_parameter("runoff_reflection_strength", Vector2(_caustic_controller.runoff_reflection_sky,
			_caustic_controller.runoff_reflection_glint))
		_material.set_shader_parameter("runoff_reflection_roughness", _caustic_controller.runoff_reflection_roughness)
	var sun_energy := 0.0
	if is_instance_valid(_caustic_sun) and _caustic_sun.is_visible_in_tree():
		var sun_y := _caustic_sun.global_basis.z.normalized().y
		sun_energy = _caustic_sun.light_energy * smoothstep(0.0, 0.10, sun_y)
		_material.set_shader_parameter("runoff_reflection_sun", _caustic_sun.light_color)
	_material.set_shader_parameter("runoff_reflection_sun_energy", sun_energy)
	_apply_water_sky_colors(_material)


func _sync_upstream_sky() -> void:
	if _upstream_material != null:
		_apply_water_sky_colors(_upstream_material)


func _apply_water_sky_colors(water_material: ShaderMaterial) -> void:
	if not is_instance_valid(_reflection_environment) or _reflection_environment.environment == null: return
	var environment := _reflection_environment.environment
	var horizon := environment.background_color
	var zenith := horizon
	var material: Material = environment.sky.sky_material if environment.sky != null else null
	if material is ProceduralSkyMaterial:
		horizon = material.sky_horizon_color
		zenith = material.sky_top_color
	elif material is ShaderMaterial and material.shader == EmberLights.SKY_SHADER:
		horizon = material.get_shader_parameter("horizon_color")
		zenith = material.get_shader_parameter("zenith_color")
	water_material.set_shader_parameter("runoff_sky_horizon", horizon)
	water_material.set_shader_parameter("runoff_sky_zenith", zenith)

func raster_road_top(road: MeshInstance3D, heights: PackedFloat32Array,
		grid_origin: Vector2, grid_step: float, grid_size: Vector2i) -> void:
	var pose := road.global_transform
	var faces := road.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := pose * faces[i]
		var b := pose * faces[i + 1]
		var c := pose * faces[i + 2]
		var origin := Vector2(a.x, a.z)
		var edge_b := Vector2(b.x, b.z) - origin
		var edge_c := Vector2(c.x, c.z) - origin
		var area := edge_b.cross(edge_c)
		if absf(area) < 0.00001: continue
		var low := origin + edge_b.min(edge_c).min(Vector2.ZERO)
		var high := origin + edge_b.max(edge_c).max(Vector2.ZERO)
		var first := Vector2i(((low - grid_origin) / grid_step).ceil()).max(Vector2i.ZERO)
		var last := Vector2i(((high - grid_origin) / grid_step).floor()).min(grid_size - Vector2i.ONE)
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var from_a := grid_origin + Vector2(x, z) * grid_step - origin
				var u := from_a.cross(edge_c) / area
				var v := edge_b.cross(from_a) / area
				if minf(u, v) < -0.00001 or u + v > 1.00001: continue
				var idx := z * grid_size.x + x
				var height := a.y + (b.y - a.y) * u + (c.y - a.y) * v
				heights[idx] = maxf(heights[idx], height)

func supported_road_edges(road: MeshInstance3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for name in ["RoadMasonry", "EmberRoadCurbs"]:
		var mesh := road.get_node_or_null(name) as MeshInstance3D
		if mesh != null and mesh.mesh != null and mesh.is_visible_in_tree(): result.append(mesh)
	return result

func sample_terrain(terrain: Terrain3D, lake_area: Rect2, shore_roads: Array[MeshInstance3D]) -> PackedFloat32Array:
	var count := dimensions.x * dimensions.y
	_bed_data.resize(count * 4)
	var road_heights := PackedFloat32Array()
	road_heights.resize(count)
	road_heights.fill(-INF)
	for road in shore_roads:
		raster_road_top(road, road_heights, bounds.position, cell, dimensions)
		for feature in supported_road_edges(road):
			raster_road_top(feature, road_heights, bounds.position, cell, dimensions)
	var initial := PackedFloat32Array()
	initial.resize(count * 4)
	var below_sea := PackedByteArray()
	below_sea.resize(count)
	var sea := PackedByteArray()
	sea.resize(count)
	var shore := PackedInt32Array()
	var seed := PackedInt32Array()
	for z in dimensions.y:
		for x in dimensions.x:
			var idx := z * dimensions.x + x
			var world := bounds.position + Vector2(x, z) * cell
			var height := terrain.data.get_surface_height(Vector3(world.x, 0, world.y))
			if is_finite(road_heights[idx]):
				height = maxf(height, road_heights[idx]) if is_finite(height) else road_heights[idx]
			if not is_finite(height):
				_bed_data[idx * 4] = source_level + 10.0
				_bed_data[idx * 4 + 3] = 1.0
				continue
			_bed_data[idx * 4] = height
			if height < sea_level - 0.005:
				below_sea[idx] = 1
				if x == 0 or z == 0 or x == dimensions.x - 1 or z == dimensions.y - 1:
					sea[idx] = 1
					shore.append(idx)
			if height < source_level - MIN_DRAW_DEPTH and lake_area.has_point(world):
				seed.append(idx)
	var next := 0
	while next < shore.size():
		var idx := shore[next]
		next += 1
		var x := idx % dimensions.x
		var z := floori(float(idx) / dimensions.x)
		for other in [idx - 1 if x > 0 else -1, idx + 1 if x + 1 < dimensions.x else -1,
			idx - dimensions.x if z > 0 else -1, idx + dimensions.x if z + 1 < dimensions.y else -1]:
			if other >= 0 and below_sea[other] == 1 and sea[other] == 0:
				sea[other] = 1
				shore.append(other)
	for idx in shore:
		var x := idx % dimensions.x
		var z := floori(float(idx) / dimensions.x)
		if x == 0 or z == 0 or x == dimensions.x - 1 or z == dimensions.y - 1:
			_bed_data[idx * 4 + 3] = 2.0
		var depth := maxf(0.0, sea_level - _bed_data[idx * 4])
		_bed_data[idx * 4 + 1] = depth
		initial[idx * 4] = depth
	_has_open_sea = not shore.is_empty()
	_seed_cells = 0
	for idx in seed:
		if sea[idx] == 0:
			var depth := source_level - _bed_data[idx * 4]
			_bed_data[idx * 4 + 1] = depth
			initial[idx * 4] = depth
			_seed_cells += 1
	if _seed_cells > 0:
		for idx in seed:
			if sea[idx] == 0: _bed_data[idx * 4 + 2] = 1.0 / _seed_cells
	_query = initial.duplicate()
	return initial

func make_patches() -> void:
	for z in range(0, dimensions.y - 1, CHUNK):
		for x in range(0, dimensions.x - 1, CHUNK):
			var limit := Vector2i(mini(x + CHUNK, dimensions.x - 1), mini(z + CHUNK, dimensions.y - 1))
			add_patch(Vector2i(x, z), limit)
	if _has_open_sea: add_sea_extension()

func add_patch(first: Vector2i, last: Vector2i) -> void:
	var low := INF
	var high := -INF
	var can_wet := false
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var index := (z * dimensions.x + x) * 4
			var height := _bed_data[index]
			low = minf(low, height)
			high = maxf(high, height)
			can_wet = can_wet or (_bed_data[index + 3] != 1.0 and height < source_level + 1.0)
	if not can_wet: return
	var count := last - first + Vector2i.ONE
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for z in count.y:
		for x in count.x:
			var grid := Vector2(first) + Vector2(x, z)
			var local := bounds.position + grid * cell
			vertices.append(Vector3(local.x, 0.0, local.y))
			uvs.append((grid + Vector2(0.5, 0.5)) / Vector2(dimensions))
			if x < count.x - 1 and z < count.y - 1:
				var vertex := z * count.x + x
				if terrain_aligned:
					# Use the same diagonal as Terrain3D's finest clipmap tiles.
					indices.append_array(PackedInt32Array([vertex, vertex + 1, vertex + count.x + 1,
						vertex, vertex + count.x + 1, vertex + count.x]))
				else:
					indices.append_array(PackedInt32Array([vertex, vertex + 1, vertex + count.x,
						vertex + 1, vertex + count.x + 1, vertex + count.x]))
	var start := bounds.position + Vector2(first) * cell
	var size := Vector2(last - first) * cell
	add_surface_piece(vertices, uvs, indices,
		AABB(Vector3(start.x, low - 0.05, start.y), Vector3(size.x, maxf(high, source_level) - low + 0.25, size.y)))

func add_sea_extension() -> void:
	# The inside row shares the simulation's exact lattice. Only the outside
	# rows get coarser and transition to the open sea datum.
	var limits := dimensions - Vector2i.ONE
	var extent := Vector2(limits)
	var reach := SEA_REACH_M / cell
	var blend := SEA_BLEND_M / cell
	var outside := PackedFloat32Array([0.0, blend * 0.5, blend, reach])
	var approach := PackedFloat32Array([0.0])
	for distance in range(2, int(SEA_APPROACH_M) + 1, 2):
		approach.append(float(distance) / cell)
	approach.append(reach)
	var along_x := PackedFloat32Array()
	var along_z := PackedFloat32Array()
	for x in dimensions.x: along_x.append(x)
	for z in dimensions.y: along_z.append(z)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	append_sea_patch(Vector2.ZERO, Vector2.RIGHT, Vector2.UP, along_x, approach if _wave_edge == 2 else outside, vertices, uvs, indices)
	append_sea_patch(Vector2(0.0, extent.y), Vector2.RIGHT, Vector2.DOWN, along_x, approach if _wave_edge == 3 else outside, vertices, uvs, indices)
	append_sea_patch(Vector2.ZERO, Vector2.DOWN, Vector2.LEFT, along_z, approach if _wave_edge == 0 else outside, vertices, uvs, indices)
	append_sea_patch(Vector2(extent.x, 0.0), Vector2.DOWN, Vector2.RIGHT, along_z, approach if _wave_edge == 1 else outside, vertices, uvs, indices)
	for side_x in [-1, 1]:
		for side_z in [-1, 1]:
			var corner := Vector2(extent.x if side_x > 0 else 0.0, extent.y if side_z > 0 else 0.0)
			var radial_x := approach if _wave_edge == (0 if side_x < 0 else 1) else outside
			var radial_z := approach if _wave_edge == (2 if side_z < 0 else 3) else outside
			append_sea_patch(corner, Vector2(side_x, 0.0), Vector2(0.0, side_z), radial_x, radial_z,
				vertices, uvs, indices)
	var start := bounds.position - Vector2.ONE * SEA_REACH_M
	var size := bounds.size + Vector2.ONE * (SEA_REACH_M * 2.0)
	var low := minf(sea_level, source_level) - 2.0
	var high := maxf(sea_level, source_level) + 2.0
	add_surface_piece(vertices, uvs, indices, AABB(Vector3(start.x, low, start.y),
		Vector3(size.x, high - low, size.y)))

func append_sea_patch(start: Vector2, axis_x: Vector2, axis_z: Vector2,
		distances_x: PackedFloat32Array, distances_z: PackedFloat32Array,
		vertices: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var first := vertices.size()
	var width := distances_x.size()
	var reverse := axis_x.cross(axis_z) < 0.0
	for z in distances_z.size():
		for x in width:
			var grid := start + axis_x * distances_x[x] + axis_z * distances_z[z]
			var local := bounds.position + grid * cell
			vertices.append(Vector3(local.x, 0.0, local.y))
			uvs.append((grid + Vector2(0.5, 0.5)) / Vector2(dimensions))
			if x < width - 1 and z < distances_z.size() - 1:
				var vertex := first + z * width + x
				var right := vertex + 1
				var down := vertex + width
				var diagonal := down + 1
				var b := down if reverse else right
				var c := right if reverse else down
				indices.append_array(PackedInt32Array([vertex, b, c, b, diagonal, c]))

func add_surface_piece(vertices: PackedVector3Array, uvs: PackedVector2Array,
		indices: PackedInt32Array, box: AABB) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.mesh = surface
	piece.material_override = _material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.custom_aabb = box
	piece.hide()
	_parts.append(piece)
	add_child(piece)

func _initialize_gpu(bed_bytes: PackedByteArray, initial: PackedByteArray,
		barrier_bytes: PackedByteArray, initial_flux: PackedByteArray,
		visual: PackedByteArray, show_profile: bool, wall_contact: PackedByteArray, detail_ground: PackedByteArray) -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		failure = "Runoff requires a RenderingDevice."
		return
	var spirv: RDShaderSPIRV
	if ResourceLoader.exists(KERNEL_PATH, "RDShaderFile"):
		var imported := load(KERNEL_PATH) as RDShaderFile
		spirv = imported.get_spirv() if imported != null else null
	else:
		var source := RDShaderSource.new()
		source.source_compute = FileAccess.get_file_as_string(KERNEL_PATH).replace("#[compute]", "")
		spirv = _rd.shader_compile_spirv_from_source(source)
	if spirv == null:
		failure = "Runoff compute shader is unavailable."
		return
	failure = spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not failure.is_empty(): return
	var shader := _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(shader)
	_handles.append_array([shader, _pipeline])
	var floor_texture := make_texture(bed_bytes)
	_floor.texture_rd_rid = floor_texture
	_state0 = make_texture(initial)
	_surface_state.texture_rd_rid = _state0
	_second_state = make_texture(initial)
	initial_flux.resize(initial.size())
	_discharge = make_texture(initial_flux)
	var render_bytes := PackedByteArray()
	render_bytes.resize(initial.size())
	var surface_id := make_texture(render_bytes)
	_barrier_texture = make_texture(barrier_bytes)
	_profile_texture = make_texture(visual)
	var wall_contact_texture := make_texture(wall_contact, _wall_contact_bounds.size)
	_wall_contacts.texture_rd_rid = wall_contact_texture
	var damp_bytes := PackedByteArray()
	damp_bytes.resize(dimensions.x * dimensions.y * 4)
	var shore := make_texture(damp_bytes, Vector2i.ZERO, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	_moisture.texture_rd_rid = shore
	var precise_bed := make_texture(detail_ground, _shore_detail_size, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT)
	damp_bytes.resize(_shore_detail_size.x * _shore_detail_size.y * 4)
	var precise_trace := make_texture(damp_bytes, _shore_detail_size, RenderingDevice.DATA_FORMAT_R32_SFLOAT)
	var shore_lookup := make_texture(_shore_page_table.to_byte_array(), _shore_lookup_size, RenderingDevice.DATA_FORMAT_R32G32_SFLOAT)
	_shore_detail_ground.texture_rd_rid = precise_bed
	_shore_detail_moisture.texture_rd_rid = precise_trace
	_shore_detail_lookup.texture_rd_rid = shore_lookup
	var region_bytes := PackedByteArray()
	region_bytes.resize(dimensions.x * dimensions.y)
	_water_region_texture = make_texture(region_bytes, Vector2i.ZERO, RenderingDevice.DATA_FORMAT_R8_UINT)
	var response := PackedFloat32Array()
	response.resize(32)
	response.fill(1.0)
	_water_region_physics = make_texture(response.to_byte_array(), Vector2i(16, 1), RenderingDevice.DATA_FORMAT_R32G32_SFLOAT)
	var state := [_state0, _second_state]
	for i in 2:
		var bindings: Array[RDUniform] = []
		var ids := [floor_texture, state[i], state[1 - i], _discharge, surface_id,
			_barrier_texture, _profile_texture, wall_contact_texture, shore, precise_bed, precise_trace, shore_lookup,
			_water_region_texture, _water_region_physics]
		for binding in ids.size():
			var uniform := RDUniform.new()
			uniform.binding = binding
			uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			uniform.add_id(ids[binding])
			bindings.append(uniform)
		var set_id := _rd.uniform_set_create(bindings, shader, 0)
		_sets.append(set_id)
		_handles.append(set_id)
	if not _pipeline.is_valid() or not _sets[0].is_valid() or not _sets[1].is_valid():
		failure = "Runoff GPU resources could not be initialized."
		return
	_levels.texture_rd_rid = surface_id
	_advance(0, Vector3.ZERO, show_profile)
	_gpu_ready.call_deferred()

func _gpu_ready() -> void:
	if _closed: return
	if _material != null:
		_material.set_shader_parameter("shore_detail_ground", _shore_detail_ground)
		apply_shore_layout(_material)
	if not Engine.is_editor_hint(): install_wet_ground()
	set_shore_detail_visible(_shore_detail_enabled)
	build_ms = (Time.get_ticks_usec() - _start_at) / 1000.0
	initialized = true
	set_draw_enabled(draw_enabled)
	update_caustic_light()
	if is_instance_valid(_caustic_controller):
		caustics_visible = _caustic_controller.runoff_caustic_enabled
		optics_visible = _caustic_controller.runoff_optics_enabled
		set_reflection_visible(_caustic_controller.runoff_reflection_enabled)
		set_aeration_visible(_caustic_controller.runoff_aeration_enabled)
		refresh_screen_shader()

func install_wet_ground() -> void:
	if not is_instance_valid(_shore_terrain) or _shore_terrain.material == null: return
	var ground := _shore_terrain.material
	var source := ground.shader_override.code if ground.shader_override_enabled and ground.shader_override != null \
		else RenderingServer.shader_get_code(ground.get_shader_rid())
	var shore_blend := false
	if _caustic_controller != null and _caustic_controller.get("nature_water_enabled") == true:
		const NATIVE_SHARPNESS := "float sharpness = fma(60., blend_sharpness, 4.);"
		shore_blend = source.count(NATIVE_SHARPNESS) == 1
		if shore_blend:
			source = source.replace(NATIVE_SHARPNESS, """
				// Soften the Terrain3D height blend around the authored lake.
				vec2 lake_outside = max(ember_lake_blend_bounds.xy - v_vertex.xz,
					v_vertex.xz - ember_lake_blend_bounds.zw);
				float outside_weight = smoothstep(0.0, 3.0, max(lake_outside.x, lake_outside.y));
				float sharpness = fma(60., blend_sharpness * outside_weight, 4.);
			""")
		else:
			push_warning("Runoff lake blend requires Terrain3D height blending.")
	var fragment := source.find("void fragment()")
	var finish := source.find("\n}", fragment)
	var header := source.find("\n")
	if fragment < 0 or finish < 0 or header < 0 or not source.contains("varying vec3 v_vertex;"):
		push_warning("Runoff wet ground requires a Terrain3D fragment with world-space v_vertex.")
		return
	var shader := Shader.new()
	shader.code = source.insert(finish, SHORE_FRAGMENT).insert(header + 1, SHORE_UNIFORMS)
	_dry_ground = ground
	_wet_ground = ground.duplicate() as Terrain3DMaterial
	_wet_ground.shader_override = shader
	_wet_ground.shader_override_enabled = true
	_shore_terrain.material = _wet_ground
	if _shore_foam != null: _shore_foam.bind_ground(_wet_ground)
	var origin := bounds.position - Vector2.ONE * cell * 0.5
	var scale := Vector2.ONE / (Vector2(dimensions) * cell)
	_wet_ground.set_shader_param(&"ember_runoff_moisture", _moisture)
	_wet_ground.set_shader_param(&"ember_runoff_moisture_frame", Vector4(origin.x, origin.y, scale.x, scale.y))
	_wet_ground.set_shader_param(&"ember_runoff_detail_moisture", _shore_detail_moisture)
	_wet_ground.set_shader_param(&"runoff_caustic_field", _levels)
	_wet_ground.set_shader_param(&"runoff_caustic_frame", Vector4(origin.x, origin.y, scale.x, scale.y))
	_wet_ground.set_shader_param(&"runoff_caustic_cell", cell)
	if shore_blend:
		var extents := _source_lake_area.grow(2.0)
		_wet_ground.set_shader_param(&"ember_lake_blend_bounds",
			Vector4(extents.position.x, extents.position.y, extents.end.x, extents.end.y))
	apply_shore_layout(_wet_ground)
	set_shore_wetness_visible(true)

func set_shore_wetness_visible(value: bool) -> void:
	if _wet_ground != null: _wet_ground.set_shader_param(&"ember_runoff_show_moisture", value)

func make_texture(bytes: PackedByteArray, extent := Vector2i.ZERO,
		data_format := RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT) -> RID:
	var format := RDTextureFormat.new()
	format.format = data_format
	var size := dimensions if extent == Vector2i.ZERO else extent
	format.width = size.x
	format.height = size.y
	format.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT)
	var handle := _rd.texture_create(format, RDTextureView.new(), [bytes])
	_handles.append(handle)
	return handle

func _process(delta: float) -> void:
	if not initialized: return
	if _upstream_material == null:
		if _material != null: _update_legacy_surface(delta)
	else:
		_surface_time += delta
		_upstream_material.set_shader_parameter("ember_surface_time", _surface_time)
		if _upstream_caustics:
			_upstream_material.set_shader_parameter("runoff_caustic_time", simulated_seconds)
		_caustic_light_poll -= delta
		if _caustic_light_poll <= 0.0:
			_update_upstream_caustics()
			_caustic_light_poll = 0.15
	_obstacle_poll -= delta
	if _obstacle_poll <= 0.0 and not _barriers.is_empty():
		_obstacle_poll = 0.1
		for i in _barriers.size():
			if _barrier_states[i] == barrier_state(_barriers[i]): continue
			RenderingServer.call_on_render_thread(_refresh_barriers.bind(build_barriers().to_byte_array()))
			active = true
			break
	if not active: return
	_accumulator = minf(_accumulator + delta * warmup_speed, 0.5)
	var pairs := mini(16, floori(_accumulator / (TIME_STEP * 2.0)))
	if pairs > 0:
		var advanced := TIME_STEP * 2.0 * pairs
		_accumulator -= advanced
		simulated_seconds += advanced
		var contact := _burst_contact if _burst_contact.z > 0.0 else _contact
		_burst_contact = Vector3.ZERO
		RenderingServer.call_on_render_thread(_advance.bind(pairs, contact, false,
			simulated_seconds - advanced, waves_enabled, _wet_ground != null, _regional_physics_active))
		if _shore_foam != null and draw_enabled:
			_shore_foam.advance(get_viewport().get_camera_3d(), simulated_seconds, surface_at)
	_contact.z = move_toward(_contact.z, 0.0, delta * _contact_release)
	var now := Time.get_ticks_msec()
	if query_enabled and now >= _query_at and not _query_in_flight:
		_query_at = now + (75 if _float_query_users > 0 else 350)
		sample_now()

func uses_upstream_surface() -> bool:
	return _upstream_material != null


func uses_integrated_water_contacts() -> bool:
	return uses_upstream_surface()


func water_surface_sample(point: Vector3) -> Dictionary:
	if not uses_upstream_surface(): return {"wet": false}
	var level := surface_at(point)
	return {"wet": is_finite(level), "position": Vector3(point.x, level, point.z),
		"block_world_size": _contact_unit}


func set_surface_footprints(footprints: Array[Dictionary]) -> void:
	if _upstream_material == null or footprints.is_empty() and not _has_surface_footprints:
		return
	_has_surface_footprints = not footprints.is_empty()
	_surface_contacts.update_footprints(footprints, 1.0, _set_surface_footprint_parameter, 1.5)


func _set_surface_footprint_parameter(key: String, value: Variant) -> void:
	if _upstream_material.get_shader_parameter(key) != value:
		_upstream_material.set_shader_parameter(key, value)


func set_shore_foam_profiles(profiles: PackedVector4Array) -> void:
	if is_instance_valid(_shore_foam): _shore_foam.set_profiles(profiles)


func emit_wading_footprint(support: Vector3, heading: Vector3, effort: float, unit: float, foot: String) -> void:
	if not initialized or not is_instance_valid(_shore_foam): return
	var level := surface_at(support)
	var depth := (level - support.y) / unit
	if not is_finite(level) or depth <= 0.035 or depth >= 0.65: return
	var direction := Vector2(heading.x, heading.z).normalized()
	if direction.is_zero_approx(): return
	var at := Vector3(support.x, level, support.z)
	var radius := lerpf(0.17, 0.28, effort) * unit
	var strength := lerpf(0.42, 0.72, effort) * (1.0 - 0.36 * smoothstep(0.27, 0.63, depth))
	var sample := sample_flotation(Vector2(at.x, at.z))
	var current := Vector2(sample.y, sample.z).limit_length(1.2)
	if _shore_foam.deposit_foot(at, direction, radius, strength, level - support.y, current):
		wading_footprint_emitted.emit(at, foot, strength)


func emit_moving_wake(at: Vector3, heading: Vector2, radius: float, speed: float, current: Vector2) -> bool:
	if not is_instance_valid(_shore_foam):
		return false
	return _shore_foam.deposit_mover(at, heading, radius, speed, current.limit_length(1.7))


func emit_surface_burst(point: Vector3, motion: Vector3, radius: float, intensity: float) -> bool:
	if not initialized or Engine.is_editor_hint() or radius <= 0.0 or intensity <= 0.0: return false
	var surface := water_surface_sample(point)
	if not surface.wet: return false
	var at: Vector3 = surface.position
	var level := sample_visible_flotation(Vector2(at.x, at.z))
	if not is_finite(level.x): return false
	var strength := clampf(intensity, 0.0, 1.0)
	if not disturb(at, maxf(0.9, motion.length()), lerpf(0.45, 1.25, strength), 1.10): return false
	if _contact.z >= _burst_contact.z: _burst_contact = _contact
	if not is_instance_valid(_surface_bursts):
		_surface_bursts = WaterBurst.new()
		_surface_bursts.name = "WaterBurst"
		add_child(_surface_bursts)
	at.y = level.x
	_surface_bursts.burst(at, motion, clampf(radius, 0.07, 0.90), strength, Vector2(level.y, level.z))
	surface_burst_emitted.emit(at, strength)
	return true


func disturb(world: Vector3, speed: float, strength := 1.0, decay := 1.0) -> bool:
	if speed < 0.15 or strength <= 0.0: return false
	var level := surface_at(world)
	if not is_finite(level) or world.y > level + 0.08 or world.y < level - 1.2: return false
	var point := (Vector2(world.x, world.z) - bounds.position) / cell
	var pressure := minf(speed * 0.025, 0.09) * strength
	_contact = Vector3(point.x, point.y, pressure)
	_contact_release = 0.7 * decay
	active = true
	return true


func set_water_region_ids(bytes: PackedByteArray) -> void:
	for i in bytes.size():
		if bytes[i] != 0: continue
		var index := i * 4
		if _bed_data[index + 2] > 0.0:
			bytes[i] = 4
		elif _bed_data[index + 1] > 0.0:
			bytes[i] = 1
		else:
			bytes[i] = 2
	RenderingServer.call_on_render_thread(_update_region_texture.bind(_water_region_texture, bytes))


func set_water_region_physics(settings: PackedFloat32Array, enabled: bool) -> void:
	_regional_physics_active = enabled
	if not enabled or settings == _regional_settings: return
	_regional_settings = settings
	RenderingServer.call_on_render_thread(_update_region_texture.bind(_water_region_physics, settings.to_byte_array()))


func _update_region_texture(texture: RID, bytes: PackedByteArray) -> void:
	if not _closed and texture.is_valid():
		_rd.texture_update(texture, 0, bytes)


func _refresh_barriers(bytes: PackedByteArray) -> void:
	_rd.texture_update(_barrier_texture, 0, bytes)

func _update_legacy_surface(delta: float) -> void:
	const WIND_DIRECTIONS := [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]
	_material.set_shader_parameter("runoff_surface_time", simulated_seconds)
	var ripple_seconds := simulated_seconds
	var pattern := 0
	if is_instance_valid(_caustic_controller):
		ripple_seconds *= _caustic_controller.runoff_normal_ripple_speed
		pattern = _caustic_controller.runoff_normal_ripple_pattern
		if pattern > 0 and pattern < 4 and _caustic_controller.runoff_normal_ripple_cell_blend < 1.0:
			_ripple_wave_motion.resize(9)
			for i in 9:
				var frequency := 1.4 + float(i) * 0.18
				var phase := ripple_seconds * frequency + float(i) * 0.7
				var second := sin(phase + 0.95)
				if pattern == 2:
					# Each standing component uses two rhythms blended over the surface.
					var rate := 0.71 + 0.35 * fposmod(float(i) * 0.618034, 1.0)
					second = sin(ripple_seconds * frequency * rate + 1.17 + float(i) * 1.33)
				elif pattern == 3:
					second = cos(phase)
				_ripple_wave_motion[i] = Vector2(sin(phase), second)
			_material.set_shader_parameter("runoff_ripple_wave_motion", _ripple_wave_motion)
	if pattern == 4:
		_material.set_shader_parameter("runoff_ripple_map_time", ripple_seconds)
	else:
		var ripple_phase := ripple_seconds * 1.7
		var second_phase := ripple_seconds * 2.31 + 0.62
		_material.set_shader_parameter("runoff_ripple_motion",
			Vector4(sin(ripple_phase), cos(ripple_phase), sin(second_phase), cos(second_phase)))
	var has_wind := waves_enabled and not _wave_energy.is_empty() and _wave_energy[2] > 0.0
	_material.set_shader_parameter("runoff_ripple_wind", WIND_DIRECTIONS[_wave_edge] if has_wind else Vector2.ZERO)
	if _caustic_debug: _wet_ground.set_shader_param(&"runoff_caustic_time", simulated_seconds)
	if caustics_visible:
		_material.set_shader_parameter("runoff_caustic_time", simulated_seconds)
	_caustic_light_poll -= delta
	if _caustic_light_poll <= 0.0:
		if Engine.is_editor_hint() and is_instance_valid(_caustic_controller):
			var enabled: bool = _caustic_controller.get("runoff_caustic_enabled")
			set_caustics_visible(enabled)
		update_caustic_light()
		_caustic_light_poll = 0.15

func _advance(pairs: int, contact := Vector3.ZERO, show_profile := false,
		start_time := 0.0, apply_wind := false, track_moisture := false, regional_physics := false) -> void:
	var commands := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(commands, _pipeline)
	var params := PackedFloat32Array([0.0, TIME_STEP, cell, source_rate, source_level,
		contact.x, contact.y, contact.z, start_time, _wave_period, float(_wave_edge)])
	var wave_start := params.size()
	params.resize(wave_start + WAVE_COMPONENTS)
	if apply_wind:
		for i in _wave_energy.size(): params[wave_start + i] = _wave_energy[i]
	params.append(float(_wall_contact_bounds.position.x))
	params.append(float(_wall_contact_bounds.position.y))
	params.append(sea_level)
	params.append(TIME_STEP * (pairs * 2) if track_moisture else 0.0)
	params.append(SHORE_TILE_CELLS)
	params.append(_shore_samples_in_cell)
	params.append(_shore_page_extent)
	params.append(_shore_atlas_columns)
	params.append(1.0 if terrain_aligned else 0.0)
	params.append(1.0 if regional_physics else 0.0)
	var constants := params.to_byte_array()
	for step in pairs * 2:
		constants.encode_float(32, start_time + (step + 1) * TIME_STEP)
		_rd.compute_list_bind_uniform_set(commands, _sets[step % 2], 0)
		for pass_id in 2:
			constants.encode_float(0, float(pass_id))
			_rd.compute_list_set_push_constant(commands, constants, constants.size())
			_rd.compute_list_dispatch(commands, ceili(dimensions.x / 8.0), ceili(dimensions.y / 8.0), 1)
			_rd.compute_list_add_barrier(commands)
	_rd.compute_list_bind_uniform_set(commands, _sets[0], 0)
	constants.encode_float(0, 3.0 if show_profile else 2.0)
	_rd.compute_list_set_push_constant(commands, constants, constants.size())
	_rd.compute_list_dispatch(commands, ceili(dimensions.x / 8.0), ceili(dimensions.y / 8.0), 1)
	if track_moisture and _shore_page_count > 0:
		_rd.compute_list_add_barrier(commands)
		constants.encode_float(0, 4.0)
		_rd.compute_list_set_push_constant(commands, constants, constants.size())
		var groups := ceili(_shore_page_extent / 8.0)
		_rd.compute_list_dispatch(commands, groups, groups, _shore_page_count)
	_rd.compute_list_end()

func sample_now() -> void:
	if not initialized or _query_in_flight: return
	_query_in_flight = true
	RenderingServer.call_on_render_thread(_sample.bind(_sample_generation, simulated_seconds))

func _sample(generation: int, state_time: float) -> void:
	var error := _rd.texture_get_data_async(_state0, 0, _got_sample.bind(generation, state_time))
	if error != OK: _query_in_flight = false

func _got_sample(bytes: PackedByteArray, generation: int, state_time: float) -> void:
	_receive_state.call_deferred(bytes.to_float32_array(), generation, state_time)

func _receive_state(values: PackedFloat32Array, generation: int, state_time: float) -> void:
	_query_in_flight = false
	if not _closed and generation == _sample_generation and values.size() == _bed_data.size():
		_query = values
		flotation_sample_time = state_time

func add_flotation_query() -> void:
	_float_query_users += 1
	_query_at = 0


func remove_flotation_query() -> void:
	_float_query_users = maxi(0, _float_query_users - 1)


func sample_flotation(point: Vector2) -> Vector4:
	# Return surface height, horizontal current and depth. Normalise only
	# usable wet corners so a dry bank never pulls the surface below the hull.
	var grid := (point - bounds.position) / cell
	var base := Vector2i(grid.floor())
	if _query.is_empty() or not Rect2i(Vector2i.ZERO, dimensions - Vector2i.ONE).has_point(base):
		return Vector4(-INF, 0, 0, 0)
	var ratio := grid - Vector2(base)
	var result := Vector4.ZERO
	var coverage := 0.0
	for z in 2:
		for x in 2:
			var index := ((base.y + z) * dimensions.x + base.x + x) * 4
			var depth := _query[index]
			if _bed_data[index + 3] == 1.0 or depth < MIN_DRAW_DEPTH: continue
			var weight := (ratio.x if x == 1 else 1.0 - ratio.x) * (ratio.y if z == 1 else 1.0 - ratio.y)
			result += Vector4(_bed_data[index] + depth, _query[index + 1], _query[index + 2], depth) * weight
			coverage += weight
	return result / coverage if coverage >= 0.5 else Vector4(-INF, 0, 0, 0)


func sample_visible_flotation(point: Vector2) -> Vector4:
	var water := sample_flotation(point)
	if not is_finite(water.x) or _surface_wave == null or not is_instance_valid(_caustic_controller): return water
	var grid := (point - bounds.position) / cell
	var corner := Vector2i(grid.floor())
	var mix_at := grid - Vector2(corner)
	var index := (corner.y * dimensions.x + corner.x) * 4
	# The GPU stores this weight per cell in ember_levels and samples it linearly.
	var top := lerpf(_marine_weight(index), _marine_weight(index + 4), mix_at.x)
	var bottom := index + dimensions.x * 4
	var marine := lerpf(top, lerpf(_marine_weight(bottom), _marine_weight(bottom + 4), mix_at.x), mix_at.y)
	var region: String = _caustic_controller.nature_region_at(Vector3(point.x, water.x, point.y), water.x)
	var region_data: Dictionary = _caustic_controller.nature_region_labels.get(region, {})
	var region_id := int(region_data.get("id", 1 if marine > 0.5 else 2))
	var view := get_viewport().get_camera_3d()
	var eye := point if view == null else Vector2(view.global_position.x, view.global_position.z)
	var wave := _surface_wave.displacement(point, marine, water.w, region_id, eye, _surface_time)
	var datum: float = _upstream_material.get_shader_parameter("ember_lake_level") if region_id == 4 else sea_level
	if region_id in [1, 4] and water.w < 1.05 and absf(water.x - datum) < 0.44:
		var step_x := Vector2(cell, 0.0)
		var step_z := Vector2(0.0, cell)
		var grade := Vector2(_coarse_bed_at(point + step_x) - _coarse_bed_at(point - step_x),
			_coarse_bed_at(point + step_z) - _coarse_bed_at(point - step_z))
		wave += _surface_wave.shore_lift(point, datum - _coarse_bed_at(point), grade, water.w, region_id, _surface_time, cell)
	return water + Vector4(wave, 0.0, 0.0, wave)


func _coarse_bed_at(point: Vector2) -> float:
	var grid := (point - bounds.position) / cell
	grid = grid.clamp(Vector2.ZERO, Vector2(dimensions - Vector2i.ONE))
	var corner := Vector2i(grid.floor()).min(dimensions - Vector2i(2, 2))
	var fraction := grid - Vector2(corner)
	var index := (corner.y * dimensions.x + corner.x) * 4
	var lower := lerpf(_bed_data[index], _bed_data[index + 4], fraction.x)
	var upper := index + dimensions.x * 4
	return lerpf(lower, lerpf(_bed_data[upper], _bed_data[upper + 4], fraction.x), fraction.y)


func _marine_weight(index: int) -> float:
	return smoothstep(0.1, 0.9, _bed_data[index + 1]) if _bed_data[index + 2] == 0.0 else 0.0


func sample_at(point: Vector2) -> Vector4:
	var pos := Vector2i(((point - bounds.position) / cell).round())
	if pos.x < 0 or pos.y < 0 or pos.x >= dimensions.x or pos.y >= dimensions.y: return Vector4.ZERO
	var index := (pos.y * dimensions.x + pos.x) * 4
	if _query.is_empty() or _bed_data[index + 3] == 1.0: return Vector4.ZERO
	return Vector4(_query[index], _query[index + 1], _query[index + 2], _query[index + 3])

func surface_at(point: Vector3) -> float:
	var flat := Vector2(point.x, point.z)
	var depth := sample_at(flat).x
	if depth < MIN_DRAW_DEPTH: return -INF
	var pos := Vector2i(((flat - bounds.position) / cell).round())
	return _bed_data[(pos.y * dimensions.x + pos.x) * 4] + depth

func diagnostics() -> Dictionary:
	var volume := 0.0
	var wet := 0
	var sea_contact := 0
	for z in range(1, dimensions.y - 1):
		for x in range(1, dimensions.x - 1):
			var i := z * dimensions.x + x
			var idx := i * 4
			if _bed_data[idx + 3] > 0.5: continue
			var depth := _query[idx]
			volume += depth * cell * cell
			if depth < MIN_DRAW_DEPTH: continue
			wet += 1
			if _query[idx + 1] * _query[idx + 1] + _query[idx + 2] * _query[idx + 2] < 0.0025: continue
			for neighbor in [i - 1, i + 1, i - dimensions.x, i + dimensions.x]:
				if _bed_data[neighbor * 4 + 3] > 1.5:
					sea_contact += 1
					break
	return {"grid":str(dimensions), "chunks":_parts.size(), "wet_land_cells":wet,
		"source_cells":_seed_cells, "volume_m3":volume, "moving_cells_at_sea":sea_contact,
		"seconds":simulated_seconds, "build_ms":build_ms, "seed_loaded":seed_loaded,
		"shore_bake_loaded":shore_bake_loaded}

func save_seed(path: String) -> Error:
	if not initialized or _seed_key.is_empty(): return ERR_UNCONFIGURED
	RenderingServer.call_on_render_thread(_capture_seed)
	var snapshot: Array = await seed_captured
	var data: PackedByteArray = snapshot[0]
	var flux: PackedByteArray = snapshot[1]
	if data.size() != dimensions.x * dimensions.y * 16 or data.size() != flux.size(): return ERR_FILE_CORRUPT
	var image := Image.create_from_data(dimensions.x, dimensions.y, false, Image.FORMAT_RGBAF, data)
	seed_outlet_discharge_m3_s = sea_discharge(flux.to_float32_array())
	image.set_meta("runoff_key", _seed_key)
	image.set_meta("runoff_flux", flux.compress(FileAccess.COMPRESSION_ZSTD))
	image.set_meta("runoff_sea_discharge", seed_outlet_discharge_m3_s)
	image.set_meta("runoff_shore_key", _shore_bake_key)
	image.set_meta("runoff_shore_ground", snapshot[2])
	var pending := "%s.%d.%d.pending.res" % [path.get_basename(), OS.get_process_id(), Time.get_ticks_usec()]
	var error := ResourceSaver.save(image, pending, ResourceSaver.FLAG_COMPRESS)
	if error == OK: error = DirAccess.rename_absolute(pending, path)
	if error != OK and FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
	return error

func sea_discharge(flux: PackedFloat32Array) -> float:
	var total := 0.0
	var steps := [1, -1, dimensions.x, -dimensions.x]
	for z in range(1, dimensions.y - 1):
		for x in range(1, dimensions.x - 1):
			var cell_index := z * dimensions.x + x
			if _bed_data[cell_index * 4 + 3] > 0.5: continue
			for direction in 4:
				if _bed_data[(cell_index + steps[direction]) * 4 + 3] > 1.5:
					total += flux[cell_index * 4 + direction]
	return total

func _capture_seed() -> void:
	var data := _rd.texture_get_data(_state0, 0)
	var flux := _rd.texture_get_data(_discharge, 0)
	var shore_ground := _rd.texture_get_data(_shore_detail_ground.texture_rd_rid, 0)
	_deliver_seed.call_deferred(data, flux, shore_ground)

func _deliver_seed(data: PackedByteArray, flux: PackedByteArray, shore_ground: PackedByteArray) -> void:
	seed_captured.emit(data, flux, shore_ground)

func set_draw_enabled(value: bool) -> void:
	draw_enabled = value
	if not value and _wet_ground != null:
		_wet_ground.set_shader_param(&"ember_beach_foam_enabled", false)
	var has_material := _material != null or _upstream_material != null
	for part in _parts: part.visible = initialized and value and has_material

func set_grid_visible(value: bool) -> void:
	if _material != null: _material.set_shader_parameter("show_grid", value)

func _exit_tree() -> void:
	_closed = true
	if is_instance_valid(_shore_terrain) and _wet_ground != null:
		restore_ground.call_deferred(weakref(_shore_terrain), _wet_ground, _dry_ground)
	RenderingServer.call_on_render_thread(_release.bind(_handles,
		[_levels, _floor, _surface_state, _moisture, _shore_detail_ground, _shore_detail_moisture, _shore_detail_lookup, _wall_contacts]))

static func restore_ground(reference: WeakRef, wet: Terrain3DMaterial, dry: Terrain3DMaterial) -> void:
	var land := reference.get_ref() as Terrain3D
	if is_instance_valid(land) and land.is_inside_tree() and land.material == wet:
		land.material = dry

static func _release(handles: Array[RID], textures: Array) -> void:
	var device := RenderingServer.get_rendering_device()
	if device == null: return
	for texture in textures: texture.texture_rd_rid = RID()
	for i in range(handles.size() - 1, -1, -1):
		if handles[i].is_valid(): device.free_rid(handles[i])
