extends Node
## Applies the approved Terrain3D look in play mode to the authored water network.
## The map retains its original water resources for Terrain3D and construction tools.

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Water = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Flow = preload("res://world_look/ember_water_flow_field.gd")
const Ripple = preload("res://world_look/ember_water_ripple_field.gd")
const RippleWorker = preload("res://world_look/ember_water_ripple_worker.gd")
const LEGACY_WATER_SHADER := "res://world_look/connected_water.gdshader"
const WaterOwnership = preload("res://world_look/ember_water_surface_ownership.gd")
var _water_ownership := {}
const Obstacle = preload("res://world_look/ember_water_obstacle.gd")
const MAX_OBSTACLES := 8
const OCEAN_OUTLET_CORE_M := 0.18
const WAKE_LIFETIME := 4.0
const INLET_PLAYER_RANGE := Vector2(18.0, 25.0)
const INLET_SCREEN_RANGE := Vector2(0.04, 0.09)
const INLET_FADE_IN := 0.55
const INLET_FADE_OUT := 0.9
const MarineBoundaries := preload("res://world_look/ember_marine_boundaries.gd")
const NativeBake := preload("res://world_look/ember_native_water_bake.gd")
const UpstreamLook := preload("res://world_look/ember_upstream_water_look.gd")
const TerrainRunoff := preload("res://world_look/ember_runoff_terrain.gd")

enum WaterMode { AUTHORED, OFF, GRID }

@export var map: EmberMapLoader
@export_enum("Штатная вода", "Выключена", "Сетка и глубина") var water_mode: int = WaterMode.AUTHORED
@export var nature_water_enabled := false
@export var nature_scatter_island_look := false
@export var nature_water_values := {}:
	set(value):
		nature_water_values = value
		refresh_nature_regions()
@export var nature_region_overrides := {}:
	set(value):
		nature_region_overrides = value
		refresh_nature_regions()
var nature_region_labels := UpstreamLook.REGION_LIST.duplicate(true)
var nature_region_field: Image
var nature_material_defaults := {}
@export var player_path: NodePath = ^"../Player"
@export_range(0.0, 1.0, 0.01) var river_foam_strength := 0.64
@export_range(0.0, 2.0, 0.01) var river_wave_strength := 1.0
## Диапазон затухания мелких речных деталей, в метрах. (0, 0) сохраняет полную детализацию.
@export var river_detail_range := Vector2.ZERO:
	set(value):
		river_detail_range = value.max(Vector2.ZERO)
		for surface in water_surfaces:
			surface.set_shader_parameter("river_detail_range", river_detail_range)
## Размер ряби и бликов в реке и канале.
## Масштаб ряби в реке и канале.
@export_range(0.5, 6.0, 0.01) var ripple_size := 1.48:
	set(value):
		ripple_size = value
		for surface in water_surfaces: surface.set_shader_parameter("ripple_size", value)
@export_group("Блеск воды в тени", "shadow_reflection_")
## Яркость отражения неба и подсветки гребней в тени. 0% убирает их в полной тени.
## Проверяйте в игре. Рисунок и плотность пены задаются настройками прибоя.
@export_range(0.0, 100.0, 1.0, "suffix:%") var shadow_reflection_percent := 74.0:
	set(value):
		shadow_reflection_percent = clampf(value, 0.0, 100.0)
		for surface in water_surfaces:
			surface.set_shader_parameter("shadow_reflection", shadow_reflection_percent * 0.01)

@export_group("Рябь озера", "lake_ripple_")
## Размер ряби и бликов в озере.
@export_range(0.5, 3.0, 0.01) var lake_ripple_size := 1.65
## Сила колебания поверхности и бликов.
@export_range(0.0, 2.0, 0.01) var lake_ripple_strength := 1.16
## Скорость колебаний на месте. Ноль останавливает фоновую рябь.
@export_range(0.0, 3.0, 0.01) var lake_ripple_rate := 0.96
@export_group("Волны устья", "inlet_wave_")
## Сила волн от реки, впадающей в озеро. Ноль отключает источник.
@export_range(0.0, 2.0, 0.01) var inlet_wave_strength := 1.0
## Считать волны устья вблизи игрока и при достаточно крупном виде с камеры.
@export var inlet_demand_enabled := false
@export_group("Берег озера", "lake_shore_")
## Сила визуального набега на пологий берег.
@export_range(0.0, 1.0, 0.01) var lake_shore_runup := 1.0
@export_group("Морские волны", "sea_wave_")
## Участок прибоя в мировых координатах X/Z. Пустой прямоугольник выключает прибой.
@export var sea_wave_area := Rect2():
	set(value):
		sea_wave_area = value
		sync_sea_waves()
## Прибой на всех пологих морских берегах, с поворотом гребней к суше.
@export var sea_wave_wrap_coast := false:
	set(value):
		sea_wave_wrap_coast = value
		sync_sea_waves()
## Небольшие перекрёстные волны в море и отдельные набеги с паузами.
@export var sea_wave_calm := false:
	set(value):
		sea_wave_calm = value
		for surface in water_surfaces:
			surface.set_shader_parameter("sea_wave_calm", value)
## Направление движения гребней. 0° = +X, 90° = +Z.
@export_range(0.0, 360.0, 1.0) var sea_wave_direction := 90.0:
	set(value):
		sea_wave_direction = value
		sync_sea_waves()
## Высота от впадины до гребня в метрах.
@export_range(0.0, 0.5, 0.01) var sea_wave_height := 0.24:
	set(value):
		sea_wave_height = value
		sync_sea_waves()
## Секунды между гребнями.
@export_range(1.0, 7.0, 0.05) var sea_wave_period := 2.6:
	set(value):
		sea_wave_period = value
		sync_sea_waves()

## Множитель длины морского гребня при выбранном периоде.
@export_range(0.65, 3.0, 0.01) var sea_wave_length_scale := 1.0:
	set(value):
		sea_wave_length_scale = value
		sync_sea_waves()
