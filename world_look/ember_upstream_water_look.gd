extends RefCounted
## Map-owned authoring values and shared setup for the GodotSSRWater surface.

const SSR := preload("res://world_look/upstream/godot_ssr_water/material.tres")
const ISLAND_SSR := preload("res://world_look/upstream/godot_ssr_water/island_water.gdshader")
const Watercourse := preload("res://addons/ember_import/ember_native_watercourse.gd")
const TerrainPlan := preload("res://scripts/ember_terrain_plan_resource.gd")
const DEFAULT_OPTIONS := {
	"sun-glints": true, "lake-style": true, "river-demo-optics": true,
	"river-wave-filter": true, "river-stable-flow": true, "river-unified-flow": true,
	"flow-caustics": true,
}
const USER_PRESETS := "user://ember_nature_looks.cfg"
const STYLIZED_STUDY := "--stylized-water-study"
const SCATTER_LOOK := "--scatter-water-look"
const EMBER_WATER_LOOK := "--ember-water-look"
const SCATTER_RIVER_MATERIAL := "res://addons/terrain3d_scatter/materials/river_water.tres"
const PREVIOUS_FOAM_DEFAULT := Color(0.82, 0.93, 0.94)

const WATER := {
	"Солнечный блик": {
		"water_glint_strength": ["Сила блика", 0.0, 3.0, 0.01],
		"ember_glint_coverage": ["Размер блика", 0.0, 1.0, 0.01],
		"water_glint_edge_softness": ["Мягкость края", 0.0, 1.0, 0.01],
		"ember_glint_crest_bias": ["Привязка к гребням", 0.0, 1.0, 0.01],
		"water_glint_tint": ["Оттенок блика"],
		"water_glint_shore_fade": ["Ослабление у берега", 0.0, 1.0, 0.01],
	},
	"Цвет и глубина": {
		"color_shallow": ["Мелководье"],
		"color_deep": ["Глубокая вода"],
		"water_color_start_m": ["Начало перехода, м", 0.0, 15.0, 0.05],
		"max_visible_depth": ["Цвет глубины с, м", 0.1, 45.0, 0.05],
		"water_color_softness": ["Мягкость перехода", 0.0, 1.0, 0.01],
		"transparency": ["Прозрачность у поверхности", 0.0, 1.0, 0.01],
		"water_density": ["Оптическая плотность", 0.0, 6.0, 0.05],
		"refraction_intensity": ["Преломление", 0.0, 0.8, 0.01],
	},
	"Рассеяние света": {
		"water_scatter_color": ["Цвет света в толще"],
		"water_scatter_strength": ["Сила рассеяния", 0.0, 2.0, 0.01],
		"water_scatter_range_m": ["Глубина рассеяния, м", 0.1, 12.0, 0.05],
		"water_caustic_gain": ["Световой рисунок на дне", 0.0, 2.0, 0.01],
	},
	"Отражение и кромка": {
		"water_sky_reflection": ["Отражение неба", 0.0, 1.0, 0.01],
		"water_cloud_reflection": ["Контраст облаков в отражении", 0.0, 1.0, 0.01],
		"ssr_mix_strength": ["Отражение объектов", 0.0, 1.0, 0.01],
		"water_fresnel": ["Усиление отражения под углом", 0.0, 1.0, 0.01],
		"water_reflection_softness": ["Мягкость отражения", 0.0, 1.0, 0.01],
	},
}
# Keep these after WATER in the shader's optical layout.
const FOAM_APPEARANCE := {
	"border_color": ["Цвет пены"],
	"water_foam_strength": ["Общая сила пены", 0.0, 2.0, 0.01],
	"water_foam_width": ["Ширина контакта и масштаб пенных разводов, ×", 0.25, 2.0, 0.01],
	"water_contact_foam": ["Пена вокруг предметов", 0.0, 2.0, 0.01],
}
const SEA_FOAM_FIELDS := [
	"foam_break_threshold", "foam_break_variation", "foam_break_duration",
	"foam_return_speed", "foam_return_reach_m", "foam_return_variation", "foam_return_stretch",
	"foam_return_thinning", "foam_return_lifetime",
]
const FOAM_PROFILE_ROWS := 8
const FOAM := {
	"Пена — кромка воды": {
		"foam_edge_strength": ["Яркость полоски", 0, 1.5, 0.01, 0.58],
		"foam_edge_depth_m": ["Толщина полоски по глубине, м", 0.012, 0.26, 0.002, 0.058],
		"foam_edge_softness": ["Мягкость полоски", 0.18, 1, 0.01, 0.66],
		"foam_edge_irregularity": ["Неровность полоски", 0, 0.85, 0.01, 0.24],
		"foam_edge_activity": ["Насколько полоска зависит от волны", 0, 1, 0.01, 0.68],
		"foam_edge_attach": ["Переход полоски в разводы", 0, 2, 0.01, 0.9],
	},
	"Пена — гребень и разводы": {
		"foam_crest_strength": ["Количество пены в разводах", 0, 2, 0.01, 1],
		"foam_crest_rate": ["Скорость появления пены, 1/с", 0, 28, 0.25, 11.5],
		"foam_break_threshold": ["Порог обрушения, ×", 0.25, 2, 0.01, 1],
		"foam_break_variation": ["Разница между участками гребня, ×", 0, 2, 0.01, 1],
		"foam_break_duration": ["Длительность обрушения, ×", 0.25, 2.6, 0.01, 1],
		"foam_pattern_reach_m": ["Глубина раскрытия разводов, м", 0.05, 0.9, 0.01, 0.24],
		"foam_cell_size_m": ["Размер ячеек, м", 0.2, 1.7, 0.01, 0.62],
		"foam_thread_width": ["Толщина прожилок, ×", 0.35, 1.8, 0.01, 1],
		"foam_cell_warp": ["Неровность ячеек, ×", 0, 2.5, 0.01, 1],
		"foam_pattern_flow": ["Как сильно волна меняет рисунок, ×", 0, 2.5, 0.01, 1],
	},
	"Пена — откат и распад": {
		"foam_return_speed": ["Скорость выноса от берега, ×", 0, 2.5, 0.01, 1],
		"foam_return_reach_m": ["Глубина выноса, м", 0.25, 2.2, 0.01, 1.02],
		"foam_return_variation": ["Разница скорости между прожилками, ×", 0, 2, 0.01, 1],
		"foam_return_stretch": ["Вытягивание прожилок, ×", 0, 2.5, 0.01, 1],
		"foam_return_thinning": ["Истончение прожилок, ×", 0, 2.5, 0.01, 1],
		"foam_return_lifetime": ["Время жизни на откате, ×", 0.25, 3, 0.01, 1],
		"foam_lifetime": ["Общее время жизни, ×", 0.2, 3, 0.01, 1],
		"foam_dissolution": ["Скорость распада, ×", 0, 3, 0.01, 1],
	},
	"Пена — видимость и тень": {
		"foam_contrast": ["Контраст рисунка", 0.45, 3, 0.01, 1.65],
		"foam_visibility_floor": ["Порог видимости тонких остатков", 0, 0.29, 0.005, 0.05],
		"foam_shadow_strength": ["Сила тени под пеной", 0, 0.7, 0.01, 0.26],
		"foam_shadow_range_m": ["Глубина тени, м", 0.15, 2, 0.01, 0.78],
	},
	"Пена — отдельные источники": {
		"foam_ocean_crest_amount": ["Пена на гребнях вне берега, ×", 0, 2, 0.01, 1],
		"foam_native_air_amount": ["Пена от пузырьков воды, ×", 0, 2, 0.01, 1],
		"foam_foot_amount": ["Следы шагов в воде, ×", 0, 2, 0.01, 1],
		"foam_channel_amount": ["Пена в основном русле", 0, 1, 0.01, 0],
	},
}

