@tool
extends RefCounted
## Editor helpers. The scene stores ordinary props, meshes and collisions.
const META := &"_ember_construction_plot"
const LEVEL_META := &"_ember_construction_level"
const OPENING_META := &"_ember_opening"
const WindowLight = preload("res://scripts/ember_window_light.gd")
const TerrainMath = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const ContourRoof = preload("res://addons/ember_import/ember_contour_roof_geometry.gd")
const GAP_M := TerrainMath.STREET_GATE_WIDTH_M
const STREET_FRONT_META := &"_ember_plot_street_front"
const SURFACE_ROAD_META := &"_ember_surface_road"
enum RoadSupport { GROUND, LEDGE, VOID, WATER }
const STREET_BRIDGE_META := &"_ember_street_bridge"
const BRIDGE_STYLE_META := &"_ember_bridge_style"
const BRIDGE_MATERIAL_META := &"_ember_bridge_material"
const BRIDGE_DECK_META := &"_ember_bridge_deck"
const BRIDGE_RAIL_META := &"_ember_bridge_rail"
const BRIDGE_SNAP_META := &"_ember_bridge_snap"
const BRIDGE_AXES_META := &"_ember_bridge_axes"
const BRIDGE_PROFILE_META := &"_ember_bridge_profile"
const BRIDGE_OUTLINE_META := &"_ember_bridge_outline"
const MIN_FENCE_M := 3.5
const MAX_FENCE_M := 48.0
const WALL_SOLID := 0
const WALL_WINDOW := 1
const WALL_DOOR := 2
const WALL_PASSAGE := 3
const WALL_HEIGHT_M := 3.0
const WALL_HEIGHT_META := &"_ember_wall_height_m"
const WALL_DEPTH_M := 0.375
const WALL_GROUND_TOLERANCE_M := 0.125
const ARC_WALK_WIDTH_M := 3.0
const RAMPART_DECK_META := &"_ember_rampart_deck"
const RAMPART_META := "rampart"
const FLOOR_TOP_M := 0.125
const HOUSE_PLINTH_HEIGHT := 0.25
const HOUSE_PLINTH_MARGIN := WALL_DEPTH_M * 0.5 + 0.0625
const HOUSE_PLINTH_META := &"_ember_house_plinth"
const TRIM_WIDTH_META := &"_ember_trim_width"
const CORNER_TRIM_WIDTH := 0.16
const STOREY_BAND_WIDTH := 0.16
const GABLE_TRIM_WIDTH := 0.16
const GABLE_ROOF_CLEARANCE_M := 0.015
const GABLE_COVER_DEPTH_M := 0.085
const FACADE_TRIM_OUTSET := WALL_DEPTH_M * 0.5 + 0.03125
const GABLE_SLAB_THICKNESS := 0.125
const CHIMNEY_ABOVE_RIDGE := 0.64
const GrassPatch := preload("res://scripts/ember_grass_patch.gd")
const Flowers := preload("res://scripts/ember_flowered_grass.gd")
const HedgeVolume := preload("res://scripts/ember_shrub_foliage_volume.gd")
const SurfaceMaterials := preload("res://scripts/ember_voxel_surface_materials.gd")
static var _planter_soil_material: ShaderMaterial
const CRENEL_WIDTH_M := 0.45
const CRENEL_BASE_M := 0.6
const GUARD_HEIGHT_M := 1.05
const TOWER_PORTS_META := &"_ember_tower_ports"
const TOWER_HEIGHT_META := &"_ember_tower_height_m"
const WALK_WIDTH_META := &"_ember_walk_width_m"
const WALL_DEPTH_META := &"_ember_wall_depth_m"
const DOCKED_WALK_META := &"_ember_docked_walk"
const TOWER_PORT_LABELS := ["Запад (−X)", "Юг (+Z)", "Восток (+X)", "Север (−Z)"]
const ARC_ENDS_META := &"_ember_plot_arc_ends"
const FINISH_SURFACE := 0
const FINISH_FRAME := 1
const SHUTTER_STYLES := [
	["Шалфейные доски", Color("456458"), 15],
	["Тёплый дуб", Color("a67b53"), 14],
	["Синяя краска", Color("526f89"), 15],
]
const FINISH_DOOR := 2
const FINISH_SHUTTERS := 3
const FINISH_PLANTER := 4
const INITIAL_FINISH_META := &"_ember_initial_finish"
const GRAIN_META := &"_ember_building_grain"
const SHUTTER_CLEARANCE := 0.025
const SHUTTER_CENTER_GAP := 0.015625
const CASING_HALF_DEPTH := 0.07
const CASING_INSET := 0.015625
const SurfaceProfiles := preload("res://scripts/ember_voxel_material_profiles.gd")
const GLASS_TINT := Color("adc5cb")
const GLASS_OPACITY := 0.55
static var _window_glass_wash: GradientTexture2D
const FOUNTAIN_GARDEN := 0
const FOUNTAIN_COURT := 1
const FOUNTAIN_RADII := [1.125, 2.0]
const FOUNTAIN_WATER := preload("res://materials/ember_compact_sky_reflection_study.tres")
const PILASTER_HALF_WIDTH := 0.375
const STONE_TEXTURE := "res://content/terrain_materials/textures/rock-painted-calm-v2-runtime.png"
const MASONRY_TEXTURE := "res://content/terrain_materials/textures/material_depth_study/stone_color.png"
const ROAD_SLAB_FINISH := 11 # Dressed limestone in WALL_FINISHES.
const BOARD_TEXTURE := "res://content/building_materials/boards.svg"
const RoofCovering := preload("res://scripts/ember_roof_covering.gd")
# Keep existing indices for placement tools and saved material lookups.
const ROOF_SLATE_SHINGLES := 16
const WALL_FINISHES := [
	{"title": "Штукатурка", "texture": "", "repeat_m": 1.0},
	{"title": "Фактурный камень", "texture": STONE_TEXTURE, "repeat_m": 2.4},
	{"title": "Каменная кладка", "texture": MASONRY_TEXTURE, "repeat_m": 1.8},
	{"title": "Деревянные доски", "texture": BOARD_TEXTURE, "repeat_m": 1.0, "wall_only": true},
	{"title": "Известковая штукатурка", "texture": "res://content/building_materials/lime_plaster.svg",
		"repeat_m": 1.8, "wall_only": true},
	{"title": "Красный кирпич", "texture": "res://content/building_materials/red_brick.svg",
		"repeat_m": 0.6, "wall_only": true},
	{"title": "Тёсаный светлый камень", "texture": "res://content/building_materials/light_ashlar.svg",
		"repeat_m": 1.25, "wall_only": true},
	{"title": "Вертикальные доски", "texture": "res://content/building_materials/door_boards.svg",
		"repeat_m": 1.0, "opening_only": true},
	{"title": "Плоская черепица", "texture": "res://content/building_materials/roof_flat_tiles.svg",
		"repeat_m": 1.15, "roof_only": true, "roof_edge": "flat"},
	{"title": "Округлая черепица", "texture": "res://content/building_materials/roof_round_tiles.svg",
		"repeat_m": 1.05, "roof_only": true, "roof_edge": "round"},
	{"title": "Тонкая штукатурка", "texture": "res://content/building_materials/fine_plaster.svg",
		"repeat_m": 1.5, "wall_only": true},
	{"title": "Ровная известняковая кладка", "texture": "res://content/building_materials/dressed_limestone.svg",
		"repeat_m": 1.2},
	{"title": "Обработанное дерево", "texture": "res://content/building_materials/finished_wood.svg",
		"repeat_m": 0.75, "grain": true},
	{"title": "Ровная фигурная черепица", "texture": "res://content/building_materials/tail_tiles.svg",
		"repeat_m": 1.0, "roof_only": true, "roof_edge": "tail"},
	{"title": "Рисованный брус", "texture": "res://content/building_materials/cartoon_timber.svg",
		"repeat_m": 0.9, "grain": true},
	{"title": "Окрашенные доски", "texture": "res://content/building_materials/painted_boards.svg",
		"repeat_m": 0.9, "grain": true, "boards": 6, "opening_only": true},
	{"title": "Мелкая сланцевая плитка", "texture": "res://content/building_materials/roof_slate_shingles.svg",
		"repeat_m": 0.9, "roof_only": true, "roof_edge": "flat"},
]
const LEVEL_COUNT := 3
const TOP_ARCH := 1
const TOP_TRIANGLE := 2
const OPENING_BORDER := 0.125
const DOUBLE_DOOR_MIN_WIDTH := 1.5
const DOUBLE_DOOR_GAP := 0.032
const ENTRY_DEPTH := 2.0
const ENTRY_TREAD := 0.375
const ENTRY_RISE := 0.125
const ENTRY_MIN_WIDTH := 2.0
const ENTRY_MAX_WIDTH := 12.0
const EDGE_STONE := 0
const EDGE_SOIL := 1
const EDGE_SHRUBS := 2
const EDGE_HEDGE := 3
const HEDGE_HEIGHT_M := 1.5
const HEDGE_MIN_HEIGHT_M := 0.75
const HEDGE_MAX_HEIGHT_M := 2.75
const HEDGE_MIN_LEAF_SCALE := 0.6
const HEDGE_MAX_LEAF_SCALE := 1.6
const HEDGE_GROUND_OVERLAP_M := 0.015
const EDGE_MIN_DEPTH := 0.75
const EDGE_MAX_DEPTH := 3.5
const EDGE_TOP := 0.125
const PLANTER_SOIL_TOP := 0.375
const PLANTER_RIM_TOP := 0.5
const Generator = preload("res://addons/ember_import/ember_voxel_generator.gd")
const TreeSurface = preload("res://scripts/ember_tree_surface.gd")

static var _garden_bush_mesh: ArrayMesh
const BuildingLayout = preload("res://addons/ember_import/ember_building_layout.gd")
const ROOF_MANSARD := 4
const ROOF_META := &"_ember_plot_roof"
const CONTOUR_FLOOR_META := &"_ember_round_floor"
const ROOF_FINISHES := ["Двускатная", "Четырёхскатная", "Плоская", "С парапетом", "Ломаная"]
const ROOF_COLOR := Color("536477")
const ROOF_OVERHANG := 0.5
const ROOF_EAVE := 0.14
const EAVE_PROFILES := ["Обычный", "Со скосом", "Ступенчатый"]
const EAVE_PROFILE_OUTSET := 0.07
const BALCONY_TOP := 0.125
const RAIL_METAL := 0
const RAIL_STONE := 1
const RAIL_CRENEL := 2
const RAIL_WOOD := 3
const RAIL_DIAMOND := 4
const GRID_SNAP_M := 0.25
const BALCONY_UNDERSIDE := -0.1875

static func house_choices() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for record: Dictionary in EmberVoxelCatalog.definitions(true).values():
		if "building" in record.tags and ResourceLoader.exists(EmberVoxelPrefab.prefab_path(record.id)):
			result.append({"id": record.id, "name": record.nameRu})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return result


static func editable_house_envelope(settings: Dictionary) -> AABB:
	var eaves: Vector2 = settings.get("roof_overhang_axes", Vector2.ONE * float(settings.overhang_m))
	var half := Vector2(settings.width_m, settings.depth_m) * 0.5 + eaves.max(Vector2.ONE * HOUSE_PLINTH_MARGIN)
	var rise := float(settings.roof_height_m)
	var cap := rise
	var style: Dictionary = settings.get("editable_finish", {})
	if int(style.get("roof_eave_profile", 0)) > 0 and settings.roof_shape in [BuildingLayout.ROOF_GABLE, BuildingLayout.ROOF_HIP]:
		half = half.max(Vector2(settings.width_m, settings.depth_m) * 0.5 + eaves + Vector2.ONE * EAVE_PROFILE_OUTSET)
	if settings.roof_shape == BuildingLayout.ROOF_GABLE:
		if style.get("chimney", false):
			cap += chimney_top(int(style.get("chimney_cap", 0)))
		if style.get("dormer", 0) != 0 and rise >= 1.0:
			cap = maxf(cap, lerpf(rise, ROOF_EAVE, 0.67) + maxf(0.84, (rise - ROOF_EAVE) * 0.43 + 0.12) + 0.23)
	var height := HOUSE_PLINTH_HEIGHT + storey_elevation(settings, int(settings.floors)) + cap
	var finish_id := clampi(int(style.get("roof_finish",0)),0,WALL_FINISHES.size()-1)
	var kind: String = WALL_FINISHES[finish_id].get("roof_edge","")
	if not kind.is_empty() and settings.roof_shape not in [BuildingLayout.ROOF_FLAT,BuildingLayout.ROOF_PARAPET]:
		var outline := RoofCovering.contour(kind)
		var tip := 0.0
		for point in outline: tip = maxf(tip,point.y-outline[0].y)
		var cycle: float = WALL_FINISHES[finish_id].repeat_m
		var tile_height := cycle*6.4/256.0*1.4 if style.get("roof_solid_tiles", false) else 0.005
		var run := Vector2(settings.width_m,settings.depth_m)*0.5+eaves
		var slope_rise := rise-ROOF_EAVE
		if settings.roof_shape==BuildingLayout.ROOF_HIP: run=Vector2.ONE*minf(run.x,run.y)
		elif settings.roof_shape==ROOF_MANSARD:
			run*=0.34; slope_rise*=0.74
		var lengths := Vector2(Vector2(run.x,slope_rise).length(),Vector2(run.y,slope_rise).length())
		var courses := Vector2(maxf(1,roundf(lengths.x/(cycle*0.25))),maxf(1,roundf(lengths.y/(cycle*0.25))))
		var extension := lengths/courses*(tip/64.0)
		var extra := (run*extension+Vector2.ONE*slope_rise*tile_height)/lengths
		if settings.roof_shape!=BuildingLayout.ROOF_GABLE:
			var hips := RoofCovering.cap_outset(Vector3(slope_rise,run.x,0).normalized(),Vector3(0,run.y,slope_rise).normalized())
			extra.x=maxf(extra.x,hips.x); extra.y=maxf(extra.y,hips.y)
		half.x=maxf(half.x,float(settings.width_m)*0.5+eaves.x+extra.x)
		if settings.roof_shape!=BuildingLayout.ROOF_GABLE:
			half.y=maxf(half.y,float(settings.depth_m)*0.5+eaves.y+extra.y)
		height=maxf(height,HOUSE_PLINTH_HEIGHT+storey_elevation(settings,int(settings.floors))+rise+RoofCovering.RIDGE_RISE_M-RoofCovering.RIDGE_DROP_M)
	return AABB(Vector3(-half.x, 0.0, -half.y), Vector3(half.x * 2.0, height, half.y * 2.0))


static func house_ground_y(settings: Dictionary, frame: Transform2D, surface: Callable, center_y: float, tile: float) -> float:
	# The existing wall support tolerance must hold around the whole foundation.
	# Choose the closest feasible plane; do not flatten terrain or accept a steep site.
	var half := Vector2(settings.width_m, settings.depth_m) * 0.5
	var corners := [-half, Vector2(half.x,-half.y), half, Vector2(-half.x,half.y)]
	if not is_finite(center_y): return NAN
	var low := center_y
	var high := center_y
	for edge in 4:
		var a: Vector2 = corners[edge]
		var b: Vector2 = corners[(edge+1)%4]
		var steps := maxi(1, ceili(a.distance_to(b) * 4.0))
		for step in steps + 1:
			var point: Vector3 = surface.call(frame * a.lerp(b,float(step)/steps))
			if not point.is_finite(): return NAN
			low = minf(low,point.y)
			high = maxf(high,point.y)
	var tolerance := tile * WALL_GROUND_TOLERANCE_M
	if high - low > tolerance * 2.0 + 0.0001: return NAN
	return clampf(center_y,high-tolerance,low+tolerance)


static func make_editable_house(settings: Dictionary, layout: Dictionary, frame: Transform2D,
		surface: Callable, ground_y: float, tile: float, foundation_depth := 0.125, reuse_walls := false) -> Array[Node3D]:
	var pieces: Array[Node3D] = []
	ground_y = house_ground_y(settings,frame,surface,ground_y,tile)
	if not is_finite(ground_y): return pieces
	var style: Dictionary = settings.get("editable_finish", {})
	var floors := int(settings.floors)
	var size := Vector2(settings.width_m, settings.depth_m)
	var footprint := Rect2(-size * 0.5, size)
	var floor_y := ground_y + HOUSE_PLINTH_HEIGHT * tile
	var level_y := floor_y
	var raised_ground := func(point: Vector2) -> Vector3: return surface.call(point) + Vector3.UP * HOUSE_PLINTH_HEIGHT * tile
	var origin: Vector3 = surface.call(frame * footprint.position)
	var angle := -frame.get_rotation()
	var corners: Array[Vector2] = [footprint.position, Vector2(footprint.end.x, footprint.position.y),
		footprint.end, Vector2(footprint.position.x, footprint.end.y)]
	for level in floors:
		var height := storey_height(settings, level)
		var openings: Array = layout.windows.filter(func(opening: Dictionary) -> bool: return int(opening.level) == level)
		if level == 0:
			openings.append(layout.door)
		var walls: Array[Node3D] = []
		if not reuse_walls:
			walls = make_editable_house_walls(settings, openings, frame, raised_ground, level_y, tile, level == 0, height)
			if walls.is_empty():
				for piece in pieces:
					piece.free()
				return []
		var slab_origin := Vector3(origin.x, level_y, origin.z)
		var slab: Node3D
		if level == 0:
			slab = make_rectangular_slab(slab_origin, size, tile, -HOUSE_PLINTH_HEIGHT - foundation_depth, 0.0,
				Color("727570"), HOUSE_PLINTH_MARGIN)
			slab.set_meta(HOUSE_PLINTH_META, true)
			if style.has("plinth_finish"):
				set_initial_finish(slab, wall_finish(style.get("plinth_color", Color.WHITE), style.plinth_finish, tile))
		else:
			slab = make_rectangular_slab(slab_origin, size, tile)
		slab.rotation.y = angle
		walls.append(slab)
		if settings.corner_posts:
			for index in corners.size():
				var post := make_column(surface.call(frame * corners[index]), level_y, tile, settings.timber_color, CORNER_TRIM_WIDTH, height)
				post.rotation.y = angle - index * PI * 0.5
				if style.has("post_finish") or style.has("timber_finish"):
					set_initial_finish(post, wall_finish(style.get("post_tint", style.get("timber_tint", settings.timber_color)),
						style.get("post_finish", style.get("timber_finish", 0)), tile))
				walls.append(post)
		if level + 1 < floors:
			for index in corners.size():
				var from := corners[(index + 1) % corners.size()]
				var to := corners[index]
				var margin := WALL_DEPTH_M * 0.5 + (0.035 if index % 2 == 0 else -0.0125)
				var extension := from.direction_to(to) * margin
				var start := frame.basis_xform(from - extension - footprint.position) * tile
				var end := frame.basis_xform(to + extension - footprint.position) * tile
				var a := origin + Vector3(start.x, 0.0, start.y)
				var b := origin + Vector3(end.x, 0.0, end.y)
				var band := make_cornice(a, b, level_y + height * tile, tile, STOREY_BAND_WIDTH, settings.timber_color)
				if style.has("belt_finish") or style.has("timber_finish"):
					set_initial_finish(band, wall_finish(style.get("belt_tint", style.get("timber_tint", settings.timber_color)),
						style.get("belt_finish", style.get("timber_finish", 0)), tile))
				walls.append(band)
		for piece in walls:
			piece.set_meta(LEVEL_META, level)
		pieces.append_array(walls)
		level_y += height * tile
	var gable := {"wall": settings.wall_color, "finish": settings.get("wall_finish", 0),
		"timber": settings.timber_color, "trim": settings.gable_timbers,
		"thickness": 0.25, "trim_width": GABLE_TRIM_WIDTH}
	for key in ["chimney", "chimney_cap", "dormer", "braces", "gable_window", "glass_tint", "glass_opacity", "glass_roughness", "glass_optics", "roof_eave_profile"]:
		if style.has(key):
			gable[key] = style[key]
	gable.merge(settings.get("roof_detail_colors", {}), true)
	var roof := make_roof(size, settings.roof_shape, settings.roof_height_m, settings.roof_color, tile, {}, gable,
		settings.overhang_m, bool(style.get("roof_solid_tiles", false)), settings.get("roof_overhang_axes", Vector2.INF))
	if roof == null:
		for piece in pieces:
			piece.free()
		return []
	roof.position = Vector3(origin.x, level_y, origin.z)
	roof.rotation.y = angle
	roof.set_meta(LEVEL_META, floors - 1)
	if style.has("roof_finish"):
		set_initial_finish(roof, wall_finish(style.get("roof_tint", Color.WHITE), style.roof_finish, tile))
	if style.has("timber_finish"):
		set_initial_finish(roof, wall_finish(style.get("timber_tint", settings.timber_color), style.timber_finish, tile), FINISH_FRAME)
	pieces.append(roof)
	return pieces


static func make_editable_house_walls(settings: Dictionary, plan_openings: Array, frame: Transform2D,
		surface: Callable, floor_y: float, tile: float, ground_floor: bool, height := WALL_HEIGHT_M) -> Array[Node3D]:
	var walls: Array[Node3D] = []
	var style: Dictionary = settings.get("editable_finish", {})
	for side in BuildingLayout.wall_ids(settings):
		var edge := BuildingLayout.edge(side, settings)
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		var along := a.direction_to(b)
		if Vector2(-along.y, along.x).dot(Vector2(edge.normal.x, edge.normal.z)) < 0.0:
			a = edge.b
			b = edge.a
			along = -along
		var span := a.distance_to(b)
		var openings: Array[Dictionary] = []
		for opening_index in plan_openings.size():
			var opening: Dictionary = plan_openings[opening_index]
			if opening.side != side:
				continue
			var door := ground_floor and opening_index == plan_openings.size() - 1
			var center := snappedf((BuildingLayout.point(opening, settings.width_m, settings.depth_m, settings) - a).dot(along), 0.125)
			var width := 1.0 if door else 0.75
			if not door and not ground_floor:
				width = clampf(style.get("upper_window_width", width), 0.75, 1.5)
			openings.append({"at": center, "kind": WALL_DOOR if door else WALL_WINDOW, "width": width})
		openings.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return left.at < right.at)
		var remaining := 0.0
		for opening in openings:
			remaining += opening.width + 0.5
		if remaining > span and not ground_floor:
			remaining = 0.0
			for opening in openings:
				opening.width = maxf(0.75, span / openings.size() - 0.5)
				remaining += opening.width + 0.5
		var clearance := 0.0
		for opening in openings:
			var half := float(opening.width) * 0.5 + 0.25
			remaining -= 2.0 * half
			var last := span - remaining - half
			if clearance + half > last:
				for piece in walls:
					piece.free()
				return []
			opening.at = clampf(opening.at, clearance + half, last)
			clearance = opening.at + half
		var start := 0.0
		for index in maxi(1, openings.size()):
			var end := span
			var kind := WALL_SOLID
			var options := {}
			if not openings.is_empty():
				var opening := openings[index]
				kind = opening.kind
				if index + 1 < openings.size():
					var next := openings[index + 1]
					end = (opening.at + next.at) * 0.5 + (opening.width - next.width) * 0.25
				options = opening_defaults(kind)
				options.center = opening.at - start
				options.width = opening.width
				options.height = 2.0 if kind == WALL_DOOR else 1.0
				if kind == WALL_WINDOW:
					options.bottom = 1.25
				options.top_shape = int((settings.entry_style if kind == WALL_DOOR else settings.window_style) == 2)
				options.top_shape = clampi(style.get("door_top" if kind == WALL_DOOR else "window_top", options.top_shape), 0, TOP_TRIANGLE)
				options.sill = kind == WALL_WINDOW and settings.window_sill
				options.casing = settings.opening_casing
				if kind == WALL_WINDOW:
					options.grid = clampi(style.get("window_grid" if ground_floor else "upper_window_grid",
						style.get("window_grid", 0)), 0, 4)
					options.flower_box = bool(style.get("window_boxes", false)) and side == 0
					options.flower_kind = clampi(style.get("flower_kind", 0), 0, Flowers.SETS.size() - 1)
					options.flower_growth = clampi(style.get("flower_growth", 1), 0, 1)
					var shutter_mode := clampi(style.get("window_shutters", 0), 0, 2)
					options.shutter_gap = style.get("shutter_gap", SHUTTER_CLEARANCE)
					var proposed := options.merged({"shutters": shutter_mode}, true)
					if shutter_mode != 1 or opening_position_fits(proposed, end - start):
						options.shutters = shutter_mode
					for field in ["glass_tint", "glass_opacity", "glass_roughness", "glass_optics"]:
						if style.has(field): options[field] = style[field]
			var wall := make_wall(frame * (a + along * start), frame * (a + along * end),
				kind, surface, tile, floor_y, ground_floor, walls, options, settings.wall_color, settings.get("wall_finish", 0),
				WALL_DEPTH_M, null, 1.0, height)
			if wall == null:
				for piece in walls:
					piece.free()
				return []
			if kind != WALL_SOLID and (style.has("frame_color") or style.has("frame_finish")):
				set_initial_finish(wall, wall_finish(style.get("frame_color", Color.WHITE), style.get("frame_finish", 0), tile), FINISH_FRAME)
			if kind == WALL_WINDOW and (style.has("shutter_color") or style.has("shutter_finish")):
				set_initial_finish(wall, wall_finish(style.get("shutter_color", Color.WHITE), style.get("shutter_finish", 0), tile), FINISH_SHUTTERS)
			if kind == WALL_WINDOW and style.has("planter_finish"):
				set_initial_finish(wall, wall_finish(style.get("planter_color", Color("70503d")), style.planter_finish, tile), FINISH_PLANTER)
			if kind == WALL_DOOR and style.has("door_finish"):
				set_initial_finish(wall, wall_finish(style.get("door_color", Color.WHITE), style.door_finish, tile), FINISH_DOOR)
			walls.append(wall)
			start = end
	return walls


static func house_envelope(packed: PackedScene) -> AABB:
	var instance := packed.instantiate()
	var mesh := instance.get_node_or_null("Mesh") as MeshInstance3D
	var envelope := AABB()
	if mesh != null and mesh.mesh != null and instance is EmberVoxelProp:
		var scale := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / instance.block_world_size), Vector3.ZERO)
		envelope = scale * mesh.transform * mesh.get_aabb()
	instance.free()
	return envelope


static func house_placement(envelope: AABB, region: Dictionary, point: Vector2, turn: float) -> Dictionary:
	var frame := TerrainMath.plot_frame(region)
	var local := frame.affine_inverse() * point
	var rect := Rect2(Vector2(envelope.position.x, envelope.position.z), Vector2(envelope.size.x, envelope.size.z))
	var corners := TerrainMath.rectangle_points(rect, Transform2D(turn, local))
	var outline := frame * corners
	return {"corners": outline, "fits": envelope.has_volume() and TerrainMath.plot_encloses(region, outline),
		"yaw": -frame.get_rotation() - turn}


static func fence_points(a: Vector2, b: Vector2) -> PackedVector2Array:
	var distance := a.distance_to(b)
	if distance < MIN_FENCE_M or distance > MAX_FENCE_M:
		return PackedVector2Array()
	var center := (a + b) * 0.5
	var half_gap := (b - a).normalized() * (GAP_M * 0.5)
	return PackedVector2Array([a, center - half_gap, center + half_gap, b])


static func make_fence(points: PackedVector2Array, surface: Callable, tile_size: float) -> Node3D:
	if points.size() != 4:
		return null
	return _make_fence_runs([points.slice(0, 2), points.slice(2, 4)], surface, tile_size)


static func make_fence_chain(points: PackedVector2Array, surface: Callable, authored := {}) -> Node3D:
	var fence := _make_fence_runs([points], surface, 1.0, 0, authored)
	if fence == null or not authored.is_empty(): return fence
	var panel := fence.get_child(0).get_node("Mesh") as MeshInstance3D
	var wood: Material = panel.mesh.surface_get_material(0)
	for i in range(1, points.size() - 1):
		var at: Vector3 = surface.call(points[i])
		var corner := StaticBody3D.new()
		corner.name = "CornerPost"
		corner.position = at - fence.position
		fence.add_child(corner, true)
		add_wall_box(corner, "Post", Vector3(-0.10, -0.08, -0.10), Vector3(0.10, 1.08, 0.10), wood, 1.0)
	return fence


static func _make_fence_runs(runs: Array, surface: Callable, tile_size: float, style := 0, authored := {}) -> Node3D:
	var fence := Node3D.new()
	fence.name = "PlotFence"
	var material := wall_material([Color("76543d"), Color("956a47"), Color("9f9483")][style])
	if style == 2: material = wall_finish(Color("9f9483"), 11, tile_size)
	var origin: Vector3 = surface.call(runs[0][0])
	if not origin.is_finite():
		fence.free()
		return null
	fence.position = origin
	for run: PackedVector2Array in runs:
		var previous: Vector3 = surface.call(run[0])
		for segment in range(run.size() - 1):
			var a := run[segment]
			var b := run[segment + 1]
			var count := ceili(a.distance_to(b)) if authored.is_empty() else maxi(1, roundi(a.distance_to(b) / float(authored.profile.size.x)))
			for index in range(1, count + 1):
				var next: Vector3 = surface.call(a.lerp(b, float(index) / count))
				if not previous.is_finite() or not next.is_finite():
					fence.free()
					return null
				if not authored.is_empty():
					var middle: Vector3 = surface.call(a.lerp(b, (float(index) - 0.5) / count))
					if not middle.is_finite() or absf(middle.y - (previous.y + next.y) * 0.5) > 0.18 \
							or not _add_authored_fence_panel(fence, previous, next, authored):
						fence.free()
						return null
				elif absf(next.y - previous.y) > tile_size * 0.5:
					fence.free()
					return null
				else:
					_add_fence_panel(fence, previous, next, material, tile_size, style)
				previous = next
	return fence


static func _add_authored_fence_panel(fence: Node3D, from: Vector3, to: Vector3, authored: Dictionary) -> bool:
	var delta := to - from
	var span := Vector2(delta.x, delta.z).length()
	var profile: Dictionary = authored.profile
	var length: float = profile.size.x
	if span < minf(0.35, length * 0.45) or absf(delta.y) > span * 0.50: return false
	var compiled := authored.scene as PackedScene
	var model := compiled.instantiate() as Node3D
	if model == null: return false
	var panel := StaticBody3D.new()
	panel.name = "Panel"
	panel.position = from - fence.position
	panel.rotation.y = atan2(-delta.z, delta.x)
	fence.add_child(panel, true)
	# Only the visual basis stretches. Bake the collider's vertices in the panel frame.
	var run := Vector3(span / length, delta.y / length, 0.0)
	model.transform = Transform3D(Basis(run, Vector3.UP, Vector3.BACK), -run * float(profile.start))
	panel.add_child(model)
	var edge: Vector2 = profile.depth
	var vertices := PackedVector3Array()
	for endpoint: Vector2 in [Vector2.ZERO, Vector2(span, delta.y)]:
		for depth: float in [edge.x, edge.y]:
			for height: float in [profile.ground, profile.size.y]:
				vertices.append(Vector3(endpoint.x, endpoint.y + height, depth))
	var hull := ConvexPolygonShape3D.new()
	hull.points = vertices
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = hull
	panel.add_child(shape)
	return true


static func _add_fence_panel(fence: Node3D, previous: Vector3, next: Vector3, material: Material, tile: float, style: int) -> void:
	var delta := next - previous
	var rise := absf(delta.y) / tile
	var span := Vector2(delta.x, delta.z).length() / tile
	var fence_height: float = [1.0, 1.0, 0.83][style]
	var thickness := 0.22 if style == 2 else 0.125
	var size := Vector3(span, fence_height + rise, thickness) * tile
	var body := StaticBody3D.new()
	body.name = "Panel"
	body.position = (previous + next) * 0.5 - fence.position + Vector3.UP * (tile * fence_height * 0.5)
	body.rotation.y = atan2(-delta.z, delta.x)
	fence.add_child(body, true)
	var half := span * 0.5
	if style == 1:
		for y: float in [-0.25, 0.22]:
			add_wall_box(body, "Rail", Vector3(-half, y, -0.055), Vector3(half, y + 0.073, 0.02), material, tile, false)
		var count := maxi(1, roundi(span / 0.19))
		var board_half := minf(0.057, span * 0.36 / count)
		for index in count:
			var x := lerpf(-half, half, (index + 0.5) / count)
			add_wall_box(body, "Picket", Vector3(x - board_half, -0.48 - rise * 0.5, -0.04),
				Vector3(x + board_half, 0.48, 0.063), material, tile, false)
	else:
		var box := BoxMesh.new()
		box.size = size
		box.material = material
		var visual := MeshInstance3D.new()
		visual.name = "Mesh"
		visual.mesh = box
		body.add_child(visual)
		if style == 2:
			var top := (fence_height + rise) * 0.5
			add_wall_box(body, "StoneCap", Vector3(-half, top - 0.065, -0.134),
				Vector3(half, top + 0.028, 0.134), material, tile, false)
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = box_shape
	body.add_child(collision)


static func _space_fence_front(path: PackedVector2Array, width: float) -> PackedVector2Array:
	# The street guide is sampled every half metre. Keep hard bends, then space panels along each run.
	var output := PackedVector2Array([path[0]])
	var from := 0
	for i in range(1, path.size()):
		var bend := i < path.size() - 1 and absf(path[i - 1].direction_to(path[i]).angle_to(path[i].direction_to(path[i + 1]))) > 0.30
		if not bend and i < path.size() - 1: continue
		var stations := PackedFloat32Array([0.0])
		for j in range(from + 1, i + 1):
			stations.append(stations[-1] + path[j - 1].distance_to(path[j]))
		var count := maxi(1, roundi(stations[-1] / width))
		var edge := 1
		for sample in range(1, count):
			var distance := stations[-1] * float(sample) / count
			while edge < stations.size() - 1 and stations[edge] < distance: edge += 1
			output.append(path[from + edge - 1].lerp(path[from + edge], inverse_lerp(stations[edge - 1], stations[edge], distance)))
		output.append(path[i])
		from = i
	return output