## Масштаб мелкой ряби, отдельно от длины морского гребня.
@export_range(0.5, 6.0, 0.01) var sea_wave_ripple_size := 2.15:
	set(value):
		sea_wave_ripple_size = value
		sync_sea_waves()

var player: EmberPlayer

var terrain: Terrain3D
var water_level: float
var field: RippleWorker
var wake_time := 0.0
var flow: Flow
var water_surfaces: Array[ShaderMaterial] = []
var obstacles := PackedVector4Array()
var obstacle_shapes := PackedVector4Array()
var obstacle_foam := PackedVector4Array()
var lake_material: ShaderMaterial
var was_wet := false
var previous_wet_position := Vector2.INF
var wave_elapsed := 0.0
var inlet_sources: Array[Dictionary] = []
var inlet_time := 0.0
var inlet_turbulence := FastNoiseLite.new()

@export_file("*.res") var prepared_water_path := ""
@export_group("Сток по рельефу", "runoff_")
## Уровень и начальный объём берутся из существующей поверхности озера.
@export_node_path("MeshInstance3D") var runoff_source: NodePath
@export var runoff_bounds := Rect2()
@export_range(0.3, 4.0, 0.05, "suffix:м") var runoff_spacing := 0.5
@export_range(0.0, 40.0, 0.5, "suffix:м³/с") var runoff_discharge := 7.0
## Высота ветровых волн на внешней границе (Hs), 0 — штиль.
@export_range(0.0, 1.5, 0.05, "suffix:м") var runoff_wave_height := 0.0:
	set(value):
		runoff_wave_height = clampf(value, 0.0, 1.5)
		if is_instance_valid(runoff):
			runoff.configure_waves(runoff_wave_height, runoff_wave_period, runoff_wave_edge)
@export_range(3.0, 12.0, 0.25, "suffix:с") var runoff_wave_period := 6.0
@export_enum("Запад", "Восток", "Север", "Юг") var runoff_wave_edge := 1
## Производное начальное состояние. Правка высот или источника делает его неактуальным.
@export_file("*.res") var runoff_prepared_path := ""
## Запускает течение сразу после подключения начального состояния в игре.
@export var runoff_flow_on_start := false
## Только прежние поверхности воды, которые покрывает этот расчёт.
@export var runoff_replaces: Array[NodePath] = []
## Подвижные заслонки и другие поверхности, через которые вода может перелиться.
@export_node_path("MeshInstance3D") var runoff_barriers: Array[NodePath] = []

@export_group("Нормали воды", "runoff_normal_")
## Выраженность наклонов поверхности, рассчитанной симуляцией.
@export_range(0.0, 2.0, 0.05) var runoff_normal_swell := 1.0
## Выраженность мелкой ряби, направленной по ветру.
@export_range(0.0, 2.0, 0.05) var runoff_normal_ripples := 1.0
## Размер мелкой ряби. Геометрия воды при этом не меняется.
@export_range(0.5, 2.5, 0.05) var runoff_normal_ripple_size := 1.0
## Рисунок поверхности. Бесшовная карта также следует течению в канале и реке.
@export_enum("Ячейки", "Изогнутые гребни", "Стоячие гребни", "Бегущая рябь", "Бесшовная карта") var runoff_normal_ripple_pattern := 0
## 0 оставляет выбранные гребни, 1 заменяет их ячейками. Работает для трёх вариантов гребней.
@export_range(0.0, 1.0, 0.01) var runoff_normal_ripple_cell_blend := 0.0
## Меняет местами вершины и впадины ветровой ряби.
@export var runoff_normal_ripple_invert := false
## Скорость анимации рисунка. 0 фиксирует фазу.
@export_range(0.0, 2.5, 0.05) var runoff_normal_ripple_speed := 1.0
## Ширина гребней в ячеистом рисунке.
@export_range(0.5, 2.0, 0.01) var runoff_normal_ripple_ridge_width := 1.0
## Округлость стыков ячеек.
@export_range(0.0, 1.0, 0.01) var runoff_normal_ripple_corner_softness := 0.45
## Различия в размере и форме ячеек.
@export_range(0.0, 1.0, 0.01) var runoff_normal_ripple_shape_variation := 1.0
## Различия в глубине соседних ячеек.
@export_range(0.0, 1.0, 0.01) var runoff_normal_ripple_height_variation := 1.0

@export_group("Прозрачность воды", "runoff_optics_")
@export var runoff_optics_enabled := true:
	set(value):
		runoff_optics_enabled = value
		if is_instance_valid(runoff): runoff.set_optics_visible(value)
## Чем выше значение, тем дальше видно дно сквозь воду.
@export_range(0.5, 12.0, 0.1, "suffix:м") var runoff_optics_visibility := 3.6
## Сила смещения рисунка дна из-за наклона воды. 0 оставляет только поглощение.
@export_range(0.0, 1.5, 0.05) var runoff_optics_refraction := 0.85

@export_group("Отражение воды", "runoff_reflection_")
@export var runoff_reflection_enabled := true:
	set(value):
		runoff_reflection_enabled = value
		if is_instance_valid(runoff): runoff.set_reflection_visible(value)
## Сила отражения неба. Угол камеры учитывается по Френелю.
@export_range(0.0, 1.0, 0.05) var runoff_reflection_sky := 0.82
## Яркость солнечного блика на поверхности.
@export_range(0.0, 2.0, 0.05) var runoff_reflection_glint := 0.85
## Шероховатость поверхности для солнечного блика. Меньше значение — уже блик.
@export_range(0.10, 0.35, 0.01) var runoff_reflection_roughness := 0.12

@export_group("Аэрация воды", "runoff_aeration_")
@export var runoff_aeration_enabled := true:
	set(value):
		runoff_aeration_enabled = value
		if is_instance_valid(runoff): runoff.set_aeration_visible(value)
## Насколько пузырьки осветляют воду и скрывают дно после срыва волны.
@export_range(0.0, 1.5, 0.05) var runoff_aeration_strength := 0.75

@export_group("Каустики дна", "runoff_caustic_")
## Показывает световой рисунок в режиме «Сетка и глубина» и в предпросмотре стартовой воды.
@export var runoff_caustic_enabled := false:
	set(value):
		runoff_caustic_enabled = value
		if is_instance_valid(runoff): runoff.set_caustics_visible(value)