const MOTION := {
	"Фоновые волны": {
		"wave_height": ["Высота волн, ×", 0.0, 2.0, 0.01, 1.0],
		"wave_length": ["Длина волн, ×", 0.5, 3.0, 0.01, 1.0],
		"wave_direction": ["Поворот волн, °", -180.0, 180.0, 1.0, 0.0],
		"wave_speed": ["Скорость волн, ×", 0.0, 2.0, 0.01, 1.0],
	},
	"Рябь и течение поверхности": {
		"ripple_strength": ["Сила мелкой ряби, ×", 0.0, 2.0, 0.01, 1.0],
		"ripple_speed": ["Скорость мелкой ряби, ×", 0.0, 2.0, 0.01, 1.0],
		"normal_speed": ["Скорость слоя нормалей, ×", 0.0, 2.0, 0.01, 1.0],
		"flow_speed": ["Скорость видимого течения, ×", 0.0, 3.0, 0.01, 1.0],
		"flow_direction": ["Поворот видимого течения, °", -180.0, 180.0, 1.0, 0.0],
		"wind_strength": ["Влияние ветра на поверхность, ×", 0.0, 2.0, 0.01, 1.0],
	},
	"Кромка воды": {
		"foam_softness": ["Сглаживание линии, ×", 0.1, 2.0, 0.01, 1.0],
	},
	"Прибой": {
		"surf_wobble": ["Неровность белой линии", 0.0, 0.65, 0.01, 0.23],
		"surf_opacity": ["Яркость рисунка", 0.0, 1.0, 0.01, 0.66],
		"surf_reach": ["Граница рисунка по глубине, м", 0.08, 1.8, 0.01, 0.46],
		"surf_cell_size": ["Размер ячеек, м", 0.16, 2.0, 0.01, 0.53],
		"surf_motion": ["Скорость рисунка, ×", 0.0, 3.0, 0.05, 0.8],
	},
	"Контакт с водой": {
		"contact_strength": ["Сила давления объектов, ×", 0.0, 5.0, 0.01, 2.8],
		"contact_decay": ["Затухание воздействия после контакта, ×", 0.25, 3.0, 0.01, 1.0],
	},
	"Морской ветер в решателе": {
		"sea_wind_height": ["Высота входной волны моря, м", 0.0, 1.5, 0.01, 0.65],
		"sea_wind_period": ["Период входной волны моря, с", 3.0, 12.0, 0.1, 6.0],
	},
	"Физика воды": {
		"contact_wave_speed": ["Скорость распространения волн, ×", 0.6, 1.35, 0.01, 1.0],
		"contact_wave_damping": ["Затухание волн и сопротивление потоку, ×", 0.4, 2.5, 0.01, 1.0],
	},
}
# Row order matches island_water.gdshader. Row zero supplies defaults outside
# authored regions; other rows inherit the common values and then their type.
const REGION_LIMIT := 16
const MOTION_KEYS := [
	"wave_height", "wave_length", "wave_direction", "wave_speed",
	"ripple_strength", "ripple_speed", "normal_speed", "flow_speed",
	"flow_direction", "wind_strength", "foam_softness", "surf_wobble",
	"surf_opacity", "surf_reach", "surf_cell_size", "surf_motion",
]
const REGION_DEFAULTS := {
	"sea": {"wave_height": 0.68, "wave_speed": 0.68},
	"lakes": {"wave_height": 0.55, "wave_speed": 0.46, "ripple_speed": 0.36, "normal_speed": 0.55,
		"foam_edge_strength": 0.22, "foam_edge_activity": 0.87},
	"rivers": {"foam_edge_strength": 0.54, "foam_edge_activity": 0.22},
}
const COMMON_REGION := "all"
const REGION_LIST := {
	"all": {"label": "Общее для карты", "id": 0},
	"sea": {"label": "Море", "id": 1},
	"lakes": {"label": "Все озёра", "id": 2},
	"rivers": {"label": "Все реки и каналы", "id": 3},
}
const LOCAL_WORLDS := "user://ember_world_look.cfg"

