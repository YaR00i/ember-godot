@tool
extends RefCounted
## Adapter from a Terrain3D map to the existing Ember road, lot and house builders.

const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const Math = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const Apron = preload("res://addons/ember_import/ember_house_apron.gd")
const BasementGround = preload("res://addons/ember_import/ember_native_basement_ground.gd")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const StairFlight = preload("res://scripts/ember_stair_flight.gd")
const Layout = preload("res://addons/ember_import/ember_building_layout.gd")
const Buildings = preload("res://addons/ember_import/ember_voxel_building_generator.gd")
const HeroScale = preload("res://scripts/ember_exploration_hero_scale.gd")
const ORIGIN := &"_ember_construction_origin"
const HOUSE := &"_ember_construction_house"
const COMPOUND := &"compound"
const COMPOUND_ROOT := &"КорпусаИПереходы"
const COMPOUND_PORT := &"_ember_compound_port"
const COMPOUND_LINK_DECK_M := 0.20
const COMPOUND_LINK_HEAD_M := 2.40
const COMPOUND_LINK_TOP_M := 2.58
const COMPOUND_LINK_WALL_MIN_M := 0.01
const COMPOUND_UPPER_MIN_M := 2.5
const COMPOUND_ROUND_PROFILE := "round_tower"
const TOWER_LEVELS := "tower_levels"
const TOWER_SPIRAL := "tower_spiral"
const ROOF_LANDING := "roof_landing"
const ROOF_LANDING_EDGE := "roof_landing_edge"
const ROOF_RAMPART_PORTS := "rampart_ports"
const RAMPART := Plot.RAMPART_META
const RAMPART_GATE := "rampart_gate"
const COMPOUND_FOOTPRINT := &"_ember_compound_footprint"
const SECONDARY_DOOR := &"_ember_construction_secondary_door"
const ROAD := &"_ember_construction_road"
const MEDIAN := &"РазделительнаяПолоса"
const STYLES := &"_ember_construction_styles"
const HOUSE_PHASE := "house_phase"
enum HousePhase { FLOOR, WALLS, ROOF }
const CONTOUR := "building_contour"
const UPPER_CONTOUR := "upper"
const UPPER_FLOOR := "upper_floor"
const UPPER_FLOOR_ENABLED := "upper_floor_enabled"
const UPPER_FLOOR_FINISH := "upper_floor_finish"
const FLOOR_OPENING := "floor_opening"
const THIRD_STOREY := "third_storey"
const FLOOR_FINISH_THICKNESS := Rooms.FLOOR_FINISH_THICKNESS
const CONTOUR_DECK := &"_ember_contour_deck"
const CONTOUR_WALL_CUT := &"_ember_contour_wall_cut"
const CONTOUR_CORNER := &"_ember_contour_corner"
const CONTOUR_TRIM := &"_ember_contour_trim"
const CONTOUR_SAMPLE_LIMIT := 256
const CONTOUR_ROOF := "contour_roof"
const CANOPY_SUPPORTS := &"CanopySupports"
const CANOPY_FOOT_HALF_M := 0.23
const CONTOUR_ROOF_THICKNESS := 0.16
const CONTOUR_ROOF_MAX_RISE_M := 36.0
const ROUND_PART := &"_ember_round_building_part"
const ROUND_PART_DEFAULT := {"radius": 2.75, "height": 5.5, "base_depth": 0.7, "roof_height": 2.5}
const OPEN_CONTOUR := &"_ember_open_contour"
const CONTOUR_MIN_EDGE := Layout.CONTOUR_MIN_EDGE
const WING_PART := &"_ember_house_wing"
const YARD_WALL := &"_ember_house_yard_wall"
const BALCONY := &"_ember_house_balcony"
const BALCONY_RAILS := {
	Plot.RAIL_METAL: "Металл", Plot.RAIL_STONE: "Камень",
	Plot.RAIL_WOOD: "Деревянные перила", Plot.RAIL_DIAMOND: "Металл с ромбами",
}
const BALCONY_END_MARGIN := 0.22
const BALCONY_MIN_WIDTH := 2.5
const WING_ROOF_JOIN := &"_ember_wing_roof_fitted"
const TERRACE := &"_ember_terrace_piece"
const WALL_ID := &"_ember_construction_wall_id"
const LOT_FENCE := &"_ember_construction_lot_fence"
const LOT_FENCE_STYLE := &"_ember_lot_fence_style"
const LOT_FENCE_ASSET := &"_ember_lot_fence_asset"
const LOT_GATE_STYLE := &"_ember_lot_gate_style"
const TERRACE_WIDTHS := {"retaining_wall": [0.8, 1.4], "stairs": [1.6, 2.4, 1.6, 2.4]}
const STEP_TREAD := 0.35
const PORCH_STYLES := ["Обычное крыльцо", "Козырёк", "Козырёк с колоннами"]
const PORTICO_COLORS := [Color("e1ccaa"), Color("b2a798"), Color("9e846e")]
const PORTICO_COLOR_NAMES := ["Песочный", "Светло-серый", "Тёплый бежевый"]
const STEP_RISE_LIMIT := EmberPlayer.STEP_VOXELS / 16.0 * 0.72
const GRIDS := [Vector2i(6, 7), Vector2i(9, 8)]
const LOT_MIN_SIZE := 4
const LOT_MAX_SIZE := 40
const WIDTHS := [3.5, 6.0]
const HOUSE_MAX_SIZE := 8.0
const COLORS := [Color("ecdab5"), Color("c68d70"), Color("b2bd9d")]
const ROAD_SURFACES := ["paving", "stone"]
const BRIDGE_STYLES := ["wood", "stone", "broken"]
const BRIDGE_WIDTH := 2.4
const BRIDGE_MAX_LENGTH := 64.0
const ROOF_COLORS := [Color("925e49"), Color("586e78"), Color("66554b")]
const ROOF_TINTS := ["Терракота", "Сланец", "Тёмно-коричневая"]
const ROOF_TEXTURES := [0, 8, 9, 13, Plot.ROOF_SLATE_SHINGLES]
const ROOF_EAVE_COLORS := [Color("775640"), Color("3b322d"), Color("aea38a")]
const DOOR_COLORS := [Color("755446"), Color("42676b")]
const FACADE_TRIM_STYLES := {
	"plinth_style": [
		["Серый гладкий", 0, Color("727570")],
		["Светлый тёсаный камень", 6, Color("e8dbc6")],
		["Тёмная каменная кладка", 2, Color("81878a")],
	],
	"corner_post_style": [
		["Гладкий тёмный брус", 0, Color("4c4035")],
		["Тёплый рисованный брус", 14, Color("b58a62")],
		["Серый брус", 14, Color("969fa1")],
	],
	"belt_style": [
		["Гладкий тёмный пояс", 0, Color("4c4035")],
		["Рисованный брус", 14, Color("a78059")],
		["Светлый каменный пояс", 6, Color("f2e2ca")],
	],
}

var map: EmberMapLoader
var props: Node3D
var terrain: Terrain3D
var origin: Vector2
var extent: Vector2i
var terrain_draft := {}
var restored_basement_ground := {}
var deck_draft := {}
var _decks: Array[Dictionary] = []
var _crossing_water: Array[Dictionary] = []
var _crossing_water_ready := false


func _init(target: EmberMapLoader) -> void:
	map = target
	props = map.get_node_or_null("Props") as Node3D
	terrain = map.authored_terrain3d as Terrain3D
	var step := terrain.region_size * terrain.vertex_spacing
	var regions := terrain.data.get_region_locations()
	var low := Vector2.ZERO
	var high := Vector2.ZERO
	if not regions.is_empty():
		low = Vector2(regions[0]) * step
		high = low + Vector2.ONE * step
		for region in regions:
			low = low.min(Vector2(region) * step)
			high = high.max((Vector2(region) + Vector2.ONE) * step)
	origin = map.get_meta(ORIGIN, low)
	extent = Vector2i((high - origin).ceil()).clamp(Vector2i.ZERO, Vector2i.ONE * Plan.MAX_WORLD_M)
	refresh_decks()


func read_plan() -> Resource:
	var current: Resource = Plan.read(map)
	return current.working_copy() if current != null else Plan.new()


func coords(global_point: Vector3) -> Vector2:
	return Vector2(global_point.x, global_point.z) - origin


func sample(point: Vector2) -> Dictionary:
	var world := point + origin
	var floor := map.surface_floor_sample(Vector3(world.x, 0.0, world.y))
	if not floor.get("solid", false) and not restored_basement_ground.is_empty():
		var height := BasementGround.restored_height(terrain, world, restored_basement_ground)
		if is_finite(height):
			floor = {"solid": true, "position": Vector3(world.x, height, world.y)}
	if not floor.get("solid", false):
		return floor
	var sea := _sea_level()
	var at: Vector3 = floor.position
	if not terrain_draft.is_empty():
		at.y = surface_height(at)
	return {"solid": true, "position": props.to_local(at), "submerged": at.y <= sea, "water_y": sea - props.global_position.y}


func crossing_sample(point: Vector2) -> Dictionary:
	var hit := sample(point)
	if not hit.get("solid", false): return hit
	if not _crossing_water_ready:
		_crossing_water = Watercourse.construction_surfaces(self)
		_crossing_water_ready = true
	var height := Watercourse.construction_level(_crossing_water, point + origin)
	if not is_finite(height): return hit
	var local_height := props.to_local(Vector3(point.x + origin.x, height, point.y + origin.y)).y
	if local_height > hit.water_y:
		hit.water_y = local_height
		hit.submerged = hit.position.y < local_height - 0.01
		hit.local_water = hit.submerged
	return hit


func crossing_floor(point: Vector2) -> Vector3:
	var hit := crossing_sample(point)
	return hit.position if hit.get("solid", false) and not hit.get("submerged", false) else Vector3.INF


func invalidate_crossing_surfaces() -> void:
	_crossing_water_ready = false
	_crossing_water.clear()


func _sea_level() -> float:
	if terrain.ocean_enabled and terrain.ocean_material is ShaderMaterial:
		var level: Variant = terrain.ocean_material.get_shader_parameter("sea_level")
		if level is float: return level
	return -INF


func surface_height(at: Vector3, draft := {}) -> float:
	var base := terrain.data.get_surface_height(at)
	var heights := terrain_draft if draft.is_empty() else draft
	if heights.is_empty() or not is_finite(base): return base
	# Add the draft's interpolated height delta over the native surface.
	var grid := Vector2(at.x, at.z) / terrain.vertex_spacing
	if grid.distance_squared_to(grid.round()) * terrain.vertex_spacing ** 2 < 0.0001:
		return base + _draft_delta(Vector2i(grid.round()), heights)
	var first := Vector2i(grid.floor())
	var fraction := grid - Vector2(first)
	var top := lerpf(_draft_delta(first, heights), _draft_delta(first + Vector2i.RIGHT, heights), fraction.x)
	var bottom := lerpf(_draft_delta(first + Vector2i.DOWN, heights), _draft_delta(first + Vector2i.ONE, heights), fraction.x)
	return base + lerpf(top, bottom, fraction.y)


func _draft_delta(cell: Vector2i, heights: Dictionary) -> float:
	if not heights.has(cell): return 0.0
	var world := Vector2(cell) * terrain.vertex_spacing
	return float(heights[cell]) - terrain.data.get_height(Vector3(world.x, 0, world.y))


func dry(point: Vector2) -> Vector3:
	var hit := sample(point)
	return hit.position if hit.get("solid", false) and not hit.get("submerged", false) else Vector3.INF


func global_surface(point: Vector2) -> Vector3:
	var at := dry(point)
	return props.to_global(at) if at.is_finite() else Vector3.INF


func refresh_decks() -> void:
	invalidate_crossing_surfaces()
	_decks.clear()
	if props == null: return
	for child in props.get_children():
		var record: Variant = child.get_meta(Plan.LEVEL_META, {})
		if record is Dictionary and record.has("quay"): _decks.append(record)


func construction_deck(point: Vector2, include_draft := true) -> Dictionary:
	if include_draft and deck_draft.has("quay") and _deck_contains(deck_draft, point): return deck_draft
	for deck in _decks:
		if include_draft and deck.id == deck_draft.get("id", ""): continue
		if _deck_contains(deck, point): return deck
	return {}


static func _deck_contains(deck: Dictionary, point: Vector2) -> bool:
	return Rect2(deck.rect).grow(0.001).has_point(point) and Geometry2D.is_point_in_polygon(point, deck.points)


func deck_position(point: Vector2, deck: Dictionary) -> Vector3:
	var world := point + origin
	return props.to_local(Vector3(world.x, float(deck.height) + Plan.LEVEL_PAVING_LIFT, world.y))


func construction_sample(point: Vector2, deck := {}) -> Dictionary:
	if deck.is_empty(): deck = construction_deck(point)
	if deck.is_empty(): return sample(point)
	var at := deck_position(point, deck)
	var sea := _sea_level() - props.global_position.y
	return {"solid": true, "position": at, "submerged": at.y <= sea, "water_y": sea}


func construction_floor(point: Vector2) -> Vector3:
	var hit := construction_sample(point)
	return hit.position if hit.get("solid", false) and not hit.get("submerged", false) else Vector3.INF


func construction_global_surface(point: Vector2) -> Vector3:
	var at := construction_floor(point)
	return props.to_global(at) if at.is_finite() else Vector3.INF


func make_road(id: String, points: PackedVector2Array, style: int, join := {},
		radii := PackedFloat32Array(), host := {}, loop := false, finish := {}, lifts := PackedFloat32Array(), structure := {},
		finish_host := {}, collision := true, saved_width := 0.0, widths := PackedFloat32Array(), validate_only := false) -> Dictionary:
	var quay_entry: Dictionary = structure.get("quay_entry", {})
	if not quay_entry.is_empty():
		var end := 0 if quay_entry.end == 0 else -1
		points = points.duplicate()
		points[end] = quay_entry.point
		var toward := points[1 if end == 0 else -2] - points[end]
		if absf(Vector2(quay_entry.axis).angle_to(toward)) > PI * 0.35:
			return {"error": "От прохода набережной ведите первый отрезок наружу, затем добавьте поворот."}
	var width := saved_width if saved_width > 0.0 else (6.0 if style >= ROAD_SURFACES.size() else 3.0)
	var parameters := {"width_m": width, "edge_m": 0.5, "grade_percent": 25.0, "surface": ROAD_SURFACES[style % ROAD_SURFACES.size()]}
	var at_end := join.has("end")
	var title := "Кольцевая улица" if loop else ("Продолжение улицы" if at_end else ("Ответвление" if not join.is_empty() else ("Улица с поворотом" if points.size() > 2 else "Улица")))
	var region := {"id": id, "name": title, "kind": "road", "enabled": true, "points_m": points.duplicate(), "parameters": parameters}
	if loop: region.closed_loop = true
	if not widths.is_empty():
		if not Math.point_widths_valid(widths, points, 1.5, 16.0):
			return {"error": "Ширина точки дороги должна быть от 1,5 до 16 м."}
		if widths.count(0.0) != widths.size(): region.road_widths_m = widths.duplicate()
	if not lifts.is_empty():
		if lifts.size() != points.size() or loop: return {"error": "Для каждой точки улицы нужна своя высота."}
		for lift in lifts:
			if not is_finite(lift) or lift < 0.0 or lift > 12.0:
				return {"error": "Подъём точки дороги должен быть от 0 до 12 м."}
		if lifts.count(0.0) < lifts.size(): region.road_lift_m = lifts.duplicate()
		if join.has("end"):
			var host_lifts: PackedFloat32Array = host.get("road_lift_m", PackedFloat32Array())
			var required := host_lifts[0 if join.end == 0 else -1] if not host_lifts.is_empty() else 0.0
			if not is_equal_approx(lifts[0], required):
				return {"error": "Высота начала должна совпадать с концом улицы."}
	if not structure.is_empty():
		if loop: return {"error": "Кольцо строится по рельефу."}
		if structure.get("span", false) and region.has("road_lift_m"):
			return {"error": "Каменный пролёт берёт высоту с двух въездов. Сбросьте подъём отдельных точек."}
		region.road_structure = structure.duplicate(true)
	var error := Math.road_ring_error(region, extent) if loop else Math.path_error(points, extent)
	if not error.is_empty(): return {"error": error}
	var profile := {}
	if at_end:
		profile = Math.road_end_profile(host, join.end)
		if loop:
			var tangent := points[-1].direction_to(points[1])
			var axis: Vector2 = profile.axis
			if absf(axis.dot(tangent)) > 0.55 or axis.dot((points[1] + points[-1]) * 0.5 - points[0]) <= 0.0:
				return {"error": "Расположите центр кольца впереди свободного конца дороги."}
			profile = {}
		else:
			error = Math.road_end_error(profile, points, Math.road_point_width(region, 0))
			if not error.is_empty(): return {"error": error}
		region.road_end_join = join
	elif not join.is_empty():
		region.road_join = join
	if not finish.is_empty(): region.road_finish_join = finish
	for radius in radii:
		if radius != -1.0:
			region.corner_radii_m = radii
			break
	error = Math.road_corner_error(region)
	if not error.is_empty(): return {"error": error}
	if region.has("road_join"):
		profile = Math.road_branch_profile(region, host)
	region.bounds = Math.road_region_bounds(region, extent, profile)
	if structure.get("span", false):
		if not join.is_empty(): profile.span_start_lift = road_lift_at(host, points[0])
		if not finish.is_empty():
			profile.span_end_lift = road_lift_at(finish_host, points[-1])
			if finish.fraction in [0.0, 1.0]:
				var target := Math.road_end_profile(finish_host, int(finish.fraction))
				var direction: Vector2 = -target.axis
				profile.span_end_width = target.width
				profile.span_end_normal = Vector2(direction.y, -direction.x)
	var place := func(point: Vector2) -> Vector3:
		var world := point + origin
		return props.to_local(Vector3(world.x, props.global_position.y, world.y))
	var deck := _road_support_deck(region, profile)
	var diagnostics := {"water": false}
	var support := func(point: Vector2) -> Dictionary:
		if not deck.is_empty(): return construction_sample(point, deck)
		var hit := crossing_sample(point)
		diagnostics.water = diagnostics.water or hit.get("local_water", false)
		return hit
	var output := Plot.make_surface_road(region, support, 1.0, place, false, 96.0, profile, validate_only)
	if output.has("error"):
		if diagnostics.water and not structure.get("span", false):
			output.error = "Дорога пересекает воду. Выберите мост или проведите дорогу по суше."
		return output
	if validate_only: return {"region": region}
	var node: MeshInstance3D = output.node
	node.name = region.name.replace(" ", "")
	node.set_meta(ROAD, id)
	# Keep the host pavement continuous through the junction.
	if region.has("road_join") or region.has("road_finish_join"): node.position.y -= 0.018
	if loop and at_end: node.position.y += 0.012
	if collision: node.create_trimesh_collision()
	return {"region": region, "node": node}


func make_median(road: MeshInstance3D, region: Dictionary, regions: Array) -> MeshInstance3D:
	if float(region.parameters.width_m) <= 3.0: return null
	var curve := Math.road_curve(region)
	var branch := region.has("road_join")
	var profile := Math.road_attachment_profile(region, regions)
	var first: float = profile.get("branch_median_start", 3.6 if branch else 0.65)
	if profile.get("width", 6.0) < 6.0: first = 4.0
	var length := curve.get_baked_length()
	var end := length - 0.65
	if end <= first: return null
	var openings := PackedVector2Array()
	for arm: Dictionary in regions:
		var join: Dictionary = arm.get("road_join", {})
		if arm.get("road_finish_join", {}).get("host", "") == region.id: join = arm.road_finish_join
		if join.get("host") != region.id or not arm.get("enabled", true): continue
		var center := length * float(join.fraction)
		var axis := Math.road_frame(curve, center).y
		var lead: Vector2 = arm.points_m[-1].direction_to(arm.points_m[-2]) if join == arm.get("road_finish_join", {}) \
			else arm.points_m[0].direction_to(arm.points_m[1])
		var reach := float(arm.parameters.width_m) * 0.5 / maxf(0.5, absf(axis.cross(lead))) + 0.5
		openings.append(Vector2(center - reach, center + reach))
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var station := 0.0
	var previous := curve.get_point_position(0)
	var last := PackedVector3Array()
	var vertex_count := 0
	for frame in Math.road_frames(region, curve):
		station += frame.origin.distance_to(previous)
		previous = frame.origin
		if station < first or station > end or _in_median_opening(station, openings):
			last.clear()
			continue
		var row := PackedVector3Array()
		for side in [-0.20, 0.20]:
			var at := dry(frame.origin + frame.x * side)
			if not at.is_finite(): return null
			row.append(at + Vector3.UP * (0.071 - (0.018 if branch else 0.0)) - road.position)
		if not last.is_empty():
			for point in [last[0], row[0], row[1], last[0], row[1], last[1]]:
				strip.set_normal(Vector3.UP)
				strip.add_vertex(point)
				vertex_count += 1
		last = row
	if vertex_count == 0: return null
	var median := MeshInstance3D.new()
	median.name = MEDIAN
	median.mesh = strip.commit()
	median.material_override = Plot.wall_finish(Color("59654c"), 0, 1.0)
	median.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	median.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return median


func _in_median_opening(station: float, openings: PackedVector2Array) -> bool:
	for gap in openings:
		if station >= gap.x and station <= gap.y: return true
	return false


func _road_support_deck(road: Dictionary, profile: Dictionary) -> Dictionary:
	if road.get("road_structure", {}).get("span", false): return {}
	var curve := Math.road_curve(road)
	var deck := construction_deck(curve.sample_baked(curve.get_baked_length() * 0.5))
	if not deck.is_empty() and Geometry2D.clip_polygons(Math.road_end_outline(road, curve, profile), deck.points).is_empty():
		return deck
	return {}


func road_style(road: Dictionary) -> int:
	var base := maxi(0, ROAD_SURFACES.find(road.parameters.get("surface", "")))
	return base + ROAD_SURFACES.size() if road.parameters.width_m > 3.0 else base


func branch_anchor(regions: Array, point: Vector2) -> Dictionary:
	var best := {}
	var distance := INF
	for road: Dictionary in regions:
		if road.get("kind") != "road" or not road.get("enabled", true) or road.has("road_join") or road.has("support_placement_id"):
			continue
		var hit := Math.road_branch_anchor(road, point)
		if hit.is_empty() or hit.point.distance_to(point) >= distance: continue
		best = hit
		distance = hit.point.distance_to(point)
	return best


func crossing_anchor(regions: Array, point: Vector2) -> Dictionary:
	var taken := {}
	for branch: Dictionary in regions:
		var join: Dictionary = branch.get("road_join", {})
		if branch.get("enabled", true) and join.has("opposite"): taken[join.opposite] = true
	var best := {}
	var distance := 1.75
	for branch: Dictionary in regions:
		var join: Dictionary = branch.get("road_join", {})
		if join.is_empty() or join.has("opposite") or taken.has(branch.id) or not branch.get("enabled", true): continue
		var anchor: Vector2 = branch.points_m[0]
		var gap := point.distance_to(anchor)
		if gap >= distance: continue
		best = {"host": join.host, "fraction": join.fraction, "point": anchor, "opposite": branch.id}
		distance = gap
	return best


func road_lift_at(road: Dictionary, point: Vector2) -> float:
	if not road.has("road_lift_m"): return 0.0
	var curve := Math.road_curve(road)
	var lift := Math.road_lift_profile(road, curve)
	return lift.sample(curve.get_closest_offset(point) / curve.get_baked_length())


func road_crossings(road: Dictionary, regions: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if road.points_m.size() < 2 or not Math.road_corner_error(road).is_empty(): return result
	var curve := Math.road_curve(road)
	var line := curve.get_baked_points()
	var bounds := Rect2(Math.road_region_bounds(road, extent))
	var length := curve.get_baked_length()
	for host: Dictionary in regions:
		if host.kind != "road" or host.id == road.get("id", "") or not host.get("enabled", true) \
				or host.has("support_placement_id") or not bounds.intersects(Rect2(host.bounds)): continue
		var axis := Math.road_curve(host)
		for at: Vector2 in _crossing_points(line, axis.get_baked_points()):
			var along := curve.get_closest_offset(at)
			var station := axis.get_closest_offset(at)
			if minf(along, length - along) < 0.08: continue
			if not host.get("closed_loop", false) and minf(station, axis.get_baked_length() - station) < 0.08: continue
			var draft_y := _crossing_height(road, at, curve, regions)
			var host_y := _crossing_height(host, at, axis, regions)
			if not is_finite(draft_y) or not is_finite(host_y): continue
			result.append({"point": at, "host": host, "station": along, "fraction": station / axis.get_baked_length(),
				"height": minf(draft_y, host_y), "upper": maxf(draft_y, host_y),
				"kind": "level" if absf(draft_y - host_y) < 0.12 else ("over" if draft_y > host_y else "under")})
	result.sort_custom(func(a: Dictionary, b: Dictionary): return a.station < b.station)
	return result


static func _crossing_points(first: PackedVector2Array, second: PackedVector2Array) -> PackedVector2Array:
	var found := PackedVector2Array()
	for i in range(1, first.size()):
		var a := first[i - 1]
		var b := first[i]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(0.001)
		for j in range(1, second.size()):
			var c := second[j - 1]
			var d := second[j]
			if not box.intersects(Rect2(c, Vector2.ZERO).expand(d), true): continue
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
			if hit is Vector2 and not Array(found).any(func(at: Vector2): return at.distance_squared_to(hit) < 0.01):
				found.append(hit)
	return found


func _crossing_height(road: Dictionary, at: Vector2, curve: Curve2D, regions: Array) -> float:
	if not road.get("road_structure", {}).get("span", false):
		return construction_global_surface(at).y + road_lift_at(road, at) + 0.0625
	var ends: PackedVector2Array = road.points_m
	var lifts: Vector2 = road.get("span_preview_lift", Vector2.ZERO)
	if not road.has("span_preview_lift"):
		for other: Dictionary in regions:
			if other.id == road.get("road_end_join", road.get("road_join", {})).get("host", ""):
				lifts.x = road_lift_at(other, ends[0])
			if other.id == road.get("road_finish_join", {}).get("host", ""): lifts.y = road_lift_at(other, ends[-1])
	var levels := road_span_levels(road, lifts)
	return lerpf(levels.x, levels.y, curve.get_closest_offset(at) / curve.get_baked_length()) + props.global_position.y + 0.0625


func through_crossing(road: Dictionary, crossings: Array[Dictionary], regions: Array) -> Dictionary:
	var level := crossings.filter(func(crossing: Dictionary): return crossing.kind == "level")
	if level.is_empty(): return {}
	var crossing: Dictionary = level[0].duplicate()
	if level.size() > 1:
		crossing.error = "В черновике несколько перекрёстков. Проведите улицу отдельными отрезками."
		return crossing
	var host: Dictionary = crossing.host
	var at: Vector2 = crossing.point
	var anchor := Math.road_branch_anchor(host, at)
	if host.has("road_join") or anchor.is_empty() or road.has("road_lift_m") or host.has("road_lift_m") \
			or road.get("road_structure", {}).get("span", false) or host.get("road_structure", {}).get("span", false):
		crossing.error = "Здесь перекрёсток не помещается. Выберите участок основной дороги на грунте дальше от её конца."
		return crossing
	crossing.point = anchor.point
	crossing.fraction = anchor.fraction
	for region: Dictionary in regions:
		for key in ["road_join", "road_finish_join"]:
			var link: Dictionary = region.get(key, {})
			if link.get("host", "") == host.id and absf(float(link.get("fraction", -1)) - anchor.fraction) \
					* Math.road_curve(host).get_baked_length() < float(road.parameters.width_m) and region.get("enabled", true):
				crossing.error = "Это место уже занято примыканием."
				return crossing
	var points: PackedVector2Array = road.points_m
	var split := -1
	for i in range(1, points.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(anchor.point, points[i - 1], points[i])
		if nearest.distance_squared_to(anchor.point) < 0.0025:
			split = i
			break
	if split == -1:
		crossing.error = "Поставьте перекрёсток на прямом участке черновика."
		return crossing
	var radii := Math.road_radii(road)
	var arms: Array[Dictionary] = []
	for side in [-1, 1]:
		var branch := PackedVector2Array([anchor.point])
		var corners := PackedFloat32Array([-1.0])
		var indices := range(split - 1, -1, -1) if side == -1 else range(split, points.size())
		for i in indices:
			if branch.size() == 1 and branch[0].is_equal_approx(points[i]): continue
			branch.append(points[i])
			corners.append(radii[i])
		var error := Math.path_error(branch, extent)
		if error.is_empty():
			error = Math.road_branch_error(host, anchor.fraction, branch, arms[0].points if not arms.is_empty() else PackedVector2Array())
		if not error.is_empty():
			crossing.error = error
			return crossing
		arms.append({"points": branch, "radii": corners})
	crossing.arms = arms
	return crossing


func road_passage(road: Dictionary, regions: Array, replacement: MeshInstance3D = null) -> Dictionary:
	if road.points_m.size() < 2 or not Math.road_corner_error(road).is_empty(): return {}
	var curve := Math.road_curve(road)
	var length := curve.get_baked_length()
	if length < 1.0 or length > 96.0: return {}
	var profile := Math.road_attachment_profile(road, regions)
	var bounds := Rect2(Math.road_region_bounds(road, extent, profile))
	bounds.position += origin
	var minimum := float(HeroScale.HEIGHT_BLOCKS.values().max()) * map.imported_tile_size + 0.05
	var lift := Math.road_lift_profile(road, curve)
	var span: bool = road.get("road_structure", {}).get("span", false) == true
	var entries := Vector2.ZERO
	if span:
		var network: Array = regions if road.has("span_preview_lift") else read_plan().regions
		entries = Vector2(_crossing_height(road, road.points_m[0], curve, network),
			_crossing_height(road, road.points_m[-1], curve, network))
	var floor_at := func(at: Vector2, ratio: float) -> float:
		return lerpf(entries.x, entries.y, ratio) if span else \
			construction_global_surface(at - origin).y + (lift.sample(ratio) if lift != null else 0.0) + 0.0625
	var result := {}
	for region: Dictionary in regions:
		if region.kind != "road" or not region.get("enabled", true) or region.id == road.get("id", ""): continue
		var structure: Dictionary = region.get("road_structure", {})
		if not region.has("road_lift_m") and not structure.get("span", false): continue
		var deck := replacement if replacement != null else find_piece(ROAD, region.id) as MeshInstance3D
		if deck == null: continue
		var wall := deck.get_node_or_null("RoadMasonry") as MeshInstance3D
		if wall == null or wall.mesh == null or deck.mesh == null: continue
		var deck_pose := props.global_transform * deck.transform
		var wall_pose := deck_pose * wall.transform
		var wall_box := wall_pose * wall.get_aabb()
		var footprint := Rect2(Vector2(wall_box.position.x, wall_box.position.z),
			Vector2(wall_box.size.x, wall_box.size.z)).grow(0.001)
		if not bounds.intersects(footprint): continue
		var clearance := _measure_road_passage(road, curve, profile, deck.mesh, wall.mesh,
			deck_pose, wall_pose, footprint, wall_box.end.y + 0.1, minimum, floor_at)
		if clearance.has("error"): return clearance
		if not clearance.is_empty() and clearance.height < result.get("height", INF): result = clearance
	return result


func _measure_road_passage(road: Dictionary, curve: Curve2D, profile: Dictionary,
		deck: Mesh, wall: Mesh, deck_pose: Transform3D, wall_pose: Transform3D,
		footprint: Rect2, top: float, minimum: float, floor_at: Callable) -> Dictionary:
	var length := curve.get_baked_length()
	var deck_mesh := deck.generate_triangle_mesh()
	var wall_mesh := wall.generate_triangle_mesh()
	if deck_mesh == null or wall_mesh == null: return {}
	var deck_inverse := deck_pose.affine_inverse()
	var wall_inverse := wall_pose.affine_inverse()
	var result := {}
	var station := 0.0
	var previous := curve.get_point_position(0)
	for frame in Math.road_frames(road, curve, 0.25):
		station += previous.distance_to(frame.origin)
		previous = frame.origin
		var section := Math.road_pavement_frame(road, frame, profile, station)
		var center := section.origin + origin
		var edge := section.x.abs()
		if not footprint.intersects(Rect2(center - edge, edge * 2.0).grow(0.01)): continue
		var columns := maxi(2, ceili(section.x.length() * 8.0))
		var ratio := curve.get_closest_offset(section.origin) / length
		for col in range(columns + 1):
			var at := center + section.x * lerpf(-1.0, 1.0, float(col) / columns)
			if not footprint.has_point(at): continue
			var floor_y: float = floor_at.call(at, ratio)
			if not is_finite(floor_y) or floor_y + 0.10 >= top: continue
			var floor_point := Vector3(at.x, floor_y, at.y)
			var above := Vector3(at.x, top, at.y)
			var ceiling := deck_mesh.intersect_segment(deck_inverse * floor_point, deck_inverse * above)
			if ceiling.is_empty() or (deck_pose * Vector3(ceiling.position)).y - floor_y <= 0.10: continue
			var underside := wall_mesh.intersect_segment(wall_inverse * floor_point, wall_inverse * above)
			var height := (wall_pose * Vector3(underside.position)).y - floor_y if not underside.is_empty() else 0.0
			if height < minimum:
				var message := "Полотно упирается в кладку."
				if height > 0.0:
					message = "Мало места под аркой: %.2f м из %.2f м." % [floorf(height * 100.0) / 100.0, minimum]
				return {"point": floor_point, "height": height, "error": message}
			if height < result.get("height", INF): result = {"point": floor_point, "height": height}
	return result


func road_span_levels(road: Dictionary, lifts: Vector2) -> Vector2:
	var levels := Vector2(crossing_floor(road.points_m[0]).y, crossing_floor(road.points_m[-1]).y) + lifts
	var quay: Dictionary = road.get("road_structure", {}).get("quay_entry", {})
	if not quay.is_empty(): levels[quay.end] = quay.height - 0.0625
	return levels


func road_grade(road: Dictionary) -> Dictionary:
	if not Math.road_corner_error(road).is_empty(): return {}
	var curve := Math.road_curve(road)
	var length := curve.get_baked_length()
	if length < 1.0: return {}
	var lift_profile := Math.road_lift_profile(road, curve)
	if road.get("road_structure", {}).get("span", false):
		var levels := road_span_levels(road, road.get("span_preview_lift", Vector2.ZERO))
		if not levels.is_finite(): return {}
		var slope := absf(levels.y - levels.x) * 100.0 / length
		return {"max_percent": slope, "gaps": false,
			"warnings": PackedVector2Array(), "limit": 25.0, "window": length}
	var plan := Plan.read(map)
	var deck := _road_support_deck(road, Math.road_attachment_profile(road, plan.regions if plan != null else []))
	var window := minf(2.0, length)
	var wet_points := PackedVector2Array()
	var maximum := -1.0
	var gaps := false
	var warnings := PackedVector2Array()
	var limit: float = road.parameters.get("grade_percent", 25.0)
	for i in range(ceili(length - window) + 1):
		var start := minf(float(i), length - window)
		var a := curve.sample_baked(start)
		var mid := curve.sample_baked(start + window * 0.5)
		var b := curve.sample_baked(start + window)
		var first := _road_grade_support(a, deck, wet_points)
		var middle := _road_grade_support(mid, deck, wet_points)
		var last := _road_grade_support(b, deck, wet_points)
		if not first.is_finite() or not middle.is_finite() or not last.is_finite():
			gaps = true
			continue
		var rise := last.y - first.y
		if lift_profile != null:
			rise += lift_profile.sample((start + window) / length) - lift_profile.sample(start / length)
		var grade := absf(rise) * 100.0 / window
		maximum = maxf(maximum, grade)
		if grade > limit: warnings.append_array(PackedVector2Array([a, mid, mid, b]))
	return {"max_percent": maximum, "gaps": gaps, "warnings": warnings, "limit": limit, "window": window, "water": wet_points}


func _road_grade_support(point: Vector2, deck: Dictionary, wet_points: PackedVector2Array) -> Vector3:
	if not deck.is_empty(): return deck_position(point, deck)
	var hit := crossing_sample(point)
	if hit.get("submerged", false) and not wet_points.has(point): wet_points.append(point)
	return hit.position if hit.get("solid", false) and not hit.get("submerged", false) else Vector3.INF


func road_endpoint(regions: Array, point: Vector2) -> Dictionary:
	var best := {}
	var distance := 0.9
	var occupied := {}
	for road: Dictionary in regions:
		if not road.get("enabled", true): continue
		var join: Dictionary = road.get("road_end_join", {})
		if not join.is_empty(): occupied[[join.host, join.end]] = true
		var finish: Dictionary = road.get("road_finish_join", {})
		if finish.get("fraction", -1.0) in [0.0, 1.0]:
			occupied[[finish.host, int(finish.fraction)]] = true
	for road: Dictionary in regions:
		if road.get("kind") != "road" or not road.get("enabled", true) or road.has("support_placement_id") or road.get("closed_loop", false): continue
		var points: PackedVector2Array = road.points_m
		if points.size() < 2: continue
		for end in 2:
			if end == 0 and (road.has("road_join") or road.has("road_end_join")): continue
			var gap := points[0 if end == 0 else -1].distance_to(point)
			if gap >= distance: continue
			distance = gap
			best = {"road": road, "end": end, "occupied": occupied.has([road.id, end]) or (end == 1 and road.has("road_finish_join"))}
	if not best.is_empty():
		var points: PackedVector2Array = best.road.points_m.duplicate()
		if best.end == 0: points.reverse()
		best.points = points
	return best


func road_for_lot(regions: Array, lot: Dictionary) -> Dictionary:
	var road_id: String = lot.get("frontage_road", "")
	if not road_id.is_empty():
		for road: Dictionary in regions:
			if road.id == road_id and road.get("enabled", true): return road
	if lot.get("free_placement", false): return {}
	return closest_road(regions, Math.plot_frame(lot) * Math.plot_rect(lot).get_center())


func bridge_profile(first: Vector2, last: Vector2, width: float) -> Dictionary:
	var length := first.distance_to(last)
	if length < 2.0 or length > BRIDGE_MAX_LENGTH:
		return {"error": "Пролёт %.1f м. Допустимая длина — от 2 до %d м." % [length, int(BRIDGE_MAX_LENGTH)]}
	var a := dry(first)
	var b := dry(last)
	if not a.is_finite() or not b.is_finite():
		return {"error": "Оба въезда должны быть на сухой земле."}
	if absf(a.y - b.y) > length * 0.20:
		return {"error": "Слишком большой перепад между въездами."}
	var axis := first.direction_to(last)
	var across := Vector2(-axis.y, axis.x)
	var span := false
	a.y += 0.08
	b.y += 0.08
	var rows := ceili(length / 0.20)
	for row in range(rows + 1):
		var fraction := float(row) / rows
		var deck := lerpf(a.y, b.y, fraction)
		for side in [-width * 0.5, 0.0, width * 0.5]:
			var hit := sample(first.lerp(last, fraction) + across * side)
			var solid: bool = hit.get("solid", false)
			var wet: bool = hit.get("submerged", false)
			var ground: Vector3 = hit.get("position", Vector3.INF)
			if row in [0, rows] and (not solid or wet or absf(ground.y - deck) > 0.21):
				return {"error": "Для въезда нужна сухая опора по всей ширине."}
			if (solid and ground.y > deck + 0.035) or (wet and deck < float(hit.water_y) + 0.08):
				return {"error": "Настил пересекает землю или воду. Подвиньте въезды."}
			span = span or not solid or wet or deck - ground.y > 0.32
	if not span:
		return {"error": "Между въездами нет перепада или воды."}
	return {"start": a, "end": b}


func connected_bridge_profile(a: Dictionary, b: Dictionary, bend: float, rise := 0.0, pier := false) -> Dictionary:
	var first: Vector2 = a.point
	var last: Vector2 = b.point
	var distance := first.distance_to(last)
	if distance < 2.0 or distance > BRIDGE_MAX_LENGTH:
		return {"error": "Расстояние между въездами должно быть от 2 до %d м." % BRIDGE_MAX_LENGTH}
	var axis := first.direction_to(last)
	var entry: Vector2 = a.direction if a.direction != Vector2.ZERO else axis
	var exit: Vector2 = -b.direction if b.direction != Vector2.ZERO else axis
	var handle := distance * bend
	var curve := Curve2D.new()
	curve.bake_interval = 0.10
	curve.add_point(first, Vector2.ZERO, entry * handle)
	curve.add_point(last, -exit * handle)
	var length := curve.get_baked_length()
	var count := ceili(length / 0.15)
	var spacing := length / count
	var stations: Array[Transform3D] = []
	var low := crossing_floor(first)
	var high := crossing_floor(last)
	var coastal_deck: bool = pier and a.get("coastal_deck", false)
	if pier and ((not coastal_deck and not low.is_finite()) or not crossing_sample(last).get("submerged", false)):
		return {"error": "Начните на сухом берегу и поставьте конец причала в море."}
	if not pier and ((not low.is_finite() and not a.has("deck_y")) or (not high.is_finite() and not b.has("deck_y"))):
		return {"error": "Для каждого въезда выберите дорогу, настил или сухую землю."}
	var y0: float = a.get("deck_y", low.y + (0.08 if a.link.is_empty() else 0.0625))
	var y1: float = y0 if pier else b.get("deck_y", high.y + (0.08 if b.link.is_empty() else 0.0625))
	if pier: rise = 0.0
	var arch_start := 0.0
	var arch_end := 1.0
	if a.get("quay", false) and b.get("quay", false):
		# Keep the approaches level with the promenade and raise the actual span.
		arch_start = minf(0.30, 1.55 / length)
		arch_end = 1.0 - arch_start
	if absf(y0 - y1) > length * 0.20:
		return {"error": "Слишком большой перепад между въездами."}
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var span := false
	var problem := ""
	for index in range(count + 1):
		var t := float(index) / count
		var frame := Math.road_frame(curve, t * length)
		var forward := entry if index == 0 else (exit if index == count else frame.y)
		var across := Vector2(forward.y, -forward.x)
		var half := lerpf(a.width, b.width, smoothstep(0.0, 1.0, t)) * 0.5
		var y := lerpf(y0, y1, t) + Plot._bridge_height(0.0, 0.0, rise, clampf(inverse_lerp(arch_start, arch_end, t), 0.0, 1.0))
		if index == 0: frame.origin = first
		if index == count: frame.origin = last
		var first_edge := frame.origin + across * half
		var second_edge := frame.origin - across * half
		if index > 0 and ((first_edge - left[-1]).dot(forward) <= 0.001 or (second_edge - right[-1]).dot(forward) <= 0.001):
			problem = "Поворот слишком тесный для этой ширины. Измените изгиб или разнесите въезды."
		left.append(first_edge)
		right.append(second_edge)
		var lateral := Vector3(across.x, 0, across.y) * half
		var entry_support := a if index == 0 else (b if index == count and not pier else {})
		var on_deck := entry_support.has("deck_y")
		if not on_deck and not entry_support.is_empty():
			var edge_a := crossing_floor(first_edge)
			var edge_b := crossing_floor(second_edge)
			if edge_a.is_finite() and edge_b.is_finite():
				lateral.y = (edge_a.y - edge_b.y) * 0.5
		var center := Vector3(frame.origin.x + origin.x, 0, frame.origin.y + origin.y)
		center = props.to_local(center)
		center.y = y
		stations.append(Transform3D(Basis(lateral, Vector3.UP, Vector3(forward.x, 0, forward.y)), center))
		for side: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var hit := crossing_sample(frame.origin + across * half * side)
			var solid: bool = hit.get("solid", false)
			var wet: bool = hit.get("submerged", false)
			var ground: Vector3 = hit.get("position", Vector3.INF)
			var deck := y + lateral.y * side
			if not entry_support.is_empty() and not on_deck and (not solid or wet or absf(ground.y - deck) > 0.15):
				problem = "Для въезда с грунта нужна сухая опора по всей ширине."
			elif (solid and ground.y > deck + 0.035) or (wet and deck < float(hit.water_y) + 0.08):
				if problem.is_empty(): problem = "Настил пересекает землю или воду. Измените изгиб или въезды."
			span = span or not solid or wet or deck - ground.y > 0.32
	right.reverse()
	left.append_array(right)
	var bounds := Rect2(left[0], Vector2.ZERO)
	for point in left: bounds = bounds.expand(point)
	var result := {"stations": stations, "spacing": spacing, "outline": left, "bounds": bounds,
		"axes": PackedVector2Array([first, last]), "rise": rise, "pier": pier}
	if not problem.is_empty(): result.error = problem
	elif length > BRIDGE_MAX_LENGTH: result.error = "Изогнутый пролёт длиннее %d м." % BRIDGE_MAX_LENGTH
	elif not span: result.error = "Между въездами нет перепада или воды."
	return result


func bridge_piers(profile: Dictionary, count: int) -> Dictionary:
	var piers: Array[Dictionary] = []
	if count == 0: return {"piers": piers}
	var stations: Array = profile.stations
	if stations.size() < 3: return {"error": "Для опор нужен более длинный мост."}
	var first := -1
	var last := -1
	for i in range(1, stations.size() - 1):
		var at: Vector3 = stations[i].origin
		var bed := _bridge_bed(at)
		if is_finite(bed) and at.y - bed >= 0.55:
			if first == -1: first = i
			last = i
	if first == -1 or (last - first + 2) * float(profile.spacing) / (count + 1) < 0.9:
		return {"error": "Между въездами мало места для такого числа опор."}
	for index in count:
		var row := roundi(lerpf(first - 1, last + 1, float(index + 1) / (count + 1)))
		var frame: Transform3D = stations[row]
		var width := Vector2(frame.basis.x.x, frame.basis.x.z).length() * 1.35
		frame.basis = Basis(Vector3(frame.basis.x.x, 0, frame.basis.x.z).normalized(), Vector3.UP, frame.basis.z)
		var depth := 0.65
		var foot := _bridge_bed(frame.origin)
		var highest := foot
		for corner in [Vector3(-width, 0, -depth), Vector3(width, 0, -depth), Vector3(-width, 0, depth), Vector3(width, 0, depth)]:
			var bed := _bridge_bed(frame * (corner * 0.5))
			if not is_finite(bed): return {"error": "Под опорой нет дна Terrain3D."}
			foot = minf(foot, bed)
			highest = maxf(highest, bed)
		var top := frame.origin.y - 0.12
		if not is_finite(foot) or top - highest < 0.15:
			return {"error": "Опоры попали на склон. Уменьшите их число или измените профиль."}
		piers.append({"frame": frame, "width": width, "depth": depth, "top": top, "foot": foot - 0.12})
	return {"piers": piers}


func _bridge_bed(at: Vector3) -> float:
	var hit := sample(coords(props.to_global(at)))
	return hit.position.y if hit.get("solid", false) else INF


func make_connected_bridge(profile: Dictionary, style: int, bend: float, options := {}) -> StaticBody3D:
	var finish: String = BRIDGE_STYLES[style]
	var appearance := options.duplicate()
	if profile.get("quay", false):
		if finish == "stone":
			appearance.deck = "paving"
			var rim: PackedVector2Array = profile.get("quay_rim", PackedVector2Array())
			if rim.size() >= 3: appearance.quay_arch = _quay_arch(profile.stations, rim)
		appearance.quay = true
		appearance.rail_rows = profile.get("rail_rows", Vector2i(0, profile.stations.size() - 1))
	var bridge := Plot.make_connected_bridge(profile.stations, profile.spacing, finish, appearance)
	bridge.name = "Причал" if profile.get("pier", false) else "Мост"
	bridge.set_meta(Plot.STREET_BRIDGE_META, finish)
	bridge.set_meta(Plot.BRIDGE_AXES_META, profile.axes)
	bridge.set_meta(Plot.BRIDGE_OUTLINE_META, profile.outline)
	bridge.set_meta(Plot.BRIDGE_PROFILE_META, {"bend": bend, "rise": profile.get("rise", 0.0),
		"piers": appearance.get("piers", []).size(), "pier": profile.get("pier", false)})
	return bridge


func _quay_arch(stations: Array, rim: PackedVector2Array) -> Dictionary:
	var first := -1
	var last := -1
	for i in stations.size():
		if not Geometry2D.is_point_in_polygon(coords(props.to_global(stations[i].origin)), rim): continue
		if first < 0: first = i
		last = i
	if first < 0 or last - first < 6: return {}
	var floor := INF
	for index in [first, last]:
		var station: Transform3D = stations[index]
		var point := coords(props.to_global(station.origin))
		var base := sample(point)
		if not base.get("solid", false): return {}
		floor = minf(floor, base.position.y - stations[0].origin.y - 0.06)
	return {"first": first, "last": last, "floor": floor}


func make_bridge(first: Vector2, last: Vector2, style: int, options := {}) -> Dictionary:
	var width: float = options.get("width", BRIDGE_WIDTH)
	var profile := bridge_profile(first, last, width)
	if profile.has("error"): return profile
	var finish: String = BRIDGE_STYLES[style]
	var bridge := Plot.make_street_bridge(profile.start, profile.end, width, 1.0, finish, options)
	bridge.name = "Мост"
	bridge.set_meta(Plot.STREET_BRIDGE_META, finish)
	bridge.set_meta(Plot.BRIDGE_AXES_META, PackedVector2Array([first, last]))
	return {"node": bridge}


func terrace_profile(kind: String, first: Vector2, last: Vector2, variant: int, landing := Vector2.INF,
		exit_length := 0.0) -> Dictionary:
	var width: float = TERRACE_WIDTHS[kind][variant]
	if kind == "stairs" and variant >= 2:
		return _turn_stair_profile(first, landing, last, width)
	var length := first.distance_to(last)
	if length < 1.0 or length > 32.0:
		return {"error": "Между точками нужно от 1 до 32 м."}
	if kind == "stairs":
		return _stair_profile(first, last, length, width, exit_length)
	return _retaining_profile(first, last, length, width)


func _turn_stair_profile(first: Vector2, landing: Vector2, last: Vector2, width: float) -> Dictionary:
	if not landing.is_finite():
		return {"error": "Поставьте точку площадки между двумя маршами."}
	var low := dry(first)
	var center := dry(landing)
	var high := dry(last)
	if not low.is_finite() or not center.is_finite() or not high.is_finite():
		return {"error": "Два марша и площадка должны быть на сухой земле."}
	if low.y > high.y:
		return _turn_stair_profile(last, landing, first, width)
	var incoming := first.direction_to(landing)
	var outgoing := landing.direction_to(last)
	var angle := absf(incoming.angle_to(outgoing))
	if angle > deg_to_rad(135.0) + 0.0001:
		return {"error": "Угол между направлениями маршей должен быть не больше 135°."}
	var half := width * 0.5
	# Both full-width ends of the flights need space on the inside of the turn.
	var setback := half * maxf(1.0, tan(angle * 0.5))
	var lengths := Vector2(first.distance_to(landing), last.distance_to(landing)) - Vector2.ONE * setback
	if minf(lengths.x, lengths.y) < 1.0 or maxf(lengths.x, lengths.y) > 32.0:
		return {"error": "Оставьте от 1 до 32 м на каждый марш за пределами площадки."}
	if center.y <= low.y + 0.10 or center.y >= high.y - 0.10:
		return {"error": "Высота площадки должна быть между нижней и верхней точками."}
	var entry := -incoming * setback
	var exit := outgoing * setback
	var lower := _stair_profile(first, landing + entry, lengths.x, width)
	var upper := _stair_profile(landing + exit, last, lengths.y, width)
	for flight in [lower, upper]:
		if flight.has("error"): return flight
	var height := center.y + 0.04
	if absf(lower.edge[-1].y - height) > 0.025 or absf(upper.edge[0].y - height) > 0.025:
		return {"error": "Концы обоих маршей должны опираться на площадку."}
	var a := Vector2(-incoming.y, incoming.x) * half
	var b := Vector2(-outgoing.y, outgoing.x) * half
	var outer := -(a + b) * (signf(incoming.cross(outgoing)) / (1.0 + incoming.dot(outgoing)))
	var outline := Geometry2D.convex_hull(PackedVector2Array([entry - a, entry + a, exit - b, exit + b, outer]))
	outline.remove_at(outline.size() - 1)
	var bottom := center.y - 0.09
	var spacing := terrain.vertex_spacing * 0.5
	for index in outline.size():
		var start := outline[index]
		var finish := outline[(index + 1) % outline.size()]
		var rows := maxi(1, ceili(start.distance_to(finish) / spacing))
		for row in range(rows + 1):
			var edge := start.lerp(finish, float(row) / rows)
			var samples := maxi(1, ceili(edge.length() / spacing))
			for column in range(1, samples + 1):
				var at := dry(landing + edge * (float(column) / samples))
				if not at.is_finite() or absf(at.y - center.y) > 0.025:
					return {"error": "Выровняйте площадку поворота в Terrain3D."}
				bottom = minf(bottom, at.y - 0.09)
	center.y = height
	var deck := PackedVector3Array()
	for offset in outline: deck.append(center + Vector3(offset.x, 0, offset.y))
	return {"edge": PackedVector3Array([lower.edge[0], center, upper.edge[-1]]),
		"bottoms": PackedFloat32Array([bottom]), "width": width, "flights": [lower, upper],
		"landing": deck, "outline": outline, "angle": rad_to_deg(angle)}


func _stair_profile(first: Vector2, last: Vector2, length: float, width: float, exit_length := 0.0,
		levels := Vector2.INF) -> Dictionary:
	var low := dry(first)
	var high := dry(last)
	if not low.is_finite() or not high.is_finite():
		return {"error": "Оба конца лестницы должны быть на сухих площадках."}
	var authored := levels.is_finite()
	if authored:
		low.y = levels.x
		high.y = levels.y
	if low.y > high.y:
		return _stair_profile(last, first, length, width, exit_length, Vector2(levels.y, levels.x))
	var height := high.y - low.y
	if height < 0.10:
		return {"error": "Между площадками почти нет перепада."}
	var count := ceili(height / STEP_RISE_LIMIT)
	var tread := length / count
	if tread < STEP_TREAD:
		return {"error": "Для такого перепада нужна более длинная лестница."}
	var forward := first.direction_to(last)
	var across := Vector2(forward.y, -forward.x)
	var base := low.y + 0.04
	var rise := height / count
	var bottoms := PackedFloat32Array()
	for index in count:
		var top := base + rise * (index + 1)
		var bottom := INF
		var supported_length := tread + (exit_length if index == count - 1 else 0.0)
		var samples := maxi(2, ceili(supported_length / maxf(0.10, terrain.vertex_spacing * 0.5)))
		for row in range(samples + 1):
			var station := tread * index + supported_length * float(row) / samples
			for cross in [-width * 0.5, -width * 0.25, 0.0, width * 0.25, width * 0.5]:
				var ground := dry(first + forward * station + across * cross)
				if not ground.is_finite() or ground.y >= top - 0.005:
					return {"error": "Ступени упираются в землю или воду. Передвиньте точки или поправьте склон."}
				if not authored and ((index == 0 and row == 0 and absf(ground.y - low.y) > 0.08) \
						or (index == count - 1 and row == samples and absf(ground.y - high.y) > 0.08)):
					return {"error": "На обоих концах нужна ровная опора по всей ширине лестницы."}
				bottom = minf(bottom, ground.y - 0.09)
		bottoms.append(bottom)
	return {"edge": PackedVector3Array([low + Vector3.UP * 0.04, high + Vector3.UP * 0.04]),
		"bottoms": bottoms, "width": width, "forward": forward, "rise": rise, "tread": tread, "exit_length": exit_length}


func stair_route_profile(points: PackedVector2Array, lifts: PackedFloat32Array, variant: int) -> Dictionary:
	var width: float = TERRACE_WIDTHS.stairs[variant]
	if points.size() != lifts.size() or points.size() < 2 or points.size() > 16:
		return {"error": "Поставьте от двух до шестнадцати точек лестницы."}
	var edge := PackedVector3Array()
	var spans := PackedFloat32Array()
	var flights: Array[Dictionary] = []
	var decks: Array[Dictionary] = []
	for index in points.size():
		if index > 0 and points[index].distance_to(points[index - 1]) < 1.0:
			return {"error": "Разнесите соседние точки лестницы хотя бы на 1 м.", "point": points[index]}
		var point := dry(points[index])
		if not point.is_finite() or not is_finite(lifts[index]) or lifts[index] < 0.0 or lifts[index] > 12.0:
			return {"error": "Точкам лестницы нужна сухая опора и подъём от 0 до 12 м.", "point": points[index]}
		edge.append(point + Vector3.UP * (lifts[index] + 0.04))
		var setback := 0.0
		if index > 0 and index < points.size() - 1:
			var incoming := points[index - 1].direction_to(points[index])
			var outgoing := points[index].direction_to(points[index + 1])
			var angle := absf(incoming.angle_to(outgoing))
			if angle > deg_to_rad(135.0):
				return {"error": "У поворота лестницы нужен угол не больше 135°.", "point": points[index]}
			setback = width * 0.5 * maxf(1.0, tan(angle * 0.5))
			var landing := _stair_route_deck(_stair_deck_outline(points[index], incoming, outgoing, width, setback), edge[index].y)
			if landing.has("error"): return landing
			decks.append(landing)
		spans.append(setback)
	for index in range(1, points.size()):
		var direction := points[index - 1].direction_to(points[index])
		var start := points[index - 1] + direction * spans[index - 1]
		var end := points[index] - direction * spans[index]
		var length := points[index - 1].distance_to(points[index]) - spans[index - 1] - spans[index]
		if length < 1.0 or length > 32.0:
			return {"error": "Оставьте от 1 до 32 м между площадками лестницы.", "point": points[index]}
		if absf(edge[index].y - edge[index - 1].y) < 0.005:
			var across := direction.orthogonal() * width * 0.5
			var deck := _stair_route_deck(PackedVector2Array([start + across, start - across, end - across, end + across]), edge[index].y)
			if deck.has("error"): return deck
			decks.append(deck)
		else:
			var flight := _stair_profile(start, end, length, width, 0.0, Vector2(edge[index - 1].y, edge[index].y) - Vector2.ONE * 0.04)
			if flight.has("error"): return flight.merged({"point": points[index]})
			flights.append(flight)
	if flights.is_empty(): return {"error": "Поднимите одну или несколько точек, чтобы появились ступени."}
	return {"kind": "stairs", "points": points.duplicate(), "point_lifts": lifts.duplicate(),
		"edge": edge, "width": width, "variant": variant, "flights": flights, "platforms": decks}


func _stair_deck_outline(point: Vector2, incoming: Vector2, outgoing: Vector2, width: float, setback: float) -> PackedVector2Array:
	var a := incoming.orthogonal() * width * 0.5
	var b := outgoing.orthogonal() * width * 0.5
	var start := point - incoming * setback
	var end := point + outgoing * setback
	var outline := Geometry2D.convex_hull(PackedVector2Array([start - a, start + a, end - b, end + b]))
	outline.resize(outline.size() - 1)
	return outline


func _stair_route_deck(outline: PackedVector2Array, top: float) -> Dictionary:
	var rect := Math.outline_rect(outline)
	var bottom := top - 0.1
	var spacing := minf(0.5, terrain.vertex_spacing * 0.5)
	var probes := outline.duplicate()
	for x in range(ceili(rect.size.x / spacing) + 1):
		for z in range(ceili(rect.size.y / spacing) + 1):
			var point := rect.position + Vector2(x, z) * spacing
			if Geometry2D.is_point_in_polygon(point, outline): probes.append(point)
	for point in probes:
		var ground := dry(point)
		if not ground.is_finite() or ground.y >= top - 0.005:
			return {"error": "Площадка лестницы упирается в землю или воду.", "point": point}
		bottom = minf(bottom, ground.y - 0.08)
	return {"outline": outline, "top": top, "bottom": bottom}


func make_stair_route(profile: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "ЛестницаМеждуУровнями"
	var count := 0
	for flight: Dictionary in profile.flights:
		_append_steps(root, flight.edge[0], flight.forward, flight.rise, flight.tread,
			flight.tread, flight.width, flight.bottoms)
		count += flight.bottoms.size()
	for platform: Dictionary in profile.platforms:
		var body := StaticBody3D.new()
		body.position.y = platform.top
		root.add_child(body)
		var outline: PackedVector2Array = platform.outline
		for index in outline.size(): outline[index] += origin - Vector2(props.global_position.x, props.global_position.z)
		var thickness: float = platform.top - platform.bottom
		Plot.add_convex_prism(body, outline, Vector3.DOWN * thickness, thickness,
			Plot.wall_finish(Color("b6a68f"), 0, 1.0), "Площадка")
	root.set_meta("step_count", count)
	root.set_meta(TERRACE, profile.duplicate(true))
	return root


func _retaining_profile(first: Vector2, last: Vector2, length: float, width: float) -> Dictionary:
	var axis := first.direction_to(last)
	var across := Vector2(-axis.y, axis.x)
	var probe := width * 0.5 + terrain.vertex_spacing * 0.5
	var count := ceili(length / minf(0.5, terrain.vertex_spacing))
	var tops := PackedVector3Array()
	var bottoms := PackedFloat32Array()
	var higher_side := 0.0
	for index in range(count + 1):
		var center := first.lerp(last, float(index) / count)
		var left := sample(center - across * probe)
		var right := sample(center + across * probe)
		if not left.get("solid", false) or not right.get("solid", false):
			return {"error": "Вдоль обеих сторон стены нужна земля Terrain3D."}
		var a: Vector3 = left.position
		var b: Vector3 = right.position
		var diff := b.y - a.y
		if absf(diff) < 0.14 or (higher_side != 0.0 and signf(diff) != higher_side):
			return {"error": "Проведите стену вдоль уступа: высокая сторона должна быть одной и той же."}
		higher_side = signf(diff)
		if (right if diff > 0.0 else left).submerged:
			return {"error": "Верхняя сторона стены должна быть выше воды."}
		var point := center + origin
		var local := props.to_local(Vector3(point.x, props.global_position.y, point.y))
		tops.append(Vector3(local.x, maxf(a.y, b.y) + 0.045, local.z))
		bottoms.append(minf(a.y, b.y) - 0.10)
	return {"edge": tops, "bottoms": bottoms, "width": width, "high_side": higher_side}


func make_terrace_piece(kind: String, first: Vector2, last: Vector2, variant: int, landing := Vector2.INF,
		exit_length := 0.0) -> Dictionary:
	var profile := terrace_profile(kind, first, last, variant, landing, exit_length)
	if profile.has("error"): return profile
	var root := Node3D.new()
	root.name = "ЛестницаМеждуУровнями" if kind == "stairs" else "ПодпорнаяСтена"
	if profile.has("flights"):
		var count := 0
		for flight in profile.flights:
			_append_steps(root, flight.edge[0], flight.forward, flight.rise, flight.tread,
				flight.tread, flight.width, flight.bottoms)
			count += flight.bottoms.size()
		root.set_meta("step_count", count)
		var deck := StaticBody3D.new()
		deck.name = "ПлощадкаПоворота"
		var center: Vector3 = profile.edge[1]
		deck.position = center
		root.add_child(deck)
		var thickness: float = center.y - profile.bottoms[0]
		Plot.add_convex_prism(deck, profile.outline, Vector3.DOWN * thickness, thickness,
			Plot.wall_finish(Color("b6a68f"), 0, 1.0), "Площадка")
	elif kind == "stairs":
		_append_steps(root, profile.edge[0], profile.forward, profile.rise, profile.tread,
			profile.tread + profile.exit_length, profile.width, profile.bottoms)
	else:
		_append_retaining_wall(root, profile)
	var points := PackedVector2Array([first, landing, last]) if profile.has("flights") else PackedVector2Array([first, last])
	var record := {"kind": kind, "points": points, "variant": variant, "edge": profile.edge, "bottoms": profile.bottoms}
	if exit_length > 0.0: record.exit_length = exit_length
	if profile.has("high_side"): record.high_side = profile.high_side
	if profile.has("flights"):
		record.flights = profile.flights
		record.landing = profile.landing
		record.angle = profile.angle
	root.set_meta(TERRACE, record)
	return {"node": root}


func retaining_path(points: PackedVector2Array, variant: int, height: float, closed := false) -> Dictionary:
	var error := Math.path_error(points, extent, closed)
	if not error.is_empty(): return {"error": error}
	if not is_finite(height) or height < 0.35 or height > 5.0:
		return {"error": "Задайте высоту стены от 0,35 до 5 м."}
	var axis := Math.path_curve(points, closed)
	var length := axis.get_baked_length()
	var count := maxi(2, ceili(length / minf(0.4, terrain.vertex_spacing)))
	var width: float = TERRACE_WIDTHS.retaining_wall[variant]
	var tops := PackedVector3Array()
	var bottoms := PackedFloat32Array()
	var sides := PackedVector3Array()
	for index in range(count + 1):
		var frame := Math.road_frame(axis, length * float(index) / count)
		var across := frame.x * width * 0.5
		var left := dry(frame.origin - across)
		var right := dry(frame.origin + across)
		if not left.is_finite() or not right.is_finite():
			return {"error": "Под обеими сторонами кладки нужна сухая земля.", "point": frame.origin}
		var world := frame.origin + origin
		var top := maxf(left.y, right.y) + height
		tops.append(props.to_local(Vector3(world.x, props.global_position.y, world.y)) + Vector3.UP * top)
		bottoms.append(minf(left.y, right.y) - 0.12)
		sides.append(Vector3(-across.x, 0.0, -across.y))
	return {"kind": "retaining_wall", "points": points.duplicate(), "edge": tops, "bottoms": bottoms,
		"width": width, "variant": variant, "wall_height_m": height, "closed": closed, "sides": sides}


func make_retaining_path(profile: Dictionary) -> Node3D:
	var wall := Node3D.new()
	wall.name = "ПодпорнаяСтена"
	_append_retaining_wall(wall, profile)
	wall.set_meta(TERRACE, profile)
	return wall


func _append_retaining_wall(root: Node3D, profile: Dictionary) -> void:
	var edge: PackedVector3Array = profile.edge
	var bottoms: PackedFloat32Array = profile.bottoms
	var axis := edge[-1] - edge[0]
	axis.y = 0.0
	var side := axis.normalized().cross(Vector3.UP) * float(profile.width) * 0.5
	var sides: PackedVector3Array = profile.get("sides", PackedVector3Array())
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(Plot.wall_finish(Color("a39a83"), profile.get("finish", 2), 1.0))
	for index in range(edge.size() - 1):
		var a := edge[index]
		var b := edge[index + 1]
		var bottom_a := Vector3(a.x, bottoms[index], a.z)
		var bottom_b := Vector3(b.x, bottoms[index + 1], b.z)
		var start := sides[index] if not sides.is_empty() else side
		var finish := sides[index + 1] if not sides.is_empty() else side
		_wall_face(mesh, a + start, b + finish, bottom_b + finish, bottom_a + start)
		_wall_face(mesh, b - finish, a - start, bottom_a - start, bottom_b - finish)
		_wall_face(mesh, a - start, b - finish, b + finish, a + start)
		_wall_face(mesh, bottom_a + start, bottom_b + finish, bottom_b - finish, bottom_a - start)
		if index == 0 and not profile.get("closed", false):
			_wall_face(mesh, a + start, bottom_a + start, bottom_a - start, a - start)
		if index == edge.size() - 2 and not profile.get("closed", false):
			_wall_face(mesh, b - finish, bottom_b - finish, bottom_b + finish, b + finish)
	mesh.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = "Кладка"
	visual.mesh = mesh.commit()
	root.add_child(visual)
	visual.create_trimesh_collision()


func _wall_face(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]:
		mesh.set_smooth_group(-1)
		mesh.add_vertex(point)


func closest_road(regions: Array, point: Vector2) -> Dictionary:
	var best := {}
	var distance := 12.0
	for region: Dictionary in regions:
		if region.get("kind") != "road" or not region.get("enabled", true): continue
		var curve := Math.road_curve(region)
		var candidate := curve.get_closest_point(point).distance_to(point)
		if candidate >= distance: continue
		best = region
		distance = candidate
	return best


func lot_at(regions: Array, point: Vector2) -> Dictionary:
	for region: Dictionary in regions:
		if region.get("kind") == "construction" and Math.plot_has_point(region, point): return region
	return {}


func make_lot(id: String, regions: Array, point: Vector2, style: int, custom := Vector2i.ZERO,
		free := false, turn := 0) -> Dictionary:
	var size := _lot_size(style, custom)
	if free: return _make_free_lot(id, regions, point, style, size, turn)
	var road := closest_road(regions, point)
	if road.is_empty(): return {"error": "Выберите место рядом с улицей."}
	var options := Math.street_plot_candidates(road, regions, extent, size, 1, 1, 0, 1, _dry_lot, point)
	if options.is_empty():
		return {"error": "Здесь участок не помещается. Проверьте берег, расстояние до концов улицы и соседей."}
	var lot: Dictionary = options[0]
	_name_lot(lot, id, road.id, style)
	return {"region": lot}


func make_lot_from_corners(id: String, regions: Array, first: Vector2, last: Vector2, turn: int) -> Dictionary:
	var span := (last - first).abs().round()
	var size := Vector2i(span if posmod(turn, 2) == 0 else Vector2(span.y, span.x))
	if mini(size.x, size.y) < LOT_MIN_SIZE or maxi(size.x, size.y) > LOT_MAX_SIZE:
		return {"error": "Ширина и глубина участка должны быть от %d до %d м." % [LOT_MIN_SIZE, LOT_MAX_SIZE]}
	return _make_free_lot(id, regions, (first + last) * 0.5, GRIDS.size(), size, turn)


func make_lot_from_outline(id: String, regions: Array, outline: PackedVector2Array) -> Dictionary:
	if Geometry2D.is_polygon_clockwise(outline):
		outline = outline.duplicate()
		outline.reverse()
	var error := Math.plot_outline_error(outline)
	if not error.is_empty(): return {"error": error}
	var direction := outline[0].direction_to(outline[1])
	var frame := Transform2D(direction, -direction.orthogonal(), outline[0])
	var local := frame.affine_inverse() * outline
	var rect := Math.outline_rect(local)
	var size := Vector2i(rect.size.ceil())
	if mini(size.x, size.y) < LOT_MIN_SIZE or maxi(size.x, size.y) > LOT_MAX_SIZE:
		return {"error": "Контур участка должен занимать от %d до %d м по каждой оси." % [LOT_MIN_SIZE, LOT_MAX_SIZE]}
	frame.origin = frame * rect.position
	for index in local.size(): local[index] -= rect.position
	var lot := {"plot_frame": frame, "plot_size_m": size, "free_placement": true}
	Math.set_plot_outline(lot, local)
	return _finish_free_lot(id, regions, lot, GRIDS.size())


func _make_free_lot(id: String, regions: Array, center: Vector2, style: int, size: Vector2i, turn: int) -> Dictionary:
	var width_axis: Vector2 = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][posmod(turn, 4)]
	var frame := Transform2D(width_axis, Vector2(-width_axis.y, width_axis.x), center)
	frame.origin = (frame * (-Vector2(size) * 0.5)).snapped(Vector2.ONE * 0.5)
	var bounds := Math.plot_bounds(frame, size)
	var lot := {"bounds": bounds, "plot_frame": frame, "plot_size_m": size, "free_placement": true}
	return _finish_free_lot(id, regions, lot, style)


func _finish_free_lot(id: String, regions: Array, lot: Dictionary, style: int) -> Dictionary:
	var bounds: Rect2i = lot.bounds
	if not Rect2i(Vector2i.ZERO, extent).encloses(bounds) or not _quarter_lot_available(lot, _quarter_obstacles()):
		return {"error": "Поставьте участок на свободную сухую поверхность целиком."}
	var footprint := Math.plan_controls(lot)
	for region: Dictionary in regions:
		if not region.get("enabled", true) or not bounds.intersects(region.bounds): continue
		var outline := Math.plan_controls(region)
		if region.kind in ["road", "river"]:
			var axis := Math.road_curve(region)
			var half := float(region.parameters.width_m) * 0.5
			if region.get("closed_loop", false):
				var line := axis.get_baked_points().slice(0, -1)
				var outer := Geometry2D.offset_polygon(line, half)
				var inner := Geometry2D.offset_polygon(line, -half)
				if not outer.is_empty() and not Geometry2D.intersect_polygons(footprint, outer[0]).is_empty() \
						and (inner.is_empty() or not Geometry2D.clip_polygons(footprint, inner[0]).is_empty()):
					return {"error": "Участок пересекает «%s»." % region.name}
				continue
			outline = Math.road_end_outline(region, axis, Math.road_attachment_profile(region, regions))
		if not Geometry2D.intersect_polygons(footprint, outline).is_empty():
			return {"error": "Участок пересекает «%s»." % region.name}
	_name_lot(lot, id, "", style)
	var center := Math.plot_frame(lot) * Math.plot_rect(lot).get_center()
	var road := closest_road(regions, center)
	if not road.is_empty():
		var line := Math.road_curve(road)
		var entry := Math.free_entrance_at(lot, line.get_closest_point(center))
		var candidate := lot.merged(entry, true)
		var frontage := Math.street_frontage(road, candidate)
		if not entry.is_empty() and not frontage.is_empty():
			var gate: Vector2 = frontage.approach[0]
			var to_street := line.get_closest_point(gate) - gate
			if to_street.length() <= float(road.parameters.width_m) * 0.5 + 2.0 \
					and to_street.normalized().dot(frontage.gate_axis) > 0.45:
				lot.merge(entry, true)
				lot.frontage_road = road.id
	return {"region": lot}


func propose_quarter(selected_id: String, plan: Resource, style: int, network: bool, custom := Vector2i.ZERO, street_side := 0) -> Array[Dictionary]:
	var roads: Array[Dictionary] = Math.connected_streets(selected_id, plan.regions)
	var lots: Array[Dictionary] = []
	if roads.is_empty(): return lots
	if not network: roads.resize(1)
	var capacity := mini(40, Plan.MAX_REGIONS - plan.regions.size())
	var size := _lot_size(style, custom)
	var taken: Array = plan.regions.duplicate()
	var obstacles := _quarter_obstacles()
	var sides := [-1, 1] if street_side == 0 else [street_side]
	for road in roads:
		for side in sides:
			var limit := mini(20, capacity - lots.size())
			if sides.size() == 2 and side == -1: limit = mini(limit, ceili((capacity - lots.size()) * 0.5))
			if limit <= 0: return lots
			for lot in Math.street_plot_candidates(road, taken, extent, size, side, 1, 0, limit,
					_quarter_lot_available.bind(obstacles)):
				_name_lot(lot, "", road.id, style)
				lots.append(lot)
				taken.append(lot)
	return lots


func _lot_size(style: int, custom: Vector2i) -> Vector2i:
	if style >= 0 and style < GRIDS.size(): return GRIDS[style]
	return custom.clamp(Vector2i.ONE * LOT_MIN_SIZE, Vector2i.ONE * LOT_MAX_SIZE)


func _quarter_lot_available(lot: Dictionary, obstacles: Array[Rect2]) -> bool:
	var bounds := Rect2(lot.bounds)
	var shape := Math.plan_controls(lot)
	for occupied in obstacles:
		if bounds.intersects(occupied) and not Geometry2D.intersect_polygons(shape, Math.rectangle_points(occupied)).is_empty():
			return false
	var frame := Math.plot_frame(lot)
	var local := Math.plot_outline(lot)
	var rectangle := Math.outline_rect(local)
	if not _dry_lot(lot): return false
	for x in range(floori(rectangle.position.x), ceili(rectangle.end.x) + 1):
		for z in range(floori(rectangle.position.y), ceili(rectangle.end.y) + 1):
			var point := Vector2(x, z)
			if lot.has("plot_outline_m") and not Geometry2D.is_point_in_polygon(point, local): continue
			if not construction_floor(frame * point).is_finite(): return false
	return true


func _quarter_obstacles(except_lot := "", moving := false) -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for node in props.get_children():
		var root := node as Node3D
		if root == null or not root.is_visible_in_tree() or root.has_meta(ROAD) or root.has_meta(HOUSE):
			continue
		var level: Variant = root.get_meta(Plan.LEVEL_META, {})
		if level is Dictionary and level.has("quay"): continue
		if not except_lot.is_empty() and root.get_meta(LOT_FENCE, "") == except_lot: continue
		if moving and root.get_meta(OPEN_CONTOUR, {}).get("lot_id", "") == except_lot: continue
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D: meshes.append(root)
		for mesh: MeshInstance3D in meshes:
			if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
			var box := mesh.global_transform * mesh.get_aabb()
			var footprint := Rect2(coords(box.position), Vector2(box.size.x, box.size.z))
			if footprint.has_area(): obstacles.append(footprint)
	return obstacles


func _name_lot(lot: Dictionary, id: String, road_id: String, style: int) -> void:
	var size: Vector2i = lot.plot_size_m
	var title := "Участок %d × %d м" % [size.x, size.y]
	if style == 0: title = "Узкий участок"
	if style == 1: title = "Широкий участок"
	lot.merge({"id": id, "name": title,
		"kind": "construction", "enabled": true, "parameters": {}, "frontage_road": road_id})


func _dry_lot(lot: Dictionary) -> bool:
	var shape := Math.plan_controls(lot)
	for deck in _decks:
		if not Rect2(deck.rect).intersects(Rect2(lot.bounds)): continue
		if Geometry2D.intersect_polygons(shape, deck.points).is_empty(): continue
		if not Geometry2D.clip_polygons(shape, deck.points).is_empty(): return false
	for corner in shape:
		if not construction_floor(corner).is_finite(): return false
	if lot.has("plot_outline_m"):
		for i in shape.size():
			var a := shape[i]
			var b := shape[(i + 1) % shape.size()]
			var steps := ceili(a.distance_to(b))
			for step in range(1, steps):
				if not construction_floor(a.lerp(b, float(step) / steps)).is_finite(): return false
		return true
	return construction_floor(Math.plot_frame(lot) * Math.plot_rect(lot).get_center()).is_finite()


func find_piece(key: StringName, id: String) -> Node3D:
	for child in props.get_children():
		if child.get_meta(key, "") == id: return child as Node3D
	return null


static func authored_fence(path: String) -> Dictionary:
	if not path.begins_with(SceneAssets.DIRECTORY + "/"): return {}
	var entry := SceneAssets.metadata(path)
	var profile: Dictionary = entry.get("authoring", {})
	if entry.get("facade_slot") != "lot_fence" or not profile.has("start"): return {}
	var scene := ResourceLoader.load(path) as PackedScene
	return {"scene": scene, "profile": profile} if scene != null else {}


func make_lot_fence(lot: Dictionary, road: Dictionary, style := 0, gate := 0, asset := "") -> Dictionary:
	var section := authored_fence(asset)
	if not asset.is_empty() and section.is_empty(): return {"error": "Секция ограды не найдена в библиотеке."}
	var fence: Node3D
	if lot.get("free_placement", false) and lot.has("free_gates"):
		var perimeter := Math.free_fence_layout(lot, Math.STREET_GATE_WIDTH_M * 0.5 + (0.25 if gate == 2 else 0.16))
		if perimeter.has("error"): return perimeter
		fence = Plot.make_plot_fence(perimeter, construction_floor, 1.0, style, gate, section)
	else:
		var layout := _lot_fence_layout(lot, road)
		if layout.is_empty(): return {"error": "Ограда с проходом не помещается у выбранного входа."}
		fence = Plot.make_street_front(layout, construction_floor, 1.0, style, gate, lot.get("free_placement", false), section)
	if fence == null:
		return {"error": "Для ограды и прохода нужна сухая опора." if section.is_empty()
			else "Секция не помещается на коротком пролёте, крутом склоне или неровной поверхности."}
	fence.name = "ОградаУчастка"
	fence.set_meta(LOT_FENCE, lot.id)
	fence.set_meta(LOT_FENCE_STYLE, style)
	fence.set_meta(LOT_GATE_STYLE, gate)
	if not asset.is_empty(): fence.set_meta(LOT_FENCE_ASSET, asset)
	var approach := fence.get_node_or_null("Approach") as MeshInstance3D
	if approach != null: approach.create_trimesh_collision()
	return {"node": fence}


func _lot_fence_layout(lot: Dictionary, road: Dictionary) -> Dictionary:
	var layout := Math.street_frontage(road, lot)
	if layout.is_empty(): return {}
	var corners := Math.plan_controls(lot)
	var first: Vector2 = layout.runs[0][0]
	var last: Vector2 = layout.runs[1][-1]
	var corner_index := -1
	var distance := INF
	for index in corners.size():
		var d := corners[index].distance_to(last)
		if d < distance:
			corner_index = index
			distance = d
	var direction := 1
	if corners[(corner_index + 1) % corners.size()].distance_to(first) < 0.1:
		direction = -1
	var perimeter := PackedVector2Array([last])
	for offset in range(1, corners.size() - 1):
		perimeter.append(corners[posmod(corner_index + direction * offset, corners.size())])
	perimeter.append(first)
	layout.runs.append(perimeter)
	return layout


func lot_house_outline(lot: Dictionary, house: Node3D) -> PackedVector2Array:
	var styles: Dictionary = house.get_meta(STYLES)
	if styles.has(CONTOUR):
		var contour: Dictionary = styles[CONTOUR]
		var frame: Transform2D = contour.frame
		return frame * contour_geometry(contour).get("outline", contour.points)
	if house.has_meta(Rooms.SHELL_META):
		var outline := PackedVector2Array()
		for point: Vector2 in house.get_meta(Rooms.SHELL_META):
			outline.append(coords(house.to_global(Vector3(point.x, 0.0, point.y))))
		return outline
	var settings := house_settings(styles)
	var placement := house_placement(lot, settings, styles.get("rotation_deg", 0.0), styles.get("offset_m", Vector2.ZERO))
	var pose: Transform2D = placement.pose
	if Layout.has_wing(settings): return pose * Layout.outline(settings)
	var size := Vector2(settings.width_m, settings.depth_m)
	var corners := house_corners(size, settings.corner_offsets_m)
	return pose * (Transform2D(0.0, -size * 0.5) * corners)


func _lot_pose_in_props(motion: Transform2D) -> Transform3D:
	var offset := origin + motion * (-origin)
	var axes := Basis(Vector3(motion.x.x, 0.0, motion.x.y), Vector3.UP, Vector3(motion.y.x, 0.0, motion.y.y))
	var world := Transform3D(axes, Vector3(offset.x, 0.0, offset.y))
	return props.global_transform.affine_inverse() * world * props.global_transform


func lot_motion_support(saved: Dictionary, draft: Dictionary, motion: Transform2D) -> Dictionary:
	var pose := _lot_pose_in_props(motion)
	var house := find_piece(HOUSE, saved.id)
	var patch := {}
	if house != null and house_has_basement(house):
		var shapes: Array[PackedVector2Array] = []
		for room: Dictionary in Rooms.read(house):
			if int(room.get("level", 0)) < 0: shapes.append(Rooms.outline(room))
		var target_frame := props.global_transform * pose * house.transform
		patch = BasementGround.relocate(terrain, house.global_transform, target_frame, shapes,
			house.get_meta(BasementGround.CELLS_META, PackedVector2Array()))
		if patch.has("error"): return patch
		for cell: Vector2 in patch.next:
			if not Math.plot_has_point(draft, cell * terrain.vertex_spacing - origin, 0.001):
				return {"error": "Выемка подвала выходит за границу участка."}
	var walls := open_contour_outlines(saved.id)
	if house == null and walls.is_empty(): return {"pose": pose, "patch": patch, "lift": 0.0}
	var base := lot_house_outline(saved, house) if house != null else walls[0]
	if base.size() < 3: return {"error": "У перенесённых построек не найден контур опоры."}
	restored_basement_ground = patch.get("before", {})
	var source := _contour_foundation(base)
	var target := _contour_foundation(motion * base)
	restored_basement_ground = {}
	if source.is_empty() or target.is_empty():
		return {"error": "Для переноса нужна сухая площадка с перепадом до 1 м под домом и стенами."}
	var lift := float(target.high - source.high)
	if float(source.low) + lift - float(target.low) > 0.1:
		return {"error": "На новом склоне часть цоколя останется без опоры."}
	pose.origin.y += lift
	return {"pose": pose, "patch": patch, "lift": lift}


func lot_route_supported(points: PackedVector2Array, motion: Transform2D, lift: float) -> bool:
	for i in range(1, points.size()):
		var steps := maxi(1, ceili(points[i - 1].distance_to(points[i]) * 2.0))
		for j in steps + 1:
			var at := points[i - 1].lerp(points[i], float(j) / steps)
			var before := construction_floor(at)
			var after := construction_floor(motion * at)
			if not before.is_finite() or not after.is_finite() or absf(after.y - before.y - lift) > 0.12:
				return false
	return true


func lot_motion_ground_error(lot_id: String, motion: Transform2D, lift: float) -> String:
	for outline in open_contour_outlines(lot_id):
		if not lot_route_supported(outline + PackedVector2Array([outline[0]]), motion, lift):
			return "На новом рельефе отдельно стоящая стена потеряет опору."
	var house := find_piece(HOUSE, lot_id)
	if house != null:
		for wall: Node3D in house.get_children().filter(func(node: Node): return node.has_meta(YARD_WALL)):
			var line := PackedVector2Array([coords(wall.global_position),
				coords(wall.to_global(Vector3(Plot.wall_end(wall), 0.0, 0.0)))])
			if not lot_route_supported(line, motion, lift): return "На новом рельефе дворовая стена потеряет опору."
	return ""


func stage_lot_approach(house: Node3D, lot: Dictionary, road: Dictionary, motion: Transform2D,
		support: Dictionary, changes: Array[Dictionary]) -> String:
	var pose: Transform3D = support.pose
	var preview := house.duplicate() as Node3D
	preview.transform = pose * house.transform
	var walls: Array[PackedVector2Array] = []
	for outline in open_contour_outlines(lot.id): walls.append(motion * outline)
	var approach := build_approach(preview, road, lot, Transform3D.IDENTITY, {}, false, walls)
	if approach == null:
		preview.free()
		return "От нового входа не получается провести сухой подход к двери."
	var old := house.get_node_or_null(NodePath(Apron.NAME))
	if old != null and old.has_meta(Apron.PROFILE):
		var profile: Dictionary = _moved_apron_profile(old, pose, support.lift)
		var apron := make_house_apron(preview, lot, profile.points, profile.floor_y, Transform3D.IDENTITY, approach)
		if apron == null:
			approach.free()
			preview.free()
			return "В новом месте не хватает сухой земли под каменную отмостку."
		changes.append({"parent": house, "added": apron, "removed": old})
	changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
	preview.free()
	support.approach_replaced = true
	return ""


func _moved_apron_profile(apron: Node, pose: Transform3D, lift: float) -> Dictionary:
	var profile: Dictionary = apron.get_meta(Apron.PROFILE).duplicate(true)
	var corners := PackedVector2Array()
	for point: Vector2 in profile.points:
		var at := pose * Vector3(point.x, 0.0, point.y)
		corners.append(Vector2(at.x, at.z))
	profile.points = corners
	profile.floor_y += lift
	return profile


func lot_motion_records(lot_id: String, motion: Transform2D, support: Dictionary) -> Dictionary:
	var pose: Transform3D = support.pose
	var properties: Array = []
	var metadata: Array[Dictionary] = []
	var house := find_piece(HOUSE, lot_id)
	if house != null:
		properties.append({"node": house, "property": &"transform", "value": pose * house.transform})
		var styles: Dictionary = house.get_meta(STYLES).duplicate(true)
		if styles.has(CONTOUR):
			var contour: Dictionary = styles[CONTOUR]
			contour.frame = motion * contour.frame
			metadata.append({"node": house, "key": STYLES, "value": styles})
		if not support.patch.is_empty():
			metadata.append({"node": house, "key": BasementGround.CELLS_META, "value": support.patch.next})
		if not support.get("approach_replaced", false):
			var approach := house.get_node_or_null("Подход")
			if approach != null and approach.has_meta("walk_points_m"):
				metadata.append({"node": approach, "key": &"walk_points_m", "value": motion * approach.get_meta("walk_points_m")})
			var apron := house.get_node_or_null(NodePath(Apron.NAME))
			if apron != null and apron.has_meta(Apron.PROFILE):
				metadata.append({"node": apron, "key": Apron.PROFILE, "value": _moved_apron_profile(apron, pose, support.lift)})
	for wall: Node3D in props.get_children().filter(func(node: Node): return node.get_meta(OPEN_CONTOUR, {}).get("lot_id", "") == lot_id):
		var data: Dictionary = wall.get_meta(OPEN_CONTOUR).duplicate(true)
		data.frame = motion * data.frame
		if data.has("level"): data.level += (props.global_basis * Vector3.UP * float(support.lift)).y
		properties.append({"node": wall, "property": &"transform", "value": pose * wall.transform})
		metadata.append({"node": wall, "key": OPEN_CONTOUR, "value": data})
	return {"properties": properties, "metadata": metadata}


func house_placement(lot: Dictionary, settings: Dictionary, angle: float, offset := Vector2.ZERO) -> Dictionary:
	var frame := Math.plot_frame(lot)
	var rect := Math.plot_rect(lot)
	var turn := Transform2D(deg_to_rad(angle), rect.get_center() + offset)
	var envelope := Plot.editable_house_envelope(settings)
	var bounds := Rect2(Vector2(envelope.position.x, envelope.position.z), Vector2(envelope.size.x, envelope.size.z))
	var size := Vector2(settings.width_m, settings.depth_m)
	var corners := house_corners(size, settings.get("corner_offsets_m", PackedVector2Array()))
	var outline := Math.rectangle_points(bounds)
	if not settings.get("corner_offsets_m", PackedVector2Array()).is_empty():
		for i in outline.size():
			outline[i] = _contour_point(outline[i] + size * 0.5, size, corners) - size * 0.5
	var fits := _convex_house_corners(corners) and Math.plot_encloses(lot, (frame * turn) * outline)
	if Layout.has_wing(settings):
		var wing_frame := Transform2D(-Layout.wing_turn(settings) * PI * 0.5, Vector2.ZERO)
		var wing := Layout.wing_plan(settings)
		var cover := _wing_cover(Layout.wing_rect(wing), int(wing.wing_side) == 1)
		var wing_outline := Math.rectangle_points(cover, wing_frame)
		fits = fits and settings.corner_offsets_m.is_empty() and Math.plot_encloses(lot, (frame * turn) * wing_outline)
		var union := Geometry2D.merge_polygons(outline, wing_outline)
		outline = union[0] if union.size() == 1 else Layout.outline(settings)
	return {"pose": frame * turn, "outline": (frame * turn) * outline, "fits": fits}


func house_move_preview(lot: Dictionary, house: Node3D, pointer: Vector2) -> Dictionary:
	var styles: Dictionary = house.get_meta(STYLES)
	var plot_frame := Math.plot_frame(lot)
	if house_has_basement(house) and not house.has_node("PlotFloor"):
		var shell: PackedVector2Array = house.get_meta(Rooms.SHELL_META)
		var center := _house_footprint(house.transform, shell).get_center()
		var delta := _house_move_delta(lot, house, pointer - center)
		var roof := house.get_node_or_null("Крыша") as Node3D
		var roof_outline := shell
		if roof != null:
			var box := roof.transform * SceneAssets.mesh_bounds(roof)
			roof_outline = Math.rectangle_points(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)))
		var outline := PackedVector2Array()
		for vertex in roof_outline: outline.append(coords(props.to_global(house.transform * Vector3(vertex.x, 0, vertex.y))) + delta)
		var fits := outline.size() >= 3 and Math.plot_encloses(lot, outline)
		var preview := {"outline": outline, "fits": fits, "changed": not delta.is_zero_approx(), "draft": {}}
		return _shared_move_preview(lot, house, preview, delta)
	if styles.has(CONTOUR):
		var contour: Dictionary = styles[CONTOUR].duplicate()
		var walls_outline: PackedVector2Array = contour_geometry(contour).outline
		var frame: Transform2D = contour.frame
		var walls: PackedVector2Array = frame * contour.points
		var center := Rect2(walls[0], Vector2.ZERO)
		for point in walls: center = center.expand(point)
		var delta := _house_move_delta(lot, house, pointer - center.get_center())
		frame.origin += delta
		contour.frame = frame
		var roof := contour_roof_outline(styles)
		var outline: PackedVector2Array = frame * (walls_outline if roof.is_empty() else roof)
		var fits := not roof.is_empty()
		for boundary: PackedVector2Array in [outline, frame * walls_outline]:
			if not Math.plot_encloses(lot, boundary): fits = false
		var preview := {"outline": outline, "fits": fits, "changed": not delta.is_zero_approx(), "draft": {CONTOUR: contour}}
		var attachments: Array[PackedVector2Array] = []
		if contour.has(UPPER_FLOOR):
			var deck: PackedVector2Array = frame * contour[UPPER_FLOOR]
			attachments.append(deck)
			if not Math.plot_encloses(lot, deck):
				preview.fits = false
		for part: Node3D in house.get_children().filter(func(child: Node): return child.has_meta(ROUND_PART)):
			var profile: Dictionary = part.get_meta(ROUND_PART)
			var shift := Transform2D(0.0, delta)
			var shape := shift * _round_part_plan(house.transform * part.transform, profile.rim)
			attachments.append(shape)
			var cover := part.get_node("PlotRoundRoof") as Node3D
			var edge := Plot.radial_path(float(profile.radius) + Plot.ROOF_OVERHANG, 0.0, TAU)
			var cover_plan := shift * _round_part_plan(house.transform * part.transform * cover.transform, edge)
			if not Math.plot_encloses(lot, shape) or not Math.plot_encloses(lot, cover_plan):
				preview.fits = false
		var wing := _contour_wing_layout(styles.merged({CONTOUR: contour}, true))
		if wing.has("error"):
			preview.fits = false
			preview.error = wing.error
		elif not wing.is_empty():
			attachments.append(wing.cover)
			if not Math.plot_encloses(lot, wing.cover):
				preview.fits = false
		preview.attachments = attachments
		preview = _shared_move_preview(lot, house, preview, delta)
		return _compound_move_preview(lot, house, preview, frame)
	var settings := house_settings(styles)
	var angle: float = styles.get("rotation_deg", 0.0)
	var plot_center := Math.plot_rect(lot).get_center()
	var old_offset: Vector2 = styles.get("offset_m", Vector2.ZERO)
	var center := plot_frame * (plot_center + old_offset)
	if house.has_meta(Rooms.SHELL_META):
		var at := Vector3(float(settings.width_m) * 0.5, 0, float(settings.depth_m) * 0.5)
		center = coords(props.to_global(house.transform * at))
	var delta := _house_move_delta(lot, house, pointer - center)
	var offset := plot_frame.affine_inverse() * (center + delta) - plot_center
	var preview := house_placement(lot, settings, angle, offset)
	preview.merge({"changed": not delta.is_zero_approx(), "draft": {"offset_m": offset}})
	return _shared_move_preview(lot, house, preview, delta)


static func house_has_basement(house: Node3D) -> bool:
	return house.has_meta(Rooms.SHELL_META) and Rooms.lowest_level(Rooms.read(house)) < 0


func _house_move_delta(lot: Dictionary, house: Node3D, wanted: Vector2) -> Vector2:
	if house_has_basement(house): return wanted.snapped(Vector2.ONE * terrain.vertex_spacing)
	return _snap_house_delta(Math.plot_frame(lot), wanted)


func _house_footprint(frame: Transform3D, outline: PackedVector2Array) -> Rect2:
	var bounds := Rect2()
	for i in outline.size():
		var local := frame * Vector3(outline[i].x, 0, outline[i].y)
		var at := coords(props.to_global(local))
		bounds = Rect2(at, Vector2.ZERO) if i == 0 else bounds.expand(at)
	return bounds


func _shared_move_preview(lot: Dictionary, house: Node3D, preview: Dictionary, delta: Vector2) -> Dictionary:
	var basement := house_has_basement(house)
	if basement: preview.basement_y = props.to_global(house.position).y
	if not house.has_meta(Rooms.SHELL_META) or not preview.fits or not preview.changed: return preview
	var outline: PackedVector2Array = house.get_meta(Rooms.SHELL_META)
	var transform := house.transform
	transform.origin += props.global_basis.inverse() * Vector3(delta.x, 0, delta.y)
	var footprint := PackedVector2Array()
	var apron := PackedVector2Array()
	for point in outline:
		var at := transform * Vector3(point.x, 0, point.y)
		apron.append(Vector2(at.x, at.z))
		footprint.append(coords(props.to_global(at)))
	if open_contour_outlines(lot.id).any(func(wall: PackedVector2Array): return not Geometry2D.intersect_polygons(wall, footprint).is_empty()):
		return preview.merged({"fits": false, "error": "Дом заходит на стену или ограду участка."}, true)
	if basement:
		return _basement_move_preview(lot, house, preview, delta, transform, apron, footprint)
	var styles: Dictionary = house.get_meta(STYLES)
	var settings := house_settings(styles)
	var size := Vector2(settings.width_m, settings.depth_m)
	var corners := house_corners(size, settings.corner_offsets_m) if not settings.corner_offsets_m.is_empty() else PackedVector2Array()
	var by_contour := styles.has(CONTOUR)
	var support := _contour_foundation(footprint) if by_contour else _foundation(preview.pose,
		size * 0.5 + Vector2.ONE * Plot.HOUSE_PLINTH_MARGIN, corners, size)
	if support.is_empty():
		return preview.merged({"fits": false, "error": "Для дома нужна сухая площадка с перепадом до 1 м."}, true)
	transform.origin.y = float(support.high) + (contour_floor_lift(styles) if by_contour else Plot.HOUSE_PLINTH_HEIGHT)
	preview.merge({"transform": transform, "low": support.low, "apron": apron})
	return preview


func _compound_move_preview(lot: Dictionary, house: Node3D, preview: Dictionary, frame: Transform2D) -> Dictionary:
	var root := house.get_node_or_null(NodePath(COMPOUND_ROOT))
	if root == null or not preview.fits or not preview.changed or not preview.has("transform"): return preview
	for piece in root.get_children():
		var outline: PackedVector2Array = piece.get_meta(COMPOUND_FOOTPRINT, piece.get_meta(Rooms.SHELL_META, PackedVector2Array()))
		if outline.is_empty(): continue
		var plot_outline := frame * outline
		preview.attachments.append(plot_outline)
		if not Math.plot_encloses(lot, plot_outline):
			return preview.merged({"fits": false, "error": "Корпус или переход выйдет за пределы участка."}, true)
		if int(piece.get_meta(Plot.LEVEL_META, 0)) > 0: continue
		var support := _contour_foundation(plot_outline)
		if support.is_empty() or float(support.high) > preview.transform.origin.y - 0.02:
			return preview.merged({"fits": false, "error": "Под корпусом или переходом нужна сухая опора."}, true)
	return preview


func _basement_move_preview(lot: Dictionary, house: Node3D, preview: Dictionary, delta: Vector2, frame: Transform3D,
		apron: PackedVector2Array, footprint: PackedVector2Array) -> Dictionary:
	var outlines: Array[PackedVector2Array] = []
	for room: Dictionary in Rooms.read(house):
		if int(room.get("level", 0)) < 0: outlines.append(Rooms.outline(room))
	var saved: PackedVector2Array = house.get_meta(BasementGround.CELLS_META, PackedVector2Array())
	var patch := BasementGround.stage(terrain, house.global_transform, outlines, saved,
		Vector2i((delta / terrain.vertex_spacing).round()))
	if patch.has("error"): return preview.merged({"fits": false, "error": patch.error}, true)
	for cell: Vector2 in patch.next:
		if not Math.plot_has_point(lot, cell * terrain.vertex_spacing - origin, 0.001):
			return preview.merged({"fits": false, "error": "Выемка подвала выходит за границу участка."}, true)
	restored_basement_ground = patch.before
	var old_site := footprint.duplicate()
	for i in old_site.size(): old_site[i] -= delta
	var before := _contour_foundation(old_site)
	var after := _contour_foundation(footprint)
	restored_basement_ground = {}
	if before.is_empty() or after.is_empty():
		return preview.merged({"fits": false, "error": "Для подвала нужна сухая площадка с перепадом до 1 м."}, true)
	frame.origin.y += float(after.high - before.high)
	var rim := house.get_node_or_null("Цоколь") as Node3D
	if rim != null:
		var box := rim.transform * SceneAssets.mesh_bounds(rim)
		if box.has_surface() and frame.origin.y + box.position.y > float(after.low) + 0.02:
			return preview.merged({"fits": false, "error": "На этом уклоне под цоколем останется зазор."}, true)
	return preview.merged({"transform": frame, "basement_y": props.to_global(frame.origin).y,
		"apron": apron, "basement_patch": patch}, true)


func basement_move_surface(house: Node3D, ray: Vector3, direction: Vector3, terrain_hit: Vector3) -> Vector3:
	if not house_has_basement(house) or absf(direction.y) < 0.001: return terrain_hit
	var distance := (house.global_position.y - ray.y) / direction.y
	if distance < 0.0 or (terrain_hit.is_finite() and ray.distance_to(terrain_hit) < distance): return terrain_hit
	var at := ray + direction * distance
	var local := house.to_local(at)
	var outline: PackedVector2Array = house.get_meta(Rooms.SHELL_META)
	return at if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), outline) else terrain_hit


func move_shared_house(lot: Dictionary, road: Dictionary, existing: Node3D, preview: Dictionary) -> Dictionary:
	var patch: Dictionary = preview.get("basement_patch", {})
	restored_basement_ground = patch.get("before", {})
	var built := _build_moved_house(lot, road, existing, preview, patch)
	restored_basement_ground = {}
	if not built.has("error") and not patch.is_empty(): built.basement_patch = patch
	return built


func _build_moved_house(lot: Dictionary, road: Dictionary, existing: Node3D, preview: Dictionary,
		patch: Dictionary) -> Dictionary:
	var house := existing.duplicate() as Node3D
	house.transform = preview.transform
	var styles: Dictionary = existing.get_meta(STYLES)
	house.set_meta(STYLES, styles.merged(preview.draft, true))
	for part in house.get_children():
		if part.name in [&"Подход", Apron.NAME] or part.has_meta(YARD_WALL): part.free()
	if patch.is_empty():
		var slab := house.get_node_or_null("PlotFloor") as Node3D
		var base := _moved_house_foundation(house, slab, preview.low) if slab != null else null
		if base == null:
			house.free()
			return {"error": "Не удалось подвести цоколь к земле."}
		slab.free()
		house.add_child(base)
		close_house_plinth_joint(house)
	else:
		# Keep the authored floor opening, lower stairs and any rim pieces as a unit.
		house.set_meta(BasementGround.CELLS_META, patch.next)
	var error := _inherit_yard_walls(lot, existing, house)
	if error.is_empty(): error = rebuild_house_balconies(lot, house, existing)
	if error.is_empty() and entrance_wall(house) != null and (not road.is_empty() or lot.get("free_placement", false)):
		var approach := build_approach(house, road, lot)
		if approach == null: error = "К новой двери не получается провести сухой подход."
		else: house.add_child(approach)
	if not error.is_empty():
		house.free()
		return {"error": error}
	var apron := make_house_apron(house, lot, preview.apron, house.position.y)
	if apron != null:
		house.add_child(apron)
	elif existing.has_node(NodePath(Apron.NAME)) and styles.get("stone_apron", true):
		house.free()
		return {"error": "В новом месте не хватает сухой земли под каменную отмостку."}
	var compound := house.get_node_or_null(NodePath(COMPOUND_ROOT))
	if compound != null:
		compound.free()
		for wall in house.get_children():
			if wall.has_meta(COMPOUND_PORT) and not _replace_compound_wall(wall, Plot.WALL_SOLID, {}):
				house.free()
				return {"error": "Не удалось перенести проём перехода."}
		return _complete_compound(lot, {"node": house})
	return {"node": house}


func _moved_house_foundation(house: Node3D, old: Node3D, ground: float, floor_hole := Rect2()) -> Node3D:
	var styles: Dictionary = house.get_meta(STYLES)
	var settings := house_settings(styles)
	var by_contour := styles.has(CONTOUR)
	var pad := Plot.HOUSE_PLINTH_MARGIN
	var bottom := ground - house.position.y - (0.12 if by_contour else 0.16)
	var size := Vector2(settings.width_m, settings.depth_m)
	var mesh: MeshInstance3D
	if old != null:
		mesh = old.get_node_or_null("Slab/Floor") as MeshInstance3D
		if mesh == null: mesh = old.find_child("Surface", true, false) as MeshInstance3D
	var finish: Dictionary = settings.editable_finish
	var material := mesh.get_active_material(0) if mesh != null else Plot.wall_finish(
		finish.get("plinth_color", Color("b9ac92")), int(finish.get("plinth_finish", 0)), 1.0)
	var top := -Rooms.FLOOR_THICKNESS_M
	var slab: Node3D
	if by_contour or not settings.corner_offsets_m.is_empty():
		var outline: PackedVector2Array = house.get_meta(Rooms.SHELL_META)
		if not by_contour:
			var corners := outline
			outline = Math.rectangle_points(Rect2(Vector2.ONE * -pad, size + Vector2.ONE * pad * 2.0))
			for i in outline.size(): outline[i] = _contour_point(outline[i], size, corners)
		if floor_hole.has_area():
			slab = Node3D.new()
			slab.name = "PlotFloor"
			for polygon in Rooms.parts_around_hole(outline, floor_hole):
				var section := Plot.make_polygon_slab("Фундамент", polygon, bottom, top, material)
				if section == null:
					slab.free()
					return null
				slab.add_child(section, true)
		else:
			slab = Plot.make_polygon_slab("PlotFloor", outline, bottom, top, material)
	else:
		slab = Plot.make_rectangular_slab(Vector3.UP * top, size, 1.0, bottom - top, 0.0, Color.WHITE, pad)
		(slab.get_node("Slab/Floor") as MeshInstance3D).material_override = material
	if slab != null and old != null:
		for key in old.get_meta_list(): slab.set_meta(key, old.get_meta(key))
	return slab


static func _snap_house_delta(plot_frame: Transform2D, delta: Vector2) -> Vector2:
	return plot_frame.basis_xform(plot_frame.basis_xform_inv(delta).snapped(Vector2.ONE * 0.25))


static func house_corners(size: Vector2, offsets: PackedVector2Array) -> PackedVector2Array:
	var corners := Math.rectangle_points(Rect2(Vector2.ZERO, size))
	if offsets.size() == 4:
		for i in 4: corners[i] += offsets[i]
	return corners


static func _convex_house_corners(corners: PackedVector2Array) -> bool:
	for i in 4:
		var edge := corners[(i + 1) % 4] - corners[i]
		var next := corners[(i + 2) % 4] - corners[(i + 1) % 4]
		if edge.length() < 1.0 or edge.cross(next) <= 0.25: return false
	return true


func house_corner_handles(house: Node3D, wall: Node3D) -> PackedVector3Array:
	var styles: Dictionary = house.get_meta(STYLES, {})
	if styles.has(CONTOUR) or styles.get("wing_side", 0) != 0: return PackedVector3Array()
	var roof := house.get_node_or_null("PlotRoof") as Node3D
	if roof == null: return PackedVector3Array()
	var size: Vector2 = roof.get_meta(Plot.ROOF_META).size
	var y := roof.to_local(wall.global_position).y + 1.45
	var points := PackedVector3Array()
	for at in house_corners(size, styles.get("corner_offsets_m", PackedVector2Array())):
		points.append(roof.to_global(Vector3(at.x, y, at.y)))
	return points


func move_house_corner(lot: Dictionary, house: Node3D, index: int, shift: Vector2) -> Dictionary:
	var styles: Dictionary = house.get_meta(STYLES, {})
	var roof := house.get_node("PlotRoof") as Node3D
	var local := roof.global_basis.inverse() * Vector3(shift.x, 0, shift.y)
	var delta := Vector2(local.x, local.z).snapped(Vector2.ONE * 0.25)
	var offsets: PackedVector2Array = styles.get("corner_offsets_m", PackedVector2Array()).duplicate()
	offsets.resize(4)
	offsets[index] += delta
	if offsets.count(Vector2.ZERO) == 4: offsets.clear()
	var draft := {"corner_offsets_m": offsets}
	var settings := house_settings(styles.merged(draft, true))
	var preview := house_placement(lot, settings, float(styles.get("rotation_deg", 0.0)), styles.get("offset_m", Vector2.ZERO))
	var moved := roof.global_basis * Vector3(delta.x, 0, delta.y)
	preview.merge({"draft": draft, "moved": moved, "changed": not delta.is_zero_approx()})
	return preview


static func _contour_point(point: Vector2, size: Vector2, corners: PackedVector2Array) -> Vector2:
	var uv := point / size
	return corners[0].lerp(corners[1], uv.x).lerp(corners[3].lerp(corners[2], uv.x), uv.y)


static func _wall_parameter(point: Vector3, size: Vector2, corners: PackedVector2Array) -> Vector3:
	var target := Vector2(point.x, point.z)
	var base := house_corners(size, PackedVector2Array())
	var closest := INF
	var result := target
	for i in 4:
		var next := (i + 1) % 4
		var along := corners[next] - corners[i]
		var t := clampf((target - corners[i]).dot(along) / along.length_squared(), 0.0, 1.0)
		var distance := target.distance_squared_to(corners[i] + along * t)
		if distance < closest:
			closest = distance
			result = base[i].lerp(base[next], t)
	return Vector3(result.x, point.y, result.y)


static func roof_color_index(styles: Dictionary) -> int:
	return clampi(int(styles.get("roof", 1 if styles.has(CONTOUR) else 0)), 0, ROOF_COLORS.size() - 1)


static func roof_shape(styles: Dictionary) -> int:
	var legacy := Layout.ROOF_GABLE if roof_color_index(styles) == 0 else Layout.ROOF_HIP
	return clampi(int(styles.get("roof_shape", legacy)), Layout.ROOF_GABLE, Layout.ROOF_PARAPET)


func house_settings(styles: Dictionary) -> Dictionary:
	var preset := clampi(int(styles.get("house", 0)), 0, WIDTHS.size() - 1)
	var roof := roof_color_index(styles)
	var width: float = styles.get("width_m", WIDTHS[preset])
	var depth: float = styles.get("depth_m", 3.75 if preset == 0 else 4.5)
	var floors := int(styles.get("floors", preset + 1))
	var windows := int(styles.get("window", 0))
	var door := clampi(int(styles.get("door", 0)), 0, DOOR_COLORS.size() - 1)
	var decor := int(styles.get("decor", 0))
	var settings := Buildings.normalize({"width_m": width, "depth_m": depth, "floors": floors,
		"roof_shape": roof_shape(styles),
		"roof_height_m": 1.25 if floors == 1 else 1.65, "roof_color": ROOF_COLORS[roof],
		"wall_color": COLORS[int(styles.get("wall", 0))], "gable_timbers": true, "opening_casing": true,
		"wing_side": int(styles.get("wing_side", 0)), "wing_on_side": bool(styles.get("wing_on_side", false)),
		"wing_width_m": float(styles.get("wing_width_m", 2.0)),
		"wing_length_m": float(styles.get("wing_length_m", 2.0)),
		"editable_finish": {"window_grid": 1 if windows == 0 else 2, "window_top": windows,
			"door_finish": 0, "door_color": DOOR_COLORS[door], "window_boxes": decor == 1}})
	if is_finite(width): settings.width_m = clampf(snappedf(width, 0.25), 3.0, HOUSE_MAX_SIZE)
	if is_finite(depth): settings.depth_m = clampf(snappedf(depth, 0.25), 3.0, HOUSE_MAX_SIZE)
	if styles.get("corner_offsets_m", PackedVector2Array()).is_empty():
		for key in ["chimney", "chimney_cap", "dormer", "braces", "gable_window"]:
			if styles.has(key): settings.editable_finish[key] = styles[key]
	for group in [["plinth_style", "plinth_finish", "plinth_color"],
			["corner_post_style", "post_finish", "post_tint"], ["belt_style", "belt_finish", "belt_tint"]]:
		if not styles.has(group[0]): continue
		var variants: Array = FACADE_TRIM_STYLES[group[0]]
		var finish: Array = variants[clampi(int(styles[group[0]]), 0, variants.size() - 1)]
		settings.editable_finish[group[1]] = finish[1]
		settings.editable_finish[group[2]] = finish[2]
	if styles.has("roof_eave_profile"):
		settings.editable_finish.roof_eave_profile = int(styles.roof_eave_profile)
	var colors := {}
	var eave := int(styles.get("roof_eave", 0))
	var gable := int(styles.get("roof_gable", 0))
	var ridge := int(styles.get("roof_ridge", 0))
	if eave > 0 and eave <= ROOF_EAVE_COLORS.size(): colors.eave_color = ROOF_EAVE_COLORS[eave - 1]
	if gable > 0 and gable <= Facade.FINISH_COLORS.size(): colors.gable_color = Facade.FINISH_COLORS[gable - 1]
	if ridge > 0 and ridge <= ROOF_COLORS.size(): colors.ridge_color = ROOF_COLORS[ridge - 1]
	if styles.has("roof_texture"):
		var texture := clampi(int(styles.roof_texture), 0, ROOF_TEXTURES.size() - 1)
		settings.editable_finish.roof_finish = ROOF_TEXTURES[texture]
		settings.editable_finish.roof_tint = Color.WHITE.lerp(settings.roof_color, 0.35) if texture > 0 else settings.roof_color
	settings.roof_detail_colors = colors
	var wing_roof := int(styles.get("wing_roof_color", 0))
	settings.wing_roof_color = ROOF_COLORS[wing_roof - 1] if wing_roof > 0 and wing_roof <= ROOF_COLORS.size() else settings.roof_color
	settings.corner_offsets_m = styles.get("corner_offsets_m", PackedVector2Array())
	settings.floor_heights_m = styles.get("floor_heights_m", PackedFloat32Array())
	if styles.has("roof_rise_m"):
		settings.roof_height_m = clampf(float(styles.roof_rise_m), 0.25, 3.0)
	if styles.has("roof_overhang_axes"):
		settings.roof_overhang_axes = (styles.roof_overhang_axes as Vector2).clamp(Vector2.ONE * 0.125, Vector2.ONE * 1.25)
	return settings


func house_wall_handle(house: Node3D, wall: Node3D) -> Dictionary:
	if wall.has_meta(WING_PART) or wall.has_meta(YARD_WALL) or not house.get_meta(STYLES, {}).get("corner_offsets_m", PackedVector2Array()).is_empty(): return {}
	var roof := house.get_node_or_null("PlotRoof") as Node3D
	if roof == null or not roof.has_meta(Plot.ROOF_META): return {}
	var size: Vector2 = roof.get_meta(Plot.ROOF_META).size
	var local := roof.to_local(wall.global_position)
	var normal := roof.global_basis.inverse() * wall.global_basis.z
	var axis := 0 if absf(normal.x) > absf(normal.z) else 1
	var side := signf(normal.x if axis == 0 else normal.z)
	var edge := size[axis] if side > 0.0 else 0.0
	if absf((local.x if axis == 0 else local.z) - edge) > 0.01: return {}
	var center := Vector3(size.x * 0.5, local.y + 1.45, size.y * 0.5)
	if axis == 0: center.x = edge
	else: center.z = edge
	var world := roof.to_global(center) + wall.global_basis.z * (Plot.wall_depth(wall) * 0.5 + 0.02)
	return {"axis": axis, "size": size, "normal": Vector2(wall.global_basis.z.x, wall.global_basis.z.z).normalized(),
		"point": world}


func move_house_side(lot: Dictionary, styles: Dictionary, side: Dictionary, distance: float) -> Dictionary:
	var size: Vector2 = side.size
	var axis: int = side.axis
	var key := "width_m" if axis == 0 else "depth_m"
	var delta := clampf(snappedf(distance, 0.25), 3.0 - size[axis], HOUSE_MAX_SIZE - size[axis])
	var offset: Vector2 = styles.get("offset_m", Vector2.ZERO)
	offset += Math.plot_frame(lot).affine_inverse().basis_xform(side.normal * delta * 0.5)
	var placement := {"offset_m": offset, key: size[axis] + delta}
	var next := styles.merged(placement, true)
	var settings := house_settings(next)
	var preview := house_placement(lot, settings, float(next.get("rotation_deg", 0.0)), offset)
	preview.merge({"draft": placement, "delta": delta})
	return preview


static func contour_error(points: PackedVector2Array, closed: bool) -> String:
	return Layout.contour_error(points, closed)


func _contour_foundation(points: PackedVector2Array) -> Dictionary:
	var low := INF
	var high := -INF
	var bounds := Rect2(points[0], Vector2.ZERO)
	var samples := points.duplicate()
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		bounds = bounds.expand(a)
		var steps := ceili(a.distance_to(b) * 2.0)
		for step in range(1, steps):
			samples.append(a.lerp(b, float(step) / steps))
	for x in range(floori(bounds.position.x * 2.0), ceili(bounds.end.x * 2.0)):
		for z in range(floori(bounds.position.y * 2.0), ceili(bounds.end.y * 2.0)):
			var at := Vector2(x, z) * 0.5
			if Geometry2D.is_point_in_polygon(at, points): samples.append(at)
	for point in samples:
		var ground := construction_floor(point)
		if not ground.is_finite(): return {}
		low = minf(low, ground.y)
		high = maxf(high, ground.y)
	return {"low": low, "high": high} if high - low <= 1.0 else {}


static func contour_ids(contour: Dictionary) -> PackedInt32Array:
	var ids: PackedInt32Array = contour.get("ids", PackedInt32Array()).duplicate()
	if ids.size() != contour.points.size():
		ids.resize(contour.points.size())
		for i in ids.size(): ids[i] = i
	return ids


static func contour_wall_name(id: int, level := 0) -> StringName:
	if level >= 2: return StringName("ContourWall%d_%d" % [level + 1, id])
	return StringName(("ContourWall%d" if level == 0 else "ContourWallUpper%d") % id)


static func contour_wall_station(points: PackedVector2Array, index: int, point: Vector2) -> float:
	var first := points[index]
	var last := points[(index + 1) % points.size()]
	return first.distance_to(point) if Geometry2D.is_polygon_clockwise(points) else last.distance_to(point)


static func contour_wall_point(points: PackedVector2Array, index: int, station: float) -> Vector2:
	var first := points[index]
	var last := points[(index + 1) % points.size()]
	return first.move_toward(last, station) if Geometry2D.is_polygon_clockwise(points) else last.move_toward(first, station)


func edit_contour(lot: Dictionary, road: Dictionary, house: Node3D, index: int,
		inserted := Vector2.INF, level := 0) -> Dictionary:
	var shared := house.has_meta(Rooms.SHELL_META)
	if shared and level < 2 and not inserted.is_finite():
		return {"error": "Согласуйте новый контур с планом комнат."}
	var styles: Dictionary = house.get_meta(STYLES).duplicate(true)
	var contour := contour_storey(styles[CONTOUR], level)
	if contour.is_empty() or index < 0 or index >= contour.points.size():
		return {"error": "Выберите угол или стену выбранного этажа."}
	var points: PackedVector2Array = contour.points.duplicate()
	var ids := contour_ids(contour)
	var clockwise := Geometry2D.is_polygon_clockwise(points)
	var remap := {}
	var removed: Array[StringName] = []
	var current := house.get_node_or_null(NodePath(contour_wall_name(ids[index], level))) as Node3D
	var previous_id := ids[posmod(index - 1, ids.size())]
	var previous := house.get_node_or_null(NodePath(contour_wall_name(previous_id, level))) as Node3D
	if current == null or previous == null: return {"error": "В сцене отсутствует секция контура."}
	var affected := [current.name] if inserted.is_finite() else [previous.name, current.name]
	for child in house.get_children():
		if child.has_meta(YARD_WALL) and StringName(child.get_meta(YARD_WALL).host) in affected:
			return {"error": "Эта стена держит стену двора. Сначала перенесите примыкание."}
		if child.has_meta(ROUND_PART) and StringName(child.get_meta(ROUND_PART).host) in affected:
			return {"error": "Сначала уберите связанную с этой стеной круглую пристройку."}
	if inserted.is_finite():
		var cut := contour_wall_station(points, index, inserted) - float(current.get_meta(CONTOUR_WALL_CUT, 0.0))
		var span := Plot.wall_end(current)
		var error := Facade.wall_split_error(current, cut)
		if not error.is_empty(): return {"error": error}
		var new_id := int(contour.get("next_id", int(Array(ids).max()) + 1))
		contour.next_id = new_id + 1
		remap[ids[index]] = {"wall": current, "interval": Vector2(0, cut) if clockwise else Vector2(cut, span)}
		remap[new_id] = {"wall": current, "interval": Vector2(cut, span) if clockwise else Vector2(0, cut)}
		points.insert(index + 1, inserted)
		ids.insert(index + 1, new_id)
	else:
		var current_has_details := _contour_wall_has_details(current)
		if current_has_details and _contour_wall_has_details(previous):
			return {"error": "На обеих стенах есть детали. Сначала освободите одну стену."}
		for side in [1.0, -1.0]:
			var path := NodePath(Facade.finish_name(side))
			var layer := current.get_node_or_null(path) as MeshInstance3D
			var kept := previous.get_node_or_null(path) as MeshInstance3D
			var current_material := layer.material_override as StandardMaterial3D if layer != null else null
			var previous_material := kept.material_override as StandardMaterial3D if kept != null else null
			if (current_material == null) != (previous_material == null) or (current_material != null and
					(current_material.albedo_color != previous_material.albedo_color or current_material.albedo_texture != previous_material.albedo_texture)):
				return {"error": "У соединяемых стен разная отделка. Сначала выровняйте её."}
		removed.append(current.name)
		remap[previous_id] = {"wall": current if current_has_details else previous, "join": true}
		points.remove_at(index)
		ids.remove_at(index)
	var shape_error := contour_error(points, true)
	if not shape_error.is_empty(): return {"error": shape_error}
	if Geometry2D.is_polygon_clockwise(points) != clockwise: return {"error": "Правка переворачивает контур."}
	contour.points = points
	contour.ids = ids
	var built := _make_contour_house(lot, road, styles, house, remap, removed, level, house.position.y if shared else NAN)
	if not shared or built.has("error"): return built
	var shell := built.node as Node3D
	var result := with_shared_interior(shell, house)
	shell.free()
	return _complete_compound(lot, result)


static func _contour_wall_has_details(wall: Node3D) -> bool:
	if Plot.placed_opening_kind(wall) != Plot.WALL_SOLID or Facade.wall_module(wall) != null: return true
	for child in wall.get_children():
		if child.name not in [&"Wall", Facade.FRONT_FINISH, Facade.BACK_FINISH]: return true
	return false


func open_contour_outlines(lot_id: String) -> Array[PackedVector2Array]:
	var outlines: Array[PackedVector2Array] = []
	for piece in props.get_children():
		var data: Dictionary = piece.get_meta(OPEN_CONTOUR, {})
		if data.get("lot_id") != lot_id: continue
		for span in open_contour_spans(data):
			outlines.append(_open_span_outline(span))
	return outlines


static func open_contour_radius(data: Dictionary) -> float:
	return 0.0 if data.get("timber", false) else float(data.get("corner_radius", 0.0))


static func open_contour_spans(data: Dictionary) -> Array[Dictionary]:
	var points: PackedVector2Array = data.frame * data.points
	var radius := open_contour_radius(data)
	var rounded := _sample_contour_corners(points, radius, false)
	if rounded.has("error"): return []
	var corners: Dictionary = rounded.corners
	var spans: Array[Dictionary] = []
	var half := _open_contour_half_depth(data)
	for i in range(points.size() - 1):
		var a: Vector2 = corners[i].line[-1] if corners.has(i) else points[i]
		var b: Vector2 = corners[i + 1].line[0] if corners.has(i + 1) else points[i + 1]
		if (b - a).dot(points[i].direction_to(points[i + 1])) < CONTOUR_MIN_EDGE - 0.001: return []
		var tangent := a.direction_to(b)
		var side := Vector2(-tangent.y, tangent.x) * half
		spans.append({"line": PackedVector2Array([a, b]), "left": PackedVector2Array([a + side, b + side]),
			"right": PackedVector2Array([a - side, b - side]), "curved": false})
		if corners.has(i + 1): spans.append(corners[i + 1])
	return spans


static func _open_contour_half_depth(data: Dictionary) -> float:
	return float(data.get("fence_half_depth", 0.10)) if data.get("timber", false) else Plot.WALL_DEPTH_M * 0.5


static func open_contour_line(data: Dictionary) -> PackedVector2Array:
	var line := PackedVector2Array()
	for span in open_contour_spans(data):
		if not line.is_empty(): line.resize(line.size() - 1)
		line.append_array(span.line)
	return line


static func _open_span_outline(span: Dictionary) -> PackedVector2Array:
	var outline: PackedVector2Array = span.left.duplicate()
	var edge: PackedVector2Array = span.right.duplicate()
	edge.reverse()
	outline.append_array(edge)
	return outline


static func _contour_strip(a: Vector2, b: Vector2, half: float) -> PackedVector2Array:
	var side := a.direction_to(b).orthogonal() * half
	return PackedVector2Array([a - side, b - side, b + side, a + side])


func open_contour_anchor(data: Dictionary, fraction: float) -> Vector2:
	var line := open_contour_line(data)
	if line.size() < 2: return Vector2.INF
	var length := 0.0
	for i in range(1, line.size()): length += line[i - 1].distance_to(line[i])
	var remaining := clampf(fraction, 0.0, 1.0) * length
	for i in range(1, line.size()):
		var span := line[i - 1].distance_to(line[i])
		if remaining <= span: return line[i - 1].lerp(line[i], remaining / span)
		remaining -= span
	return line[-1]


func open_contour_dependents(name: StringName) -> Array[Node3D]:
	var children: Array[Node3D] = []
	for node in props.get_children():
		if node.get_meta(OPEN_CONTOUR, {}).get("host", "") == str(name): children.append(node)
	return children


func rebuild_open_contour_dependents(lot: Dictionary, host: Node3D, changes: Array[Dictionary]) -> String:
	var profile: Dictionary = host.get_meta(OPEN_CONTOUR)
	for old in open_contour_dependents(host.name):
		var data: Dictionary = old.get_meta(OPEN_CONTOUR).duplicate(true)
		var inverse: Transform2D = data.frame.affine_inverse()
		data.points[0] = inverse * open_contour_anchor(profile, data.station)
		var built := make_open_contour(lot, data, str(old.name), profile)
		if built.has("error"): return "Примыкание «%s»: %s" % [old.name, built.error]
		var fresh := built.node as Node3D
		fresh.name = old.name
		changes.append({"parent": props, "removed": old, "added": fresh})
		var error := rebuild_open_contour_dependents(lot, fresh, changes)
		if not error.is_empty(): return error
	return ""


func make_open_contour(lot: Dictionary, data: Dictionary, existing := "", host_override := {}) -> Dictionary:
	var points: PackedVector2Array = data.points
	if points.size() < 2: return {"error": "Для стены или ограды нужны хотя бы две точки."}
	var error := contour_error(points, false)
	if not error.is_empty(): return {"error": error}
	var asset: String = data.get("fence_asset", "")
	var section := authored_fence(asset)
	if not asset.is_empty() and section.is_empty(): return {"error": "Секция ограды не найдена в библиотеке."}
	if not section.is_empty():
		data = data.duplicate(true)
		var edge: Vector2 = section.profile.depth
		data.fence_half_depth = maxf(absf(edge.x), absf(edge.y))
	var spans := open_contour_spans(data)
	if spans.is_empty(): return {"error": "Скругление не помещается. Уменьшите радиус или раздвиньте точки."}
	var rounded := spans.any(func(span: Dictionary): return span.curved)
	var line := open_contour_line(data)
	var timber: bool = data.get("timber", false)
	var half := _open_contour_half_depth(data)
	var house := find_piece(HOUSE, lot.id)
	var path := PackedVector2Array()
	var approach := house.get_node_or_null("Подход") if house != null else null
	if approach != null: path = approach.get_meta("walk_points_m", PackedVector2Array())
	var footprint := PackedVector2Array()
	if house != null and house.get_meta(STYLES, {}).has(CONTOUR):
		var saved: Dictionary = house.get_meta(STYLES)[CONTOUR]
		footprint = saved.frame * contour_geometry(saved).outline
	elif house != null:
		var placement := house_placement(lot, house_settings(house.get_meta(STYLES)), house.get_meta(STYLES, {}).get("rotation_deg", 0.0), house.get_meta(STYLES, {}).get("offset_m", Vector2.ZERO))
		footprint = placement.outline
	var others := {}
	for node in props.get_children():
		var saved: Dictionary = node.get_meta(OPEN_CONTOUR, {})
		if saved.is_empty() or saved.lot_id != lot.id or str(node.name) == existing or saved.get("host", "") == existing and not existing.is_empty(): continue
		others[str(node.name)] = saved
	var host: String = data.get("host", "")
	if not host_override.is_empty(): others[host] = host_override
	if not host.is_empty():
		if not others.has(host) or line[0].distance_to(open_contour_anchor(others[host], data.station)) > 0.003:
			return {"error": "Первая точка должна оставаться на выбранной стене."}
	var host_line := open_contour_line(others[host]) if not host.is_empty() else PackedVector2Array()
	var overlap_radius := 0.0
	if not host_line.is_empty():
		var departure := line[0].direction_to(line[1])
		var angle := 0.0
		for i in range(1, host_line.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(line[0], host_line[i - 1], host_line[i])
			if nearest.distance_to(line[0]) < 0.003:
				angle = maxf(angle, absf(departure.cross(host_line[i - 1].direction_to(host_line[i]))))
		if angle < 0.35: return {"error": "Увеличьте угол примыкания, чтобы стены не накладывались."}
		overlap_radius = (half + _open_contour_half_depth(others[host])) / angle + 0.12
	var occupied: Array[Dictionary] = []
	for key: String in others:
		for span in open_contour_spans(others[key]):
			occupied.append({"host": key == host, "outline": _open_span_outline(span)})
	if house != null:
		for part in house.get_children():
			if part.has_meta(ROUND_PART):
				var rim: PackedVector2Array = part.get_meta(ROUND_PART).rim
				occupied.append({"host": false, "outline": _round_part_plan(house.transform * part.transform, rim)})
	var bases := PackedFloat32Array()
	var depths := PackedFloat32Array()
	var total_low := INF
	var total_high := -INF
	var outlines: Array[PackedVector2Array] = []
	for i in spans.size():
		var span := spans[i]
		var boundary := _open_span_outline(span)
		if not Math.plot_encloses(lot, boundary): return {"error": "Оставьте место для толщины стены внутри участка."}
		if not footprint.is_empty() and not Geometry2D.intersect_polygons(footprint, boundary).is_empty():
			return {"error": "Линия заходит в дом."}
		if _wall_blocks_path(boundary, path): return {"error": "Линия перекрывает подход к двери."}
		if rounded:
			for j in range(outlines.size() - 1):
				if not Geometry2D.intersect_polygons(outlines[j], boundary).is_empty():
					return {"error": "Скруглённые пролёты пересекаются."}
		outlines.append(boundary)
		for other in occupied:
			for overlap in Geometry2D.intersect_polygons(boundary, other.outline):
				if i == 0 and other.host and not Array(overlap).any(func(at: Vector2): return at.distance_to(line[0]) > overlap_radius):
					continue
				return {"error": "Линия пересекает другую стену, пристройку или ограду."}
		var ground := _open_span_ground(span)
		if ground.is_empty(): return {"error": "Для линии нужна сухая земля."}
		if not timber and ground.high - ground.low > 0.35:
			return {"error": "Перепад под каменным пролётом — до 35 см."}
		total_low = minf(total_low, ground.low)
		total_high = maxf(total_high, ground.high)
		bases.append(ground.low - 0.06)
		depths.append(ground.high - ground.low + 0.06)
	if rounded:
		if total_high - total_low > 0.35:
			return {"error": "Для скруглённой стены нужна площадка с перепадом до 35 см."}
		bases.fill(total_low - 0.06)
		depths.fill(total_high - total_low + 0.06)
	var support := construction_floor if not section.is_empty() else dry
	var root := Plot.make_fence_chain(line, support, section) if timber else Node3D.new()
	if root == null: return {"error": "Для ограды нужна сухая площадка без резких перепадов."}
	if not timber:
		for i in spans.size():
			var span := spans[i]
			var flat := func(at: Vector2) -> Vector3:
				var world := at + origin
				var local := props.to_local(Vector3(world.x, 0.0, world.y))
				local.y = bases[i]
				return local
			var wall: Node3D
			if span.curved:
				wall = Plot.make_arc_wall(span, flat, 1.0, bases[i], false, [], Color("a59b86"), 1, 0.0, 1.1 + depths[i])
			else:
				wall = Plot.make_wall(span.line[0], span.line[-1], Plot.WALL_SOLID, flat, 1.0, bases[i], false,
					[], {}, Color("a59b86"), 1, Plot.WALL_DEPTH_M, null, CONTOUR_MIN_EDGE, 1.1 + depths[i])
			if wall == null:
				root.free()
				return {"error": "Не удалось собрать каменный пролёт."}
			root.add_child(wall, true)
		for i in range(1, spans.size()):
			if spans[i - 1].curved or spans[i].curved: continue
			var ground := construction_floor(spans[i].line[0])
			var bottom := minf(bases[i - 1], bases[i])
			var pier := StaticBody3D.new()
			pier.name = "CornerPost"
			pier.position = Vector3(ground.x, bottom, ground.z)
			root.add_child(pier, true)
			var depth := half * 1.415
			var rise := maxf(bases[i - 1] + depths[i - 1], bases[i] + depths[i]) + 1.1 - bottom
			Plot.add_wall_box(pier, "Stone", Vector3(-depth, 0, -depth), Vector3(depth, rise, depth),
				Plot.wall_finish(Color("a59b86"), 1, 1.0), 1.0)
	root.set_meta(OPEN_CONTOUR, data.duplicate(true))
	return {"node": root}


func _open_span_ground(span: Dictionary) -> Dictionary:
	var low := INF
	var high := -INF
	for side: PackedVector2Array in [span.left, span.right]:
		for i in range(1, side.size()):
			var steps := maxi(1, ceili(side[i - 1].distance_to(side[i]) * 4.0))
			for step in steps + 1:
				var at := construction_floor(side[i - 1].lerp(side[i], float(step) / steps))
				if not at.is_finite(): return {}
				low = minf(low, at.y)
				high = maxf(high, at.y)
	return {"low": low, "high": high}


static func _sample_contour_corners(points: PackedVector2Array, radius: float, closed: bool) -> Dictionary:
	var corners := {}
	if is_zero_approx(radius): return {"corners": corners}
	if not is_finite(radius) or radius < 0.75 or radius > 8.0:
		return {"error": "Задайте радиус от 0,75 до 8 м или 0 для прямых углов."}
	var samples := points.size()
	for i in range(0 if closed else 1, points.size() if closed else points.size() - 1):
		var first := points[posmod(i - 1, points.size())]
		var corner := points[i]
		var last := points[(i + 1) % points.size()]
		if absf(first.direction_to(corner).cross(corner.direction_to(last))) < 0.001: continue
		var arc := Plot.rounded_wall_corner(first, corner, last, radius)
		if arc.is_empty(): return {"error": "Угол %d слишком короткий для такого радиуса." % (i + 1)}
		var line := PackedVector2Array()
		for j in arc.left.size(): line.append((arc.left[j] + arc.right[j]) * 0.5)
		arc.line = line
		arc.curved = true
		corners[i] = arc
		samples += line.size() - 1
	if closed and samples > CONTOUR_SAMPLE_LIMIT:
		return {"error": "Слишком много дуг для одного этажа. Уменьшите радиус или число углов."}
	return {"corners": corners}


static func contour_geometry(contour: Dictionary) -> Dictionary:
	var points: PackedVector2Array = contour.points
	var sampled := _sample_contour_corners(points, float(contour.get("corner_radius", 0.0)), true)
	if sampled.has("error"): return sampled
	var corners: Dictionary = sampled.corners
	if corners.is_empty(): return {"outline": points, "corners": corners}
	var outline := PackedVector2Array()
	for i in points.size():
		var next := (i + 1) % points.size()
		var a: Vector2 = corners[i].line[-1] if corners.has(i) else points[i]
		var b: Vector2 = corners[next].line[0] if corners.has(next) else points[next]
		if (b - a).dot(points[i].direction_to(points[next])) < CONTOUR_MIN_EDGE - 0.001:
			return {"error": "Между углами %d и %d оставьте хотя бы метр прямой стены." % [i + 1, next + 1]}
		if corners.has(i): outline.append_array(corners[i].line)
		else: outline.append(points[i])
	return {"outline": outline, "corners": corners}


static func _contour_top_profile(styles: Dictionary) -> Dictionary:
	var base: Dictionary = styles[CONTOUR]
	return contour_storey(base, contour_wall_storeys(styles) - 1)


static func contour_storey(base: Dictionary, level: int) -> Dictionary:
	if level >= 1 and level < int(base.get(TOWER_LEVELS, 0)):
		return base.get(UPPER_CONTOUR, {})
	match level:
		0: return base
		1: return base.get(UPPER_CONTOUR, {})
		2: return base.get(THIRD_STOREY, {}).get("walls", {})
	return {}


static func contour_wall_storeys(styles: Dictionary) -> int:
	var base: Dictionary = styles[CONTOUR]
	if base.has(TOWER_LEVELS): return int(base[TOWER_LEVELS])
	if not contour_storey(base, 2).is_empty(): return 3
	return 1 if contour_storey(base, 1).is_empty() else 2


static func contour_storeys(styles: Dictionary) -> int:
	if styles[CONTOUR].has(TOWER_LEVELS): return int(styles[CONTOUR][TOWER_LEVELS])
	if styles[CONTOUR].has(THIRD_STOREY): return 3
	return 2 if has_upper_floor(styles) else 1


static func third_storey_from_second(styles: Dictionary) -> Dictionary:
	var base: Dictionary = styles[CONTOUR]
	var second := contour_storey(base, 1)
	if base.has(THIRD_STOREY) or second.is_empty() or not styles.has(HOUSE_PHASE):
		return {}
	var deck: PackedVector2Array = second.points
	return {"deck": deck.duplicate(), "walls": second.duplicate(true)}


static func contour_uses_rounded_roof(styles: Dictionary) -> bool:
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	if not profile.get("points", PackedVector2Array()).is_empty(): return false
	var top := _contour_top_profile(styles)
	return top.has(COMPOUND_ROUND_PROFILE) or not contour_geometry(top).get("corners", {}).is_empty()


static func _contour_top_points(styles: Dictionary) -> PackedVector2Array:
	return contour_geometry(_contour_top_profile(styles)).get("outline", PackedVector2Array())


static func rectangular_contour_bounds(points: PackedVector2Array) -> Rect2:
	if points.size() < 4: return Rect2()
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points: bounds = bounds.expand(point)
	var rectangle := Math.rectangle_points(bounds)
	return bounds if Geometry2D.clip_polygons(rectangle, points).is_empty() else Rect2()


static func contour_roof_outline(styles: Dictionary) -> PackedVector2Array:
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	var outline: PackedVector2Array = profile.get("points", PackedVector2Array())
	if not outline.is_empty(): return outline
	var eave := clampf(styles.get("contour_eave_m", 0.25), 0.125, 1.25)
	var top := _contour_top_points(styles)
	if top.is_empty(): return top
	if profile.has("eaves_m"):
		var rect := rectangular_contour_bounds(top)
		if rect.has_area():
			var axes: Vector2 = profile.eaves_m
			return Math.rectangle_points(Rect2(rect.position - axes, rect.size + axes * 2.0))
	var roofs := Geometry2D.offset_polygon(top, eave, Geometry2D.JOIN_MITER)
	return roofs[0] if roofs.size() == 1 else PackedVector2Array()


static func contour_house_dimensions(styles: Dictionary, dimensions: Vector2, angle: float) -> Dictionary:
	var contour: Dictionary = styles[CONTOUR].duplicate(true)
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {}).duplicate(true)
	var points: PackedVector2Array = contour.points
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points: bounds = bounds.expand(point)
	var center := bounds.get_center()
	var transform: Transform2D = contour.frame
	var offset := transform * center
	var direction := Transform2D(angle, Vector2.ZERO)
	direction.origin = offset - direction.basis_xform(center)
	contour.frame = direction
	if dimensions.is_finite() and bounds.has_area():
		var scale := dimensions / bounds.size
		var stretch := Transform2D(0.0, scale, 0.0, center - center * scale)
		contour.points = stretch * points
		if contour.has(UPPER_CONTOUR):
			contour[UPPER_CONTOUR].points = stretch * contour[UPPER_CONTOUR].points
		if contour.has(UPPER_FLOOR):
			contour[UPPER_FLOOR] = stretch * contour[UPPER_FLOOR]
		var floor_finish: Dictionary = contour.get(UPPER_FLOOR_FINISH, {})
		if floor_finish.has("points"):
			floor_finish.points = stretch * floor_finish.points
		if contour.has(FLOOR_OPENING):
			contour[FLOOR_OPENING] = stretch * contour[FLOOR_OPENING]
		if contour.has(THIRD_STOREY):
			var third: Dictionary = contour[THIRD_STOREY]
			third.deck = stretch * third.deck
			third.walls.points = stretch * third.walls.points
		for key in ["points", "canopy_supports"]:
			if profile.has(key): profile[key] = stretch * profile[key]
	return {CONTOUR: contour, CONTOUR_ROOF: profile}


static func upper_floor_outline(styles: Dictionary, level := 1) -> PackedVector2Array:
	var contour: Dictionary = styles[CONTOUR]
	if level == 2 and not contour.has(TOWER_LEVELS):
		return contour.get(THIRD_STOREY, {}).get("deck", PackedVector2Array())
	if contour.has(UPPER_FLOOR): return contour[UPPER_FLOOR]
	return contour_geometry(contour).get("outline", PackedVector2Array())


static func has_upper_floor(styles: Dictionary) -> bool:
	var contour: Dictionary = styles[CONTOUR]
	return contour.has(UPPER_FLOOR) or not contour.get(UPPER_CONTOUR, {}).is_empty() or contour.get(UPPER_FLOOR_ENABLED, false)


static func roof_waits_for_upper_walls(styles: Dictionary) -> bool:
	return styles.has(HOUSE_PHASE) and contour_storeys(styles) > contour_wall_storeys(styles)


static func upper_floor_materials() -> Array:
	return Rooms.upper_floor_materials()


static func upper_floor_regions(deck: PackedVector2Array, rooms: PackedVector2Array,
		patch := PackedVector2Array()) -> Dictionary:
	return Rooms.upper_floor_regions(deck, rooms, patch)


func make_upper_floor_slab(styles: Dictionary, deck: PackedVector2Array, rooms: PackedVector2Array,
		height: float, level := 1) -> Node3D:
	var contour: Dictionary = styles[CONTOUR]
	var finish: Dictionary = contour.get(UPPER_FLOOR_FINISH, {}) if level == 1 else {}
	return Rooms.make_upper_floor_slab("PlotFloor%d" % (level + 1), deck, rooms, finish,
		height, _contour_props_frame(contour.frame))


static func upper_floor_error(lot: Dictionary, styles: Dictionary, outline: PackedVector2Array, level := 1) -> String:
	var error := Layout.contour_error(outline, true, 0.05, CONTOUR_SAMPLE_LIMIT)
	if not error.is_empty(): return error.replace("Стены контура", "Края пола").replace("Стена должна", "Край пола должен")
	var base: Dictionary = styles[CONTOUR]
	var frame: Transform2D = base.frame
	if not Math.plot_encloses(lot, frame * outline):
		return "Пол третьего этажа выходит за пределы участка." if level == 2 else "Пол второго этажа выходит за пределы участка."
	var lower := contour_storey(base, level - 1)
	if lower.is_empty(): return "Сначала замкните стены нижнего этажа."
	var ground: PackedVector2Array = contour_geometry(lower).get("outline", PackedVector2Array())
	if level >= 2:
		if ground.is_empty() or not Geometry2D.clip_polygons(outline, ground).is_empty():
			return "Пол третьего этажа должен опираться на контур второго."
		return ""
	if Geometry2D.intersect_polygons(outline, ground).is_empty():
		return "Пол второго этажа должен примыкать к нижнему этажу."
	if Geometry2D.clip_polygons(outline, ground).is_empty(): return ""
	var supports: PackedVector2Array = styles.get(CONTOUR_ROOF, {}).get("canopy_supports", PackedVector2Array())
	for at in supports:
		if canopy_anchor_error(at, outline, ground).is_empty(): return ""
	return "Добавьте опору под частью пола, которая выходит за нижний этаж. Опоры доступны в уровне «Крыша»."


static func contour_floor_lift(styles: Dictionary) -> float:
	return float(styles[CONTOUR].get("foundation_height_m", Plot.FLOOR_TOP_M))


static func contour_roof_base(styles: Dictionary, floor_y: float) -> float:
	return floor_y + Plot.storey_elevation(styles, contour_wall_storeys(styles))


static func contour_roof_error(lot: Dictionary, styles: Dictionary, outline: PackedVector2Array, edited := false) -> String:
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	if contour_uses_rounded_roof(styles) and profile.get("form", Plot.ContourRoof.FLAT) == Plot.ContourRoof.HIPPED:
		return "Для крыши по скруглённым стенам выберите плоскую или двускатную форму."
	if edited or not profile.get("points", PackedVector2Array()).is_empty():
		var error := Layout.contour_error(outline, true, 0.25, Layout.CONTOUR_LIMIT * 2)
		if not error.is_empty(): return error.replace("Стены контура", "Стороны крыши").replace("Стена должна", "Сторона крыши должна")
	if profile.get("form", Plot.ContourRoof.FLAT) == Plot.ContourRoof.HIPPED and profile.get("shared_ridge", false) \
			and not Plot.ContourRoof.is_right_angled(outline):
		return "Для общего конька стороны крыши должны идти вдоль сетки."
	var base: Dictionary = styles[CONTOUR]
	if not Geometry2D.clip_polygons(_contour_top_points(styles), outline).is_empty():
		return "Закройте крышей весь контур верхних стен."
	var frame: Transform2D = base.frame
	if not Math.plot_encloses(lot, frame * outline): return "Край крыши выходит за пределы участка."
	var anchors: PackedVector2Array = profile.get("canopy_supports", PackedVector2Array())
	if not anchors.is_empty():
		var ground_outline: PackedVector2Array = contour_geometry(base).get("outline", PackedVector2Array())
		for anchor in anchors:
			var error := canopy_anchor_error(anchor, contour_support_cover(styles, anchor, outline), ground_outline)
			if not error.is_empty(): return error
	return ""


static func _support_under_upper_floor(styles: Dictionary, anchor: Vector2) -> bool:
	if not styles[CONTOUR].has(UPPER_FLOOR): return false
	var foot := Rect2(anchor - Vector2.ONE * CANOPY_FOOT_HALF_M, Vector2.ONE * 2.0 * CANOPY_FOOT_HALF_M)
	return Geometry2D.clip_polygons(Math.rectangle_points(foot), upper_floor_outline(styles)).is_empty()


static func contour_support_cover(styles: Dictionary, anchor: Vector2, roof: PackedVector2Array) -> PackedVector2Array:
	return upper_floor_outline(styles) if _support_under_upper_floor(styles, anchor) else roof


static func contour_support_top(styles: Dictionary, anchor: Vector2, floor_y: float) -> float:
	if _support_under_upper_floor(styles, anchor):
		return floor_y + Plot.storey_height(styles, 0) - Plot.FLOOR_TOP_M
	return contour_roof_base(styles, floor_y)


static func canopy_anchor_error(anchor: Vector2, roof: PackedVector2Array, house: PackedVector2Array) -> String:
	var foot := Rect2(anchor - Vector2.ONE * CANOPY_FOOT_HALF_M, Vector2.ONE * 2.0 * CANOPY_FOOT_HALF_M)
	if not Geometry2D.clip_polygons(Math.rectangle_points(foot), roof).is_empty():
		return "Опора должна целиком помещаться под крышей или полом второго этажа."
	if not Geometry2D.intersect_polygons(Math.rectangle_points(foot.grow(Plot.WALL_DEPTH_M * 0.5 + 0.03)), house).is_empty():
		return "Оставьте место между опорой навеса и стеной дома."
	return ""


func canopy_foot(frame: Transform2D, anchor: Vector2) -> Vector3:
	var foot := construction_floor(frame * anchor)
	if not foot.is_finite(): return Vector3.INF
	var low := foot.y
	var high := foot.y
	for corner in Math.rectangle_points(Rect2(anchor - Vector2.ONE * CANOPY_FOOT_HALF_M, Vector2.ONE * 2.0 * CANOPY_FOOT_HALF_M)):
		var at := construction_floor(frame * corner)
		if not at.is_finite(): return Vector3.INF
		low = minf(low, at.y)
		high = maxf(high, at.y)
	if high - low > 0.25: return Vector3.INF
	foot.y = low - 0.01
	return foot


func make_canopy_supports(styles: Dictionary, floor_y: float) -> Dictionary:
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	var anchors: PackedVector2Array = profile.get("canopy_supports", PackedVector2Array())
	if anchors.is_empty(): return {}
	var frame: Transform2D = styles[CONTOUR].frame
	var origin_at := _plot_point_to_props(frame.origin)
	var side := _plot_point_to_props(frame * Vector2.RIGHT) - origin_at
	var forward := _plot_point_to_props(frame * Vector2.DOWN) - origin_at
	var feet := PackedFloat32Array()
	var tops := PackedFloat32Array()
	for i in anchors.size():
		for j in i:
			if anchors[i].distance_to(anchors[j]) < 0.70:
				return {"error": "Оставьте не меньше 0,7 м между опорами навеса."}
		var foot := canopy_foot(frame, anchors[i])
		if not foot.is_finite():
			return {"error": "Опоре навеса нужна сухая площадка без резкого перепада."}
		var below := contour_support_top(styles, anchors[i], floor_y)
		if below - foot.y < 2.2:
			return {"error": "Под опорой нужна высота от 2,2 м."}
		feet.append(foot.y)
		tops.append(below)
	var body := StaticBody3D.new()
	body.name = CANOPY_SUPPORTS
	body.transform = Transform3D(Basis(Vector3(side.x, 0, side.y), Vector3.UP, Vector3(forward.x, 0, forward.y)),
		Vector3(origin_at.x, 0.0, origin_at.y))
	var stone := Plot.wall_finish(Color("a48c71"), 0, 1.0)
	var timber := Plot.wall_finish(Color("744c33"), 0, 1.0)
	for i in anchors.size():
		var point := anchors[i]
		var tag := "Post%d" % (i + 1)
		if profile.get("canopy_stone", false):
			Plot.add_column(body, tag, point, feet[i], tops[i], stone, 1.0)
		else:
			Plot.add_wall_box(body, tag + "Foot", Vector3(point.x - 0.20, feet[i], point.y - 0.20),
				Vector3(point.x + 0.20, feet[i] + 0.19, point.y + 0.20), stone, 1.0)
			Plot.add_wall_box(body, tag, Vector3(point.x - 0.14, feet[i] + 0.19, point.y - 0.14),
				Vector3(point.x + 0.14, tops[i], point.y + 0.14), timber, 1.0)
	return {"node": body}


static func contour_roof_texture(styles: Dictionary) -> int:
	return clampi(int(styles.get("roof_texture", ROOF_TEXTURES.size() - 1)), 0, ROOF_TEXTURES.size() - 1)


static func contour_roof_uses_fixed_details(styles: Dictionary, form: int) -> bool:
	return form == Plot.ContourRoof.GABLE and (bool(styles.get("chimney", false))
		or bool(styles.get("gable_window", false)) or int(styles.get("dormer", 0)) > 0
		or int(styles.get("roof_eave_profile", 0)) > 0 or int(styles.get("roof_ridge", 0)) > 0)


static func _contour_slope_settings(outline: PackedVector2Array, profile: Dictionary, form: int) -> Dictionary:
	var pitch := tan(deg_to_rad(clampf(float(profile.get("pitch_deg", 35.0)), 15.0, 70.0)))
	var rise := clampf(float(profile.get("rise_m", 0.0)), 0.0, CONTOUR_ROOF_MAX_RISE_M)
	var cut := clampf(float(profile.get("cut_m", 0.0)), 0.0, CONTOUR_ROOF_MAX_RISE_M)
	var shared: bool = form == Plot.ContourRoof.HIPPED and profile.get("shared_ridge", false)
	if shared and rise <= 0.0:
		var standard := Plot.ContourRoof.plan(outline, form, false)
		rise = minf(CONTOUR_ROOF_MAX_RISE_M, Plot.ContourRoof.peak_run(standard.faces) * pitch)
	return {"pitch": pitch, "rise": rise, "cut": cut if cut > 0.0 else INF, "shared": shared}


func contour_dormer_target(body: Node3D) -> Dictionary:
	var roof := body.get_node_or_null("PlotRoof") as Node3D
	var styles: Dictionary = body.get_meta(STYLES)
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	var form := int(profile.get("form", Plot.ContourRoof.FLAT))
	if roof == null or form == Plot.ContourRoof.FLAT:
		return {"error": "Выбери крышу со скатами."}
	if contour_roof_uses_fixed_details(styles, form):
		return {"error": "Сейчас у крыши включены готовые детали. Их можно снять в «Деталях крыши», чтобы выбрать место окна по скату."}
	var outline := contour_roof_outline(styles)
	var settings := _contour_slope_settings(outline, profile, form)
	var surface := Plot.ContourRoof.slopes(outline, form, profile.get("across_x", false),
		settings.pitch, settings.rise, settings.cut, settings.shared)
	if surface.is_empty(): return {"error": "У этой крыши нет ската для окна."}
	surface["roof"] = roof
	surface["frame"] = _contour_props_frame(styles[CONTOUR].frame)
	surface["eave"] = contour_roof_base(styles, props.to_local(body.global_position).y) \
		+ float(profile.get("eave_height_m", CONTOUR_ROOF_THICKNESS))
	surface["cut"] = settings.cut
	return surface


static func pick_contour_dormer(target: Dictionary, eye: Vector3, direction: Vector3, far: float) -> Dictionary:
	var roof: Node3D = target.roof
	var frame: Transform2D = target.frame
	var inverse := frame.affine_inverse()
	var local := roof.to_local(eye)
	var local_direction := roof.to_local(eye + direction) - local
	var at := inverse * Vector2(local.x, local.z)
	var step := inverse.basis_xform(Vector2(local_direction.x, local_direction.z))
	var layout := Plot.ContourRoof.pick_dormer(target, Vector3(at.x, local.y, at.y),
		Vector3(step.x, local_direction.y, step.y), far)
	if layout.is_empty(): return {}
	var world_at := func(point: Vector2) -> Vector3:
		var props_at := frame * point
		var elevation: float = target.eave + Plot.ContourRoof.height(layout.plane, point) * target.pitch
		return roof.to_global(Vector3(props_at.x, elevation, props_at.y))
	if layout.has("blocked"): return {"blocked": world_at.call(layout.blocked)}
	var outline := PackedVector3Array()
	for point in Plot.ContourRoof.dormer_outline(layout):
		outline.append(world_at.call(point))
	return {"center": layout.center, "points": outline}


func make_contour_roof(lot: Dictionary, styles: Dictionary, floor_y: float) -> Dictionary:
	var outline := contour_roof_outline(styles)
	if outline.is_empty(): return {"error": "Для этого контура не получается собрать свес крыши."}
	var error := contour_roof_error(lot, styles, outline)
	if not error.is_empty(): return {"error": error}
	var frame: Transform2D = styles[CONTOUR].frame
	var bottom := contour_roof_base(styles, floor_y)
	var profile: Dictionary = styles.get(CONTOUR_ROOF, {})
	var form := clampi(int(profile.get("form", Plot.ContourRoof.FLAT)), Plot.ContourRoof.FLAT, Plot.ContourRoof.HIPPED)
	var top := bottom + float(profile.get("eave_height_m", CONTOUR_ROOF_THICKNESS))
	if form == Plot.ContourRoof.FLAT:
		top = bottom + float(profile.get("deck_height_m", CONTOUR_ROOF_THICKNESS))
	var color: Color = ROOF_COLORS[roof_color_index(styles)]
	var dormer: Vector2 = profile.get("dormer_at", Vector2.INF)
	var detailed_gable := contour_roof_uses_fixed_details(styles, form)
	if dormer.is_finite() and (form == Plot.ContourRoof.FLAT or detailed_gable):
		return {"error": "Сначала убери слуховое окно с крыши."}
	if profile.get(ROOF_LANDING, false):
		var spiral: Dictionary = styles[CONTOUR].get(TOWER_SPIRAL, {})
		if form != Plot.ContourRoof.FLAT or spiral.is_empty():
			return {"error": "Для выхода на крышу нужны плоская кровля и винтовая лестница."}
		return _make_roof_landing(outline, _contour_props_frame(frame), bottom, top, color, spiral,
			int(profile.get(ROOF_LANDING_EDGE, Plot.RAIL_METAL)), profile.get(ROOF_RAMPART_PORTS, []))
	if detailed_gable:
		return _contour_roof_with_openings(styles, outline, bottom, color)
	var points := PackedVector2Array()
	# The pitched cover owns its overhang. The ceiling slab stops inside the walls.
	var ceiling_outline := _contour_top_points(styles) if form == Plot.ContourRoof.GABLE else outline
	for point in ceiling_outline: points.append(_plot_point_to_props(frame * point))
	var roof := Plot.make_polygon_slab("PlotRoof", points, bottom, top, Plot.wall_finish(color, 0, 1.0)) as StaticBody3D
	if roof == null: return {"error": "Не удалось собрать крышу по этому контуру."}
	if form != Plot.ContourRoof.FLAT:
		var to_props := _contour_props_frame(frame)
		var slope := _contour_slope_settings(outline, profile, form)
		var texture: int = ROOF_TEXTURES[contour_roof_texture(styles)]
		var finish := Plot.wall_finish(Color.WHITE.lerp(color, 0.65) if texture > 0 else color, texture, 1.0)
		finish.uv1_triplanar = false
		finish.uv1_world_triplanar = false
		var style := house_settings(styles)
		var gable := {"wall": style.wall_color, "finish": style.get("wall_finish", 0), "timber": style.timber_color}
		var fascia_color: Color = style.roof_detail_colors.get("eave_color", color.darkened(0.18))
		if form == Plot.ContourRoof.GABLE:
			gable.merge({"outline": _contour_top_points(styles), "base": bottom,
				"trim": style.gable_timbers, "braces": bool(styles.get("braces", true))})
			gable.merge(style.roof_detail_colors, true)
		if not Plot.add_contour_roof_slopes(roof, outline, to_props, top, slope.pitch, form, profile.get("across_x", false),
				finish, Plot.wall_finish(fascia_color, 0, 1.0), slope.rise, slope.cut, slope.shared, gable, dormer):
			roof.free()
			if dormer.is_finite(): return {"error": "Слуховому окну нужно целиком помещаться на одном скате. Сними окно перед этой правкой крыши."}
			if slope.shared: return {"error": "На этом контуре коньки крыльев не образуют одну линию. Поправьте контур или выберите обычную кровлю."}
			return {"error": "Скаты этого контура не сошлись. Проверьте углы и короткие стороны крыши."}
		var covering: String = Plot.WALL_FINISHES[texture].get("roof_edge", "")
		if not covering.is_empty():
			var valley := Plot.wall_finish(Color("585751"), 0, 1.0)
			valley.metallic = 0.55
			valley.roughness = 0.62
			Plot.RoofCovering.apply(roof.get_node("Slopes"), finish, covering, 1.0, false, true, valley)
		_apply_contour_roof_assets(roof.get_node("Slopes"), profile, texture)
		if form == Plot.ContourRoof.HIPPED and int(styles.get("roof_eave_profile", 0)) > 0:
			var rectangle := rectangular_contour_bounds(outline)
			if not rectangle.has_area():
				roof.free()
				return {"error": "Выбранный профиль карниза рассчитан на прямоугольную крышу."}
			var trim := StaticBody3D.new()
			trim.name = "Карниз"
			var corner := to_props * rectangle.position
			trim.position = Vector3(corner.x, top - Plot.ROOF_EAVE, corner.y)
			trim.rotation.y = -to_props.get_rotation()
			roof.add_child(trim)
			Plot.add_eave_profile(trim, Rect2(Vector2.ZERO, rectangle.size), 0.0, Plot.ROOF_EAVE + 0.0625,
				int(styles.roof_eave_profile), Plot.wall_material(fascia_color), 1.0)
	elif profile.get("parapet_height_m", 0.0) > 0.0:
		var rect := rectangular_contour_bounds(outline)
		if not rect.has_area():
			roof.free()
			return {"error": "Каменный парапет рассчитан на прямоугольный контур крыши."}
		var axes := _contour_props_frame(frame)
		var corner := axes * rect.position
		var wall := StaticBody3D.new()
		wall.name = "Парапет"
		wall.position = Vector3(corner.x, top - 0.125, corner.y)
		wall.rotation.y = -axes.get_rotation()
		roof.add_child(wall)
		var finish := house_settings(styles)
		var material := Plot.wall_material(finish.roof_detail_colors.get("eave_color", finish.timber_color))
		Plot.add_roof_parapet(wall, Rect2(Vector2.ZERO, rect.size), float(profile.parapet_height_m), material, 1.0)
	elif profile.get("guardrail", false) and contour_uses_rounded_roof(styles):
		var rail_path := points.duplicate()
		rail_path.append(rail_path[0])
		Plot.add_rounded_railing(roof, rail_path, top)
	elif profile.get("guardrail", false):
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			var rail := Plot.make_railing(Vector3(a.x, top, a.y), Vector3(b.x, top, b.y),
				top - Plot.BALCONY_TOP, 1.0, Plot.RAIL_METAL, 0.25)
			if rail == null:
				roof.free()
				return {"error": "У ограждения крыши слишком короткая или длинная сторона."}
			roof.add_child(rail, true)
	return {"node": roof}


static func _make_roof_landing(outline: PackedVector2Array, frame: Transform2D, bottom: float,
		top: float, color: Color, spiral: Dictionary, edge_style: int, ports: Array) -> Dictionary:
	var shaft := Rooms.TowerStair.opening(spiral)
	if not Geometry2D.clip_polygons(shaft, outline).is_empty():
		return {"error": "Проём винтовой лестницы должен целиком помещаться на крыше."}
	var crenel := edge_style == Plot.RAIL_CRENEL
	var inner := PackedVector2Array()
	if crenel:
		inner = Plot.inset_parapet_outline(outline)
		# Reserve a walkable strip inside the parapet, measured from the stair guard.
		var clearance := Geometry2D.offset_polygon(shaft, 0.75, Geometry2D.JOIN_ROUND)
		if inner.is_empty() or clearance.size() != 1 or not Geometry2D.clip_polygons(clearance[0], inner).is_empty():
			return {"error": "Для зубчатого парапета нужно больше места между краем крыши и лестницей."}
	var openings: Array[Vector2] = []
	for port: Dictionary in ports:
		var span := _roof_port_span(outline, spiral.center, port.direction, port.width)
		if not span.is_finite(): return {"error": "Выход крепостной стены не помещается по краю крыши."}
		openings.append(span)
	openings.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	for i in openings.size():
		var next := openings[(i + 1) % openings.size()].x + (outline.size() if i == openings.size() - 1 else 0)
		if next - openings[i].y < 0.01:
			return {"error": "Выходы крепостных стен на крышу перекрываются."}
	var roof := Node3D.new()
	roof.name = "PlotRoof"
	var material := Plot.wall_finish(color, 0, 1.0)
	for part in Rooms.TowerStair.floor_parts(outline, spiral):
		var slab := Plot.make_polygon_slab("Настил", frame * part, bottom, top, material)
		if slab == null:
			roof.free()
			return {"error": "Не удалось собрать настил вокруг выхода на крышу."}
		roof.add_child(slab, true)
	if openings.is_empty():
		var perimeter := frame * outline
		if crenel: Plot.add_perimeter_parapet(roof, perimeter, frame * inner, top)
		else:
			perimeter.append(perimeter[0])
			Plot.add_rounded_railing(roof, perimeter, top)
	for i in openings.size():
		var next := openings[(i + 1) % openings.size()].x + (outline.size() if i == openings.size() - 1 else 0)
		var outer_run := frame * _roof_edge_run(outline, openings[i].y, next)
		if crenel:
			Plot.add_perimeter_parapet(roof, outer_run, frame * _roof_edge_run(inner, openings[i].y, next), top, false)
		else:
			Plot.add_rounded_railing(roof, outer_run, top)
	Plot.add_rounded_railing(roof, frame * Rooms.TowerStair.landing_edge(spiral), top)
	return {"node": roof}


static func _roof_edge_run(outline: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var first := floori(from)
	var last := floori(to)
	var count := outline.size()
	var result := PackedVector2Array([outline[first % count].lerp(outline[(first + 1) % count], from - first)])
	for station in range(first + 1, ceili(to)):
		result.append(outline[station % count])
	result.append(outline[last % count].lerp(outline[(last + 1) % count], to - last))
	return result


static func _roof_rim_hit(outline: PackedVector2Array, origin: Vector2, direction: Vector2) -> Dictionary:
	var best := -INF
	var result := {}
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var hit: Variant = Geometry2D.segment_intersects_segment(origin, origin + direction * 64.0, a, b)
		if hit is Vector2 and (hit - origin).dot(direction) > best:
			best = (hit - origin).dot(direction)
			result = {"point": hit, "station": float(i) + a.distance_to(hit) / a.distance_to(b)}
	return result


static func _roof_port_span(outline: PackedVector2Array, center: Vector2, direction: Vector2, width: float) -> Vector2:
	var offset := direction.orthogonal() * (width * 0.5 - Plot.CRENEL_WIDTH_M)
	var a := _roof_rim_hit(outline, center - offset, direction)
	var b := _roof_rim_hit(outline, center + offset, direction)
	var middle := _roof_rim_hit(outline, center, direction)
	if a.is_empty() or b.is_empty() or middle.is_empty(): return Vector2.INF
	var span := Vector2(minf(a.station, b.station), maxf(a.station, b.station))
	return span if middle.station >= span.x and middle.station <= span.y else Vector2(span.y, span.x + outline.size())


func _contour_props_frame(frame: Transform2D) -> Transform2D:
	var anchor := _plot_point_to_props(frame.origin)
	return Transform2D(_plot_point_to_props(frame * Vector2.RIGHT) - anchor,
		_plot_point_to_props(frame * Vector2.DOWN) - anchor, anchor)


func _contour_roof_with_openings(styles: Dictionary, outline: PackedVector2Array, bottom: float, color: Color) -> Dictionary:
	var profile: Dictionary = styles[CONTOUR_ROOF]
	var walls := rectangular_contour_bounds(_contour_top_points(styles))
	var cover := rectangular_contour_bounds(outline)
	if not walls.has_area() or not cover.has_area() or not walls.get_center().is_equal_approx(cover.get_center()) \
			or float(profile.get("cut_m", 0.0)) > 0.0:
		return {"error": "Для этих деталей нужны прямоугольные скаты с одинаковыми свесами с противоположных сторон, без среза конька."}
	var eaves := (cover.size - walls.size) * 0.5
	var size := walls.size
	var direction := _contour_props_frame(styles[CONTOUR].frame)
	var anchor := direction * walls.position
	var turn := direction.get_rotation()
	if not profile.get("across_x", false):
		anchor = direction * Vector2(walls.end.x, walls.position.y)
		turn += PI * 0.5
		size = Vector2(size.y, size.x)
		eaves = Vector2(eaves.y, eaves.x)
	var slope_run := size.x * 0.5 + eaves.x
	var rise := float(profile.get("rise_m", slope_run * tan(deg_to_rad(float(profile.get("pitch_deg", 35.0))))))
	var height := rise + Plot.ROOF_EAVE
	if height < 1.0 and (bool(styles.get("gable_window", false)) or int(styles.get("dormer", 0)) > 0):
		return {"error": "Для слухового окна или окна во фронтоне нужна крыша высотой от 1 м."}
	var settings := house_settings(styles)
	var gable := {"wall": settings.wall_color, "timber": settings.timber_color, "trim": settings.gable_timbers,
		"thickness": float(profile.get("slab_thickness_m", Plot.GABLE_SLAB_THICKNESS)), "braces": bool(styles.get("braces", true))}
	gable.merge(settings.roof_detail_colors, true)
	for key in ["chimney", "chimney_cap", "gable_window", "dormer", "roof_eave_profile"]:
		if styles.has(key): gable[key] = styles[key]
	var roof := Plot.make_roof(size, Layout.ROOF_GABLE, height, color, 1.0, {}, gable, Plot.ROOF_OVERHANG, false, eaves)
	if roof == null: return {"error": "Не удалось построить скаты с выбранными деталями."}
	roof.position = Vector3(anchor.x, bottom, anchor.y)
	roof.rotation.y = -turn
	var texture: int = ROOF_TEXTURES[contour_roof_texture(styles)]
	if texture > 0:
		Plot.set_initial_finish(roof, Plot.wall_finish(Color.WHITE.lerp(color, 0.65), texture, 1.0))
	_apply_contour_roof_assets(roof.get_node("Roof/Slopes"), profile, texture)
	return {"node": roof}


func _apply_contour_roof_assets(slopes: MeshInstance3D, profile: Dictionary, texture: int) -> void:
	var details := {}
	for kind in Plot.RoofCovering.DETAIL_NODES:
		var path: String = profile.get(kind + "_asset", "")
		if path.is_empty(): continue
		var detail := SceneAssets.roof_detail(path, "roof_eave" if kind == "eave" else "roof_ridge")
		if not detail.is_empty(): details[kind] = detail
	var has_tiles := not String(Plot.WALL_FINISHES[texture].get("roof_edge", "")).is_empty()
	var cap_lift := Plot.RoofCovering.RIDGE_RISE_M - Plot.RoofCovering.RIDGE_DROP_M if has_tiles else 0.0
	Plot.RoofCovering.apply_roof_details(slopes, details, cap_lift)


func _make_contour_house(lot: Dictionary, road: Dictionary, styles: Dictionary, existing: Node3D,
		remap := {}, removed: Array[StringName] = [], remap_level := 0, saved_floor := NAN) -> Dictionary:
	var contour: Dictionary = styles[CONTOUR]
	var base := _validate_contour_geometry(contour)
	if base.has("error"): return base
	var points: PackedVector2Array = base.outline
	var upper_levels: Array[Dictionary] = []
	for level in range(1, contour_storeys(styles)):
		var walls := contour_storey(contour, level)
		var explicit := level >= 2 or contour.has(UPPER_FLOOR)
		var deck_outline := upper_floor_outline(styles, level) if explicit else points
		if explicit:
			var deck_error := upper_floor_error(lot, styles, deck_outline, level)
			if not deck_error.is_empty(): return {"error": deck_error}
		var geometry := {}
		if not walls.is_empty():
			geometry = _validate_contour_geometry(walls)
			if geometry.has("error"): return geometry
			if not Geometry2D.clip_polygons(geometry.outline, deck_outline).is_empty():
				return {"error": "Стены этажа должны опираться на его пол."}
		upper_levels.append({"walls": walls, "geometry": geometry, "deck": deck_outline,
			"rounded_deck": not explicit and not base.corners.is_empty()})
	var error := ""
	var frame: Transform2D = contour.frame
	var footprint: PackedVector2Array = frame * points
	if not Math.plot_encloses(lot, footprint): return {"error": "Контур первого этажа выходит за пределы участка."}
	var wing := _contour_wing_layout(styles)
	if wing.has("error"): return wing
	if not wing.is_empty():
		if not Math.plot_encloses(lot, wing.cover): return {"error": "Свес крыши крыла выходит за пределы участка."}
		var joined := Geometry2D.merge_polygons(footprint, wing.footprint)
		if joined.size() != 1: return {"error": "Крыло должно примыкать к стене корпуса."}
		footprint = joined[0]
	for outline in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(outline, footprint).is_empty():
			return {"error": "Контур заходит на стену или ограду участка."}
	var support := _contour_foundation(footprint)
	if support.is_empty(): return {"error": "Для дома нужна сухая площадка с перепадом до 1 м."}
	var floor_y: float = support.high + contour_floor_lift(styles)
	if is_finite(saved_floor):
		if float(support.high) > saved_floor - 0.02:
			return {"error": "Земля под новой стеной выше существующего пола."}
		floor_y = saved_floor
	var phase := int(styles.get(HOUSE_PHASE, HousePhase.ROOF))
	var roof: Node3D
	if phase == HousePhase.ROOF and not roof_waits_for_upper_walls(styles):
		var roof_result := make_contour_roof(lot, styles, floor_y)
		if roof_result.has("error"): return roof_result
		roof = roof_result.node
	var height := Plot.storey_height(styles, 0)
	var plane := func(point: Vector2) -> Vector3:
		var world := frame * point + origin
		var at := props.to_local(Vector3(world.x, 0.0, world.y))
		at.y = floor_y
		return at
	var floor_points := PackedVector2Array()
	for point in points:
		var at: Vector3 = plane.call(point)
		floor_points.append(Vector2(at.x, at.z))
	var house := Node3D.new()
	house.name = "ДомПоКонтуру"
	house.set_meta(HOUSE, lot.id)
	house.set_meta(STYLES, styles.duplicate(true))
	var finish: Dictionary = house_settings(styles).editable_finish
	var floor := Plot.make_polygon_slab("PlotFloor", floor_points, support.low - 0.12 - floor_y, 0.0,
		Plot.wall_finish(finish.get("plinth_color", Color("b9ac92")), int(finish.get("plinth_finish", 0)), 1.0))
	if floor == null:
		house.free()
		if roof != null: roof.free()
		return {"error": "Не удалось собрать перекрытия по этому контуру."}
	house.add_child(floor)
	floor.position.y = floor_y
	if phase == HousePhase.FLOOR: return {"node": house}
	if roof != null: house.add_child(roof)
	var canopy := make_canopy_supports(styles, floor_y)
	if canopy.has("error"):
		house.free()
		return canopy
	if canopy.has("node"): house.add_child(canopy.node)
	error = _build_contour_walls(house, existing, contour, base.corners, plane, floor_y, height, 0, remap if remap_level == 0 else {})
	for i in upper_levels.size():
		if not error.is_empty(): break
		var level := i + 1
		var upper := upper_levels[i]
		var upper_floor_y := floor_y + Plot.storey_elevation(styles, level)
		var upper_height := Plot.storey_height(styles, level)
		var upper_outline := PackedVector2Array()
		for point: Vector2 in upper.geometry.get("outline", PackedVector2Array()):
			upper_outline.append(_plot_point_to_props(frame * point))
		var deck_points := PackedVector2Array()
		for point: Vector2 in upper.deck: deck_points.append(_plot_point_to_props(frame * point))
		var deck := make_upper_floor_slab(styles, deck_points, upper_outline, upper_floor_y, level)
		if deck == null:
			error = "Не удалось собрать перекрытие этажа."
		else:
			deck.set_meta(Plot.LEVEL_META, level)
			deck.set_meta(CONTOUR_DECK, {"floor": deck_points, "upper": upper_outline})
			house.add_child(deck)
			_add_contour_terrace_rails(deck, deck_points, upper_outline, upper_floor_y, upper.rounded_deck)
			if not upper.walls.is_empty():
				var upper_plane := func(point: Vector2) -> Vector3:
					var at: Vector3 = plane.call(point)
					at.y = upper_floor_y
					return at
				error = _build_contour_walls(house, existing, upper.walls, upper.geometry.corners, upper_plane,
					upper_floor_y, upper_height, level, remap if remap_level == level else {})
				if error.is_empty():
					_add_contour_facade_trim(house, styles, upper.walls, upper.geometry, plane, upper_floor_y, upper_height, level)
	if not error.is_empty():
		house.free()
		return {"error": error}
	_add_contour_facade_trim(house, styles, contour, base, plane, floor_y, height, 0)
	if not wing.is_empty():
		error = _append_house_wing(house, existing, wing.settings, wing.pose,
			func(point: Vector2): return plane.call(frame.affine_inverse() * point), float(support.low), floor_y)
		if not error.is_empty():
			house.free()
			return {"error": error}
	if existing != null:
		var previous: Dictionary = existing.get_meta(STYLES, {}).get(CONTOUR, {})
		var movement := Transform3D.IDENTITY
		if not previous.is_empty():
			var before := _contour_props_frame(previous.frame)
			var after := _contour_props_frame(frame)
			var delta := after * before.affine_inverse()
			var old_floor := existing.get_node_or_null("PlotFloor") as Node3D
			if old_floor != null or is_finite(saved_floor):
				var before_y := existing.position.y if is_finite(saved_floor) else (existing.transform * old_floor.position).y
				var y := floor_y - before_y
				var basis := Basis(Vector3(delta.x.x, 0.0, delta.x.y), Vector3.UP, Vector3(delta.y.x, 0.0, delta.y.y))
				movement = Transform3D(basis, Vector3(delta.origin.x, y, delta.origin.y)) * existing.transform
		error = _inherit_house_details(existing, house, movement, removed)
		if not error.is_empty():
			house.free()
			return {"error": error}
	error = _inherit_yard_walls(lot, existing, house)
	if not error.is_empty():
		house.free()
		return {"error": error}
	error = _rebuild_round_parts(lot, house, existing)
	if not error.is_empty():
		house.free()
		return {"error": error}
	if (not road.is_empty() or lot.get("free_placement", false)) and entrance_wall(house) != null:
		var approach: Node3D
		if is_finite(saved_floor):
			approach = _keep_room_entrance_approach(existing, house, footprint)
		if approach == null: approach = build_approach(house, road, lot)
		if approach == null:
			house.free()
			return {"error": "К двери не получается провести сухой подход."}
		house.add_child(approach)
	var apron_outline := PackedVector2Array()
	for point in footprint: apron_outline.append(_plot_point_to_props(point))
	var apron := make_house_apron(house, lot, apron_outline, floor_y)
	if apron != null: house.add_child(apron)
	var result := _finish_house_balconies(lot, house, existing)
	if result.has("error") or upper_levels.is_empty(): return result
	for wall in house.get_children():
		if wall.get_meta(Plot.LEVEL_META, 0) <= 0 or Plot.placed_opening_kind(wall) != Plot.WALL_DOOR: continue
		var opening := Plot.placed_opening_options(wall, 1.0)
		var balcony := house_balcony(house, wall.name)
		if contour_terrace_fits(wall, opening) or (balcony != null and balcony_door_fits(wall, balcony.get_meta(BALCONY), opening)):
			continue
		house.free()
		return {"error": "Правка убирает настил перед дверью. Сначала перенесите дверь."}
	return result


func _keep_room_entrance_approach(old: Node3D, house: Node3D, footprint: PackedVector2Array) -> Node3D:
	var previous := old.get_node_or_null("Подход") as Node3D
	if previous == null or not entrance_frame(old).is_equal_approx(entrance_frame(house)): return null
	var path: PackedVector2Array = previous.get_meta("walk_points_m", PackedVector2Array())
	if path.size() < 2: return null
	var contour: Dictionary = old.get_meta(STYLES)[CONTOUR]
	var frame: Transform2D = contour.frame
	for addition in Geometry2D.clip_polygons(footprint, frame * contour.points):
		if _wall_blocks_path(addition, path): return null
	var approach := previous.duplicate() as Node3D
	approach.transform = old.transform * approach.transform
	return approach


func move_room_house_wall(lot: Dictionary, road: Dictionary, old: Node3D, edge: int, offset: float,
		section_only := false) -> Dictionary:
	var styles: Dictionary = old.get_meta(STYLES).duplicate(true)
	var contour: Dictionary = styles[CONTOUR]
	var move := Rooms.slide_shell_wall(contour.points, edge, offset, section_only)
	if move.has("error"): return move
	var upper: Dictionary = contour.get(UPPER_CONTOUR, {})
	if float(contour.get("corner_radius", 0.0)) > 0.0 or float(upper.get("corner_radius", 0.0)) > 0.0:
		return {"error": "Для сдвига с комнатами выберите фасад с прямыми углами."}
	var independent_upper := not shared_room_layout(styles).is_empty()
	contour.points = move.points
	if not upper.is_empty() and not independent_upper:
		var points: PackedVector2Array = upper.points
		for i in points.size(): points[i] = Rooms._remap_shell_point(points[i], move)
		upper.points = points
	var upper_layout := shared_room_layout(styles)
	var frame := _contour_props_frame(contour.frame)
	var to_room := old.transform.affine_inverse()
	var local_point := func(point: Vector2) -> Vector2:
		var at := frame * point
		var local := to_room * Vector3(at.x, old.position.y, at.y)
		return Vector2(local.x, local.z)
	var shell := PackedVector2Array()
	for point in contour.points: shell.append(local_point.call(point))
	var local_move := {}
	for key in ["a", "b", "first", "last"]: local_move[key] = local_point.call(move[key])
	var plan := Rooms.reshape_shell_rooms(Rooms.read(old), local_move, shell, upper_layout)
	if plan.has("error"): return plan
	var rooms: Array = plan.rooms
	if styles.get(HOUSE_PHASE, -1) == HousePhase.FLOOR:
		var floor := _make_contour_house(lot, road, styles, old, {}, [], 0, old.position.y)
		if floor.has("error"): return floor
		var slab := floor.node as Node3D
		var result := with_shared_interior(slab, old, rooms)
		slab.free()
		return result
	var stair := Rooms.read_stair(old)
	var basement := Rooms.read_basement(old)
	var storeys: PackedFloat32Array = old.get_meta(Rooms.SHELL_STOREYS_META, PackedFloat32Array())
	var stairs := Rooms.stair_profiles(rooms, stair, basement, storeys)
	if stairs.has("error"): return stairs
	var room_depth := float(basement.get("depth", Rooms.STOREY_HEIGHT))
	for issue in [Rooms.window_layout_error(rooms, room_depth, storeys), Rooms.wall_items_error(rooms, room_depth),
			Rooms.balcony_exit_error(rooms, stairs), Rooms.basement_exit_error(rooms, stairs)]:
		if not String(issue).is_empty(): return {"error": issue}
	var cut := _basement_after_wall_slide(old, rooms, shell)
	if cut.has("error"): return cut
	# Read the original grade for foundation sizing without writing Terrain3D.
	restored_basement_ground = cut.get("before", {})
	var built := _make_contour_house(lot, road, styles, old, {}, [], 0, old.position.y)
	restored_basement_ground = {}
	if built.has("error"): return built
	var house: Node3D = built.node
	var entry := to_room * entrance_frame(house)
	var inside := entry.origin - entry.basis.z * 0.45
	var point := Vector2(inside.x, inside.z)
	var has_entry := entrance_wall(house) != null
	var blocked_entry := Rooms.all_stair_profiles(stairs).any(func(profile: Dictionary):
		if profile.level == 0: return Geometry2D.is_point_in_polygon(point, profile.bottom)
		return profile.level == Rooms.BASEMENT and Geometry2D.is_point_in_polygon(point, profile.top))
	if (not has_entry and not styles.has(HOUSE_PHASE)) or (has_entry and (Rooms.room_at(rooms, point) < 0 or blocked_entry)):
		house.free()
		return {"error": "Перед входной дверью должно остаться свободное место внутри комнаты."}
	var room_nodes := Rooms.build(rooms, stair, basement, shell, storeys, upper_layout, not house.has_node("PlotRoof"))
	if room_nodes == null:
		house.free()
		return {"error": "Не удалось перестроить перекрытия и перегородки комнат."}
	var hatch_error := Rooms.keep_basement_hatches(old.get_node_or_null(NodePath(Rooms.NAME)), room_nodes, rooms)
	if not hatch_error.is_empty():
		room_nodes.free()
		house.free()
		return {"error": hatch_error}
	var slab := house.get_node("PlotFloor") as Node3D
	var floor_mesh := slab.get_node("Surface") as MeshInstance3D
	var low := (slab.transform * floor_mesh.get_aabb()).position.y + 0.12
	slab.free()
	_replace_room_deck(house, upper_layout)
	house.transform = old.transform
	for child in house.get_children():
		if child is Node3D: child.transform = to_room * child.transform
	house.set_meta(Rooms.SHELL_META, shell)
	if has_entry: house.set_meta(Rooms.SHELL_ENTRY_META, point)
	var previous_floor := old.get_node_or_null("PlotFloor") as Node3D
	if not cut.is_empty():
		house.set_meta(BasementGround.CELLS_META, cut.next)
		if previous_floor == null:
			var rim := house.get_node_or_null("Цоколь")
			if rim != null: rim.free()
			previous_floor = old.get_node_or_null("Цоколь") as Node3D
	var holes := Rooms.stair_holes(stairs, Rooms.BASEMENT)
	var floor_hole := holes[0] if not holes.is_empty() else Rect2()
	var foundation := _moved_house_foundation(house, previous_floor, low, floor_hole)
	if foundation == null:
		room_nodes.free()
		house.free()
		return {"error": "Не удалось подвести цоколь к новой границе комнаты."}
	house.add_child(foundation)
	close_house_plinth_joint(house)
	house.add_child(room_nodes)
	var roof := house.get_node_or_null("PlotRoof") as Node3D
	var chimney := Rooms.flues(rooms, roof, stairs, room_depth, storeys, Rooms.flue_facade_openings(house))
	if chimney.has("error"):
		house.free()
		return chimney
	if chimney.node != null:
		house.add_child(chimney.node)
		for detail in Rooms.decorative_chimney(roof): detail.visible = false
	var previous := old.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	var cutaway := previous.duplicate() as EmberCutawayVolume if previous != null else EmberCutawayVolume.new()
	cutaway.name = "ВнутриДома"
	cutaway.collision_layer = 0
	cutaway.collision_mask = 2
	cutaway.monitorable = false
	for child in cutaway.get_children():
		if child is CollisionShape3D or child is CollisionPolygon3D: child.free()
	house.add_child(cutaway)
	_add_shell_room_sensors(cutaway, shell, int(house.get_meta(Rooms.SHELL_FLOORS_META, 1)), room_depth, storeys, upper_layout)
	var cover := room_cover_paths(house.get_node_or_null("PlotRoof"), cutaway, room_nodes)
	cutaway.roof_path = cover.roof_path
	cutaway.ceiling_paths = cover.ceiling_paths
	return _complete_compound(lot, {"node": house})


func _basement_after_wall_slide(house: Node3D, rooms: Array, shell: PackedVector2Array) -> Dictionary:
	var outlines: Array[PackedVector2Array] = []
	for room: Dictionary in rooms:
		if int(room.get("level", 0)) >= 0: continue
		var outline := Rooms.outline(room)
		if not Geometry2D.clip_polygons(outline, shell).is_empty():
			return {"error": "Новая наружная стена оставит часть подвала за пределами дома."}
		outlines.append(outline)
	if outlines.is_empty(): return {}
	var frame := props.global_transform * house.transform
	var saved: PackedVector2Array = house.get_meta(BasementGround.CELLS_META, PackedVector2Array())
	var cut := BasementGround.stage(terrain, frame, outlines, saved, Vector2i.ZERO)
	if cut.has("error"): return cut
	var before: PackedVector2Array = house.get_meta(Rooms.SHELL_META)
	for removed in Geometry2D.clip_polygons(before, shell):
		var world := PackedVector2Array()
		for at in removed:
			var pos := frame * Vector3(at.x, 0, at.y)
			world.append(Vector2(pos.x, pos.z))
		for cell: Vector2i in cut.before:
			var center := Vector2(cell) * terrain.vertex_spacing
			var influence := Rect2(center - Vector2.ONE * terrain.vertex_spacing, Vector2.ONE * terrain.vertex_spacing * 2.0)
			if not Geometry2D.intersect_polygons(world, Math.rectangle_points(influence)).is_empty():
				return {"error": "Сдвиг откроет край выемки Terrain3D. Оставьте выемку внутри дома."}
	return cut


func _add_contour_facade_trim(house: Node3D, styles: Dictionary, contour: Dictionary, geometry: Dictionary,
		plane: Callable, floor_y: float, height: float, level: int) -> void:
	var settings := house_settings(styles)
	var finish: Dictionary = settings.editable_finish
	var frame: Transform2D = _contour_props_frame(styles[CONTOUR].frame)
	var points: PackedVector2Array = contour.points.duplicate()
	if not Geometry2D.is_polygon_clockwise(points): points.reverse()
	if styles.get("corner_posts", false) or styles.has("corner_post_style"):
		for i in points.size():
			var point := points[i]
			if geometry.corners.has(contour.points.find(point)): continue
			var to_next := point.direction_to(points[(i + 1) % points.size()])
			var to_previous := point.direction_to(points[posmod(i - 1, points.size())])
			if to_next.cross(to_previous) < 0.999: continue
			var post := Plot.make_column(plane.call(point), floor_y, 1.0,
				settings.timber_color, Plot.CORNER_TRIM_WIDTH, height)
			post.rotation.y = -frame.basis_xform(to_next).angle()
			post.set_meta(CONTOUR_TRIM, true)
			post.set_meta(Plot.LEVEL_META, level)
			if finish.has("post_finish"):
				Plot.set_initial_finish(post, Plot.wall_finish(finish.post_tint, finish.post_finish, 1.0))
			house.add_child(post, true)
	if level != 0 or not styles[CONTOUR].has(UPPER_CONTOUR) or not (styles.get("storey_belt", false) or styles.has("belt_style")):
		return
	var upper: Dictionary = styles[CONTOUR][UPPER_CONTOUR]
	# Bands follow the outside walls that reach the upper storey.
	var outline := upper.points as PackedVector2Array
	for i in outline.size():
		var first: Vector3 = plane.call(outline[(i + 1) % outline.size()])
		var last: Vector3 = plane.call(outline[i])
		var band := Plot.make_cornice(first, last, floor_y + height, 1.0, Plot.STOREY_BAND_WIDTH, settings.timber_color)
		if band == null: continue
		band.set_meta(CONTOUR_TRIM, true)
		band.set_meta(Plot.LEVEL_META, 1)
		if finish.has("belt_finish"):
			Plot.set_initial_finish(band, Plot.wall_finish(finish.belt_tint, finish.belt_finish, 1.0))
		house.add_child(band, true)


static func _validate_contour_geometry(contour: Dictionary) -> Dictionary:
	var points: PackedVector2Array = contour.points
	if contour.has(COMPOUND_ROUND_PROFILE):
		var issue := Layout.contour_error(points, true, 0.05, CONTOUR_SAMPLE_LIMIT)
		return {"outline": points, "corners": {}} if issue.is_empty() else {"error": issue}
	var error := contour_error(points, true)
	if not error.is_empty(): return {"error": error}
	var shape := contour_geometry(contour)
	if shape.has("error") or shape.corners.is_empty(): return shape
	error = Layout.contour_error(shape.outline, true, 0.001, CONTOUR_SAMPLE_LIMIT)
	return shape if error.is_empty() else {"error": "Скруглённый контур пересекается. Уменьшите радиус или раздвиньте точки."}


func _build_contour_walls(house: Node3D, existing: Node3D, contour: Dictionary, corners: Dictionary, plane: Callable,
		floor_y: float, height: float, level: int, remap: Dictionary) -> String:
	if contour.has(COMPOUND_ROUND_PROFILE):
		return _build_round_tower_walls(house, contour, plane, floor_y, height, level)
	var walls: Array[Node3D] = []
	var ids := contour_ids(contour)
	var points: PackedVector2Array = contour.points
	var clockwise := Geometry2D.is_polygon_clockwise(points)
	for i in points.size():
		var next := (i + 1) % points.size()
		var ends := [corners[i].line[-1] if corners.has(i) else points[i],
			corners[next].line[0] if corners.has(next) else points[next]]
		if not clockwise: ends.reverse()
		var cut: float = points[i if clockwise else next].distance_to(ends[0])
		var title := contour_wall_name(ids[i], level)
		var route: Dictionary = remap.get(ids[i], {})
		var old := route.get("wall") as Node3D
		if old == null and existing != null: old = existing.get_node_or_null(NodePath(title)) as Node3D
		var fresh: Node3D
		if old == null:
			fresh = Plot.make_wall(ends[0], ends[1], Plot.WALL_SOLID, plane, 1.0, floor_y, false,
				walls, {}, COLORS[0], 0, Plot.WALL_DEPTH_M, null, CONTOUR_MIN_EDGE, height)
		else:
			var start: Vector3 = plane.call(ends[0])
			var end: Vector3 = plane.call(ends[1])
			var shift := float(old.get_meta(CONTOUR_WALL_CUT, 0.0)) - cut
			if route.get("join", false): shift = (old.position - start).dot(start.direction_to(end))
			var result := _reshape_house_wall(old, start, end, walls, route.get("interval", Vector2.INF), height, true, shift)
			if result.has("error"): return result.error
			fresh = result.node
		if fresh == null: return "Не удалось собрать стену %d на этаже %d." % [i + 1, level + 1]
		fresh.name = title
		fresh.set_meta(Plot.META, house.get_meta(HOUSE))
		fresh.set_meta(Plot.LEVEL_META, level)
		fresh.set_meta(Facade.WALL_SECTION, true)
		if cut > 0.001: fresh.set_meta(CONTOUR_WALL_CUT, cut)
		house.add_child(fresh)
		walls.append(fresh)
		if old != null: _copy_house_wall_sides(old, fresh)
		if corners.has(i):
			var finish := Plot.window_wall_finish(fresh)
			var arc := Plot.make_arc_wall(corners[i], plane, 1.0, floor_y, false, [], finish.color, finish.finish, 0.0, height)
			if arc == null: return "Не удалось собрать скруглённый угол %d." % (i + 1)
			arc.name = "ContourCorner%d_%d" % [level, ids[i]]
			arc.set_meta(CONTOUR_CORNER, true)
			arc.set_meta(Plot.LEVEL_META, level)
			house.add_child(arc)
	return ""


static func _build_round_tower_walls(house: Node3D, contour: Dictionary, plane: Callable,
		floor_y: float, height: float, level: int) -> String:
	var points: PackedVector2Array = contour.points
	var neighbors: Array[Node3D] = []
	var dock := Plot.make_wall(points[0], points[-1], Plot.WALL_SOLID, plane, 1.0, floor_y, false,
		neighbors, {}, COLORS[0], 0, Plot.WALL_DEPTH_M, null, CONTOUR_MIN_EDGE, height)
	if dock == null: return "Не удалось собрать стену под проём круглой башни."
	dock.name = contour_wall_name(0, level)
	dock.set_meta(Plot.META, house.get_meta(HOUSE))
	dock.set_meta(Plot.LEVEL_META, level)
	dock.set_meta(Facade.WALL_SECTION, true)
	house.add_child(dock)
	neighbors.append(dock)
	var profile: Dictionary = contour[COMPOUND_ROUND_PROFILE]
	var anchor: Vector3 = plane.call(profile.center)
	for arc in _round_tower_arcs(profile):
		for key in ["start_direction", "end_direction"]:
			var direction: Vector3 = plane.call(profile.center + arc[key]) - anchor
			arc[key] = Vector2(direction.x, direction.z).normalized()
		var wall := Plot.make_arc_wall(arc, plane, 1.0, floor_y, false, neighbors, COLORS[0], 0, 0.0, height)
		if wall == null: return "Не удалось собрать дугу стены круглой башни."
		wall.name = "ContourCorner%d_%d" % [level, neighbors.size()]
		wall.set_meta(CONTOUR_CORNER, true)
		wall.set_meta(Plot.LEVEL_META, level)
		house.add_child(wall)
		neighbors.append(wall)
	return ""


func _add_contour_terrace_rails(deck: Node3D, outline: PackedVector2Array,
		upper: PackedVector2Array, height: float, round_edges: bool) -> void:
	var rounded_runs: Array[PackedVector2Array] = []
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var sample := a.direction_to(b).orthogonal() * 0.03
		if not Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + sample, outline): sample = -sample
		var path := PackedVector2Array([a + sample, b + sample])
		var exposed := [path] if upper.is_empty() else Geometry2D.clip_polyline_with_polygon(path, upper)
		for run in exposed:
			if run.size() < 2: continue
			var first: Vector2 = run[0] - sample
			var last: Vector2 = run[-1] - sample
			if round_edges:
				if first.distance_squared_to(last) < 0.000001: continue
				if not rounded_runs.is_empty() and rounded_runs[-1][-1].distance_to(first) < 0.002:
					var current := rounded_runs[-1]
					current.append(last)
				else:
					rounded_runs.append(PackedVector2Array([first, last]))
			else:
				var railing := Plot.make_railing(Vector3(first.x, height, first.y), Vector3(last.x, height, last.y),
					height - Plot.BALCONY_TOP, 1.0, Plot.RAIL_METAL)
				if railing != null: deck.add_child(railing, true)
	if rounded_runs.size() > 1 and rounded_runs[-1][-1].distance_to(rounded_runs[0][0]) < 0.002:
		var joined := rounded_runs.pop_back() as PackedVector2Array
		joined.resize(joined.size() - 1)
		joined.append_array(rounded_runs[0])
		rounded_runs[0] = joined
	for run in rounded_runs:
		Plot.add_rounded_railing(deck, run, height)


static func contour_terrace_fits(wall: Node3D, opening: Dictionary) -> bool:
	var level := int(wall.get_meta(Plot.LEVEL_META, 1))
	var deck := wall.get_parent().get_node_or_null("PlotFloor%d" % (level + 1)) as Node3D
	if deck == null or not deck.has_meta(CONTOUR_DECK) or absf(float(opening.get("bottom", 0.0))) > 0.01: return false
	var plan: Dictionary = deck.get_meta(CONTOUR_DECK)
	var half := float(opening.width) * 0.5 + 0.10
	var depth := Plot.wall_depth(wall) * 0.5
	var outline := PackedVector2Array()
	for uv in [Vector2(-half, depth + 0.01), Vector2(half, depth + 0.01),
			Vector2(half, depth + 0.90), Vector2(-half, depth + 0.90)]:
		var point := wall.transform * Vector3(float(opening.center) + uv.x, 0.0, uv.y)
		outline.append(Vector2(point.x, point.z))
	return Geometry2D.clip_polygons(outline, plan.floor).is_empty() \
		and Geometry2D.intersect_polygons(outline, plan.upper).is_empty()


func pack_house_variant(house: Node3D, lot: Dictionary) -> Dictionary:
	if house.has_node(NodePath(Rooms.ENTRY)) and not house.has_meta(Rooms.SHELL_META):
		return {"error": "Для варианта с комнатами интерьер должен находиться в самом доме."}
	var copy := house.duplicate(Node.DUPLICATE_SIGNALS | Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS) as Node3D
	copy.remove_meta(BasementGround.CELLS_META)
	for name in [&"Подход", Apron.NAME]:
		var piece := copy.get_node_or_null(NodePath(name))
		if piece != null: piece.free()
	for child in copy.find_children("*", "", true, false): child.owner = copy
	var scene := PackedScene.new()
	var error := scene.pack(copy)
	copy.free()
	if error != OK: return {"error": "Не удалось сохранить узлы дома."}
	var recipe := Resource.new()
	var frame := Math.plot_frame(lot)
	recipe.set_meta(&"house_styles", house.get_meta(STYLES).duplicate(true))
	recipe.set_meta(&"house_scene", scene)
	recipe.set_meta(&"house_plot", {"center": frame * Math.plot_rect(lot).get_center(),
		"angle": frame.get_rotation(), "origin": origin})
	return {"recipe": recipe}


func make_house_variant(lot: Dictionary, road: Dictionary, recipe: Resource) -> Dictionary:
	var styles: Dictionary = recipe.get_meta(&"house_styles").duplicate(true)
	var scene := recipe.get_meta(&"house_scene", null) as PackedScene if recipe.has_meta(&"house_scene") else null
	if scene == null:
		var recipe_output := make_house(lot, road, styles)
		if recipe_output.has("node"): use_house_contour(recipe_output.node)
		return recipe_output
	var source := scene.instantiate() as Node3D
	if source == null: return {"error": "Не удалось открыть узлы варианта дома."}
	var plot: Dictionary = recipe.get_meta(&"house_plot")
	var frame := Math.plot_frame(lot)
	var delta := frame * Math.plot_rect(lot).get_center() - Vector2(plot.center)
	if styles.has(CONTOUR):
		var contour_frame: Transform2D = styles[CONTOUR].frame
		contour_frame.origin += delta
		styles[CONTOUR].frame = contour_frame
	else:
		var turn := float(plot.angle) - frame.get_rotation()
		styles.rotation_deg = float(styles.get("rotation_deg", 0.0)) + rad_to_deg(turn)
		styles.offset_m = Vector2(styles.get("offset_m", Vector2.ZERO)).rotated(turn)
	var shift := delta + origin - Vector2(plot.origin)
	if house_has_basement(source):
		var grid_shift := shift.snapped(Vector2.ONE * terrain.vertex_spacing) - shift
		shift += grid_shift
		if styles.has(CONTOUR):
			var contour_frame: Transform2D = styles[CONTOUR].frame
			contour_frame.origin += grid_shift
			styles[CONTOUR].frame = contour_frame
		else:
			styles.offset_m += frame.basis_xform_inv(grid_shift)
	var result := _place_variant_rooms(source, lot, road, styles, shift) if source.has_meta(Rooms.SHELL_META) \
		else make_house(lot, road, styles, source)
	source.free()
	if result.has("error"): return result
	var house: Node3D = result.node
	use_house_contour(house)
	house.set_meta(HOUSE, lot.id)
	for child in house.find_children("*", "", true, false):
		if child.has_meta(Plot.META): child.set_meta(Plot.META, lot.id)
	return result


func _place_variant_rooms(source: Node3D, lot: Dictionary, road: Dictionary, styles: Dictionary, shift: Vector2) -> Dictionary:
	var frame := source.transform
	frame.origin += props.global_basis.inverse() * Vector3(shift.x, 0, shift.y)
	var outline: PackedVector2Array = source.get_meta(Rooms.SHELL_META)
	var apron := PackedVector2Array()
	var footprint := PackedVector2Array()
	for point in outline:
		var at := frame * Vector3(point.x, 0, point.y)
		apron.append(Vector2(at.x, at.z))
		footprint.append(coords(props.to_global(at)))
	var roof := source.get_node_or_null("PlotRoof") as Node3D
	var cover := footprint
	if roof != null and styles.has(CONTOUR):
		var contour_frame: Transform2D = styles[CONTOUR].frame
		cover = contour_frame * contour_roof_outline(styles)
	elif roof != null:
		var roof_bounds := SceneAssets.mesh_bounds(roof)
		if roof_bounds.has_surface():
			cover = PackedVector2Array()
			for point in Math.rectangle_points(Rect2(Vector2(roof_bounds.position.x, roof_bounds.position.z),
					Vector2(roof_bounds.size.x, roof_bounds.size.z))):
				cover.append(coords(props.to_global(frame * roof.transform * Vector3(point.x, 0, point.y))))
	if not Math.plot_encloses(lot, cover): return {"error": "Дом со свесами не помещается на участке."}
	var upper_layout := shared_room_layout(styles)
	if not upper_layout.is_empty():
		var deck := PackedVector2Array()
		for local: Vector2 in upper_layout.deck:
			var point := frame * Vector3(local.x, 0.0, local.y)
			deck.append(coords(props.to_global(point)))
		if not Math.plot_encloses(lot, deck): return {"error": "Пол второго этажа выходит за пределы участка."}
	for wall in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(wall, footprint).is_empty():
			return {"error": "Дом заходит на стену или ограду участка."}
	var support := _contour_foundation(footprint)
	if support.is_empty(): return {"error": "Для дома нужна сухая площадка с перепадом до 1 м."}
	frame.origin.y = float(support.high) + (contour_floor_lift(styles) if styles.has(CONTOUR) else Plot.HOUSE_PLINTH_HEIGHT)
	var preview := {"transform": frame, "draft": styles, "apron": apron, "low": support.low}
	if house_has_basement(source):
		var outlines: Array[PackedVector2Array] = []
		for room: Dictionary in Rooms.read(source):
			if int(room.get("level", 0)) < 0: outlines.append(Rooms.outline(room))
		var patch := BasementGround.stage_new(terrain, props.global_transform * frame, outlines)
		if patch.has("error"): return patch
		for cell: Vector2 in patch.next:
			var at := cell * terrain.vertex_spacing - origin
			if not Math.plot_has_point(lot, at, 0.001) or not construction_deck(at).is_empty():
				return {"error": "Для выемки подвалу нужна земля внутри участка."}
		preview.basement_patch = patch
	return move_shared_house(lot, road, source, preview)


func prepare_house_contour(house: Node3D) -> Dictionary:
	var styles: Dictionary = house.get_meta(STYLES, {}).duplicate(true)
	if styles.has(CONTOUR): return {"styles": styles, "walls": []}
	if house.has_node("WingRoof") and int(styles.get("wing_side", 0)) == 0:
		return {"error": "У сохранённого крыла нет привязки к стороне корпуса."}
	if house.has_node(NodePath(Rooms.ENTRY)) and entrance_wall(house) == null:
		return {"error": "Сначала восстановите вход, к которому привязан отдельный интерьер."}
	var roof := house.get_node_or_null("PlotRoof") as Node3D
	var floor := house.get_node_or_null("PlotFloor") as Node3D
	if floor == null or roof == null: return {"error": "Не удалось прочитать этажи дома."}
	var old_roof: Dictionary = roof.get_meta(Plot.ROOF_META, {})
	var old_gable: Dictionary = old_roof.get("gable", {})
	if not styles.has("roof_texture"):
		var parts := Plot.finish_parts(roof)
		var material := parts[0].get_active_material(0) as StandardMaterial3D if not parts.is_empty() else null
		styles.roof_texture = maxi(0, ROOF_TEXTURES.find(Plot.wall_finish_id(material))) if material != null else 0
	for key in ["chimney", "chimney_cap", "gable_window", "dormer", "braces", "roof_eave_profile"]:
		if old_gable.has(key): styles[key] = old_gable[key]
	var kind := int(old_roof.get("shape", -1))
	var forms := {Layout.ROOF_GABLE: Plot.ContourRoof.GABLE, Layout.ROOF_HIP: Plot.ContourRoof.HIPPED,
		Layout.ROOF_FLAT: Plot.ContourRoof.FLAT, Layout.ROOF_PARAPET: Plot.ContourRoof.FLAT}
	if not forms.has(kind): return {"error": "Эту сохранённую форму крыши пока нужно оставить в прежнем виде."}
	var pose := house.transform * floor.transform
	var anchor := coords(props.to_global(pose.origin))
	var right := coords(props.to_global(pose * Vector3.RIGHT)) - anchor
	var forward := coords(props.to_global(pose * Vector3.BACK)) - anchor
	var frame := Transform2D(right, forward, anchor)
	var inverse := frame.affine_inverse()
	var floors := int(styles.get("floors", int(roof.get_meta(Plot.LEVEL_META, 0)) + 1))
	if floors < 1 or floors > 2: return {"error": "Сохранённые этажи дома требуют проверки перед переносом."}
	var contour := {"frame": frame, "foundation_height_m": Plot.HOUSE_PLINTH_HEIGHT}
	var renames: Array[Dictionary] = []
	var wall_names := {}
	for level in floors:
		var loop := _existing_wall_loop(house, level, inverse)
		if loop.has("error"): return loop
		var ids := PackedInt32Array()
		for i in loop.walls.size(): ids.append(i)
		if level == 0:
			contour.points = loop.points
			contour.ids = ids
		else:
			contour[UPPER_CONTOUR] = {"points": loop.points, "ids": ids}
		for i in loop.walls.size():
			var wall: Node3D = loop.walls[i]
			var name := contour_wall_name(i, level)
			renames.append({"wall": wall, "name": name})
			wall_names[wall.name] = name
	var attachments: Array[Dictionary] = []
	for child in house.get_children():
		if child.has_node("Column/CornerReturn"): styles.corner_posts = true
		if child.has_node("Cornice/Band"): styles.storey_belt = true
		if child.has_meta(WING_PART) and child.has_node("Wall"): wall_names[child.name] = child.name
	for child in house.get_children():
		for key in [BALCONY, YARD_WALL, ROUND_PART]:
			if not child.has_meta(key): continue
			var record: Dictionary = child.get_meta(key)
			var old_name := StringName(record.get("host", ""))
			if not wall_names.has(old_name):
				return {"error": "Не найдена опорная стена одной из деталей дома. Контур оставлен без изменений."}
			attachments.append({"node": child, "key": key, "host": wall_names[old_name]})
	var eave := float(old_roof.get("overhang", Plot.ROOF_OVERHANG))
	var axes: Vector2 = old_roof.get("overhang_axes", Vector2.ONE * eave)
	styles[CONTOUR] = contour
	styles.contour_eave_m = axes.x
	var profile := {"form": forms[kind]}
	var height := float(old_roof.get("height", 1.25))
	if forms[kind] != Plot.ContourRoof.FLAT:
		profile.rise_m = height - Plot.ROOF_EAVE
		profile.eave_height_m = Plot.ROOF_EAVE
		if kind == Layout.ROOF_GABLE:
			profile.across_x = true
			profile.slab_thickness_m = float(old_gable.get("thickness", Plot.GABLE_SLAB_THICKNESS))
	elif kind == Layout.ROOF_PARAPET:
		profile.deck_height_m = 0.125
		profile.parapet_height_m = height
	else:
		profile.deck_height_m = height
	if not is_equal_approx(axes.x, axes.y): profile.eaves_m = axes
	styles[CONTOUR_ROOF] = profile
	return {"styles": styles, "walls": renames, "attachments": attachments}


func use_house_contour(house: Node3D) -> String:
	var result := prepare_house_contour(house)
	if result.has("error"): return result.error
	for entry: Dictionary in result.walls:
		var wall: Node3D = entry.wall
		wall.name = entry.name
		wall.set_meta(Facade.WALL_SECTION, true)
	for attachment: Dictionary in result.get("attachments", []):
		var record: Dictionary = attachment.node.get_meta(attachment.key).duplicate(true)
		record.host = attachment.host
		attachment.node.set_meta(attachment.key, record)
	house.set_meta(STYLES, result.styles)
	return ""


func _existing_wall_loop(house: Node3D, level: int, frame_inverse: Transform2D) -> Dictionary:
	var remaining: Array[Dictionary] = []
	for wall in house.get_children():
		if not wall is Node3D or not wall.has_node("Wall") or int(wall.get_meta(Plot.LEVEL_META, 0)) != level:
			continue
		if wall.has_meta(YARD_WALL) or wall.has_meta(WING_PART): continue
		var pose: Transform3D = house.transform * wall.transform
		var a := frame_inverse * coords(props.to_global(pose.origin))
		var b := frame_inverse * coords(props.to_global(pose * Vector3(Plot.wall_end(wall), 0, 0)))
		remaining.append({"wall": wall, "a": a.snapped(Vector2.ONE * 0.0001), "b": b.snapped(Vector2.ONE * 0.0001)})
	if remaining.is_empty(): return {"error": "На этаже не найдена замкнутая линия стен."}
	var points := PackedVector2Array()
	var ordered: Array[Node3D] = []
	var point: Vector2 = remaining[0].a
	while not remaining.is_empty():
		var index := remaining.find_custom(func(edge: Dictionary): return Vector2(edge.a).distance_to(point) < 0.002)
		if index < 0: return {"error": "Между секциями этажа есть разрыв. Дом оставлен на карте."}
		var edge: Dictionary = remaining.pop_at(index)
		points.append(edge.a)
		ordered.append(edge.wall)
		point = edge.b
	if point.distance_to(points[0]) >= 0.002 or not Geometry2D.is_polygon_clockwise(points):
		return {"error": "Не удалось прочитать общий наружный контур этажа."}
	var error := contour_error(points, true)
	if not error.is_empty(): return {"error": error}
	return {"points": points, "walls": ordered}


func make_house(lot: Dictionary, road: Dictionary, styles: Dictionary, existing: Node3D = null) -> Dictionary:
	if existing != null and existing.has_meta(Rooms.SHELL_META):
		if styles.has(HOUSE_PHASE):
			var saved: Dictionary = existing.get_meta(STYLES)
			var preserve_basement := house_has_basement(existing) and styles.has("floor_heights_m") \
				and styles == saved.merged({"floor_heights_m": styles.floor_heights_m}, true)
			if preserve_basement:
				var cut := _basement_after_wall_slide(existing, Rooms.read(existing), existing.get_meta(Rooms.SHELL_META))
				if cut.has("error"): return cut
				restored_basement_ground = cut.get("before", {})
			var rebuilt := _make_contour_house(lot, road, styles, existing, {}, [], 0, existing.position.y)
			if preserve_basement: restored_basement_ground = {}
			if rebuilt.has("error"): return rebuilt
			var shell := rebuilt.node as Node3D
			var shared := with_shared_interior(shell, existing, null, preserve_basement)
			shell.free()
			return _complete_compound(lot, shared)
		return {"error": "Сначала согласуйте новый контур с комнатами проходного дома."}
	if styles.has(CONTOUR):
		var built := _make_contour_house(lot, road, styles, existing)
		if styles.get(HOUSE_PHASE, -1) != HousePhase.FLOOR or built.has("error"): return built
		var slab := built.node as Node3D
		var shared := with_shared_interior(slab)
		slab.free()
		return shared
	var settings := house_settings(styles)
	var size := Vector2(settings.width_m, settings.depth_m)
	var corners := house_corners(size, settings.corner_offsets_m)
	if not _convex_house_corners(corners): return {"error": "Контур должен быть выпуклым, со сторонами от 1 м."}
	if Layout.has_wing(settings) and not settings.corner_offsets_m.is_empty():
		return {"error": "Сначала выпрямите углы корпуса, чтобы добавить пристройку."}
	var placement := house_placement(lot, settings, float(styles.get("rotation_deg", 0.0)), styles.get("offset_m", Vector2.ZERO))
	if not placement.fits:
		return {"error": "Этот дом вместе со свесами не помещается на участке."}
	var pose: Transform2D = placement.pose
	if existing != null and existing.get_meta(STYLES, {}).get("offset_m", Vector2.ZERO) != styles.get("offset_m", Vector2.ZERO):
		var footprint := Layout.outline(settings) if Layout.has_wing(settings) else corners
		if not Layout.has_wing(settings):
			for i in footprint.size(): footprint[i] -= size * 0.5
		footprint = pose * footprint
		for wall in open_contour_outlines(lot.id):
			if not Geometry2D.intersect_polygons(wall, footprint).is_empty():
				return {"error": "Дом заходит на стену или ограду участка."}
	var half := Vector2(settings.width_m, settings.depth_m) * 0.5 + Vector2.ONE * Plot.HOUSE_PLINTH_MARGIN
	var support := _foundation(pose, half, corners if not settings.corner_offsets_m.is_empty() else PackedVector2Array(), size)
	if not support.is_empty() and Layout.has_wing(settings):
		var wing := Layout.wing_rect(settings)
		var other := _foundation(pose.translated_local(wing.get_center()), wing.size * 0.5)
		if other.is_empty() or maxf(support.high, other.high) - minf(support.low, other.low) > 1.0:
			return {"error": "Для корпуса и пристройки нужна сухая площадка с перепадом до 1 м."}
		support = {"low": minf(support.low, other.low), "high": maxf(support.high, other.high)}
	if support.is_empty(): return {"error": "Для дома нужна сухая площадка с перепадом до 1 м."}
	var plane := func(point: Vector2) -> Vector3:
		var world := point + origin
		var at := construction_floor(point) if settings.corner_offsets_m.is_empty() else props.to_local(Vector3(world.x, 0.0, world.y))
		at.y = support.high
		return at
	var layout := Layout.defaults(settings.floors, settings.width_m)
	var base := settings.merged({"wing_side": 0}, true)
	var pieces := Plot.make_editable_house(base, layout, pose, plane, support.high, 1.0, support.high - support.low + 0.16, existing != null)
	if pieces.is_empty(): return {"error": "Не удалось собрать стены и проёмы."}
	var house := Node3D.new()
	var preset := int(styles.get("house", 0))
	house.name = "УзкийДом" if preset == 0 else "ШирокийДом"
	if preset >= WIDTHS.size(): house.name = "ДомСвоихРазмеров"
	house.set_meta(HOUSE, lot.id)
	house.set_meta(STYLES, styles.duplicate())
	for part in pieces:
		part.set_meta(Plot.META, lot.id)
		house.add_child(part, true)
	if not settings.corner_offsets_m.is_empty(): _shape_house_geometry(house, size, corners)
	if existing != null or not settings.corner_offsets_m.is_empty():
		var error := _keep_house_details(existing, house)
		if not error.is_empty():
			house.free()
			return {"error": error}
	if Layout.has_wing(settings):
		var error := _append_house_wing(house, existing, settings, pose, plane, float(support.low),
			float(support.high) + Plot.HOUSE_PLINTH_HEIGHT)
		if not error.is_empty():
			house.free()
			return {"error": error}
	var yard_error := _inherit_yard_walls(lot, existing, house)
	if not yard_error.is_empty():
		house.free()
		return {"error": yard_error}
	if not road.is_empty() or lot.get("free_placement", false):
		var approach := build_approach(house, road, lot)
		if approach == null:
			house.free()
			return {"error": "Подход с выбранным крыльцом не помещается на сухом месте у двери."}
		house.add_child(approach, true)
	var footprint := Layout.outline(settings) if Layout.has_wing(settings) else corners
	if not Layout.has_wing(settings):
		for i in footprint.size(): footprint[i] -= size * 0.5
	var outline := PackedVector2Array()
	for point in footprint: outline.append(_plot_point_to_props(pose * point))
	var entry := entrance_frame(house)
	var apron := make_house_apron(house, lot, outline, support.high + Plot.HOUSE_PLINTH_HEIGHT, entry)
	if apron != null: house.add_child(apron)
	return _finish_house_balconies(lot, house, existing)


static func compound_plan(house: Node3D) -> Dictionary:
	var saved: Dictionary = house.get_meta(STYLES, {}).get(COMPOUND, {})
	return {"volumes": saved.get("volumes", {}).duplicate(true), "links": saved.get("links", []).duplicate(true),
		"next_id": saved.get("next_id", 1)}


static func compound_outline(volume: Dictionary) -> PackedVector2Array:
	var box: Rect2 = volume.rect
	if volume.has("round_facing"):
		var outline := PackedVector2Array()
		for arc in _round_tower_arcs(_round_tower_profile(volume)):
			for i in range(0 if outline.is_empty() else 1, arc.left.size()):
				outline.append((arc.left[i] + arc.right[i]) * 0.5)
		return outline
	if not volume.tower: return Math.rectangle_points(box)
	var a := box.position
	var b := box.end
	var cut := minf(box.size.x, box.size.y) * 0.19
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
		b - Vector2(0, cut), b - Vector2(cut, 0), Vector2(a.x + cut, b.y),
		Vector2(a.x, b.y - cut), a + Vector2(0, cut)])


static func _round_tower_profile(volume: Dictionary) -> Dictionary:
	var box: Rect2 = volume.rect
	var facing: Vector2 = volume.round_facing
	return {"center": box.get_center(), "radius": box.size.x * 0.5, "angle": facing.angle()}


static func _round_tower_arcs(profile: Dictionary) -> Array[Dictionary]:
	var center: Vector2 = profile.center
	var radius: float = profile.radius
	# A single chord leaves room for jambs while the rest of the wall follows the circle.
	var half_chord := clampf(radius * 0.58, 1.25, 1.55)
	if radius <= half_chord or not is_finite(float(profile.angle)): return []
	var jamb_angle := asin(half_chord / radius)
	var sweep := (TAU - 2.0 * jamb_angle) * 0.25
	var bearing: float = profile.angle
	var start := bearing + jamb_angle
	var first := center + Vector2.from_angle(start) * radius
	var arcs: Array[Dictionary] = []
	for i in range(1, 5):
		var last := center + Vector2.from_angle(start + sweep * i) * radius
		var arc := Plot.sample_wall_arc(first, last, center, radius, sweep)
		if arc.is_empty(): return []
		arcs.append(arc)
		first = last
	return arcs


func compound_volume_error(lot: Dictionary, house: Node3D, volume: Dictionary) -> String:
	var box: Rect2 = volume.rect
	if minf(box.size.x, box.size.y) < 4.0 or maxf(box.size.x, box.size.y) > 16.0:
		return "Ширина и глубина корпуса должны быть от 4 до 16 м."
	var shape := compound_outline(volume)
	if shape.is_empty() or (volume.has("round_facing") and not is_equal_approx(box.size.x, box.size.y)):
		return "Для круглой башни выбери центр, радиус и сторону входа."
	if not Geometry2D.intersect_polygons(shape, house.get_meta(Rooms.SHELL_META)).is_empty():
		return "Корпус пересекает основной дом."
	for other: Dictionary in compound_plan(house).volumes.values():
		if other.id != volume.id and not Geometry2D.intersect_polygons(shape, compound_outline(other)).is_empty():
			return "Корпуса пересекаются."
	var styles: Dictionary = house.get_meta(STYLES)
	var frame: Transform2D = styles[CONTOUR].frame
	var ground_outline := frame * shape
	if not Math.plot_encloses(lot, ground_outline): return "Корпус выходит за пределы участка."
	for fence in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(ground_outline, fence).is_empty(): return "Корпус пересекает ограду."
	var support := _contour_foundation(ground_outline)
	if support.is_empty() or float(support.high) > house.position.y - 0.02:
		return "Для корпуса нужна сухая опора ниже уровня пола дома."
	return ""


static func compound_body(house: Node3D, id: int) -> Node3D:
	if id == 0: return house
	return house.get_node_or_null(NodePath(str(COMPOUND_ROOT) + "/Корпус%d" % id)) as Node3D


static func compound_room_host(body: Node3D) -> Node3D:
	var root := body.get_parent()
	if root == null or root.name != COMPOUND_ROOT: return null
	return root.get_parent() as Node3D


static func compound_room_landings(body: Node3D) -> Dictionary:
	var result := {}
	for wall in body.get_children():
		if not wall.has_meta(COMPOUND_PORT): continue
		var level := int(wall.get_meta(Plot.LEVEL_META, 0))
		var edge := _compound_wall_outline(body, wall)
		var heading := edge[0].direction_to(edge[1])
		var inward := -_compound_wall_outward(edge, _compound_storey_outline(body, level))
		var opening := Plot.placed_opening_options(wall, 1.0)
		var center := edge[0] + heading * float(opening.center)
		if not result.has(level): result[level] = []
		result[level].append(Rooms.stair_strip(center + inward * 0.08, center + inward * 0.85,
			heading * float(opening.width) * 0.5))
	return result


static func compound_volume_height(volume: Dictionary) -> float:
	return float(volume.get("height_m", 5.5 if volume.tower else 3.0))


static func compound_volume_levels(volume: Dictionary) -> int:
	return int(volume.get(TOWER_LEVELS, 2)) if volume.has("upper_floor_m") else 1


static func compound_min_height(volume: Dictionary) -> float:
	if not volume.has("upper_floor_m"): return COMPOUND_UPPER_MIN_M
	return float(volume.upper_floor_m) + (compound_volume_levels(volume) - 1) * COMPOUND_UPPER_MIN_M


static func compound_spiral_profile(volume: Dictionary, radius: float) -> Dictionary:
	var box: Rect2 = volume.rect
	var facing: Vector2 = volume.round_facing
	return {"center": box.get_center(), "radius": radius, "facing": facing.normalized()}


static func compound_spiral_error(volume: Dictionary, radius: float) -> String:
	var profile := compound_spiral_profile(volume, radius)
	if not is_finite(radius) or radius <= Rooms.TowerStair.WIDTH:
		return "Укажи радиус винтовой лестницы."
	var outer := Transform2D(0.0, profile.center) * Plot.floor_outline(
		{"radius": radius + 0.40, "angle": 0.0, "half": false})
	if not Geometry2D.clip_polygons(outer, compound_outline(volume)).is_empty():
		return "Оставь место между лестницей и стенами башни или уменьши радиус лестницы."
	var levels := compound_volume_levels(volume)
	if levels < 2: return "Сначала добавь второй этаж башни."
	var upper: float = volume.upper_floor_m
	var last_rise := (compound_volume_height(volume) - upper) / (levels - 1)
	var rise := maxf(upper, last_rise) if levels > 2 else upper
	var roof: Dictionary = volume.get("roof", {})
	if roof.get(ROOF_LANDING, false):
		rise = maxf(rise, last_rise + float(roof.get("deck_height_m", CONTOUR_ROOF_THICKNESS)))
	if rise > (radius - Rooms.TowerStair.WIDTH + 0.26) * Rooms.TowerStair.SWEEP * 0.88:
		return "Для такого подъёма увеличь радиус лестницы или уменьши высоту этажа."
	return ""


func rampart_layout(a: Vector2, b: Vector2, width: float, height: float,
		frame := Transform2D.IDENTITY, deck := INF) -> Dictionary:
	var strip := Plot.rampart_strip(a, b, width)
	if strip.is_empty(): return {"error": "Для стены нужны две точки на расстоянии от 1,5 до 48 м."}
	var outline := PackedVector2Array([strip.left[0], strip.left[1], strip.right[1], strip.right[0]])
	var result := {"strip": strip, "outline": outline}
	var low := INF
	var high := -INF
	var steps := ceili(a.distance_to(b) * 2.0)
	for i in steps + 1:
		var t := float(i) / steps
		var left: Vector2 = strip.left[0].lerp(strip.left[1], t)
		var right: Vector2 = strip.right[0].lerp(strip.right[1], t)
		for across: float in [0.0, 0.5, 1.0]:
			var ground := construction_floor(frame * left.lerp(right, across))
			if not ground.is_finite():
				return result.merged({"error": "Крепостной стене нужна сухая опора по всей длине."})
			low = minf(low, ground.y)
			high = maxf(high, ground.y)
	result.base = low - 0.12
	result.deck = deck if is_finite(deck) else high + height
	if result.deck < high + 0.5:
		result.error = "Земля поднимается слишком близко к настилу стены."
	return result


func make_free_rampart(layout: Dictionary, gate := {}, opening := {}) -> Node3D:
	var strip: Dictionary = layout.strip.duplicate()
	var frame := _contour_props_frame(Transform2D.IDENTITY)
	for key in ["left", "right"]: strip[key] = frame * strip[key]
	var wall := Plot.make_rampart(strip, layout.base, layout.deck, true, opening)
	if wall != null and not gate.is_empty(): wall.set_meta(RAMPART_GATE, gate.duplicate())
	return wall


func existing_rampart_layout(wall: Node3D) -> Dictionary:
	var ends: PackedVector3Array = wall.get_meta(Plot.ARC_ENDS_META, PackedVector3Array())
	if ends.size() != 4: return {}
	var a := coords(wall.to_global(ends[0]))
	var b := coords(wall.to_global(ends[2]))
	var strip := Plot.rampart_strip(a, b, float(wall.get_meta(Plot.WALK_WIDTH_META)))
	if strip.is_empty(): return {}
	var base := props.to_local(wall.global_position).y
	var height := float(wall.get_meta(Plot.RAMPART_DECK_META, 0.0))
	if height <= 0.0:
		var slab := wall.get_node_or_null("Wall/ArcSurface") as MeshInstance3D
		if slab == null: return {}
		height = slab.get_aabb().end.y + 0.002
	return {"base": base, "deck": base + height, "strip": strip, "span": a.distance_to(b)}


func rampart_gate_opening(layout: Dictionary, gate: Dictionary, frame := Transform2D.IDENTITY) -> Dictionary:
	var strip: Dictionary = layout.strip
	var a: Vector2 = strip.left[0].lerp(strip.right[0], 0.5)
	var b: Vector2 = strip.left[1].lerp(strip.right[1], 0.5)
	var across: Vector2 = strip.left[0] - a
	var span := a.distance_to(b)
	var width := float(gate.get("width", 0.0))
	var height := float(gate.get("height", 0.0))
	var center := float(gate.get("center", INF))
	var opening := {"center": center, "width": width, "height": height, "bottom": 0.0,
		"top_shape": Plot.TOP_ARCH, "stone_frame": true}
	if not is_finite(center) or not is_finite(width) or not is_finite(height) or width < 1.5 or height < 2.3:
		return {"error": "Для ворот укажи ширину от 1,5 м и высоту от 2,3 м."}
	if not Plot.opening_position_fits(opening, span) or width + 1.0 > span or minf(center, span - center) < width * 0.5 + 0.5:
		return {"error": "Оставь не меньше полуметра кладки с каждой стороны ворот."}
	var direction := a.direction_to(b)
	var side := across.normalized()
	var high := -INF
	var low := INF
	var reach := across.length() + 0.55
	var steps := ceili(reach * 4.0)
	for i in range(-steps, steps + 1):
		var across_gate := side * (reach * float(i) / steps)
		for along: float in [-0.5, 0.0, 0.5]:
			var ground := construction_floor(frame * (a + direction * (center + width * along) + across_gate))
			if not ground.is_finite(): return {"error": "Под воротами и у обоих входов нужна сухая поверхность."}
			high = maxf(high, ground.y)
			low = minf(low, ground.y)
	if high - low > 0.48: return {"error": "Выровняй землю у ворот, чтобы через них можно было пройти."}
	opening.height = height + high - float(layout.base)
	if not Plot.opening_fits(opening, float(layout.deck) - float(layout.base) - 0.002):
		return {"error": "Ворота слишком высокие. Над аркой нужно оставить кладку под настилом."}
	return opening


static func compound_roof_dock(body: Node3D) -> Dictionary:
	if body == null: return {}
	var styles: Dictionary = body.get_meta(STYLES, {})
	var roof: Dictionary = styles.get(CONTOUR_ROOF, {})
	if not roof.get(ROOF_LANDING, false): return {}
	var spiral: Dictionary = styles[CONTOUR][TOWER_SPIRAL]
	return {"outline": contour_roof_outline(styles), "center": spiral.center, "shaft": Rooms.TowerStair.opening(spiral),
		"y": body.position.y + contour_roof_base(styles, 0.0) + float(roof.get("deck_height_m", CONTOUR_ROOF_THICKNESS))}


static func _rampart_roof_end(dock: Dictionary, direction: Vector2, width: float) -> Vector2:
	var center: Vector2 = dock.center
	var side := direction.orthogonal() * width * 0.5
	var left := _roof_rim_hit(dock.outline, center - side, direction)
	var right := _roof_rim_hit(dock.outline, center + side, direction)
	if left.is_empty() or right.is_empty(): return Vector2.INF
	var reach := minf((Vector2(left.point) - center).dot(direction), (Vector2(right.point) - center).dot(direction))
	# The wall ends under the overhang, so its deck and side parapets meet the roof through the whole opening.
	return center + direction * (reach - 0.025)


func compound_rampart_layout(lot: Dictionary, house: Node3D, link: Dictionary) -> Dictionary:
	var first := compound_roof_dock(compound_body(house, link.from.id))
	var last := compound_roof_dock(compound_body(house, link.to.id))
	if first.is_empty() or last.is_empty() or link.from.id == link.to.id:
		return {"error": "Выбери открытые площадки двух разных башен."}
	var direction := Vector2(first.center).direction_to(last.center)
	var a := _rampart_roof_end(first, direction, link.width)
	var b := _rampart_roof_end(last, -direction, link.width)
	if not a.is_finite() or not b.is_finite() or (b - a).dot(direction) < 1.5:
		return {"error": "Для стены нужно свободное место между площадками."}
	var frame: Transform2D = house.get_meta(STYLES)[CONTOUR].frame
	var layout := rampart_layout(a, b, link.width, 0.0, frame, house.position.y + float(first.y))
	layout.elevation = first.y
	if absf(float(first.y) - float(last.y)) > 0.015:
		layout.error = "Выровняй высоту площадок башен, чтобы соединить их стеной."
	if layout.has("error"): return layout
	var landing_side := direction.orthogonal() * 0.4
	if (not Geometry2D.intersect_polygons(Rooms.stair_strip(a, a - direction * 0.65, landing_side), first.shaft).is_empty()
			or not Geometry2D.intersect_polygons(Rooms.stair_strip(b, b + direction * 0.65, landing_side), last.shaft).is_empty()):
		layout.error = "Перед выходом на стену нужно свободное место между лестницей и краем крыши."
	if not Math.plot_encloses(lot, frame * PackedVector2Array(layout.outline)):
		layout.error = "Крепостная стена выходит за границу участка."
	var plan := compound_plan(house)
	for id: int in [0] + plan.volumes.keys():
		if id in [link.from.id, link.to.id]: continue
		var body := compound_body(house, id)
		if not Geometry2D.intersect_polygons(layout.outline, body.get_meta(Rooms.SHELL_META)).is_empty():
			layout.error = "Стена пересекает корпус."
	for piece in house.get_node(NodePath(COMPOUND_ROOT)).get_children():
		if piece.has_meta(COMPOUND_FOOTPRINT) and not Geometry2D.intersect_polygons(layout.outline, piece.get_meta(COMPOUND_FOOTPRINT)).is_empty():
			layout.error = "Стена пересекает уже построенный переход."
	return layout


static func _compound_rampart_ports(plan: Dictionary, id: int) -> Array:
	var ports := []
	for link: Dictionary in plan.links:
		if link.get("kind", "") != RAMPART or id not in [link.from.id, link.to.id]: continue
		var other: int = link.to.id if link.from.id == id else link.from.id
		if not plan.volumes.has(other): continue
		var first: Rect2 = plan.volumes[id].rect
		var last: Rect2 = plan.volumes[other].rect
		ports.append({"direction": first.get_center().direction_to(last.get_center()), "width": link.width})
	return ports


static func _compound_storey_outline(body: Node3D, level: int) -> PackedVector2Array:
	var base: PackedVector2Array = body.get_meta(Rooms.SHELL_META)
	if level == 0: return base
	return Rooms.shell_at(level, base, shared_room_layout(body.get_meta(STYLES)))


static func compound_wall(house: Node3D, end: Dictionary) -> Node3D:
	var body := compound_body(house, end.id)
	return body.get_node_or_null(NodePath(end.wall)) as Node3D if body != null else null


static func _compound_wall_outline(house: Node3D, wall: Node3D) -> PackedVector2Array:
	var pose := Rooms.node_under(wall, house)
	var a := pose.origin
	var b := pose * Vector3(Plot.wall_end(wall), 0, 0)
	return PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)])


func compound_link_layout(lot: Dictionary, house: Node3D, link: Dictionary) -> Dictionary:
	var first := compound_wall(house, link.from)
	var last := compound_wall(house, link.to)
	if first == null or last == null or link.from.id == link.to.id:
		return {"error": "Выберите стены двух разных корпусов."}
	var level := int(link.get("level", 0))
	for wall in [first, last]:
		if int(wall.get_meta(Plot.LEVEL_META, 0)) != level or _contour_wall_has_details(wall):
			return {"error": "Для перехода нужны две свободные стены выбранного этажа."}
	var a := _compound_wall_outline(house, first)
	var b := _compound_wall_outline(house, last)
	var heading := a[0].direction_to(a[1])
	var other_heading := b[0].direction_to(b[1])
	var start := a[0] + heading * float(link.from.station)
	var bend: bool = link.to.has("station")
	if not bend and absf(heading.dot(other_heading)) < 0.999:
		return {"error": "Выбери «С поворотом», чтобы соединить стены под углом."}
	var last_station: float = link.to.get("station", (start - b[0]).dot(other_heading))
	var end := b[0] + other_heading * last_station
	var width: float = link.width
	var elevation := Rooms.node_under(first, house).origin.y
	var first_body := first.get_parent() as Node3D
	var last_body := last.get_parent() as Node3D
	var first_out := _compound_wall_outward(a, _compound_storey_outline(first_body, level))
	var last_out := _compound_wall_outward(b, _compound_storey_outline(last_body, level))
	var route := _compound_route(start, end, first_out, last_out, width, bend)
	if route.has("error"): return route
	var path: PackedVector2Array = route.path
	var outline := _compound_passage_outline(path, width)
	if outline.is_empty(): return {"error": "Поворот слишком тесный для этой ширины перехода."}
	var layout := {"path": path, "outline": outline, "level": level, "elevation": elevation}
	var walls := _compound_passage_walls(path, outline)
	if walls.is_empty():
		return layout.merged({"error": "Не помещаются боковые стены перехода. Сдвинь проёмы или измени ширину."})
	if absf(elevation - Rooms.node_under(last, house).origin.y) > 0.015:
		return layout.merged({"error": "У стен разная высота пола. Для перехода выровняй этажи."})
	var limit := width * 0.5 + 0.25
	if float(link.from.station) < limit or float(link.from.station) > a[0].distance_to(a[1]) - limit \
			or last_station < limit or last_station > b[0].distance_to(b[1]) - limit:
		return layout.merged({"error": "Сдвинь проём: по краям нужно 25 см стены. Для смещённых стен выбери «С поворотом»."
			if not bend else "Сдвинь проём: по краям нужно 25 см стены."})
	if level > 0 and (not _compound_has_landing(first_body, level, start, -first_out, heading * (width * 0.5)) \
			or not _compound_has_landing(last_body, level, end, -last_out, other_heading * (width * 0.5))):
		return layout.merged({"error": "В обоих концах перехода нужен свободный пол. Сдвинь проём от края галереи или лестницы."})
	var clear := _compound_passage_outline(path, width, -0.05)
	var entry := _compound_passage_outline(path, width, 0.22)
	if clear.is_empty() or entry.is_empty():
		return layout.merged({"error": "Поворот слишком тесный для этой ширины перехода."})
	var styles: Dictionary = house.get_meta(STYLES)
	var frame: Transform2D = styles[CONTOUR].frame
	var plot_path: PackedVector2Array = frame * layout.outline
	if not Math.plot_encloses(lot, plot_path):
		return layout.merged({"error": "Переход выходит за пределы участка."})
	for id: int in [0] + compound_plan(house).volumes.keys():
		var body := compound_body(house, id)
		if body == null: continue
		var check_level := level if body in [first_body, last_body] else 0
		if not Geometry2D.intersect_polygons(clear, _compound_storey_outline(body, check_level)).is_empty():
			return layout.merged({"error": "Переход пересекает корпус."})
	var root := house.get_node_or_null(NodePath(COMPOUND_ROOT))
	if root != null:
		for piece in root.get_children():
			if not piece.has_meta(COMPOUND_FOOTPRINT): continue
			if not piece.has_meta(RAMPART) and absf(piece.position.y - elevation) >= COMPOUND_LINK_TOP_M + COMPOUND_LINK_DECK_M:
				continue
			if not Geometry2D.intersect_polygons(clear, piece.get_meta(COMPOUND_FOOTPRINT)).is_empty():
				return layout.merged({"error": "Переход пересекает существующий переход."})
	layout.merge({"first": first, "last": last, "last_station": last_station, "entry": entry, "walls": walls})
	if level > 0: return layout
	for fence in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(plot_path, fence).is_empty():
			return layout.merged({"error": "Переход пересекает ограду участка."})
	var support := _contour_foundation(plot_path)
	if support.is_empty() or float(support.high) > house.position.y - 0.02:
		return layout.merged({"error": "Для перехода нужна сухая опора ниже уровня пола."})
	layout["ground"] = support.low
	return layout


static func _compound_wall_outward(edge: PackedVector2Array, shell: PackedVector2Array) -> Vector2:
	var normal := edge[0].direction_to(edge[1]).orthogonal()
	var center := edge[0].lerp(edge[1], 0.5)
	return -normal if Geometry2D.is_point_in_polygon(center + normal * 0.05, shell) else normal


static func _compound_route(start: Vector2, end: Vector2, first_out: Vector2, last_out: Vector2,
		width: float, bend: bool) -> Dictionary:
	var path := PackedVector2Array([start, end])
	var delta := end - start
	if not bend or (absf(delta.cross(first_out)) < 0.001 and first_out.dot(last_out) < -0.9999):
		if delta.dot(first_out) < 0.6 or delta.dot(last_out) > -0.6:
			return {"error": "Между наружными стенами нужно свободное место для перехода."}
		return {"path": path}
	var run := width * 0.5 + 0.10
	if first_out.dot(last_out) < -0.9999:
		var lead := delta.dot(first_out) * 0.5
		if lead >= run:
			return {"path": PackedVector2Array([start, start + first_out * lead, end + last_out * lead, end])}
	else:
		var corner: Variant = Geometry2D.line_intersects_line(start, first_out, end, last_out)
		if corner != null and (Vector2(corner) - start).dot(first_out) >= run \
				and (Vector2(corner) - end).dot(last_out) >= run:
			return {"path": PackedVector2Array([start, corner, end])}
	return {"error": "Перед проёмами мало места для поворота. Выбери другие точки или уменьши ширину."}


static func _compound_passage_outline(centerline: PackedVector2Array, width: float, extend := 0.0) -> PackedVector2Array:
	var path := centerline.duplicate()
	path[0] += path[1].direction_to(path[0]) * extend
	path[-1] += path[-2].direction_to(path[-1]) * extend
	# One continuous polygon keeps the floor and roof closed at each corner.
	var polygons := Geometry2D.offset_polyline(path, width * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)
	return polygons[0] if polygons.size() == 1 else PackedVector2Array()


static func _compound_passage_walls(path: PackedVector2Array, shape: PackedVector2Array) -> Array[PackedVector2Array]:
	var walls: Array[PackedVector2Array] = []
	var start_dir := path[0].direction_to(path[1])
	var end_dir := path[-2].direction_to(path[-1])
	for i in shape.size():
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		# End caps are the thresholds. Only the corridor sides get walls.
		if (absf((a - path[0]).dot(start_dir)) < 0.002 and absf((b - path[0]).dot(start_dir)) < 0.002) \
				or (absf((a - path[-1]).dot(end_dir)) < 0.002 and absf((b - path[-1]).dot(end_dir)) < 0.002):
			continue
		var length := a.distance_to(b)
		if length < COMPOUND_LINK_WALL_MIN_M or length > Plot.MAX_FENCE_M: return []
		walls.append(PackedVector2Array([a, b]))
	return walls


static func _compound_has_landing(body: Node3D, level: int, center: Vector2, inward: Vector2, side: Vector2) -> bool:
	var upper := shared_room_layout(body.get_meta(STYLES))
	var layout := Rooms.storey_layout(upper, level)
	if upper.has(TOWER_SPIRAL):
		layout = layout.merged({"opening": Rooms.TowerStair.opening(upper[TOWER_SPIRAL])}, true)
	var profiles := Rooms.stair_profiles(Rooms.read(body), Rooms.read_stair(body), Rooms.read_basement(body),
		body.get_meta(Rooms.SHELL_STOREYS_META))
	return _compound_deck_supports(layout, profiles.get(level - 1, []), center, inward, side)


static func _compound_deck_supports(layout: Dictionary, stairs: Array, center: Vector2, inward: Vector2,
		side: Vector2) -> bool:
	var landing := Rooms.stair_strip(center + inward * 0.08, center + inward * 0.68, side)
	if layout.is_empty() or not Geometry2D.clip_polygons(landing, layout.deck).is_empty(): return false
	var opening: PackedVector2Array = layout.get("opening", PackedVector2Array())
	if not opening.is_empty() and not Geometry2D.intersect_polygons(landing, opening).is_empty(): return false
	for flight: Dictionary in stairs:
		if not Geometry2D.intersect_polygons(landing, Math.rectangle_points(flight.hole)).is_empty(): return false
	return true


static func compound_gallery_error(house: Node3D, upper_layout: Dictionary, profiles: Dictionary) -> String:
	for link: Dictionary in compound_plan(house).links:
		var level := int(link.get("level", 0))
		if level == 0 or (link.from.id != 0 and link.to.id != 0): continue
		var first := compound_wall(house, link.from)
		var last := compound_wall(house, link.to)
		if first == null or last == null: continue
		var a := _compound_wall_outline(house, first)
		var b := _compound_wall_outline(house, last)
		var along := a[0].direction_to(a[1])
		var start := a[0] + along * float(link.from.station)
		var other := b[0].direction_to(b[1])
		var end := b[0] + other * float(link.to.get("station", (start - b[0]).dot(other)))
		var at_start: bool = link.from.id == 0
		var center := start if at_start else end
		var edge := a if at_start else b
		var inward := -_compound_wall_outward(edge, _compound_storey_outline(house, level))
		if not _compound_deck_supports(Rooms.storey_layout(upper_layout, level),
				profiles.get(level - 1, []), center, inward, inward.orthogonal() * float(link.width) * 0.5):
			return "Оставь свободный пол перед проёмом перехода."
	return ""


func _complete_compound(lot: Dictionary, result: Dictionary) -> Dictionary:
	if not result.has("node") or not result.node.get_meta(STYLES, {}).has(COMPOUND): return result
	var issue := _build_compound(lot, result.node)
	if issue.is_empty(): return result
	result.node.free()
	return {"error": issue}


func _build_compound(lot: Dictionary, house: Node3D) -> String:
	var plan := compound_plan(house)
	var root := Node3D.new()
	root.name = COMPOUND_ROOT
	house.add_child(root)
	var host_styles: Dictionary = house.get_meta(STYLES)
	for volume: Dictionary in plan.volumes.values():
		var issue := compound_volume_error(lot, house, volume)
		if not issue.is_empty(): return issue
		var height := compound_volume_height(volume)
		var points := compound_outline(volume)
		var contour := {"frame": host_styles[CONTOUR].frame, "points": points}
		var interior: Dictionary = volume.get("interior", {})
		var opening: PackedVector2Array = interior.get("opening", PackedVector2Array())
		if not opening.is_empty(): contour[FLOOR_OPENING] = opening
		if volume.has("round_facing"): contour[COMPOUND_ROUND_PROFILE] = _round_tower_profile(volume)
		var styles := {HOUSE_PHASE: HousePhase.ROOF, "floor_heights_m": PackedFloat32Array([height]),
			"stone_apron": false, CONTOUR: contour}
		if volume.has("upper_floor_m"):
			var upper: float = volume.upper_floor_m
			var levels := compound_volume_levels(volume)
			if height < compound_min_height(volume) - 0.001: return "Для каждого верхнего этажа нужно не меньше 2,5 м высоты."
			var heights := PackedFloat32Array([upper])
			for level in range(1, levels): heights.append((height - upper) / (levels - 1))
			styles.floor_heights_m = heights
			contour[UPPER_CONTOUR] = {"points": points}
			if contour.has(COMPOUND_ROUND_PROFILE):
				contour[UPPER_CONTOUR][COMPOUND_ROUND_PROFILE] = contour[COMPOUND_ROUND_PROFILE]
				contour[TOWER_LEVELS] = levels
			contour[UPPER_FLOOR] = points
		var room_plan: Variant = interior.get("rooms")
		if volume.has("round_facing"):
			var radius := float(volume.get("spiral_radius", Rooms.TowerStair.DEFAULT_RADIUS))
			var spiral := compound_spiral_profile(volume, radius)
			if volume.has("spiral_radius"):
				var stairs_error := compound_spiral_error(volume, radius)
				if not stairs_error.is_empty(): return stairs_error
				contour[TOWER_SPIRAL] = spiral
			var rooms_style := int(volume.get("tower_rooms", 0))
			if rooms_style > 0 and room_plan == null:
				var half_hall := radius + 0.55
				if float(contour[COMPOUND_ROUND_PROFILE].radius) < half_hall + 2.5:
					return "Увеличь башню, чтобы с обеих сторон лестницы поместились комнаты."
				var layout := Rooms.round_tower_room_plan(points, spiral.center, spiral.facing,
					half_hall, styles.floor_heights_m, rooms_style == 2)
				if layout.has("error"): return layout.error
				room_plan = layout.rooms
		var profile: Dictionary = volume.get("roof", {"guardrail": true} if volume.tower else {}).duplicate()
		profile.erase(ROOF_RAMPART_PORTS)
		var rampart_ports := _compound_rampart_ports(plan, volume.id)
		if not rampart_ports.is_empty(): profile[ROOF_RAMPART_PORTS] = rampart_ports
		styles[CONTOUR_ROOF] = profile
		var shell := _make_contour_house(lot, {}, styles, null, {}, [], 0, house.position.y)
		if shell.has("error"): return shell.error
		var linked := with_shared_interior(shell.node, null, room_plan, false, interior)
		shell.node.free()
		if linked.has("error"): return linked.error
		var part: Node3D = linked.node
		part.name = "Корпус%d" % volume.id
		part.transform = house.transform.affine_inverse() * part.transform
		root.add_child(part)
	var entries := {}
	for link: Dictionary in plan.links:
		if link.get("kind", "") == RAMPART:
			var rampart := compound_rampart_layout(lot, house, link)
			if rampart.has("error"): return rampart.error
			var gate: Dictionary = link.get(RAMPART_GATE, {})
			var opening := {}
			if not gate.is_empty():
				opening = rampart_gate_opening(rampart, gate, house.get_meta(STYLES)[CONTOUR].frame)
				if opening.has("error"): return opening.error
			var wall := Plot.make_rampart(rampart.strip, float(rampart.base) - house.position.y, rampart.elevation, false, opening)
			if wall == null: return "Не удалось собрать настил крепостной стены."
			wall.set_meta(RAMPART, true)
			wall.set_meta(COMPOUND_FOOTPRINT, rampart.outline)
			root.add_child(wall, true)
			continue
		var layout := compound_link_layout(lot, house, link)
		if layout.has("error"): return layout.error
		var corridor := _make_compound_link(layout, house.position.y)
		if corridor == null: return "Не удалось собрать настил перехода."
		root.add_child(corridor, true)
		entries[corridor] = layout.entry
		if not _make_compound_port(layout.first, link.from.station, link.width) \
				or not _make_compound_port(layout.last, layout.last_station, link.width):
			return "Не удалось открыть проход в стене."
	for volume: Dictionary in plan.volumes.values():
		if not volume.has("interior"): continue
		var part := compound_body(house, volume.id)
		var issue := Rooms.room_access_error(Rooms.read(part), part.get_meta(Rooms.SHELL_META),
			shared_room_layout(part.get_meta(STYLES)), compound_room_landings(part))
		if not issue.is_empty(): return issue
	_configure_compound_cutaway(house, root, entries)
	return ""


func _configure_compound_cutaway(house: Node3D, root: Node3D, entries: Dictionary) -> void:
	var cutaway := house.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	if cutaway == null: return
	cutaway.connected_cover_paths.clear()
	cutaway.connected_entry_outlines.clear()
	for sensor in cutaway.get_children():
		if sensor.has_meta(EmberCutawayVolume.CONNECTED_BRANCH): sensor.free()
	if root.get_child_count() == 0: return
	root.set_meta(EmberCutawayVolume.CONNECTED_BRANCH, true)
	var outlines: Array[PackedVector2Array] = [house.get_meta(Rooms.SHELL_META)]
	for part in root.get_children():
		if part.has_meta(Rooms.SHELL_META):
			var outline: PackedVector2Array = part.get_meta(Rooms.SHELL_META)
			outlines.append(outline)
			var old := part.get_node_or_null("ВнутриДома") as EmberCutawayVolume
			if old != null: old.free()
			var storeys: PackedFloat32Array = part.get_meta(Rooms.SHELL_STOREYS_META)
			var elevation := 0.0
			for level in storeys.size():
				_add_room_sensors(cutaway, _compound_storey_outline(part, level), storeys[level], elevation, true)
				elevation += storeys[level]
			_append_connected_cover(cutaway, part.get_node_or_null("PlotRoof"))
			for mesh in part.find_children("Потолок*", "MeshInstance3D", true, false):
				cutaway.connected_cover_paths.append(cutaway.get_path_to(mesh))
			continue
		if not entries.has(part): continue
		var expanded: PackedVector2Array = entries[part]
		_add_room_sensors(cutaway, expanded, COMPOUND_LINK_HEAD_M, part.position.y, true)
		_append_connected_cover(cutaway, part.get_node_or_null("КрышаПерехода"))
		for i in range(outlines.size() - 1, -1, -1):
			var merged := Geometry2D.merge_polygons(expanded, outlines[i])
			if merged.size() != 1: continue
			expanded = merged[0]
			outlines.remove_at(i)
		outlines.append(expanded)
	cutaway.connected_entry_outlines = outlines


static func _append_connected_cover(cutaway: EmberCutawayVolume, cover: Node) -> void:
	if cover == null: return
	for mesh in cover.find_children("*", "MeshInstance3D", true, false):
		cutaway.connected_cover_paths.append(cutaway.get_path_to(mesh))


func _make_compound_port(wall: Node3D, station: float, width: float) -> bool:
	var options := {"center": station, "width": width, "height": 2.18, "bottom": 0.0}
	return _replace_compound_wall(wall, Plot.WALL_PASSAGE, options)


func _replace_compound_wall(wall: Node3D, kind: int, options: Dictionary) -> bool:
	var material := Plot.window_wall_finish(wall)
	var fresh := Plot.remake_opening_wall(wall, options, material.color, material.finish, 1.0, null, kind)
	if fresh == null: return false
	for key in wall.get_meta_list():
		if key not in [Plot.OPENING_META, COMPOUND_PORT]: fresh.set_meta(key, wall.get_meta(key))
	if kind == Plot.WALL_PASSAGE: fresh.set_meta(COMPOUND_PORT, true)
	_copy_house_wall_sides(wall, fresh)
	var parent := wall.get_parent()
	wall.free()
	parent.add_child(fresh)
	return true


static func _make_compound_link(layout: Dictionary, floor_height: float) -> Node3D:
	var shape: PackedVector2Array = layout.outline
	var stone := Plot.wall_finish(Color("b7aa96"), 2, 1.0)
	var root := Node3D.new()
	root.name = "Переход"
	root.position.y = layout.elevation
	root.set_meta(Plot.LEVEL_META, layout.level)
	root.set_meta(COMPOUND_FOOTPRINT, shape)
	var base := float(layout.ground) - floor_height - 0.12 if layout.level == 0 else -COMPOUND_LINK_DECK_M
	var deck := Plot.make_polygon_slab("Настил", shape, base, 0.0, stone)
	var roof := Plot.make_polygon_slab("КрышаПерехода", shape, COMPOUND_LINK_HEAD_M, COMPOUND_LINK_TOP_M, stone)
	if deck == null or roof == null:
		if deck != null: deck.free()
		if roof != null: roof.free()
		root.free()
		return null
	root.add_child(deck)
	root.add_child(roof)
	var flat := func(point: Vector2): return Vector3(point.x, 0.0, point.y)
	var neighbors: Array[Node3D] = []
	for edge: PackedVector2Array in layout.walls:
		var wall := Plot.make_wall(edge[0], edge[1], Plot.WALL_SOLID, flat, 1.0, 0.0, false,
			neighbors, {}, Color("b7aa96"), 2, 0.16, null, COMPOUND_LINK_WALL_MIN_M, COMPOUND_LINK_HEAD_M)
		if wall == null:
			root.free()
			return null
		root.add_child(wall, true)
		neighbors.append(wall)
	return root


func _plot_point_to_props(at: Vector2) -> Vector2:
	var world := at + origin
	var local := props.to_local(Vector3(world.x, 0, world.y))
	return Vector2(local.x, local.z)


func make_house_apron(house: Node3D, lot: Dictionary, outline: PackedVector2Array,
		floor_y: float, entry := Transform3D.IDENTITY, approach: Node3D = null, finish := {}) -> Node3D:
	var styles: Dictionary = house.get_meta(STYLES, {})
	if not styles.get("stone_apron", true): return null
	var bounds := PackedVector2Array()
	for point in Math.plan_controls(lot):
		bounds.append(_plot_point_to_props(point))
	var grade := func(at: Vector2) -> Vector3: return construction_floor(coords(props.to_global(Vector3(at.x, 0, at.y))))
	if entry == Transform3D.IDENTITY: entry = entrance_frame(house)
	if approach == null: approach = house.get_node_or_null("Подход") as Node3D
	var route := PackedVector2Array()
	if approach != null:
		for point: Vector2 in approach.get_meta("walk_points_m", PackedVector2Array()):
			route.append(_plot_point_to_props(point))
	var paving := Apron.Paving.DEFAULT.merged(styles.get(Apron.FINISH, {}) if finish.is_empty() else finish, true)
	var apron := Apron.make(house, outline, bounds, grade, floor_y,
		{"entry": entry, "route": route, "approach": approach, "finish": paving})
	if apron != null: apron.set_meta(Apron.PROFILE, {"points": outline, "floor_y": floor_y})
	return apron


func stage_apron_connection(house: Node3D, lot: Dictionary, approach: Node3D, changes: Array[Dictionary],
		entry := Transform3D.IDENTITY) -> void:
	var old := house.get_node_or_null(NodePath(Apron.NAME))
	if old == null or not old.has_meta(Apron.PROFILE): return
	var profile: Dictionary = old.get_meta(Apron.PROFILE)
	var apron := make_house_apron(house, lot, profile.points, profile.floor_y, entry, approach)
	if apron != null: changes.append({"parent": house, "added": apron, "removed": old})


func with_shared_interior(old: Node3D, previous: Node3D = null, plan_override: Variant = null,
		preserve_basement := false, interior := {}) -> Dictionary:
	for child in old.get_children():
		if child.has_meta(ROUND_PART): return {"error": "Подключение комнат к отдельному корпусу ещё не доступно."}
		if child is Node3D and Facade.wall_module(child) != null and Plot.placed_opening_kind(child) != Plot.WALL_SOLID:
			return {"error": "Перед разметкой комнат согласуй проходы авторских секций."}
	var styles: Dictionary = old.get_meta(STYLES)
	var phased := styles.has(HOUSE_PHASE)
	var floor_only: bool = styles.get(HOUSE_PHASE, -1) == HousePhase.FLOOR
	var settings := house_settings(styles)
	var floor := old.get_node_or_null("PlotFloor") as Node3D
	if floor == null or (not phased and not old.has_node("PlotRoof")):
		return {"error": "Для комнат нужны пол и крыша корпуса."}
	if Layout.has_wing(settings):
		return {"error": "Общий интерьер с пристройкой пока не поддерживается."}
	if old.has_node(NodePath(Rooms.ENTRY)):
		return {"error": "У этого дома уже есть сохранённый интерьер в отдельной сцене."}
	if old.has_meta(Rooms.SHELL_META) and previous == null:
		return {"error": "У этого дома уже есть комнаты."}
	var contour: Dictionary = styles.get(CONTOUR, {})
	if not contour.is_empty():
		for level in contour_wall_storeys(styles):
			if float(contour_storey(contour, level).get("corner_radius", 0.0)) > 0.0:
				return {"error": "Комнаты по скруглённым стенам пока недоступны."}
	if not phased and styles.has(CONTOUR) and has_upper_floor(styles) and contour_storey(contour, 1).is_empty():
		return {"error": "Сначала замкните наружные стены второго этажа."}
	var upper_layout := shared_room_layout(styles)
	var size := Vector2(settings.width_m, settings.depth_m)
	var outline := house_corners(size, settings.corner_offsets_m)
	var frame := old.transform * floor.transform
	var levels := int(settings.floors)
	if not contour.is_empty():
		outline = contour.points
		levels = contour_storeys(styles)
		# Contour coordinates are authored in the plot frame, while the slab is built in Props.
		var grid: Transform2D = contour.frame
		var anchor := _plot_point_to_props(grid.origin)
		var right := _plot_point_to_props(grid * Vector2.RIGHT) - anchor
		var forward := _plot_point_to_props(grid * Vector2.DOWN) - anchor
		frame = Transform3D(Basis(Vector3(right.x, 0.0, right.y), Vector3.UP, Vector3(forward.x, 0.0, forward.y)),
			Vector3(anchor.x, frame.origin.y, anchor.y))
	var house := old.duplicate() as Node3D
	var from_old := frame.affine_inverse() * old.transform
	house.transform = frame
	for child in house.get_children():
		if child is Node3D: child.transform = from_old * child.transform
	_replace_room_deck(house, upper_layout)
	# Meet the underside of the finished room floor; both slabs previously occupied the same space.
	house.get_node("PlotFloor").position.y -= Rooms.FLOOR_THICKNESS_M
	var wall := entrance_wall(house)
	if (wall == null and not phased) or (wall != null and not wall.has_node("НаружнаяДверь/SwingLeaf/DoorPanelShape")
			and not Rooms.animate_facade_door(wall, Plot.placed_opening_options(wall, 1.0))):
		house.free()
		return {"error": "Для прохода нужна обычная одностворчатая входная дверь."}
	if wall != null:
		var entrance := house.transform.affine_inverse() * entrance_frame(house)
		var inside := entrance.origin - entrance.basis.z * 0.45
		var entry := Vector2(inside.x, inside.z)
		if not Geometry2D.is_point_in_polygon(entry, outline):
			house.free()
			return {"error": "У входной двери должно быть место внутри контура дома."}
		house.set_meta(Rooms.SHELL_ENTRY_META, entry)
	var storeys := PackedFloat32Array()
	for level in levels:
		storeys.append(Plot.wall_height(wall) if level == 0 and wall != null else Plot.storey_height(styles, level))
	var plan: Array = Rooms.read(previous) if previous != null else []
	if plan_override != null: plan = plan_override.duplicate(true)
	if floor_only and plan.size() == 1: plan[0].points = outline.duplicate()
	if previous != null and plan_override == null and levels >= 3:
		_align_third_storey_room(plan, previous, contour_storey(contour, 2).points)
	for level in levels:
		var layout := Rooms.storey_layout(upper_layout, level)
		if not layout.is_empty() and (not phased or layout.walls.is_empty()): continue
		if plan.any(func(room: Dictionary): return int(room.level) == level): continue
		var boundary := Rooms.shell_at(level, outline, upper_layout)
		plan.append({"points": boundary.duplicate(), "level": level,
			"height_m": Rooms.room_height(level, Rooms.STOREY_HEIGHT, storeys), "floor": 0, "ceiling": 0, "items": []})
	for room: Dictionary in plan:
		var level: int = room.get("level", 0)
		if level >= 0 and not Geometry2D.clip_polygons(Rooms.outline(room), Rooms.shell_at(level, outline, upper_layout)).is_empty():
			house.free()
			return {"error": "В новом контуре этажа не помещается существующая комната."}
	var stair: Dictionary = Rooms.read_stair(previous) if previous != null else interior.get("stair", {})
	var basement: Dictionary = Rooms.read_basement(previous) if previous != null else interior.get("basement", {})
	var changed_heights: bool = not interior.is_empty() or (
		previous != null and storeys != previous.get_meta(Rooms.SHELL_STOREYS_META, storeys))
	var depth := float(basement.get("depth", Rooms.STOREY_HEIGHT))
	var profiles := {}
	if changed_heights:
		Rooms.update_storey_room_heights(plan, storeys)
		profiles = Rooms.stair_profiles(plan, stair, basement, storeys)
		var issue: String = profiles.get("error", "")
		if issue.is_empty(): issue = Rooms.window_layout_error(plan, depth, storeys)
		if issue.is_empty(): issue = Rooms.wall_items_error(plan, depth)
		if not issue.is_empty():
			house.free()
			return {"error": issue}
	var rooms := Rooms.build(plan, stair, basement, outline, storeys, upper_layout, not house.has_node("PlotRoof"), floor_only)
	if rooms == null:
		house.free()
		return {"error": "Не удалось подогнать план комнат под фасад."}
	if previous != null:
		var hatch_error := Rooms.keep_basement_hatches(previous.get_node_or_null(NodePath(Rooms.NAME)), rooms, plan)
		if not hatch_error.is_empty():
			rooms.free()
			house.free()
			return {"error": hatch_error}
	house.add_child(rooms)
	house.set_meta(Rooms.SHELL_META, outline)
	house.set_meta(Rooms.SHELL_FLOORS_META, levels)
	house.set_meta(Rooms.SHELL_STOREYS_META, storeys)
	if preserve_basement:
		var slab := previous.get_node_or_null("PlotFloor")
		if slab == null: slab = previous.get_node_or_null("Цоколь")
		if slab != null:
			house.get_node("PlotFloor").free()
			var inherited := house.get_node_or_null(NodePath(slab.name))
			if inherited != null: inherited.free()
			house.add_child(slab.duplicate())
	close_house_plinth_joint(house)
	if floor_only: return {"node": house}

	if changed_heights:
		var roof := house.get_node_or_null("PlotRoof") as Node3D
		var chimney := Rooms.flues(plan, roof, profiles, depth, storeys, Rooms.flue_facade_openings(house))
		if chimney.has("error"):
			house.free()
			return chimney
		var inherited := house.get_node_or_null(NodePath(Rooms.FLUES))
		if inherited != null: inherited.free()
		if chimney.node != null:
			house.add_child(chimney.node)
			for detail in Rooms.decorative_chimney(roof): detail.visible = false

	var cutaway := EmberCutawayVolume.new()
	cutaway.name = "ВнутриДома"
	cutaway.collision_layer = 0
	cutaway.collision_mask = 2
	cutaway.monitorable = false
	if levels > 1: cutaway.upper_storey_y = storeys[0]
	house.add_child(cutaway)
	var height := Rooms.level_height(levels, Rooms.STOREY_HEIGHT, storeys)
	if contour.is_empty() and settings.corner_offsets_m.is_empty():
		var sensor := CollisionShape3D.new()
		sensor.position = Vector3(size.x * 0.5, height * 0.5, size.y * 0.5)
		var volume := BoxShape3D.new()
		volume.size = Vector3(size.x - 0.16, height, size.y - 0.16)
		sensor.shape = volume
		cutaway.add_child(sensor)
	else:
		_add_shell_room_sensors(cutaway, outline, levels, Rooms.STOREY_HEIGHT, storeys, upper_layout)
	var cover := room_cover_paths(house.get_node_or_null("PlotRoof"), cutaway, rooms)
	cutaway.roof_path = cover.roof_path
	cutaway.ceiling_paths = cover.ceiling_paths
	return {"node": house}


static func shared_room_layout(styles: Dictionary) -> Dictionary:
	var contour: Dictionary = styles.get(CONTOUR, {})
	var upper: PackedVector2Array = contour.get(UPPER_CONTOUR, {}).get("points", PackedVector2Array())
	if styles.has(HOUSE_PHASE) and has_upper_floor(styles):
		var layout := {"walls": upper, "deck": upper_floor_outline(styles),
			"finish": contour.get(UPPER_FLOOR_FINISH, {})}
		if contour.has(FLOOR_OPENING): layout.opening = contour[FLOOR_OPENING]
		if contour.has(TOWER_SPIRAL): layout[TOWER_SPIRAL] = contour[TOWER_SPIRAL]
		var roof: Dictionary = styles.get(CONTOUR_ROOF, {})
		if roof.get(ROOF_LANDING, false) and layout.has(TOWER_SPIRAL):
			layout[ROOF_LANDING] = float(roof.get("deck_height_m", CONTOUR_ROOF_THICKNESS))
		if contour.has(TOWER_LEVELS):
			var higher := {}
			for level in range(2, int(contour[TOWER_LEVELS])):
				higher[level] = {"walls": upper, "deck": layout.deck}
			layout["higher_storeys"] = higher
		if contour.has(THIRD_STOREY):
			var third: Dictionary = contour[THIRD_STOREY]
			layout.higher_storeys = {2: {"walls": third.walls.points, "deck": third.deck}}
		return layout
	if upper.is_empty(): return {}
	if not contour.has(UPPER_FLOOR) and (upper == contour.points or (
			Geometry2D.clip_polygons(contour.points, upper).is_empty()
			and Geometry2D.clip_polygons(upper, contour.points).is_empty())):
		return {}
	return {"walls": upper, "deck": upper_floor_outline(styles)}


static func _replace_room_deck(house: Node3D, upper_layout: Dictionary) -> void:
	var styles: Dictionary = house.get_meta(STYLES, {})
	var levels := contour_storeys(styles) if styles.has(CONTOUR) else 3
	for level in range(1, levels):
		var deck := house.get_node_or_null("PlotFloor%d" % (level + 1))
		if deck == null: continue
		if Rooms.storey_layout(upper_layout, level).is_empty():
			deck.free()
		else:
			# Interior generation owns the slab with the stair opening. Keep the terrace rails.
			deck.get_node("Surface").free()
			deck.get_node("SurfaceShape").free()


static func _align_third_storey_room(plan: Array, previous: Node3D, outline: PackedVector2Array) -> void:
	var saved: Dictionary = previous.get_meta(STYLES).get(CONTOUR, {})
	var walls := contour_storey(saved, 2)
	if walls.is_empty() or walls.points == outline: return
	var rooms := plan.filter(func(room: Dictionary): return room.level == 2)
	if rooms.size() != 1: return
	var room: Dictionary = rooms[0]
	for key in ["items", "wall_items", "passages", "wall_finishes", "windows", "railings", "balcony_exit"]:
		if room.has(key) and not room[key].is_empty(): return
	var before := Rooms.outline(room)
	if not Geometry2D.clip_polygons(before, walls.points).is_empty() or not Geometry2D.clip_polygons(walls.points, before).is_empty():
		return
	if not room.has("floor_origin"): room.floor_origin = Rooms.bounds(before).position
	room.points = outline.duplicate()


static func _add_shell_room_sensors(cutaway: EmberCutawayVolume, outline: PackedVector2Array,
		levels: int, depth: float, storeys: PackedFloat32Array, upper_layout: Dictionary) -> void:
	if upper_layout.is_empty():
		_add_room_sensors(cutaway, outline, Rooms.level_height(levels, depth, storeys))
		return
	for level in levels:
		var low := Rooms.level_height(level, depth, storeys)
		var high := Rooms.level_height(level + 1, depth, storeys)
		var shell := Rooms.shell_at(level, outline, upper_layout)
		if not shell.is_empty(): _add_room_sensors(cutaway, shell, high - low, low)


static func _add_room_sensors(cutaway: EmberCutawayVolume, outline: PackedVector2Array,
		height: float, low := 0.0, connected := false) -> void:
	var inset := Geometry2D.offset_polygon(outline, -0.08, Geometry2D.JOIN_MITER)
	for polygon in inset if not inset.is_empty() else [outline]:
		var sensor := CollisionPolygon3D.new()
		sensor.polygon = polygon
		sensor.depth = height
		sensor.rotation.x = PI * 0.5
		sensor.position.y = low + height * 0.5
		if connected: sensor.set_meta(EmberCutawayVolume.CONNECTED_BRANCH, true)
		cutaway.add_child(sensor)


static func room_cover_paths(roof: Node3D, cutaway: EmberCutawayVolume, rooms: Node3D) -> Dictionary:
	var roof_path := NodePath()
	var ceiling_paths: Array[NodePath] = []
	if roof != null:
		var meshes := roof.find_children("*", "MeshInstance3D", true, false)
		# Reveal finds the rest of PlotRoof at runtime, including generated trim.
		if not meshes.is_empty(): roof_path = NodePath("../PlotRoof/" + str(roof.get_path_to(meshes[0])))
	for piece in rooms.find_children("Потолок*", "MeshInstance3D", true, false):
		ceiling_paths.append(cutaway.get_path_to(piece))
	return {"roof_path": roof_path, "ceiling_paths": ceiling_paths}


static func close_house_plinth_joint(house: Node3D) -> void:
	var outline: PackedVector2Array = house.get_meta(Rooms.SHELL_META, PackedVector2Array()).duplicate()
	var slab := house.get_node_or_null("PlotFloor") as Node3D
	if slab == null or outline.size() < 3 or slab.has_node("ПримыканиеЦоколя"): return
	var surface := slab.get_node_or_null("Slab/Floor") as MeshInstance3D
	if surface == null: surface = slab.find_child("Surface", true, false) as MeshInstance3D
	if surface == null: return
	var pose := Rooms.node_under(surface, house)
	var box := pose * surface.get_aabb()
	if box.end.y >= -0.001: return
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	var by_contour: bool = house.get_meta(STYLES, {}).has(CONTOUR)
	var margin := Plot.WALL_DEPTH_M * 0.5 if by_contour else Plot.HOUSE_PLINTH_MARGIN
	var outer := Apron._offset(outline, margin)
	if outer.size() != outline.size(): return
	var joint := Node3D.new()
	joint.name = "ПримыканиеЦоколя"
	joint.transform = slab.transform.affine_inverse()
	var material := surface.get_active_material(0)
	# The interior floor fills the center. Close the exposed part below the perimeter walls.
	for i in outline.size():
		var j := (i + 1) % outline.size()
		var strip := PackedVector2Array([outline[i], outline[j], outer[j], outer[i]])
		var bottom := box.position.y if by_contour else box.end.y - 0.006
		var segment := Plot.make_polygon_slab("Цоколь", strip, bottom, 0.002, material)
		if segment != null: joint.add_child(segment, true)
	slab.add_child(joint, false, Node.INTERNAL_MODE_BACK)


static func round_part(house: Node3D, wall_name: StringName) -> Node3D:
	for child in house.get_children():
		if child.get_meta(ROUND_PART, {}).get("host", &"") == wall_name: return child as Node3D
	return null


func _rebuild_round_parts(lot: Dictionary, house: Node3D, existing: Node3D) -> String:
	if existing == null: return ""
	for child in existing.get_children():
		if not child.has_meta(ROUND_PART): continue
		var data: Dictionary = child.get_meta(ROUND_PART)
		var wall := house.get_node_or_null(NodePath(data.host)) as Node3D
		if wall == null or Plot.placed_opening_kind(wall) != Plot.WALL_PASSAGE:
			return "Сохраните стену и проход круглой пристройки."
		var result := make_round_part(lot, wall, Plot.placed_opening_options(wall, 1.0), data)
		if result.has("error"): return result.error
		result.node.name = child.name
		house.add_child(result.node)
	return ""


func make_round_part(lot: Dictionary, wall: Node3D, opening: Dictionary, settings: Dictionary) -> Dictionary:
	var house := wall.get_parent() as Node3D
	var styles: Dictionary = house.get_meta(STYLES, {})
	if not styles.has(CONTOUR) or house.has_meta(Rooms.SHELL_META) or wall.get_meta(Plot.LEVEL_META, 0) != 0:
		return {"error": "Выберите стену первого этажа дома по контуру."}
	if opening.is_empty() or not Plot.opening_fits(opening, Plot.wall_height(wall)) \
			or not Plot.opening_position_fits(opening, Plot.wall_end(wall)):
		return {"error": "Проход должен помещаться на стене."}
	var radius := clampf(float(settings.get("radius", 2.75)), 1.75, 6.0)
	var height := clampf(float(settings.get("height", 5.5)), 3.25, 12.0)
	var base_depth := clampf(float(settings.get("base_depth", 0.7)), Plot.WALL_DEPTH_M, 0.95)
	var roof_height := clampf(float(settings.get("roof_height", 2.5)), 0.75, 7.0)
	var inner := radius - Plot.WALL_DEPTH_M
	var base_radius := inner + base_depth
	var mouth := float(opening.width) * 0.5 + 0.08
	if mouth >= inner - 0.1: return {"error": "Увеличьте радиус для выбранного прохода."}
	var half_angle := asin(mouth / inner)
	var start := -PI * 0.5 + half_angle
	var sweep := TAU - 2.0 * half_angle
	var collar_start := Plot.wall_depth(wall) * 0.5 - 0.02
	var neck := collar_start + 1.18
	var center := Vector2(0.0, neck + inner * cos(half_angle))
	var side := sin(half_angle) * base_radius
	var collar_outer := maxf(mouth + 0.22, side)
	if float(opening.center) < collar_outer + 0.15 or float(opening.center) > Plot.wall_end(wall) - collar_outer - 0.15:
		return {"error": "Сдвиньте проход дальше от конца стены."}
	var rim := Plot.radial_path(base_radius, start, sweep)
	for i in rim.size(): rim[i] += center
	rim.append(Vector2(-collar_outer, collar_start))
	rim.append(Vector2(collar_outer, collar_start))
	var mount := wall.transform.translated_local(Vector3(float(opening.center), 0.0, 0.0))
	var frame := house.transform * mount
	var footprint := _round_part_plan(frame, rim)
	var base: Dictionary = styles[CONTOUR]
	var body_outline: PackedVector2Array = base.frame * contour_geometry(base).outline
	if not Geometry2D.intersect_polygons(footprint, body_outline).is_empty():
		return {"error": "Круглая пристройка пересекает другую часть корпуса."}
	for child in house.get_children():
		var part: Dictionary = child.get_meta(ROUND_PART, {})
		if part.is_empty() or part.host == wall.name: continue
		var other := _round_part_plan(house.transform * child.transform, part.rim)
		if not Geometry2D.intersect_polygons(footprint, other).is_empty():
			return {"error": "Круглые пристройки пересекаются."}
	for line in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(footprint, line).is_empty():
			return {"error": "Пристройка пересекает стену или ограду участка."}
	var roof_rim := Plot.radial_path(radius + Plot.ROOF_OVERHANG, 0.0, TAU)
	for i in roof_rim.size(): roof_rim[i] += center
	for point in footprint + _round_part_plan(frame, roof_rim):
		if not Math.plot_has_point(lot, point): return {"error": "Стены и свес пристройки должны помещаться на участке."}
	var ground := _contour_foundation(footprint)
	if ground.is_empty() or ground.high > frame.origin.y + 0.03 or frame.origin.y - ground.low > 1.15:
		return {"error": "Для пристройки нужна сухая опора на уровне пола корпуса."}
	var root := Node3D.new()
	root.name = "RoundPart_" + str(wall.name)
	root.transform = mount
	root.set_meta(ROUND_PART, {"host": wall.name, "radius": radius, "height": height,
		"base_depth": base_depth, "roof_height": roof_height, "rim": rim})
	var finish := Plot.window_wall_finish(wall)
	var masonry := Plot.wall_finish(finish.color, 2, 1.0)
	var body := StaticBody3D.new()
	body.name = "RoundWall"
	root.add_child(body)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(masonry)
	var lintel := float(opening.height) - 0.10
	Plot.add_tapered_round_wall(mesh, center, inner, base_radius, radius, start, sweep, 0.0, height, true)
	Plot.add_tapered_round_wall(mesh, center, inner, base_radius, radius, start + sweep, 2.0 * half_angle, lintel, height, false)
	var shell := Plot.finish_arc_mesh(body, "Surface", mesh)
	Plot.add_arc_collision(body, "Shape", shell.mesh)
	var floor_outline := rim.duplicate()
	floor_outline[-2].y = -0.025
	floor_outline[-1].y = -0.025
	var floor := Plot.make_polygon_slab("RoundFloor", floor_outline, float(ground.low) - frame.origin.y - 0.08,
		0.0, Plot.wall_finish(Color("b9ac92"), 0, 1.0))
	if floor == null:
		root.free()
		return {"error": "Не удалось собрать пол пристройки."}
	root.add_child(floor)
	var side_depth := collar_outer - mouth
	var collar_end := neck + 0.16
	for sign in [-1.0, 1.0]:
		var x := minf(sign * mouth, sign * (mouth + side_depth))
		Plot.add_wall_box(body, "Shoulder", Vector3(x, 0.0, collar_start), Vector3(x + side_depth, lintel, collar_end), masonry, 1.0)
	Plot.add_wall_box(body, "PassageCover", Vector3(-mouth - side_depth, lintel, collar_start),
		Vector3(mouth + side_depth, lintel + 0.16, collar_end), masonry, 1.0)
	var roof := Plot.make_contour_roof({"radius": radius, "angle": 0.0, "half": false}, roof_height,
		ROOF_COLORS[roof_color_index(styles)], 1.0)
	roof.position = Vector3(0.0, height, center.y)
	root.add_child(roof)
	return {"node": root}


func _round_part_plan(frame: Transform3D, boundary: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in boundary: result.append(coords(props.to_global(frame * Vector3(point.x, 0.0, point.y))))
	return result


func _finish_house_balconies(lot: Dictionary, house: Node3D, existing: Node3D) -> Dictionary:
	if existing != null:
		var error := rebuild_house_balconies(lot, house, existing)
		if not error.is_empty():
			house.free()
			return {"error": error}
	return {"node": house}


func rebuild_house_balconies(lot: Dictionary, house: Node3D, source: Node3D) -> String:
	for child in source.get_children():
		if not child.has_meta(BALCONY): continue
		var settings: Dictionary = child.get_meta(BALCONY)
		var host := house.get_node_or_null(NodePath(settings.host)) as Node3D
		var result := make_house_balcony(lot, host, settings) if host != null else {"error": "Пропала опорная стена."}
		if result.has("error"): return "Балкон: " + result.error
		var previous := house.get_node_or_null(NodePath(child.name))
		if previous != null: previous.free()
		result.node.name = child.name
		house.add_child(result.node)
	return ""


static func house_balcony(house: Node3D, host: StringName) -> Node3D:
	var wall := house.get_node_or_null(NodePath(host)) as Node3D
	if wall == null: return null
	var run := balcony_wall_run(wall)
	for child in house.get_children():
		var record: Dictionary = child.get_meta(BALCONY, {})
		if record.is_empty(): continue
		var other := house.get_node_or_null(NodePath(record.host)) as Node3D
		if other == null: continue
		var relative := wall.transform.affine_inverse() * other.transform
		if (relative.basis.x.x > 0.999 and absf(relative.origin.y) < 0.01 and absf(relative.origin.z) < 0.01
				and relative.origin.x >= run.x - 0.02 and relative.origin.x < run.y + 0.02): return child as Node3D
	return null


static func balcony_wall_run(wall: Node3D) -> Vector2:
	var start := 0.0
	var end := Plot.wall_end(wall)
	var inverse := wall.transform.affine_inverse()
	var spans: Array[Vector2] = []
	for part in wall.get_parent().get_children():
		if part == wall or not part is Node3D or not part.has_node("Wall"): continue
		if int(part.get_meta(Plot.LEVEL_META, 0)) != int(wall.get_meta(Plot.LEVEL_META, 0)): continue
		var frame: Transform3D = inverse * part.transform
		if frame.basis.x.x < 0.999 or absf(frame.origin.y) > 0.01 or absf(frame.origin.z) > 0.01: continue
		spans.append(Vector2(frame.origin.x, frame.origin.x + Plot.wall_end(part)))
	spans.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	for span in spans:
		if span.x <= end + 0.02 and span.y >= start - 0.02: end = maxf(end, span.y)
	spans.reverse()
	for span in spans:
		if span.x <= end + 0.02 and span.y >= start - 0.02: start = minf(start, span.x)
	return Vector2(start, end)


static func house_balcony_edges(wall: Node3D, settings: Dictionary) -> PackedVector3Array:
	var house := wall.get_parent() as Node3D
	var pose := house.transform * wall.transform
	var run := balcony_wall_run(wall)
	var center := lerpf(run.x, run.y, settings.station)
	var half := float(settings.width) * 0.5
	var z := Plot.wall_depth(wall) * 0.5 - 0.03
	return PackedVector3Array([pose * Vector3(center - half, 0, z), pose * Vector3(center + half, 0, z)])


func make_house_balcony(lot: Dictionary, wall: Node3D, settings: Dictionary) -> Dictionary:
	var house := wall.get_parent() as Node3D
	if int(wall.get_meta(Plot.LEVEL_META, 0)) == 0:
		return {"error": "Выбери стену выше первого этажа."}
	var run := balcony_wall_run(wall)
	var width: float = settings.width
	var depth: float = settings.depth
	var center := lerpf(run.x, run.y, settings.station)
	var first := center - width * 0.5
	var last := center + width * 0.5
	if first < run.x + BALCONY_END_MARGIN - 0.001 or last > run.y - BALCONY_END_MARGIN + 0.001:
		return {"error": "Балкон должен помещаться между углами выбранной стены."}
	var edges := house_balcony_edges(wall, settings)
	var a := coords(props.to_global(edges[0]))
	var b := coords(props.to_global(edges[1]))
	var along := a.direction_to(b)
	var outward := Vector2(-along.y, along.x)
	var outline := PackedVector2Array([a, b, b + outward * depth, a + outward * depth])
	var floor_y := edges[0].y - Plot.BALCONY_TOP
	var ceiling := floor_y + Plot.BALCONY_TOP + 1.05
	# Ignore the recessed mounting edge when checking adjacent walls.
	var exposed := PackedVector2Array([a + outward * 0.035, b + outward * 0.035, outline[2], outline[3]])
	for other in house.get_children():
		if other == wall or not other is Node3D or not other.has_node("Wall"): continue
		var relative: Transform3D = wall.transform.affine_inverse() * other.transform
		if (relative.basis.x.x > 0.999 and absf(relative.origin.y) < 0.01 and absf(relative.origin.z) < 0.01
				and relative.origin.x >= run.x - 0.02 and relative.origin.x + Plot.wall_end(other) <= run.y + 0.02):
			continue
		var pose: Transform3D = house.transform * other.transform
		if pose.origin.y + Plot.wall_height(other) <= edges[0].y + 0.02 or pose.origin.y >= ceiling: continue
		var wall_start := coords(props.to_global(pose.origin))
		var wall_end := coords(props.to_global(pose * Vector3(Plot.wall_end(other), 0, 0)))
		if wall_start.is_equal_approx(wall_end): continue
		var strip := _contour_strip(wall_start, wall_end, Plot.wall_depth(other) * 0.5)
		if not Geometry2D.intersect_polygons(exposed, strip).is_empty():
			return {"error": "Балкон упирается в соседнюю стену."}
	if not Math.plot_encloses(lot, outline): return {"error": "Балкон выходит за границу участка."}
	if settings.columns:
		var approach := house.get_node_or_null("Подход")
		var path: PackedVector2Array = approach.get_meta("walk_points_m", PackedVector2Array()) if approach != null else PackedVector2Array()
		for x: float in [0.375, width - 0.375]:
			var at := a + along * x + outward * (depth - 0.375)
			var base := Rect2(at - Vector2.ONE * 0.23, Vector2.ONE * 0.46)
			var footprint := Math.rectangle_points(base)
			if _wall_blocks_path(footprint, path): return {"error": "Опора попадает на подход к двери."}
			for obstacle in open_contour_outlines(lot.id):
				if not Geometry2D.intersect_polygons(footprint, obstacle).is_empty():
					return {"error": "Опора упирается в ограду или стену участка."}
	var deck_bottom := Plot.BALCONY_UNDERSIDE
	var floor_local := wall.position.y
	for piece in house.get_children():
		if piece.has_node("Cornice/Band") and is_equal_approx(piece.position.y, floor_local) \
				and piece.basis.z.is_equal_approx(wall.basis.z):
			deck_bottom = Plot.BALCONY_TOP - minf(0.125, float(piece.get_meta(Plot.TRIM_WIDTH_META, Plot.STOREY_BAND_WIDTH)) * 0.5)
			break
	var node := Plot.make_balcony(a, b, depth, settings.columns, dry, floor_y, 1.0, settings.rail, deck_bottom)
	if node == null: return {"error": "Под балконом нужно сухое место для опор."}
	node.transform = house.transform.affine_inverse() * node.transform
	node.set_meta(BALCONY, settings.merged({"host": wall.name}, true))
	if settings.has("link"):
		var opening: Dictionary = settings.get("opening_draft", {})
		if opening.is_empty(): opening = Plot.placed_opening_options(wall, 1.0)
		var frame := balcony_door_frame(house, wall, settings, opening)
		if frame == Transform3D.IDENTITY:
			node.free()
			return {"error": "Дверь должна открываться на свободный настил балкона."}
		Rooms.add_balcony_transition(node, (house.transform * node.transform).affine_inverse() * frame, settings.link, false)
		var saved: Dictionary = node.get_meta(BALCONY)
		saved.erase("opening_draft")
	node.set_meta(Plot.META, lot.id)
	node.set_meta(Plot.LEVEL_META, wall.get_meta(Plot.LEVEL_META, 1))
	return {"node": node}


static func balcony_door_fits(wall: Node3D, settings: Dictionary, opening: Dictionary) -> bool:
	if opening.is_empty() or float(opening.bottom) > 0.01: return false
	var run := balcony_wall_run(wall)
	var center := lerpf(run.x, run.y, settings.station)
	var clearance := float(settings.width) * 0.5 - 0.3 - float(opening.width) * 0.5
	return clearance > 0.0 and absf(float(opening.center) - center) <= clearance


func balcony_door_frame(house: Node3D, wall: Node3D, settings: Dictionary, opening: Dictionary) -> Transform3D:
	return door_frame(house, wall, opening) if balcony_door_fits(wall, settings, opening) else Transform3D.IDENTITY


func _inherit_yard_walls(lot: Dictionary, existing: Node3D, house: Node3D) -> String:
	if existing == null: return ""
	for old in existing.get_children():
		if not old.has_meta(YARD_WALL): continue
		var attachment: Dictionary = old.get_meta(YARD_WALL)
		var host := house.get_node_or_null(NodePath(attachment.host)) as Node3D
		if host == null: return "Пропала стена, к которой привязана стена двора."
		var result := make_yard_wall(lot, host, attachment, old)
		if result.has("error"): return result.error
		result.node.name = old.name
		house.add_child(result.node, true)
	return ""


func yard_wall_profile(lot: Dictionary, host: Node3D, attachment: Dictionary, existing: Node3D = null) -> Dictionary:
	var house := host.get_parent() as Node3D
	var span := Plot.wall_end(host)
	var depth: float = attachment.depth
	if host.has_meta(YARD_WALL) or not host.has_node("Wall"): return {"error": "Выберите стену корпуса."}
	var distance := float(attachment.fraction) * span
	var options := Plot.placed_opening_options(host, 1.0)
	var vector: Vector2 = attachment.vector
	if vector.length() < 1.25 or vector.length() > 8.0 or vector.y < vector.length() * 0.5:
		return {"error": "Проведите стену во двор под углом от 30° к фасаду. Длина от 1,25 до 8 м."}
	var margin := depth * 0.5 * vector.length() / vector.y + 0.10
	if distance < margin or distance > span - margin:
		return {"error": "Сдвиньте начало дальше от края стены."}
	if not options.is_empty() and absf(float(options.center) - distance) < Plot.opening_horizontal_margin(options) + margin:
		return {"error": "Начало попадает в проём."}
	for part in host.get_children():
		if part is Node3D and str(part.name).begins_with(str(Facade.MOUNT)):
			var bounds := Facade.mount_bounds(part)
			if distance + margin > bounds.position.x and distance - margin < bounds.end.x:
				return {"error": "Начало попадает на настенную деталь."}
	var start3 := house.transform * host.transform * Vector3(distance, 0.0, Plot.wall_depth(host) * 0.5 - 0.025)
	var tail := (house.transform * host.transform).basis * Vector3(vector.x, 0.0, vector.y)
	var start := coords(props.to_global(start3))
	var finish := coords(props.to_global(start3 + tail))
	var direction := start.direction_to(finish)
	var side := direction.orthogonal() * depth * 0.5
	var outward_3d := props.global_basis * (house.transform * host.transform).basis.z
	var outward := Vector2(outward_3d.x, outward_3d.z).normalized()
	# Recess the whole end face so an angled wall also meets the façade at both edges.
	start -= direction * absf(side.dot(outward)) / direction.dot(outward)
	var outline := PackedVector2Array([start - side, finish - side, finish + side, start + side])
	if not Math.plot_encloses(lot, outline): return {"error": "Стена выходит за границу участка.", "outline": outline}
	var low := INF
	var high := -INF
	var steps := ceili(vector.length() * 4.0)
	for i in steps + 1:
		for offset: Vector2 in [-side, side]:
			var ground := construction_floor(start.lerp(finish, float(i) / steps) + offset)
			if not ground.is_finite(): return {"error": "Стена должна стоять на сухой земле.", "outline": outline}
			low = minf(low, ground.y)
			high = maxf(high, ground.y)
	if high - low > 0.35: return {"error": "Для этой стены нужен перепад земли до 35 см.", "outline": outline}
	for wall in house.get_children():
		if wall == host or wall == existing or not wall is Node3D or not wall.has_node("Wall"): continue
		if int(wall.get_meta(Plot.LEVEL_META, 0)) != 0: continue
		var other: Transform3D = house.transform * wall.transform
		var other_span := Plot.wall_end(wall)
		var widest := Plot.wall_depth(wall) * 0.5
		var area := PackedVector2Array()
		for point in [Vector3(0, 0, -widest), Vector3(other_span, 0, -widest), Vector3(other_span, 0, widest), Vector3(0, 0, widest)]:
			area.append(coords(props.to_global(other * point)))
		if not Geometry2D.intersect_polygons(outline, area).is_empty():
			return {"error": "Стена пересекает другую стену дома.", "outline": outline}
	var approach := house.get_node_or_null("Подход") as Node3D
	if approach != null:
		var path: PackedVector2Array = approach.get_meta("walk_points_m", PackedVector2Array())
		if path.is_empty():
			var stairs := approach.get_node_or_null("Лестница") as Node3D
			var walk := approach.get_node_or_null("Дорожка") as Node3D
			if stairs != null and walk != null:
				var frame := props.global_transform * house.transform * approach.transform
				var threshold := props.to_global(entrance_frame(house).origin)
				path = PackedVector2Array([coords(frame * walk.position), coords(frame * stairs.position), coords(threshold)])
		if _wall_blocks_path(outline, path):
			return {"error": "Стена перекрывает дорожку к двери.", "outline": outline}
	return {"start": start, "finish": finish, "base": low - 0.025, "outline": outline}


func _wall_blocks_path(outline: PackedVector2Array, path: PackedVector2Array) -> bool:
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		if a.is_equal_approx(b): continue
		var edge := a.direction_to(b).orthogonal() * 0.62
		if not Geometry2D.intersect_polygons(outline, PackedVector2Array([a - edge, b - edge, b + edge, a + edge])).is_empty():
			return true
	return false


func make_yard_wall(lot: Dictionary, host: Node3D, attachment: Dictionary, previous: Node3D = null) -> Dictionary:
	var profile := yard_wall_profile(lot, host, attachment, previous)
	if profile.has("error"): return profile
	var house := host.get_parent() as Node3D
	var a := construction_floor(profile.start)
	var b := construction_floor(profile.finish)
	a.y = profile.base
	b.y = profile.base
	a = house.transform.affine_inverse() * a
	b = house.transform.affine_inverse() * b
	var wall: Node3D
	if previous == null:
		var flat := func(point: Vector2) -> Vector3: return Vector3(point.x, a.y, point.y)
		wall = Plot.make_wall(Vector2(a.x, a.z), Vector2(b.x, b.z), Plot.WALL_SOLID, flat, 1.0, a.y, false,
			[], {}, house_settings(house.get_meta(STYLES)).wall_color, 0, attachment.depth, null, 1.0, attachment.height)
		if wall == null: return {"error": "Не удалось собрать стену."}
		wall.name = "СтенаДвора"
		wall.set_meta(Plot.META, house.get_meta(HOUSE))
		wall.set_meta(Facade.WALL_SECTION, true)
	else:
		var rebuilt := _reshape_house_wall(previous, a, b, [], Vector2.INF, attachment.height)
		if rebuilt.has("error"): return rebuilt
		wall = rebuilt.node
		_copy_house_wall_sides(previous, wall)
	wall.set_meta(YARD_WALL, attachment.duplicate(true))
	return {"node": wall}


func _wing_cover(rect: Rect2, right: bool) -> Rect2:
	var eaves := 0.25
	var wall_face := Plot.WALL_DEPTH_M * 0.5
	# A small offset keeps the fascia from sharing the plane of the wing wall.
	var flush := wall_face + 0.002
	var left := eaves if right else flush
	var front := wall_face - 0.002
	return Rect2(rect.position + Vector2(-left, front),
		rect.size + Vector2(eaves + flush, eaves - front))


func _contour_wing_layout(styles: Dictionary) -> Dictionary:
	if int(styles.get("wing_side", 0)) == 0: return {}
	var contour: Dictionary = styles[CONTOUR]
	var shape := contour_geometry(contour)
	var rect := rectangular_contour_bounds(shape.get("outline", PackedVector2Array()))
	if not rect.has_area():
		return {"error": "Для примыкания этого крыла нужен прямоугольный корпус. Уберите крыло или сохраните его опорные стены."}
	var settings := house_settings(styles.merged({"width_m": rect.size.x, "depth_m": rect.size.y}, true))
	if not is_equal_approx(float(settings.wing_width_m), float(styles.get("wing_width_m", 2.0))):
		return {"error": "Оставьте не меньше метра свободной стены рядом с крылом."}
	settings.width_m = rect.size.x
	settings.depth_m = rect.size.y
	var frame: Transform2D = contour.frame
	var pose := frame.translated_local(rect.get_center())
	var wing_pose := pose * Transform2D(-Layout.wing_turn(settings) * PI * 0.5, Vector2.ZERO)
	var piece := Layout.wing_plan(settings)
	var slab := Layout.wing_rect(piece)
	var cover := _wing_cover(slab, int(piece.wing_side) == 1)
	# Overlap the joining wall slightly so polygon union is stable after rotation.
	var joined_slab := slab.grow_side(SIDE_TOP, 0.005)
	return {"settings": settings, "pose": pose, "footprint": Math.rectangle_points(joined_slab, wing_pose),
		"cover": Math.rectangle_points(cover, wing_pose)}


func _append_house_wing(house: Node3D, old: Node3D, settings: Dictionary, pose: Transform2D,
		surface: Callable, ground_low: float, floor_y: float) -> String:
	var wing_pose := pose * Transform2D(-Layout.wing_turn(settings) * PI * 0.5, Vector2.ZERO)
	var wing := Layout.wing_plan(settings)
	var rect := Layout.wing_rect(wing)
	var height := Plot.storey_height(settings, 0)
	var neighbors: Array[Node3D] = []
	for piece in house.get_children():
		if piece is Node3D and piece.has_node("Wall") and int(piece.get_meta(Plot.LEVEL_META, 0)) == 0:
			neighbors.append(piece)
	var main_door := entrance_wall(house)
	if main_door != null:
		var entry := door_frame(house, main_door, Plot.placed_opening_options(main_door, 1.0))
		if rect.grow(0.05).has_point(wing_pose.affine_inverse() * coords(props.to_global(entry.origin))):
			return "Пристройка закрывает главный вход. Выберите другую сторону."
	var wing_walls: Array[Node3D] = []
	var previous_walls: Array[Node3D] = []
	for side in [4, 5, 6]:
		var edge := Layout.edge(side, settings)
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		var direction := a.direction_to(b)
		if Vector2(-direction.y, direction.x).dot(Vector2(edge.normal.x, edge.normal.z)) < 0.0:
			a = edge.b
			b = edge.a
		var title := "WingWall%d" % side
		var previous := old.get_node_or_null(NodePath(title)) as Node3D if old != null else null
		var fresh: Node3D
		if previous == null:
			fresh = Plot.make_wall(pose * a, pose * b, Plot.WALL_SOLID, surface, 1.0, floor_y,
				false, neighbors, {}, settings.wall_color, 0, Plot.WALL_DEPTH_M, null, 1.0, height)
		else:
			var start: Vector3 = surface.call(pose * a)
			var end: Vector3 = surface.call(pose * b)
			start.y = floor_y
			end.y = floor_y
			var result := _reshape_house_wall(previous, start, end, neighbors, Vector2.INF, height)
			if result.has("error"): return result.error
			fresh = result.node
		if fresh == null: return "Не удалось состыковать стены пристройки."
		fresh.name = title
		_attach_wing_part(house, fresh)
		neighbors.append(fresh)
		wing_walls.append(fresh)
		previous_walls.append(previous)
	for index in wing_walls.size():
		if previous_walls[index] != null: _copy_house_wall_sides(previous_walls[index], wing_walls[index])
	var anchor: Vector3 = surface.call(wing_pose * rect.position)
	anchor.y = floor_y
	var margin := Plot.HOUSE_PLINTH_MARGIN
	var slab_offset := wing_pose.basis_xform(Vector2(0.0, margin * 2.0))
	var slab := Plot.make_rectangular_slab(anchor + Vector3(slab_offset.x, 0.0, slab_offset.y),
		rect.size - Vector2(0.0, margin * 2.0), 1.0, ground_low - floor_y - 0.16, 0.0, Color("727570"), margin)
	slab.name = "WingFoundation"
	slab.rotation.y = -wing_pose.get_rotation()
	_attach_wing_part(house, slab)
	var cover := _wing_cover(rect, int(wing.wing_side) == 1)
	var roof := Node3D.new()
	roof.name = "WingRoof"
	roof.set_meta(WING_ROOF_JOIN, true)
	roof.position = anchor + Vector3.UP * height
	roof.rotation.y = slab.rotation.y
	var body := StaticBody3D.new()
	body.name = "Roof"
	roof.add_child(body)
	# The lean-to closes against the main wall and drains toward its free edge.
	var front := cover.position.y - rect.position.y
	var back := cover.end.y - rect.position.y
	var width := cover.size.x * 0.5
	var shape := PackedVector2Array([Vector2(-front, -0.02), Vector2(-back, -0.08),
		Vector2(-back, 0.04), Vector2(-front, 0.28)])
	var deck := Plot.add_opening_prism(body, "Deck", shape, width, Plot.wall_material(settings.wing_roof_color), 1.0)
	if deck == null:
		roof.free()
		return "Не удалось собрать крышу пристройки."
	body.rotation.y = PI * 0.5
	body.position.x = cover.get_center().x - rect.position.x
	_attach_wing_part(house, roof)
	if old != null:
		for part in [roof, slab]:
			var previous := old.get_node_or_null(NodePath(part.name)) as Node3D
			if previous == null: continue
			var saved: Dictionary = old.get_meta(STYLES, {})
			var current: Dictionary = house.get_meta(STYLES, {})
			if part == slab or (saved.get("wing_roof_color", 0) == current.get("wing_roof_color", 0)
					and (int(current.get("wing_roof_color", 0)) > 0 or roof_color_index(saved) == roof_color_index(current))):
				Plot.copy_piece_finish(previous, part, Plot.FINISH_SURFACE)
	return ""


func _attach_wing_part(house: Node3D, part: Node3D) -> void:
	part.set_meta(WING_PART, true)
	part.set_meta(Plot.META, house.get_meta(HOUSE))
	house.add_child(part)


func _shape_house_geometry(house: Node3D, size: Vector2, corners: PackedVector2Array) -> void:
	var roof := house.get_node("PlotRoof") as Node3D
	var to_house := roof.transform
	var from_house := to_house.affine_inverse()
	for part: Node3D in house.get_children():
		if part.has_node("Wall"): continue
		for body in part.get_children():
			if not body is Node3D: continue
			for visual in body.get_children():
				if not visual is MeshInstance3D or visual.mesh == null: continue
				var frame: Transform3D = from_house * part.transform * body.transform * visual.transform
				var back := frame.affine_inverse()
				var mesh := ArrayMesh.new()
				for j in visual.mesh.get_surface_count():
					var arrays: Array = visual.mesh.surface_get_arrays(j)
					var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
					for i in points.size():
						var at := frame * points[i]
						var xz := Vector2(at.x, at.z)
						var mapped := _contour_point(xz, size, corners)
						points[i] = back * Vector3(mapped.x, at.y, mapped.y)
						if not normals.is_empty():
							var along := _contour_point(xz + Vector2.RIGHT, size, corners) - mapped
							var across := _contour_point(xz + Vector2.DOWN, size, corners) - mapped
							var gradient := Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(across.x, 0, across.y))
							normals[i] = (back.basis * gradient.inverse().transposed() * frame.basis * normals[i]).normalized()
					arrays[Mesh.ARRAY_VERTEX] = points
					if not normals.is_empty(): arrays[Mesh.ARRAY_NORMAL] = normals
					arrays[Mesh.ARRAY_TANGENT] = null
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
					mesh.surface_set_material(j, visual.mesh.surface_get_material(j))
				visual.mesh = mesh
				var collision := body.get_node_or_null(NodePath(str(visual.name) + "Shape")) as CollisionShape3D
				if collision != null:
					collision.transform = visual.transform
					collision.shape = mesh.create_trimesh_shape()


func _keep_house_details(old: Node3D, house: Node3D) -> String:
	var roof := house.get_node("PlotRoof") as Node3D
	var old_roof := old.get_node_or_null("PlotRoof") as Node3D if old != null else roof
	if old_roof == null or not old_roof.has_meta(Plot.ROOF_META): return "У дома нет редактируемого контура."
	var old_size: Vector2 = old_roof.get_meta(Plot.ROOF_META).get("size", Vector2.ZERO)
	var new_size: Vector2 = roof.get_meta(Plot.ROOF_META).size
	if old_size.x <= 0.0 or old_size.y <= 0.0: return "Не удалось прочитать размеры дома."

	var scale_xz := Vector3(new_size.x / old_size.x, 1.0, new_size.y / old_size.y)
	var from := old_roof.transform.affine_inverse()
	var old_offsets: PackedVector2Array = old.get_meta(STYLES, {}).get("corner_offsets_m", PackedVector2Array()) if old != null else PackedVector2Array()
	var new_offsets: PackedVector2Array = house.get_meta(STYLES, {}).get("corner_offsets_m", PackedVector2Array())
	var old_corners := house_corners(old_size, old_offsets)
	var new_corners := house_corners(new_size, new_offsets)
	var custom_outline := not old_offsets.is_empty() or not new_offsets.is_empty()
	var old_styles: Dictionary = old.get_meta(STYLES, {}) if old != null else house.get_meta(STYLES, {})
	var next_styles: Dictionary = house.get_meta(STYLES, {})
	var floors := int(next_styles.get("floors", roof.get_meta(Plot.LEVEL_META, 0) + 1))
	var old_floors := int(old_styles.get("floors", old_roof.get_meta(Plot.LEVEL_META, 0) + 1))
	var wall_pairs := {}
	var new_walls: Array[Node3D] = []
	var source := old.get_children() if old != null else house.get_children()
	for piece in house.get_children():
		if piece.has_node("Wall"):
			if old != null: piece.free()
			else: house.remove_child(piece)
			continue
		var previous := old.get_node_or_null(NodePath(piece.name)) as Node3D if old != null else null
		if previous != null:
			var trim_key := ""
			if piece.has_meta(Plot.HOUSE_PLINTH_META): trim_key = "plinth_style"
			elif piece.has_node("Column/CornerReturn"): trim_key = "corner_post_style"
			elif piece.has_node("Cornice/Band"): trim_key = "belt_style"
			var trim_changed: bool = not trim_key.is_empty() and old_styles.get(trim_key) != next_styles.get(trim_key)
			if not trim_changed and (piece != roof or (not next_styles.has("roof_texture") and roof_color_index(old_styles) == roof_color_index(next_styles))):
				Plot.copy_piece_finish(previous, piece, Plot.FINISH_SURFACE)
			Plot.copy_piece_finish(previous, piece, Plot.FINISH_FRAME)
			if piece == roof and (old_styles.has("roof_eave") or next_styles.has("roof_eave")):
				for path in ["Roof/Eaves", "Roof/EaveProfile"]:
					var eave := roof.get_node_or_null(path) as MeshInstance3D
					if eave != null: eave.material_override = null
	for child in source:
		var wall := child as Node3D
		if wall == null or wall.has_meta(WING_PART) or wall.has_meta(YARD_WALL) or not wall.has_node("Wall"): continue
		var old_span := Plot.wall_end(wall)
		if old_span <= 0.0: return "Сначала проверьте форму стены «%s»." % wall.name
		var first := from * wall.position
		var last := from * (wall.transform * Vector3(old_span, 0.0, 0.0))
		if not old_offsets.is_empty():
			first = _wall_parameter(first, old_size, old_corners)
			last = _wall_parameter(last, old_size, old_corners)
		first *= scale_xz
		last *= scale_xz
		if custom_outline:
			var a := _contour_point(Vector2(first.x, first.z), new_size, new_corners)
			var b := _contour_point(Vector2(last.x, last.z), new_size, new_corners)
			first = Vector3(a.x, first.y, a.y)
			last = Vector3(b.x, last.y, b.y)
		var level := int(wall.get_meta(Plot.LEVEL_META, 0))
		var vertical := Plot.storey_elevation(old_styles, old_floors) - Plot.storey_elevation(next_styles, floors) \
			+ Plot.storey_elevation(next_styles, level) - Plot.storey_elevation(old_styles, level)
		first.y += vertical
		last.y += vertical
		var start := roof.transform * first
		var end := roof.transform * last
		var result := _reshape_house_wall(wall, start, end, new_walls, Vector2.INF, Plot.storey_height(next_styles, level))
		if result.has("error"):
			if old == null:
				for piece in source:
					if piece.get_parent() == null: piece.free()
			return result.error
		var fresh: Node3D = result.node
		house.add_child(fresh)
		new_walls.append(fresh)
		wall_pairs[wall] = fresh
	for wall: Node3D in wall_pairs:
		_copy_house_wall_sides(wall, wall_pairs[wall])
		if old == null: wall.free()
	if old == null: return ""
	return _inherit_house_details(old, house, roof.transform * from)


func _inherit_house_details(old: Node3D, house: Node3D, movement: Transform3D, removed: Array[StringName] = []) -> String:
	for key in old.get_meta_list():
		if key != STYLES: house.set_meta(key, old.get_meta(key))
	house.name = old.name
	var before := entrance_frame(old)
	var after := entrance_frame(house)
	for child in old.get_children():
		if child.name == COMPOUND_ROOT: continue
		if old.has_meta(Rooms.SHELL_META) and child.name in [Rooms.NAME, &"ВнутриДома"]: continue
		if child.name == &"PlotRoof" and house.get_meta(STYLES, {}).has(HOUSE_PHASE): continue
		if house.get_meta(STYLES, {}).has(CONTOUR) and (child.has_meta(CONTOUR_TRIM)
				or child.has_node("Column/CornerReturn") or child.has_node("Cornice/Band")): continue
		if child.name in [&"Подход", Apron.NAME, CANOPY_SUPPORTS] or child.name in removed or child.has_meta(WING_PART) or child.has_meta(YARD_WALL) \
				or child.has_meta(BALCONY) or child.has_meta(ROUND_PART) or child.has_meta(CONTOUR_CORNER) \
				or house.has_node(NodePath(child.name)): continue
		if child.name in [Rooms.ENTRY, Rooms.RETURN]:
			if before == Transform3D.IDENTITY or after == Transform3D.IDENTITY: return "Не удалось сохранить связь с интерьером."
			var portal := child.duplicate() as Node3D
			portal.transform = after * before.affine_inverse() * old.transform * portal.transform
			house.add_child(portal)
		else:
			var detail := child.duplicate()
			if detail is Node3D:
				detail.transform = movement * detail.transform
			house.add_child(detail)
	return ""


func split_house_wall(wall: Node3D, at: float) -> Dictionary:
	var error := Facade.wall_split_error(wall, at)
	if not error.is_empty(): return {"error": error}
	var span := Plot.wall_end(wall)
	var pieces: Array[Node3D] = []
	for interval in [Vector2(0, at), Vector2(at, span)]:
		var result := _reshape_house_wall(wall, wall.transform * Vector3(interval.x, 0, 0),
			wall.transform * Vector3(interval.y, 0, 0), [], interval)
		if result.has("error"):
			for piece in pieces: piece.free()
			return result
		var fresh: Node3D = result.node
		fresh.set_meta(Facade.WALL_SECTION, true)
		for child in wall.get_node("Wall").get_children():
			if not str(child.name).begins_with("Corner"): continue
			var points := PackedVector3Array()
			if child is MeshInstance3D: points = child.mesh.get_faces()
			elif child is CollisionShape3D and child.shape is ConvexPolygonShape3D: points = child.shape.points
			if points.is_empty() or (points[0].x < span * 0.5) != is_zero_approx(interval.x): continue
			var corner := child.duplicate() as Node3D
			corner.position.x -= interval.x
			fresh.get_node("Wall").add_child(corner, true)
		_copy_house_wall_sides(wall, fresh)
		pieces.append(fresh)
	return {"pieces": pieces}


func _reshape_house_wall(wall: Node3D, start: Vector3, end: Vector3, neighbors: Array[Node3D],
		interval := Vector2.INF, new_height := 0.0, keep_wall_distances := false, join_shift := 0.0) -> Dictionary:
	var height := new_height if new_height > 0.0 else Plot.wall_height(wall)
	var wall_size := start.distance_to(end)
	var previous_size := Plot.wall_end(wall)
	if wall_size < 0.001 or previous_size < 0.001:
		return {"error": "У стены «%s» должна быть положительная длина." % wall.name}
	var slice := interval.is_finite()
	var factor := 1.0 if slice or keep_wall_distances else wall_size / previous_size
	var shift := -interval.x if slice else join_shift
	var compound_port := wall.has_meta(COMPOUND_PORT)
	var kind := Plot.WALL_SOLID if compound_port else Plot.placed_opening_kind(wall)
	var options := {} if compound_port else Plot.placed_opening_options(wall, 1.0)
	var offset := 0.0
	var module := Facade.wall_module(wall)
	var profile := {}
	if module != null:
		if slice or not is_zero_approx(join_shift):
			return {"error": "Перед разрезом или объединением верни обычную стену «%s»." % wall.name}
		profile = SceneAssets.metadata(module.scene_file_path).get("authoring", {})
		if profile.is_empty(): return {"error": "Исходная карточка секции «%s» отсутствует." % wall.name}
		var layout := Facade.wall_module_layout(profile, wall_size, height)
		if layout.has("error"): return {"error": "Стена «%s». %s" % [wall.name, layout.error]}
		kind = layout.kind
		options = layout.options
	elif not options.is_empty():
		var center: float = options.center
		options.center = center * factor + shift
		offset = options.center - center
		if slice and (center < interval.x or center > interval.y):
			kind = Plot.WALL_SOLID
			options.clear()
		elif not Plot.opening_fits(options, height) or not Plot.opening_position_fits(options, wall_size):
			return {"error": "У проёма на стене «%s» не хватает места." % wall.name}
	var insert := wall.get_node_or_null("Wall/FacadeWindow") as Node3D if kind == Plot.WALL_WINDOW else null
	if insert != null:
		insert = insert.duplicate() as Node3D
		insert.position.x += offset
	var material := Plot.window_wall_finish(wall)
	var surface := func(point: Vector2) -> Vector3: return Vector3(point.x, start.y, point.y)
	var section_min := 0.5 if wall.has_meta(Facade.WALL_SECTION) else 1.0
	var fresh := Plot.make_wall(Vector2(start.x, start.z), Vector2(end.x, end.z), kind, surface,
		1.0, start.y, false, neighbors, options, material.color, material.finish, Plot.wall_depth(wall), insert, section_min, height)
	if fresh == null:
		if insert != null: insert.free()
		return {"error": "Стена «%s» не помещается в новый контур." % wall.name}
	if module != null: Facade.fit_wall_module(fresh, module.duplicate() as Node3D, profile)
	fresh.name = wall.name
	fresh.set_meta(Plot.META, wall.get_meta(Plot.META))
	fresh.set_meta(Plot.LEVEL_META, wall.get_meta(Plot.LEVEL_META, 0))
	if kind == Plot.WALL_DOOR and wall.get_meta(SECONDARY_DOOR, false): fresh.set_meta(SECONDARY_DOOR, true)
	if wall.has_meta(Facade.WALL_SECTION): fresh.set_meta(Facade.WALL_SECTION, true)
	for group in [Plot.FINISH_SURFACE, Plot.FINISH_FRAME, Plot.FINISH_DOOR, Plot.FINISH_SHUTTERS, Plot.FINISH_PLANTER]:
		Plot.copy_piece_finish(wall, fresh, group)
	var animated := wall.get_node_or_null("НаружнаяДверь") as Node3D
	var door := wall.get_node_or_null("Wall/FacadeDoor") as Node3D if kind == Plot.WALL_DOOR else null
	if animated != null and kind == Plot.WALL_DOOR:
		if not Rooms.animate_facade_door(fresh, options):
			fresh.free()
			return {"error": "Не удалось сохранить анимированную дверь на стене «%s»." % wall.name}
		fresh.get_node("НаружнаяДверь").free()
		var entry := animated.duplicate() as Node3D
		entry.position.x += offset
		fresh.add_child(entry)
	elif door != null:
		var model := door.duplicate() as Node3D
		model.position.x += offset
		var body := fresh.get_node("Wall")
		body.get_node("DoorPanel").hide()
		for detail in body.get_children():
			if "Handle" in str(detail.name): detail.hide()
		body.add_child(model)
	for attachment in wall.get_children():
		if not attachment is Node3D or attachment.name in ["Wall", Facade.FRONT_FINISH, Facade.BACK_FINISH]: continue
		if attachment == animated: continue
		if slice and (attachment.position.x < interval.x or attachment.position.x > interval.y): continue
		var detail := attachment.duplicate() as Node3D
		detail.position.x = detail.position.x * factor + shift
		var mount := Facade.mount_bounds(detail)
		if mount.has_area() and (mount.position.x < -0.001 or mount.end.x > wall_size + 0.001 or mount.end.y > height + 0.001 \
				or Facade.opening_bounds(options).intersects(mount)):
			detail.free()
			fresh.free()
			return {"error": "Деталь «%s» мешает изменить стену «%s»." % [attachment.name, wall.name]}
		fresh.add_child(detail)
	return {"node": fresh}


func _copy_house_wall_sides(old: Node3D, fresh: Node3D) -> void:
	for sign in [1.0, -1.0]:
		var layer := old.get_node_or_null(NodePath(Facade.finish_name(sign))) as MeshInstance3D
		if layer == null: continue
		var result := Facade.finish_surface(fresh, sign, layer.material_override)
		if result != null:
			result.visible = Facade.wall_module(fresh) == null
			fresh.add_child(result)


func _foundation(pose: Transform2D, half: Vector2, corners := PackedVector2Array(), size := Vector2.ZERO) -> Dictionary:
	var low := INF
	var high := -INF
	for z in range(5):
		for x in range(7):
			var point := Vector2(lerpf(-half.x, half.x, x / 6.0), lerpf(-half.y, half.y, z / 4.0))
			if not corners.is_empty(): point = _contour_point(point + size * 0.5, size, corners) - size * 0.5
			var at := construction_floor(pose * point)
			if not at.is_finite(): return {}
			low = minf(low, at.y)
			high = maxf(high, at.y)
	return {"low": low, "high": high} if high - low <= 1.0 else {}


static func porch_options(house: Node3D) -> Dictionary:
	var styles: Dictionary = house.get_meta(STYLES, {})
	return {"style": 0, "width": 2.5, "depth": 1.0, "height": 2.625, "color": 0}.merged(styles.get("porch", {}), true)


func _approach_portico(house: Node3D, lot: Dictionary, entry: Transform3D, porch: Dictionary) -> Node3D:
	var half := float(porch.width) * 0.5
	var depth: float = porch.depth
	var lip := Plot.PORTICO_LIP
	var outline := PackedVector2Array()
	for corner: Vector2 in [Vector2(-half - lip, 0), Vector2(half + lip, 0),
			Vector2(half + lip, depth + lip), Vector2(-half - lip, depth + lip)]:
		var point := coords(props.to_global(entry * Vector3(corner.x, 0.0, corner.y)))
		outline.append(point)
	if not Math.plot_encloses(lot, outline): return null
	for wall in open_contour_outlines(lot.id):
		if not Geometry2D.intersect_polygons(outline, wall).is_empty(): return null
	var front := Rect2(-half - lip, porch.height, 2.0 * (half + lip), Plot.PORTICO_ROOF_THICKNESS)
	var to_entry := entry.affine_inverse() * house.transform
	for wall in house.get_children():
		if not wall is Node3D or not wall.has_node("Wall"): continue
		var face: Transform3D = to_entry * wall.transform
		if wall.has_meta(YARD_WALL):
			var pose: Transform3D = props.global_transform * house.transform * wall.transform
			var strip := _contour_strip(coords(pose.origin), coords(pose * Vector3(Plot.wall_end(wall), 0, 0)), Plot.wall_depth(wall) * 0.5)
			if not Geometry2D.intersect_polygons(outline, strip).is_empty(): return null
		elif face.basis.z.z > 0.99 and absf(face.origin.z + Plot.wall_depth(wall) * 0.5) < 0.09:
			var roof := Rect2(front.position - Vector2(face.origin.x, face.origin.y), front.size)
			if roof.intersects(Facade.opening_rect(wall)): return null
			for mount in wall.get_children():
				if mount is Node3D and str(mount.name).begins_with(str(Facade.MOUNT)):
					if roof.intersects(Facade.mount_bounds(mount)): return null
	var feet := PackedFloat32Array()
	if porch.style == 2:
		for x: float in [-half + Plot.PORTICO_COLUMN_INSET, half - Plot.PORTICO_COLUMN_INSET]:
			var floor := INF
			for offset: Vector2 in [Vector2(-0.23, -0.23), Vector2(0.23, -0.23), Vector2(0.23, 0.23), Vector2(-0.23, 0.23), Vector2.ZERO]:
				var at := entry * Vector3(x + offset.x, 0, depth - Plot.PORTICO_COLUMN_INSET + offset.y)
				var ground := construction_floor(coords(props.to_global(at)))
				if not ground.is_finite() or ground.y > entry.origin.y + 0.35: return null
				floor = minf(floor, ground.y)
			feet.append(floor - entry.origin.y - 0.03)
	var canopy := StaticBody3D.new()
	canopy.name = "Козырёк"
	canopy.transform = entry.translated_local(Vector3(-half, 0.0, 0.0))
	Plot.add_portico(canopy, porch.width, 1.0, porch.height,
		{"depth": depth, "feet": feet, "color": PORTICO_COLORS[clampi(int(porch.color), 0, PORTICO_COLORS.size() - 1)]})
	return canopy


func build_approach(house: Node3D, road: Dictionary, lot := {}, entrance := Transform3D.IDENTITY,
		porch_override := {}, via_gate := false, walls_override: Variant = null) -> Node3D:
	var free: bool = lot.get("free_placement", false)
	if road.is_empty() and not free: return null
	if entrance == Transform3D.IDENTITY: entrance = entrance_frame(house)
	if entrance == Transform3D.IDENTITY: return null
	var door := entrance.origin
	var outside := Vector2(entrance.basis.z.x, entrance.basis.z.z).normalized()
	var primary_wall := entrance_wall(house)
	var plinth := house.get_node_or_null(^"PlotFloor")
	var plinth_edge := Plot.HOUSE_PLINTH_MARGIN - Plot.wall_depth(primary_wall) * 0.5 \
		if primary_wall != null and plinth != null and plinth.has_meta(Plot.HOUSE_PLINTH_META) and not house.has_meta(Rooms.SHELL_META) else 0.0
	# Stop at the facade or protruding plinth, on a line parallel to it.
	var finish := Vector2(door.x, door.z) - origin + outside * (0.012 + maxf(0.0, plinth_edge))
	var frontage := Math.street_frontage(road, lot) if free else {}
	if free and frontage.is_empty(): return null
	var road_center: Vector2 = frontage.approach[1] if free else Math.road_curve(road).get_closest_point(finish)
	var distance := road_center.distance_to(finish)
	var toward_door := road_center.direction_to(finish)
	var walk_start := 0.0 if free else minf(float(road.parameters.width_m) * 0.23, distance * 0.2)
	var gate := PackedVector2Array()
	var lot_id: String = lot.get("id", "")
	if free or via_gate or lot.has("entrance_fraction") or (not lot_id.is_empty() and find_piece(LOT_FENCE, lot_id) != null):
		if not free: frontage = Math.street_frontage(road, lot)
		if frontage.is_empty(): return null
		gate = frontage.approach
	var lead := road_center + toward_door * walk_start
	if not gate.is_empty(): lead = gate[0] + gate[1].direction_to(gate[0]) * 0.6
	var styles: Dictionary = house.get_meta(STYLES, {})
	var porch := porch_options(house).merged(porch_override, true)
	var has_portico: bool = porch.style > 0
	var aligned: bool = has_portico or not is_zero_approx(float(styles.get("rotation_deg", 0.0))) or styles.get("offset_m", Vector2.ZERO) != Vector2.ZERO
	if aligned and (lead - finish).dot(outside) < 0.65: return null
	var forward := -outside
	var lateral := Vector2(forward.y, -forward.x)
	var tread := STEP_TREAD
	var landing := 0.72
	var approach := Node3D.new()
	approach.name = "Подход"
	var count := 1
	while landing + (count - 1) * tread <= distance - walk_start - 1.0:
		var foot := finish - forward * (landing + (count - 1) * tread)
		var ground := construction_floor(foot)
		var rise := (door.y - (ground.y + 0.0625)) / count
		if ground.is_finite() and absf(rise) <= STEP_RISE_LIMIT and _add_supported_steps(approach, foot, forward, lateral, ground.y + 0.0625, rise, count, tread, landing):
			var path_points := PackedVector2Array([road_center + toward_door * walk_start, foot])
			if not gate.is_empty():
				path_points = PackedVector2Array([gate[1], gate[0], lead])
				if path_points[-1].distance_to(foot) <= 0.25: path_points.resize(2)
				path_points.append(foot)
			var walkway := {"id": str(house.get_meta(HOUSE)) + "_approach", "points_m": path_points,
				"parameters": {"width_m": Apron.ENTRY_WIDTH, "surface": road.get("parameters", {}).get("surface", "paving")}}
			var output := Plot.make_surface_road(walkway, construction_sample, 1.0, Callable(), false)
			if output.has("error"):
				approach.free()
				return null
			var path: MeshInstance3D = output.node
			path.name = "Дорожка"
			path.create_trimesh_collision()
			approach.add_child(path)
			var protected_path := path_points.duplicate()
			protected_path.append(finish)
			for wall in house.get_children():
				if not wall.has_meta(YARD_WALL): continue
				var frame: Transform3D = props.global_transform * house.transform * wall.transform
				var wall_start := coords(frame.origin)
				var wall_end := coords(frame * Vector3(Plot.wall_end(wall), 0.0, 0.0))
				var edge := wall_start.direction_to(wall_end).orthogonal() * Plot.wall_depth(wall) * 0.5
				if _wall_blocks_path(PackedVector2Array([wall_start - edge, wall_end - edge, wall_end + edge, wall_start + edge]), protected_path):
					approach.free()
					return null
			var lot_walls: Array = open_contour_outlines(house.get_meta(HOUSE)) if walls_override == null else walls_override
			for outline in lot_walls:
				if _wall_blocks_path(outline, protected_path):
					approach.free()
					return null
			if has_portico:
				var canopy := _approach_portico(house, lot, entrance, porch)
				if canopy == null:
					approach.free()
					return null
				approach.add_child(canopy)
			approach.set_meta("walk_points_m", protected_path)
			approach.transform = house.transform.affine_inverse()
			return approach
		count += 1
	approach.free()
	return null


func make_basement_hatch(lot: Dictionary, house: Node3D, point: Vector2, previous: Node3D) -> Dictionary:
	var entry := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	if entry == null:
		return {"error": "Сначала создай интерьер дома и цоколь."}
	var frame := entrance_frame(house)
	var base := dry(point)
	if frame == Transform3D.IDENTITY or not base.is_finite():
		return {"error": "Выбери сухое место на участке."}
	var orient := Basis(Vector3.UP, atan2(frame.basis.z.x, frame.basis.z.z))
	var threshold := Transform3D(orient, base)
	var landing := Vector3.INF
	for x in [-0.85, 0.0, 0.85]:
		for z in [-0.80, 0.0, 0.80, 1.22]:
			var at := coords(props.to_global(threshold * Vector3(x, 0, z)))
			var floor := dry(at)
			if not Math.plot_has_point(lot, at) or not floor.is_finite() or absf(floor.y - base.y) > 0.22:
				return {"error": "Для люка и площадки нужна ровная сухая земля внутри участка."}
			if is_zero_approx(x) and is_equal_approx(z, 1.22): landing = floor
	var box := BoxShape3D.new()
	box.size = Vector3(1.7, 1.70, 2.04)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = props.global_transform * threshold.translated_local(Vector3(0, 1.10, 0.22))
	query.collision_mask = 1
	if previous is StaticBody3D: query.exclude = [previous.get_rid()]
	if not props.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return {"error": "Люку или площадке мешает постройка. Выбери свободное место."}
	var hatch := StaticBody3D.new()
	hatch.name = "ЛюкЦоколя_" + str(lot.id)
	hatch.transform = threshold
	hatch.set_meta(Rooms.HATCH_META, {"id": "basement_" + str(lot.id), "inside": entry.target_map_id,
		"outside": map.map_id, "house": str(lot.id)})
	var stone := Plot.wall_finish(Color("a19a88"), 0, 1.0)
	var wood := Plot.wall_finish(Color("8f6949"), 14, 1.0)
	var dark := Plot.wall_finish(Color("504b41"), 0, 1.0)
	Plot.add_wall_box(hatch, "КаменныйЦоколь", Vector3(-0.81, -0.25, -0.73), Vector3(0.81, 0.17, 0.69), stone, 1.0)
	var lid := Node3D.new()
	lid.name = "Крышка"
	lid.position.y = 0.32
	lid.rotation.x = 0.22
	hatch.add_child(lid)
	for i in 6:
		var x := -0.70 + i * 0.235
		Plot.add_wall_box(lid, "Доска%d" % i, Vector3(x, -0.065, -0.68), Vector3(x + 0.229, 0.065, 0.58), wood, 1.0, false)
	for x in [-0.48, 0.34]:
		Plot.add_wall_box(lid, "Скоба", Vector3(x, 0.065, -0.67), Vector3(x + 0.14, 0.090, 0.58), dark, 1.0, false)
	Plot.add_wall_box(lid, "Ручка", Vector3(-0.14, 0.07, 0.31), Vector3(0.14, 0.16, 0.39), dark, 1.0, false)
	var portal := Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.65))
	Rooms.add_exit_transition(hatch, portal, hatch.get_meta(Rooms.HATCH_META), false, "В цоколь", "ВходВЦоколь", "ВозвратКЛюку")
	hatch.get_node("ВозвратКЛюку").position = threshold.affine_inverse() * landing
	return {"node": hatch}


func entrance_wall(house: Node3D) -> Node3D:
	for wall in house.get_children():
		if not wall is Node3D or int(wall.get_meta(Plot.LEVEL_META, 0)) != 0 or wall.get_meta(SECONDARY_DOOR, false) or wall.has_meta(WING_PART) or wall.has_meta(YARD_WALL):
			continue
		if Plot.placed_opening_kind(wall) == Plot.WALL_DOOR: return wall
	return null


func entrance_frame(house: Node3D) -> Transform3D:
	var wall := entrance_wall(house)
	return door_frame(house, wall, Plot.placed_opening_options(wall, 1.0)) if wall != null else Transform3D.IDENTITY


func door_frame(house: Node3D, wall: Node3D, door: Dictionary) -> Transform3D:
	var offset := Transform3D(Basis.IDENTITY, Vector3(door.center, door.bottom, Plot.wall_depth(wall) * 0.5 - 0.012))
	return house.transform * wall.transform * offset


func _add_supported_steps(root: Node3D, foot: Vector2, forward: Vector2, lateral: Vector2,
		base: float, rise: float, count: int, tread: float, landing: float) -> bool:
	var bottoms := PackedFloat32Array()
	for index in count:
		var top := base + rise * (index + 1)
		var length := landing if index == count - 1 else tread
		var bottom := INF
		for station in [0.0, length * 0.5, length]:
			for cross in [-Apron.ENTRY_WIDTH * 0.5, 0.0, Apron.ENTRY_WIDTH * 0.5]:
				var at := construction_floor(foot + forward * (index * tread + station) + lateral * cross)
				if not at.is_finite() or at.y >= top - 0.005: return false
				bottom = minf(bottom, at.y - 0.09)
		bottoms.append(bottom)
	var origin_at := construction_floor(foot)
	_append_steps(root, Vector3(origin_at.x, base, origin_at.z), forward, rise, tread, landing, Apron.ENTRY_WIDTH, bottoms)
	return true


func _append_steps(root: Node3D, start: Vector3, forward: Vector2, rise: float, tread: float,
		landing: float, width: float, bottoms: PackedFloat32Array) -> void:
	var stairs := StairFlight.new()
	stairs.name = "Лестница"
	stairs.position = start
	stairs.rotation.y = atan2(forward.x, forward.y)
	root.add_child(stairs)
	var stone := Plot.wall_finish(Color("9a9080"), 0, 1.0)
	var tread_stone := Plot.wall_finish(Color("b6a68f"), 0, 1.0)
	for index in bottoms.size():
		var first := index * tread
		var last := first + (landing if index == bottoms.size() - 1 else tread)
		var top := rise * (index + 1)
		Plot.add_wall_box(stairs, "Опора%d" % index, Vector3(-width * 0.5, bottoms[index] - start.y, first),
			Vector3(width * 0.5, top - 0.045, last), stone, 1.0, false)
		Plot.add_wall_box(stairs, "Проступь%d" % index, Vector3(-width * 0.5, top - 0.045, first),
			Vector3(width * 0.5, top, last), tread_stone, 1.0)
	root.set_meta("riser_m", rise)
	root.set_meta("step_count", bottoms.size())