## Чем выше значение, тем шире светлые прожилки.
@export_range(0.65, 1.65, 0.01) var runoff_caustic_line_width := 1.0
## Понизь, чтобы края прожилок стали чётче. Единица оставляет мягкий переход.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_edge_softness := 1.0
## Понизь, чтобы в рисунке появились более угловатые формы.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_roundness := 1.0
## Чем выше значение, тем крупнее рисунок на дне.
@export_range(0.5, 2.5, 0.01) var runoff_caustic_pattern_size := 1.0
## Разница яркости светлых прожилок и тёмных участков.
@export_range(0.0, 1.25, 0.01) var runoff_caustic_contrast := 1.0
## 0 — мягкие пятна, 1 — связная сетка. Промежуточные значения смешивают оба рисунка.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_grid_blend := 0.0
## Скругляет стыки прожилок сетки. Edge Softness смягчает переход по ширине линии.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_corner_softness := 0.45
## Разброс формы и размера ячеек связной сетки.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_cell_shape_variation := 1.0
## Разброс силы светового рисунка между ячейками связной сетки.
@export_range(0.0, 1.0, 0.01) var runoff_caustic_cell_brightness_variation := 0.45

var water_bake_used := false
var water_bake_error := OK
var runoff: Node3D
var _wake_origins := {}
var _wet_pressure_positions := {}
var _pressure_turn := 0


func _ready() -> void:
	set_physics_process(false)
	set_process(false)
	if map != null and water_mode != WaterMode.OFF: initialize.call_deferred()


func initialize() -> void:
	if not is_inside_tree(): return
	player = get_node_or_null(player_path) as EmberPlayer
	terrain = map.authored_terrain3d as Terrain3D
	if terrain == null: return
	var original := terrain.ocean_material as ShaderMaterial
	if water_mode == WaterMode.GRID:
		terrain.ocean_enabled = false
		_hide_replaced_water()
		water_level = float(original.get_shader_parameter("sea_level")) if original != null and original.shader == Water.WaterShader else 0.0
		if RenderingServer.get_rendering_device() != null: await _enable_runoff()
		return
	if not terrain.ocean_enabled:
		var site := Site.new(map)
		if Water.targets(site, "").is_empty() and Water._lake_meshes(site).is_empty(): return
		if original == null or original.shader != Water.WaterShader:
			original = load("res://world_look/ember_terrain3d_world_defaults.gd").make_water(
				Rect2(site.origin, Vector2(site.extent)), 0.0)
	if original == null or original.shader != Water.WaterShader: return
	water_level = original.get_shader_parameter("sea_level")
	var half: Vector2 = original.get_shader_parameter("_water_half_size")
	var center: Vector2 = original.get_shader_parameter("_water_center")
	if half.x <= 0.0 or half.y <= 0.0: return
	var material := ShaderMaterial.new()
	material.shader = load(LEGACY_WATER_SHADER)
	material.set_shader_parameter("continuous_ocean", sea_wave_wrap_coast)
	material.set_shader_parameter("sea_wave_calm", sea_wave_calm)
	material.set_shader_parameter("comparison_center", center)
	material.set_shader_parameter("comparison_half_size", half)
	material.set_shader_parameter("sea_level", water_level)
	material.set_shader_parameter("ripple_size", ripple_size)
	material.set_shader_parameter("river_detail_range", river_detail_range)
	material.set_shader_parameter("shadow_reflection", shadow_reflection_percent * 0.01)
	material.set_shader_parameter("lake_ripple_size", lake_ripple_size)
	material.set_shader_parameter("lake_ripple_strength", lake_ripple_strength)
	material.set_shader_parameter("lake_ripple_rate", lake_ripple_rate)
	material.set_shader_parameter("lake_shore_runup", lake_shore_runup)
	material.set_shader_parameter("refraction_strength", 0.009)
	material.set_shader_parameter("water_color", Color(0.10, 0.34, 0.47))
	material.set_shader_parameter("visible_depth", 4.6)
	material.set_shader_parameter("depth_curve", 0.76)
	material.set_shader_parameter("specular", 0.49)
	setup_water(material, Rect2(center - half, half * 2))
	add_to_group(&"ember_terrain_water")
	map.world_light_changed.connect(_sync_world_light)
	_sync_world_light()
	sync_sea_waves()
	RenderingServer.frame_pre_draw.connect(update_surface_contact)
	set_physics_process(true)

func _hide_replaced_water() -> void:
	var lake := get_node_or_null(runoff_source) as MeshInstance3D
	if lake != null: lake.hide()
	for surface in TerrainRunoff.replaced_surfaces(Site.new(map), self, Site.Plan.read(map)):
		surface.hide()

func refresh_nature_regions() -> void:
	if not is_instance_valid(runoff) or not runoff.uses_upstream_surface(): return
	var values := nature_material_defaults.merged(nature_water_values, true)
	var foam := UpstreamLook.apply_regions(runoff.get("_upstream_material"), values,
		nature_region_overrides, nature_region_labels)
	runoff.set_shore_foam_profiles(foam)
	UpstreamLook.apply_physics(runoff, nature_region_overrides, nature_region_labels)
	var height := float(UpstreamLook.resolve_field("sea", "sea_wind_height", runoff_wave_height,
		nature_region_overrides, nature_region_labels))
	var period := float(UpstreamLook.resolve_field("sea", "sea_wind_period", runoff_wave_period,
		nature_region_overrides, nature_region_labels))
	runoff.configure_waves(clampf(height, 0.0, 1.5), period, runoff_wave_edge)