const ATMOSPHERE := {
	"Дальняя дымка": {
		"fog_enabled": ["Дымка", true],
		"fog_light_color": ["Цвет дымки"],
		"fog_strength": ["Плотность дымки", 0.0, 1.0, 0.01],
		"fog_depth_begin": ["Начало дымки, м", 0.0, 240.0, 1.0],
		"fog_depth_end": ["Полная дымка с, м", 1.0, 800.0, 1.0],
		"fog_sky_affect": ["Затухание неба за дымкой", 0.0, 1.0, 0.01],
		"fog_aerial": ["Цвет неба в дымке", 0.0, 1.0, 0.01],
		"fog_sun_scatter": ["Свет солнца в дымке", 0.0, 1.0, 0.01],
	},
	"Объёмный свет": {
		"volumetric_fog_enabled": ["Объёмный туман", true],
		"volumetric_fog_albedo": ["Цвет объёмного тумана"],
		"volumetric_fog_density_m": ["Плотность, 1/м", 0.0, 0.04, 0.0005],
		"volumetric_fog_range_m": ["Дальность, м", 12.0, 240.0, 1.0],
		"volumetric_anisotropy": ["Свет навстречу камере", -0.9, 0.9, 0.01],
		"volumetric_sky_affect": ["Объёмный свет поверх неба", 0.0, 1.0, 0.01],
		"light_volumetric_fog_energy": ["Сила солнца / луны в тумане", 0.0, 8.0, 0.05],
		"sky_sunbeam_strength": ["Просветы между облаками", 0.0, 2.0, 0.05],
	},
	"Облака": {
		"sky_clouds_enabled": ["Облака", true],
		"sky_cloud_highlight": ["Цвет на свету"],
		"sky_cloud_shade": ["Цвет в тени"],
		"sky_cloud_cover": ["Облачность", 0.1, 0.95, 0.01],
		"sky_cloud_speed_m": ["Скорость, м/с", 0.0, 16.0, 0.25],
		"sky_cloud_shadow_strength": ["Тень от облаков", 0.0, 0.65, 0.01],
	},
}