static func make_street_front(layout: Dictionary, surface: Callable, tile: float, style := 0, gate_style := 0,
		free_placement := false, authored := {}) -> Node3D:
	var path: PackedVector2Array = layout.approach
	var axis: Vector2 = layout.get("gate_axis", path[0].direction_to(path[1]))
	var side := Vector2(-axis.y, axis.x)
	var stone := gate_style == 2
	var post_width := 0.125 if stone else 0.08
	var runs: Array = layout.runs.duplicate()
	for index in 2:
		var run: PackedVector2Array = runs[index].duplicate()
		if index == 0: run.reverse()
		var direction := signf((run[0] - path[0]).dot(side)) * side
		# Panels should touch the far face instead of running through the whole post.
		var contact := run[0] + direction * post_width * 2.0
		while run.size() > 2 and (run[1] - contact).dot(direction) <= 0.001:
			run.remove_at(1)
		if (run[1] - contact).dot(direction) > 0.001: run[0] = contact
		if index == 0: run.reverse()
		runs[index] = _space_fence_front(run, authored.profile.size.x) if not free_placement and not authored.is_empty() else run
	var fence := _make_fence_runs(runs, surface, tile, clampi(style, 0, 2), authored)
	if fence == null:
		return null
	fence.name = "StreetFront"
	if not free_placement:
		var start := path[0] - axis * 0.25
		var length := start.distance_to(path[1])
		var count := ceili(length / 0.125)
		var rows: Array[PackedVector3Array] = []
		for row in range(count + 1):
			var point := start.lerp(path[1], float(row) / count)
			var line := PackedVector3Array()
			for width in [-0.65, 0.0, 0.65]:
				var ground: Vector3 = surface.call(point + side * width)
				if not ground.is_finite() or (row > 0 and absf(ground.y - rows[-1][line.size()].y) > tile * 0.085) \
						or (not line.is_empty() and absf(ground.y - line[-1].y) > tile * 0.26):
					fence.free()
					return null
				line.append(ground)
			rows.append(line)
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		var paving := EmberVoxelSurfaceMaterials.load_compact_terrain_variant("paving")
		var repeat_m := paving.pattern_size_m if paving != null else 0.9
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("b6a592")
		material.roughness = 0.95
		if paving != null:
			material.albedo_texture = paving.albedo_texture
		strip.set_material(material)
		for row in count:
			for column in 2:
				for vertex in [Vector2i(column,row), Vector2i(column,row+1), Vector2i(column+1,row+1),
						Vector2i(column,row), Vector2i(column+1,row+1), Vector2i(column+1,row)]:
					var point: Vector3 = rows[vertex.y][vertex.x]
					strip.set_normal(Vector3.UP)
					strip.set_uv(Vector2(point.x, point.z) / (tile * repeat_m))
					strip.add_vertex(point - fence.position + Vector3.UP * tile * 0.022)
		var approach := MeshInstance3D.new()
		approach.name = "Approach"
		approach.mesh = strip.commit()
		approach.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fence.add_child(approach)
	if not _append_street_gate(fence, path, axis, surface, tile, gate_style, free_placement):
		fence.free()
		return null
	return fence


static func make_plot_fence(layout: Dictionary, surface: Callable, tile: float, style: int,
		gate_style: int, authored := {}) -> Node3D:
	var fence := _make_fence_runs(layout.runs, surface, tile, clampi(style, 0, 2), authored)
	if fence == null: return null
	for path: PackedVector2Array in layout.openings:
		if not _append_street_gate(fence, path, path[0].direction_to(path[1]), surface, tile, gate_style, true):
			fence.free()
			return null
	return fence


static func _append_street_gate(fence: Node3D, path: PackedVector2Array, axis: Vector2, surface: Callable,
		tile: float, gate_style: int, free_placement: bool) -> bool:
	var side := Vector2(-axis.y, axis.x)
	var stone := gate_style == 2
	var post_width := 0.125 if stone else 0.08
	var gate := StaticBody3D.new()
	gate.name = "Gate"
	fence.add_child(gate, true)
	var posts := wall_finish(Color("c7b49b"), 6, tile) if stone else wall_material(Color("8b715b"))
	var post_height := 2.45 if stone else 1.18
	var feet := PackedVector3Array()
	for sign_value in [-1.0, 1.0]:
		var foot: Vector3 = surface.call(path[0] + side * sign_value * (GAP_M * 0.5 + post_width))
		if not foot.is_finite():
			return false
		feet.append((foot - fence.position) / tile)
	var top := maxf(feet[0].y, feet[1].y)
	for index in feet.size():
		var point := feet[index]
		if gate_style == 0:
			add_wall_box(gate, "GatePost", point + Vector3(-post_width, 0, -post_width),
				point + Vector3(post_width, post_height, post_width), posts, tile)
			continue
		var pier := StaticBody3D.new()
		pier.name = "GatePier"
		pier.position = point * tile
		pier.rotation.y = atan2(-side.y, side.x)
		var height := post_height + top - point.y if stone else post_height
		gate.add_child(pier, true)
		add_wall_box(pier, "Post", Vector3(-post_width, -0.015, -post_width),
			Vector3(post_width, height, post_width), posts, tile)
		if gate_style == 1:
			var leaf := StaticBody3D.new()
			leaf.name = "OpenLeaf"
			leaf.rotation.y = atan2(axis.y, -axis.x) + (PI if free_placement else 0.0)
			var foot := fence.position + point * tile
			var hinge := foot + leaf.basis.x * (post_width * tile)
			# Keep the open leaf on the same graded surface as the gate posts.
			var leaf_height := foot.y
			var open_direction := Vector2(leaf.basis.x.x, leaf.basis.x.z)
			var post_at := path[0] + side * (2.0 * index - 1.0) * (GAP_M * 0.5 + post_width)
			for distance in [0.0, 0.335, 0.67]:
				var ground: Vector3 = surface.call(post_at + open_direction * (post_width + distance))
				if ground.is_finite(): leaf_height = maxf(leaf_height, ground.y)
			leaf.position = Vector3(hinge.x, leaf_height, hinge.z) - fence.position
			gate.add_child(leaf, true)
			var wood := wall_material(Color("745039"))
			add_wall_box(leaf, "Leaf", Vector3(0.0, 0.16, -0.043), Vector3(0.67, 1.03, 0.043), wood, tile)
			for y: float in [0.26, 0.82]:
				add_wall_box(leaf, "Crossbar", Vector3(0.015, y, -0.057), Vector3(0.655, y + 0.08, 0.057), posts, tile, false)
	if stone:
		var lintel := Node3D.new()
		lintel.name = "Lintel"
		lintel.position = Vector3((feet[0].x + feet[1].x) * 0.5, top, (feet[0].z + feet[1].z) * 0.5) * tile
		lintel.rotation.y = atan2(-side.y, side.x)
		gate.add_child(lintel)
		var half := GAP_M * 0.5 + post_width * 2.0
		add_wall_box(lintel, "StoneLintel", Vector3(-half, 2.23, -0.145), Vector3(half, post_height, 0.145), posts, tile)
	return true


static func make_surface_road(region: Dictionary, sample: Callable, tile: float, place := Callable(),
		require_ledge := true, max_length := 32.0, start_profile := {}, validate_only := false) -> Dictionary:
	var math := preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
	var curve := math.road_curve(region)
	var length := curve.get_baked_length()
	if length < 1.0 or length > max_length:
		return {"error": "Длина дороги должна быть от 1 до %d м." % int(max_length)}
	start_profile = math.road_with_width_profile(region, curve, start_profile)
	var widest := maxf(math.max_road_width(region), maxf(start_profile.get("width", 0.0), start_profile.get("span_end_width", 0.0)))
	var columns := maxi(2, ceili(widest / 0.25))
	var frames: Array[Transform2D] = []
	if (region.has("corner_radii_m") or region.get("closed_loop", false)) and not region.get("bridge_over_gap", false):
		frames = math.road_frames(region, curve)
	var rows := frames.size() - 1 if not frames.is_empty() else ceili(length / 0.125)
	var lift_profile := math.road_lift_profile(region, curve)
	var structure: Dictionary = region.get("road_structure", {})
	var quay: Dictionary = structure.get("quay_entry", {})
	var quay_end: int = quay.get("end", -1)
	var shore_deck_min := float(structure.get("shore_deck_min_m", -INF))
	var span: bool = structure.get("span", false)
	var span_arch: bool = span and structure.get("auto_arch", true)
	var entries := Vector2.ZERO
	if span:
		var first: Dictionary = sample.call(region.points_m[0])
		var last: Dictionary = sample.call(region.points_m[-1])
		if not first.get("solid", false) or not last.get("solid", false) \
				or (quay_end != 0 and first.get("submerged", false)) or (quay_end != 1 and last.get("submerged", false)):
			return {"error": "Поставьте свободный конец дороги на сухой земле." if quay_end >= 0 else "Поставьте оба конца пролёта на сухих краях."}
		entries = Vector2(first.position.y + start_profile.get("span_start_lift", 0.0),
			last.position.y + start_profile.get("span_end_lift", 0.0))
		if quay_end >= 0: entries[quay_end] = float(quay.height) - tile / 16.0
		if absf(entries.x - entries.y) > length * tile * 0.25:
			return {"error": "Слишком крутой пролёт. Удлините дорогу или сблизьте высоты въездов."}
	var ground_edges := PackedVector3Array()
	var vertices := PackedVector3Array()
	var heights := PackedFloat32Array()
	var water := PackedFloat32Array()
	var kinds := PackedByteArray()
	var cross_sections := PackedByteArray()
	var steps := PackedInt32Array()
	var on_ledge := false
	var stride := columns + 1
	var walked := 0.0
	var previous := curve.get_point_position(0)
	for row in range(rows + 1):
		var station := length * float(row) / rows
		var frame := frames[row] if not frames.is_empty() else _bridge_path_frame(curve, station)
		walked += previous.distance_to(frame.origin)
		previous = frame.origin
		var section := math.road_pavement_frame(region, frame, start_profile, walked)
		if span and start_profile.has("span_end_width"):
			var weight := smoothstep(maxf(0.0, length - 3.0), length, walked)
			var normal := section.x.normalized().lerp(start_profile.span_end_normal, weight).normalized()
			section.x = normal * lerpf(section.x.length(), start_profile.span_end_width * 0.5, weight)
		if quay_end >= 0:
			var entry_distance := walked if quay_end == 0 else length - walked
			var axis: Vector2 = quay.axis if quay_end == 0 else -Vector2(quay.axis)
			var taper := smoothstep(0.0, 3.0, entry_distance)
			var normal := Vector2(axis.y, -axis.x).lerp(section.x.normalized(), taper).normalized()
			section.x = normal * lerpf(minf(section.x.length(), float(quay.width) * 0.5), section.x.length(), taper)
		var full_width := true
		var cut_edge := false
		var lift := 0.0
		if lift_profile != null:
			lift = lift_profile.sample(curve.get_closest_offset(section.origin) / length)
		for col in range(columns + 1):
			var at := section.origin - section.x * lerpf(-1.0, 1.0, float(col) / columns)
			var hit: Dictionary = sample.call(at)
			var dry: bool = hit.get("solid", false) and not hit.get("submerged", false)
			var point: Vector3 = hit.position if dry else Vector3.INF
			if span:
				var fraction := clampf(walked / length, 0.0, 1.0)
				var deck := lerpf(entries.x, entries.y, fraction)
				var bed: Vector3 = hit.get("position", Vector3.INF)
				if not span_arch and not bed.is_finite():
					return {"error": "Под сплошной кладкой нужна земля. Над пустотой поставьте мост."}
				var end_lift: float = start_profile.get("span_start_lift" if row == 0 else "span_end_lift", 0.0)
				if quay_end < 0 and (row == 0 or row == rows) and (not dry or absf(bed.y + end_lift - deck) > 0.18 * tile):
					return {"error": "Для каменного пролёта нужны ровные въезды по всей ширине."}
				var water_level: float = hit.get("water_y", -INF)
				if quay_end >= 0:
					var shore_distance := (1.0 - fraction if quay_end == 0 else fraction) * length
					var blend := 1.0 - smoothstep(0.0, minf(8.0, length * 0.45), shore_distance)
					var shore_y := maxf(shore_deck_min, maxf(bed.y, water_level + 0.045 * tile))
					deck = lerpf(deck, shore_y, blend)
					if blend > 0.0: deck = maxf(deck, bed.y)
				if bed.is_finite() and bed.y > deck + (0.025 if quay_end >= 0 else 0.09) * tile:
					return {"error": "Каменный пролёт пересекает склон у точки %s." % at.round()}
				var clearance := 0.035 if quay_end >= 0 else 0.08
				if water_level > deck - clearance * tile:
					return {"error": "Каменный пролёт слишком близко к воде."}
				if col == 0 or col == columns:
					ground_edges.append(bed if bed.is_finite() else _bridge_place(at, tile, place) + Vector3.UP * (deck - 2.4 * tile))
				point = bed if bed.is_finite() else _bridge_place(at, tile, place)
				point.y = deck
				dry = true
			elif quay_end >= 0 and dry:
				var approach := walked if quay_end == 0 else length - walked
				point.y = lerpf(float(quay.height) - tile / 16.0, point.y, smoothstep(0.0, 2.0, approach))
			elif lift_profile != null and (col == 0 or col == columns):
				ground_edges.append(point)
			if dry: point.y += lift
			water.append(hit.get("road_water_y", -INF))
			full_width = full_width and dry
			if dry and row > 0 and absf(point.y - vertices[-stride].y) > tile * 0.16 and vertices[-stride].is_finite() and (steps.is_empty() or steps[-1] != row):
				steps.append(row)
			if dry and col > 0 and vertices[-1].is_finite() and absf(point.y - vertices[-1].y) > tile * 0.18:
				cut_edge = true
			if col == columns / 2:
				var floor_point: Vector3 = hit.get("position", Vector3.INF)
				var kind := RoadSupport.WATER if hit.get("submerged", false) and not span else RoadSupport.VOID if not dry else RoadSupport.LEDGE if hit.has("object") else RoadSupport.GROUND
				heights.append(point.y / tile if span else (INF if kind == RoadSupport.VOID else floor_point.y / tile))
				kinds.append(kind)
			vertices.append(point)
			on_ledge = on_ledge or (dry and hit.has("object"))
		cross_sections.append(1 if full_width and not cut_edge else 0)
	var spans := _surface_road_spans(heights, kinds, cross_sections, steps, length / rows)
	var result := {"profile": {"length": length, "heights": heights, "kinds": kinds,
		"cross_sections": cross_sections, "steps": steps, "spans": spans}}
	if region.get("bridge_over_gap", false):
		if spans.size() != 1:
			result.error = "Для примерки нужен один пролёт с двумя сухими въездами."
			return result
		var bridge := _surface_road_bridge(region, curve, vertices, water, cross_sections, steps, spans[0], stride, length / rows, tile, sample, place)
		if bridge.has("deck"):
			result.profile.deck = bridge.deck
			bridge.erase("deck")
		result.merge(bridge)
		return result
	var error := ""
	if not spans.is_empty():
		error = "На линии есть разрыв. Проверьте предложенный пролёт на профиле."
	elif kinds[0] in [RoadSupport.VOID, RoadSupport.WATER] or kinds[-1] in [RoadSupport.VOID, RoadSupport.WATER]:
		error = "Один из концов линии без сухой опоры. Продлите линию до земли."
	elif cross_sections.has(0):
		error = "Под всей шириной дороги нужна сухая опора. Проверьте отмеченные участки."
	elif not steps.is_empty():
		error = "На пути ступень. Сгладьте въезд или измените линию."
	elif require_ledge and not on_ledge:
		error = "Линия должна выходить на выбранный уступ."
	if not error.is_empty():
		result.error = error
		return result
	if validate_only: return result
	result.node = _surface_road_strip(region, vertices, stride, 0, rows, tile)
	if lift_profile != null or span:
		var openings: Array = [] if span and not span_arch else structure.get("openings", []).duplicate()
		if span_arch and openings.is_empty():
			var gap := Vector2i(-1, -1)
			var gap_start := -1
			for row in range(1, rows + 1):
				var left := vertices[row * stride].y - ground_edges[row * 2].y
				var right := vertices[(row + 1) * stride - 1].y - ground_edges[row * 2 + 1].y
				if row < rows and minf(left, right) >= 0.55 * tile:
					if gap_start < 0: gap_start = row
				elif gap_start >= 0:
					if row - 1 - gap_start > gap.y - gap.x: gap = Vector2i(gap_start, row - 1)
					gap_start = -1
			if float(gap.y - gap.x) * length / rows < 1.5:
				result.node.free()
				return {"error": "На линии нет места для каменной арки. Выберите два края разрыва."}
			var count := int(structure.get("arch_count", 1))
			var gap_width := float(gap.y - gap.x) * length / rows
			var pier_width := maxf(0.75, 2.0 * length / rows)
			var opening_width := (gap_width - pier_width * (count - 1)) / count
			if opening_width < 1.5:
				result.node.free()
				return {"error": "Здесь столько арок не помещается. Уменьшите их число."}
			for index in count:
				var offset := gap.x * length / rows + index * (opening_width + pier_width)
				openings.append(Vector2((offset + opening_width * 0.5) / length, opening_width))
		var support_error := _add_road_masonry(result.node, vertices, ground_edges, stride, rows, tile,
			length, int(structure.get("finish", 2)), openings, span)
		if not support_error.is_empty():
			result.node.free()
			return {"error": support_error}
	return result


static func _add_road_masonry(road: MeshInstance3D, vertices: PackedVector3Array,
		ground_edges: PackedVector3Array, stride: int, rows: int, tile: float,
		length: float, finish: int, openings: Array, span: bool) -> String:
	var footing_depth := 0.26 * tile
	var pavement_height := tile / 16.0
	var wall_feet := ground_edges.duplicate()
	for index in wall_feet.size(): wall_feet[index].y -= footing_depth
	var arched := PackedByteArray()
	arched.resize(rows + 1)
	for opening: Vector2 in openings:
		var first := roundi((opening.x - opening.y / (2.0 * length)) * rows)
		var last := roundi((opening.x + opening.y / (2.0 * length)) * rows)
		if first < 1 or last >= rows or last - first < 4:
			return "Арке нужны простенки по обе стороны. Сдвиньте её от конца дороги."
		var middle := (first + last) / 2
		var clearance := minf(vertices[middle * stride].y - ground_edges[middle * 2].y,
			vertices[(middle + 1) * stride - 1].y - ground_edges[middle * 2 + 1].y)
		if clearance < 0.55 * tile: return "Под настилом мало места для арки. Поднимите дорогу."
		for row in range(first + 1, last):
			if arched[row] != 0: return "Арки перекрываются. Разведите их."
			arched[row] = 1
			var t := float(row - first) / (last - first)
			var rise := sqrt(4.0 * t * (1.0 - t))
			for side in 2:
				var deck := vertices[row * stride + (stride - 1) * side].y
				var spring := lerpf(ground_edges[first * 2 + side].y, ground_edges[last * 2 + side].y, t)
				if span: spring = minf(spring, ground_edges[middle * 2 + side].y + 0.18 * tile)
				# Keep the original soffit elevation through each open span.
				wall_feet[row * 2 + side].y = clampf(lerpf(spring, deck - 0.22 * tile, rise),
					minf(ground_edges[row * 2 + side].y, deck - 0.12 * tile), deck - 0.12 * tile) - 0.08
	var masonry := SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	masonry.set_smooth_group(-1)
	var count := 0
	for row in rows:
		for side in 2:
			var column := (stride - 1) * side
			var a := vertices[row * stride + column]
			var b := vertices[(row + 1) * stride + column]
			var bed_a := ground_edges[row * 2 + side]
			var bed_b := ground_edges[(row + 1) * 2 + side]
			if maxf(a.y - bed_a.y, b.y - bed_b.y) + pavement_height < 0.015: continue
			var top_a := a - road.position + Vector3.UP * pavement_height
			var top_b := b - road.position + Vector3.UP * pavement_height
			var foot_a := wall_feet[row * 2 + side] - road.position
			var foot_b := wall_feet[(row + 1) * 2 + side] - road.position
			if side == 0: add_arc_quad(masonry, top_a, top_b, foot_b, foot_a)
			else: add_arc_quad(masonry, top_b, top_a, foot_a, foot_b)
			count += 1
		if arched[row] != 0 or arched[row + 1] != 0:
			add_arc_quad(masonry, wall_feet[row * 2] - road.position,
				wall_feet[row * 2 + 1] - road.position,
				wall_feet[(row + 1) * 2 + 1] - road.position,
				wall_feet[(row + 1) * 2] - road.position)
	for row in [0, rows]:
		for col in stride - 1:
			var a := vertices[row * stride + col]
			var b := vertices[row * stride + col + 1]
			var left := ground_edges[row * 2]
			var right := ground_edges[row * 2 + 1]
			var bed_a := lerpf(left.y, right.y, float(col) / (stride - 1))
			var bed_b := lerpf(left.y, right.y, float(col + 1) / (stride - 1))
			if maxf(a.y - bed_a, b.y - bed_b) + pavement_height < 0.015: continue
			var top_a := a - road.position + Vector3.UP * pavement_height
			var top_b := b - road.position + Vector3.UP * pavement_height
			var foot_a := Vector3(a.x, bed_a - footing_depth, a.z) - road.position
			var foot_b := Vector3(b.x, bed_b - footing_depth, b.z) - road.position
			if row == 0: add_arc_quad(masonry, top_b, top_a, foot_a, foot_b)
			else: add_arc_quad(masonry, top_a, top_b, foot_b, foot_a)
			count += 1
	if count == 0: return ""
	masonry.generate_normals()
	var wall := MeshInstance3D.new()
	wall.name = "RoadMasonry"
	wall.mesh = masonry.commit()
	var material := wall_finish(Color("d4c5b1"), finish, tile)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall.material_override = material
	road.add_child(wall)
	wall.create_trimesh_collision()
	return ""


static func _surface_road_strip(region: Dictionary, vertices: PackedVector3Array, stride: int, first: int, last: int, tile: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "SurfaceRoad"
	node.position = vertices[first * stride]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta(SURFACE_ROAD_META, region.id)
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var covering: String = region.parameters.get("surface", "paving")
	strip.set_material(road_surface_material(covering, tile))
	for index in range(first * stride, (last + 1) * stride):
		strip.set_normal(Vector3.UP)
		strip.add_vertex(vertices[index] - node.position + Vector3.UP * tile / 16.0)
	for row in last - first:
		for col in stride - 1:
			var a := row * stride + col
			for index in [a, a + stride, a + stride + 1, a, a + stride + 1, a + 1]:
				strip.add_index(index)
	node.mesh = strip.commit()
	return node


static func _surface_road_bridge(region: Dictionary, curve: Curve2D, vertices: PackedVector3Array, water: PackedFloat32Array,
		sections: PackedByteArray, steps: PackedInt32Array, span: Vector2i, stride: int, spacing: float, tile: float, sample: Callable, place: Callable) -> Dictionary:
	var ends := PackedInt32Array()
	var anchors := PackedVector3Array()
	var margin := ceili(0.5 / spacing)
	var max_search := ceili(2.0 / spacing)
	for side in [-1, 1]:
		var shore := span.x if side == -1 else span.y
		for offset in range(margin, max_search + 1):
			var row: int = shore + offset * side
			var outer: int = row + margin * side
			if mini(row, outer) < 0 or maxi(row, outer) >= sections.size():
				break
			var low := INF
			var high := -INF
			for probe in range(mini(row, outer), maxi(row, outer) + 1):
				if sections[probe] == 0:
					high = INF
					break
				for col in stride:
					var y := vertices[probe * stride + col].y
					low = minf(low, y)
					high = maxf(high, y)
			if high - low > tile * 0.10:
				continue
			var bank := (vertices[row * stride] + vertices[row * stride + stride - 1]) * 0.5
			bank.y = low - tile * 0.015
			ends.append(row)
			anchors.append(bank)
			break
	if ends.size() != 2:
		return {"error": "Удлините линию до ровного сухого места по обе стороны разрыва."}
	var first := ends[0]
	var last := ends[1]
	var axis_start := curve.sample_baked(first * spacing)
	var axis_end := curve.sample_baked(last * spacing)
	var metres := (last - first) * spacing
	if metres < 2.0 or absf(anchors[1].y - anchors[0].y) > tile * metres * 0.2:
		return {"error": "Въезды моста слишком близко или сильно различаются по высоте."}
	var rise := float(region.get("bridge_rise_m", 0.0)) * tile
	var width: float = region.parameters.width_m
	var curved := false
	var previous_frame := _bridge_path_frame(curve, first * spacing)
	var chord_direction := axis_start.direction_to(axis_end)
	var deck_heights := PackedFloat32Array()
	for row in range(first, last + 1):
		var t := float(row - first) / (last - first)
		var height := _bridge_height(anchors[0].y, anchors[1].y, rise, t)
		if not deck_heights.is_empty() and absf(height / tile - deck_heights[-1]) > 0.30 * metres / (last - first):
			return {"error": "Дуга слишком крутая. Уменьшите подъём или удлините пролёт."}
		deck_heights.append(height / tile)
	for row in sections.size():
		if row < first or row > last:
			if sections[row] == 0 or steps.has(row):
				return {"error": "За пределами моста остался неподдержанный участок дороги."}
			continue
		var frame := _bridge_path_frame(curve, row * spacing)
		curved = curved or Geometry2D.get_closest_point_to_segment(frame.origin, axis_start, axis_end).distance_to(frame.origin) > 0.005
		if frame.y.dot(chord_direction) < 0.2:
			return {"error": "Пролёт разворачивается обратно. Наметьте более плавный изгиб."}
		if row > first:
			var advance := (frame.origin - previous_frame.origin).dot(frame.y)
			var edge_turn := absf((frame.x - previous_frame.x).dot(frame.y)) * width * 0.5
			if advance - edge_turn < spacing * 0.2:
				return {"error": "Для такой ширины поворот слишком тесный. Разнесите точки линии."}
		previous_frame = frame
		var deck := deck_heights[row - first] * tile
		for col in stride:
			var index := row * stride + col
			if vertices[index].is_finite() and vertices[index].y > deck + tile * 0.12:
				return {"error": "Настил пересекает берег. Измените линию моста."}
			if water[index] > deck - tile * 0.08:
				return {"error": "Настил слишком близко к воде. Выберите въезды повыше."}
	var path_frame := func(z: float) -> Transform2D:
		return _bridge_path_frame(curve, first * spacing + z)
	var local_frame := func(z: float) -> Transform3D:
		var path: Transform2D = path_frame.call(z)
		var center: Vector3 = _bridge_place(path.origin, tile, place)
		var across := _bridge_place(path.origin + path.x, tile, place) - center
		center -= anchors[0]
		center.y = 0.0
		across.y = 0.0
		across = across.normalized()
		return Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)), center)
	var supports: MeshInstance3D
	var support_style: String = region.get("bridge_supports", "none")
	if support_style != "none":
		var gap := Vector2(span.x - first, span.y - first) * spacing
		var footings := _make_bridge_supports(support_style, anchors, metres, gap, rise, width, tile, sample, path_frame, local_frame)
		if footings.has("error"):
			return footings
		supports = footings.node
	var assembly := Node3D.new()
	assembly.name = "SurfaceRoad"
	assembly.set_meta(SURFACE_ROAD_META, region.id)
	var covering: String = region.parameters.get("surface", "paving")
	var railing: String = region.get("bridge_railing", "stone")
	var planks := region.has("bridge_plank_roughness")
	var stations: Array[Transform3D] = []
	if curved or rise > 0.0 or planks:
		for index in deck_heights.size():
			var station: Transform3D = local_frame.call(index * spacing)
			station.origin.y = deck_heights[index] * tile - anchors[0].y
			stations.append(station)
	var seam := Vector2i(span.x + 1, span.y - 1)
	var plank_stations: Array[Transform3D] = []
	if planks:
		plank_stations = stations.slice(seam.x - first, seam.y - first + 1)
	var bridge: StaticBody3D
	if curved or rise > 0.0:
		bridge = _make_profiled_bridge(anchors[0], stations, spacing, width, covering, tile, railing, plank_stations)
	elif planks:
		bridge = _make_straight_bridge_deck(anchors[0], anchors[1], width, tile)
		# Keep the straight collision deck, but lay out the rails in the same
		# upright frames as the boards, including on a sloped bridge.
		var plank_to_bridge := bridge.transform.affine_inverse() * Transform3D(Basis.IDENTITY, anchors[0])
		var rail_stations: Array[Transform3D] = []
		for station in plank_stations:
			rail_stations.append(plank_to_bridge * station)
		_add_profile_bridge_rails(bridge, rail_stations, spacing, width, tile, railing, 0.0)
	else:
		bridge = make_street_bridge(anchors[0], anchors[1], width, tile, "stone", {"deck":covering, "rail":railing, "trimmed_stone":true})
	assembly.add_child(bridge)
	if supports != null:
		assembly.add_child(supports)
	# Carry the paving onto each dry end of the deck. Its collision stays in
	# the existing deck and terrain, so the visible join adds no raised edge.
	var paving_ends := Vector2i(first, last)
	for offset in range(1, ceili(0.25 / spacing) + 1):
		if paving_ends.x == first + offset - 1 and first + offset < span.x and sections[first + offset] == 1:
			paving_ends.x = first + offset
		if paving_ends.y == last - offset + 1 and last - offset > span.y and sections[last - offset] == 1:
			paving_ends.y = last - offset
	if planks:
		# The two finishes share one cross-section instead of overlapping.
		# Keep the stone through the bank, then land it on the timber height.
		for row in range(paving_ends.x, seam.x + 1):
			_set_bridge_seam_ring(vertices, row, stride, stations[row - first], anchors[0], width, tile)
		for row in range(seam.y, paving_ends.y + 1):
			_set_bridge_seam_ring(vertices, row, stride, stations[row - first], anchors[0], width, tile)
		paving_ends = seam
		bridge.get_node("Deck").hide()
		var timber := _make_bridge_planks(plank_stations, spacing, width, tile,
			float(region.bridge_plank_roughness), String(region.id).hash())
		timber.position = anchors[0]
		assembly.add_child(timber)
	for run in [Vector2i(0, paving_ends.x), Vector2i(paving_ends.y, sections.size() - 1)]:
		var approach := _surface_road_strip(region, vertices, stride, run.x, run.y, tile)
		approach.remove_meta(SURFACE_ROAD_META)
		assembly.add_child(approach, true)
	return {"node": assembly, "deck": {"rows": Vector2i(first, last), "heights": deck_heights}}


static func _set_bridge_seam_ring(vertices: PackedVector3Array, row: int, stride: int, station: Transform3D, origin: Vector3, width: float, tile: float) -> void:
	for column in stride:
		var across := (0.5 - float(column) / (stride - 1)) * width * tile
		# The road strip adds a visual offset above its input vertices.
		vertices[row * stride + column] = origin + station * Vector3(across, -tile / 16.0, 0.0)


static func _bridge_path_frame(curve: Curve2D, station: float) -> Transform2D:
	var center := curve.sample_baked(station)
	var tangent := curve.sample_baked(maxf(0, station - 0.25)).direction_to(curve.sample_baked(minf(curve.get_baked_length(), station + 0.25)))
	return Transform2D(Vector2(tangent.y, -tangent.x), tangent, center)


static func _bridge_place(point: Vector2, tile: float, place: Callable) -> Vector3:
	return place.call(point) if place.is_valid() else Vector3(point.x, 0.0, point.y) * tile


static func _make_bridge_supports(style: String, anchors: PackedVector3Array, length: float,
		gap: Vector2, rise: float, width: float, tile: float, sample: Callable, path_frame: Callable, local_frame: Callable) -> Dictionary:
	var footing := func(x: float, z: float, footprint: Vector2) -> float:
		var frame: Transform2D = path_frame.call(z)
		var height := INF
		for offset in [Vector2.ZERO, footprint, -footprint, Vector2(footprint.x, -footprint.y), Vector2(-footprint.x, footprint.y)]:
			var hit: Dictionary = sample.call(frame * (Vector2(x, 0.0) + offset))
			if not hit.get("solid", false):
				return INF
			height = minf(height, (hit.position.y - anchors[0].y) / tile)
		return height - 0.08
	var soffit := func(z: float) -> float:
		return (_bridge_height(anchors[0].y, anchors[1].y, rise, z / length) - anchors[0].y) / tile - 0.12
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	mesh.set_material(wall_material(Color("77523b")) if style == "wood" else wall_finish(Color("d4c5b1"), 2, tile))
	var span := gap.y - gap.x
	if style == "arch":
		var arch_error := _add_bridge_support_arches(mesh, gap, width, tile, footing, soffit, local_frame)
		if not arch_error.is_empty():
			return {"error": arch_error}
	else:
		var piers := maxi(1, roundi(span / 3.0))
		for index in piers:
			var z := lerpf(gap.x, gap.y, float(index + 1) / (piers + 1))
			var frame: Transform3D = local_frame.call(z)
			var top: float = soffit.call(z)
			var pier_width := width * 0.62 if style == "stone" else 0.22
			var depth := 0.55 if style == "stone" else 0.24
			for x: float in [-width * 0.31, width * 0.31] if style == "wood" else [0.0]:
				var bottom: float = footing.call(x, z, Vector2(pier_width, depth) * 0.5)
				if not is_finite(bottom) or top - bottom < 0.15:
					return {"error": "Под опорой нет подходящего твёрдого дна."}
				_add_bridge_support_box(mesh, frame, x, pier_width, depth, bottom, top, tile)
			_add_bridge_support_box(mesh, frame, 0.0, width * 0.88, depth + 0.12, top - 0.20, top, tile)
	mesh.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "BridgeSupports"
	node.mesh = mesh.commit()
	node.position = anchors[0]
	return {"node": node}


static func _add_bridge_support_box(mesh: SurfaceTool, frame: Transform3D, x: float, width: float, depth: float, bottom: float, top: float, tile: float) -> void:
	var low := Vector3(x - width * 0.5, bottom, -depth * 0.5) * tile
	var high := Vector3(x + width * 0.5, top, depth * 0.5) * tile
	var a := frame * low
	var b := frame * Vector3(high.x, low.y, low.z)
	var c := frame * Vector3(high.x, high.y, low.z)
	var d := frame * Vector3(low.x, high.y, low.z)
	var dz := frame.basis.z * depth * tile
	add_arc_quad(mesh, a, b, c, d)
	add_arc_quad(mesh, d + dz, c + dz, b + dz, a + dz)
	add_arc_quad(mesh, a, a + dz, b + dz, b)
	add_arc_quad(mesh, b, b + dz, c + dz, c)
	add_arc_quad(mesh, c, c + dz, d + dz, d)
	add_arc_quad(mesh, d, d + dz, a + dz, a)


static func _add_bridge_support_arches(mesh: SurfaceTool, gap: Vector2, width: float, tile: float, footing: Callable, soffit: Callable, local_frame: Callable) -> String:
	var span := gap.y - gap.x
	if span < 1.5:
		return "Для каменной арки нужен пролёт от 1,5 м."
	var arches := clampi(roundi(span / 3.5), 1, 6)
	var half := width * 0.42
	var pier_depth := 0.46
	var feet := PackedFloat32Array()
	for index in range(arches + 1):
		var z := lerpf(gap.x, gap.y, float(index) / arches)
		var bottom: float = footing.call(0.0, z, Vector2(half, pier_depth * 0.5))
		var top: float = soffit.call(z)
		if not is_finite(bottom) or top - bottom < 0.25:
			return "Для каменных арок нужно больше места между дном и настилом."
		feet.append(bottom)
		_add_bridge_support_box(mesh, local_frame.call(z), 0.0, half * 2.0, pier_depth, bottom, top, tile)
	for index in arches:
		var start := gap.x + index * span / arches + pier_depth * 0.40
		var end := gap.x + (index + 1) * span / arches - pier_depth * 0.40
		var crown: float = soffit.call((start + end) * 0.5) - 0.14
		if crown - maxf(feet[index], feet[index + 1]) < 0.25:
			return "Для каменной арки мало места под настилом. Поднимите дугу или выберите стойки."
		var previous := PackedVector3Array()
		for row in range(13):
			var t := float(row) / 12.0
			var z := lerpf(start, end, t)
			var top: float = soffit.call(z)
			var spring := lerpf(feet[index], feet[index + 1], t)
			var bottom := minf(top - 0.10, lerpf(spring, crown, sqrt(4.0 * t * (1.0 - t))))
			var frame: Transform3D = local_frame.call(z)
			var section := PackedVector3Array([frame * (Vector3(-half, bottom, 0) * tile), frame * (Vector3(half, bottom, 0) * tile),
				frame * (Vector3(half, top, 0) * tile), frame * (Vector3(-half, top, 0) * tile)])
			for edge in 4 if row > 0 else 0:
				var next := (edge + 1) % 4
				add_arc_quad(mesh, previous[edge], section[edge], section[next], previous[next])
			previous = section
	return ""