func nature_region_at(point: Vector3, level: float) -> String:
	if nature_region_field != null:
		var cell_at := Vector2i(((Vector2(point.x, point.z) - runoff.bounds.position) / runoff.cell).round())
		if Rect2i(Vector2i.ZERO, nature_region_field.get_size()).has_point(cell_at):
			var id := roundi(nature_region_field.get_pixelv(cell_at).r * 255.0)
			if id > 0:
				for key: String in nature_region_labels:
					if int(nature_region_labels[key].id) == id: return key
	if absf(level - runoff.sea_level) < 0.38: return "sea"
	var lake := get_node_or_null(runoff_source) as MeshInstance3D
	if lake != null and lake.mesh != null and absf(level - runoff.source_level) < 0.52:
		var box := lake.global_transform * lake.mesh.get_aabb()
		if Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).has_point(Vector2(point.x, point.z)):
			return "lake:" + str(lake.name)
	return "lakes"


func uses_nature_presentation() -> bool:
	var args := OS.get_cmdline_user_args()
	var legacy := "--legacy-nature" in args or "legacy-nature" in args
	return nature_water_enabled and not Engine.is_editor_hint() and not legacy


func _enable_runoff() -> bool:
	var solver := TerrainRunoff.build(self, map, self, Site.Plan.read(map), runoff_prepared_path)
	if solver == null: return false
	var deadline := Time.get_ticks_msec() + 6000
	while not solver.initialized and solver.failure.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not solver.initialized:
		push_warning("Terrain runoff could not start. " + solver.failure)
		solver.queue_free()
		return false
	runoff = solver
	if uses_nature_presentation():
		UpstreamLook.install(self, UpstreamLook.DEFAULT_OPTIONS, true)
	if runoff_flow_on_start: solver.active = true
	if not is_instance_valid(player):
		player = get_node_or_null(player_path) as EmberPlayer
	if is_instance_valid(player) and terrain.get_clipmap_target() == null:
		terrain.set_clipmap_target(player)
	add_to_group(&"ember_terrain_water")
	set_physics_process(true)
	return true

func battle_surface_at(point: Vector3) -> float:
	if is_instance_valid(runoff):
		if runoff.bounds.has_point(Vector2(point.x, point.z)): return runoff.surface_at(point)
		var height := terrain.data.get_height(point)
		if terrain.ocean_enabled and (not is_finite(height) or height < water_level): return water_level
		return -INF
	return flow.top_surface_at(point) if flow != null else -INF


func sync_sea_waves() -> void:
	if lake_material == null: return
	var angle := deg_to_rad(sea_wave_direction)
	lake_material.set_shader_parameter("sea_wave_bounds", Vector4(sea_wave_area.position.x,
		sea_wave_area.position.y, sea_wave_area.end.x, sea_wave_area.end.y))
	lake_material.set_shader_parameter("sea_wave_heading", Vector2.from_angle(angle))
	lake_material.set_shader_parameter("sea_wave_sector", fposmod(sea_wave_direction / 45.0, 8.0))
	lake_material.set_shader_parameter("sea_wave_wrap_coast", sea_wave_wrap_coast)
	lake_material.set_shader_parameter("sea_wave_height", sea_wave_height if sea_wave_wrap_coast or sea_wave_area.has_area() else 0.0)
	lake_material.set_shader_parameter("sea_wave_period", sea_wave_period)
	lake_material.set_shader_parameter("sea_wave_length_scale", sea_wave_length_scale)
	lake_material.set_shader_parameter("sea_wave_ripple_size", sea_wave_ripple_size)
	lake_material.set_shader_parameter("marine_surface", sea_wave_wrap_coast or sea_wave_area.has_area())

func _sync_world_light() -> void:
	var sun := terrain.light_target as DirectionalLight3D
	if sun == null: sun = map.world_sun_node()
	var direction := sun.global_basis.z.normalized() if sun != null else Vector3(-0.4, 0.67, 0.63).normalized()
	var color := sun.light_color if sun != null else Color.WHITE
	var environment_node := map.world_environment_node()
	var environment := environment_node.environment if environment_node != null else null
	var sky := environment.sky.sky_material as ProceduralSkyMaterial if environment != null and environment.sky != null else null
	for surface in water_surfaces:
		surface.set_shader_parameter("_light_direction", direction)
		surface.set_shader_parameter("_light_color", color)
		if sky != null:
			surface.set_shader_parameter("lake_sky_horizon", sky.sky_horizon_color)
			surface.set_shader_parameter("lake_sky_zenith", sky.sky_top_color)