static func install(water: Node, options: Dictionary, with_caustics: bool) -> ShaderMaterial:
	var runoff: Node = water.runoff
	var material := SSR.duplicate() as ShaderMaterial
	material.shader = ISLAND_SSR
	var arguments := OS.get_cmdline_user_args()
	if STYLIZED_STUDY in arguments:
		material.set_shader_parameter("ember_stylized_water_study", true)
	elif SCATTER_LOOK in arguments:
		set_scatter_look(material, true)
	elif EMBER_WATER_LOOK not in arguments and water.get("nature_scatter_island_look") == true:
		set_scatter_look(material, true, true)
	# The demo draws at -128. On the island that can place the surface before
	# the seabed at the boundary between the runoff and the sea extension.
	material.render_priority = int(options.get("water-priority", 1)) if options.has("out") else 1
	for parameter in ["surface_normals_a", "surface_normals_b"]:
		var normal_map := material.get_shader_parameter(parameter) as NoiseTexture2D
		var filtered := normal_map.duplicate() as NoiseTexture2D
		filtered.generate_mipmaps = true
		material.set_shader_parameter(parameter, filtered)
	material.set_shader_parameter("color_shallow", Color(0.032, 0.31, 0.39))
	material.set_shader_parameter("color_deep", Color(0.12, 0.37, 0.49))
	material.set_shader_parameter("transparency", 0.51)
	material.set_shader_parameter("roughness", 0.37)
	material.set_shader_parameter("ember_drawn_sun_glints", options.has("sun-glints"))
	material.set_shader_parameter("ember_lake_refraction", options.has("lake-style"))
	var lake := water.get_node_or_null(water.get("runoff_source")) as MeshInstance3D
	if lake != null and lake.mesh != null:
		var footprint := lake.global_transform * lake.mesh.get_aabb()
		material.set_shader_parameter("ember_lake_bounds",
			Vector4(footprint.position.x, footprint.position.z, footprint.end.x, footprint.end.z))
		material.set_shader_parameter("ember_lake_level", runoff.source_level)
	material.set_shader_parameter("ssr_resolution", 0.6)
	material.set_shader_parameter("ssr_max_travel", 17.0)
	material.set_shader_parameter("ssr_max_diff", 0.50)
	material.set_shader_parameter("ssr_mix_strength", 0.46)
	material.set_shader_parameter("ssr_screen_border_fadeout", 0.28)
	material.set_shader_parameter("refraction_intensity", 0.16)
	material.set_shader_parameter("surface_texture_roughness", 0.12)
	material.set_shader_parameter("border_color", Color.WHITE)
	if options.has("lake-style") or options.has("river-unified-flow") or options.has("flow-caustics") \
			or options.has("river-demo-optics") or options.has("river-wave-filter") or options.has("river-stable-flow") \
			or options.has("optics-review") or options.has("river-wave-review") or options.has("river-zigzag-review"):
		var field := _river_optics_mask(water, runoff)
		var river_mask: ImageTexture = field.get("optics")
		water.nature_region_labels = field.get("regions", REGION_LIST.duplicate(true))
		water.nature_region_field = field.get("ids")
		if water.nature_region_field != null:
			material.set_shader_parameter("ember_region_ids", ImageTexture.create_from_image(water.nature_region_field))
			runoff.set_water_region_ids(water.nature_region_field.get_data())
		if river_mask != null:
			material.set_shader_parameter("ember_river_optics_mask", river_mask)
			material.set_shader_parameter("ember_river_demo_optics", options.has("river-demo-optics"))
			material.set_shader_parameter("ember_river_wave_filter", options.has("river-wave-filter"))
			material.set_shader_parameter("ember_river_stable_flow", options.has("river-stable-flow"))
			material.set_shader_parameter("ember_river_continuous_flow", options.has("river-unified-flow"))
			material.set_shader_parameter("ember_caustic_flow", options.has("flow-caustics"))
	var map: EmberMapLoader = water.map
	material.set_shader_parameter("water_light_unit", maxf(map.imported_tile_size, 0.01))
	map.bind_water_sky(material)
	water.nature_material_defaults = material_defaults(material)
	runoff.use_upstream_surface(material, with_caustics)
	water.refresh_nature_regions()
	return material