static func _bridge_height(start: float, end: float, rise: float, t: float) -> float:
	# The arch adds zero height and zero slope at both dry entries.
	var hump := 4.0 * t * (1.0 - t)
	return lerpf(start, end, t) + rise * hump * hump


static func make_connected_bridge(stations: Array[Transform3D], spacing: float, style: String,
		options: Dictionary) -> StaticBody3D:
	var start := stations[0].origin
	var frames: Array[Transform3D] = []
	for station in stations:
		station.origin -= start
		frames.append(station)
	var covering: String = options.get("deck", "preset")
	if covering == "preset": covering = "stone" if style == "stone" else "wood"
	var rail: String = options.get("rail", "preset")
	if rail == "preset": rail = "stone" if style == "stone" else "wood"
	if rail == "wood": rail = "lattice"
	var body := StaticBody3D.new()
	body.position = start
	var surface := _street_bridge_deck_material(covering, 1.0)
	if options.get("quay", false) and covering == "paving":
		# Use the same stone as the bank streets.
		surface.albedo_color = Color.WHITE
	if style == "broken":
		var gap := clampi(ceili(1.25 / spacing), 1, (frames.size() - 4) / 2)
		var mid := frames.size() / 2
		_add_arch_strip(body, "Deck", frames.slice(0, mid - gap + 1), Rect2(-1.0, -0.18, 2.0, 0.18), surface, 0.0, false)
		_add_arch_strip(body, "FarDeck", frames.slice(mid + gap), Rect2(-1.0, -0.18, 2.0, 0.18), surface, 0.0, false)
		var disabled_deck := CollisionShape3D.new()
		disabled_deck.name = "DeckShape"
		disabled_deck.disabled = true
		body.add_child(disabled_deck)
	else:
		var boards := covering == "wood"
		var quay: bool = options.get("quay", false)
		var rows: Vector2i = options.get("rail_rows", Vector2i(0, frames.size() - 1))
		# The promenade already supplies paving and collision on either approach.
		var deck_frames: Array[Transform3D] = frames.slice(maxi(0, rows.x - 1), mini(frames.size(), rows.y + 2))
		if quay and rows.x > 0:
			for index in deck_frames.size():
				deck_frames[index].origin.y += 0.018
		_add_arch_strip(body, "Deck", deck_frames, Rect2(-1.0, -0.18, 2.0, 0.18), surface, 0.0, true, not boards)
		if boards: body.add_child(_make_bridge_planks(deck_frames, spacing, 2.0, 1.0, 0.0, 31))
		if rail != "none":
			var rail_frames: Array[Transform3D] = frames.slice(rows.x, rows.y + 1)
			_add_profile_bridge_rails(body, rail_frames, spacing, 2.0, 1.0, rail, 0.0 if quay else 0.24, quay)
	var arch: Dictionary = options.get("quay_arch", {})
	if not arch.is_empty(): _add_quay_bridge_arch(body, frames, arch)
	var piers: Array = options.get("piers", [])
	if not piers.is_empty():
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		mesh.set_smooth_group(-1)
		mesh.set_material(wall_finish(Color("a4a8a8"), 1, 1.0))
		for pier: Dictionary in piers:
			var frame: Transform3D = pier.frame
			frame.origin -= start
			_add_bridge_support_box(mesh, frame, 0.0, pier.width, pier.depth, pier.foot - start.y, pier.top - start.y, 1.0)
		mesh.generate_normals()
		var supports := MeshInstance3D.new()
		supports.name = "BridgeSupports"
		supports.mesh = mesh.commit()
		body.add_child(supports)
		supports.create_trimesh_collision()
	for part in body.get_children():
		part.set_meta(BRIDGE_STYLE_META, true)
	body.set_meta(BRIDGE_STYLE_META, style)
	body.set_meta(BRIDGE_DECK_META, covering)
	body.set_meta(BRIDGE_RAIL_META, rail)
	return body


static func _add_quay_bridge_arch(body: StaticBody3D, frames: Array[Transform3D], arch: Dictionary) -> void:
	var first: int = arch.first
	var last: int = arch.last
	var floor: float = arch.floor
	var crown := frames[(first + last) / 2].origin.y - 0.42
	if crown - floor < 0.5: return
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := wall_finish(Color("a4a8a8"), 1, 1.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	stone.set_material(material)
	var section := func(row: int) -> PackedVector3Array:
		var frame := frames[row]
		var t := float(row - first) / (last - first)
		var opening := lerpf(floor, crown, sqrt(maxf(0.0, 1.0 - (2.0 * t - 1.0) ** 2)))
		var left := frame * Vector3(-0.97, -0.15, 0.0)
		var right := frame * Vector3(0.97, -0.15, 0.0)
		return PackedVector3Array([left, right, Vector3(right.x, opening, right.z), Vector3(left.x, opening, left.z)])
	var previous: PackedVector3Array = section.call(first)
	for row in range(first + 1, last + 1):
		var current: PackedVector3Array = section.call(row)
		for edge in [1, 2, 3]:
			var next: int = (edge + 1) % 4
			add_arc_quad(stone, previous[edge], current[edge], current[next], previous[next])
		previous = current
	stone.generate_normals()
	var masonry := MeshInstance3D.new()
	masonry.name = "КладкаАрки"
	masonry.mesh = stone.commit()
	body.add_child(masonry)


static func _make_profiled_bridge(start: Vector3, stations: Array[Transform3D], spacing: float, width: float, covering: String, tile: float, railing: String, plank_stations: Array[Transform3D]) -> StaticBody3D:
	var bridge := StaticBody3D.new()
	bridge.name = "StreetBridge"
	bridge.position = start
	var half := width * tile * 0.5
	_add_arch_strip(bridge, "Deck", stations, Rect2(-half, -0.18 * tile, 2.0 * half, 0.18 * tile), _street_bridge_deck_material(covering, tile))
	if plank_stations.is_empty():
		_add_profile_bridge_rails(bridge, stations, spacing, width, tile, railing, 0.3)
	else:
		_add_profile_bridge_rails(bridge, plank_stations, spacing, width, tile, railing, 0.0)
	return bridge


static func _add_profile_bridge_rails(bridge: StaticBody3D, stations: Array[Transform3D], spacing: float, width: float, tile: float, railing: String, inset_m: float, quay := false) -> void:
	var half := width * tile * 0.5
	var stone := wall_finish(Color("9ba3a7") if quay else Color("a89885"), 1, tile)
	var cap := wall_material(Color("858d94") if quay else Color("cbbca9"))
	var timber := wall_material(Color("79563d"))
	var inset := inset_m / spacing
	for side in [-1, 1]:
		var edge: float = side * (half - 0.075 * tile)
		var name := "Left" if side < 0 else "Right"
		_add_arch_strip(bridge, name + "Guard", stations, Rect2(edge - 0.065 * tile, 0, 0.13 * tile, 0.84 * tile), null, inset, true, false)
		if railing in ["lattice", "posts"]:
			_add_arch_strip(bridge, name + "Handrail", stations, Rect2(edge - 0.065 * tile, 0.74 * tile, 0.13 * tile, 0.10 * tile), timber, inset, false)
			if railing == "lattice":
				_add_arch_strip(bridge, name + "LowerBeam", stations, Rect2(edge - 0.042 * tile, 0.10 * tile, 0.084 * tile, 0.08 * tile), timber, inset, false)
			_add_profile_bridge_lattice(bridge, name, stations, edge, spacing, tile, timber, inset_m, railing == "lattice")
		else:
			_add_arch_strip(bridge, name + "Parapet", stations, Rect2(edge - 0.061 * tile, 0, 0.122 * tile, 0.70 * tile), stone, inset, false)
			_add_arch_strip(bridge, name + "Coping", stations, Rect2(edge - 0.084 * tile, 0.70 * tile, 0.168 * tile, 0.11 * tile), cap, inset, false)


static func _add_profile_bridge_lattice(bridge: StaticBody3D, label: String, stations: Array[Transform3D], edge: float, spacing: float, tile: float, material: Material, inset_m: float, braces := true) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	var length := (stations.size() - 1) * spacing
	var post_half_depth := 0.07
	var flush := is_zero_approx(inset_m)
	var post_inset := post_half_depth if flush else inset_m
	var ends := Vector2(post_inset, length - post_inset)
	var point_at := func(z: float, height: float) -> Vector3:
		return _bridge_station_at(stations, z / spacing) * Vector3(edge, height * tile, 0)
	if braces: _append_bridge_cross_braces(mesh, box, ends, tile, point_at, 0.76)
	var bays := maxi(1, ceili((ends.y - ends.x) / (2.1 if braces else 1.25)))
	for index in range(bays + 1):
		var z := lerpf(ends.x, ends.y, float(index) / bays)
		var frame := _bridge_station_at(stations, z / spacing)
		var depth_offset := 0.0
		if flush and (index == 0 or index == bays):
			# Set the end post face on the seam plane even on a bend.
			frame = stations[0] if index == 0 else stations[-1]
			depth_offset = post_half_depth * tile * (1.0 if index == 0 else -1.0)
		mesh.append_from(box, 0, Transform3D(frame.basis.scaled_local(Vector3(0.13, 0.90, post_half_depth * 2.0) * tile),
			frame * Vector3(edge, 0.41 * tile, depth_offset)))
	var visual := MeshInstance3D.new()
	visual.name = label + ("TimberLattice" if braces else "TimberPosts")
	visual.mesh = mesh.commit()
	visual.material_override = material
	bridge.add_child(visual)


static func _bridge_station_at(stations: Array[Transform3D], offset: float) -> Transform3D:
	var index := mini(floori(offset), stations.size() - 2)
	return stations[index].interpolate_with(stations[index + 1], offset - index)


static func _make_bridge_planks(stations: Array[Transform3D], spacing: float, width: float, tile: float, roughness: float, seed_value: int) -> MeshInstance3D:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	var material := wall_material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	mesh.set_material(material)
	var length := spacing * (stations.size() - 1)
	var count := maxi(2, roundi(length / 0.25))
	var pitch := length / count
	var half := width * 0.5
	for board in count:
		var a := _bridge_station_at(stations, (board * pitch + (0.022 if board > 0 else 0.0)) / spacing)
		var b := _bridge_station_at(stations, ((board + 1) * pitch - (0.022 if board < count - 1 else 0.0)) / spacing)
		var variation := roughness if board > 0 and board < count - 1 else 0.0
		var yaw := random.randf_range(-0.016, 0.016) / half * variation
		var lift := random.randf_range(-0.012, 0.012) * variation
		var bow := random.randf_range(-0.014, 0.018) * variation
		var tone := Color("9b6c46").lerp(Color("c69362"), random.randf())
		mesh.set_color(tone.srgb_to_linear())
		var front := _bridge_plank_end(a, half, yaw, lift, bow, tile)
		var back := _bridge_plank_end(b, half, yaw, lift, bow, tile)
		for edge in front.size():
			var next := (edge + 1) % front.size()
			add_arc_quad(mesh, front[edge], back[edge], back[next], front[next])
		add_arc_quad(mesh, front[0], front[1], front[4], front[5])
		add_arc_quad(mesh, front[1], front[2], front[3], front[4])
		add_arc_quad(mesh, back[5], back[4], back[1], back[0])
		add_arc_quad(mesh, back[4], back[3], back[2], back[1])
	mesh.set_color(Color("68462f").srgb_to_linear())
	for x in [-half * 0.58, half * 0.58]:
		var beam := [Vector3(x - 0.07, -0.22, 0) * tile, Vector3(x + 0.07, -0.22, 0) * tile,
			Vector3(x + 0.07, -0.065, 0) * tile, Vector3(x - 0.07, -0.065, 0) * tile]
		for row in range(1, stations.size()):
			for edge in 4:
				var p: Vector3 = beam[edge]
				var q: Vector3 = beam[(edge + 1) % 4]
				add_arc_quad(mesh, stations[row - 1] * p, stations[row] * p, stations[row] * q, stations[row - 1] * q)
	mesh.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "BridgePlanks"
	node.mesh = mesh.commit()
	return node


static func _bridge_plank_end(frame: Transform3D, half: float, yaw: float, lift: float, bow: float, tile: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for index in 6:
		var across := float(index if index < 3 else 5 - index)
		var x := (across - 1.0) * half
		var y := lift + (bow if is_zero_approx(x) else 0.0) - (0.085 if index < 3 else 0.0)
		points.append(frame * (Vector3(x, y, x * yaw) * tile))
	return points


static func _add_arch_strip(body: StaticBody3D, label: String, stations: Array[Transform3D], section: Rect2, material: Material, inset := 0.0, collidable := true, visible := true) -> void:
	var cross_section := [Vector3(section.position.x, section.position.y, 0), Vector3(section.end.x, section.position.y, 0),
		Vector3(section.end.x, section.end.y, 0), Vector3(section.position.x, section.end.y, 0)]
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	strip.set_smooth_group(-1)
	strip.set_material(material)
	var first := floori(inset)
	var last := ceili(stations.size() - 1 - inset)
	var start := stations[first].interpolate_with(stations[first + 1], inset - first)
	var end := stations[last].interpolate_with(stations[last - 1], last - (stations.size() - 1 - inset))
	for row in range(first + 1, last + 1):
		var a := start if row == first + 1 else stations[row - 1]
		var b := end if row == last else stations[row]
		for edge in 4:
			var p: Vector3 = cross_section[edge]
			var q: Vector3 = cross_section[(edge + 1) % 4]
			add_arc_quad(strip, a * p, b * p, b * q, a * q)
	add_arc_quad(strip, start * cross_section[0], start * cross_section[1], start * cross_section[2], start * cross_section[3])
	add_arc_quad(strip, end * cross_section[3], end * cross_section[2], end * cross_section[1], end * cross_section[0])
	strip.generate_normals()
	var mesh := strip.commit()
	if visible:
		var visual := MeshInstance3D.new()
		visual.name = label
		visual.mesh = mesh
		body.add_child(visual)
	if collidable:
		var collision := CollisionShape3D.new()
		collision.name = label + "Shape"
		collision.shape = mesh.create_trimesh_shape()
		body.add_child(collision)


static func _surface_road_spans(heights: PackedFloat32Array, kinds: PackedByteArray, sections: PackedByteArray, steps: PackedInt32Array, spacing: float) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var left := -1
	for row in kinds.size():
		if kinds[row] in [RoadSupport.VOID, RoadSupport.WATER]:
			if left < 0:
				left = row
		elif left >= 0:
			candidates.append(Vector2i(left - 1, row))
			left = -1
	for index in range(1, steps.size()):
		var drop := steps[index - 1]
		var rise := steps[index]
		if heights[drop - 1] - heights[drop] > 0.16 and heights[rise] - heights[rise - 1] > 0.16:
			candidates.append(Vector2i(drop - 1, rise))
	var spans: Array[Vector2i] = []
	for candidate in candidates:
		var span := candidate
		var shore_search := ceili(1.0 / spacing)
		# A diagonal shoreline may be dry at the centre before it is dry
		# across the deck. Look just beyond it for the first full bank.
		while span.x >= 0 and sections[span.x] == 0 and candidate.x - span.x < shore_search:
			span.x -= 1
		while span.y < sections.size() and sections[span.y] == 0 and span.y - candidate.y < shore_search:
			span.y += 1
		var metres := (span.y - span.x) * spacing
		if span.x < 0 or span.y >= sections.size() or sections[span.x] == 0 or sections[span.y] == 0 or metres < 0.5:
			continue
		if absf(heights[span.y] - heights[span.x]) <= 0.25 * metres and not spans.has(span):
			spans.append(span)
	spans.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	return spans


static func _make_straight_bridge_deck(start: Vector3, end: Vector3, width_m: float, tile: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "StreetBridge"
	body.position = (start + end) * 0.5
	var forward := start.direction_to(end)
	var side := Vector3.UP.cross(forward).normalized()
	body.basis = Basis(side, forward.cross(side), forward)
	var half_length := start.distance_to(end) / (2.0 * tile)
	var half_width := width_m * 0.5
	add_wall_box(body, "Deck", Vector3(-half_width, -0.18, -half_length),
		Vector3(half_width, 0.0, half_length), null, tile)
	return body


static func make_street_bridge(start: Vector3, end: Vector3, width_m: float, tile: float, style := "wood", options := {}) -> StaticBody3D:
	var body := _make_straight_bridge_deck(start, end, width_m, tile)
	var half_length := start.distance_to(end) / (2.0 * tile)
	var half_width := width_m * 0.5
	var rail_length := half_length - 0.3
	for edge in [-half_width + 0.07, half_width - 0.07]:
		var guard := BoxShape3D.new()
		guard.size = Vector3(0.13, 0.96, rail_length * 2.0) * tile
		var barrier := CollisionShape3D.new()
		barrier.name = "SideGuard"
		barrier.shape = guard
		barrier.position = Vector3(edge, 0.48, 0.0) * tile
		body.add_child(barrier, true)
	style_street_bridge(body, style, tile, options)
	return body


static func style_street_bridge(body: StaticBody3D, style: String, tile: float, options := {}) -> bool:
	var deck := body.get_node_or_null("DeckShape") as CollisionShape3D
	if deck == null or not deck.shape is BoxShape3D or style not in ["wood", "stone", "broken"]:
		return false
	var size: Vector3 = deck.shape.size / tile
	var half_length := size.z * 0.5
	var legacy := not body.has_meta(BRIDGE_STYLE_META)
	var broken := style == "broken"
	var material_style: String = body.get_meta(BRIDGE_MATERIAL_META, body.get_meta(BRIDGE_STYLE_META, "wood")) if broken else style
	var covering: String = options.get("deck", "preset")
	var railing: String = options.get("rail", "preset")
	if covering == "preset":
		covering = body.get_meta(BRIDGE_DECK_META, material_style) if broken else material_style
	if railing == "preset":
		railing = body.get_meta(BRIDGE_RAIL_META, material_style) if broken else material_style
	for child in body.get_children():
		if child.has_meta(BRIDGE_STYLE_META):
			body.remove_child(child)
			child.free()
			continue
		if child is CollisionShape3D and child.name in [&"DeckShape", &"SideGuard", &"SideGuard2"]:
			child.disabled = broken or (child != deck and railing == "none")
		if child is not MeshInstance3D:
			continue
		# Packed scenes and duplicate() can use different spellings for old
		# automatically named posts and rails.
		var part_name := String(child.name)
		var old_box: bool = legacy and child.mesh is BoxMesh and (child.name in [&"Deck", &"Handrail", &"Post", &"Stringer"]
			or part_name.trim_prefix("@MeshInstance3D@").is_valid_int()
			or part_name.trim_prefix("_MeshInstance3D_").is_valid_int())
		if old_box:
			body.remove_child(child)
			child.free()
	var surface := _street_bridge_deck_material(covering, tile)
	if broken:
		var gap := minf(half_length - 0.3, maxf(1.25, half_length * 0.55))
		_add_street_bridge_span(body, size, Vector2(-half_length, -gap), tile, surface, railing, true)
		_add_street_bridge_span(body, size, Vector2(gap, half_length), tile, surface, railing, true)
		body.set_meta(BRIDGE_MATERIAL_META, material_style)
	else:
		_add_street_bridge_span(body, size, Vector2(-half_length, half_length), tile, surface, railing, false, options.get("trimmed_stone", false))
		body.remove_meta(BRIDGE_MATERIAL_META)
	body.set_meta(BRIDGE_STYLE_META, style)
	body.set_meta(BRIDGE_DECK_META, covering)
	body.set_meta(BRIDGE_RAIL_META, railing)
	return true


static func road_surface_material(covering: String, tile: float) -> StandardMaterial3D:
	return wall_finish(Color.WHITE, ROAD_SLAB_FINISH, tile) if covering == "stone" else _street_bridge_deck_material(covering, tile)


static func _street_bridge_deck_material(covering: String, tile: float) -> StandardMaterial3D:
	if covering == "stone":
		return wall_finish(Color("d4c5b1"), 2, tile)
	if covering == "paving":
		var paving := EmberVoxelSurfaceMaterials.load_compact_terrain_variant("paving")
		if paving != null and paving.albedo_texture != null:
			var material := wall_material(Color.WHITE)
			material.albedo_texture = paving.albedo_texture
			material.uv1_triplanar = true
			material.uv1_world_triplanar = true
			material.uv1_triplanar_sharpness = 8.0
			material.uv1_scale = Vector3.ONE / (tile * paving.pattern_size_m)
			return material
	return wall_material(Color("a07a57"))


static func _add_street_bridge_span(body: StaticBody3D, size: Vector3, span: Vector2, tile: float, surface: Material, railing: String, broken: bool, trimmed_stone := false) -> void:
	var half_width := size.x * 0.5
	var deck := add_wall_box(body, "Deck", Vector3(-half_width, -size.y, span.x),
		Vector3(half_width, 0.0, span.y), surface, tile, broken)
	deck.set_meta(BRIDGE_STYLE_META, true)
	if broken:
		body.get_child(-1).set_meta(BRIDGE_STYLE_META, true)
	if railing == "none": return
	var rail := span + Vector2(0.3, -0.3)
	if broken:
		var inner_inset := minf(0.12, (span.y - span.x) * 0.25)
		if span.y < 0.0:
			rail = Vector2(span.x + minf(0.3, (span.y - span.x) * 0.3), span.y - inner_inset)
		else:
			rail = Vector2(span.x + inner_inset, span.y - minf(0.3, (span.y - span.x) * 0.3))
	var bays := maxi(1, ceili((rail.y - rail.x) / (1.25 if railing == "posts" else 2.2)))
	var stone := railing == "stone"
	var trim := wall_finish(Color("a89885") if trimmed_stone else Color("b7a68e"), 1, tile) if stone else wall_material(Color("654a38"))
	for edge in [-half_width + 0.07, half_width - 0.07]:
		if broken:
			var guard := BoxShape3D.new()
			guard.size = Vector3(0.13, 0.96, rail.y - rail.x) * tile
			var barrier := CollisionShape3D.new()
			barrier.name = "BrokenSideGuard"
			barrier.shape = guard
			barrier.position = Vector3(edge, 0.48, (rail.x + rail.y) * 0.5) * tile
			barrier.set_meta(BRIDGE_STYLE_META, true)
			body.add_child(barrier, true)
		if stone:
			var wall_top := 0.70 if trimmed_stone else 0.82
			var cap_top := 0.81 if trimmed_stone else 0.96
			var cap_half := 0.084 if trimmed_stone else 0.07
			var cap := wall_material(Color("cbbca9")) if trimmed_stone else trim
			add_wall_box(body, "Parapet", Vector3(edge - 0.065, 0.0, rail.x),
				Vector3(edge + 0.065, wall_top, rail.y), trim, tile, false).set_meta(BRIDGE_STYLE_META, true)
			add_wall_box(body, "Coping", Vector3(edge - cap_half, wall_top, rail.x),
				Vector3(edge + cap_half, cap_top, rail.y), cap, tile, false).set_meta(BRIDGE_STYLE_META, true)
			add_wall_box(body, "StoneBand", Vector3(edge - 0.07, -0.34, span.x),
				Vector3(edge + 0.07, -size.y, span.y), trim, tile, false).set_meta(BRIDGE_STYLE_META, true)
			continue
		add_wall_box(body, "Handrail", Vector3(edge - 0.065, 0.83, rail.x),
			Vector3(edge + 0.065, 0.96, rail.y), trim, tile, false).set_meta(BRIDGE_STYLE_META, true)
		if railing == "lattice":
			_add_bridge_lattice(body, edge, rail, tile, trim)
		for bay in range(bays + 1):
			var z := lerpf(rail.x, rail.y, float(bay) / bays)
			add_wall_box(body, "Post", Vector3(edge - 0.085, -0.22, z - 0.085),
				Vector3(edge + 0.085, 1.02, z + 0.085), trim, tile, false).set_meta(BRIDGE_STYLE_META, true)
		add_wall_box(body, "Stringer", Vector3(edge - 0.12, -0.37, span.x),
			Vector3(edge + 0.12, -size.y, span.y), trim, tile, false).set_meta(BRIDGE_STYLE_META, true)


static func _add_bridge_lattice(body: StaticBody3D, edge: float, rail: Vector2, tile: float, material: Material) -> void:
	var bars := SurfaceTool.new()
	bars.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	var point_at := func(z: float, height: float) -> Vector3:
		return Vector3(edge, height, z) * tile
	_append_bridge_cross_braces(bars, box, rail, tile, point_at)
	var lattice := MeshInstance3D.new()
	lattice.name = "TimberLattice"
	lattice.mesh = bars.commit()
	lattice.material_override = material
	lattice.set_meta(BRIDGE_STYLE_META, true)
	body.add_child(lattice, true)


static func _append_bridge_cross_braces(bars: SurfaceTool, box: BoxMesh, rail: Vector2, tile: float, point_at: Callable, top := 0.83) -> void:
	var cells := maxi(1, ceili((rail.y - rail.x) / 0.72))
	for index in cells:
		var a := lerpf(rail.x, rail.y, float(index) / cells)
		var b := lerpf(rail.x, rail.y, float(index + 1) / cells)
		for flip in [false, true]:
			var low: Vector3 = point_at.call(b if flip else a, 0.12)
			var high: Vector3 = point_at.call(a if flip else b, top)
			var axis := low.direction_to(high)
			var side := axis.cross(Vector3.UP).normalized()
			var basis := Basis(side, axis, side.cross(axis))
			bars.append_from(box, 0, Transform3D(basis.scaled_local(Vector3(0.055 * tile, low.distance_to(high), 0.045 * tile)), (low + high) * 0.5))


static func level_origin(props: Node3D, plot_id: String, tile_size: float) -> float:
	for node in props.get_children():
		if node is Node3D and node.get_meta(META, "") == plot_id and (node.has_node("Wall") or node.has_node("Slab")):
			var height := float(node.get_meta(TOWER_HEIGHT_META, float(node.get_meta(LEVEL_META, 0)) * WALL_HEIGHT_M))
			return node.position.y - height * tile_size
	return INF


static func wall_depth(wall: Node3D) -> float:
	return float(wall.get_meta(WALL_DEPTH_META, WALL_DEPTH_M))


static func opening_defaults(kind: int) -> Dictionary:
	if kind == WALL_WINDOW:
		return {"width": 1.25, "height": 1.25, "bottom": 0.875}
	return {"width": 1.125, "height": 2.375, "bottom": 0.0}


static func minimum_wall_length(kind: int, options: Dictionary) -> float:
	return 1.0 if kind == WALL_SOLID else maxf(2.5, opening_horizontal_margin(options) * 2.0)


static func opening_horizontal_margin(options: Dictionary) -> float:
	var width := float(options.get("width", 0.0))
	var margin := width * 0.5 + 0.25
	if int(options.get("shutters", 0)) == 1:
		margin = maxf(margin, width + (OPENING_BORDER if options.get("casing", false) else 0.0) - SHUTTER_CENTER_GAP + 0.005)
	return margin


static func storey_height(settings: Dictionary, level: int) -> float:
	var heights: PackedFloat32Array = settings.get("floor_heights_m", PackedFloat32Array())
	return heights[level] if level >= 0 and level < heights.size() else WALL_HEIGHT_M


static func storey_elevation(settings: Dictionary, level: int) -> float:
	var elevation := 0.0
	for i in level: elevation += storey_height(settings, i)
	return elevation


static func wall_height(wall: Node3D) -> float:
	return float(wall.get_meta(WALL_HEIGHT_META, WALL_HEIGHT_M))


static func opening_fits(options: Dictionary, height := WALL_HEIGHT_M) -> bool:
	var clearance: Variant = options.get("shutter_gap", SHUTTER_CLEARANCE)
	if (not clearance is int and not clearance is float) or not is_finite(float(clearance)) or float(clearance) < 0.015 or float(clearance) > 0.25: return false
	for field in ["glass_opacity", "glass_roughness"]:
		var value: Variant = options.get(field, 0.5)
		if (not value is int and not value is float) or not is_finite(float(value)) or float(value) < 0 or float(value) > 1: return false
	var tint: Variant = options.get("glass_tint", GLASS_TINT)
	if not tint is Color or not Vector3(tint.r, tint.g, tint.b).is_finite(): return false
	if not options.get("glass_optics", false) is bool: return false
	return options.is_empty() or (float(options.height) + float(options.bottom) <= height - 0.125
		and (not options.get("double_leaf", false) or float(options.width) >= DOUBLE_DOOR_MIN_WIDTH))


static func asset_opening_outline(options: Dictionary) -> PackedVector2Array:
	var contour: PackedVector2Array = options.get("asset_outline", PackedVector2Array())
	var shift := Vector2(options.get("center", 0.0), options.get("bottom", 0.0))
	return Transform2D(0.0, shift) * contour


static func _add_authored_opening(wall: Node3D, body: StaticBody3D, kind: int, options: Dictionary,
		material: Material, span: float, height: float, thickness: float, tile: float, insert: Node3D) -> bool:
	var contour := asset_opening_outline(options)
	if Geometry2D.triangulate_polygon(contour).is_empty(): return false
	for point in contour:
		if point.x <= 0.0 or point.x >= span or point.y < -0.0001 or point.y >= height: return false
	# Cutting both halves at the opening centre leaves ordinary polygons without enclosed holes.
	var center := float(options.center)
	for extent in [Vector2(0.0, center), Vector2(center, span)]:
		var outlines := Geometry2D.clip_polygons(PackedVector2Array([Vector2(extent.x, 0.0),
			Vector2(extent.y, 0.0), Vector2(extent.y, height), Vector2(extent.x, height)]), contour)
		for i in outlines.size():
			var face := outlines[i]
			var title := "PlasterLeft" if extent.x == 0.0 else "PlasterRight"
			if i > 0: title += str(i)
			if add_opening_prism(body, title, face, thickness, material, tile) == null: return false
	if not body.has_node("PlasterLeft") or not body.has_node("PlasterRight"): return false
	if kind == WALL_DOOR:
		var panel := add_opening_prism(body, "DoorPanel", contour, 0.035, wall_material(Color("654737")), tile)
		if panel == null: return false
	elif kind == WALL_WINDOW:
		if insert == null: return false
		body.add_child(insert)
		var glass := CollisionPolygon3D.new()
		glass.name = "WindowInsertShape"
		glass.polygon = Transform2D.IDENTITY.scaled(Vector2.ONE * tile) * contour
		glass.depth = 0.05 * tile
		body.add_child(glass)
		_add_window_lighting(body, options)
	wall.set_meta(OPENING_META, options.merged({"kind": kind}, true))
	return true


static func opening_position_fits(options: Dictionary, span: float) -> bool:
	var half := opening_horizontal_margin(options)
	return float(options.center) >= half - 0.0001 and float(options.center) <= span - half + 0.0001


static func make_wall(a: Vector2, b: Vector2, opening: int, surface: Callable, tile_size: float, floor_y: float, on_ground: bool,
		neighbors: Array[Node3D], options: Dictionary = {}, wall_color := Color("e1c9a2"), finish_id := 0,
		depth := WALL_DEPTH_M, window_insert: Node3D = null, section_min := 1.0, height := WALL_HEIGHT_M) -> Node3D:
	var length := a.distance_to(b)
	var minimum := section_min if opening == WALL_SOLID else minimum_wall_length(opening, options)
	if opening != WALL_SOLID and options.has("center"):
		if not opening_position_fits(options, length):
			return null
		minimum = float(options.width) + 0.5
	if length + 0.0001 < minimum or length > MAX_FENCE_M or not opening_fits(options, height) or opening not in [WALL_SOLID, WALL_WINDOW, WALL_DOOR, WALL_PASSAGE]:
		return null
	var start: Vector3 = surface.call(a)
	var finish: Vector3 = surface.call(b)
	if not start.is_finite() or not finish.is_finite():
		return null
	var minimum_y := minf(start.y, finish.y)
	var maximum_y := maxf(start.y, finish.y)
	var samples := ceili(length)
	for index in range(1, samples):
		var ground: Vector3 = surface.call(a.lerp(b, float(index) / samples))
		if not ground.is_finite():
			return null
		minimum_y = minf(minimum_y, ground.y)
		maximum_y = maxf(maximum_y, ground.y)
	if not is_finite(floor_y):
		floor_y = minimum_y
	if on_ground and maxf(absf(minimum_y - floor_y), absf(maximum_y - floor_y)) > tile_size * WALL_GROUND_TOLERANCE_M:
		return null
	var delta := finish - start
	var wall := Node3D.new()
	wall.name = "PlotWall"
	wall.set_meta(WALL_DEPTH_META, depth)
	if not is_equal_approx(height, WALL_HEIGHT_M): wall.set_meta(WALL_HEIGHT_META, height)
	wall.position = Vector3(start.x, floor_y, start.z)
	wall.rotation.y = atan2(-delta.z, delta.x)
	var body := StaticBody3D.new()
	body.name = "Wall"
	wall.add_child(body)
	var span := Vector2(delta.x, delta.z).length() / tile_size
	var thickness := depth * 0.5
	var plaster := wall_finish(wall_color, finish_id, tile_size)
	add_wall_joins(wall, body, straight_wall_ends(span * tile_size), neighbors, plaster, tile_size)
	if opening in [WALL_WINDOW, WALL_DOOR, WALL_PASSAGE] and options.has("asset_outline"):
		if _add_authored_opening(wall, body, opening, options, plaster, span, height, thickness, tile_size, window_insert):
			return wall
		wall.free()
		return null
	if opening == WALL_SOLID:
		add_wall_box(body, "Plaster", Vector3(0, 0, -thickness), Vector3(span, height, thickness), plaster, tile_size)
		return wall

	var is_window := opening == WALL_WINDOW
	var double_door := opening == WALL_DOOR and bool(options.get("double_leaf", false))
	var center := float(options.get("center", span * 0.5))
	var dimensions := opening_defaults(opening) if options.is_empty() else options
	var half_width := float(dimensions.width) * 0.5
	var bottom := float(dimensions.bottom)
	var top := bottom + float(dimensions.height)
	var left := center - half_width
	var right := center + half_width
	add_wall_box(body, "PlasterLeft", Vector3(0, 0, -thickness), Vector3(left, height, thickness), plaster, tile_size)
	add_wall_box(body, "PlasterRight", Vector3(right, 0, -thickness), Vector3(span, height, thickness), plaster, tile_size)
	add_wall_box(body, "Lintel", Vector3(left, top, -thickness), Vector3(right, height, thickness), plaster, tile_size)
	if is_window:
		add_wall_box(body, "WallBelowSill", Vector3(left, 0, -thickness), Vector3(right, bottom, thickness), plaster, tile_size)
		if window_insert != null:
			body.add_child(window_insert)
			var pane := BoxShape3D.new()
			pane.size = Vector3(right - left, top - bottom, 0.05) * tile_size
			var barrier := CollisionShape3D.new()
			barrier.name = "WindowInsertShape"
			barrier.shape = pane
			barrier.position = Vector3(center, (top + bottom) * 0.5, 0) * tile_size
			body.add_child(barrier)
			_add_window_shutters(wall, body, Rect2(left, bottom, right - left, top - bottom),
				PackedVector2Array(), thickness, tile_size, options, false)
			wall.set_meta(OPENING_META, options.merged({"kind": WALL_WINDOW}))
			_add_window_lighting(body, options)
			return wall

	var trim := wall_material(Color("c8ae8d") if options.get("stone_frame", false) else Color("a48e72"))
	var border := OPENING_BORDER
	# The wooden lining reaches both wall faces; the pane stays recessed inside it.
	var frame_depth := thickness
	var top_shape := int(options.get("top_shape", 0))
	var frame_end := top - border
	var inner_cap := PackedVector2Array()
	var outer_cap := PackedVector2Array()
	var infill := window_glass(options, tile_size) if is_window else wall_material(Color("654737"))
	if top_shape == TOP_ARCH or top_shape == TOP_TRIANGLE:
		var rise := minf(half_width, float(dimensions.height) * 0.45)
		frame_end = top - rise
		outer_cap = opening_cap(center, frame_end, half_width, rise, top_shape)
		inner_cap = opening_cap(center, frame_end, half_width - border, rise - border, top_shape)
		add_opening_crown(body, outer_cap, inner_cap, top, plaster, trim, thickness, frame_depth, tile_size)
		if not double_door and opening != WALL_PASSAGE:
			add_opening_prism(body, "CrownPane", inner_cap, 0.025, infill, tile_size)
	else:
		add_wall_box(body, "FrameTop", Vector3(left, frame_end, -frame_depth), Vector3(right, top, frame_depth), trim, tile_size)
	var jamb_bottom := bottom
	if opening != WALL_PASSAGE:
		jamb_bottom += border
		add_wall_box(body, "FrameBottom", Vector3(left, bottom, -frame_depth), Vector3(right, jamb_bottom, frame_depth), trim, tile_size)
	add_wall_box(body, "FrameLeft", Vector3(left, jamb_bottom, -frame_depth), Vector3(left + border, frame_end, frame_depth), trim, tile_size)
	add_wall_box(body, "FrameRight", Vector3(right - border, jamb_bottom, -frame_depth), Vector3(right, frame_end, frame_depth), trim, tile_size)
	if double_door:
		add_double_door(body, Rect2(left + border, bottom + border, right - left - 2.0 * border, frame_end - bottom - border),
			inner_cap, infill, tile_size, int(options.get("handle", 0)))
	elif opening != WALL_PASSAGE:
		add_wall_box(body, "WindowPane" if is_window else "DoorPanel",
			Vector3(left + border, bottom + border, -0.025), Vector3(right - border, frame_end, 0.025), infill, tile_size)
		var grid := int(options.get("grid", 0))
		if grid > 0:
			add_opening_grid(body, Rect2(left + border, bottom + border, right - left - 2.0 * border, frame_end - bottom - border),
				inner_cap, [2, 2, 4, 3, 4][clampi(grid, 0, 4)], trim, tile_size, 3 if grid >= 3 else 2)
	var flower_box := is_window and bool(options.get("flower_box", false))
	if is_window and (options.get("sill", false) or flower_box):
		if flower_box:
			add_window_flower_box(body, center, bottom, thickness, right - left, tile_size,
				clampi(options.get("flower_kind", 0), 0, Flowers.SETS.size() - 1),
				clampi(options.get("flower_growth", 1), 0, 1))
		else:
			add_wall_box(body, "OuterSill", Vector3(left - 0.125, bottom - 0.125, thickness - 0.03125),
				Vector3(right + 0.125, bottom, thickness + 0.25), trim, tile_size)
		var planter := Marker3D.new()
		planter.name = "WindowBoxAnchor"
		planter.position = Vector3(center, bottom, thickness + 0.125) * tile_size
		body.add_child(planter)
	if is_window:
		_add_window_shutters(wall, body, Rect2(left, bottom, right - left, top - bottom),
			outer_cap, thickness, tile_size, options, options.get("casing", false))
	if opening == WALL_DOOR and not double_door:
		add_door_handle(body, left + border + 0.11, minf(frame_end - 0.14, top * 0.45), tile_size,
			false, "", int(options.get("handle", 0)))
	if options.get("casing", false):
		var rect := Rect2(left, bottom, right - left, top - bottom)
		add_opening_casing(body, rect, outer_cap, top_shape, thickness,
			is_window and (flower_box or not options.get("sill", false)), tile_size)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", false, false):
		var title := str(part.name)
		if part.has_meta(GRAIN_META): continue
		if title.begins_with("Frame") or title.begins_with("Casing") or title.begins_with("Grid") or title == "OuterSill":
			var upright := title.ends_with("Left") or title.ends_with("Right") or title.contains("Upright")
			part.set_meta(GRAIN_META, {"axis": Vector3.UP if upright else Vector3.RIGHT})
	if is_window:
		for title in ["WindowPane", "CrownPane"]:
			var pane := body.get_node_or_null(NodePath(title)) as MeshInstance3D
			if pane != null:
				apply_glass_uv(pane, Rect2(left, bottom, right - left, top - bottom), tile_size, options)
				if options.has("daylight"): pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_window_lighting(body, options)
		if flower_box: set_initial_finish(wall, wall_finish(Color("70503d"), 14, tile_size), FINISH_PLANTER)
	set_initial_finish(wall, wall_finish(trim.albedo_color, 14, tile_size), FINISH_FRAME)
	if not options.is_empty():
		wall.set_meta(OPENING_META, options.merged({"kind": opening}))
	return wall


static func _add_window_lighting(body: Node3D, options: Dictionary) -> void:
	var link: String = options.get(WindowLight.LINK, "")
	if not link.is_empty():
		var rig := WindowLight.new()
		rig.name = "СветИзКомнаты"
		rig.link = link
		var spot := WindowLight.beam(options, 1.0, 34.0, 0.0, 0.0, Color("ffc18b"), 1.15)
		spot.hide()
		rig.add_child(spot)
		body.add_child(rig)
	var profile: Dictionary = options.get("daylight", {})
	var energy: float = profile.get("energy", 0.0)
	if energy > 0.0:
		var light := WindowLight.beam(options, profile.side, profile.tilt, profile.yaw, energy, Color("fff1d4"), 2.05)
		light.name = "ДневнойСвет"
		body.add_child(light)


## Thin architectural glazing uses Godot's alpha/IBL path. The shared semantic
## glass profile supplies roughness/F0; screen refraction remains with object optics.
static func window_glass(options: Dictionary = {}, tile := 16.0) -> Material:
	if options.get("glass_optics", false):
		var profile: Dictionary = SurfaceProfiles.FINISH_PROFILES.crystal_rough
		var data := {"object_surface": {"version": SurfaceProfiles.VERSION, "default": "glass", "optics": {
			"enabled": true, "finish": "crystal_rough", "thickness_m": 0.05,
			"body_opacity": options.get("glass_opacity", profile.body_opacity),
			"surface_roughness": options.get("glass_roughness", profile.surface_roughness)}}}
		var optical := preload("res://scripts/ember_voxel_prefab.gd").refractive_material(data)
		optical.set_shader_parameter("optics_thickness_m", 0.05 * tile)
		# Optical vertices use metres, with a node scale back to the map grid.
		# The common shader's normal basis includes inverse model scale.
		optical.set_shader_parameter("optics_surface_detail", SurfaceProfiles.optics_parameters(data).surface_detail * tile)
		optical.set_meta("optics_unit_scale", tile)
		return optical
	var material := StandardMaterial3D.new()
	var role: Vector4 = SurfaceProfiles.PROFILES.glass
	var tint: Color = options.get("glass_tint", GLASS_TINT)
	material.albedo_color = Color(tint, float(options.get("glass_opacity", GLASS_OPACITY)))
	material.roughness = float(options.get("glass_roughness", role.y))
	material.metallic_specular = role.z / 0.08
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.disable_receive_shadows = true
	if _window_glass_wash == null:
		_window_glass_wash = GradientTexture2D.new()
		_window_glass_wash.width = 128; _window_glass_wash.height = 128
		_window_glass_wash.fill_from = Vector2.ZERO; _window_glass_wash.fill_to = Vector2.ONE
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0, 0.30, 0.35, 0.40, 0.67, 0.70, 0.74, 1])
		var blue := Color(0.54, 0.76, 0.92, 0.84)
		gradient.colors = PackedColorArray([blue, blue, Color(0.95, 0.98, 1, 1), blue, blue, Color(0.86, 0.94, 1, 0.96), blue, blue])
		_window_glass_wash.gradient = gradient
	material.albedo_texture = _window_glass_wash
	return material


## Both the lower pane and shaped crown sample one continuous sheet.
static func apply_glass_uv(part: MeshInstance3D, opening: Rect2, tile: float, options: Dictionary = {}) -> void:
	var arrays := part.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tex := PackedVector2Array()
	var unit := tile if options.get("glass_optics", false) else 1.0
	for i in vertices.size():
		var physical := vertices[i] * part.scale
		var p := physical + part.position
		tex.append(Vector2((p.x / tile - opening.position.x) / opening.size.x,
			(opening.end.y - p.y / tile) / opening.size.y))
		vertices[i] = physical / unit
	arrays[Mesh.ARRAY_VERTEX] = vertices
	part.scale = Vector3.ONE * unit
	arrays[Mesh.ARRAY_TEX_UV] = tex
	var flags := 0
	if options.get("glass_optics", false):
		var colors := PackedColorArray(); colors.resize(vertices.size())
		colors.fill(Color(options.get("glass_tint", GLASS_TINT), 1.0))
		arrays[Mesh.ARRAY_COLOR] = colors
		var custom := PackedFloat32Array()
		var role: Vector4 = SurfaceProfiles.PROFILES.glass
		for i in vertices.size(): custom.append_array(PackedFloat32Array([role.x, role.y, role.z, role.w]))
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	else:
		arrays[Mesh.ARRAY_COLOR] = null; arrays[Mesh.ARRAY_CUSTOM0] = null
	var mapped := ArrayMesh.new()
	mapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mapped.surface_set_material(0, part.mesh.surface_get_material(0))
	part.mesh = mapped


static func add_window_flower_box(body: Node3D, center: float, bottom: float, face: float, width: float,
		tile: float, kind := 0, growth := 1) -> void:
	var flower_box := Node3D.new()
	flower_box.name = "WindowFlowerBox"
	flower_box.position = Vector3(center - width * 0.5 - 0.045, bottom - 0.25, face + 0.0125) * tile
	body.add_child(flower_box)
	var length := width + 0.09
	var depth := 0.34
	var border := 0.045
	var wood := wall_material(Color("70503d"))
	add_wall_box(flower_box, "Bottom", Vector3.ZERO, Vector3(length, border, depth), wood, tile, false)
	for index in 2:
		var z := 0.0 if index == 0 else depth - border
		add_wall_box(flower_box, "LongSide%d" % index, Vector3(0.0, border, z),
			Vector3(length, 0.20, z + border), wood, tile, false)
	for index in 2:
		var x := 0.0 if index == 0 else length - border
		add_wall_box(flower_box, "End%d" % index, Vector3(x, border, border),
			Vector3(x + border, 0.20, depth - border), wood, tile, false)
	var soil := add_wall_box(flower_box, "Soil", Vector3(border, border, border),
		Vector3(length - border, 0.17, depth - border), wall_material(Color.WHITE), tile, false)
	if _planter_soil_material == null:
		_planter_soil_material = SurfaceMaterials.compact_terrain_material()
		SurfaceMaterials.set_compact_terrain_roles(_planter_soil_material,
			PackedStringArray(["soil"]), PackedStringArray(["soil_grain"]))
		_planter_soil_material.set_shader_parameter("smooth_surface_enabled", true)
		_planter_soil_material.set_shader_parameter("ember_texture_world_unit", tile)
	var arrays := soil.mesh.surface_get_arrays(0)
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(Color(1.0, 0.0, 0.0, 0.0))
	arrays[Mesh.ARRAY_COLOR] = colors
	var uv := PackedVector2Array()
	uv.resize(count)
	uv.fill(Vector2.ZERO)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _planter_soil_material)
	soil.mesh = mesh
	var plants := GrassPatch.new()
	plants.name = "Plants"
	plants.position = Vector3(border, 0.17, border) * tile
	plants.detail_kind = 3
	plants.flower_growth = growth
	plants.planting_mound_height = minf(0.14, (depth - border * 2.0) * 0.60)
	plants.painted_only = true
	plants.cover_pattern = load(Flowers.SETS[kind][1])
	plants.planting_bounds = Rect2(Vector2.ZERO, Vector2(length - border * 2.0, depth - border * 2.0))
	plants.tuft_size = 0.80 if growth == 1 else 0.78
	plants.detail_jitter = 0.55
	plants.detail_variation = 0.35 if growth == 1 else 0.14
	plants.scatter_seed = 19 + kind * 13
	var cells := {}
	for z in ceili(plants.planting_bounds.size.y / GrassPatch.Detail.CELL_M):
		for x in ceili(plants.planting_bounds.size.x / GrassPatch.Detail.CELL_M):
			cells[Vector2i(x, z)] = 200.0 if growth == 1 else 90.0
	plants.density_cells = cells
	flower_box.add_child(plants)