func setup_water(material: ShaderMaterial, lake_bounds: Rect2) -> void:
	field = RippleWorker.new()
	flow = Flow.new()
	set_process(true)
	var site := Site.new(map)
	var targets := Water.targets(site, "")
	var lakes := Water._lake_meshes(site)
	var prepared: NativeBake
	var args := OS.get_cmdline_user_args()
	var baking := not prepared_water_path.is_empty() and args.has("bake-water")
	var key := ""
	if not prepared_water_path.is_empty() and not args.has("startup-live") and not args.has("startup-live-parity"):
		key = NativeBake.source_signature(get_tree().current_scene.scene_file_path, terrain)
		if not baking and ResourceLoader.exists(prepared_water_path):
			var candidate := ResourceLoader.load(prepared_water_path, "", ResourceLoader.CACHE_MODE_IGNORE) as NativeBake
			if candidate != null and candidate.matches(key): prepared = candidate
	water_bake_used = prepared != null
	var plan: Resource = site.read_plan()
	Water.refresh_canal_surfaces(site, plan, targets, true)
	var ocean_active := sea_wave_wrap_coast or sea_wave_area.has_area()
	var outlets: Array[MeshInstance3D] = []
	if ocean_active:
		outlets = WaterOwnership.outlets(site.props, terrain, plan.regions)
		if prepared != null:
			_water_ownership = WaterOwnership.from_image(prepared.water_ownership_image, prepared.water_ownership_bounds)
		if _water_ownership.is_empty():
			_water_ownership = WaterOwnership.build(outlets, water_level)
		for mesh in outlets: flow.marine_outlets[mesh.get_parent().get_meta(Water.TAG)] = true
		flow.river_ownership = _water_ownership
		WaterOwnership.bind(material, _water_ownership, false)
	flow.build(site, targets, lakes, prepared, baking)
	inlet_turbulence.frequency = 1.0
	for ribbon in flow.ribbons:
		var fan: Dictionary = ribbon.end_fan
		if fan.is_empty() or ribbon.flow <= 0.0: continue
		var heading: Vector2 = -fan.inward
		var width: float = ribbon.width
		var incoming := flow.velocity_at(fan.at - heading * width).dot(heading)
		var spreading := flow.velocity_at(fan.at + heading * width * 2.0).dot(heading)
		var energy_loss := incoming * maxf(0.0, incoming - spreading)
		if energy_loss <= 0.0: continue
		inlet_sources.append({"at": fan.at + heading * 0.35, "heading": heading,
			"level": fan.level, "strength": smoothstep(0.0, 1.5, energy_loss),
			"speed": incoming, "width": width, "activity": 0.0, "tail": 0.0})
	if prepared != null:
		field.restore_grid(prepared.grid)
	else:
		field.build(terrain, flow.bounds.merge(lake_bounds).grow(Ripple.STEP), -INF, flow)
	var inlets := PackedVector2Array()
	for inlet: Dictionary in inlet_sources: inlets.append(inlet.at)
	field.set_simulated_inlets(PackedVector2Array() if inlet_demand_enabled else inlets)
	field.index_tiles()
	inlets.resize(8)
	var shore_contacts := {}
	var surf := {}
	var swell := {}
	if ocean_active:
		if prepared != null and prepared.marine_contacts_image != null and prepared.marine_contacts_bounds.has_area():
			shore_contacts = {"image": prepared.marine_contacts_image, "bounds": prepared.marine_contacts_bounds}
		else:
			shore_contacts = MarineBoundaries.build(site.props, water_level, field)
		if not shore_contacts.is_empty():
			var contact_bounds: Rect2 = shore_contacts.bounds
			material.set_shader_parameter("marine_contacts", ImageTexture.create_from_image(shore_contacts.image))
			material.set_shader_parameter("marine_contact_origin", contact_bounds.position)
			material.set_shader_parameter("marine_contact_size", contact_bounds.size)
			material.set_shader_parameter("marine_contact_reach", MarineBoundaries.REACH)
			material.set_shader_parameter("has_marine_contacts", true)
		if prepared != null and prepared.surf_contour_image != null and prepared.surf_contour_bounds.has_area() \
				and prepared.surf_contour_reach >= MarineBoundaries.SURF_REACH:
			surf = {"image": prepared.surf_contour_image, "bounds": prepared.surf_contour_bounds}
		else:
			surf = MarineBoundaries.surf_contour(water_level, field)
		if not surf.is_empty():
			var surf_bounds: Rect2 = surf.bounds
			material.set_shader_parameter("surf_contour", ImageTexture.create_from_image(surf.image))
			material.set_shader_parameter("surf_contour_origin", surf_bounds.position)
			material.set_shader_parameter("surf_contour_size", surf_bounds.size)
		if prepared != null and prepared.swell_exposure_images.size() == 2 and prepared.swell_exposure_bounds.has_area():
			swell = {"images": prepared.swell_exposure_images, "bounds": prepared.swell_exposure_bounds}
		else:
			swell = MarineBoundaries.swell_exposure(site.props, water_level, field)
		var swell_bounds: Rect2 = swell.bounds
		material.set_shader_parameter("swell_exposure_a", ImageTexture.create_from_image(swell.images[0]))
		material.set_shader_parameter("swell_exposure_b", ImageTexture.create_from_image(swell.images[1]))
		material.set_shader_parameter("swell_exposure_origin", swell_bounds.position)
		material.set_shader_parameter("swell_exposure_size", swell_bounds.size)
	if baking:
		var output := NativeBake.new()
		output.signature = key
		output.flow_image = flow.images_to_bake[0]
		output.transition_image = flow.images_to_bake[1]
		flow.images_to_bake.clear()
		output.grid = field.bake_grid()
		if not _water_ownership.is_empty():
			output.water_ownership_image = _water_ownership.image
			output.water_ownership_bounds = _water_ownership.bounds
		if not shore_contacts.is_empty():
			output.marine_contacts_image = shore_contacts.image
			output.marine_contacts_bounds = shore_contacts.bounds
		if not surf.is_empty():
			output.surf_contour_image = surf.image
			output.surf_contour_bounds = surf.bounds
			output.surf_contour_reach = MarineBoundaries.SURF_REACH
		if not swell.is_empty():
			output.swell_exposure_images = swell.images
			output.swell_exposure_bounds = swell.bounds
		water_bake_error = output.write_to(prepared_water_path) if not key.is_empty() else ERR_INVALID_DATA
	var fixed_water := material.duplicate() as ShaderMaterial
	fixed_water.set_shader_parameter("terrain_clipmap", false)
	water_surfaces.append(material)
	for lake in lakes:
		lake.material_override = fixed_water
	if not lakes.is_empty(): water_surfaces.append(fixed_water)
	var clipmap_path: NodePath = flow.terrain_lake.get("path", NodePath())
	for target in targets:
		var mesh := target.node.get_node("Вода") as MeshInstance3D
		var old := mesh.material_override as ShaderMaterial
		var surface := fixed_water.duplicate() as ShaderMaterial
		surface.set_shader_parameter("river_surface", true)
		surface.set_shader_parameter("vertical_banks", target.node.has_meta(Water.LEGACY))
		var index: int = plan.index_of(target.id)
		if ocean_active and index >= 0 and not clipmap_path.is_empty():
			var record: Dictionary = plan.regions[index]
			var finish: NodePath = record.get("native_water", {}).get("end_path", NodePath())
			if finish == clipmap_path:
				surface.set_shader_parameter("ocean_outlet_core", OCEAN_OUTLET_CORE_M)
		if outlets.has(mesh):
			WaterOwnership.bind(surface, _water_ownership, true)
		if old.get_shader_parameter("river_clipmap_cutout") != null:
			for parameter in ["river_clipmap_cutout", "river_clipmap_level"]:
				surface.set_shader_parameter(parameter, old.get_shader_parameter(parameter))
		mesh.material_override = surface
		water_surfaces.append(surface)
	var canal_targets := {}
	for target: Dictionary in targets:
		if target.node.has_meta(Water.LEGACY): canal_targets[target.id] = target
	var mouths := PackedVector4Array()
	var mouth_widths := PackedFloat32Array()
	mouths.resize(4)
	mouth_widths.resize(mouths.size())
	var mouth_count := 0
	var registered := {}
	for region: Dictionary in plan.regions:
		if mouth_count >= mouths.size(): break
		if not region.get("enabled", true): continue
		var link: Dictionary = region.get("river_join", {})
		var source: Dictionary = region.get("native_water", {})
		for entry in [[link.get("host", ""), link.get("quay_end", 0)],
				[source.get("source_host", ""), source.get("source_quay_end", 0)]]:
			if mouth_count >= mouths.size(): break
			var host: String = entry[0]
			var end: int = entry[1]
			if end == 0 or not canal_targets.has(host) or registered.has(entry): continue
			var target: Dictionary = canal_targets[host]
			var bank: Node3D = target.node.get_node_or_null("Берега")
			if bank == null or (bank.open_ends & end) == 0: continue
			var frame: Transform3D = bank._end_frame(end)
			var inward := Vector2(frame.basis.z.x, frame.basis.z.z)
			var center := Vector2(frame.origin.x, frame.origin.z) - site.origin
			var shore: PackedVector2Array = target.shore
			var distance := INF
			var seam := center
			for i in shore.size():
				var hit = Geometry2D.segment_intersects_segment(center - inward * bank.OUTSIDE_M,
					center + inward * bank.INSIDE_M, shore[i], shore[(i + 1) % shore.size()])
				if hit == null or center.distance_squared_to(hit) >= distance: continue
				distance = center.distance_squared_to(hit)
				seam = hit
			seam += site.origin
			mouths[mouth_count] = Vector4(seam.x, seam.y, inward.x, inward.y)
			mouth_widths[mouth_count] = bank.opening_width_m
			registered[entry] = true
			mouth_count += 1
	for surface in water_surfaces:
		surface.set_shader_parameter("river_mouths", mouths)
		surface.set_shader_parameter("river_mouth_widths", mouth_widths)
		surface.set_shader_parameter("river_wave_strength", river_wave_strength)
		surface.set_shader_parameter("flow_texture", flow.texture)
		surface.set_shader_parameter("lake_transition_texture", flow.lake_transition_texture)
		surface.set_shader_parameter("flow_origin", flow.bounds.position)
		surface.set_shader_parameter("flow_span", flow.bounds.size)
		surface.set_shader_parameter("river_foam_strength", river_foam_strength)
		surface.set_shader_parameter("wake_texture", field.wave_texture)
		surface.set_shader_parameter("wake_levels", field.wet_levels)
		surface.set_shader_parameter("water_floor", field.floor_texture)
		surface.set_shader_parameter("wake_grid_origin", field.bounds.position)
		surface.set_shader_parameter("wake_grid_span", field.bounds.size)
		surface.set_shader_parameter("wake_grid_cells", Vector2(field.size))
	for surface in water_surfaces:
		surface.set_shader_parameter("local_inlet_count", mini(8, inlet_sources.size()))
		surface.set_shader_parameter("local_inlets", inlets)
	field.threaded = true
	_update_local_observer()
	update_rocks()
	lake_material = material
	terrain.ocean_material = material