static func set_scatter_look(material: ShaderMaterial, enabled: bool, stock_optics := false) -> bool:
	var needs_foam: bool = material.get_shader_parameter("ember_scatter_foam_lace") == null
	var needs_normals: bool = stock_optics and material.get_shader_parameter("ember_scatter_normal_a") == null
	if enabled and (needs_foam or needs_normals):
		var reference := load(SCATTER_RIVER_MATERIAL) as ShaderMaterial
		if reference == null:
			return false
		var noise := reference.get_shader_parameter("foam_noise") as Texture2D
		var lace := reference.get_shader_parameter("foam_lace") as Texture2D
		if noise == null or lace == null:
			return false
		material.set_shader_parameter("ember_scatter_foam_noise", noise)
		material.set_shader_parameter("ember_scatter_foam_lace", lace)
		if needs_normals:
			var normal_a := reference.get_shader_parameter("normal_a") as Texture2D
			var normal_b := reference.get_shader_parameter("normal_b") as Texture2D
			if normal_a == null or normal_b == null:
				return false
			material.set_shader_parameter("ember_scatter_normal_a", normal_a)
			material.set_shader_parameter("ember_scatter_normal_b", normal_b)
			material.set_shader_parameter("ember_scatter_absorption", reference.get_shader_parameter("absorption"))
			material.set_shader_parameter("ember_scatter_turbidity", reference.get_shader_parameter("turbidity"))
	material.set_shader_parameter("ember_scatter_water_look", enabled)
	material.set_shader_parameter("ember_scatter_stock_optics", enabled and stock_optics)
	return true