static func wall_arc(start: Vector2, through: Vector2, end: Vector2, width := WALL_DEPTH_M) -> Dictionary:
	if not start.is_finite() or not through.is_finite() or not end.is_finite():
		return {}
	var u := through - start
	var v := end - start
	var cross := u.cross(v)
	if minf(u.length(), through.distance_to(end)) < 0.5 or absf(cross) < 0.01:
		return {}
	var center := start + (Vector2(v.y, -v.x) * u.length_squared()
		+ Vector2(-u.y, u.x) * v.length_squared()) / (2.0 * cross)
	var radius := start.distance_to(center)
	var first_angle := (start - center).angle()
	var sweep := fposmod((end - center).angle() - first_angle, TAU)
	if fposmod((through - center).angle() - first_angle, TAU) > sweep:
		sweep -= TAU
	return sample_wall_arc(start, end, center, radius, sweep, 1.0, width)


static func rounded_wall_corner(first: Vector2, corner: Vector2, last: Vector2, radius: float, depth := WALL_DEPTH_M) -> Dictionary:
	var a := (first - corner).normalized()
	var b := (last - corner).normalized()
	var angle := acos(clampf(a.dot(b), -1.0, 1.0))
	if not is_finite(radius) or radius < 0.75 or angle < 0.01 or angle > PI - 0.01:
		return {}
	var cut := radius / tan(angle * 0.5)
	if cut > minf(first.distance_to(corner), last.distance_to(corner)) - 1.0:
		return {}
	var start := corner + a * cut
	var end := corner + b * cut
	var center := corner + (a + b).normalized() * (radius / sin(angle * 0.5))
	var arc := sample_wall_arc(start, end, center, radius, -signf(a.cross(b)) * (PI - angle), 0.0, depth)
	if not arc.is_empty():
		arc.cut = cut
	return arc


static func sample_wall_arc(start: Vector2, end: Vector2, center: Vector2, radius: float, sweep: float,
		minimum_length := 1.0, width := WALL_DEPTH_M) -> Dictionary:
	var length := radius * absf(sweep)
	if radius < maxf(0.75, width * 0.5 + 0.25) or absf(sweep) > PI + 0.001 or length < minimum_length or length > MAX_FENCE_M:
		return {}
	var first_angle := (start - center).angle()
	var segments := maxi(ceili(length / 0.4), ceili(absf(sweep) / deg_to_rad(6.0)))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in segments + 1:
		var radial := Vector2.from_angle(first_angle + sweep * float(index) / segments)
		var point := start if index == 0 else (end if index == segments else center + radial * radius)
		var offset := -radial * signf(sweep) * width * 0.5
		left.append(point + offset)
		right.append(point - offset)
	var start_radial := (start - center).normalized()
	var end_radial := (end - center).normalized()
	return {"left": left, "right": right,
		"start_direction": Vector2(-start_radial.y, start_radial.x) * signf(sweep),
		"end_direction": Vector2(end_radial.y, -end_radial.x) * signf(sweep)}


static func docked_wall_arc(start: Vector2, through: Vector2, end: Vector2, outward: Vector2, end_outward: Vector2,
		width := ARC_WALK_WIDTH_M) -> Dictionary:
	# Leave a short straight throat at each face so the built mesh also meets it squarely.
	var throat := WALL_DEPTH_M
	var entry := start + outward * throat
	var exit := end + end_outward * throat
	var first := through - entry
	var last := exit - through
	if minf(first.dot(outward), last.dot(-end_outward)) < 1.5 or first.length() + last.length() > MAX_FENCE_M:
		return {}
	var tangent := (first.normalized() + last.normalized()).normalized()
	if tangent.is_zero_approx():
		return {}
	var join := tangent * minf(first.length(), last.length()) / 3.0
	var half := width * 0.5
	var start_offset := Vector2(-outward.y, outward.x) * half
	var end_offset := Vector2(end_outward.y, -end_outward.x) * half
	var left := PackedVector2Array([start + start_offset])
	var right := PackedVector2Array([start - start_offset])
	var previous := start
	var length := throat
	for segment in [[entry, entry + outward * first.length() * 0.4, through - join, through],
			[through, through + join, exit + end_outward * last.length() * 0.4, exit]]:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var c: Vector2 = segment[2]
		var d: Vector2 = segment[3]
		var steps := ceili((a.distance_to(b) + b.distance_to(c) + c.distance_to(d)) / 0.3)
		for index in range(0 if left.size() == 1 else 1, steps + 1):
			var t := float(index) / steps
			var point := a.bezier_interpolate(b, c, d, t)
			var direction := a.bezier_derivative(b, c, d, t).normalized()
			if direction.is_zero_approx():
				return {}
			var offset := Vector2(-direction.y, direction.x) * half
			var l := point + offset
			var r := point - offset
			# The full width stays outside the two landing faces. Reject folded inner edges.
			if minf((l - start).dot(outward), (r - start).dot(outward)) < -0.001 \
					or minf((l - end).dot(end_outward), (r - end).dot(end_outward)) < -0.001:
				return {}
			var step := point - previous
			if minf((l - left[-1]).dot(step), (r - right[-1]).dot(step)) <= 0.0:
				return {}
			length += step.length()
			left.append(l)
			right.append(r)
			previous = point
	if length + throat > MAX_FENCE_M:
		return {}
	left.append(end + end_offset)
	right.append(end - end_offset)
	return {"left": left, "right": right, "start_direction": outward, "end_direction": end_outward}


static func shorten_solid_wall(wall: Node3D, at_start: bool, cut: float, tile_size: float) -> Node3D:
	var replacement := wall.duplicate() as Node3D
	var body := replacement.get_node("Wall")
	var visual := body.get_node("Plaster") as MeshInstance3D
	var collision := body.get_node("PlasterShape") as CollisionShape3D
	var mesh := BoxMesh.new()
	mesh.size = visual.mesh.get_aabb().size
	mesh.material = visual.mesh.surface_get_material(0)
	var shape := collision.shape.duplicate() as BoxShape3D
	var endpoint := Vector3.ZERO if at_start else Vector3.RIGHT * wall_end(wall)
	for child in body.get_children():
		# The first vertex of the corner filler is the original junction.
		if child is MeshInstance3D and str(child.name).begins_with("Corner"):
			if (child.mesh.get_faces()[0] - endpoint).length() < tile_size * 0.0001:
				child.free()
		elif child is CollisionShape3D and child.shape is ConvexPolygonShape3D:
			if (child.shape.points[0] - endpoint).length() < tile_size * 0.0001:
				child.free()
	mesh.size.x -= cut
	shape.size = mesh.size
	visual.mesh = mesh
	if WALL_FINISHES[wall_finish_id(visual.get_active_material(0))].get("grain", false):
		apply_grain_uv(visual)
	collision.shape = shape
	visual.position.x += cut * (0.5 if at_start else -0.5)
	collision.position = visual.position
	if at_start:
		replacement.position += replacement.basis.x * cut
		for child: Node3D in body.get_children():
			child.position.x -= cut
	return replacement


static func make_arc_wall(arc: Dictionary, surface: Callable, tile_size: float, floor_y: float, on_ground: bool,
		neighbors: Array[Node3D], color: Color, finish: int, walk_height := 0.0, wall_height := WALL_HEIGHT_M) -> Node3D:
	var left: PackedVector2Array = arc.left
	var right: PackedVector2Array = arc.right
	var start: Vector3 = surface.call((left[0] + right[0]) * 0.5)
	var end: Vector3 = surface.call((left[-1] + right[-1]) * 0.5)
	if not start.is_finite() or not end.is_finite():
		return null
	if not is_finite(floor_y):
		floor_y = start.y
	var origin := Vector3(start.x, floor_y, start.z)
	var height := wall_height * tile_size
	if walk_height > 0.0:
		# Slightly below the landing slab to avoid flicker where they overlap.
		height = (walk_height + FLOOR_TOP_M - 0.002) * tile_size
	var left_edge := PackedVector3Array()
	var right_edge := PackedVector3Array()
	for index in left.size():
		var a: Vector3 = surface.call(left[index])
		var b: Vector3 = surface.call(right[index])
		if not a.is_finite() or not b.is_finite() or (on_ground and maxf(absf(a.y - floor_y), absf(b.y - floor_y)) > tile_size * 0.125):
			return null
		a.y = floor_y
		b.y = floor_y
		left_edge.append(a - origin)
		right_edge.append(b - origin)

	var wall := Node3D.new()
	wall.name = "PlotArcWalk" if walk_height > 0.0 else "PlotArcWall"
	wall.position = origin
	var width := left[0].distance_to(right[0])
	wall.set_meta(WALK_WIDTH_META if walk_height > 0.0 else WALL_DEPTH_META, width)
	var first: Vector2 = arc.start_direction
	var last: Vector2 = arc.end_direction
	var endpoints := PackedVector3Array([Vector3.ZERO, Vector3(first.x, 0, first.y),
		Vector3(end.x - origin.x, 0, end.z - origin.z), Vector3(last.x, 0, last.y)])
	wall.set_meta(ARC_ENDS_META, endpoints)
	var body := StaticBody3D.new()
	body.name = "Wall"
	wall.add_child(body)
	var plaster := wall_finish(color, finish, tile_size)
	var surface_mesh := SurfaceTool.new()
	surface_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface_mesh.set_material(plaster)
	add_arc_strip(surface_mesh, left_edge, right_edge, 0.0, height)
	var visual := finish_arc_mesh(body, "ArcSurface", surface_mesh)
	add_arc_collision(body, "ArcShape", visual.mesh)
	if walk_height > 0.0:
		add_arc_parapet(wall, left_edge, right_edge, height, tile_size)
	else:
		add_wall_joins(wall, body, endpoints, neighbors, plaster, tile_size)
	return wall


static func add_arc_strip(surface: SurfaceTool, left: PackedVector3Array, right: PackedVector3Array, bottom: float, top: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for index in left.size():
		rings.append(PackedVector3Array([left[index] + Vector3.UP * bottom, right[index] + Vector3.UP * bottom,
			right[index] + Vector3.UP * top, left[index] + Vector3.UP * top]))
	_add_arc_rings(surface, rings)


static func add_tapered_round_wall(surface: SurfaceTool, center: Vector2, inner: float, outer_base: float,
		outer_top: float, start: float, sweep: float, from: float, height: float, close_ends: bool) -> void:
	var bottom_radius := lerpf(outer_base, outer_top, from / height)
	var rings: Array[PackedVector3Array] = []
	for at in radial_path(outer_base, start, sweep):
		var direction := at / outer_base
		var inside := center + direction * inner
		var bottom := center + direction * bottom_radius
		var top := center + direction * outer_top
		rings.append(PackedVector3Array([Vector3(inside.x, from, inside.y), Vector3(bottom.x, from, bottom.y),
			Vector3(top.x, height, top.y), Vector3(inside.x, height, inside.y)]))
	_add_arc_rings(surface, rings, close_ends)


static func _add_arc_rings(surface: SurfaceTool, rings: Array[PackedVector3Array], close_ends := true) -> void:
	for side in 4:
		surface.set_smooth_group(side)
		var next := (side + 1) % 4
		for index in rings.size() - 1:
			add_arc_quad(surface, rings[index][side], rings[index + 1][side], rings[index + 1][next], rings[index][next])
	surface.set_smooth_group(-1)
	if close_ends:
		add_arc_quad(surface, rings[0][0], rings[0][1], rings[0][2], rings[0][3])
		add_arc_quad(surface, rings[-1][3], rings[-1][2], rings[-1][1], rings[-1][0])


static func finish_arc_mesh(body: Node3D, title: String, surface: SurfaceTool) -> MeshInstance3D:
	surface.generate_normals()
	surface.index()
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = surface.commit()
	body.add_child(visual)
	return visual


static func add_arc_collision(body: StaticBody3D, title: String, mesh: Mesh) -> void:
	var shape := CollisionShape3D.new()
	shape.name = title
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)


static func add_arc_parapet(wall: Node3D, left: PackedVector3Array, right: PackedVector3Array, deck: float, tile: float) -> void:
	var inner_left := PackedVector3Array()
	var inner_right := PackedVector3Array()
	for index in left.size():
		var across := (right[index] - left[index]).normalized() * CRENEL_WIDTH_M * tile
		inner_left.append(left[index] + across)
		inner_right.append(right[index] - across)
	add_parapet_runs(wall, [[left, inner_left], [inner_right, right]], deck, tile)


static func add_parapet_runs(piece: Node3D, runs: Array, deck: float, tile: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Railing"
	piece.add_child(body)
	var stone := wall_material(Color("c8ae8d"))
	var base := SurfaceTool.new()
	var teeth := SurfaceTool.new()
	var guard := SurfaceTool.new()
	for surface in [base, teeth, guard]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(stone)
	var lip := deck + CRENEL_BASE_M * tile
	var top := deck + GUARD_HEIGHT_M * tile
	for pair in runs:
		add_arc_strip(base, pair[0], pair[1], deck, lip)
		add_arc_strip(guard, pair[0], pair[1], deck, top)
		var stations: Array[float] = [0.0]
		for index in pair[0].size() - 1:
			stations.append(stations[-1] + pair[0][index].distance_to(pair[0][index + 1]))
		var length := stations[-1]
		var count := maxi(1, roundi(length / (1.25 * tile)))
		var stride := length / count
		for index in count:
			var from := _parapet_station(stations, stride * (index + 0.15))
			var to := _parapet_station(stations, stride * (index + 0.75))
			add_arc_strip(teeth, arc_slice(pair[0], from, to), arc_slice(pair[1], from, to), lip, top)
	finish_arc_mesh(body, "StoneBorder", base)
	finish_arc_mesh(body, "Crenellations", teeth)
	add_arc_collision(body, "RailingShape", guard.commit())


static func _parapet_station(stations: Array[float], distance: float) -> float:
	var end := clampi(stations.bsearch(distance), 1, stations.size() - 1)
	var start := end - 1
	var span := stations[end] - stations[start]
	return float(start) + (distance - stations[start]) / span if span > 0.0 else float(start)


static func inset_parapet_outline(outline: PackedVector2Array) -> PackedVector2Array:
	var side := 1.0 if Geometry2D.is_polygon_clockwise(outline) else -1.0
	var inner := PackedVector2Array()
	for i in outline.size():
		var at := outline[i]
		var before := outline[posmod(i - 1, outline.size())].direction_to(at).orthogonal() * side
		var after := at.direction_to(outline[(i + 1) % outline.size()]).orthogonal() * side
		var miter := before + after
		var support := miter.dot(before)
		if support < 0.1: return PackedVector2Array()
		inner.append(at + miter * (CRENEL_WIDTH_M / support))
	return inner


static func add_perimeter_parapet(parent: Node3D, outline: PackedVector2Array, inner: PackedVector2Array,
		level: float, closed := true) -> void:
	var outside := PackedVector3Array()
	var inside := PackedVector3Array()
	for i in outline.size():
		outside.append(flat_vertex(outline[i], 1.0))
		inside.append(flat_vertex(inner[i], 1.0))
	if closed:
		outside.append(outside[0])
		inside.append(inside[0])
	# A clockwise path puts the visible outside faces on the outside of the ring.
	if not Geometry2D.is_polygon_clockwise(outline):
		outside.reverse()
		inside.reverse()
	add_parapet_runs(parent, [[outside, inside]], level, 1.0)


static func rampart_strip(a: Vector2, b: Vector2, width: float) -> Dictionary:
	var span := a.distance_to(b)
	if not is_finite(span) or span < 1.5 or span > MAX_FENCE_M or width < 2.0 or width > 4.0: return {}
	var direction := a.direction_to(b)
	var side := Vector2(-direction.y, direction.x) * width * 0.5
	return {"left": PackedVector2Array([a + side, b + side]), "right": PackedVector2Array([a - side, b - side]),
		"start_direction": direction, "end_direction": -direction}


static func make_rampart(strip: Dictionary, base: float, deck: float, capped: bool, opening := {}) -> Node3D:
	var surface := func(at: Vector2) -> Vector3: return Vector3(at.x, base, at.y)
	var wall := make_arc_wall(strip, surface, 1.0, base, false, [], Color("b7aa96"), 2,
		deck - base - FLOOR_TOP_M)
	if wall == null: return null
	wall.name = "КрепостнаяСтена"
	wall.set_meta(RAMPART_DECK_META, deck - base)
	if not opening.is_empty():
		var a: Vector2 = strip.left[0].lerp(strip.right[0], 0.5)
		var b: Vector2 = strip.left[1].lerp(strip.right[1], 0.5)
		var depth: float = strip.left[0].distance_to(strip.right[0])
		var masonry := make_wall(a, b, WALL_PASSAGE, surface, 1.0, base, false, [], opening,
			Color("b7aa96"), 2, depth, null, 1.0, deck - base - 0.002)
		if masonry == null:
			wall.free()
			return null
		var body := masonry.get_node("Wall") as StaticBody3D
		masonry.remove_child(body)
		body.transform = wall.transform.affine_inverse() * masonry.transform * body.transform
		wall.get_node("Wall").free()
		wall.add_child(body)
		masonry.free()
		_install_rampart_gate(wall)
	if capped:
		var runs := []
		for end in [0, 1]:
			var left: Vector2 = strip.left[end]
			var right: Vector2 = strip.right[end]
			var forward: Vector2 = strip.start_direction if end == 0 else strip.end_direction
			var move := forward * CRENEL_WIDTH_M
			var a := Vector3(left.x, base, left.y) - wall.position
			var b := Vector3(right.x, base, right.y) - wall.position
			var inside := Vector3(move.x, 0.0, move.y)
			runs.append([[b, a], [b + inside, a + inside]] if end == 0 else [[a, b], [a + inside, b + inside]])
		add_parapet_runs(wall, runs, deck - base, 1.0)
	return wall


static func install_saved_rampart_gates(props: Node) -> void:
	for piece in props.get_children():
		if piece.has_meta(RAMPART_META): _install_rampart_gate(piece)
		var compound := piece.get_node_or_null("КорпусаИПереходы")
		if compound != null:
			for part in compound.get_children():
				if part.has_meta(RAMPART_META) or str(part.name).begins_with("КрепостнаяСтена"):
					_install_rampart_gate(part)


static func _install_rampart_gate(wall: Node3D) -> void:
	var masonry := wall.get_node_or_null("Wall") as StaticBody3D
	if masonry == null or not masonry.has_node("CrownFrame") or masonry.has_node("СтворкиВорот"): return
	var left := masonry.get_node_or_null("FrameLeft") as MeshInstance3D
	var right := masonry.get_node_or_null("FrameRight") as MeshInstance3D
	var lintel := masonry.get_node_or_null("Lintel") as MeshInstance3D
	if left == null or right == null or lintel == null: return
	# Older ramparts already contain these jambs and the lintel as authored geometry.
	var left_bounds := left.transform * left.get_aabb()
	var right_bounds := right.transform * right.get_aabb()
	var lintel_bounds := lintel.transform * lintel.get_aabb()
	var a := left_bounds.end.x + 0.012
	var b := right_bounds.position.x - 0.012
	var spring := left_bounds.end.y
	var peak := lintel_bounds.position.y - OPENING_BORDER - 0.012
	var bottom := left_bounds.position.y + 0.015
	if b - a < 0.65 or peak - spring < 0.1 or spring <= bottom: return
	var center := (a + b) * 0.5
	var cap := opening_cap(0.0, spring, (b - a) * 0.5, peak - spring, TOP_ARCH)
	var opening := Rect2(a - center, bottom, b - a, spring - bottom)
	var gate := EmberInteract.new()
	gate.name = "СтворкиВорот"
	gate.position = Vector3(center, 0.0, lintel_bounds.position.z - 0.085)
	gate.door_prompt = "Открыть ворота"
	gate.swing_close_prompt = "Закрыть ворота"
	gate.swing_open_seconds = 0.7
	gate.collision_layer = 0
	gate.monitoring = false
	var timber := wall_finish(Color("5c3c28"), 14, 1.0)
	var iron := wall_material(Color("393b37"))
	for side: int in [-1, 1]:
		var is_left := side < 0
		var hinge := opening.position.x if is_left else opening.end.x
		var leaf := AnimatableBody3D.new()
		leaf.name = "SwingLeaf" if is_left else "SecondSwingLeaf"
		leaf.position.x = hinge
		leaf.sync_to_physics = false
		gate.add_child(leaf)
		var contour := Transform2D(0.0, Vector2(-hinge, 0.0)) * _half_door_outline(opening, cap, is_left)
		if add_opening_prism(leaf, "ДеревяннаяСтворка", contour, 0.055, timber, 1.0) == null:
			gate.free()
			return
		var tip := -hinge - (DOUBLE_DOOR_GAP * 0.5 if is_left else -DOUBLE_DOOR_GAP * 0.5)
		for fraction: float in [0.28, 0.69]:
			var y := lerpf(bottom, spring, fraction)
			add_wall_box(leaf, "ЖелезнаяПолоса", Vector3(minf(0.0, tip), y, -0.066),
				Vector3(maxf(0.0, tip), y + 0.07, 0.066), iron, 1.0, false)
	var reach := (b - a) * 0.5 + 0.15
	var use_zone := CollisionShape3D.new()
	use_zone.name = "Shape"
	var use_box := BoxShape3D.new()
	use_box.size = Vector3(b - a, 1.35, reach + 1.15)
	use_zone.shape = use_box
	use_zone.position = Vector3(0.0, bottom + 0.675, -reach * 0.5)
	gate.add_child(use_zone)
	var clearance := Area3D.new()
	clearance.name = "SwingClearance"
	clearance.collision_layer = 0
	clearance.collision_mask = 3
	clearance.monitorable = false
	var sweep := CollisionShape3D.new()
	sweep.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(b - a + 0.14, peak - bottom, reach + 0.08)
	sweep.shape = box
	sweep.position = Vector3(0.0, (peak + bottom) * 0.5, (0.08 - reach) * 0.5)
	clearance.add_child(sweep)
	gate.add_child(clearance)
	masonry.add_child(gate)


static func arc_slice(edge: PackedVector3Array, from: float, to: float) -> PackedVector3Array:
	var first := floori(from)
	var last := floori(to)
	var points := PackedVector3Array([edge[first].lerp(edge[first + 1], from - first)])
	for index in range(first + 1, ceili(to)):
		points.append(edge[index])
	points.append(edge[last].lerp(edge[mini(last + 1, edge.size() - 1)], to - last))
	return points


static func add_arc_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]:
		surface.add_vertex(point)