func update_rocks() -> void:
	var positions := PackedVector4Array()
	var shapes := PackedVector4Array()
	var foam := PackedVector4Array()
	positions.resize(MAX_OBSTACLES)
	shapes.resize(MAX_OBSTACLES)
	foam.resize(MAX_OBSTACLES)
	var index := 0
	for rock in get_tree().get_nodes_in_group(Obstacle.GROUP):
		if index == MAX_OBSTACLES: break
		if not rock is Node3D or not map.is_ancestor_of(rock) or not rock.is_visible_in_tree(): continue
		var at: Vector3 = rock.global_position
		var surface := flow.surface_at(at)
		if not is_finite(surface): continue
		var radii: Vector2
		var axis := Vector2.RIGHT
		var reach: float
		var strength: float
		var length_m: float
		var vertical_tolerance := 0.65
		if rock is Obstacle:
			vertical_tolerance = rock.vertical_tolerance_m
			if absf(at.y - surface) > vertical_tolerance: continue
			radii = rock.waterline_radii_m
			axis = rock.waterline_axis()
			reach = rock.flow_reach_m
			strength = rock.foam_strength
			length_m = rock.foam_length_m
		else:
			var radius := float(rock.get_meta("ember_water_radius_m", 0.0))
			if radius <= 0.0 or at.y > surface + 0.1 or at.y < surface - radius * 2.0: continue
			radii = Vector2.ONE * radius
			reach = radius * 4.0
			strength = 0.42
			length_m = radius * 5.0
		positions[index] = Vector4(at.x, at.z, reach, surface)
		shapes[index] = Vector4(radii.x, radii.y, axis.x, axis.y)
		foam[index] = Vector4(strength, length_m, vertical_tolerance, 0.0)
		index += 1
	if positions == obstacles and shapes == obstacle_shapes and foam == obstacle_foam: return
	obstacles = positions
	obstacle_shapes = shapes
	obstacle_foam = foam
	for surface in water_surfaces:
		surface.set_shader_parameter("flow_obstacles", obstacles)
		surface.set_shader_parameter("flow_obstacle_shapes", obstacle_shapes)
		surface.set_shader_parameter("flow_obstacle_foam", obstacle_foam)


func _process(_delta: float) -> void:
	if field.threaded: field.poll()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(update_surface_contact):
		RenderingServer.frame_pre_draw.disconnect(update_surface_contact)
	if field != null and field.threaded: field.drain(false)