static func _river_optics_mask(water: Node, runoff: Node) -> Dictionary:
	# All inland watercourses share one field. The old river-only footprint
	# remains available for the reference material and its optics.
	var courses: Array[Dictionary] = []
	var canals: Array[PackedVector2Array] = []
	var canal_padding: Array[PackedVector2Array] = []
	var props := water.map.get_node("Props") as Node3D
	var step: float = runoff.cell
	var last_bake := Time.get_ticks_msec()
	var regions := REGION_LIST.duplicate(true)
	var plan: Resource = TerrainPlan.read(water.map)
	var links := {}
	var canal_inlets := {}
	if plan != null:
		for record: Dictionary in plan.regions:
			if record.get("kind") != "river" or not record.get("enabled", true): continue
			var id: String = record.get("id", "")
			var join: Dictionary = record.get("river_join", {})
			var host: String = join.get("host", "")
			var source: String = record.get("native_water", {}).get("source_host", "")
			if not source.is_empty(): links[id] = source
			if host.begins_with("@/"):
				var inlet: float = join.get("fraction", 0.0)
				if not canal_inlets.has(host) or absf(inlet - 0.5) >= absf(float(canal_inlets[host]) - 0.5):
					canal_inlets[host] = inlet
					links[host] = id
	var lake := water.get_node_or_null(water.get("runoff_source")) as MeshInstance3D
	if lake != null:
		regions["lake:" + str(lake.name)] = {"label": str(lake.name).replace("Озеро", " озеро"),
			"id": 4, "parent": "lakes"}
	for path: Path3D in props.find_children("*", "Path3D", true, false):
		var polygon: PackedVector2Array = path.get_meta(Watercourse.FOOTPRINT, PackedVector2Array())
		var is_canal := path.has_meta(Watercourse.LEGACY)
		if polygon.size() < 3 or path.curve == null: continue
		if not is_canal and str(path.get_meta(Watercourse.TAG, "")).is_empty(): continue
		if is_canal:
			canals.append(polygon)
			canal_padding.append_array(Geometry2D.offset_polygon(polygon, step * 2.0))
		var authored_id := str(path.get_meta(Watercourse.TAG, ""))
		if authored_id.is_empty(): authored_id = "@/" + str(props.get_path_to(path))
		var reverse := is_canal and float(canal_inlets.get(authored_id, 0.0)) > 0.5
		var axis := _river_flow_axis(path, reverse)
		if axis.get_baked_length() > step:
			var key := "course:" + str(props.get_path_to(path))
			var region := 3
			if regions.size() < REGION_LIMIT:
				region = regions.size()
				# Slot 4 belongs to the source lake, if this map has one.
				regions[key] = {"label": str(path.name).replace("_", " "), "id": region, "parent": "rivers"}
			var start := path.to_global(path.curve.sample_baked(0.0))
			var finish := path.to_global(path.curve.sample_baked(path.curve.get_baked_length()))
			courses.append({"axis": axis, "outline": polygon, "canal": is_canal, "id": region,
				"owner": authored_id, "start_y": finish.y if reverse else start.y,
				"end_y": start.y if reverse else finish.y})
	var offsets := _joined_course_stations(courses, links, maxf(2.0, step * 6.0))
	var size: Vector2i = runoff.dimensions
	var ids := Image.create_empty(size.x, size.y, false, Image.FORMAT_R8)
	var grid: Rect2 = runoff.bounds
	# R is the legacy river mask. G and BA hold the weighted station and
	# direction of the same flow, with the vector length fading at joins.
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBAH)
	mask.fill(Color(0.0, 0.0, 0.0, 0.0))
	for index in courses.size():
		var course := courses[index]
		var polygon: PackedVector2Array = course.outline
		var axis: Curve2D = course.axis
		var is_canal: bool = course.canal
		var end := axis.get_baked_length()
		var padded := Geometry2D.offset_polygon(polygon, step * 3.0)
		var start := axis.sample_baked(0.0)
		var finish := axis.sample_baked(end)
		var start_tangent := start.direction_to(axis.sample_baked(minf(1.0, end)))
		var end_tangent := axis.sample_baked(maxf(0.0, end - 1.0)).direction_to(finish)
		var rect := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon: rect = rect.expand(point)
		rect = rect.grow(step * 3.0)
		var first := Vector2i(((rect.position - grid.position) / step).floor()).max(Vector2i.ZERO)
		var last := Vector2i(((rect.end - grid.position) / step).ceil()).min(size - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var point := grid.position + Vector2(x, y) * step
				var inside := Geometry2D.is_point_in_polygon(point, polygon)
				if not inside and not _river_contains_any(point, padded): continue
				var previous := mask.get_pixel(x, y)
				var station := axis.get_closest_offset(point)
				var cap := minf((point - start).dot(start_tangent), (finish - point).dot(end_tangent))
				var weight := smoothstep(-1.75 * step, 2.3 * step, cap)
				weight *= 1.0 if inside else 0.66
				var heading := axis.sample_baked(maxf(0.0, station - 1.0)).direction_to(
					axis.sample_baked(minf(end, station + 1.0)))
				if station <= 0.001:
					station += minf(0.0, (point - start).dot(start_tangent))
				elif station >= end - 0.001:
					station += maxf(0.0, (point - finish).dot(end_tangent))
				station += offsets[index]
				var old_heading := Vector2(previous.b, previous.a)
				var old_weight := old_heading.length()
				var joined := old_heading + heading * weight
				if joined.length_squared() > 0.00001:
					joined = joined.normalized() * maxf(old_weight, weight)
				var joined_station := (previous.g + station * weight) / maxf(old_weight + weight, 0.0001)
				var legacy_river := previous.r
				if inside:
					if is_canal or not _river_contains_any(point, canals):
						ids.set_pixel(x, y, Color(float(course.id) / 255.0, 0.0, 0.0))
					if not is_canal and not _river_contains_any(point, canal_padding):
						legacy_river = 1.0
				elif weight > 0.19 and ids.get_pixel(x, y).r == 0.0:
					# Keep short joins in the shared river row between authored footprints.
					ids.set_pixel(x, y, Color(3.0 / 255.0, 0.0, 0.0))
				mask.set_pixel(x, y, Color(legacy_river, joined_station * joined.length(), joined.x, joined.y))
	print("NATURE_OPTICS courses=", courses.size(), " canal_outlines=", canals.size(),
		" field_mib=", float(mask.get_data_size()) / 1048576.0, " bake_ms=", Time.get_ticks_msec() - last_bake)
	return {"optics": ImageTexture.create_from_image(mask), "ids": ids, "regions": regions}


static func _joined_course_stations(courses: Array[Dictionary], links: Dictionary, reach: float) -> PackedFloat32Array:
	# Align the upstream and downstream arc lengths in their padded overlap.
	var upstream := PackedInt32Array()
	var joins := PackedFloat32Array()
	var offsets := PackedFloat32Array()
	upstream.resize(courses.size())
	upstream.fill(-1)
	joins.resize(courses.size())
	offsets.resize(courses.size())
	for i in courses.size():
		var axis: Curve2D = courses[i].axis
		var start := axis.sample_baked(0.0)
		var heading := start.direction_to(axis.sample_baked(1.0))
		var closest := reach
		var declared: String = links.get(courses[i].owner, "")
		for j in courses.size():
			var authored: bool = not declared.is_empty() and declared == courses[j].owner
			if i == j or (not authored and absf(courses[i].start_y - courses[j].end_y) > 0.85): continue
			var feeder: Curve2D = courses[j].axis
			var end := feeder.get_baked_length()
			var finish := feeder.sample_baked(end)
			var distance := start.distance_to(finish)
			var incoming := feeder.sample_baked(maxf(0.0, end - 1.0)).direction_to(finish)
			if not authored and (distance >= closest or heading.dot(incoming) <= -0.15): continue
			var join := start.lerp(finish, 0.5)
			if authored and distance > reach: join = start if not courses[i].canal else finish
			var from_station := feeder.get_closest_offset(join) + maxf(0.0, (join - finish).dot(incoming))
			var to_station := axis.get_closest_offset(join) + minf(0.0, (join - start).dot(heading))
			upstream[i] = j
			joins[i] = from_station - to_station
			closest = distance
			if authored: break
	for i in courses.size():
		var at := i
		var distance := 0.0
		for hop in courses.size():
			if upstream[at] < 0:
				offsets[i] = distance
				break
			distance += joins[at]
			at = upstream[at]
	return offsets


static func _river_contains_any(point: Vector2, polygons: Array[PackedVector2Array]) -> bool:
	for polygon in polygons:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


static func _river_flow_axis(path: Path3D, reverse := false) -> Curve2D:
	var axis := Curve2D.new()
	axis.bake_interval = 0.25
	var points := path.curve.get_baked_points()
	if reverse: points.reverse()
	for local in points:
		var world := path.to_global(local)
		var flat := Vector2(world.x, world.z)
		if axis.point_count > 0 and flat.distance_squared_to(axis.get_point_position(axis.point_count - 1)) < 0.000001:
			continue
		axis.add_point(flat)
	return axis


static func material_defaults(material: ShaderMaterial) -> Dictionary:
	var defaults := {}
	for key: String in optical_keys():
		var value: Variant = material.get_shader_parameter(key)
		if value == null:
			value = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), key)
		if value is Vector3:
			value = Color(value.x, value.y, value.z)
		if value != null: defaults[key] = value
	return defaults