static func placed_opening_kind(wall: Node3D) -> int:
	if wall.has_node("Wall/WindowPane") or wall.has_node("Wall/FacadeWindow"):
		return WALL_WINDOW
	if wall.has_node("Wall/DoorPanel") or wall.has_node("Wall/DoorLeafLeft") or wall.has_node("НаружнаяДверь/SwingLeaf"):
		return WALL_DOOR
	if wall.get_meta(OPENING_META, {}).get("kind") == WALL_PASSAGE: return WALL_PASSAGE
	return WALL_SOLID


static func is_exterior_wall(wall: Node3D, house: Node3D) -> bool:
	var room_owners: Array = wall.get_meta(&"_ember_room_owners", [])
	return wall.get_parent() == house or room_owners.size() == 1


static func placed_opening_options(wall: Node3D, tile_size: float) -> Dictionary:
	var kind := placed_opening_kind(wall)
	if kind == WALL_SOLID:
		return {}
	var options := opening_defaults(kind).merged(wall.get_meta(OPENING_META, {}), true)
	options.kind = kind
	if wall.has_node("Wall/FacadeWindow") or options.has("asset_outline"): return options
	var left := wall.get_node("Wall/FrameLeft") as MeshInstance3D
	var right := wall.get_node("Wall/FrameRight") as MeshInstance3D
	options.center = (left.position.x + right.position.x) / (2.0 * tile_size)
	return options


static func window_wall_finish(wall: Node3D) -> Dictionary:
	var side := wall.get_node_or_null("Wall/PlasterLeft") as MeshInstance3D
	if side == null: side = wall.get_node("Wall/Plaster") as MeshInstance3D
	var material := side.get_active_material(0) as StandardMaterial3D
	return {"color": material.albedo_color, "finish": wall_finish_id(material)}


static func finish_parts(piece: Node3D, group := FINISH_SURFACE) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	if group == FINISH_PLANTER:
		var planter := piece.get_node_or_null("Wall/WindowFlowerBox")
		if planter != null:
			for child in planter.get_children():
				if child is MeshInstance3D and child.name != "Soil": parts.append(child)
		return parts
	var wall := piece.get_node_or_null("Wall")
	var roof := piece.get_node_or_null("Roof")
	if roof != null and group == FINISH_FRAME:
		for part: MeshInstance3D in roof.find_children("*", "MeshInstance3D", true, false):
			var title := str(part.name)
			if title in ["Eaves", "EaveProfile"] or title.ends_with("Timber") or title.ends_with("Tie") or title.begins_with("GableBrace"):
				parts.append(part)
			elif part.get_parent().name == "Dormer" and (title.begins_with("Frame") or title.begins_with("Grid")):
				parts.append(part)
			elif title.begins_with("Bay"):
				var opening := title.trim_prefix("Bay")
				if opening.begins_with("Frame") or opening.begins_with("Casing") or opening.begins_with("Grid") or opening in ["CrownFrame", "OuterSill"]:
					parts.append(part)
	if group != FINISH_SURFACE:
		if roof != null and group == FINISH_FRAME: return parts
		var body := wall if wall != null else roof
		if body == null:
			return parts
		var prefix := "Bay" if body == roof else ""
		if group == FINISH_DOOR and placed_opening_kind(piece) != WALL_DOOR:
			return parts
		for part in body.get_children():
			if part is not MeshInstance3D:
				continue
			var title := str(part.name)
			if not title.begins_with(prefix):
				continue
			title = title.trim_prefix(prefix)
			if group == FINISH_FRAME and (title.begins_with("Frame") or title.begins_with("Casing")
					or title.begins_with("Grid") or title == "CrownFrame" or title == "OuterSill"):
				parts.append(part)
			elif group == FINISH_DOOR and title in ["DoorPanel", "CrownPane", "DoorLeafLeft", "DoorLeafRight"]:
				parts.append(part)
			elif group == FINISH_SHUTTERS and title.begins_with("Shutter"):
				parts.append(part)
		return parts
	if wall != null:
		var face := wall.get_node_or_null("Plaster") as MeshInstance3D
		if face == null:
			face = wall.get_node_or_null("PlasterLeft") as MeshInstance3D
		if face == null:
			face = wall.get_node_or_null("ArcSurface") as MeshInstance3D
		if face == null:
			return parts
		var base := face.mesh.surface_get_material(0)
		for part in wall.get_children():
			if part is MeshInstance3D and part.mesh.surface_get_material(0) == base:
				parts.append(part)
		return parts
	if roof != null:
		for part in roof.get_children():
			if part is MeshInstance3D and str(part.name).ends_with("Slopes"):
				parts.append(part)
		var dormer_tiles := roof.get_node_or_null("Dormer/DormerRoof/Slopes") as MeshInstance3D
		if dormer_tiles != null:
			parts.append(dormer_tiles)
		if not parts.is_empty():
			return parts
	for path in ["Railing/StoneBorder", "Railing/Crenellations", "Railing/Railings", "Roof/Deck",
			"Entry/Landing", "Entry/Step1", "Entry/Step2", "Slab/Floor", "Column/Shaft",
			"Column/ShaftBase", "Column/ShaftCapital", "Column/CornerReturn", "Cornice/Band", "Basin/Bowl", "Basin/Spout"]:
		var part := piece.get_node_or_null(path) as MeshInstance3D
		if part != null:
			parts.append(part)
	return parts


static func finish_pick_parts(piece: Node3D, group := FINISH_SURFACE) -> Array[MeshInstance3D]:
	var parts := finish_parts(piece, group)
	if group == FINISH_SURFACE and piece.has_node("Roof"):
		for part in parts.duplicate():
			for suffix in ["Covering","Tiles"]:
				var covering := part.get_parent().get_node_or_null(str(part.name)+suffix) as MeshInstance3D
				if covering != null: parts.append(covering)
	return parts


static func finish_title(piece: Node3D, group := FINISH_SURFACE) -> String:
	if group == FINISH_PLANTER: return "Цветочный ящик"
	if group == FINISH_SHUTTERS:
		return "Ставни"
	if group == FINISH_DOOR:
		return "Дверное полотно"
	if group == FINISH_FRAME:
		if piece.has_node("Roof"): return "Каркас и свесы крыши"
		return "Дверная рама" if placed_opening_kind(piece) == WALL_DOOR else "Рама проёма"
	if piece.has_node("Wall"):
		return "Стена"
	if piece.has_node("Roof"):
		return "Кровля"
	if piece.has_node("Entry"):
		return "Основание крыльца и ступени"
	if piece.has_node("Slab"):
		return "Цоколь" if piece.has_meta(HOUSE_PLINTH_META) else "Перекрытие"
	if piece.has_node("Column"):
		return "Угловая стойка" if piece.has_meta(TRIM_WIDTH_META) else "Колонна"
	if piece.has_node("Cornice/Band"):
		return "Межэтажный пояс"
	if piece.has_node("Basin"):
		return "Камень фонтана"
	return "Каменный парапет"


static func piece_finish(piece: Node3D, tile_size: float, group := FINISH_SURFACE) -> Dictionary:
	var parts := finish_parts(piece, group)
	if parts.is_empty():
		return {}
	var material := parts[0].get_active_material(0) as StandardMaterial3D
	var finish := wall_finish_id(material)
	var scale_factor := material.uv1_scale.x * tile_size * float(WALL_FINISHES[finish].repeat_m) if finish != 0 else 1.0
	var settings := {"finish": finish, "color": material.albedo_color, "scale": scale_factor}
	if group == FINISH_SURFACE and piece.has_meta(TRIM_WIDTH_META):
		settings.trim_width = piece.get_meta(TRIM_WIDTH_META)
	return settings


static func resize_trim(piece: Node3D, width: float, tile: float) -> Node3D:
	var source := finish_parts(piece)[0]
	var color: Color = source.mesh.surface_get_material(0).albedo_color
	var resized: Node3D
	if piece.has_node("Column/CornerReturn"):
		resized = make_column(piece.position, piece.position.y, tile, color, width, wall_height(piece))
	else:
		var end := piece.transform * Vector3(source.mesh.get_aabb().size.x, 0.0, 0.0)
		resized = make_cornice(piece.position, end, piece.position.y, tile, width, color)
	resized.name = piece.name
	resized.transform = piece.transform
	resized.set_meta(META, piece.get_meta(META))
	resized.set_meta(LEVEL_META, piece.get_meta(LEVEL_META, 0))
	return resized


static func set_piece_finish(piece: Node3D, material: StandardMaterial3D, group := FINISH_SURFACE) -> void:
	if material == null:
		material = piece.get_meta(INITIAL_FINISH_META, {}).get(group)
	var grain_material: StandardMaterial3D
	if material != null and WALL_FINISHES[wall_finish_id(material)].get("grain", false):
		grain_material = material.duplicate() as StandardMaterial3D
		grain_material.uv1_triplanar = false
		grain_material.uv1_world_triplanar = false
	for part in finish_parts(piece, group):
		# Older parapets have the default teeth material on the instance.
		# Keep that default on the copied mesh so clearing the override restores it.
		if part.name == "Crenellations" and part.mesh.surface_get_material(0) == null:
			var mesh := part.mesh.duplicate() as ArrayMesh
			mesh.surface_set_material(0, part.material_override)
			part.mesh = mesh
		var applied := material
		if grain_material != null:
			var boards: int = WALL_FINISHES[wall_finish_id(material)].get("boards", 0)
			apply_grain_uv(part, 1.0 / (grain_material.uv1_scale.x * boards) if boards > 0 else 0.0)
			applied = grain_material
		if material != null and WALL_FINISHES[wall_finish_id(material)].get("roof_only", false):
			var has_uv := part.mesh is ArrayMesh and bool(part.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV)
			if material.uv1_triplanar == has_uv:
				applied = material.duplicate() as StandardMaterial3D
				applied.uv1_triplanar = not has_uv
				applied.uv1_world_triplanar = not has_uv
		part.material_override = applied
		if piece.has_node("Roof") and str(part.name).ends_with("Slopes"):
			var profile: String = WALL_FINISHES[wall_finish_id(material)].get("roof_edge", "") if material != null else ""
			var roof: Dictionary = piece.get_meta(ROOF_META, {})
			if float(roof.get("height", 0)) > 0:
				var unit := 0.0
				for slope in piece.get_node("Roof").get_children():
					if slope is MeshInstance3D and str(slope.name).ends_with("Slopes"):
						unit = maxf(unit,slope.get_aabb().end.y / float(roof.height))
				if applied != null: applied = applied.duplicate() as StandardMaterial3D
				RoofCovering.apply(part, applied, profile, unit, bool(roof.get("solid_tiles", false)),
					not (part.name == "Slopes" and piece.has_node("Roof/RidgeCap")))
				part.material_override = applied


## Metric UVs follow each piece's grain. Compound gable pieces supply their two
## slopes; ordinary beams/posts use their longest local axis, including rotated beams.
static func apply_grain_uv(part: MeshInstance3D, board_pitch := 0.0) -> void:
	var bounds := part.mesh.get_aabb()
	var extent := bounds.size
	var axis := Vector3.RIGHT if extent.x >= maxf(extent.y, extent.z) else (Vector3.UP if extent.y >= extent.z else Vector3.BACK)
	var layout: Dictionary = part.get_meta(GRAIN_META, {})
	var data := part.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(part.mesh.surface_get_material(0))
	var count := indices.size() if not indices.is_empty() else vertices.size()
	for offset in range(0, count, 3):
		var ids := [offset, offset + 1, offset + 2]
		if not indices.is_empty(): ids = [indices[offset], indices[offset + 1], indices[offset + 2]]
		var normal: Vector3 = (vertices[ids[2]] - vertices[ids[0]]).cross(vertices[ids[1]] - vertices[ids[0]]).normalized()
		var direction: Vector3 = layout.get("axis", axis)
		if layout.has("mirror_x"):
			var center: Vector3 = (vertices[ids[0]] + vertices[ids[1]] + vertices[ids[2]]) / 3.0
			if center.x > float(layout.mirror_x): direction.x = -direction.x
			if layout.get("eaves", false) and absf(normal.z) < 0.7: direction = Vector3.BACK
		var along := direction.slide(normal).normalized()
		if along.length_squared() < 0.01:
			along = (Vector3.UP if absf(normal.y) < 0.9 else Vector3.BACK).slide(normal).normalized()
		var across := along.cross(normal).normalized()
		var board_min := INF
		var board_span := 0.0
		if board_pitch > 0 and not layout.has("path"):
			var upper := -INF
			for corner in 8:
				var value := bounds.get_endpoint(corner).dot(across)
				board_min = minf(board_min, value); upper = maxf(upper, value)
			board_span = upper - board_min
		for index: int in ids:
			surface.set_normal(normals[index])
			var tex := grain_path_uv(vertices[index], layout.path, absf(normal.z) < 0.5) if layout.has("path") else Vector2(vertices[index].dot(across), vertices[index].dot(along))
			if board_span > 0.0001:
				tex.x = (tex.x - board_min) * maxf(1, roundf(board_span / board_pitch)) * board_pitch / board_span
			surface.set_uv(tex)
			surface.add_vertex(vertices[index])
	part.mesh = surface.commit()


static func grain_path_uv(point: Vector3, path: PackedVector2Array, side: bool) -> Vector2:
	var vertex := Vector2(point.x, point.y)
	var distance := INF
	var length := 0.0
	var result := Vector2.ZERO
	for i in path.size() - 1:
		var delta := path[i + 1] - path[i]
		var span := delta.length()
		if span < 0.0001: continue
		var t := clampf((vertex - path[i]).dot(delta) / delta.length_squared(), 0, 1)
		var offset := vertex - (path[i] + delta * t)
		if offset.length_squared() < distance:
			distance = offset.length_squared()
			result = Vector2(point.z if side else offset.dot(delta.orthogonal()) / span, length + t * span)
		length += span
	return result


static func set_initial_finish(piece: Node3D, material: StandardMaterial3D, group := FINISH_SURFACE) -> void:
	var initial: Dictionary = piece.get_meta(INITIAL_FINISH_META, {}).duplicate()
	initial[group] = material
	piece.set_meta(INITIAL_FINISH_META, initial)
	set_piece_finish(piece, material, group)


static func copy_piece_finish(from: Node3D, to: Node3D, group: int) -> void:
	var initial: StandardMaterial3D = from.get_meta(INITIAL_FINISH_META, {}).get(group)
	if initial != null:
		set_initial_finish(to, initial, group)
	var parts := finish_parts(from, group)
	if not parts.is_empty() and parts[0].material_override is StandardMaterial3D:
		set_piece_finish(to, parts[0].material_override, group)


static func remake_opening_wall(wall: Node3D, options: Dictionary, color: Color, finish: int, tile_size: float,
		window_insert: Node3D = null, new_kind := -1) -> Node3D:
	var kind := placed_opening_kind(wall) if new_kind < 0 else new_kind
	var span := wall_end(wall) / tile_size
	if span <= 0.0 or (kind != WALL_SOLID and (not opening_fits(options, wall_height(wall)) or not opening_position_fits(options, span))):
		return null
	# Use the saved wall frame. Later edits to the terrain do not move this wall.
	var surface := func(point: Vector2) -> Vector3:
		return wall.transform * Vector3(point.x * tile_size, 0, point.y * tile_size)
	var side := wall.get_node_or_null("Wall/PlasterLeft") as MeshInstance3D
	if side == null: side = wall.get_node("Wall/Plaster") as MeshInstance3D
	var current := side.get_active_material(0) as StandardMaterial3D
	var preserve_finish: bool = side.material_override != null and current.albedo_color == color and wall_finish_id(current) == finish
	var base := side.mesh.surface_get_material(0) as StandardMaterial3D
	var base_finish := wall_finish_id(base)
	var next := make_wall(Vector2.ZERO, Vector2(span, 0), kind, surface, tile_size,
		wall.position.y, false, [], options, base.albedo_color if preserve_finish else color,
		base_finish if preserve_finish else finish, wall_depth(wall), window_insert, minf(1.0, span), wall_height(wall))
	if next == null:
		return null
	next.name = wall.name
	next.transform = wall.transform
	next.set_meta(META, wall.get_meta(META))
	next.set_meta(LEVEL_META, wall.get_meta(LEVEL_META, 0))
	for child in wall.get_node("Wall").get_children():
		if str(child.name).begins_with("Corner"):
			var piece := child.duplicate()
			if piece is MeshInstance3D and piece.mesh is ArrayMesh:
				piece.mesh = piece.mesh.duplicate()
				var plaster: MeshInstance3D = next.get_node("Wall/Plaster" if kind == WALL_SOLID else "Wall/PlasterLeft")
				piece.mesh.surface_set_material(0, plaster.mesh.surface_get_material(0))
				piece.material_override = null
			next.get_node("Wall").add_child(piece, true)
	if preserve_finish:
		set_piece_finish(next, side.material_override as StandardMaterial3D)
	copy_piece_finish(wall, next, FINISH_FRAME)
	copy_piece_finish(wall, next, FINISH_DOOR)
	if int(options.get("shutter_style", 0)) == int(wall.get_meta(OPENING_META, {}).get("shutter_style", 0)):
		copy_piece_finish(wall, next, FINISH_SHUTTERS)
	copy_piece_finish(wall, next, FINISH_PLANTER)
	return next