func _update_local_observer() -> void:
	if not is_instance_valid(player): return
	var at := Vector2(player.global_position.x, player.global_position.z)
	field.update_observer(at)
	for surface in water_surfaces: surface.set_shader_parameter("local_wake_center", at)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player): player = get_node_or_null(player_path) as EmberPlayer
	if is_instance_valid(runoff):
		if runoff.uses_upstream_surface():
			_feed_upstream_runoff_contacts()
		elif is_instance_valid(player):
			var velocity := player.get_real_velocity()
			runoff.disturb(player.global_position, Vector2(velocity.x, velocity.z).length())
		return
	_update_local_observer()
	if is_instance_valid(player): inject_contact(delta)
	wave_elapsed += delta
	if wave_elapsed + 0.000001 < Ripple.TICK: return
	wave_elapsed = maxf(0.0, wave_elapsed - Ripple.TICK)
	inject_inlet_waves()
	if wake_time <= 0.0: return
	wake_time = maxf(0.0, wake_time - Ripple.TICK)
	if wake_time > 0.0: field.advance()
	else: field.clear()
	field.publish()
	for surface in water_surfaces:
		surface.set_shader_parameter("wake_strength", smoothstep(0.0, 1.0, wake_time))


func _feed_upstream_runoff_contacts() -> void:
	var wet := {}
	var impulses: Array[Vector4] = []
	var nearby_footprints: Array[Dictionary] = []
	var camera := get_viewport().get_camera_3d()
	var observer := camera.global_position if camera != null else Vector3.INF
	var unit := maxf(map.imported_tile_size, 0.001)
	for node in get_tree().get_nodes_in_group(&"ember_water_contacts"):
		var contact := node as EmberWaterContact3D
		if contact == null or contact.get_viewport() != get_viewport(): continue
		var mover := contact.get_parent() as Node3D
		if mover == null or not mover.is_visible_in_tree() or not map.get_parent().is_ancestor_of(mover): continue
		var velocity := contact.surface_motion_velocity()
		var vertical := 0.0
		if mover is CharacterBody3D or mover is RigidBody3D:
			var motion: Vector3 = mover.get_real_velocity() if mover is CharacterBody3D else mover.linear_velocity
			velocity = Vector2(motion.x, motion.z)
			vertical = motion.y
		var feet := mover.global_position + Vector3.UP * contact.feet_offset_blocks * unit
		var surface: float = runoff.surface_at(feet)
		var depth := (surface - feet.y) / unit
		if not is_finite(surface) or depth < -0.035 or depth > contact.max_submerge_blocks: continue
		var id := contact.get_instance_id()
		# Grounded steps publish their own foot contacts. Body pressure serves swimming and other movers.
		if depth < 0.65 and _uses_wading_steps(mover):
			_wet_pressure_positions.erase(id)
			_wake_origins.erase(id)
			continue
		var point := Vector2(feet.x, feet.z)
		var footprint := {}
		if contact._projection == runoff and contact.is_contact_visible():
			var observer_distance := feet.distance_squared_to(observer)
			if observer_distance < 80.0 * 80.0:
				var visual_level: Vector4 = runoff.sample_visible_flotation(point)
				footprint = contact.water_interaction_shape(visual_level.x if is_finite(visual_level.x) else surface, true)
				if not footprint.is_empty():
					nearby_footprints.append({"shape": footprint, "distance": observer_distance})
		var sample: Vector4 = runoff.sample_flotation(point)
		if not is_finite(sample.x): sample = runoff.sample_at(point)
		var current := Vector2(sample.y, sample.z)
		var relative := velocity - current
		var relative_speed := relative.length()
		var speed_over_ground := velocity.length()
		if speed_over_ground >= 0.38 and relative_speed >= 0.18:
			var radius := maxf(contact.radius_blocks * unit, 0.15)
			var spacing := maxf(radius * 0.80, 0.51)
			var previous: Vector2 = _wake_origins.get(id, Vector2.INF)
			if not previous.is_finite() or previous.distance_squared_to(point) > spacing * spacing:
				var heading := relative / relative_speed
				if footprint.is_empty():
					footprint = contact.water_interaction_shape(surface)
				var bow := _mover_bow_contact(footprint, point, heading, radius)
				var origin := Vector3(bow.x, surface, bow.y)
				if runoff.emit_moving_wake(origin, heading, bow.z, relative_speed, current):
					_wake_origins[id] = point
		else:
			_wake_origins.erase(id)
		var pressure := relative_speed * smoothstep(0.06, 0.42, speed_over_ground)
		if not _wet_pressure_positions.has(id) and vertical < -0.22:
			pressure = maxf(pressure, maxf(0.90, -vertical * 0.7))
		var entry := Vector4(feet.x, feet.y, feet.z, pressure)
		wet[id] = entry
		if pressure >= 0.15: impulses.append(entry)
	nearby_footprints.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	var footprints: Array[Dictionary] = []
	for index in mini(nearby_footprints.size(), MAX_OBSTACLES):
		footprints.append(nearby_footprints[index].shape)
	runoff.set_surface_footprints(footprints)
	for id in _wet_pressure_positions:
		if wet.has(id): continue
		var last: Vector4 = _wet_pressure_positions[id]
		if last.w >= 0.15: impulses.append(Vector4(last.x, last.y, last.z, 0.60))
	for id in _wake_origins.keys():
		if not wet.has(id): _wake_origins.erase(id)
	_wet_pressure_positions = wet
	if impulses.is_empty(): return
	# Keep the existing pressure slot. Alternate moving contacts so the
	# resulting solver waves coexist instead of always dropping the smaller one.
	var index := posmod(_pressure_turn, impulses.size())
	for i in impulses.size():
		var entry := impulses[posmod(index + i, impulses.size())]
		var at := Vector3(entry.x, entry.y, entry.z)
		var region := nature_region_at(at, runoff.surface_at(at))
		var strength := float(UpstreamLook.resolve_field(region, "contact_strength", 2.8,
			nature_region_overrides, nature_region_labels))
		var decay := float(UpstreamLook.resolve_field(region, "contact_decay", 1.0,
			nature_region_overrides, nature_region_labels))
		if runoff.disturb(at, entry.w, strength, decay):
			_pressure_turn += i + 1
			break