static func apply_values(material: ShaderMaterial, values: Dictionary) -> void:
	for key: String in optical_keys():
		if values.has(key): material.set_shader_parameter(key, _surface_value(key, values[key]))


static func _surface_value(key: String, value: Variant) -> Variant:
	# Saved looks with the former preset tint inherit the white line.
	if key == "border_color" and value is Color and value.is_equal_approx(PREVIOUS_FOAM_DEFAULT):
		return Color.WHITE
	return value


static func save_presets(config: ConfigFile, path := USER_PRESETS) -> Error:
	var temporary := path + ".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),
			ProjectSettings.globalize_path(path))
	return error


static func fields(coastal_surf := false) -> Dictionary:
	var groups := {"Пена — общий вид": FOAM_APPEARANCE}
	groups.merge(FOAM)
	groups.merge(WATER)
	groups.merge(MOTION)
	if not coastal_surf and STYLIZED_STUDY not in OS.get_cmdline_user_args(): groups.erase("Прибой")
	return groups


static func optical_keys() -> Array[String]:
	var keys: Array[String] = []
	for group: Dictionary in WATER.values():
		keys.append_array(group.keys())
	keys.append_array(FOAM_APPEARANCE.keys())
	return keys


static func is_sea_field(key: String) -> bool:
	return key.begins_with("sea_wind_") or SEA_FOAM_FIELDS.has(key)