static func opening_cap(center: float, base: float, half_width: float, rise: float, kind: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 12 if kind == TOP_ARCH else 2
	for index in steps + 1:
		var x := 2.0 * float(index) / steps - 1.0
		var height := sqrt(maxf(0.0, 1.0 - x * x)) if kind == TOP_ARCH else 1.0 - absf(x)
		points.append(Vector2(center + x * half_width, base + height * rise))
	return points


static func add_opening_crown(body: StaticBody3D, outer: PackedVector2Array, inner: PackedVector2Array, top: float,
		plaster: Material, trim: Material, wall_depth: float, frame_depth: float, tile_size: float) -> void:
	var left := outer[0]
	var right := outer[-1]
	# The outline touches the top at its peak. Split there to keep both polygons simple.
	var middle := floori(outer.size() * 0.5)
	add_opening_prism(body, "CrownPlasterLeft", outer.slice(0, middle + 1) + PackedVector2Array([Vector2(left.x, top)]), wall_depth, plaster, tile_size)
	add_opening_prism(body, "CrownPlasterRight", outer.slice(middle) + PackedVector2Array([Vector2(right.x, top)]), wall_depth, plaster, tile_size)
	var reversed_inner := inner.duplicate()
	reversed_inner.reverse()
	var crown := add_opening_prism(body, "CrownFrame", outer + reversed_inner, frame_depth, trim, tile_size)
	if crown != null: crown.set_meta(GRAIN_META, {"path": scaled_grain_path(outer, tile_size)})


static func scaled_grain_path(path: PackedVector2Array, tile: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in path: result.append(point * tile)
	return result


static func add_double_door(body: StaticBody3D, opening: Rect2, cap: PackedVector2Array,
		material: Material, tile_size: float, handle := 0) -> void:
	var center := opening.get_center().x
	var gap := DOUBLE_DOOR_GAP * 0.5
	var bottom := opening.position.y
	for left_leaf in [true, false]:
		var side := "Left" if left_leaf else "Right"
		var seam := center - gap if left_leaf else center + gap
		var a := opening.position.x if left_leaf else seam
		var b := seam if left_leaf else opening.end.x
		if cap.is_empty():
			add_wall_box(body, "DoorLeaf" + side, Vector3(a, bottom, -0.025),
				Vector3(b, opening.end.y, 0.025), material, tile_size)
		else:
			add_opening_prism(body, "DoorLeaf" + side, _half_door_outline(opening, cap, left_leaf), 0.025, material, tile_size)
		var handle_x := center - 0.11 if left_leaf else center + 0.11
		add_door_handle(body, handle_x, bottom + opening.size.y * 0.54, tile_size, left_leaf, side, handle)


static func _half_door_outline(opening: Rect2, cap: PackedVector2Array, left: bool) -> PackedVector2Array:
	var gap := DOUBLE_DOOR_GAP * 0.5
	var middle := floori(cap.size() * 0.5)
	var peak := cap[middle]
	var neighbor := cap[middle - 1] if left else cap[middle + 1]
	var inner_tip := peak.lerp(neighbor, gap / absf(neighbor.x - peak.x))
	var top := cap.slice(0, middle) if left else cap.slice(middle + 1)
	if left: top.append(inner_tip)
	else: top.insert(0, inner_tip)
	top.reverse()
	var a := opening.position.x if left else opening.get_center().x + gap
	var b := opening.get_center().x - gap if left else opening.end.x
	return PackedVector2Array([Vector2(a, opening.position.y), Vector2(b, opening.position.y)]) + top


static func add_opening_prism(body: StaticBody3D, title: String, outline: PackedVector2Array, half_depth: float, material: Material, tile_size: float, collidable := true) -> MeshInstance3D:
	var polygon := PackedVector2Array()
	for point in outline:
		polygon.append(point * tile_size)
	if Geometry2D.is_polygon_clockwise(polygon):
		polygon.reverse()
	var triangles := Geometry2D.triangulate_polygon(polygon)
	if triangles.is_empty():
		return null
	var depth := half_depth * tile_size
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	surface.set_material(material)
	for index in range(0, triangles.size(), 3):
		for corner in [2, 1, 0]:
			var point := polygon[triangles[index + corner]]
			surface.add_vertex(Vector3(point.x, point.y, depth))
		for corner in [0, 1, 2]:
			var point := polygon[triangles[index + corner]]
			surface.add_vertex(Vector3(point.x, point.y, -depth))
	for index in polygon.size():
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		var a_front := Vector3(a.x, a.y, depth)
		var b_front := Vector3(b.x, b.y, depth)
		var a_back := Vector3(a.x, a.y, -depth)
		var b_back := Vector3(b.x, b.y, -depth)
		for vertex in [a_front, b_front, b_back, a_front, b_back, a_back]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = surface.commit()
	body.add_child(visual)
	if not collidable:
		return visual
	var collision := CollisionPolygon3D.new()
	collision.name = title + "Shape"
	collision.polygon = polygon
	collision.depth = depth * 2.0
	body.add_child(collision)
	return visual


static func add_opening_grid(body: StaticBody3D, glass: Rect2, cap: PackedVector2Array, columns: int, material: Material, tile_size: float, rows := 2) -> void:
	var half_bar := minf(0.0225, glass.size.x / (columns * 6.0))
	for row in range(1, rows):
		var y := lerpf(glass.position.y, glass.end.y, float(row) / rows)
		var name := "GridCrossbar" if row == 1 else "GridCrossbar%d" % row
		add_wall_box(body, name, Vector3(glass.position.x, y - half_bar, -0.05),
			Vector3(glass.end.x, y + half_bar, 0.05), material, tile_size, false)
	for index in range(1, columns):
		var x := lerpf(glass.position.x, glass.end.x, float(index) / columns)
		var end_y := glass.end.y
		if not cap.is_empty():
			var sample := float(index) * (cap.size() - 1) / columns
			end_y = lerpf(cap[floori(sample)].y, cap[ceili(sample)].y, fposmod(sample, 1.0))
		add_wall_box(body, "GridUpright%d" % index, Vector3(x - half_bar, glass.position.y, -0.05),
			Vector3(x + half_bar, end_y, 0.05), material, tile_size, false)


static func add_door_handle(body: StaticBody3D, x: float, y: float, tile_size: float,
		mirrored := false, suffix := "", variant := 0) -> void:
	if variant == 2: return
	var metal := wall_material(Color("424347") if variant == 1 else Color("b58b49"))
	metal.metallic = 0.55
	for side: float in [-1.0, 1.0]:
		var face := "Outer" if side > 0.0 else "Inner"
		var z := minf(side * 0.024, side * 0.071)
		add_wall_box(body, face + "HandlePlate" + suffix, Vector3(x - 0.04, y - 0.095, z),
			Vector3(x + 0.04, y + 0.095, z + 0.047), metal, tile_size, false)
		z = minf(side * 0.065, side * 0.115)
		add_wall_box(body, face + "HandleLever" + suffix, Vector3(x - (0.14 if mirrored else 0.021), y - 0.025, z),
			Vector3(x + (0.021 if mirrored else 0.14), y + 0.025, z + 0.05), metal, tile_size, false)


static func add_opening_casing(body: StaticBody3D, opening: Rect2, cap: PackedVector2Array,
		top_shape: int, wall_face: float, lower_trim: bool, tile_size: float) -> void:
	var stone := wall_material(Color("e7d5b5"))
	var edge := OPENING_BORDER
	# Lap over the lining and shutter hinge edge instead of meeting on a bare seam.
	var overlap := 0.03125
	var depth := CASING_HALF_DEPTH
	var z := wall_face - CASING_INSET
	var left := opening.position.x
	var right := opening.end.x
	var bottom := opening.position.y
	var top := opening.end.y
	var shoulder := top if cap.is_empty() else cap[0].y
	add_wall_box(body, "CasingLeft", Vector3(left - edge, bottom, z), Vector3(left + overlap, shoulder, z + depth * 2.0), stone, tile_size, false)
	add_wall_box(body, "CasingRight", Vector3(right - overlap, bottom, z), Vector3(right + edge, shoulder, z + depth * 2.0), stone, tile_size, false)
	if lower_trim:
		add_wall_box(body, "CasingSill", Vector3(left - edge, bottom - edge, z),
			Vector3(right + edge, bottom + overlap, z + depth * 2.0), stone, tile_size, false)
	if cap.is_empty():
		add_wall_box(body, "CasingHead", Vector3(left - edge, top - overlap, z), Vector3(right + edge, top + edge, z + depth * 2.0),
			stone, tile_size, false)
		return
	var wider := opening_cap((left + right) * 0.5, shoulder, (right - left) * 0.5 + edge, top - shoulder + edge, top_shape)
	var inner := opening_cap((left + right) * 0.5, shoulder,
		(right - left) * 0.5 - overlap, top - shoulder - overlap, top_shape)
	inner.reverse()
	var crown := add_opening_prism(body, "CasingHead", wider + inner, depth, stone, tile_size, false)
	if crown != null:
		crown.position.z = (z + depth) * tile_size
		crown.set_meta(GRAIN_META, {"path": scaled_grain_path(wider, tile_size)})


static func shutter_pivot(opening: Rect2, wall_face: float, casing: bool, clearance: float, side: int) -> Vector3:
	var edge := OPENING_BORDER * 0.5 if casing else 0.0
	var x := opening.position.x - edge if side == 0 else opening.end.x + edge
	var face := wall_face + (CASING_HALF_DEPTH * 2.0 - CASING_INSET if casing else 0.0)
	return Vector3(x, 0, face + clearance + 0.035 + 0.025)


static func hinge_box(surface: SurfaceTool, lo: Vector3, hi: Vector3, tile: float, pose := Transform3D.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = (hi - lo) * tile
	surface.append_from(box, 0, pose * Transform3D(Basis.IDENTITY, (lo + hi) * 0.5 * tile))


static func _add_window_shutters(wall: Node3D, body: StaticBody3D, opening: Rect2, cap: PackedVector2Array,
		wall_face: float, tile: float, options: Dictionary, casing: bool) -> void:
	var mode := int(options.get("shutters", 0))
	if mode <= 0: return
	var style: Array = SHUTTER_STYLES[clampi(int(options.get("shutter_style", 0)), 0, SHUTTER_STYLES.size() - 1)]
	add_shutters(body, opening, cap, wall_face, mode == 1, tile, casing, options.get("shutter_gap", SHUTTER_CLEARANCE))
	set_initial_finish(wall, wall_finish(style[1], style[2], tile), FINISH_SHUTTERS)


static func add_shutters(body: StaticBody3D, opening: Rect2, cap: PackedVector2Array, wall_face: float,
		opened: bool, tile_size: float, casing := false, clearance := SHUTTER_CLEARANCE) -> void:
	var paint := wall_material(Color("456458"))
	var brace_paint := wall_material(Color("567367"))
	var center := opening.get_center().x
	var bottom := opening.position.y + 0.025
	var gap := SHUTTER_CENTER_GAP
	var edge := OPENING_BORDER * 0.5 if casing else 0.0
	var left := opening.position.x - edge; var right := opening.end.x + edge
	var shaped := cap
	if not cap.is_empty():
		var shoulder := cap[0].y
		shaped = opening_cap(center, shoulder, opening.size.x * 0.5 + edge, opening.end.y - shoulder,
			TOP_TRIANGLE if cap.size() == 3 else TOP_ARCH)
	var left_cap := PackedVector2Array([Vector2(left, opening.end.y), Vector2(center - gap, opening.end.y)])
	var right_cap := PackedVector2Array([Vector2(center + gap, opening.end.y), Vector2(right, opening.end.y)])
	if not shaped.is_empty():
		var middle := floori(shaped.size() * 0.5)
		left_cap = shaped.slice(0, middle + 1); right_cap = shaped.slice(middle)
		left_cap[-1] = left_cap[-1].lerp(left_cap[-2], gap / (center - left_cap[-2].x))
		right_cap[0] = right_cap[0].lerp(right_cap[1], gap / (right_cap[1].x - center))
	var hardware := SurfaceTool.new(); hardware.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := wall_material(Color("4a4843")); iron.metallic = 0.7; iron.roughness = 0.64
	hardware.set_material(iron)
	for side in 2:
		var crown := left_cap if side == 0 else right_cap
		var polygon := PackedVector2Array([Vector2(crown[-1].x, bottom), Vector2(crown[0].x, bottom)]) + crown
		var title := "ShutterLeft" if side == 0 else "ShutterRight"
		var leaf := add_opening_prism(body, title, polygon, 0.015, paint, tile_size, false)
		if leaf == null: continue
		leaf.set_meta(GRAIN_META, {"axis": Vector3.UP})
		var pivot := shutter_pivot(opening, wall_face, casing, clearance, side)
		var anchor := Vector3(pivot.x, 0, 0.025) * tile_size
		var rotation := Basis(Vector3.UP, (PI - 0.04) * (-1.0 if side == 0 else 1.0)) if opened else Basis.IDENTITY
		leaf.transform = Transform3D(rotation, pivot * tile_size - rotation * anchor)
		var shoulder := minf(crown[0].y, crown[-1].y)
		var sign_x := 1.0 if side == 0 else -1.0
		var face := wall_face + (CASING_HALF_DEPTH * 2.0 - CASING_INSET if casing else 0.0)
		for index in 2:
			var y := lerpf(bottom, shoulder, [0.24, 0.76][index])
			var brace := add_wall_box(body, "%sBrace%d" % [title, index],
				Vector3(crown[0].x + 0.03, y - 0.033, -0.035),
				Vector3(crown[-1].x - 0.03, y + 0.033, -0.015), brace_paint, tile_size, false)
			brace.transform = leaf.transform * brace.transform
			brace.set_meta(GRAIN_META, {"axis": Vector3.RIGHT})
			# Foot embedded in the casing/jamb, arm to the knuckle, and leaf straps.
			hinge_box(hardware, Vector3(pivot.x - 0.035, y - 0.055, face - 0.006),
				Vector3(pivot.x + 0.035, y + 0.055, face + 0.012), tile_size)
			hinge_box(hardware, Vector3(pivot.x - 0.012, y - 0.025, face + 0.008),
				Vector3(pivot.x + 0.012, y + 0.025, pivot.z), tile_size)
			var barrel := CylinderMesh.new()
			barrel.top_radius = 0.018 * tile_size; barrel.bottom_radius = barrel.top_radius
			barrel.height = 0.10 * tile_size; barrel.radial_segments = 8; barrel.rings = 1
			hardware.append_from(barrel, 0, Transform3D(Basis.IDENTITY, Vector3(pivot.x, y, pivot.z) * tile_size))
			var reach := minf(0.20, (center - left) * 0.42)
			var a := minf(pivot.x, pivot.x + sign_x * reach); var b := maxf(pivot.x, pivot.x + sign_x * reach)
			for z in [0.016, -0.041]:
				hinge_box(hardware, Vector3(a, y - 0.022, z), Vector3(b, y + 0.022, z + 0.005), tile_size, leaf.transform)
	hardware.index()
	var visual := MeshInstance3D.new(); visual.name = "WindowHinges"; visual.mesh = hardware.commit()
	body.add_child(visual)


static func strip_outline(a: Vector2, b: Vector2, depth: float) -> PackedVector2Array:
	var forward := Vector2(a.y - b.y, b.x - a.x).normalized() * depth
	return PackedVector2Array([a, b, b + forward, a + forward])


static func entry_outline(a: Vector2, b: Vector2) -> PackedVector2Array:
	return strip_outline(a, b, ENTRY_DEPTH + ENTRY_TREAD * 2.0)


static func strip_datum(outline: PackedVector2Array, surface: Callable, tile_size: float) -> float:
	var minimum := INF
	var maximum := -INF
	var samples := ceili(outline[0].distance_to(outline[1]))
	var rows := ceili(outline[0].distance_to(outline[3]))
	for index in samples + 1:
		var fraction := float(index) / samples
		var rear := outline[0].lerp(outline[1], fraction)
		var front := outline[3].lerp(outline[2], fraction)
		for row in rows + 1:
			var ground: Vector3 = surface.call(rear.lerp(front, float(row) / rows))
			if not ground.is_finite():
				return INF
			minimum = minf(minimum, ground.y)
			maximum = maxf(maximum, ground.y)
	return minimum if maximum - minimum <= ENTRY_RISE * tile_size else INF


static func make_entry(a: Vector2, b: Vector2, surface: Callable, tile_size: float, portico := false, canopy_height := 3.0) -> Node3D:
	var width := a.distance_to(b)
	if width < ENTRY_MIN_WIDTH or width > ENTRY_MAX_WIDTH:
		return null
	var datum := strip_datum(entry_outline(a, b), surface, tile_size)
	if not is_finite(datum):
		return null
	var start: Vector3 = surface.call(a)
	var finish: Vector3 = surface.call(b)
	var entry := Node3D.new()
	entry.name = "PlotEntry"
	entry.position = Vector3(start.x, datum, start.z)
	entry.rotation.y = atan2(start.z - finish.z, finish.x - start.x)
	var body := StaticBody3D.new()
	body.name = "Entry"
	entry.add_child(body)
	var stone := wall_material(Color("c9ad89"))
	add_wall_box(body, "Landing", Vector3(0, -ENTRY_RISE, 0), Vector3(width, ENTRY_RISE * 3.0, ENTRY_DEPTH), stone, tile_size)
	for index in 2:
		var tread := ENTRY_DEPTH + index * ENTRY_TREAD
		add_wall_box(body, "Step%d" % (index + 1), Vector3(0, -ENTRY_RISE, tread),
			Vector3(width, ENTRY_RISE * (2 - index), tread + ENTRY_TREAD), stone, tile_size)
	if portico:
		add_portico(body, width, tile_size, canopy_height)
	return entry


static func make_column(point: Vector3, level_y: float, tile_size: float, color: Color, trim_width := 0.0, height := WALL_HEIGHT_M) -> Node3D:
	var root := Node3D.new()
	root.name = "PlotColumn"
	if not is_equal_approx(height, WALL_HEIGHT_M): root.set_meta(WALL_HEIGHT_META, height)
	root.position = Vector3(point.x, level_y, point.z)
	var body := StaticBody3D.new()
	body.name = "Column"
	root.add_child(body)
	var material := wall_material(color)
	if trim_width > 0.0:
		root.set_meta(TRIM_WIDTH_META, trim_width)
		var outside := -FACADE_TRIM_OUTSET
		var inside := outside + trim_width
		var backing := -WALL_DEPTH_M * 0.5 + 0.01
		add_wall_box(body, "Shaft", Vector3(outside, 0.0, outside), Vector3(inside, height, backing), material, tile_size, false)
		add_wall_box(body, "CornerReturn", Vector3(outside, 0.0, backing), Vector3(backing, height, inside), material, tile_size, false)
	else:
		add_column(body, "Shaft", Vector2.ZERO, BALCONY_TOP, height, material, tile_size)
	return root


static func make_apple_tree(point: Vector3) -> Node3D:
	var tree := preload("res://prefabs/items/fruit_tree.scn").instantiate() as Node3D
	tree.name = "PlotAppleTree"
	tree.position = point
	tree.set("orchard_pickup_id", "orchard_apple_" + Crypto.new().generate_random_bytes(12).hex_encode())
	return tree


static func make_fountain(point: Vector2, style: int, surface: Callable, tile_size: float) -> Node3D:
	if style < 0 or style >= FOUNTAIN_RADII.size():
		return null
	var court := style == FOUNTAIN_COURT
	var radius: float = FOUNTAIN_RADII[style]
	var lo := point - Vector2.ONE * radius
	var hi := point + Vector2.ONE * radius
	var outline := PackedVector2Array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
	var datum := strip_datum(outline, surface, tile_size)
	if not is_finite(datum):
		return null
	var ground: Vector3 = surface.call(point)
	var fountain := Node3D.new()
	fountain.name = "PlotFountain"
	fountain.position = Vector3(ground.x, datum, ground.z)
	var body := StaticBody3D.new()
	body.name = "Basin"
	fountain.add_child(body)

	var water_y := 0.52 if court else 0.40
	var bottom_y := 0.18 if court else 0.13
	var rim_y := water_y + 0.13
	var stone := wall_finish(Color("e1c9a7"), 1, tile_size)
	var profile := PackedVector2Array([
		Vector2(0, bottom_y), Vector2(radius - 0.26, bottom_y),
		Vector2(radius - 0.17, water_y), Vector2(radius - 0.15, rim_y - 0.05),
		Vector2(radius - 0.12, rim_y), Vector2(radius - 0.04, rim_y),
		Vector2(radius, rim_y - 0.05), Vector2(radius, water_y - 0.04),
		Vector2(radius - 0.05, water_y - 0.08), Vector2(radius - 0.08, 0.08),
		Vector2(radius - 0.035, 0.065), Vector2(radius - 0.035, -0.15)])
	var bowl := add_fountain_profile(body, "Bowl", profile, tile_size, stone)
	var shape := CollisionShape3D.new()
	shape.name = "BowlShape"
	shape.shape = bowl.mesh.create_trimesh_shape()
	body.add_child(shape)

	var water := FOUNTAIN_WATER.duplicate() as ShaderMaterial
	water.set_shader_parameter("wave_height_voxels", 0.42 * tile_size / 16.0)
	water.set_shader_parameter("world_units_per_metre", tile_size)
	water.set_shader_parameter("local_bob_strength", 0.0)
	water.set_shader_parameter("planar_reflection_mix", 0.0)
	var surface_depth := (water_y - bottom_y) * tile_size / 64.0
	var water_radius := radius - 0.185
	var water_profile := PackedVector2Array()
	for band in 5:
		water_profile.append(Vector2((water_radius - 0.14) * float(band) / 4.0, water_y))
	water_profile.append(Vector2(water_radius, water_y))
	var pool := add_fountain_profile(body, "Water", water_profile, tile_size, water, surface_depth, true)
	pool.set_script(preload("res://scripts/ember_local_water_surface.gd"))
	pool.set("water_depth", (water_y - bottom_y) * tile_size)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var lip := water_y + (0.40 if court else 0.13)
	var cap := 0.34 if court else 0.17
	add_fountain_profile(body, "Spout", PackedVector2Array([
		Vector2(0, lip), Vector2(cap * 0.8, lip), Vector2(cap, lip - 0.045),
		Vector2(cap, lip - 0.105), Vector2(cap * 0.48, lip - 0.15),
		Vector2(cap * 0.44, bottom_y + 0.12), Vector2(cap * 0.8, bottom_y + 0.08),
		Vector2(cap * 0.8, bottom_y)]), tile_size, stone)
	add_fountain_jet(body, lip, radius, tile_size, court)
	return fountain


static func add_fountain_profile(parent: Node3D, title: String, profile: PackedVector2Array,
		tile_size: float, material: Material, depth_alpha := 1.0, shallow_rim := false) -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(material)
	var sides := 48
	for band in profile.size() - 1:
		mesh.set_smooth_group(band)
		var inner := profile[band] * tile_size
		var outer := profile[band + 1] * tile_size
		var outer_alpha := 0.0 if shallow_rim and band == profile.size() - 2 else depth_alpha
		for side in sides:
			var first := TAU * float(side) / sides
			var last := TAU * float((side + 1) % sides) / sides
			var a := Vector3(cos(first) * inner.x, inner.y, sin(first) * inner.x)
			var b := Vector3(cos(last) * inner.x, inner.y, sin(last) * inner.x)
			var c := Vector3(cos(last) * outer.x, outer.y, sin(last) * outer.x)
			var d := Vector3(cos(first) * outer.x, outer.y, sin(first) * outer.x)
			mesh.set_color(Color(1.0, 1.0, 1.0, depth_alpha))
			mesh.add_vertex(a)
			mesh.set_color(Color(1.0, 1.0, 1.0, outer_alpha))
			mesh.add_vertex(d)
			mesh.add_vertex(c)
			if not is_zero_approx(inner.x):
				mesh.set_color(Color(1.0, 1.0, 1.0, depth_alpha))
				mesh.add_vertex(a)
				mesh.set_color(Color(1.0, 1.0, 1.0, outer_alpha))
				mesh.add_vertex(c)
				mesh.set_color(Color(1.0, 1.0, 1.0, depth_alpha))
				mesh.add_vertex(b)
	mesh.generate_normals()
	mesh.index()
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = mesh.commit()
	parent.add_child(visual)
	return visual


static func add_fountain_jet(parent: Node3D, height: float, radius: float, tile_size: float, court: bool) -> void:
	var drops := GPUParticles3D.new()
	drops.name = "Jet"
	drops.amount = 144 if court else 88
	drops.lifetime = 0.95 if court else 0.73
	drops.preprocess = drops.lifetime
	drops.local_coords = true
	drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.position.y = height * tile_size
	drops.visibility_aabb = AABB(Vector3(-radius, -height, -radius) * tile_size,
		Vector3(radius * 2.0, height + 1.25, radius * 2.0) * tile_size)
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 19.0 if court else 15.0
	motion.initial_velocity_min = (4.15 if court else 3.0) * tile_size
	motion.initial_velocity_max = (4.55 if court else 3.45) * tile_size
	motion.gravity = Vector3.DOWN * 10.6 * tile_size
	motion.scale_min = 0.55
	motion.scale_max = 1.15
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.78))
	fade.add_point(Vector2(0.22, 1.0))
	fade.add_point(Vector2(0.72, 0.75))
	fade.add_point(Vector2(1.0, 0.0))
	var scale_curve := CurveTexture.new()
	scale_curve.curve = fade
	motion.scale_curve = scale_curve
	drops.process_material = motion
	var bead := SphereMesh.new()
	bead.radius = (0.026 if court else 0.022) * tile_size
	bead.height = bead.radius * 4.1
	bead.radial_segments = 6
	bead.rings = 3
	var water := wall_material(Color("b8e6eb"))
	water.roughness = 0.2
	water.emission_enabled = true
	water.emission = Color("78b0bf")
	water.emission_energy_multiplier = 0.21
	bead.material = water
	drops.draw_pass_1 = bead
	parent.add_child(drops)


static func make_edge(a: Vector2, b: Vector2, depth: float, style: int, surface: Callable, tile_size: float,
		hedge_height := HEDGE_HEIGHT_M, hedge_leaf_scale := 1.0, hedge_autumn := false) -> Node3D:
	var span := a.distance_to(b)
	if span < 1.0 or span > MAX_FENCE_M or depth < EDGE_MIN_DEPTH or depth > EDGE_MAX_DEPTH or style not in [EDGE_STONE, EDGE_SOIL, EDGE_SHRUBS, EDGE_HEDGE]:
		return null
	if style == EDGE_HEDGE and (not is_finite(hedge_height) or hedge_height < HEDGE_MIN_HEIGHT_M or hedge_height > HEDGE_MAX_HEIGHT_M):
		return null
	if style == EDGE_HEDGE and (not is_finite(hedge_leaf_scale) or hedge_leaf_scale < HEDGE_MIN_LEAF_SCALE or hedge_leaf_scale > HEDGE_MAX_LEAF_SCALE):
		return null
	var datum := strip_datum(strip_outline(a, b, depth), surface, tile_size)
	if not is_finite(datum):
		return null
	var start: Vector3 = surface.call(a)
	var finish: Vector3 = surface.call(b)
	var strip := Node3D.new()
	strip.name = "PlotEdge"
	strip.position = Vector3(start.x, datum, start.z)
	strip.rotation.y = atan2(start.z - finish.z, finish.x - start.x)
	strip.set_meta(&"_ember_plot_edge_style", style)
	var body := StaticBody3D.new()
	body.name = "Edge"
	strip.add_child(body)
	if style == EDGE_STONE:
		add_wall_box(body, "PavingBase", Vector3(0, -0.125, 0), Vector3(span, EDGE_TOP - 0.02, depth),
			wall_material(Color("a89c86")), tile_size)
		var collider := body.get_node("PavingBaseShape") as CollisionShape3D
		(collider.shape as BoxShape3D).size.y += 0.02 * tile_size
		collider.position.y += 0.01 * tile_size
		add_edge_paving(body, span, depth, tile_size)
	elif style == EDGE_HEDGE:
		add_hedge(body, span, depth, hedge_height, tile_size, hedge_leaf_scale, hedge_autumn)
	else:
		add_edge_planter(body, span, depth, tile_size)
	if style == EDGE_SHRUBS and not add_edge_shrubs(body, span, depth, tile_size):
		strip.free()
		return null
	return strip


static func add_edge_paving(body: Node3D, span: float, depth: float, tile_size: float) -> void:
	var columns := ceili(span / 0.95)
	var rows := ceili(depth / 0.75)
	var tile := Vector2(span / columns, depth / rows)
	var slab := BoxMesh.new()
	slab.size = Vector3(tile.x - 0.026, 0.035, tile.y - 0.026) * tile_size
	var stone := wall_material(Color("d5c8af"))
	stone.vertex_color_use_as_albedo = true
	slab.material = stone
	var paving := MultiMesh.new()
	paving.transform_format = MultiMesh.TRANSFORM_3D
	paving.use_colors = true
	paving.mesh = slab
	paving.instance_count = columns * rows
	var shades := [0.86, 0.94, 0.9, 1.0, 0.97]
	for row in rows:
		for column in columns:
			var index := row * columns + column
			var offset := Vector3((column + 0.5) * tile.x, EDGE_TOP - 0.0175, (row + 0.5) * tile.y)
			paving.set_instance_transform(index, Transform3D(Basis.IDENTITY, offset * tile_size))
			var shade: float = shades[(column * 3 + row * 2) % shades.size()]
			paving.set_instance_color(index, Color(shade, shade, shade))
	var visual := MultiMeshInstance3D.new()
	visual.name = "Paving"
	visual.multimesh = paving
	body.add_child(visual)


static func add_edge_planter(body: StaticBody3D, span: float, depth: float, tile_size: float) -> void:
	var border := 0.175
	var stone := wall_material(Color("bead92"))
	add_wall_box(body, "NearRim", Vector3(0, -0.125, 0), Vector3(span, PLANTER_RIM_TOP, border), stone, tile_size)
	add_wall_box(body, "FarRim", Vector3(0, -0.125, depth - border), Vector3(span, PLANTER_RIM_TOP, depth), stone, tile_size)
	add_wall_box(body, "StartRim", Vector3(0, -0.125, border), Vector3(border, PLANTER_RIM_TOP, depth - border), stone, tile_size)
	add_wall_box(body, "EndRim", Vector3(span - border, -0.125, border), Vector3(span, PLANTER_RIM_TOP, depth - border), stone, tile_size)
	add_wall_box(body, "Soil", Vector3(border, -0.125, border), Vector3(span - border, PLANTER_SOIL_TOP, depth - border),
		wall_material(Color("6d5240")), tile_size)


static func garden_shrub_mesh(recipe: Resource) -> ArrayMesh:
	if _garden_bush_mesh == null:
		var generated := Generator.build(recipe, Color.WHITE, {}, "Садовый куст", "plot_planter_bush")
		if generated.has("error"):
			return null
		var model := EmberVoxelPrefab.model_of(generated.geometry.to_definition())
		_garden_bush_mesh = TreeSurface.build(model)
		for index in _garden_bush_mesh.get_surface_count():
			if _garden_bush_mesh.surface_get_name(index) == "tree_leaves":
				var leaf_cards := _garden_bush_mesh.surface_get_material(index) as ShaderMaterial
				# This shader samples the card atlas. The solid-canopy texture adds only save payload.
				leaf_cards.set_shader_parameter("painted_foliage_albedo", null)
	return _garden_bush_mesh


static func add_edge_shrubs(body: StaticBody3D, span: float, depth: float, tile_size: float) -> bool:
	var recipe := Generator.garden_bush_recipe()
	var mesh := garden_shrub_mesh(recipe)
	if mesh == null:
		return false
	var box := mesh.get_aabb()
	var size := minf(0.95, minf(span, depth) - 0.4) * tile_size
	var basis := Basis.from_scale(Vector3.ONE * size / Vector2(box.size.x, box.size.z).length())
	var ground_center := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var shrubs := MultiMesh.new()
	shrubs.transform_format = MultiMesh.TRANSFORM_3D
	shrubs.mesh = mesh
	shrubs.instance_count = maxi(1, floori(span / 1.4))
	for index in shrubs.instance_count:
		var x := span * (index + 0.5) / shrubs.instance_count
		var rotation := basis.rotated(Vector3.UP, 0.28 * (index % 5 - 2))
		var ground := Vector3(x, PLANTER_SOIL_TOP, depth * 0.5) * tile_size
		shrubs.set_instance_transform(index, Transform3D(rotation, ground - rotation * ground_center))
	var visual := MultiMeshInstance3D.new()
	visual.name = "Shrubs"
	visual.multimesh = shrubs
	visual.set_meta(&"_ember_bush_generator", recipe.generator_id)
	visual.set_meta(&"_ember_bush_seed", recipe.seed)
	body.add_child(visual)
	return true


static func add_hedge(body: StaticBody3D, span: float, depth: float, height: float, tile_size: float,
		leaf_scale: float, autumn: bool) -> void:
	var crown := MeshInstance3D.new()
	crown.name = "HedgeCrown"
	crown.mesh = HedgeVolume.strip_mesh(span, depth, height, leaf_scale)
	var bounds := crown.mesh.get_aabb()
	var visible_size := Vector3(span, height + HEDGE_GROUND_OVERLAP_M, depth) * tile_size
	crown.scale = visible_size / bounds.size
	crown.position = -bounds.position * crown.scale - Vector3.UP * HEDGE_GROUND_OVERLAP_M * tile_size
	var paint := TreeSurface.Species.accepted_parameters(1)
	TreeSurface.apply_oak_volume_palette(paint, HedgeVolume.OAK_AUTUMN if autumn else HedgeVolume.OAK_GREEN)
	crown.material_override = TreeSurface.leaf_material(paint, TreeSurface.OAK_STUDY_LEAF_ATLAS, false)
	body.add_child(crown)

	var shape := BoxShape3D.new()
	shape.size = Vector3(span, height * 0.9, depth * 0.8) * tile_size
	var guard := CollisionShape3D.new()
	guard.name = "HedgeShape"
	guard.shape = shape
	guard.position = Vector3(span * tile_size, shape.size.y, depth * tile_size) * 0.5
	body.add_child(guard)


const PORTICO_COLUMN_INSET := 0.325
const PORTICO_LIP := 0.125
const PORTICO_ROOF_THICKNESS := 0.33


static func add_portico(body: StaticBody3D, width: float, tile_size: float, canopy_height: float, options := {}) -> void:
	var stone := wall_material(options.get("color", Color("e1ccaa")))
	var feet: PackedFloat32Array = options.get("feet", PackedFloat32Array([ENTRY_RISE * 3.0, ENTRY_RISE * 3.0]))
	var top := clampf(canopy_height, 2.625, 4.0)
	var depth: float = options.get("depth", ENTRY_DEPTH)
	var z := depth - PORTICO_COLUMN_INSET
	for index in feet.size():
		var x := PORTICO_COLUMN_INSET if index == 0 else width - PORTICO_COLUMN_INSET
		var title := "LeftColumn" if index == 0 else "RightColumn"
		add_column(body, title, Vector2(x, z), feet[index], top, stone, tile_size)
	add_wall_box(body, "PorticoRoof", Vector3(-0.0625, top, 0), Vector3(width + 0.0625, top + 0.23, depth), stone, tile_size)
	add_wall_box(body, "PorticoLip", Vector3(-PORTICO_LIP, top + 0.23, 0),
		Vector3(width + PORTICO_LIP, top + PORTICO_ROOF_THICKNESS, depth + PORTICO_LIP), stone, tile_size)


static func add_column(body: StaticBody3D, title: String, center: Vector2, floor: float, top: float, stone: Material, tile_size: float) -> void:
	var x := center.x
	var z := center.y
	add_wall_box(body, title + "Base", Vector3(x - 0.23, floor, z - 0.23),
		Vector3(x + 0.23, floor + 0.19, z + 0.23), stone, tile_size)
	add_wall_box(body, title + "Capital", Vector3(x - 0.21, top - 0.2, z - 0.21),
		Vector3(x + 0.21, top, z + 0.21), stone, tile_size)
	var shaft_height := (top - 0.2 - floor - 0.19) * tile_size
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.145 * tile_size
	mesh.bottom_radius = 0.175 * tile_size
	mesh.height = shaft_height
	mesh.radial_segments = 12
	mesh.rings = 0
	mesh.material = stone
	var shaft := MeshInstance3D.new()
	shaft.name = title
	shaft.mesh = mesh
	shaft.position = Vector3(x * tile_size, (floor + 0.19) * tile_size + shaft_height * 0.5, z * tile_size)
	body.add_child(shaft)
	var cylinder := CylinderShape3D.new()
	cylinder.radius = mesh.bottom_radius
	cylinder.height = shaft_height
	var collision := CollisionShape3D.new()
	collision.name = title + "Shape"
	collision.shape = cylinder
	collision.position = shaft.position
	body.add_child(collision)


static func make_balcony(a: Vector2, b: Vector2, depth: float, columns: bool, surface: Callable,
		level_y: float, tile_size: float, rail := RAIL_METAL, deck_bottom := BALCONY_UNDERSIDE) -> Node3D:
	var span := a.distance_to(b)
	if span < 2.5 - 0.0001 or span > 18.0 + 0.0001 or depth < 1.0 or depth > 4.0 or not is_finite(level_y):
		return null
	var first: Vector3 = surface.call(a)
	var last: Vector3 = surface.call(b)
	if not first.is_finite() or not last.is_finite():
		return null
	var bases := PackedFloat32Array()
	var posts := [Vector2(0.375, depth - 0.375), Vector2(span - 0.375, depth - 0.375)]
	if columns:
		var axis := (b - a).normalized()
		var outward := Vector2(-axis.y, axis.x)
		for post: Vector2 in posts:
			var ground: Vector3 = surface.call(a + axis * post.x + outward * post.y)
			if not ground.is_finite() or (level_y - ground.y) / tile_size < 0.75:
				return null
			bases.append((ground.y - level_y) / tile_size)
	var root := Node3D.new()
	root.name = "PlotBalcony"
	root.position = Vector3(first.x, level_y, first.z)
	root.rotation.y = atan2(first.z - last.z, last.x - first.x)
	var body := StaticBody3D.new()
	body.name = "Balcony"
	root.add_child(body)
	var stone := wall_material(Color("e1ccaa"))
	var deck := add_wall_box(body, "Deck", Vector3(0, deck_bottom, 0), Vector3(span, BALCONY_TOP, depth), stone, tile_size)
	deck.position.y += 0.003 * tile_size
	for index in bases.size():
		add_column(body, "Column%d" % index, posts[index], bases[index], deck_bottom, stone, tile_size)
	var inset := 0.07
	var back := WALL_DEPTH_M * 0.5
	var left := Vector2(inset, depth - inset)
	var right := Vector2(span - inset, depth - inset)
	add_railings(body, [[Vector2(inset, back), left], [left, right], [right, Vector2(span - inset, back)]], tile_size, rail)
	return root


static func make_railing(first: Vector3, last: Vector3, level_y: float, tile_size: float, style: int, min_span := 0.5) -> Node3D:
	var span := Vector2(last.x - first.x, last.z - first.z).length() / tile_size
	if span < min_span or span > MAX_FENCE_M:
		return null
	var root := Node3D.new()
	root.name = "PlotRailing"
	root.position = Vector3(first.x, level_y, first.z)
	root.rotation.y = atan2(first.z - last.z, last.x - first.x)
	var body := StaticBody3D.new()
	body.name = "Railing"
	root.add_child(body)
	add_railings(body, [[Vector2(0.0375, 0), Vector2(span - 0.0375, 0)]], tile_size, style)
	return root


static func add_rounded_railing(parent: Node3D, path: PackedVector2Array, level: float) -> void:
	if path.size() < 2: return
	var body := StaticBody3D.new()
	body.name = "Railing"
	parent.add_child(body, true)
	var loop := path[0].is_equal_approx(path[-1])
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in path.size():
		var prev := path[i - 1] if i > 0 else (path[-2] if loop else path[0])
		var next := path[i + 1] if i + 1 < path.size() else (path[1] if loop else path[-1])
		var tangent := (prev.direction_to(path[i]) + path[i].direction_to(next)).normalized()
		var side := Vector2(-tangent.y, tangent.x) * 0.0375
		left.append(Vector3(path[i].x + side.x, 0.0, path[i].y + side.y))
		right.append(Vector3(path[i].x - side.x, 0.0, path[i].y - side.y))
	var visible_mesh := SurfaceTool.new()
	visible_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	visible_mesh.set_material(wall_material(Color("455956")))
	for bottom in [level + 0.13, level + 0.975]:
		add_arc_strip(visible_mesh, left, right, bottom, bottom + 0.075)
	# The box posts append indexed geometry, so keep the existing bars in the index as well.
	visible_mesh.index()
	var post := BoxMesh.new()
	post.size = Vector3(0.045, 1.0, 0.045)
	var offset := 0.0
	for i in range(1, path.size()):
		var span := path[i - 1].distance_to(path[i])
		while offset < span:
			var here := path[i - 1].move_toward(path[i], offset)
			visible_mesh.append_from(post, 0, Transform3D(Basis.IDENTITY, Vector3(here.x, level + 0.5, here.y)))
			offset += 0.23
		offset -= span
	finish_arc_mesh(body, "Railings", visible_mesh)
	var guard := SurfaceTool.new()
	guard.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_arc_strip(guard, left, right, level, level + 1.05)
	add_arc_collision(body, "RailingShape", guard.commit())


static func add_railings(body: StaticBody3D, runs: Array, tile_size: float, style: int) -> void:
	var bars := SurfaceTool.new()
	bars.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	var solid := style in [RAIL_STONE, RAIL_CRENEL]
	var wooden := style == RAIL_WOOD
	var diamond := style == RAIL_DIAMOND
	var rail_width := 0.10 if wooden else 0.075
	var posts := {}
	for run: Array in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var rail_size := (b - a).abs() + Vector2.ONE * rail_width
		if solid:
			var width := 0.45 if style == RAIL_CRENEL else 0.22
			rail_size = rail_size.max(Vector2.ONE * width)
		var center := (a + b) * 0.5
		var top := BALCONY_TOP + 1.05
		var guard := CollisionShape3D.new()
		guard.name = "RailingShape"
		var shape := BoxShape3D.new()
		shape.size = Vector3(rail_size.x, 1.05, rail_size.y) * tile_size
		guard.shape = shape
		guard.position = Vector3(center.x, BALCONY_TOP + 0.525, center.y) * tile_size
		body.add_child(guard, true)
		if solid:
			var half := Vector3(rail_size.x, 0, rail_size.y) * 0.5
			var base := Vector3(center.x, BALCONY_TOP, center.y)
			var border_height := 0.6 if style == RAIL_CRENEL else 1.05
			add_wall_box(body, "StoneBorder", base - half, base + half + Vector3.UP * border_height,
				wall_material(Color("c8ae8d")), tile_size, false)
			if style == RAIL_CRENEL:
				var teeth := maxi(1, roundi(rail_size.x / 1.25))
				var tooth_width := rail_size.x if teeth == 1 else rail_size.x / (teeth * 1.65 - 0.65)
				var stride := (rail_size.x - tooth_width) / maxi(1, teeth - 1)
				var tooth_size := Vector3(tooth_width, 1.05 - border_height, rail_size.y) * tile_size
				for index in teeth:
					var tooth_center := Vector3(center.x - half.x + tooth_width * 0.5 + stride * index,
						BALCONY_TOP + (border_height + 1.05) * 0.5, center.y) * tile_size
					bars.append_from(box, 0, Transform3D(Basis.from_scale(tooth_size), tooth_center))
			continue
		for y in [BALCONY_TOP + 0.13, top - (0.05 if wooden else 0.038)]:
			var size := Vector3(rail_size.x, rail_width, rail_size.y) * tile_size
			bars.append_from(box, 0, Transform3D(Basis.from_scale(size), Vector3(center.x, y, center.y) * tile_size))
		var span := a.distance_to(b)
		var intervals := maxi(1, ceili(span / (0.30 if diamond else 0.23)))
		for index in intervals + int(wooden or diamond):
			var point := a.lerp(b, float(index) / intervals)
			if not posts.has(point):
				posts[point] = true
				var joint := index == 0 or index == intervals
				var post := (0.10 if joint else 0.069) if wooden else 0.045
				var size := Vector3(post, 1.0, post) * tile_size
				bars.append_from(box, 0, Transform3D(Basis.from_scale(size), Vector3(point.x, BALCONY_TOP + 0.5, point.y) * tile_size))
			if diamond and index < intervals:
				var middle := a.lerp(b, (float(index) + 0.5) / intervals)
				_add_railing_diamond(bars, box, middle, a.direction_to(b), span * 0.5 / intervals, tile_size)
	if style == RAIL_STONE:
		return
	var rail := MeshInstance3D.new()
	rail.name = "Crenellations" if style == RAIL_CRENEL else "Railings"
	rail.mesh = bars.commit()
	var color := Color("455956")
	if wooden: color = Color("956643")
	elif diamond: color = Color("333f47")
	elif style == RAIL_CRENEL: color = Color("c8ae8d")
	rail.material_override = wall_material(color)
	body.add_child(rail)


static func _add_railing_diamond(surface: SurfaceTool, box: BoxMesh, middle: Vector2,
		along: Vector2, half_width: float, tile: float) -> void:
	var axis := Vector3(along.x, 0, along.y)
	var center := Vector3(middle.x, BALCONY_TOP + 0.56, middle.y)
	var points := [center - axis * half_width, center + Vector3.UP * 0.19,
		center + axis * half_width, center - Vector3.UP * 0.19]
	for index in points.size():
		var from: Vector3 = points[index]
		var to: Vector3 = points[(index + 1) % points.size()]
		var up := from.direction_to(to)
		var across := Vector3.UP.cross(up).normalized()
		var basis := Basis(across, up, across.cross(up)).scaled_local(Vector3(0.027, from.distance_to(to) + 0.018, 0.027) * tile)
		surface.append_from(box, 0, Transform3D(basis, (from + to) * (0.5 * tile)))


static func entry_corners(entry: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for part in ["Landing", "Step1", "Step2"]:
		var tread := entry.get_node_or_null("Entry/" + part) as MeshInstance3D
		if tread == null:
			continue
		var box := tread.get_aabb()
		for x in [box.position.x, box.end.x]:
			for z in [box.position.z, box.end.z]:
				points.append(tread.to_global(Vector3(x, box.end.y, z)))
	return points


static func make_cornice(a: Vector3, b: Vector3, height: float, tile_size: float, trim_width := 0.0,
		color := Color("dbc4a1")) -> Node3D:
	var span := Vector2(b.x - a.x, b.z - a.z).length() / tile_size
	if not is_finite(height) or span < 1.0 or span > MAX_FENCE_M:
		return null
	var root := Node3D.new()
	root.name = "PlotCornice"
	root.position = Vector3(a.x, height, a.z)
	root.rotation.y = atan2(a.z - b.z, b.x - a.x)
	var moulding := Node3D.new()
	moulding.name = "Cornice"
	root.add_child(moulding)
	var face := WALL_DEPTH_M * 0.5 - 0.0125
	var stone := wall_material(color)
	if trim_width > 0.0:
		root.set_meta(TRIM_WIDTH_META, trim_width)
		add_wall_box(moulding, "Band", Vector3(0, -trim_width * 0.5, face),
			Vector3(span, trim_width * 0.5, WALL_DEPTH_M * 0.5 + 0.035), stone, tile_size, false)
		return root
	add_wall_box(moulding, "Lower", Vector3(0, -0.125, face), Vector3(span, -0.0625, 0.26), stone, tile_size, false)
	add_wall_box(moulding, "Body", Vector3(0, -0.0625, face), Vector3(span, 0.0625, 0.31), stone, tile_size, false)
	add_wall_box(moulding, "Lip", Vector3(0, 0.0625, face), Vector3(span, 0.125, 0.39), stone, tile_size, false)
	return root


static func make_roof(size: Vector2, shape: int, height: float, color: Color, tile_size: float,
		bay: Dictionary = {}, gable: Dictionary = {}, overhang := ROOF_OVERHANG, solid_tiles := false,
		overhang_axes := Vector2.INF) -> Node3D:
	if not size.is_finite() or minf(size.x, size.y) < 2.0 or maxf(size.x, size.y) > MAX_FENCE_M:
		return null
	if shape < 0 or shape >= ROOF_FINISHES.size() or not is_finite(height) or height < 0.25 or height > 6.0:
		return null
	if not is_finite(overhang) or overhang < 0.125 or overhang > ROOF_OVERHANG:
		return null
	if not bay.is_empty() and (not roof_bay_fits(size, bay) or height < 0.75 or shape in [BuildingLayout.ROOF_FLAT, BuildingLayout.ROOF_PARAPET]):
		return null
	var roof := Node3D.new()
	roof.name = "PlotRoof"
	roof.set_meta(ROOF_META, {"size": size, "shape": shape, "height": height, "color": color, "bay": bay})
	if solid_tiles: roof.get_meta(ROOF_META).solid_tiles = true
	if not gable.is_empty():
		roof.get_meta(ROOF_META).gable = gable.duplicate()
	if not is_equal_approx(overhang, ROOF_OVERHANG):
		roof.get_meta(ROOF_META).overhang = overhang
	var body := StaticBody3D.new()
	body.name = "Roof"
	roof.add_child(body)
	var eaves := Vector2.ONE * overhang
	if overhang_axes.is_finite() and bay.is_empty():
		eaves = overhang_axes.clamp(Vector2.ONE * 0.125, Vector2.ONE * 1.25)
		roof.get_meta(ROOF_META).overhang_axes = eaves
	var outline := Rect2(-eaves, size + eaves * 2.0)
	var slate := wall_material(color)
	var fascia := wall_material(gable.get("eave_color", gable.get("timber", color.darkened(0.2))))
	var profile := int(gable.get("roof_eave_profile", 0))
	if not bay.is_empty():
		add_bay_roof(body, size, bay, shape, height, slate, fascia, tile_size, overhang)
		return roof
	var a := Vector3(outline.position.x, -0.0625, outline.position.y)
	var b := Vector3(outline.end.x, 0.0, outline.end.y)
	if shape == BuildingLayout.ROOF_FLAT:
		b.y = height
		add_wall_box(body, "Deck", a, b, slate, tile_size)
	elif shape == BuildingLayout.ROOF_PARAPET:
		b.y = 0.125
		add_wall_box(body, "Deck", a, b, slate, tile_size)
		add_roof_parapet(body, outline, height, fascia, tile_size)
	elif shape == BuildingLayout.ROOF_GABLE and not gable.is_empty():
		var dormer := int(gable.get("dormer", 0)) if height >= 1.0 else 0
		var thickness := float(gable.get("thickness", GABLE_SLAB_THICKNESS))
		add_gable_roof(body, outline, height, slate, fascia, tile_size, thickness, dormer)
		add_eave_profile(body, outline, height, thickness, profile, fascia, tile_size)
		add_gable_ends(body, size, height, gable, tile_size, eaves.x)
		if gable.has("ridge_color"):
			var middle := outline.get_center().x
			var half_width := 0.105
			var slope := (height - ROOF_EAVE) * half_width / (outline.size.x * 0.5)
			var crown := Vector2(middle, height)
			var cap := PackedVector2Array([crown + Vector2(-half_width, -slope - 0.012),
				crown + Vector2(0.0, -0.012), crown + Vector2(half_width, -slope - 0.012),
				crown + Vector2(half_width, 0.052 - slope), crown + Vector2(0.0, 0.073), crown + Vector2(-half_width, 0.052 - slope)])
			var ridge := add_opening_prism(body, "RidgeCap", cap, outline.size.y * 0.5, wall_material(gable.ridge_color), tile_size, false)
			if ridge != null: ridge.position.z = outline.get_center().y * tile_size
		if overhang_axes.is_finite():
			add_gable_side_fill(body, size, height, eaves.x, thickness, gable, tile_size)
		if dormer != 0:
			add_dormer(body, outline, height, gable, tile_size, dormer, slate, fascia)
		if gable.get("chimney", false):
			add_chimney(body, size, height, tile_size, dormer, int(gable.get("chimney_cap", 0)))
	else:
		b.y = ROOF_EAVE
		add_wall_box(body, "Deck", a, b, fascia, tile_size)
		add_roof_slopes(body, outline, shape, height, slate, tile_size, ROOF_EAVE)
		if shape == BuildingLayout.ROOF_HIP:
			add_eave_profile(body, outline, 0.0, ROOF_EAVE + 0.0625, profile, fascia, tile_size)
	return roof


static func add_eave_profile(body: StaticBody3D, outline: Rect2, ridge_height: float,
		depth: float, profile: int, material: Material, tile: float) -> void:
	# Each cross section shares its corner vertices around the whole roof.
	# Return the trim into the existing fascia at the top and the underside.
	var points: PackedVector2Array
	match profile:
		1: points = PackedVector2Array([Vector2(-0.014, 0.074), Vector2(0.035, 0.074),
			Vector2(0.060, 0.035), Vector2(0.027, -0.084), Vector2(-0.018, -0.084)])
		2: points = PackedVector2Array([Vector2(-0.014, 0.112), Vector2(EAVE_PROFILE_OUTSET, 0.112),
			Vector2(EAVE_PROFILE_OUTSET, 0.063), Vector2(0.034, 0.063), Vector2(0.034, 0.018),
			Vector2(0.053, 0.018), Vector2(0.053, -0.043), Vector2(0.013, -0.043),
			Vector2(0.013, -0.116), Vector2(-0.018, -0.116)])
		_: return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	surface.set_smooth_group(-1)
	var rings: Array[PackedVector3Array] = []
	for point in points:
		var rect := outline.grow(point.x)
		var ring := roof_ring(rect, ROOF_EAVE - depth + point.y)
		if ridge_height > 0.0:
			ring.insert(3, Vector3(rect.get_center().x, ridge_height - depth + point.y, rect.end.y))
			ring.insert(1, Vector3(rect.get_center().x, ridge_height - depth + point.y, rect.position.y))
		rings.append(ring)
	for row in rings.size() - 1:
		var upper := rings[row]
		var lower := rings[row + 1]
		for index in upper.size():
			var next := (index + 1) % upper.size()
			add_roof_quad(surface, upper[next], upper[index], lower[index], lower[next], tile)
	surface.generate_normals()
	var trim := MeshInstance3D.new()
	trim.name = "EaveProfile"
	trim.mesh = surface.commit()
	trim.set_meta(GRAIN_META, {"axis": Vector3(outline.size.x * 0.5, maxf(0.0, ridge_height - ROOF_EAVE), 0),
		"mirror_x": outline.get_center().x * tile, "eaves": true})
	body.add_child(trim)


static func add_gable_side_fill(body: StaticBody3D, size: Vector2, height: float, overhang: float,
		thickness: float, gable: Dictionary, tile: float) -> void:
	var half_wall := WALL_DEPTH_M * 0.5
	if overhang < half_wall:
		return
	var run := size.x * 0.5 + overhang
	var outer := lerpf(ROOF_EAVE, height, (overhang - half_wall) / run) - thickness + 0.01
	var inner := lerpf(ROOF_EAVE, height, (overhang + half_wall) / run) - thickness + 0.01
	if inner <= 0.0:
		return
	var plaster := wall_finish(gable.wall, gable.get("finish", 0), tile)
	for side: float in [1.0, -1.0]:
		var center := 0.0 if side > 0.0 else size.x
		var a := center - half_wall * side
		var b := center + half_wall * side
		var outline := PackedVector2Array([Vector2(a, -0.005), Vector2(b, -0.005),
			Vector2(b, inner), Vector2(a, maxf(0.001, outer))])
		var title := "LeftEaveFill" if side > 0.0 else "RightEaveFill"
		var fill := add_opening_prism(body, title, outline, size.y * 0.5 + half_wall - 0.003, plaster, tile)
		if fill != null:
			fill.position.z = size.y * 0.5 * tile
			body.get_node(title + "Shape").position.z = fill.position.z


static func add_gable_roof(body: StaticBody3D, rect: Rect2, height: float, material: Material,
		fascia: Material, tile: float, depth: float, dormer := 0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	surface.set_smooth_group(-1)
	var edges := SurfaceTool.new()
	edges.begin(Mesh.PRIMITIVE_TRIANGLES)
	edges.set_material(fascia)
	edges.set_smooth_group(-1)
	var eaves := roof_ring(rect, ROOF_EAVE)
	var center := rect.get_center().x
	var front := Vector3(center, height, rect.position.y)
	var back := Vector3(center, height, rect.end.y)
	var thickness := Vector3.UP * depth
	var slopes := [[eaves[1], eaves[2], back, front], [eaves[3], eaves[0], front, back]]
	for index in slopes.size():
		var slope: Array = slopes[index]
		var a: Vector3 = slope[0]
		var b: Vector3 = slope[1]
		var c: Vector3 = slope[2]
		var d: Vector3 = slope[3]
		if dormer == index + 1:
			var cut := dormer_cut(rect, dormer)
			for strip: Rect2 in [Rect2(0.0, 0.0, cut.position.x, 1.0),
					Rect2(cut.end.x, 0.0, 1.0 - cut.end.x, 1.0),
					Rect2(cut.position.x, 0.0, cut.size.x, cut.position.y),
					Rect2(cut.position.x, cut.end.y, cut.size.x, 1.0 - cut.end.y)]:
				add_gable_strip(surface, edges, slope, strip, thickness, tile)
		else:
			add_gable_strip(surface, edges, slope, Rect2(0.0, 0.0, 1.0, 1.0), thickness, tile)
		add_roof_quad(edges, b, a, a - thickness, b - thickness, tile)
		add_roof_quad(edges, c, b, b - thickness, c - thickness, tile)
		add_roof_quad(edges, a, d, d - thickness, a - thickness, tile)
	finish_roof_slopes(body, surface, "Slopes")
	finish_roof_slopes(body, edges, "Eaves")
	body.get_node("Eaves").set_meta(GRAIN_META, {"axis": Vector3(rect.size.x * 0.5, height - ROOF_EAVE, 0),
		"mirror_x": rect.get_center().x * tile, "eaves": true})


static func add_gable_strip(surface: SurfaceTool, edges: SurfaceTool, slope: Array, rect: Rect2,
		thickness: Vector3, tile: float) -> void:
	var ridge: Vector3 = slope[3]
	var along: Vector3 = slope[2] - ridge
	var down: Vector3 = slope[0] - ridge
	var a := ridge + along * rect.position.x + down * rect.end.y
	var b := ridge + along * rect.end.x + down * rect.end.y
	var c := ridge + along * rect.end.x + down * rect.position.y
	var d := ridge + along * rect.position.x + down * rect.position.y
	var run := along.length()
	var rise := down.length()
	var uv := PackedVector2Array([Vector2(rect.position.x * run, rect.end.y * rise),
		Vector2(rect.end.x * run, rect.end.y * rise), Vector2(rect.end.x * run, rect.position.y * rise),
		Vector2(rect.position.x * run, rect.position.y * rise)])
	add_roof_quad(surface, a, b, c, d, tile, uv)
	add_roof_quad(edges, d - thickness, c - thickness, b - thickness, a - thickness, tile)


static func dormer_cut(rect: Rect2, side: int) -> Rect2:
	var width := minf(1.05, rect.size.y * 0.44) / rect.size.y
	var center := 0.38 if side == 1 else 0.62
	return Rect2(center - width * 0.5, 0.24, width, 0.43)


static func add_dormer(body: StaticBody3D, rect: Rect2, height: float, gable: Dictionary, tile: float,
		side: int, slate: Material, fascia: Material) -> void:
	var cut := dormer_cut(rect, side)
	var facing := 1.0 if side == 1 else -1.0
	var span := rect.size.x * 0.5
	var depth := cut.size.y * span
	var width := cut.size.x * rect.size.y
	var base := lerpf(height, ROOF_EAVE, cut.end.y)
	var top := maxf(0.84, (height - ROOF_EAVE) * cut.size.y + 0.12)
	var center := Vector3(rect.get_center().x + facing * span * cut.end.y, base, rect.position.y + rect.size.y * 0.38)
	_add_dormer_shell(body, center, facing * PI * 0.5, width, depth, top, gable, tile, slate, fascia)


static func _add_dormer_shell(body: StaticBody3D, center: Vector3, yaw: float, width: float, depth: float,
		top: float, gable: Dictionary, tile: float, slate: Material, fascia: Material) -> void:
	var dormer := StaticBody3D.new()
	dormer.name = "Dormer"
	dormer.position = center * tile
	dormer.rotation.y = yaw
	body.add_child(dormer)
	var plaster := wall_finish(gable.wall, gable.get("finish", 0), tile)
	var timber := wall_material(gable.timber)
	var half := width * 0.5
	var glass := Rect2(-half + 0.21, 0.19, width - 0.42, minf(0.49, top - 0.34))
	add_wall_box(dormer, "Left", Vector3(-half, -0.035, -depth), Vector3(-half + 0.12, top, 0.08), plaster, tile)
	add_wall_box(dormer, "Right", Vector3(half - 0.12, -0.035, -depth), Vector3(half, top, 0.08), plaster, tile)
	add_wall_box(dormer, "Back", Vector3(-half + 0.12, -0.035, -depth),
		Vector3(half - 0.12, top, -depth + 0.12), plaster, tile)
	add_wall_box(dormer, "BelowWindow", Vector3(-half + 0.12, -0.035, -0.06),
		Vector3(half - 0.12, glass.position.y - 0.065, 0.08), plaster, tile)
	add_wall_box(dormer, "AboveWindow", Vector3(-half + 0.12, glass.end.y + 0.065, -0.06),
		Vector3(half - 0.12, top, 0.08), plaster, tile)
	var pane := add_wall_box(dormer, "WindowPane", Vector3(glass.position.x, glass.position.y, -0.025),
		Vector3(glass.end.x, glass.end.y, 0.025), window_glass(gable, tile), tile)
	apply_glass_uv(pane, glass, tile, gable)
	for x: float in [-half + 0.12, glass.end.x]:
		add_wall_box(dormer, "FrameJamb", Vector3(x, glass.position.y - 0.065, -0.06),
			Vector3(x + 0.09, glass.end.y + 0.065, 0.08), timber, tile)
	for y: float in [glass.position.y - 0.065, glass.end.y]:
		add_wall_box(dormer, "FrameRail", Vector3(glass.position.x, y, -0.06),
			Vector3(glass.end.x, y + 0.065, 0.08), timber, tile)
	add_opening_grid(dormer, glass, PackedVector2Array(), 2, timber, tile)
	var cover := StaticBody3D.new()
	cover.name = "DormerRoof"
	cover.position.y = (top - ROOF_EAVE) * tile
	dormer.add_child(cover)
	add_gable_roof(cover, Rect2(-half - 0.09, -depth - 0.05, width + 0.18, depth + 0.19),
		0.37, slate, fascia, tile, 0.08)
	var gable_face := add_opening_prism(dormer, "Gable", PackedVector2Array([Vector2(-half, top),
		Vector2(half, top), Vector2(0.0, top + 0.2)]), 0.055, plaster, tile, false)
	if gable_face != null:
		gable_face.position.z = 0.07 * tile


static func chimney_top(cap: int) -> float:
	return CHIMNEY_ABOVE_RIDGE + [0.0, 0.17, 0.27][clampi(cap, 0, 2)]


static func add_chimney(body: StaticBody3D, size: Vector2, height: float, tile: float, dormer: int, cap := 0) -> void:
	var side := 1.0 if dormer == 2 else -1.0
	var center := Vector3(size.x * 0.5 + side * minf(0.30, size.x * 0.08), height, size.y * 0.72)
	var stone := wall_finish(Color("b6a898"), 6, tile)
	var rim := wall_finish(Color("8e7e71"), 2, tile)
	add_wall_box(body, "Chimney", center + Vector3(-0.21, -0.55, -0.23),
		center + Vector3(0.21, CHIMNEY_ABOVE_RIDGE - 0.12, 0.23), stone, tile)
	for x: float in [-0.26, 0.18]:
		add_wall_box(body, "ChimneyRim", center + Vector3(x, CHIMNEY_ABOVE_RIDGE - 0.12, -0.28),
			center + Vector3(x + 0.08, CHIMNEY_ABOVE_RIDGE, 0.28), rim, tile, false)
	for z: float in [-0.28, 0.20]:
		add_wall_box(body, "ChimneyRim", center + Vector3(-0.18, CHIMNEY_ABOVE_RIDGE - 0.12, z),
			center + Vector3(0.18, CHIMNEY_ABOVE_RIDGE, z + 0.08), rim, tile, false)
	for part in body.get_children():
		if part is MeshInstance3D and str(part.name).begins_with("Chimney"):
			fit_box_finish(part, 2, 3)
	if cap not in [1, 2]: return
	var metal := wall_material(Color("4d535a"))
	var base := center + Vector3.UP * CHIMNEY_ABOVE_RIDGE
	for x: float in [-0.20, 0.20]:
		for z: float in [-0.21, 0.21]:
			var post := base + Vector3(x, 0, z)
			add_wall_box(body, "ChimneyCapPost", post + Vector3(-0.023, -0.03, -0.023),
				post + Vector3(0.023, 0.132 if cap == 1 else 0.16, 0.023), metal, tile, false)
	var top := chimney_top(cap) - CHIMNEY_ABOVE_RIDGE
	if cap == 1:
		add_wall_box(body, "ChimneyCap", base + Vector3(-0.31, 0.126, -0.32),
			base + Vector3(0.31, top, 0.32), metal, tile, false)
	else:
		var outline := PackedVector2Array([Vector2(-0.31, 0.114), Vector2(0.0, top - 0.044), Vector2(0.31, 0.114),
			Vector2(0.31, 0.158), Vector2(0.0, top), Vector2(-0.31, 0.158)])
		var cover := add_opening_prism(body, "ChimneyCap", outline, 0.32, metal, tile, false)
		cover.position = base * tile


## Fit a repeating masonry atlas to each box face without partial edge courses.
static func fit_box_finish(part: MeshInstance3D, columns: int, courses: int) -> void:
	var material := part.get_active_material(0).duplicate() as StandardMaterial3D
	var density := material.uv1_scale.x
	var bounds := part.mesh.get_aabb()
	var faces := part.mesh.get_faces()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	material.uv1_triplanar = false
	material.uv1_world_triplanar = false
	material.uv1_scale = Vector3.ONE
	material.uv1_offset = Vector3.ZERO
	surface.set_material(material)
	for index in range(0, faces.size(), 3):
		var normal := (faces[index + 2] - faces[index]).cross(faces[index + 1] - faces[index]).normalized()
		var u := Vector3.FORWARD if absf(normal.x) > 0.5 else Vector3.RIGHT
		var v := Vector3.BACK if absf(normal.y) > 0.5 else Vector3.DOWN
		var span := Vector2(absf(bounds.size.dot(u)), absf(bounds.size.dot(v)))
		var repeats := Vector2(maxf(1, roundf(span.x * density * columns)) / columns,
			maxf(1, roundf(span.y * density * courses)) / courses)
		var start := Vector2(minf(bounds.position.dot(u), bounds.end.dot(u)), minf(bounds.position.dot(v), bounds.end.dot(v)))
		for corner in 3:
			var point := faces[index + corner]
			surface.set_normal(normal)
			surface.set_uv((Vector2(point.dot(u), point.dot(v)) - start) / span * repeats)
			surface.add_vertex(point)
	part.mesh = surface.commit()
	part.material_override = material


static func add_gable_ends(body: StaticBody3D, size: Vector2, height: float, gable: Dictionary, tile: float, overhang: float) -> void:
	var half := size.x * 0.5
	var low := lerpf(ROOF_EAVE, height, overhang / (half + overhang)) - 0.05
	var crown := Vector2(half, height - 0.05)
	var left := Vector2(0.0, low)
	var right := Vector2(size.x, low)
	var plaster := wall_finish(gable.get("gable_color", gable.wall), gable.get("finish", 0), tile)
	var timber := wall_material(gable.timber)
	var trim := minf(gable.get("trim_width", GABLE_TRIM_WIDTH), height * 0.6)
	var drop := Vector2(0.0, trim)
	var beam_offset := Vector2(0.0, float(gable.get("thickness", GABLE_SLAB_THICKNESS)) - 0.05)
	var outset := FACADE_TRIM_OUTSET + 0.003125
	var reach := minf(outset, overhang)
	var eave_drop := reach * (crown.y - low) / half
	var beam_left := left - beam_offset - Vector2(reach, eave_drop)
	var beam_right := right - beam_offset + Vector2(reach, -eave_drop)
	for end: float in [0.0, size.y]:
		var outline := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), right, crown, left])
		var title := "GableFront" if end == 0.0 else "GableRear"
		var window := Rect2()
		if end == 0.0 and height >= 1.0 and gable.get("gable_window", false):
			var width := minf(0.72, size.x * 0.24)
			var headroom := lerpf(crown.y, low, width / size.x)
			var sill := minf(0.29, headroom * 0.34)
			window = Rect2(half - width * 0.5, sill, width, minf(0.52, headroom - sill - 0.20))
		if window.has_area():
			add_gable_window(body, window, left, crown, right, end, gable, plaster, timber, tile)
		else:
			var wall := add_opening_prism(body, title, outline, WALL_DEPTH_M * 0.5, plaster, tile)
			if wall != null:
				wall.position.z = end * tile
				body.get_node(title + "Shape").position.z = wall.position.z
		if gable.trim:
			_add_gable_frame(body, title, end, timber, tile, {
				"top": PackedVector2Array([beam_left, crown - beam_offset, beam_right]),
				"span": size.x, "trim": trim, "outset": outset, "tie": minf(low, trim),
				"center": half, "rise": crown.y - low, "post": crown - beam_offset,
				"corners": [left - beam_offset, right - beam_offset], "braces": gable.get("braces", false),
				"window": window})