func _mover_bow_contact(shape: Dictionary, point: Vector2, heading: Vector2, radius: float) -> Vector3:
	var center: Vector2 = shape.get("center", point)
	var bow_offset := 0.65 * float(shape.get("radius", radius))
	var half_width := float(shape.get("radius", radius))
	if shape.has("half"):
		var half: Vector2 = shape.half
		var direction := heading.rotated(-float(shape.angle)).abs()
		bow_offset = half.dot(direction) * 0.88
		half_width = half.dot(Vector2(direction.y, direction.x))
	var bow := center + heading * bow_offset
	return Vector3(bow.x, bow.y, maxf(half_width, 0.12))


func _uses_wading_steps(mover: Node3D) -> bool:
	if mover is EmberPlayer:
		return not mover._trial_swimming and (mover.is_on_floor() or mover._step_active)
	return mover.get_parent() is EmberPartyFollowers


func inject_inlet_waves() -> void:
	if inlet_sources.is_empty(): return
	if inlet_wave_strength <= 0.0 and not inlet_demand_enabled: return
	inlet_time += Ripple.TICK
	var camera := get_viewport().get_camera_3d() if inlet_demand_enabled else null
	var active_points := PackedVector2Array()
	for i in inlet_sources.size():
		var inlet := inlet_sources[i]
		var activity := 1.0
		if inlet_demand_enabled:
			var target := inlet_demand(inlet, camera) if inlet_wave_strength > 0.0 else 0.0
			var fade := INLET_FADE_IN if target > float(inlet.activity) else INLET_FADE_OUT
			activity = move_toward(float(inlet.activity), target, Ripple.TICK / fade)
			inlet.activity = activity
			inlet.tail = maxf(0.0, float(inlet.tail) - Ripple.TICK)
		if activity > 0.0 and inlet_wave_strength > 0.0:
			var turbulence := inlet_turbulence.get_noise_2d(inlet_time * (0.65 + inlet.speed), i * 31.0)
			var strength: float = inlet_wave_strength * inlet.strength * turbulence * 0.42 * activity
			field.emit_downstream(inlet.at, inlet.heading, inlet.width, strength, inlet.level)
			wake_time = WAKE_LIFETIME
			# The global wake timer consumes this same tick after injection.
			inlet.tail = WAKE_LIFETIME - Ripple.TICK
		if inlet_demand_enabled and float(inlet.tail) > 0.0:
			active_points.append(inlet.at)
	if inlet_demand_enabled:
		field.set_simulated_inlets(active_points)


func inlet_demand(inlet: Dictionary, camera: Camera3D) -> float:
	var at: Vector2 = inlet.at
	var beside_player := 0.0
	if is_instance_valid(player):
		# The 3D distance excludes a camera or character high above the water.
		var origin := Vector3(at.x, inlet.level, at.y)
		beside_player = 1.0 - smoothstep(INLET_PLAYER_RANGE.x, INLET_PLAYER_RANGE.y,
			player.global_position.distance_to(origin))
	if not is_instance_valid(camera) or beside_player >= 1.0:
		return beside_player
	var center := Vector3(at.x, inlet.level, at.y)
	var depth := -camera.to_local(center).z
	if depth <= camera.near or depth >= camera.far:
		return beside_player
	var viewport_size := camera.get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return beside_player
	var ndc := camera.unproject_position(center) / viewport_size
	# A little screen margin warms the source before it reaches the edge of the image.
	var outside := maxf(absf(ndc.x - 0.5), absf(ndc.y - 0.5)) - 0.5
	var in_view := 1.0 - smoothstep(0.0, 0.10, outside)
	if in_view <= 0.0:
		return beside_player
	var projection := camera.get_camera_projection()
	var divisor := 1.0 if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else depth
	var projected_height := absf(projection.y.y) * maxf(1.0, float(inlet.width)) / (2.0 * divisor)
	var large_in_frame := smoothstep(INLET_SCREEN_RANGE.x, INLET_SCREEN_RANGE.y, projected_height)
	return maxf(beside_player, in_view * large_in_frame)


func inject_contact(delta: float) -> void:
	var position := player.global_position
	var at := Vector2(position.x, position.z)
	var level := flow.surface_at(position)
	var immersion := level - position.y
	var wet := immersion > (0.01 if was_wet else 0.05)
	if wet and not was_wet:
		field.impulse(at, clampf(0.072 + maxf(-player.velocity.y, 0.0) * 0.044, 0.072, 0.25), level)
		wake_time = WAKE_LIFETIME
	elif wet:
		var travel := at - previous_wet_position
		if travel.length_squared() < 0.16:
			var current := flow.velocity_at(at)
			var relative := travel / delta - current
			var speed := minf(relative.length(), 5.0)
			if speed > 0.12:
				var strength := lerpf(0.054, 0.068, smoothstep(0.04, 0.4, current.length()))
				field.push_at(at, relative.normalized(), immersion, speed * delta * strength, level)
				wake_time = WAKE_LIFETIME
	previous_wet_position = at
	was_wet = wet


func update_surface_contact() -> void:
	if not is_inside_tree(): return
	update_rocks()
	if not is_instance_valid(player) or not player.is_inside_tree(): return
	var position := player.get_global_transform_interpolated().origin
	var at := Vector2(position.x, position.z)
	var level := flow.surface_at(position)
	var current := flow.velocity_at(at) if was_wet else Vector2.ZERO
	var flowing := smoothstep(0.04, 0.48, current.length())
	var relative := Vector2(player.velocity.x, player.velocity.z) - current
	var speed := relative.length()
	var immersion := smoothstep(0.025, 0.27, level - position.y) if was_wet else 0.0
	var strength := smoothstep(lerpf(0.16, 0.08, flowing), 2.6, speed) * immersion
	strength = lerpf(strength, sqrt(strength), flowing)
	var blockage := immersion * flowing
	for surface in water_surfaces:
		surface.set_shader_parameter("contact_strength", strength)
		surface.set_shader_parameter("contact_blockage", blockage)
		if strength > 0.0 or blockage > 0.0:
			surface.set_shader_parameter("contact_position", at)
			surface.set_shader_parameter("contact_heading", relative.normalized())
			surface.set_shader_parameter("contact_level", level)
			surface.set_shader_parameter("contact_flow", flowing)