static func resolve_field(region: String, key: String, base: Variant, overrides: Dictionary, regions: Dictionary) -> Variant:
	var parent: String = regions.get(region, {}).get("parent", region)
	var value: Variant = REGION_DEFAULTS.get(parent, {}).get(key, base)
	value = overrides.get(COMMON_REGION, {}).get(key, value)
	value = overrides.get(parent, {}).get(key, value)
	return _surface_value(key, overrides.get(region, {}).get(key, value))


static func apply_regions(material: ShaderMaterial, base: Dictionary, overrides: Dictionary,
		regions: Dictionary) -> PackedVector4Array:
	apply_values(material, base)
	var motion := PackedVector4Array()
	motion.resize(REGION_LIMIT * 4)
	var keys := optical_keys()
	var optics := PackedVector4Array()
	optics.resize(REGION_LIMIT * keys.size())
	var enabled := false
	var motion_defaults := {}
	for group: Dictionary in MOTION.values():
		motion_defaults.merge(group)
	for region: String in regions:
		var id: int = regions[region].id
		for index in MOTION_KEYS.size():
			var key: String = MOTION_KEYS[index]
			var value := float(resolve_field(region, key, motion_defaults[key][4], overrides, regions))
			if key.ends_with("direction"): value = deg_to_rad(value)
			var row := id * 4 + (index >> 2)
			var vector := motion[row]
			vector[index % 4] = value
			motion[row] = vector
		if id == 0: continue
		var parent: String = regions[region].get("parent", region)
		var local: Dictionary = overrides.get(parent, {}).merged(overrides.get(region, {}), true)
		for i in keys.size():
			if not local.has(keys[i]): continue
			var value: Variant = _surface_value(keys[i], local[keys[i]])
			if value is Color:
				var color: Color = value.srgb_to_linear()
				optics[id * keys.size() + i] = Vector4(color.r, color.g, color.b, 1.0)
			elif (value is float or value is int) and is_finite(float(value)):
				optics[id * keys.size() + i] = Vector4(float(value), 0.0, 0.0, 1.0)
			else:
				continue
			enabled = true
	material.set_shader_parameter("ember_region_motion", motion)
	material.set_shader_parameter("ember_region_optics", optics)
	material.set_shader_parameter("ember_region_optics_enabled", enabled)
	var foam := foam_profiles(base, overrides, regions)
	material.set_shader_parameter("ember_foam_profiles", foam)
	return foam


static func foam_profiles(base: Dictionary, overrides: Dictionary, regions: Dictionary) -> PackedVector4Array:
	var result := PackedVector4Array()
	result.resize(REGION_LIMIT * FOAM_PROFILE_ROWS)
	var region_keys: Array[String] = []
	region_keys.resize(REGION_LIMIT)
	region_keys.fill(COMMON_REGION)
	for key: String in regions:
		var id: int = regions[key].id
		if id >= 0 and id < region_keys.size(): region_keys[id] = key
	var fields := {}
	for group: Dictionary in FOAM.values():
		fields.merge(group)
	for id in region_keys.size():
		var index := 0
		for parameter: String in fields:
			var field: Array = fields[parameter]
			var raw: Variant = resolve_field(region_keys[id], parameter, base.get(parameter, field[4]),
				overrides, regions)
			var value := float(raw) if (raw is float or raw is int) and is_finite(float(raw)) else float(field[4])
			var row := id * FOAM_PROFILE_ROWS + (index >> 2)
			var values := result[row]
			values[index % 4] = clampf(value, float(field[1]), float(field[2]))
			result[row] = values
			index += 1
	return result


static func apply_physics(runoff: Node, overrides: Dictionary, regions: Dictionary) -> void:
	var settings := PackedFloat32Array()
	settings.resize(REGION_LIMIT * 2)
	settings.fill(1.0)
	var enabled := false
	for key: String in regions:
		var id: int = regions[key].id
		var speed := float(resolve_field(key, "contact_wave_speed", 1.0, overrides, regions))
		var damping := float(resolve_field(key, "contact_wave_damping", 1.0, overrides, regions))
		settings[id * 2] = clampf(speed, 0.6, 1.35)
		settings[id * 2 + 1] = clampf(damping, 0.4, 2.5)
		enabled = enabled or not is_equal_approx(speed, 1.0) or not is_equal_approx(damping, 1.0)
	runoff.set_water_region_physics(settings, enabled)