static func _add_gable_frame(body: StaticBody3D, title: String, end: float,
		timber: Material, tile: float, layout: Dictionary) -> void:
	var top: PackedVector2Array = layout.top
	var beams := top.duplicate()
	var trim: float = layout.trim
	for i in range(top.size() - 1, -1, -1):
		beams.append(top[i] - Vector2(0.0, trim))
	var span: float = layout.span
	var highest := 0.0
	for point in top: highest = maxf(highest, point.y)
	var clipped := Geometry2D.intersect_polygons(beams, PackedVector2Array([
		Vector2(-1, 0), Vector2(span + 1, 0), Vector2(span + 1, highest + 1), Vector2(-1, highest + 1)]))
	if not clipped.is_empty(): beams = clipped[0]
	var fascia := add_opening_prism(body, title + "Timber", beams, WALL_DEPTH_M * 0.5 + 0.025, timber, tile, false)
	if fascia == null: return
	var half: float = layout.center
	fascia.set_meta(GRAIN_META, {"axis": Vector3(half, layout.rise, 0), "mirror_x": half * tile})
	fascia.position.z = end * tile
	var outset: float = layout.outset
	add_wall_box(body, title + "Tie", Vector3(-outset, float(layout.get("tie_bottom", -0.015625)), end - outset),
		Vector3(span + outset, layout.tie, end + outset), timber, tile, false)
	if not layout.braces: return
	var window: Rect2 = layout.get("window", Rect2())
	var post_top: Vector2 = layout.post
	var beam_width := trim * 0.66
	var base_y := -0.007 if layout.get("follow_top", false) else 0.025
	var bottom := Vector2(half, base_y)
	if window.has_area(): bottom.y = window.end.y + 0.018
	if post_top.y > bottom.y + 0.01: add_facade_brace(body, bottom, post_top, end, beam_width, timber, tile)
	for corner: Vector2 in layout.corners:
		var tip := corner.lerp(post_top, 0.62)
		var foot := Vector2(lerpf(half, tip.x, 0.28), base_y)
		if window.has_area():
			var direction := signf(corner.x - half)
			var margin := window.size.x * 0.5 + beam_width + 0.03
			tip.x = half + direction * maxf(margin, absf(tip.x - half))
			foot.x = half + direction * maxf(margin, absf(foot.x - half))
		if layout.get("follow_top", false):
			for i in range(1, top.size()):
				var a := top[i - 1]
				var b := top[i]
				if tip.x > b.x: continue
				tip.y = lerpf(a.y, b.y, inverse_lerp(a.x, b.x, tip.x)) - trim * 0.55
				break
		if tip.y > foot.y + 0.01:
			var name := "GableBraceLeft" if corner.x < half else "GableBraceRight"
			add_facade_brace(body, foot, tip, end, beam_width, timber, tile, name)


static func add_gable_window(body: StaticBody3D, opening: Rect2, left: Vector2, crown: Vector2, right: Vector2,
		end: float, gable: Dictionary, plaster: Material, timber: Material, tile: float) -> void:
	var front := StaticBody3D.new()
	front.name = "GableFront"
	front.position.z = end * tile
	body.add_child(front)
	var a := opening.position.x
	var b := opening.end.x
	var top_a := left.lerp(crown, a / crown.x)
	var top_b := right.lerp(crown, (right.x - b) / (right.x - crown.x))
	var depth := WALL_DEPTH_M * 0.5
	add_opening_prism(front, "Left", PackedVector2Array([Vector2.ZERO, Vector2(a, 0), top_a, left]), depth, plaster, tile)
	add_opening_prism(front, "Right", PackedVector2Array([Vector2(b, 0), Vector2(right.x, 0), right, top_b]), depth, plaster, tile)
	add_opening_prism(front, "Head", PackedVector2Array([Vector2(a, opening.end.y), opening.end,
		top_b, crown, top_a]), depth, plaster, tile)
	add_wall_box(front, "SillWall", Vector3(a, 0, -depth), Vector3(b, opening.position.y, depth), plaster, tile)
	var trim := 0.065
	var glass := opening.grow(-trim)
	for x: float in [a, glass.end.x]:
		add_wall_box(front, "FrameJamb", Vector3(x, opening.position.y, -depth), Vector3(x + trim, opening.end.y, depth), timber, tile)
	for y: float in [opening.position.y, glass.end.y]:
		add_wall_box(front, "FrameRail", Vector3(glass.position.x, y, -depth), Vector3(glass.end.x, y + trim, depth), timber, tile)
	var pane := add_wall_box(front, "WindowPane", Vector3(glass.position.x, glass.position.y, -0.025),
		Vector3(glass.end.x, glass.end.y, 0.025), window_glass(gable, tile), tile)
	apply_glass_uv(pane, glass, tile, gable)
	add_opening_grid(front, glass, PackedVector2Array(), 2, timber, tile)


static func add_facade_brace(body: StaticBody3D, start: Vector2, end: Vector2, z: float, width: float,
		material: Material, tile: float, name := "GableBrace") -> void:
	var half_length := start.distance_to(end) * 0.5
	var depth := WALL_DEPTH_M * 0.5 + 0.03
	var beam := add_wall_box(body, name, Vector3(-half_length, -width * 0.5, -depth),
		Vector3(half_length, width * 0.5, depth), material, tile, false)
	var center := (start + end) * 0.5
	beam.position = Vector3(center.x, center.y, z) * tile
	beam.rotation.z = (end - start).angle()


static func roof_bay_rect(size: Vector2, bay: Dictionary) -> Rect2:
	var width := float(bay.width)
	return Rect2(Vector2(size.x * 0.5 + float(bay.offset) - width * 0.5, -float(bay.depth)),
		Vector2(width, size.y + float(bay.depth)))


static func roof_bay_fits(size: Vector2, bay: Dictionary) -> bool:
	var side := int(bay.side)
	var depth := float(bay.depth)
	var width := float(bay.width)
	if side not in [0, 1, 2, 3] or depth < 0.5 or depth > 3.0 or width < 2.5 or width > 20.0:
		return false
	var length := size.y if side >= 2 else size.x
	var center := length * 0.5 + float(bay.offset)
	var half := float(bay.width) * 0.5
	return center - half >= 1.0 and center + half <= length - 1.0


static func roof_outline(size: Vector2, bay: Dictionary, overhang := ROOF_OVERHANG) -> Rect2:
	var outline := Rect2(Vector2.ZERO, size).grow(overhang)
	if bay.is_empty():
		return outline
	var depth := float(bay.depth)
	match int(bay.side):
		0: return Rect2(outline.position - Vector2(0, depth), outline.size + Vector2(0, depth))
		1: return Rect2(outline.position, outline.size + Vector2(0, depth))
		2: return Rect2(outline.position - Vector2(depth, 0), outline.size + Vector2(depth, 0))
		_: return Rect2(outline.position, outline.size + Vector2(depth, 0))


static func roof_border(size: Vector2, bay: Dictionary) -> PackedVector2Array:
	if bay.is_empty():
		var outline := roof_outline(size, bay)
		return PackedVector2Array([outline.position, Vector2(outline.end.x, outline.position.y),
			outline.end, Vector2(outline.position.x, outline.end.y)])
	var side := int(bay.side)
	var frame := Vector2(size.y, size.x) if side >= 2 else size
	var center := roof_bay_rect(frame, bay)
	var near := -ROOF_OVERHANG
	var far := frame.y + ROOF_OVERHANG
	var front := center.position.y - ROOF_OVERHANG
	var points := PackedVector2Array([Vector2(near, near), Vector2(center.position.x, near),
		Vector2(center.position.x, front), Vector2(center.end.x, front), Vector2(center.end.x, near),
		Vector2(frame.x + ROOF_OVERHANG, near), Vector2(frame.x + ROOF_OVERHANG, far), Vector2(near, far)])
	for index in points.size():
		var point := points[index]
		match side:
			1: points[index] = size - point
			2: points[index] = Vector2(point.y, size.y - point.x)
			3: points[index] = Vector2(size.x - point.y, point.x)
	return points


static func add_bay_roof(body: StaticBody3D, size: Vector2, bay: Dictionary, shape: int, height: float,
		slate: Material, fascia: Material, tile_size: float, overhang: float) -> void:
	match int(bay.side):
		1:
			body.rotation.y = PI
			body.position = Vector3(size.x, 0, size.y) * tile_size
		2:
			body.rotation.y = PI * 0.5
			body.position.z = size.y * tile_size
		3:
			body.rotation.y = -PI * 0.5
			body.position.x = size.x * tile_size
	if int(bay.side) >= 2:
		size = Vector2(size.y, size.x)
	var center := roof_bay_rect(size, bay)
	var wing_top := minf(1.5, height * 0.4)
	var left := Rect2(-overhang, -overhang, center.position.x + overhang, size.y + overhang * 2.0)
	var right := Rect2(center.end.x, left.position.y, size.x + overhang - center.end.x, left.size.y)
	for wing: Rect2 in [left, right]:
		var title := "Left" if wing == left else "Right"
		add_wall_box(body, title + "Deck", Vector3(wing.position.x, -0.0625, wing.position.y),
			Vector3(wing.end.x, ROOF_EAVE, wing.end.y), fascia, tile_size)
		add_roof_slopes(body, wing, BuildingLayout.ROOF_HIP, wing_top, slate, tile_size, ROOF_EAVE, title + "Slopes")
	var crown := Rect2(center.position - Vector2(0, overhang), center.size + Vector2(0, overhang * 2.0))
	add_wall_box(body, "BayDeck", Vector3(crown.position.x, wing_top - 0.1, crown.position.y),
		Vector3(crown.end.x, wing_top, crown.end.y), fascia, tile_size)
	add_roof_slopes(body, crown, shape, height, slate, tile_size, wing_top, "BaySlopes")
	var plaster := wall_material(Color("e1c9a2"))
	var edge := WALL_DEPTH_M * 0.5
	var front := center.position.y
	var lo := center.position.x
	var hi := center.end.x
	# Upper abutments receive the wing slopes. The returns below form the projecting storey.
	add_wall_box(body, "LeftAbutment", Vector3(lo, 0, front - edge), Vector3(lo + edge, wing_top, size.y), plaster, tile_size)
	add_wall_box(body, "RightAbutment", Vector3(hi - edge, 0, front - edge), Vector3(hi, wing_top, size.y), plaster, tile_size)
	add_wall_box(body, "BackAbutment", Vector3(lo + edge, 0, size.y - edge), Vector3(hi - edge, wing_top, size.y), plaster, tile_size)
	add_wall_box(body, "FrontAbutment", Vector3(lo + edge, 0, front - edge), Vector3(hi - edge, wing_top, front + edge), plaster, tile_size)
	add_wall_box(body, "LeftReturn", Vector3(lo, -WALL_HEIGHT_M, front + edge), Vector3(lo + edge, 0, edge), plaster, tile_size)
	add_wall_box(body, "RightReturn", Vector3(hi - edge, -WALL_HEIGHT_M, front + edge), Vector3(hi, 0, edge), plaster, tile_size)
	add_wall_box(body, "BayFloor", Vector3(lo - 0.06, -WALL_HEIGHT_M - 0.0625, front - edge - 0.06),
		Vector3(hi + 0.06, -WALL_HEIGHT_M + 0.125, 0), plaster, tile_size)
	add_wall_box(body, "BayBand", Vector3(lo - 0.045, -0.08, front - edge - 0.075),
		Vector3(hi + 0.045, ROOF_EAVE, front - edge + 0.035), plaster, tile_size, false)
	for index in 2:
		var x := lo + 0.4 if index == 0 else hi - 0.4
		add_wall_box(body, "BayCorbel%d" % index, Vector3(x - 0.11, -WALL_HEIGHT_M - 0.52, front * 0.42),
			Vector3(x + 0.11, -WALL_HEIGHT_M, 0), plaster, tile_size, false)
		add_wall_box(body, "BayCorbelCap%d" % index, Vector3(x - 0.15, -WALL_HEIGHT_M - 0.24, front * 0.86),
			Vector3(x + 0.15, -WALL_HEIGHT_M, 0), plaster, tile_size, false)
	var surface := func(point: Vector2) -> Vector3: return Vector3(point.x, 0, point.y) * tile_size
	var window := {"width": clampf(center.size.x * 0.34, 1.25, 2.75), "height": 1.75, "bottom": 0.625,
		"top_shape": TOP_ARCH if shape == ROOF_MANSARD else 0, "grid": 1, "sill": true, "casing": true}
	var window_wall := make_wall(Vector2(center.size.x, 0), Vector2.ZERO, WALL_WINDOW, surface, tile_size, 0.0, false, [], window)
	if window_wall != null:
		var wall := window_wall.get_node("Wall")
		var facade := window_wall.transform
		facade.origin += Vector3(lo, -WALL_HEIGHT_M, front) * tile_size
		for piece: Node3D in wall.get_children():
			wall.remove_child(piece)
			piece.name = "Bay" + str(piece.name)
			piece.transform = facade * piece.transform
			body.add_child(piece, true)
		window_wall.free()


static func add_roof_parapet(body: StaticBody3D, rect: Rect2, height: float, material: Material, tile_size: float) -> void:
	var lo := rect.position
	var hi := rect.end
	var band := 0.16
	add_wall_box(body, "ParapetFront", Vector3(lo.x, 0.125, lo.y), Vector3(hi.x, height, lo.y + band), material, tile_size)
	add_wall_box(body, "ParapetBack", Vector3(lo.x, 0.125, hi.y - band), Vector3(hi.x, height, hi.y), material, tile_size)
	add_wall_box(body, "ParapetLeft", Vector3(lo.x, 0.125, lo.y + band), Vector3(lo.x + band, height, hi.y - band), material, tile_size)
	add_wall_box(body, "ParapetRight", Vector3(hi.x - band, 0.125, lo.y + band), Vector3(hi.x, height, hi.y - band), material, tile_size)


static func roof_ring(rect: Rect2, height: float) -> PackedVector3Array:
	var a := rect.position
	var b := rect.end
	return PackedVector3Array([Vector3(a.x, height, a.y), Vector3(b.x, height, a.y),
		Vector3(b.x, height, b.y), Vector3(a.x, height, b.y)])


static func add_roof_slopes(body: StaticBody3D, rect: Rect2, shape: int, height: float, material: Material, tile_size: float,
		eave: float, title := "Slopes") -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	surface.set_smooth_group(-1)
	var lower := roof_ring(rect, eave)
	if shape == ROOF_MANSARD:
		var shoulder := Rect2(rect.position + rect.size * 0.17, rect.size * 0.66)
		var middle := roof_ring(shoulder, lerpf(eave, height, 0.74))
		add_roof_ring(surface, lower, middle, tile_size)
		lower = middle
		rect = shoulder
	var ridge := rect.get_center()
	var span := rect.size
	if span.x >= span.y:
		var half := span.x * 0.5 if shape == BuildingLayout.ROOF_GABLE else (span.x - span.y) * 0.5
		var left := Vector3(ridge.x - half, height, ridge.y)
		var right := Vector3(ridge.x + half, height, ridge.y)
		add_roof_ring(surface, lower, PackedVector3Array([left, right, right, left]), tile_size)
	else:
		var half := span.y * 0.5 if shape == BuildingLayout.ROOF_GABLE else (span.y - span.x) * 0.5
		var front := Vector3(ridge.x, height, ridge.y - half)
		var back := Vector3(ridge.x, height, ridge.y + half)
		add_roof_ring(surface, lower, PackedVector3Array([front, front, back, back]), tile_size)
	finish_roof_slopes(body, surface, title)


static func finish_roof_slopes(body: StaticBody3D, surface: SurfaceTool, title: String) -> void:
	surface.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = surface.commit()
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.name = title + "Shape"
	collision.shape = visual.mesh.create_trimesh_shape()
	body.add_child(collision)


static func add_roof_ring(surface: SurfaceTool, low: PackedVector3Array, high: PackedVector3Array, tile_size: float) -> void:
	for index in 4:
		var next := (index + 1) % 4
		for triangle: Array in [[low[index], low[next], high[next]], [low[index], high[next], high[index]]]:
			if triangle[1].is_equal_approx(triangle[2]):
				continue
			for vertex: Vector3 in triangle:
				surface.add_vertex(vertex * tile_size)


static func add_roof_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tile: float,
		uv := PackedVector2Array()) -> void:
	var vertices := PackedVector3Array([a, b, c, d])
	for index in [0, 1, 2, 0, 2, 3]:
		if not uv.is_empty():
			surface.set_uv(uv[index] * tile)
		surface.add_vertex(vertices[index] * tile)


static func wall_face_hit(wall: Node3D, ray_origin: Vector3, ray_direction: Vector3, tile_size: float) -> Dictionary:
	var end_x := wall_end(wall)
	if end_x <= 0.0:
		return {}
	var inverse := wall.global_transform.affine_inverse()
	var start := inverse * ray_origin
	var direction := inverse.basis * ray_direction
	if is_zero_approx(direction.z):
		return {}
	var side := -signf(direction.z)
	var face := side * wall_depth(wall) * tile_size * 0.5
	var distance := (face - start.z) / direction.z
	var hit := start + direction * distance
	if distance <= 0.0 or hit.x < 0.0 or hit.x > end_x or hit.y < 0.0 or hit.y > wall_height(wall) * tile_size:
		return {}
	var x := snappedf(hit.x, tile_size * 0.25)
	var half := PILASTER_HALF_WIDTH * tile_size
	var fits := false
	for title in ["Plaster", "PlasterLeft", "PlasterRight"]:
		var panel := wall.get_node_or_null("Wall/" + title) as MeshInstance3D
		if panel != null:
			var limits := panel.get_aabb()
			if x - half >= panel.position.x + limits.position.x and x + half <= panel.position.x + limits.end.x:
				fits = true
				break
	return {"distance": distance, "fits": fits, "wall": wall,
		"point": wall.transform * Vector3(x, 0, face),
		"angle": wall.rotation.y + (PI if side < 0.0 else 0.0)}


static func make_pilaster(point: Vector3, angle: float, tile_size: float) -> Node3D:
	var root := Node3D.new()
	root.name = "PlotPilaster"
	root.position = point
	root.rotation.y = angle
	var detail := Node3D.new()
	detail.name = "Pilaster"
	root.add_child(detail)
	var stone := wall_material(Color("e7d5b5"))
	var half := PILASTER_HALF_WIDTH
	add_wall_box(detail, "Base", Vector3(-half, 0.125, -0.018), Vector3(half, 0.375, 0.24), stone, tile_size, false)
	add_wall_box(detail, "Shaft", Vector3(-0.265, 0.375, -0.018), Vector3(0.265, WALL_HEIGHT_M - 0.375, 0.18), stone, tile_size, false)
	add_wall_box(detail, "Capital", Vector3(-half, WALL_HEIGHT_M - 0.375, -0.018),
		Vector3(half, WALL_HEIGHT_M - 0.125, 0.24), stone, tile_size, false)
	return root


static func make_floor(a: Vector2, b: Vector2, surface: Callable, tile_size: float, floor_y: float) -> Node3D:
	var rect := Rect2(a.min(b), (a - b).abs())
	if minf(rect.size.x, rect.size.y) < 1.0 or maxf(rect.size.x, rect.size.y) > MAX_FENCE_M:
		return null
	var start: Vector3 = surface.call(rect.position)
	var finish: Vector3 = surface.call(rect.end)
	if not start.is_finite() or not finish.is_finite():
		return null
	if not is_finite(floor_y):
		floor_y = start.y
	for point in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.get_center()]:
		var ground: Vector3 = surface.call(point)
		if not ground.is_finite() or ground.y > floor_y + tile_size * 0.125:
			return null
	var size := (finish - start).abs() / tile_size
	return make_rectangular_slab(Vector3(minf(start.x, finish.x), floor_y, minf(start.z, finish.z)),
		Vector2(size.x, size.z), tile_size)


static func make_rectangular_slab(origin: Vector3, size: Vector2, tile: float, bottom := -0.0625,
		top := FLOOR_TOP_M, color := Color("a98764"), margin := 0.0) -> Node3D:
	var floor := Node3D.new()
	floor.name = "PlotFloor"
	floor.position = origin
	var body := StaticBody3D.new()
	body.name = "Slab"
	floor.add_child(body)
	add_wall_box(body, "Floor", Vector3(-margin, bottom, -margin),
		Vector3(size.x + margin, top, size.y + margin), wall_material(color), tile)
	return floor


static func round_profile(center: Vector2, edge: Vector2, half: bool) -> Dictionary:
	var radius := center.distance_to(edge)
	if radius < 1.5 or radius > 12.0:
		return {}
	return {"radius": radius, "angle": (edge - center).angle(), "half": half}


static func chamfer_profile(size: Vector2, cuts: Vector4) -> Dictionary:
	if minf(size.x, size.y) < 2.0 or maxf(size.x, size.y) > MAX_FENCE_M:
		return {}
	if maxf(cuts.x + cuts.y, cuts.z + cuts.w) > size.x - 0.5 \
			or maxf(cuts.y + cuts.z, cuts.w + cuts.x) > size.y - 0.5:
		return {}
	var half := size * 0.5
	var points := PackedVector2Array()
	for point: Vector2 in [Vector2(-half.x + cuts.x, -half.y), Vector2(half.x - cuts.y, -half.y),
			Vector2(half.x, -half.y + cuts.y), Vector2(half.x, half.y - cuts.z),
			Vector2(half.x - cuts.z, half.y), Vector2(-half.x + cuts.w, half.y),
			Vector2(-half.x, half.y - cuts.w), Vector2(-half.x, -half.y + cuts.x)]:
		if points.is_empty() or not points[-1].is_equal_approx(point):
			points.append(point)
	if points[-1].is_equal_approx(points[0]):
		points.resize(points.size() - 1)
	return {"points": points}


static func radial_path(radius: float, start: float, sweep: float) -> PackedVector2Array:
	var steps := maxi(ceili(absf(sweep) / deg_to_rad(6.0)), ceili(absf(sweep) * radius / 0.35))
	var points := PackedVector2Array()
	for index in steps + 1:
		points.append(Vector2.from_angle(start + sweep * index / steps) * radius)
	if is_equal_approx(sweep, TAU):
		points[-1] = points[0]
	return points


static func floor_outline(profile: Dictionary, overhang := 0.0) -> PackedVector2Array:
	if profile.has("points"):
		return profile.points
	var sweep := PI if profile.half else TAU
	var points := radial_path(profile.radius + overhang, profile.angle - sweep * 0.5, sweep)
	if not profile.half:
		points.resize(points.size() - 1)
	return points


static func make_polygon_slab(title: String, outline: PackedVector2Array, low: float, high: float,
		material: Material, top_uv := Callable(), top_regions: Array[Dictionary] = []) -> Node3D:
	var points := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(points): points.reverse()
	var triangles := Geometry2D.triangulate_polygon(points)
	if triangles.is_empty(): return null
	var body := StaticBody3D.new()
	body.name = title
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	surface.set_smooth_group(-1)
	for index in range(0, triangles.size(), 3):
		for face in ([1, -1] if top_regions.is_empty() else [-1]):
			for corner in 3:
				var at := points[triangles[index + (corner if face == 1 else 2 - corner)]]
				surface.set_uv(top_uv.call(at) if face == 1 and top_uv.is_valid() else at)
				surface.add_vertex(Vector3(at.x, high if face == 1 else low, at.y))
	var distance := 0.0
	for index in points.size():
		var a := points[index]
		var b := points[(index + 1) % points.size()]
		var end := distance + a.distance_to(b)
		for vertex: Vector3 in [
				Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, high, b.y),
				Vector3(a.x, low, a.y), Vector3(b.x, high, b.y), Vector3(a.x, high, a.y)]:
			surface.set_uv(Vector2(distance if Vector2(vertex.x, vertex.z) == a else end, vertex.y))
			surface.add_vertex(vertex)
		distance = end
	var mesh := finish_arc_mesh(body, "Surface", surface)
	if not top_regions.is_empty():
		for region in top_regions:
			var top := SurfaceTool.new()
			top.begin(Mesh.PRIMITIVE_TRIANGLES)
			top.set_material(region.material)
			top.set_smooth_group(-1)
			var texcoord: Callable = region.uv
			var emitted := false
			for part: PackedVector2Array in region.parts:
				for index in Geometry2D.triangulate_polygon(part):
					var point := part[index]
					top.set_uv(texcoord.call(point) if texcoord.is_valid() else point)
					top.add_vertex(Vector3(point.x, high, point.y))
					emitted = true
			if emitted:
				top.generate_normals()
				top.commit(mesh.mesh)
	add_arc_collision(body, "SurfaceShape", mesh.mesh)
	return body


static func add_contour_roof_slopes(roof: StaticBody3D, outline: PackedVector2Array, frame: Transform2D,
		eave_y: float, pitch: float, form: int, across_x: bool, material: Material, fascia: Material,
		rise_m := 0.0, cut_m := INF, shared_ridge := false, wall_gable := {}, dormer_at := Vector2.INF) -> bool:
	var plan := ContourRoof.slopes(outline, form, across_x, pitch, rise_m, cut_m, shared_ridge)
	if plan.is_empty(): return false
	pitch = plan.pitch
	var faces: Array[Dictionary] = plan.faces
	var top: Array[PackedVector2Array] = plan.top
	var dormer := {}
	if dormer_at.is_finite():
		dormer = ContourRoof.dormer_layout(faces, dormer_at)
		if dormer.is_empty(): return false
		faces = ContourRoof.cut_dormer(faces, dormer)
	var slopes := SurfaceTool.new()
	slopes.begin(Mesh.PRIMITIVE_TRIANGLES)
	slopes.set_material(material)
	slopes.set_smooth_group(-1)
	var projected_area := 0.0
	for face: Dictionary in faces:
		var points: PackedVector2Array = face.points
		var plane: Vector3 = face.plane
		var uphill := Vector2(plane.x, plane.y)
		var stretch := sqrt(1.0 + uphill.length_squared() * pitch * pitch)
		var forward := uphill.normalized()
		var side := forward.orthogonal()
		for i in range(1, points.size() - 1):
			var area := (points[i] - points[0]).cross(points[i + 1] - points[0])
			if area <= ContourRoof.AREA_EPSILON: continue
			projected_area += area
			for at: Vector2 in [points[0], points[i], points[i + 1]]:
				slopes.set_uv(Vector2(at.dot(side), at.dot(forward) * stretch))
				slopes.add_vertex(_contour_roof_vertex(frame, at, eave_y + maxf(0.0, ContourRoof.height(plane, at)) * pitch))
	var platform := SurfaceTool.new()
	if not top.is_empty():
		platform.begin(Mesh.PRIMITIVE_TRIANGLES)
		platform.set_material(fascia)
		platform.set_smooth_group(-1)
		for section in top:
			for i in range(1, section.size() - 1):
				var area := (section[i] - section[0]).cross(section[i + 1] - section[0])
				if area <= ContourRoof.AREA_EPSILON: continue
				projected_area += area
				for at: Vector2 in [section[0], section[i], section[i + 1]]:
					platform.set_uv(at)
					platform.add_vertex(_contour_roof_vertex(frame, at, eave_y + cut_m))
	var area := 0.0
	for i in outline.size(): area += outline[i].cross(outline[(i + 1) % outline.size()])
	var expected := absf(area) - (0.0 if dormer.is_empty() else 2.0 * ContourRoof.DORMER_SIZE.x * ContourRoof.DORMER_SIZE.y)
	if projected_area <= ContourRoof.AREA_EPSILON or absf(projected_area - expected) > maxf(0.005, absf(area) * 0.0001):
		return false
	var mesh := finish_arc_mesh(roof, "Slopes", slopes)
	add_arc_collision(roof, "SlopesShape", mesh.mesh)
	var faces_under := mesh.mesh.get_faces() if form == ContourRoof.GABLE else PackedVector3Array()
	if not top.is_empty():
		var deck := finish_arc_mesh(roof, "TopDeck", platform)
		add_arc_collision(roof, "TopDeckShape", deck.mesh)
		if form == ContourRoof.GABLE: faces_under.append_array(deck.mesh.get_faces())
	if form == ContourRoof.GABLE:
		_add_gable_cover_edges(roof, outline, frame, faces_under, plan.gable, eave_y, pitch, cut_m, fascia)
		var gable := {"outline": outline, "base": eave_y, "trim": false}.merged(wall_gable, true)
		_add_wall_gables_under_roof(roof, frame, plan.gable, eave_y, pitch, cut_m, fascia, gable)
	if not dormer.is_empty():
		var size := ContourRoof.DORMER_SIZE
		var front: Vector2 = dormer.center - dormer.uphill * size.y * 0.5
		var gradient := Vector2(dormer.plane.x, dormer.plane.y).length() * pitch
		var center := _contour_roof_vertex(frame, front, eave_y + ContourRoof.height(dormer.plane, front) * pitch)
		var downhill := frame.basis_xform(-dormer.uphill)
		_add_dormer_shell(roof, center, atan2(downhill.x, downhill.y), size.x, size.y,
			maxf(0.84, gradient * size.y + 0.12), wall_gable, 1.0, material, fascia)
	return true


static func _add_gable_cover_edges(roof: StaticBody3D, outline: PackedVector2Array, frame: Transform2D,
		faces: PackedVector3Array, planes: PackedVector3Array, eave_y: float, pitch: float,
		cut_m: float, fascia: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(fascia)
	surface.set_smooth_group(-1)
	var thickness := Vector3.UP * GABLE_COVER_DEPTH_M
	for i in range(0, faces.size(), 3):
		for corner in [2, 1, 0]: surface.add_vertex(faces[i + corner] - thickness)
	var boundary := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(boundary): boundary.reverse()
	var limits := PackedVector3Array([planes[0] - planes[1]])
	if is_finite(cut_m):
		for plane in planes: limits.append(plane - Vector3(0, 0, cut_m / pitch))
	for i in boundary.size():
		var a := boundary[i]
		var b := boundary[(i + 1) % boundary.size()]
		var previous := Vector3.INF
		for t in _roof_edge_stations(a, b, limits):
			var point := a.lerp(b, t)
			var slope := minf(ContourRoof.height(planes[0], point), ContourRoof.height(planes[1], point))
			var at := _contour_roof_vertex(frame, point, eave_y + clampf(slope * pitch, 0.0, cut_m))
			if previous.is_finite(): add_arc_quad(surface, previous - thickness, at - thickness, at, previous)
			previous = at
	finish_arc_mesh(roof, "EaveFascia", surface)


static func _roof_edge_stations(a: Vector2, b: Vector2, limits: PackedVector3Array,
		middle := false) -> PackedFloat32Array:
	var sections := PackedFloat32Array([0.0, 1.0])
	if middle: sections.append(0.5)
	for limit in limits:
		var near := ContourRoof.height(limit, a)
		var far := ContourRoof.height(limit, b)
		if near * far < 0.0: sections.append(near / (near - far))
	sections.sort()
	for i in range(sections.size() - 1, 0, -1):
		if absf(sections[i] - sections[i - 1]) < 0.00001: sections.remove_at(i)
	return sections


static func _add_wall_gables_under_roof(roof: StaticBody3D, frame: Transform2D, planes: PackedVector3Array,
		eave_y: float, pitch: float, cut_m: float, fallback: Material, settings: Dictionary) -> void:
	var outline: PackedVector2Array = settings.outline.duplicate()
	if not Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	var base: float = settings.base
	var plaster := wall_finish(settings.get("gable_color", settings.wall), settings.finish, 1.0) if settings.has("wall") else fallback
	var timber := wall_material(settings.get("timber", Color.WHITE)) if settings.trim else null
	var limits := PackedVector3Array([planes[0] - planes[1]])
	if is_finite(cut_m):
		for plane in planes: limits.append(plane - Vector3(0, 0, cut_m / pitch))
	var downhill := Vector2(planes[0].x, planes[0].y)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var span := a.distance_to(b)
		if span < 0.001: continue
		var along := (b - a) / span
		var top := PackedVector2Array()
		for t in _roof_edge_stations(a, b, limits, true):
			if not top.is_empty() and absf(top[-1].x - t * span) < 0.001: continue
			var at := a.lerp(b, t)
			var slope := minf(ContourRoof.height(planes[0], at), ContourRoof.height(planes[1], at))
			var rise := clampf(slope * pitch, 0.0, cut_m)
			# Leave timber on the end wall, with room for the eave above wall runs parallel to it.
			var clearance := absf(downhill.dot(along.orthogonal())) * WALL_DEPTH_M * 0.5 * pitch
			top.append(Vector2(t * span, maxf(0.0, eave_y - base + rise - clearance - GABLE_ROOF_CLEARANCE_M)))
		var profile := PackedVector2Array([Vector2.ZERO, Vector2(span, 0.0)])
		for n in range(top.size() - 1, -1, -1):
			if top[n].y > 0.0001: profile.append(top[n])
		if profile.size() < 3: continue
		var section := StaticBody3D.new()
		section.name = "GableWall%d" % (i + 1)
		var origin := _contour_roof_vertex(frame, a, base)
		var axis := origin.direction_to(_contour_roof_vertex(frame, b, base))
		section.transform = Transform3D(Basis(axis, Vector3.UP, axis.cross(Vector3.UP)), origin)
		if add_opening_prism(section, "Gable", profile, WALL_DEPTH_M * 0.5, plaster, 1.0) == null:
			section.free()
			continue
		roof.add_child(section)
		if not settings.trim: continue
		var trim := GABLE_TRIM_WIDTH
		if span < 0.8 or absf(along.dot(downhill)) < 0.15:
			var outset := FACADE_TRIM_OUTSET
			add_wall_box(section, "EaveTie", Vector3(-outset, -trim, -outset),
				Vector3(span + outset, 0, outset), timber, 1.0, false)
			continue
		var post := Vector2(span * 0.5, 0.0)
		for t in top:
			if absf(t.x - post.x) < 0.001: post.y = maxf(trim, t.y - trim)
		var beam_top := top.duplicate()
		for n in beam_top.size(): beam_top[n].y = maxf(trim, beam_top[n].y - 0.025)
		_add_gable_frame(section, "Gable", 0.0, timber, 1.0, {
			"top": beam_top, "span": span, "trim": trim, "outset": FACADE_TRIM_OUTSET, "tie_bottom": -trim, "tie": 0.0,
			"center": post.x, "rise": post.y - minf(top[0].y, top[-1].y), "post": post, "follow_top": true,
			"corners": [beam_top[0] - Vector2(0, trim), beam_top[-1] - Vector2(0, trim)],
			"braces": settings.get("braces", false) and post.y > 0.45})


static func _contour_roof_vertex(frame: Transform2D, at: Vector2, height: float) -> Vector3:
	var point := frame * at
	return Vector3(point.x, height, point.y)


static func make_contour_floor(center: Vector2, profile: Dictionary, surface: Callable, tile: float, floor_y: float) -> Node3D:
	var ground: Vector3 = surface.call(center)
	if not ground.is_finite():
		return null
	if not is_finite(floor_y):
		floor_y = ground.y
	var points := floor_outline(profile)
	for index in points.size():
		for offset in [points[index], points[index] * 0.5]:
			var sample: Vector3 = surface.call(center + offset)
			if not sample.is_finite() or sample.y > floor_y + 0.125 * tile:
				return null
	var floor := Node3D.new()
	floor.name = "PlotChamferFloor" if profile.has("points") else "PlotRoundFloor"
	floor.position = Vector3(ground.x, floor_y, ground.z)
	floor.set_meta(CONTOUR_FLOOR_META, profile)
	var body := StaticBody3D.new()
	body.name = "Slab"
	floor.add_child(body)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(wall_finish(Color("c3b395"), 1, tile))
	var bottom := Vector3.DOWN * tile * 0.0625
	var top := Vector3.UP * tile * FLOOR_TOP_M
	for index in points.size():
		var a := flat_vertex(points[index], tile)
		var b := flat_vertex(points[(index + 1) % points.size()], tile)
		mesh.set_smooth_group(0)
		add_arc_quad(mesh, a + bottom, b + bottom, b + top, a + top)
		# The closing diameter goes through the fan origin.
		if not profile.get("half", false) or index < points.size() - 1:
			mesh.set_smooth_group(-1)
			for vertex in [top, a + top, b + top, bottom, b + bottom, a + bottom]:
				mesh.add_vertex(vertex)
	var visual := finish_arc_mesh(body, "Floor", mesh)
	add_arc_collision(body, "FloorShape", visual.mesh)
	return floor


static func flat_vertex(point: Vector2, tile: float) -> Vector3:
	return Vector3(point.x, 0, point.y) * tile


static func contour_floor_span(profile: Dictionary, first: Vector2, last: Vector2) -> Vector2:
	var points := floor_outline(profile)
	var span := Vector2(0, 1)
	for index in points.size():
		var origin := points[index]
		var side := origin.direction_to(points[(index + 1) % points.size()])
		var a := side.cross(first - origin) + 0.001
		var b := side.cross(last - origin) + 0.001
		if a < 0 and b < 0:
			return Vector2(1, 0)
		if a < 0:
			span.x = maxf(span.x, a / (a - b))
		elif b < 0:
			span.y = minf(span.y, a / (a - b))
	return span


static func round_roof_offset(profile: Dictionary) -> Vector2:
	return -Vector2.from_angle(profile.angle) * 0.25 if profile.get("half", false) else Vector2.ZERO


static func contour_roof_outline(profile: Dictionary) -> PackedVector2Array:
	if profile.has("points"):
		var outline := Geometry2D.offset_polygon(profile.points, ROOF_OVERHANG, Geometry2D.JOIN_MITER)[0]
		if (outline[1] - outline[0]).cross(outline[2] - outline[1]) < 0.0:
			outline.reverse()
		return outline
	var offset := round_roof_offset(profile)
	var rim := floor_outline(profile, ROOF_OVERHANG + offset.length())
	for index in rim.size():
		rim[index] += offset
	return rim


static func make_contour_roof(profile: Dictionary, height: float, color: Color, tile: float) -> Node3D:
	var root := Node3D.new()
	var chamfered := profile.has("points")
	var half: bool = profile.get("half", false)
	root.name = "PlotChamferRoof" if chamfered else "PlotRoundRoof"
	# Retain the serialized profile key used by the first contour roofs.
	root.set_meta(ROOF_META, {"round": profile, "shape": BuildingLayout.ROOF_HIP, "height": height, "color": color, "bay": {}})
	var body := StaticBody3D.new()
	body.name = "Roof"
	root.add_child(body)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(wall_finish(color, 1, tile))
	var rim := contour_roof_outline(profile)
	var center := flat_vertex(round_roof_offset(profile), tile)
	var eave := Vector3.UP * tile * ROOF_EAVE
	var apex := center + Vector3.UP * tile * height
	for index in rim.size():
		var a := flat_vertex(rim[index], tile)
		var b := flat_vertex(rim[(index + 1) % rim.size()], tile)
		mesh.set_smooth_group(-1 if chamfered or (half and index == rim.size() - 1) else 0)
		for vertex in [a + eave, b + eave, apex]:
			mesh.add_vertex(vertex)
		mesh.set_smooth_group(-1)
		add_arc_quad(mesh, a, b, b + eave, a + eave)
		if not half or index < rim.size() - 1:
			for vertex in [center, b, a]:
				mesh.add_vertex(vertex)
	var visual := finish_arc_mesh(body, "ContourSlopes" if chamfered else "RoundSlopes", mesh)
	add_arc_collision(body, "RoundRoofShape", visual.mesh)
	return root


static func round_rail_path(profile: Dictionary, entrance: Vector2, style: int) -> PackedVector2Array:
	var width := 0.10 if style == RAIL_METAL else (0.22 if style == RAIL_STONE else CRENEL_WIDTH_M)
	var radius: float = profile.radius - width * 0.5 - 0.02
	var gap := asin(0.75 / radius)
	return radial_path(radius, entrance.angle() + gap, TAU - 2.0 * gap)


static func make_round_railing(profile: Dictionary, entrance: Vector2, tile: float, style: int) -> Node3D:
	var root := Node3D.new()
	root.name = "PlotRoundRailing"
	var width := 0.10 if style == RAIL_METAL else (0.22 if style == RAIL_STONE else CRENEL_WIDTH_M)
	var path := round_rail_path(profile, entrance, style)
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for point in path:
		var offset := point.normalized() * width * 0.5
		outer.append(flat_vertex(point + offset, tile))
		inner.append(flat_vertex(point - offset, tile))
	var deck := FLOOR_TOP_M * tile
	if style == RAIL_CRENEL:
		add_parapet_runs(root, [[outer, inner]], deck, tile)
		return root
	var body := StaticBody3D.new()
	body.name = "Railing"
	root.add_child(body)
	var guard := SurfaceTool.new()
	guard.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := deck + GUARD_HEIGHT_M * tile
	add_arc_strip(guard, outer, inner, deck, top)
	if style == RAIL_STONE:
		guard.set_material(wall_material(Color("c8ae8d")))
		var stone := finish_arc_mesh(body, "StoneBorder", guard)
		add_arc_collision(body, "RailingShape", stone.mesh)
		return root
	add_arc_collision(body, "RailingShape", guard.commit())
	var bars := SurfaceTool.new()
	bars.begin(Mesh.PRIMITIVE_TRIANGLES)
	bars.set_material(wall_material(Color("455956")))
	add_arc_strip(bars, outer, inner, top - 0.07 * tile, top)
	add_arc_strip(bars, outer, inner, deck + 0.12 * tile, deck + 0.18 * tile)
	var intervals := ceili(float(path.size() - 1) * 1.25)
	for index in intervals + 1:
		var at := float(index) / intervals * (path.size() - 1)
		var start := clampf(at - 0.075, 0.0, path.size() - 1.0)
		var end := clampf(at + 0.075, 0.0, path.size() - 1.0)
		add_arc_strip(bars, arc_slice(outer, start, end), arc_slice(inner, start, end), deck, top - 0.07 * tile)
	finish_arc_mesh(body, "Railings", bars)
	return root


static func tower_faces(piece: Node3D) -> PackedVector2Array:
	var floor := piece.get_node("Slab/Floor") as MeshInstance3D
	var size := floor.get_aabb().size
	return PackedVector2Array([Vector2.ZERO, Vector2(0, size.z), Vector2(size.x, size.z), Vector2(size.x, 0)])


static func add_tower_ports(piece: Node3D, ports: int, tile: float, width := ARC_WALK_WIDTH_M) -> bool:
	var corners := tower_faces(piece)
	if minf(corners[2].x, corners[2].y) < (width + 1.0) * tile:
		return false
	piece.name = "PlotTowerDeck"
	piece.set_meta(TOWER_PORTS_META, ports)
	piece.set_meta(WALK_WIDTH_META, width)
	var runs := []
	var rail := CRENEL_WIDTH_M * tile
	var half_opening := (width * 0.5 - CRENEL_WIDTH_M) * tile
	for side in 4:
		var a := corners[side]
		var b := corners[(side + 1) % 4]
		var tangent := a.direction_to(b)
		var inward := Vector2(tangent.y, -tangent.x) * rail
		var inner_a := a + inward + tangent * rail
		var inner_b := b + inward - tangent * rail
		if ports & (1 << side):
			var center := (a + b) * 0.5
			var first := center - tangent * half_opening
			var last := center + tangent * half_opening
			runs.append(parapet_run(a, first, inner_a, first + inward))
			runs.append(parapet_run(last, b, last + inward, inner_b))
		else:
			runs.append(parapet_run(a, b, inner_a, inner_b))
	add_parapet_runs(piece, runs, FLOOR_TOP_M * tile, tile)
	return true


static func make_fortress_tower(a: Vector2, b: Vector2, surface: Callable, tile: float, base: float, height: float,
		depth: float, width: float, ports: int, color: Color, finish: int) -> Node3D:
	var rect := Rect2(a.min(b), (a - b).abs())
	if minf(rect.size.x, rect.size.y) < maxf(width + 1.0, depth * 2.0 + 1.0):
		return null
	if not is_finite(base):
		var ground: Vector3 = surface.call(rect.position)
		base = ground.y
	if not is_finite(base):
		return null
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for side in 4:
		var start := corners[side]
		var end := corners[(side + 1) % 4]
		var steps := ceili(start.distance_to(end))
		for index in steps + 1:
			var ground: Vector3 = surface.call(start.lerp(end, float(index) / steps))
			if not ground.is_finite() or absf(ground.y - base) > 0.125 * tile:
				return null
	var tower := make_floor(a, b, surface, tile, base + height * tile)
	if tower == null:
		return null
	add_tower_ports(tower, ports, tile, width)
	tower.set_meta(TOWER_HEIGHT_META, height)
	tower.set_meta(WALL_DEPTH_META, depth)
	var body := StaticBody3D.new()
	body.name = "TowerWalls"
	tower.add_child(body)
	var stone := wall_finish(color, finish, tile)
	var x := rect.size.x
	var z := rect.size.y
	add_wall_box(body, "North", Vector3(0, -height, 0), Vector3(x, 0, depth), stone, tile)
	add_wall_box(body, "South", Vector3(0, -height, z - depth), Vector3(x, 0, z), stone, tile)
	add_wall_box(body, "West", Vector3(0, -height, depth), Vector3(depth, 0, z - depth), stone, tile)
	add_wall_box(body, "East", Vector3(x - depth, -height, depth), Vector3(x, 0, z - depth), stone, tile)
	return tower


static func parapet_run(a: Vector2, b: Vector2, inner_a: Vector2, inner_b: Vector2) -> Array:
	return [PackedVector3Array([Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)]),
		PackedVector3Array([Vector3(inner_a.x, 0, inner_a.y), Vector3(inner_b.x, 0, inner_b.y)])]


static func straight_wall_ends(span: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3(span, 0, 0), Vector3.LEFT])


static func wall_ends(wall: Node3D) -> PackedVector3Array:
	var ends: PackedVector3Array = wall.get_meta(ARC_ENDS_META, PackedVector3Array())
	if ends.size() == 4:
		return ends
	var span := wall_end(wall)
	return straight_wall_ends(span) if span > 0.0 else PackedVector3Array()


static func add_wall_joins(wall: Node3D, body: StaticBody3D, ends: PackedVector3Array, neighbors: Array[Node3D], material: Material, tile_size: float) -> void:
	var inverse := wall.transform.affine_inverse()
	var half := wall_depth(wall) * tile_size * 0.5
	for endpoint in [0, 2]:
		var center := ends[endpoint]
		var direction := Vector2(ends[endpoint + 1].x, ends[endpoint + 1].z)
		for other in neighbors:
			var other_ends := wall_ends(other)
			if other_ends.is_empty():
				continue
			var other_half := wall_depth(other) * tile_size * 0.5
			var frame := inverse * other.transform
			for junction in [0, 2]:
				if (frame * other_ends[junction]).distance_to(center) >= tile_size * 0.0001:
					continue
				var delta := frame.basis * other_ends[junction + 1]
				var other_direction := Vector2(delta.x, delta.z).normalized()
				if absf(direction.cross(other_direction)) < 0.001:
					continue
				var a := direction.orthogonal()
				var b := other_direction.orthogonal()
				a *= -half if a.dot(other_direction) > 0 else half
				b *= -other_half if b.dot(direction) > 0 else other_half
				add_corner(body, center, a, b, wall_height(wall) * tile_size, material)


static func wall_end(wall: Node3D) -> float:
	var last := wall.get_node_or_null("Wall/PlasterRight") as MeshInstance3D
	if last == null:
		last = wall.get_node_or_null("Wall/Plaster") as MeshInstance3D
	return last.position.x + last.get_aabb().end.x if last != null and last.mesh != null else 0.0


static func add_corner(body: StaticBody3D, center: Vector3, a: Vector2, b: Vector2, height: float, material: Material) -> void:
	var polygon := PackedVector2Array([Vector2.ZERO,a])
	var miter: Variant = Geometry2D.line_intersects_line(a,a.orthogonal(),b,b.orthogonal())
	# Limit spikes where nearly parallel walls meet; ordinary corners keep flat faces.
	if miter is Vector2 and miter.length() <= maxf(a.length(),b.length())*4.0:
		polygon.append(miter)
	polygon.append(b)
	# Unequal wall depths can reverse the raw point order at an oblique junction.
	# Keep a convex filler and its endpoint so mesh and physics use the same volume.
	polygon = Geometry2D.convex_hull(polygon)
	polygon.remove_at(polygon.size()-1)
	while polygon[0]!=Vector2.ZERO:
		var first := polygon[0]
		polygon.remove_at(0)
		polygon.append(first)
	add_convex_prism(body, polygon, center, height, material, "Corner")


static func add_convex_prism(body: StaticBody3D, polygon: PackedVector2Array, center: Vector3,
		height: float, material: Material, part_name: String) -> void:
	var low := PackedVector3Array()
	for point in polygon: low.append(center+Vector3(point.x,0,point.y))
	var top := PackedVector3Array()
	for vertex in low:
		top.append(vertex + Vector3.UP * height)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	surface.set_smooth_group(-1)
	for i in range(1,low.size()-1):
		for point in [low[0],low[i+1],low[i],top[0],top[i],top[i+1]]: surface.add_vertex(point)
	for i in low.size():
		var next := (i + 1) % low.size()
		for point in [low[i], low[next], top[next], low[i], top[next], top[i]]:
			surface.add_vertex(point)
	surface.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = part_name
	visual.mesh = surface.commit()
	body.add_child(visual, true)
	var hull := ConvexPolygonShape3D.new()
	hull.points = low + top
	var collision := CollisionShape3D.new()
	collision.name = part_name + "Shape"
	collision.shape = hull
	body.add_child(collision, true)


static func wall_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material


static func wall_finish(color: Color, finish_id: int, tile_size: float) -> StandardMaterial3D:
	var material := wall_material(color)
	if finish_id > 0 and finish_id < WALL_FINISHES.size():
		var finish: Dictionary = WALL_FINISHES[finish_id]
		material.albedo_texture = load(finish.texture) as Texture2D
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_triplanar_sharpness = 8.0
		material.uv1_scale = Vector3.ONE / (tile_size * float(finish.repeat_m))
	return material


static func wall_finish_id(material: StandardMaterial3D) -> int:
	if material.albedo_texture != null:
		var path := material.albedo_texture.resource_path
		for index in range(1, WALL_FINISHES.size()):
			if WALL_FINISHES[index].texture == path:
				return index
	return 0


static func add_wall_box(body: Node3D, title: String, lo: Vector3, hi: Vector3, material: Material, scale_m: float, collidable := true) -> MeshInstance3D:
	var size := (hi - lo) * scale_m
	var center := (lo + hi) * (scale_m * 0.5)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = mesh
	visual.position = center
	body.add_child(visual)
	if not collidable:
		return visual
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = title + "Shape"
	collision.shape = shape
	collision.position = center
	body.add_child(collision)
	return visual


static func snapshot(map: Node) -> Dictionary:
	var result := {}
	var props := map.get_node_or_null("Props") if is_instance_valid(map) else null
	if props != null:
		for node in props.get_children():
			if node is Node3D and (node.has_meta(META) or node.has_meta(STREET_BRIDGE_META) or node.has_meta(SURFACE_ROAD_META)):
				result[node] = node.transform
	return result


static func restore(map: Node, scene: Node, baseline: Dictionary) -> void:
	var props := map.get_node_or_null("Props") if is_instance_valid(map) else null
	if props == null:
		return
	for node in snapshot(map):
		if not baseline.has(node):
			props.remove_child(node)
	for node in baseline:
		if not is_instance_valid(node):
			continue
		if node.get_parent() == null:
			attach(scene, props, node)
		if node.get_parent() == props:
			node.transform = baseline[node]


static func attach(scene: Node, parent: Node, node: Node3D) -> void:
	if node is EmberVoxelProp:
		EmberSceneAuthoring.attach_model_instance(scene, parent, node)
	else:
		parent.add_child(node, true)
		var pending: Array[Node] = [node]
		while not pending.is_empty():
			var part: Node = pending.pop_back()
			part.owner = scene
			if part.scene_file_path.is_empty():
				pending.append_array(part.get_children())
