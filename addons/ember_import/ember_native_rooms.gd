@tool
extends RefCounted
## A room plan lives on the authored scene branch. All geometry uses metres.

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const Layout = preload("res://addons/ember_import/ember_building_layout.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const PavingMesh = preload("res://scripts/ember_paving_mesh.gd")
const FLOOR_FINISH_THICKNESS := 0.002
const TEMPLATE := "res://scenes/ember_workshop_quarry_rooms.tscn"
const SOURCE_META := &"_ember_room_house"
const ENTRY := &"ДверьВИнтерьер"
const RETURN := &"ВозвратНаКрыльцо"
const MAP_META := &"_ember_room_editor"
const TEMPLATE_META := &"_ember_room_template"
const PLAN_META := &"_ember_room_plan"
const NAME := &"Комнаты"
const SHELL_META := &"_ember_shared_house_outline"
const SHELL_ENTRY_META := &"_ember_shared_house_entry"
const SHELL_HEIGHT_META := &"_ember_shared_house_height"
const SHELL_FLOORS_META := &"_ember_shared_house_floors"
const SHELL_STOREYS_META := &"_ember_shared_house_storeys"
const HEIGHT := 2.8
const TABLE_VARIANT := 2
const BED_VARIANT := 3
const COUNTER_VARIANT := 4
const CHAIR_VARIANT := 5
const SIDE_TABLE_VARIANT := 6
const WARDROBE_VARIANT := 7
const SIDEBOARD_VARIANT := 8
const HEARTH_VARIANT := 9
const FIREWOOD_VARIANT := 10
const STOOL_VARIANT := 11
const BASKET_VARIANT := 12
const DRESSER_VARIANT := 13
const LARGE_TABLE_VARIANT := 14
const RUG_VARIANT := 15
const HOOKS_VARIANT := 1
const CUPBOARD_VARIANT := 2
const FLUES := &"ДымоходыОтПечей"
const FLUE_HALF := Vector2(0.21, 0.21)
const TABLE_SIZE := Vector3(1.60, 0.78, 0.90)
const WARDROBE_SIZE := Vector3(1.18, 1.94, 0.52)
const SIDEBOARD_SIZE := Vector3(1.46, 0.96, 0.48)
const SIDE_TABLE_SIZE := Vector3(0.58, 0.62, 0.48)
const CHEST_SIZE := Vector3(0.80, 0.47, 0.48)
const BED_SIZE := Vector3(1.42, 0.85, 2.06)
const COUNTER_SIZE := Vector3(1.65, 0.90, 0.62)
const CHAIR_SIZE := Vector3(0.48, 0.86, 0.50)
const PLATE_SIZE := Vector3(0.23, 0.035, 0.23)
const SHELF_SIZE := Vector3(0.72, 0.24, 0.22)
const SURFACE_GRID := 0.10
const WALL_GRID := 0.10
const STAIR_ITEM_MARGIN := 0.05
const FLOOR_THICKNESS_M := 0.15
const STOREY_HEIGHT := HEIGHT + FLOOR_THICKNESS_M
const STAIR_META := &"_ember_room_stair"
const BASEMENT_META := &"_ember_room_basement"
const BASEMENT := -1
const HATCH_META := &"_ember_basement_hatch"
const BASEMENT_EXIT_KEY := "basement_exit"
const BASEMENT_MAX_DEPTH := 4.0
const STAIR_GUARD := &"ОграждениеПроёма"
const STAIR_GUARD_EDGES := ["Слева по подъёму", "Справа по подъёму", "У нижнего края"]
const STAIR_GUARD_STYLES := ["Дерево", "Металл", "Камень"]
const StairFlight = preload("res://scripts/ember_stair_flight.gd")
const TowerStair = preload("res://addons/ember_import/ember_tower_stair.gd")
const BasementView = preload("res://scripts/ember_basement_view.gd")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const PORTAL_WIDTH := 1.2
const FLOOR_COLORS := [Color("9b7757"), Color("797e77")]
const CEILING_COLORS := [Color("eadfc5"), Color("c5bdab")]
const FLOOR_MATERIALS := [3, 11, 12]
const CEILING_MATERIALS := [4, 10, 3]
const COVER_REPEAT_MIN := 0.10
const COVER_REPEAT_MAX := 12.0

static func create_interior(map_id: String, source: String, house_id: String, landing: String) -> Dictionary:
	var path := EmberMapTransition.scene_path(map_id)
	var house_key := source + "/" + house_id
	if ResourceLoader.exists(path):
		var existing := load(path) as PackedScene
		var root := existing.instantiate() if existing != null else null
		var matches: bool = root != null and root.get_meta(SOURCE_META, "") == house_key
		if root != null: root.free()
		return {"path": path} if matches else {"error": "Имя сцены интерьера уже занято."}
	var template := load(TEMPLATE) as PackedScene
	var root := template.instantiate() as Node3D
	root.name = "ИнтерьерДома"
	root.set("map_id", map_id)
	root.set("starting_controlled_hero", "")
	root.set_meta(SOURCE_META, house_key)
	var map := root.get_node("Map") as EmberMapLoader
	map.map_id = map_id
	var entry := map.get_node("Regions/Entry") as EmberRegion
	entry.map_id = map_id
	var exit := map.get_node("Props/Exit/Interact") as EmberInteract
	exit.target_map_id = source
	exit.target_region_id = landing
	exit.door_prompt = "На улицу"
	var packed := PackedScene.new()
	var error := packed.pack(root)
	root.free()
	if error == OK: error = ResourceSaver.save(packed, path)
	if error != OK: return {"error": "Не удалось сохранить интерьер. Код Godot %d." % error}
	return {"path": path}


static func house_door(threshold: Transform3D, map_id: String) -> EmberInteract:
	var door := EmberInteract.new()
	door.name = ENTRY
	door.target_map_id = map_id
	door.target_region_id = "entry"
	door.door_prompt = "В дом"
	door.transform = threshold.translated_local(Vector3(0.0, 0.76, 0.25))
	door.collision_layer = 4
	door.collision_mask = 0
	door.monitoring = false
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var volume := SphereShape3D.new()
	volume.radius = 0.58
	collision.shape = volume
	door.add_child(collision)
	return door


static func house_landing(threshold: Transform3D, source: String, id: String) -> EmberRegion:
	var landing := EmberRegion.new()
	landing.name = RETURN
	landing.region_id = id
	landing.map_id = source
	landing.kind = "return"
	landing.transform = threshold.translated_local(Vector3(0.0, 0.0, 0.52))
	landing.collision_layer = 0
	landing.collision_mask = 0
	landing.monitoring = false
	return landing


static func add_balcony_transition(root: Node3D, frame: Transform3D, link: Dictionary, inside: bool) -> void:
	add_exit_transition(root, frame, link, inside, "На балкон" if inside else "В комнату", "ПереходНаБалкон", "ТочкаБалкона")


static func add_exit_transition(root: Node3D, frame: Transform3D, link: Dictionary, inside: bool,
		prompt: String, door_name: String, landing_name: String) -> void:
	var id: String = link.id
	var door := house_door(frame, link.outside if inside else link.inside)
	door.name = door_name
	door.door_prompt = prompt
	door.target_region_id = id + ("_outside" if inside else "_inside")
	door.require_target_region = true
	root.add_child(door)
	var landing := house_landing(frame, link.inside if inside else link.outside, id + ("_inside" if inside else "_outside"))
	landing.name = landing_name
	root.add_child(landing)


static func find_map(root: Node) -> EmberMapLoader:
	if root == null: return null
	var map := root as EmberMapLoader
	if map == null: map = root.get_node_or_null("Map") as EmberMapLoader
	return map if map != null and map.get_meta(MAP_META, false) and map.has_node("Props") else null


static func read(props: Node3D) -> Array:
	var branch := props.get_node_or_null(NodePath(NAME))
	return branch.get_meta(PLAN_META, []).duplicate(true) if branch != null else []


static func pack_template(room: Dictionary, title: String) -> Resource:
	if room.is_empty() or is_platform(room): return null
	var points := outline(room)
	var origin := bounds(points).position
	var contents := {"points": points, "floor": room.floor, "ceiling": room.ceiling, "items": room.items.duplicate(true)}
	if room.has("height_m"): contents.height_m = room.height_m
	for key in [covering_key("floor"), covering_key("ceiling"), &"wall_items", &"wall_finishes"]:
		if room.has(key): contents[key] = room[key].duplicate(true)
	contents.floor_origin = room.get("floor_origin", origin)
	_shift_template(contents, -origin)
	var recipe := Resource.new()
	recipe.resource_name = title
	recipe.set_meta(TEMPLATE_META, contents)
	return recipe


static func _shift_template(room: Dictionary, offset: Vector2) -> void:
	var points: PackedVector2Array = room.points
	for i in points.size(): points[i] += offset
	room.points = points
	room.floor_origin += offset
	for attachment: Dictionary in room.get("wall_items", []):
		attachment.wall_at += offset
	for finish: Dictionary in room.get("wall_finishes", []):
		finish.a += offset
		finish.b += offset


static func template_plan(rooms: Array, recipe: Resource, at: Vector2, level: int, owner: int) -> Dictionary:
	var saved: Dictionary = recipe.get_meta(TEMPLATE_META, {})
	if not saved.has("points") or saved.points.size() < 3:
		return {"error": "В шаблоне отсутствует контур комнаты."}
	var target := {} if owner < 0 else rooms[owner] as Dictionary
	var origin := at if target.is_empty() else bounds(outline(target)).position
	var portable := saved.duplicate(true)
	_shift_template(portable, origin)
	var points: PackedVector2Array = portable.points
	var shape := {"outline": points}
	if not target.is_empty():
		if is_platform(target) or not target.items.is_empty() or not target.get("wall_items", []).is_empty():
			return shape.merged({"error": "Для шаблона нужна пустая комната."})
		var actual := outline(target)
		if not Geometry2D.clip_polygons(actual, points).is_empty() or not Geometry2D.clip_polygons(points, actual).is_empty():
			return shape.merged({"error": "Контур пустой комнаты должен совпадать с шаблоном."})
	else:
		var error := contour_validation(points, rooms, level)
		if not error.is_empty(): return shape.merged({"error": error})
	portable.erase("height_m")
	var updated := rooms.duplicate(true)
	var room := portable if target.is_empty() else target.duplicate(true)
	if not target.is_empty():
		for key in [covering_key("floor"), covering_key("ceiling"), &"wall_items", &"wall_finishes"]:
			room.erase(key)
		portable.erase("points")
		room.merge(portable, true)
	room.level = level
	var index := updated.size() if owner < 0 else owner
	if owner < 0: updated.append(room)
	else: updated[owner] = room
	for i in room.items.size():
		var error := item_error(updated, index, room.items[i], i)
		if not error.is_empty(): return shape.merged({"error": error})
	return {"rooms": updated, "index": index, "outline": points}


static func read_stair(props: Node3D) -> Dictionary:
	var branch := props.get_node_or_null(NodePath(NAME))
	return branch.get_meta(STAIR_META, {}).duplicate(true) if branch != null else {}


static func read_basement(props: Node3D) -> Dictionary:
	var branch := props.get_node_or_null(NodePath(NAME))
	return branch.get_meta(BASEMENT_META, {}).duplicate(true) if branch != null else {}


static func level_height(level: int, depth := STOREY_HEIGHT, storeys := PackedFloat32Array()) -> float:
	if level < 0: return level * depth
	var height := 0.0
	for i in level: height += storeys[i] if i < storeys.size() else STOREY_HEIGHT
	return height


static func room_height(level: int, depth := STOREY_HEIGHT, storeys := PackedFloat32Array()) -> float:
	if level < 0: return depth - 0.15
	if level >= storeys.size(): return HEIGHT
	return storeys[level] - (0.15 if level + 1 < storeys.size() else 0.0)


static func update_storey_room_heights(rooms: Array, storeys: PackedFloat32Array) -> void:
	for room: Dictionary in rooms:
		var level: int = room.get("level", 0)
		if level >= 0 and level < storeys.size():
			room.height_m = room_height(level, STOREY_HEIGHT, storeys)


static func lowest_level(rooms: Array) -> int:
	var level := 0
	for room: Dictionary in rooms: level = mini(level, int(room.get("level", 0)))
	return level


static func level_label(level: int) -> String:
	if level == 0: return "Первый этаж"
	if level == 1: return "Второй этаж"
	if level == 2: return "Третий этаж"
	if level > 1: return "Этаж %d" % (level + 1)
	if level == BASEMENT: return "Цоколь (−1)"
	return "Подземный этаж −%d" % -level


static func basement_stair(basement: Dictionary, level: int) -> Dictionary:
	if level == BASEMENT: return basement.get("stair", {})
	return basement.get("stairs", {}).get(level, {})


static func stair_plan(saved: Dictionary) -> Dictionary:
	if saved.has("flights"): return saved.duplicate(true)
	var plan := {"flights": {}, "next_id": 1}
	var legacy: Dictionary = saved.get("upper", {}).duplicate(true)
	if saved.has("a"): legacy[0] = saved.duplicate(true)
	for level in legacy:
		var flight: Dictionary = legacy[level]
		if not flight.has("a"): continue
		flight.erase("upper")
		flight.id = plan.next_id
		plan.next_id += 1
		plan.flights[level] = [flight]
	return plan


static func stairs_at(saved: Dictionary, level: int) -> Array:
	return stair_plan(saved).flights.get(level, [])


static func stair_profiles(rooms: Array, stair: Dictionary, basement: Dictionary, storeys := PackedFloat32Array()) -> Dictionary:
	var depth: float = basement.get("depth", STOREY_HEIGHT)
	if not is_finite(depth) or depth < STOREY_HEIGHT - 0.001 or depth > BASEMENT_MAX_DEPTH:
		return {"error": "Глубина цоколя — от 2,95 до 4 м."}
	var flights: Dictionary = stair_plan(stair).flights
	for level in range(lowest_level(rooms), 0):
		var legacy := basement_stair(basement, level)
		if not legacy.is_empty(): flights[level] = [legacy]
	var profiles := {}
	var levels := flights.keys()
	levels.sort()
	for level: int in levels:
		var group: Array[Dictionary] = []
		for plan: Dictionary in flights[level]:
			var profile := _saved_stair_profile(rooms, plan, level, depth, storeys)
			if profile.has("error"): return profile
			var conflict := stair_conflict(profile, group, profiles.get(level - 1, []), [])
			if not conflict.is_empty(): return {"error": conflict}
			group.append(profile)
		if not group.is_empty(): profiles[level] = group
	return profiles


static func _saved_stair_profile(rooms: Array, plan: Dictionary, level: int, depth: float,
		storeys: PackedFloat32Array) -> Dictionary:
	var profile := stair_profile(rooms, plan.a, plan.b, plan.width, level, depth, storeys, plan.get("turn", Vector2.INF))
	if profile.has("error"): return profile
	var covered: float = plan.get("covered_run_m", 0.0)
	if covered != 0.0:
		var a: Vector2 = profile.a
		var b: Vector2 = profile.b
		var length := a.distance_to(b)
		var clearance := float(profile.rise) * (1.0 - covered / length) - 0.15
		if not is_finite(covered) or covered < 0.0 or clearance < 2.0:
			return {"error": "Под перекрытием лестницы должно оставаться не меньше 2 м."}
		var forward := a.direction_to(b)
		var side := forward.orthogonal() * (float(profile.width) * 0.5 + 0.10)
		profile.hole = bounds(stair_strip(a + forward * covered, b, side))
	profile.covered_run_m = covered
	profile.guard_styles = stair_guard_styles(plan)
	profile.id = plan.get("id", -1)
	return profile


static func stair_conflict(profile: Dictionary, same: Array, below: Array, above: Array, ignore := -1) -> String:
	for other: Dictionary in same:
		if ignore >= 0 and other.id == ignore: continue
		if _stair_areas_block(profile, other, profile.level) or _stair_areas_block(profile, other, profile.level + 1):
			return "Марш или площадка пересекает другую лестницу между этими этажами."
	for other: Dictionary in below:
		if _stair_areas_block(profile, other, profile.level):
			return "Оставьте место между лестницами на уровне «%s»." % level_label(profile.level)
	for other: Dictionary in above:
		if _stair_areas_block(profile, other, profile.level + 1):
			return "Оставьте место между лестницами на уровне «%s»." % level_label(profile.level + 1)
	return ""


static func _stair_area_at(profile: Dictionary, level: int) -> PackedVector2Array:
	return profile.bottom if level == profile.level else profile.top


static func _stair_areas_block(first: Dictionary, second: Dictionary, level: int) -> bool:
	# The clear floor at the two ends can be shared. Keep both stair footprints clear.
	return not Geometry2D.intersect_polygons(first.footprint, _stair_area_at(second, level)).is_empty() \
		or not Geometry2D.intersect_polygons(second.footprint, _stair_area_at(first, level)).is_empty()


static func shared_stair_landings(profile: Dictionary, profiles: Dictionary, ignore := -1) -> Array[Dictionary]:
	var landings: Array[Dictionary] = []
	for level: int in [profile.level, profile.level + 1]:
		for first: int in [level - 1, level]:
			for other: Dictionary in profiles.get(first, []):
				if first == profile.level and ignore >= 0 and other.id == ignore: continue
				if _stair_areas_block(profile, other, level): continue
				for area in Geometry2D.intersect_polygons(_stair_area_at(profile, level), _stair_area_at(other, level)):
					landings.append({"level": level, "area": area})
	return landings


static func all_stair_profiles(profiles: Dictionary) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for level in profiles:
		if level is int: all.append_array(profiles[level])
	return all


static func stair_holes(profiles: Dictionary, level: int) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	for profile: Dictionary in profiles.get(level, []): holes.append_array(stair_profile_holes(profile))
	return holes


static func stair_profile_holes(profile: Dictionary) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	if profile.has("holes"): holes.assign(profile.holes)
	elif profile.has("hole"): holes.append(profile.hole)
	return holes


static func stair_profile(rooms: Array, a: Vector2, b: Vector2, width: float,
		first := 0, depth := STOREY_HEIGHT, storeys := PackedFloat32Array(), turn := Vector2.INF) -> Dictionary:
	if not a.is_finite() or not b.is_finite(): return {"error": "Укажите начало и выход лестницы."}
	var start_y := level_height(first, depth, storeys)
	var rise := level_height(first + 1, depth, storeys) - start_y
	var minimum := maxf(4.75, ceilf(rise / 0.66 * 4.0) / 4.0)
	if not is_finite(width) or width < 1.25 or width > 2.5: return {"error": "Ширина лестницы — от 1,25 до 2,5 м."}
	var profile := {}
	if turn.is_finite():
		if first < 0: return {"error": "Для цоколя используется прямой марш."}
		profile = _turn_stair_layout(a, turn, b, width, rise, minimum)
	else:
		var delta := b - a
		if absf(delta.x) > 0.001 and absf(delta.y) > 0.001:
			return {"error": "Для прямого марша ставьте обе точки на одной линии сетки."}
		if delta.length() < minimum or delta.length() > 8.0:
			return {"error": "Длина марша — от %.2f до 8 м." % minimum}
		var forward := delta.normalized()
		var side := forward.orthogonal() * (width * 0.5 + 0.10)
		profile = {"bottom": stair_strip(a - forward * 0.85, b, side),
			"top": stair_strip(a, b + forward * 0.85, side), "footprint": stair_strip(a, b, side)}
		profile.hole = bounds(profile.footprint)
	if profile.has("error"): return profile
	var owners := [-1, -1]
	for side_index in 2:
		var level := first + side_index
		var area: PackedVector2Array = profile.bottom if side_index == 0 else profile.top
		for i in rooms.size():
			var room: Dictionary = rooms[i]
			if int(room.get("level", 0)) != level: continue
			var shape := outline(room)
			if not Geometry2D.clip_polygons(area, shape).is_empty(): continue
			if not _stair_inside_room(area, shape): continue
			var origin := bounds(shape).position
			for item: Dictionary in room.items:
				var point: Vector2 = origin + item.at
				var size := item_bounds(item) + Vector2.ONE * (STAIR_ITEM_MARGIN * 2.0)
				var box := Rect2(point - size * 0.5, size)
				if not Geometry2D.intersect_polygons(_rect_outline(box), area).is_empty():
					return {"error": "Освободи место у марша и площадок от мебели и светильников."}
			owners[side_index] = i
			break
		if owners[side_index] < 0:
			return {"error": "Оставь место под марш и площадку. Уровень: %s." % level_label(level)}
	for wall: Dictionary in shared_walls(rooms):
		if wall.level < first or wall.level > first + 1: continue
		var sweep := door_sweep(wall, passage_options(rooms, wall))
		if sweep.is_empty(): continue
		var area: PackedVector2Array = profile.bottom if wall.level == first else profile.top
		if not Geometry2D.intersect_polygons(sweep, area).is_empty():
			return {"error": "Межкомнатная дверь заденет лестницу при открывании."}
	return profile.merged({"a": a, "b": b, "width": width, "owners": owners,
		"level": first, "start_y": start_y, "rise": rise})


static func _turn_stair_layout(a: Vector2, turn: Vector2, b: Vector2, width: float,
		rise: float, minimum: float) -> Dictionary:
	var incoming := a.direction_to(turn)
	var outgoing := turn.direction_to(b)
	if not _stair_axis(a, turn) or not _stair_axis(turn, b) or absf(incoming.dot(outgoing)) > 0.001:
		return {"error": "Площадка должна соединять два марша под углом 90°."}
	var half := width * 0.5
	var first_end := turn - incoming * half
	var second_start := turn + outgoing * half
	var first_run := (first_end - a).dot(incoming)
	var second_run := (b - second_start).dot(outgoing)
	if minf(first_run, second_run) < 1.5 or maxf(first_run, second_run) > 8.0:
		return {"error": "Для каждого марша оставьте от 1,5 до 8 м после вычета площадки."}
	if first_run + second_run < minimum:
		return {"error": "Оставьте обоим маршам суммарно не меньше %.2f м." % minimum}
	var mid_y := rise * first_run / (first_run + second_run)
	var landing := Rect2(turn - Vector2.ONE * half, Vector2.ONE * width)
	var clearance := landing.grow(0.10)
	var side_a := incoming.orthogonal() * (half + 0.10)
	var side_b := outgoing.orthogonal() * (half + 0.10)
	var leg_a := bounds(stair_strip(a, first_end, side_a))
	var leg_b := bounds(stair_strip(second_start, b, side_b))
	# The landing overlaps the cutout rectangles by the railing clearance.
	var opening := _join_stair_areas(clearance, leg_a, leg_b)
	var lower := _join_stair_areas(clearance, leg_a.expand(a - incoming * 0.85), leg_b)
	var upper := _join_stair_areas(clearance, leg_a, leg_b.expand(b + outgoing * 0.85))
	if opening.is_empty() or lower.is_empty() or upper.is_empty():
		return {"error": "Не удалось собрать площадку и проём лестницы."}
	return {"bottom": lower, "top": upper, "turn": turn, "landing": landing, "landing_y": mid_y,
		"first_end": first_end, "second_start": second_start, "holes": [clearance, leg_a, leg_b],
		"footprint": opening}


static func _stair_axis(a: Vector2, b: Vector2) -> bool:
	var delta := b - a
	return delta.length_squared() > 0.001 and (absf(delta.x) < 0.001 or absf(delta.y) < 0.001)


static func _join_stair_areas(landing: Rect2, first: Rect2, second: Rect2) -> PackedVector2Array:
	var lower := Geometry2D.merge_polygons(_rect_outline(landing), _rect_outline(first))
	if lower.size() != 1: return PackedVector2Array()
	var joined := Geometry2D.merge_polygons(lower[0], _rect_outline(second))
	return joined[0] if joined.size() == 1 else PackedVector2Array()


static func _stair_inside_room(area: PackedVector2Array, room: PackedVector2Array) -> bool:
	for point in area:
		if not Geometry2D.is_point_in_polygon(point, room) or _wall_clearance(room, point) < 0.14: return false
	return true


static func stair_strip(a: Vector2, b: Vector2, side: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a - side, b - side, b + side, a + side])


static func _rect_outline(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


static func parts_around_hole(points: PackedVector2Array, hole: Rect2) -> Array[PackedVector2Array]:
	hole = hole.intersection(bounds(points))
	if not hole.has_area(): return [points]
	var rect := bounds(points).grow(0.001)
	var min_x := rect.position.x
	var max_x := rect.end.x
	var min_z := rect.position.y
	var max_z := rect.end.y
	var parts: Array[PackedVector2Array] = []
	for zone: Rect2 in [
		Rect2(min_x, min_z, hole.position.x - min_x, max_z - min_z),
		Rect2(hole.end.x, min_z, max_x - hole.end.x, max_z - min_z),
		Rect2(hole.position.x, min_z, hole.size.x, hole.position.y - min_z),
		Rect2(hole.position.x, hole.end.y, hole.size.x, max_z - hole.end.y)]:
		parts.append_array(Geometry2D.intersect_polygons(points, _rect_outline(zone)))
	return parts


static func parts_around_opening(points: PackedVector2Array, stair_holes: Array[Rect2],
		opening: PackedVector2Array) -> Array[PackedVector2Array]:
	var surfaces: Array[PackedVector2Array] = [points]
	for hole in stair_holes:
		var remaining: Array[PackedVector2Array] = []
		for part in surfaces: remaining.append_array(parts_around_hole(part, hole))
		surfaces = remaining
	if opening.is_empty() or Geometry2D.intersect_polygons(points, opening).is_empty(): return surfaces
	var extents := bounds(points).grow(0.01)
	var cuts: Array[float] = [extents.position.x, extents.end.x]
	for point in opening:
		if point.x > extents.position.x and point.x < extents.end.x and not cuts.has(point.x):
			cuts.append(point.x)
	cuts.sort()
	# Between consecutive opening vertices any hole in a strip reaches a strip edge.
	# The resulting polygons can each be drawn and used for collision as solid pieces.
	var parts: Array[PackedVector2Array] = []
	for i in range(1, cuts.size()):
		var strip := _rect_outline(Rect2(cuts[i - 1], extents.position.y, cuts[i] - cuts[i - 1], extents.size.y))
		for surface in surfaces:
			for piece in Geometry2D.intersect_polygons(surface, strip):
				parts.append_array(Geometry2D.clip_polygons(piece, opening))
	return parts


static func floor_opening_error(opening: PackedVector2Array, rooms: Array, profiles: Dictionary) -> String:
	if opening.is_empty(): return ""
	var error := Layout.contour_error(opening, true, 0.5, 24)
	if not error.is_empty(): return error.replace("Стены", "Края").replace("Стена", "Сторона")
	for level in [0, 1]:
		var owner := _opening_room(rooms, opening, level, 1.0 if level == 1 else 0.20)
		if owner < 0:
			if level == 1: return "Оставьте вокруг проёма не меньше 1 м до стен комнаты второго этажа."
			return "Проём должен находиться внутри одной комнаты первого этажа."
		var room: Dictionary = rooms[owner]
		for item: Dictionary in room.get("items", []):
			if level == 0 and item.get("tool", "") != "pendant": continue
			var size := item_bounds(item)
			var occupied := Rect2(item_origin(item, room) - size * 0.5, size).grow(0.08)
			if not Geometry2D.intersect_polygons(opening, _rect_outline(occupied)).is_empty():
				return "Проём задевает предмет или светильник. Перенесите его."
	for profile in all_stair_profiles(profiles):
		if profile.level not in [0, 1]: continue
		for area: PackedVector2Array in [profile.bottom, profile.top]:
			if not Geometry2D.intersect_polygons(opening, area).is_empty():
				return "Проём задевает лестницу или её площадку."
	return ""


static func _opening_room(rooms: Array, opening: PackedVector2Array, level: int, margin: float) -> int:
	for i in rooms.size():
		var room: Dictionary = rooms[i]
		if int(room.get("level", 0)) != level or is_platform(room): continue
		for interior in Geometry2D.offset_polygon(outline(room), -margin, Geometry2D.JOIN_MITER):
			if Geometry2D.clip_polygons(opening, interior).is_empty(): return i
	return -1


static func node_under(node: Node3D, branch: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	while node != branch:
		pose = node.transform * pose
		node = node.get_parent() as Node3D
	return pose


static func keep_basement_hatches(previous: Node3D, built: Node3D, rooms: Array) -> String:
	if previous == null: return ""
	for hatch: Node3D in previous.find_children("ЛюкВПодвал", "EmberInteract", true, false):
		var path := previous.get_path_to(hatch.get_parent())
		var host := built.get_node_or_null(path) as Node3D
		if host == null: return "Сохраните комнату с люком для доступа в подвал."
		var pose := node_under(hatch, previous)
		var anchor := Vector2(pose.origin.x, pose.origin.z)
		var owner := room_at(rooms, anchor)
		if owner < 0 or path.get_name(0) != StringName("Комната%d" % (owner + 1)):
			return "После сдвига люк должен остаться внутри своей комнаты."
		var saved := hatch.duplicate() as Node3D
		saved.transform = node_under(host, built).affine_inverse() * pose
		host.add_child(saved)
	return ""


static func _add_interior_stair(root: Node3D, profile: Dictionary) -> void:
	var a: Vector2 = profile.a
	var b: Vector2 = profile.b
	var forward := a.direction_to(b)
	var length := a.distance_to(b)
	var half := float(profile.width) * 0.5
	var flight := StairFlight.new()
	match int(profile.level):
		0: flight.name = "МежэтажнаяЛестница"
		BASEMENT: flight.name = "ЛестницаВЦоколь"
		_: flight.name = "ЛестницаНаУровень%d" % profile.level
	flight.position = Vector3(a.x, profile.start_y, a.y)
	root.add_child(flight, true)
	var wood := Plot.wall_finish(Color("9b7253"), 14, 1.0)
	var dark := Plot.wall_finish(Color("70523d"), 14, 1.0)
	if profile.has("turn"):
		_add_turn_stair(flight, profile, dark, wood)
		return
	flight.rotation.y = atan2(forward.x, forward.y)
	_add_stair_steps(flight, half, length, profile.rise, dark, wood)
	_add_stair_guard(flight, half, length, profile, dark, wood)


static func _add_stair_steps(flight: StaticBody3D, half: float, length: float, height: float,
		dark: Material, wood: Material) -> void:
	var count := ceili(height / (STOREY_HEIGHT / 16.0))
	var rise := height / count
	var tread := length / count
	for i in count:
		var from := i * tread
		var to := (i + 1) * tread
		var high := (i + 1) * rise
		Plot.add_wall_box(flight, "Подступенок%d" % i, Vector3(-half, high - rise, from),
			Vector3(half, high - 0.045, to), dark, 1.0, false)
		Plot.add_wall_box(flight, "Проступь%d" % i, Vector3(-half, high - 0.045, from),
			Vector3(half, high, to), wood, 1.0)


static func _add_turn_stair(root: StaticBody3D, profile: Dictionary, dark: Material, wood: Material) -> void:
	var a: Vector2 = profile.a
	var b: Vector2 = profile.b
	var turn: Vector2 = profile.turn
	var mid_y: float = profile.landing_y
	var half := float(profile.width) * 0.5
	for span: Dictionary in [{"a": a, "b": profile.first_end, "y": 0.0, "rise": mid_y},
			{"a": profile.second_start, "b": b, "y": mid_y, "rise": profile.rise - mid_y}]:
		var first: Vector2 = span.a - a
		var delta: Vector2 = span.b - span.a
		var leg := StairFlight.new()
		leg.name = "Марш"
		leg.position = Vector3(first.x, span.y, first.y)
		leg.rotation.y = atan2(delta.x, delta.y)
		root.add_child(leg, true)
		_add_stair_steps(leg, half, delta.length(), span.rise, dark, wood)
	var deck := Plot.make_polygon_slab("ПлощадкаПоворота", Transform2D(0, -a) * _rect_outline(profile.landing),
		mid_y - 0.14, mid_y, wood)
	root.add_child(deck)
	var platform_guard := Node3D.new()
	platform_guard.name = "ОграждениеПлощадки"
	platform_guard.position.y = mid_y
	root.add_child(platform_guard)
	for normal in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		if normal == turn.direction_to(a) or normal == turn.direction_to(b): continue
		var midpoint: Vector2 = turn - a + normal * half
		var side: Vector2 = normal.orthogonal() * half
		_add_stair_guard_panel(platform_guard, [midpoint - side, midpoint + side], 0, dark, wood)
	var rail := Node3D.new()
	rail.name = STAIR_GUARD
	rail.position.y = profile.rise
	root.add_child(rail)
	var styles := stair_guard_styles(profile)
	for guard in turn_stair_guards(profile):
		_add_stair_guard_panel(rail, [guard.a - a, guard.b - a], styles[guard.edge], dark, wood)


static func turn_stair_guards(profile: Dictionary) -> Array[Dictionary]:
	var outline: PackedVector2Array = profile.footprint
	var a: Vector2 = profile.a
	var b: Vector2 = profile.b
	var turn: Vector2 = profile.turn
	var incoming := a.direction_to(turn)
	var outgoing := turn.direction_to(b)
	var guards: Array[Dictionary] = []
	for i in outline.size():
		var first := outline[i]
		var last := outline[(i + 1) % outline.size()]
		if absf((first - b).dot(outgoing)) < 0.001 and absf((last - b).dot(outgoing)) < 0.001: continue
		var center := first.lerp(last, 0.5)
		var nearest_a := Geometry2D.get_closest_point_to_segment(center, a, turn)
		var nearest_b := Geometry2D.get_closest_point_to_segment(center, turn, b)
		var side := incoming.orthogonal().dot(center - nearest_a) if center.distance_to(nearest_a) < center.distance_to(nearest_b) \
			else outgoing.orthogonal().dot(center - nearest_b)
		var edge := 2 if absf((first - a).dot(incoming)) < 0.001 and absf((last - a).dot(incoming)) < 0.001 else int(side < 0.0)
		guards.append({"a": first, "b": last, "edge": edge})
	return guards


static func stair_guard_runs(half: float, length: float) -> Array:
	var left := Vector2(half + 0.10, 0.0)
	var right := Vector2(-half - 0.10, 0.0)
	var forward := Vector2(0.0, length)
	return [[left, left + forward], [right, right + forward], [right, left]]


static func stair_guard_styles(stair: Dictionary) -> PackedInt32Array:
	var styles: PackedInt32Array = stair.get("guard_styles", PackedInt32Array()).duplicate()
	styles.resize(STAIR_GUARD_EDGES.size())
	for i in styles.size(): styles[i] = clampi(styles[i], 0, STAIR_GUARD_STYLES.size() - 1)
	return styles


static func _add_stair_guard(flight: Node3D, half: float, length: float, profile: Dictionary,
		dark: Material, wood: Material) -> void:
	var rail := Node3D.new()
	rail.name = STAIR_GUARD
	rail.position.y = profile.rise
	rail.position.z = profile.get("covered_run_m", 0.0)
	flight.add_child(rail)
	var runs := stair_guard_runs(half, length - rail.position.z)
	var styles := stair_guard_styles(profile)
	for i in runs.size():
		_add_stair_guard_panel(rail, runs[i], styles[i], dark, wood)


static func _add_stair_guard_panel(rail: Node3D, run: Array, style: int,
		dark: Material, wood: Material) -> void:
	var panel := StaticBody3D.new()
	panel.name = "Секция%d" % (rail.get_child_count() + 1)
	rail.add_child(panel)
	if style == 0:
		_add_wood_stair_guard(panel, run[0], run[1], dark, wood)
	else:
		panel.position.y = -Plot.BALCONY_TOP
		Plot.add_railings(panel, [run], 1.0, Plot.RAIL_METAL if style == 1 else Plot.RAIL_STONE)


static func _add_wood_stair_guard(panel: StaticBody3D, a: Vector2, b: Vector2, dark: Material, wood: Material) -> void:
	var count := ceili(a.distance_to(b))
	for i in count + 1:
		var at := a.lerp(b, float(i) / count)
		Plot.add_wall_box(panel, "Стойка", Vector3(at.x - 0.035, 0.0, at.y - 0.035),
			Vector3(at.x + 0.035, 0.93, at.y + 0.035), dark, 1.0, false)
	var lo := a.min(b) - Vector2.ONE * 0.045
	var hi := a.max(b) + Vector2.ONE * 0.045
	Plot.add_wall_box(panel, "Поручень", Vector3(lo.x, 0.88, lo.y), Vector3(hi.x, 0.97, hi.y), wood, 1.0)
	var barrier := CollisionShape3D.new()
	barrier.name = "ОграждениеShape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(hi.x - lo.x, 0.88, hi.y - lo.y)
	barrier.shape = shape
	var center := (lo + hi) * 0.5
	barrier.position = Vector3(center.x, 0.44, center.y)
	panel.add_child(barrier)


static func room_at(rooms: Array, point: Vector2, level := 0) -> int:
	for index in rooms.size():
		if int(rooms[index].get("level", 0)) == level and Geometry2D.is_point_in_polygon(point, outline(rooms[index])): return index
	return -1


static func room_rect(a: Vector2, b: Vector2) -> Rect2i:
	return Rect2i(Vector2i(a.min(b)), Vector2i((a - b).abs()))


static func validation(rect: Rect2i, rooms: Array) -> String:
	if rect.size.x < 3 or rect.size.y < 3 or rect.size.x > 16 or rect.size.y > 16:
		return "Размер комнаты от 3 до 16 м по каждой стороне."
	var connected := rooms.is_empty()
	for room in rooms:
		var other: Rect2i = room.bounds
		if rect.intersects(other): return "Комнаты пересекаются. Сдвиньте угол."
		var shared_x := mini(rect.end.x, other.end.x) - maxi(rect.position.x, other.position.x)
		var shared_y := mini(rect.end.y, other.end.y) - maxi(rect.position.y, other.position.y)
		if (shared_x >= 2 and (rect.end.y == other.position.y or other.end.y == rect.position.y)) or (
				shared_y >= 2 and (rect.end.x == other.position.x or other.end.x == rect.position.x)):
			connected = true
	return "" if connected else "Примкните к соседней комнате хотя бы двумя метрами стены."


static func item_fits(points: PackedVector2Array, at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(at, points) and _wall_clearance(points, at) >= 0.65


static func _wall_clearance(points: PackedVector2Array, at: Vector2) -> float:
	var distance := INF
	for i in points.size():
		distance = minf(distance, at.distance_to(Geometry2D.get_closest_point_to_segment(at, points[i], points[(i + 1) % points.size()])))
	return distance


static func validate_rectangle(rect: Rect2i, rooms: Array, level := 0) -> String:
	var on_level := rooms.filter(func(room: Dictionary): return int(room.get("level", 0)) == level)
	for room in on_level:
		if room.has("points"): return contour_validation(outline({"bounds": rect}), rooms, level)
	return validation(rect, on_level)


static func outline(room: Dictionary) -> PackedVector2Array:
	if room.has("points"): return room.points.duplicate()
	var rect := Rect2(room.bounds)
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


static func bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for point in points: rect = rect.expand(point)
	return rect


static func _room_edges(points: PackedVector2Array, room: int, level: int) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for i in points.size():
		edges.append({"a": points[i], "b": points[(i + 1) % points.size()], "room": room, "level": level})
	return edges


static func _edge_cuts(edge: Dictionary, edges: Array[Dictionary]) -> PackedFloat64Array:
	var cuts := PackedFloat64Array([0, 1])
	var a: Vector2 = edge.a
	var b: Vector2 = edge.b
	var direction := b - a
	for other in edges:
		if edge.room == other.room or edge.level != other.level: continue
		for point: Vector2 in [other.a, other.b]:
			var t := (point - a).dot(direction) / direction.length_squared()
			if t > 0.0001 and t < 0.9999 and point.distance_to(a + direction * t) < 0.001: cuts.append(t)
	cuts.sort()
	return cuts


static func _shared_edges(rooms: Array) -> Array:
	var edges: Array[Dictionary] = []
	for i in rooms.size(): edges.append_array(_room_edges(outline(rooms[i]), i, int(rooms[i].get("level", 0))))
	var segments := {}
	for edge in edges:
		var cuts := _edge_cuts(edge, edges)
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		for i in range(cuts.size() - 1):
			var first := a.lerp(b, cuts[i])
			var last := a.lerp(b, cuts[i + 1])
			if first.distance_squared_to(last) < 0.000001: continue
			if Vector2i((last * 1000.0).round()) < Vector2i((first * 1000.0).round()):
				var swap := first
				first = last
				last = swap
			var key := [edge.level, Vector2i((first * 1000.0).round()), Vector2i((last * 1000.0).round())]
			if not segments.has(key): segments[key] = {"a": first, "b": last, "owners": [], "level": edge.level}
			if edge.room not in segments[key].owners: segments[key].owners.append(edge.room)
	return _merge_edges(segments.values())


static func _merge_edges(edges: Array) -> Array:
	var incident := {}
	for edge: Dictionary in edges:
		for point: Vector2 in [edge.a, edge.b]:
			var key := [edge.level, Vector2i((point * 1000.0).round())]
			incident.get_or_add(key, []).append(edge)
	var merged := []
	for edge: Dictionary in edges:
		if edge.get("visited", false): continue
		edge.visited = true
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		var direction := a.direction_to(b)
		var ends := [a, b]
		for i in 2:
			var point: Vector2 = ends[i]
			while true:
				var key := [edge.level, Vector2i((point * 1000.0).round())]
				var adjacent: Array = incident[key]
				if adjacent.size() != 2: break
				var next: Dictionary = adjacent[0] if not adjacent[0].get("visited", false) else adjacent[1]
				if next.get("visited", false) or next.owners != edge.owners: break
				var opposite: Vector2 = next.b if point.distance_to(next.a) < 0.001 else next.a
				if absf(direction.cross(point.direction_to(opposite))) > 0.001: break
				next.visited = true
				point = opposite
			ends[i] = point
		merged.append({"a": ends[0], "b": ends[1], "owners": edge.owners, "level": edge.level})
	return merged


static func is_platform(room: Dictionary) -> bool:
	return room.get("platform", false)


static func _wall_edges(rooms: Array) -> Array:
	return _shared_edges(rooms).filter(func(edge: Dictionary):
		return not edge.owners.any(func(owner: int): return is_platform(rooms[owner])))


static func platform_edges(rooms: Array) -> Array:
	return _shared_edges(rooms).filter(func(edge: Dictionary):
		return edge.owners.size() == 1 and is_platform(rooms[edge.owners[0]]))


static func platform_rail_style(rooms: Array, edge: Dictionary) -> int:
	for saved: Dictionary in rooms[edge.owners[0]].get("railings", []):
		if _same_wall_span(saved, edge): return int(saved.style)
	return 0


static func set_platform_rail_style(rooms: Array, edge: Dictionary, style: int) -> void:
	var room: Dictionary = rooms[edge.owners[0]]
	var rails: Array = room.get("railings", []).filter(func(saved: Dictionary): return not _same_wall_span(saved, edge))
	if style != 0: rails.append({"a": edge.a, "b": edge.b, "style": style})
	if rails.is_empty(): room.erase("railings")
	else: room.railings = rails


static func shared_walls(rooms: Array, level: Variant = null) -> Array:
	return _wall_edges(rooms).filter(func(edge: Dictionary): return _has_passage(edge) and (level == null or edge.level == level))


const WALL_FINISHES := ["По умолчанию", "Светлая штукатурка", "Тёплая терракота", "Серо-зелёная"]
const DEFAULT_WALL_COLOR := Color("dcc9aa")


static func mount_walls(rooms: Array, level: int) -> Array:
	return _wall_edges(rooms).filter(func(edge: Dictionary): return edge.level == level)


static func partitions(rooms: Array, level: int) -> Array:
	return _wall_edges(rooms).filter(func(edge: Dictionary): return edge.owners.size() == 2 and edge.level == level)


static func partition_normal(wall: Dictionary) -> Vector2:
	var a: Vector2 = wall.a
	var direction := a.direction_to(wall.b)
	return Vector2(-direction.y, direction.x)


static func partition_owner(rooms: Array, wall: Dictionary, side: float) -> int:
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var sample := (a + b) * 0.5 + partition_normal(wall) * side * 0.02
	for owner: int in wall.owners:
		if Geometry2D.is_point_in_polygon(sample, outline(rooms[owner])): return owner
	return -1


static func partition_finish(rooms: Array, wall: Dictionary, owner: int) -> int:
	if owner < 0: return 0
	for entry: Dictionary in rooms[owner].get("wall_finishes", []):
		if _same_wall_span(entry, wall): return int(entry.finish)
	return 0


static func set_partition_finish(rooms: Array, wall: Dictionary, owner: int, finish: int) -> bool:
	if owner not in wall.owners or finish < 0 or finish >= WALL_FINISHES.size(): return false
	if partition_finish(rooms, wall, owner) == finish: return false
	var room: Dictionary = rooms[owner]
	var entries: Array = room.get("wall_finishes", [])
	var index := entries.find_custom(func(entry: Dictionary): return _same_wall_span(entry, wall))
	if index >= 0: entries.remove_at(index)
	if finish > 0: entries.append({"a": wall.a, "b": wall.b, "finish": finish})
	if entries.is_empty(): room.erase("wall_finishes")
	else: room.wall_finishes = entries
	return true


static func _same_wall_span(saved: Dictionary, wall: Dictionary) -> bool:
	return saved.a.distance_to(wall.a) < 0.002 and saved.b.distance_to(wall.b) < 0.002


static func _has_passage(edge: Dictionary) -> bool:
	return edge.owners.size() == 2 and edge.a.distance_to(edge.b) >= 1.999


const MIN_PASSAGE_WIDTH := 0.95
const MAX_PASSAGE_WIDTH := 3.0
const PASSAGE_HEIGHT := 2.18
const PASSAGE_VARIANTS := ["Прямой проём", "Дверь · тёплое дерево", "Сине-зелёная дверь", "Открытая арка"]
const PASSAGE_ARCH_VARIANT := 3
const DOOR_COLORS := [Color("85593e"), Color("42676b")]
const DOOR_GAP := 0.012


static func passage_options(rooms: Array, wall: Dictionary) -> Dictionary:
	var length: float = wall.a.distance_to(wall.b)
	for passage: Dictionary in rooms[wall.owners[0]].get("passages", []):
		if _same_passage_edge(passage, wall):
			return {"center": passage.center, "width": passage.width, "height": PASSAGE_HEIGHT, "bottom": 0.0,
				"door": passage.get("door", 0), "swing": passage.get("swing", 0), "top_shape": passage.get("top_shape", 0)}
	return {"center": length * 0.5, "width": PORTAL_WIDTH, "height": PASSAGE_HEIGHT, "bottom": 0.0,
		"door": 0, "swing": 0, "top_shape": 0}


static func _same_passage_edge(passage: Dictionary, wall: Dictionary) -> bool:
	return passage.other == wall.owners[1] and _same_wall_span(passage, wall)


static func passage_error(rooms: Array, wall: Dictionary, options: Dictionary) -> String:
	var length: float = wall.a.distance_to(wall.b)
	if not is_finite(float(options.center)) or not is_finite(float(options.width)) or \
			float(options.width) < MIN_PASSAGE_WIDTH or float(options.width) > MAX_PASSAGE_WIDTH or \
			not Plot.opening_position_fits(options, length):
		return "Оставь по 25 см кладки у концов стены. Ширина прохода — от 0,95 до 3 м."
	var shape := int(options.get("top_shape", 0))
	if shape not in [0, Plot.TOP_ARCH] or (shape == Plot.TOP_ARCH and int(options.get("door", 0)) > 0):
		return "Выбери прямой проём, дверь или открытую арку."
	var a: Vector2 = wall.a
	var direction := a.direction_to(wall.b)
	var sweep := door_sweep(wall, options)
	if not sweep.is_empty():
		var center: Vector2 = sweep[0].lerp(sweep[-1], 0.65)
		var into: Dictionary = rooms[wall.owners[0] if Geometry2D.is_point_in_polygon(center, outline(rooms[wall.owners[0]])) else wall.owners[1]]
		if not Geometry2D.clip_polygons(sweep, outline(into)).is_empty():
			return "При открывании дверь выходит за контур комнат. Сдвинь проём или поменяй сторону."
	for owner: int in wall.owners:
		var room: Dictionary = rooms[owner]
		var origin := bounds(outline(room)).position
		for item: Dictionary in room.items:
			if not blocks_floor(item): continue
			var delta: Vector2 = origin + item.at - a
			var radius := item_bounds(item).length() * 0.5
			if absf(direction.cross(delta)) < 0.6 + radius and \
					absf(direction.dot(delta) - options.center) < options.width * 0.5 + radius:
				return "Предмет перед проходом. Освободи место или сдвинь проём."
			if not sweep.is_empty():
				var at: Vector2 = origin + item.at
				var half := item_bounds(item) * 0.5
				var box := PackedVector2Array([at - half, at + Vector2(half.x, -half.y), at + half, at + Vector2(-half.x, half.y)])
				if not Geometry2D.intersect_polygons(sweep, box).is_empty():
					return "Дверь заденет мебель. Выбери другую сторону открывания."
	return ""


static func set_passage(rooms: Array, wall: Dictionary, options: Dictionary) -> String:
	var error := passage_error(rooms, wall, options)
	if not error.is_empty(): return error
	var room: Dictionary = rooms[wall.owners[0]]
	var list: Array = room.get("passages", [])
	var index := list.find_custom(func(entry: Dictionary): return _same_passage_edge(entry, wall))
	var entry := {"a": wall.a, "b": wall.b, "other": wall.owners[1], "center": options.center, "width": options.width,
		"door": clampi(int(options.get("door", 0)), 0, DOOR_COLORS.size()),
		"swing": clampi(int(options.get("swing", 0)), 0, 1)}
	if int(options.get("top_shape", 0)) == Plot.TOP_ARCH: entry.top_shape = Plot.TOP_ARCH
	if index >= 0: list[index] = entry
	else: list.append(entry)
	room.passages = list
	return ""


static func saved_passage_error(rooms: Array, edges: Array = []) -> String:
	var candidates := edges if not edges.is_empty() else shared_walls(rooms)
	for owner in rooms.size():
		for passage: Dictionary in rooms[owner].get("passages", []):
			var index := candidates.find_custom(func(edge: Dictionary):
				return _has_passage(edge) and edge.owners[0] == owner and _same_passage_edge(passage, edge))
			if index < 0: return "Для настроенного прохода нужна прежняя общая стена."
			var error := passage_error(rooms, candidates[index], passage)
			if not error.is_empty(): return error
	return ""


static func split_room(rooms: Array, index: int, a: Vector2, b: Vector2, fixed: Array[Vector2],
		access_check := Callable()) -> Dictionary:
	if index < 0 or index >= rooms.size() or is_platform(rooms[index]):
		return {"error": "Выбери комнату с полом и потолком."}
	if rooms.size() >= 32: return {"error": "В интерьере можно построить до 32 комнат и площадок."}
	if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 1.999:
		return {"error": "Оставь не менее 2 м стены для двери."}
	var source: Dictionary = rooms[index]
	var points := outline(source)
	var shapes := _split_outline(points, a, b)
	if shapes.is_empty(): return {"error": "Соедини две точки на границе, проведя стену внутри комнаты."}
	for shape: PackedVector2Array in shapes:
		var error := Layout.contour_error(shape, true, 0.125, maxi(Layout.CONTOUR_LIMIT, points.size() + 2))
		if not error.is_empty(): return {"error": error}
		var size := bounds(shape).size
		if minf(size.x, size.y) < 3.0 - 0.001:
			return {"error": "Оставь обеим комнатам ширину и глубину от 3 м."}
	for at in fixed:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) < 0.65:
			return {"error": "Перегородка слишком близко к входу или выходу."}
	var updated := rooms.duplicate(true)
	var new_index := updated.size()
	updated.append(source.duplicate(true))
	var owners := [index, new_index]
	var origin := bounds(points).position
	for side in 2:
		var part: Dictionary = updated[owners[side]]
		part.erase("bounds")
		part.points = shapes[side]
		part.floor_origin = source.get("floor_origin", origin)
		part.items = []
		for key in ["wall_items", "wall_finishes", "windows", "balcony_exit", BASEMENT_EXIT_KEY]:
			part.erase(key)
	for item: Dictionary in source.items:
		var at := item_origin(item, source)
		var side := 0 if Geometry2D.is_point_in_polygon(at, shapes[0]) else 1
		var part: Dictionary = updated[owners[side]]
		var copy := item.duplicate(true)
		copy.at = at - bounds(shapes[side]).position
		part.items.append(copy)
		var issue := item_error(updated, owners[side], copy, part.items.size() - 1)
		if not issue.is_empty(): return {"error": "Перегородка мешает предмету или светильнику."}
	for item: Dictionary in source.get("wall_items", []):
		var at: Vector2 = item.wall_at + item.normal * 0.02
		var side := 0 if Geometry2D.is_point_in_polygon(at, shapes[0]) else 1
		updated[owners[side]].get_or_add("wall_items", []).append(item.duplicate(true))

	var edges := _wall_edges(updated)
	for key in ["wall_finishes", "windows", "balcony_exit", BASEMENT_EXIT_KEY]:
		var single: bool = key in ["balcony_exit", BASEMENT_EXIT_KEY]
		var entries: Array = [source[key]] if single and source.has(key) else source.get(key, [])
		for item: Dictionary in entries:
			var owner := -1
			for edge: Dictionary in edges:
				if edge.level != int(source.get("level", 0)) or not _same_wall_span(item, edge): continue
				for candidate: int in owners:
					if candidate in edge.owners: owner = candidate
			if owner < 0: return {"error": "Край перегородки затрагивает сохранённое окно, выход или отделку стены."}
			if single: updated[owner][key] = item.duplicate(true)
			else: updated[owner].get_or_add(key, []).append(item.duplicate(true))

	var passages := edges.filter(_has_passage)
	for old in shared_walls(rooms):
		if index not in old.owners: continue
		if not passages.any(func(edge: Dictionary):
			return edge.level == old.level and _same_wall_span(old, edge)):
			return {"error": "Конец перегородки затрагивает существующую общую стену с проходом."}
	for room: Dictionary in updated: room.erase("passages")
	for i in rooms.size():
		var room: Dictionary = rooms[i]
		for item: Dictionary in room.get("passages", []):
			var match_index := passages.find_custom(func(edge: Dictionary):
				return edge.level == int(room.get("level", 0)) and _same_wall_span(item, edge))
			if match_index < 0: return {"error": "Перегородка затрагивает сохранённый проход."}
			var wall: Dictionary = passages[match_index]
			var copy := item.duplicate(true)
			copy.other = wall.owners[1]
			updated[wall.owners[0]].get_or_add("passages", []).append(copy)

	for wall: Dictionary in passages:
		if wall.owners != owners: continue
		var options := passage_options(updated, wall)
		options.door = 1
		for swing in [0, 1]:
			options.swing = swing
			if (set_passage(updated, wall, options).is_empty() and
					(not access_check.is_valid() or access_check.call(updated).is_empty())):
				return {"rooms": updated, "wall": wall}
		if access_check.is_valid():
			options.door = 0
			if set_passage(updated, wall, options).is_empty():
				var error: String = access_check.call(updated)
				if not error.is_empty(): return {"error": error}
				return {"rooms": updated, "wall": wall}
		return {"error": "Оставь свободное место для открывания двери в новой стене."}
	return {"error": "Не удалось построить общую стену между комнатами."}


static func _split_outline(points: PackedVector2Array, a: Vector2, b: Vector2) -> Array[PackedVector2Array]:
	if not Geometry2D.is_point_in_polygon((a + b) * 0.5, points): return []
	var expanded := PackedVector2Array()
	for i in points.size():
		var from := points[i]
		var to := points[(i + 1) % points.size()]
		var cross_point: Variant = Geometry2D.segment_intersects_segment(a, b, from, to)
		if cross_point is Vector2 and cross_point.distance_to(a) > 0.002 and cross_point.distance_to(b) > 0.002:
			return []
		expanded.append(from)
		var ends := [a, b]
		if from.distance_squared_to(b) < from.distance_squared_to(a): ends.reverse()
		for end: Vector2 in ends:
			if end.distance_to(from) > 0.001 and end.distance_to(to) > 0.001 and \
					end.distance_to(Geometry2D.get_closest_point_to_segment(end, from, to)) < 0.001:
				expanded.append(end)
	var first := -1
	var last := -1
	for i in expanded.size():
		if expanded[i].distance_to(a) < 0.001: first = i
		if expanded[i].distance_to(b) < 0.001: last = i
	if first < 0 or last < 0 or first == last: return []
	if first > last:
		var swap := first
		first = last
		last = swap
	return [expanded.slice(first, last + 1), expanded.slice(last) + expanded.slice(0, first + 1)]


static func shift_shared_wall(rooms: Array, wall: Dictionary, offset: float, fixed: Array[Vector2],
		keep_perimeter := false) -> Dictionary:
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var direction := a.direction_to(b)
	var shift := direction.orthogonal() * offset
	var first := _shift_wall_end(rooms, wall, a, direction, shift)
	var last := _shift_wall_end(rooms, wall, b, -direction, shift)
	var cut := {}
	if keep_perimeter:
		cut = _shift_partition_cut(rooms, wall, shift)
		if cut.is_empty(): return {"error": "Граница не помещается внутри контура этих комнат."}
		first = cut.a
		last = cut.b
	if (last - first).dot(direction) < 1.999:
		return {"error": "Оставь общей стене хотя бы 2 м для прохода."}
	var updated := rooms.duplicate(true)
	var outlines := {}
	for index: int in wall.owners:
		var old := outline(rooms[index])
		var shape: PackedVector2Array = cut.parts[index] if keep_perimeter else _move_wall_points(old, a, b, first, last)
		if keep_perimeter and Geometry2D.is_polygon_clockwise(old) != Geometry2D.is_polygon_clockwise(shape):
			shape.reverse()
		outlines[index] = shape
		var error := Layout.contour_error(shape, true, 0.125, maxi(Layout.CONTOUR_LIMIT, old.size() + 2))
		if not error.is_empty(): return {"error": error, "outlines": outlines}
		var box := bounds(shape)
		if minf(box.size.x, box.size.y) < 3 or maxf(box.size.x, box.size.y) > 16:
			return {"error": "Ширина и глубина комнаты должны оставаться от 3 до 16 м.", "outlines": outlines}
		if Geometry2D.is_polygon_clockwise(old) != Geometry2D.is_polygon_clockwise(shape):
			return {"error": "Стена вывернула контур комнаты.", "outlines": outlines}
		for location in fixed:
			if Geometry2D.is_point_in_polygon(location, old) and (not Geometry2D.is_point_in_polygon(location, shape)
					or _wall_clearance(shape, location) + 0.001 < minf(_wall_clearance(old, location), 0.65)):
				return {"error": "Стена подошла слишком близко к входу или выходу.", "outlines": outlines}
		var room: Dictionary = updated[index]
		var from := bounds(old).position
		for item: Dictionary in room.items:
			var at: Vector2 = from + item.at
			if not Geometry2D.is_point_in_polygon(at, shape) or \
					_wall_clearance(shape, at) + 0.001 < minf(_wall_clearance(old, at), 0.65):
				return {"error": "Стена мешает предмету или светильнику. Освободи место перед сдвигом.", "outlines": outlines}
			item.at = at - box.position
		if not room.has("floor_origin"): room.floor_origin = from
		room.erase("bounds")
		room.points = shape
	for index: int in wall.owners:
		for other in updated.size():
			if other != index and int(updated[other].get("level", 0)) == int(updated[index].get("level", 0)) \
					and not Geometry2D.intersect_polygons(outlines[index], outline(updated[other])).is_empty():
				return {"error": "После сдвига комнаты пересекаются.", "outlines": outlines}
	var remaining := shared_walls(updated)
	var matches := remaining.filter(func(edge: Dictionary):
		return edge.owners == wall.owners and (
			first.distance_to(edge.a) < 0.002 and last.distance_to(edge.b) < 0.002
			or first.distance_to(edge.b) < 0.002 and last.distance_to(edge.a) < 0.002))
	if matches.size() != 1:
		return {"error": "После сдвига общей стене не хватает места для прохода.", "outlines": outlines}
	for old in shared_walls(rooms):
		if old.owners == wall.owners and old.a == a and old.b == b: continue
		if not remaining.any(func(edge: Dictionary):
			return edge.owners == old.owners and edge.a.distance_to(old.a) < 0.002 and edge.b.distance_to(old.b) < 0.002):
			return {"error": "Сдвиг затрагивает другой проход.", "outlines": outlines}
	var adjusted: Dictionary = matches[0]
	for owner: int in wall.owners:
		for entry: Dictionary in updated[owner].get("wall_finishes", []):
			if _same_wall_span(entry, wall):
				entry.a = adjusted.a
				entry.b = adjusted.b
	var partitions_now := partitions(updated, int(wall.get("level", 0)))
	for owner: int in wall.owners:
		for entry: Dictionary in updated[owner].get("wall_finishes", []):
			if not partitions_now.any(func(edge: Dictionary): return owner in edge.owners and _same_wall_span(entry, edge)):
				return {"error": "Сдвиг затрагивает отделку соседней перегородки.", "outlines": outlines}
	var passages: Array = updated[wall.owners[0]].get("passages", [])
	for passage: Dictionary in passages:
		if not _same_passage_edge(passage, wall): continue
		passage.a = adjusted.a
		passage.b = adjusted.b
		var error := passage_error(updated, adjusted, passage)
		if not error.is_empty(): return {"error": error, "outlines": outlines}
	var passage_issue := saved_passage_error(updated, remaining)
	if not passage_issue.is_empty(): return {"error": passage_issue, "outlines": outlines}
	return {"rooms": updated, "outlines": outlines, "a": first, "b": last, "wall": adjusted}


static func _shift_partition_cut(rooms: Array, wall: Dictionary, shift: Vector2) -> Dictionary:
	var boundary := Geometry2D.merge_polygons(outline(rooms[wall.owners[0]]), outline(rooms[wall.owners[1]]))
	if boundary.size() != 1: return {}
	var perimeter: PackedVector2Array = boundary[0]
	var center: Vector2 = (wall.a + wall.b) * 0.5 + shift
	if not Geometry2D.is_point_in_polygon(center, perimeter): return {}
	var direction := Vector2(wall.a).direction_to(wall.b)
	var from := -INF
	var to := INF
	for i in perimeter.size():
		var a := perimeter[i]
		var b := perimeter[(i + 1) % perimeter.size()]
		var hit: Variant = Geometry2D.line_intersects_line(center, direction, a, b - a)
		if not hit is Vector2 or Vector2(hit).distance_to(Geometry2D.get_closest_point_to_segment(hit, a, b)) > 0.001: continue
		if Vector2(hit).distance_to(a) < 0.001: hit = a
		elif Vector2(hit).distance_to(b) < 0.001: hit = b
		var distance := direction.dot(Vector2(hit) - center)
		if distance < 0.0: from = maxf(from, distance)
		else: to = minf(to, distance)
	if not is_finite(from) or not is_finite(to): return {}
	var first := center + direction * from
	var last := center + direction * to
	var shapes := _split_outline(perimeter, first, last)
	if shapes.size() != 2: return {}
	var normal := partition_normal(wall)
	var positive := partition_owner(rooms, wall, 1.0)
	var negative := partition_owner(rooms, wall, -1.0)
	if positive < 0 or negative < 0 or positive == negative: return {}
	var on_positive := Geometry2D.is_point_in_polygon(center + normal * 0.02, shapes[0])
	return {"a": first, "b": last, "parts": {positive: shapes[0 if on_positive else 1],
		negative: shapes[1 if on_positive else 0]}}


static func _shift_wall_end(rooms: Array, wall: Dictionary, endpoint: Vector2, inward: Vector2, shift: Vector2) -> Vector2:
	var outside := []
	for index: int in wall.owners:
		var polygon := outline(rooms[index])
		for i in polygon.size():
			var p := polygon[i]
			var q := polygon[(i + 1) % polygon.size()]
			if endpoint.distance_to(Geometry2D.get_closest_point_to_segment(endpoint, p, q)) > 0.001: continue
			for point in [p, q]:
				if point.distance_to(endpoint) < 0.001: continue
				var tangent := endpoint.direction_to(point)
				if tangent.dot(inward) > 0.999: continue
				outside.append(tangent)
	# On a straight exterior, slide the point along that exterior.
	if outside.size() == 2 and outside[0].dot(outside[1]) < -0.999:
		var hit: Variant = Geometry2D.line_intersects_line(endpoint + shift, inward, endpoint, outside[0])
		if hit is Vector2 and hit.distance_to(endpoint) <= shift.length() * 4.0: return hit
	return endpoint + shift


static func _move_wall_points(points: PackedVector2Array, a: Vector2, b: Vector2, first: Vector2, last: Vector2) -> PackedVector2Array:
	var next := PackedVector2Array()
	var wall := b - a
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		var end_points := [a, b]
		if p.distance_squared_to(a) > p.distance_squared_to(b): end_points.reverse()
		var stations := PackedVector2Array([p])
		for endpoint: Vector2 in end_points:
			if endpoint.distance_to(p) > 0.001 and endpoint.distance_to(q) > 0.001 and \
					endpoint.distance_to(Geometry2D.get_closest_point_to_segment(endpoint, p, q)) < 0.001:
				stations.append(endpoint)
		for point in stations:
			var t := (point - a).dot(wall) / wall.length_squared()
			if t >= -0.0001 and t <= 1.0001 and point.distance_to(a + wall * t) < 0.001:
				next.append(first.lerp(last, clampf(t, 0, 1)))
			else:
				next.append(point)
	if next == points: return next
	# A partial join can leave redundant vertices on the two short returns.
	var index := 0
	while next.size() > 3 and index < next.size():
		var previous := next[posmod(index - 1, next.size())]
		var following := next[(index + 1) % next.size()]
		if next[index].distance_to(Geometry2D.get_closest_point_to_segment(next[index], previous, following)) < 0.001:
			next.remove_at(index)
			index = maxi(0, index - 1)
		else:
			index += 1
	return next


static func slide_shell_wall(points: PackedVector2Array, edge: int, offset: float, section_only := false) -> Dictionary:
	var count := points.size()
	if count < 3 or edge < 0 or edge >= count or not is_finite(offset):
		return {"error": "Выберите прямую секцию наружной стены."}
	var direction := points[edge].direction_to(points[(edge + 1) % count])
	var head := edge
	var tail := (edge + 1) % count
	# Seams between adjacent window and door sections move with the same wall.
	if not section_only:
		while posmod(head - 1, count) != tail and points[posmod(head - 1, count)].direction_to(points[head]).dot(direction) > 0.99999:
			head = posmod(head - 1, count)
		while (tail + 1) % count != head and points[tail].direction_to(points[(tail + 1) % count]).dot(direction) > 0.99999:
			tail = (tail + 1) % count
	var a := points[head]
	var b := points[tail]
	var shift := direction.orthogonal() * offset
	var first: Variant = Geometry2D.line_intersects_line(a + shift, direction, a, a - points[posmod(head - 1, count)])
	var last: Variant = Geometry2D.line_intersects_line(b + shift, direction, b, b - points[(tail + 1) % count])
	if section_only:
		if first == null: first = a + shift
		if last == null: last = b + shift
	if not first is Vector2 or not last is Vector2 or Vector2(last - first).dot(direction) < Layout.CONTOUR_MIN_EDGE:
		return {"error": "Сдвиг складывает соседние стены."}
	var next := points.duplicate()
	for step in posmod(tail - head, count) + 1:
		var index := (head + step) % count
		next[index] = first.lerp(last, (points[index] - a).dot(direction) / a.distance_to(b))
	var error := Layout.contour_error(next, true)
	if error.is_empty() and Geometry2D.is_polygon_clockwise(next) != Geometry2D.is_polygon_clockwise(points):
		error = "Сдвиг выворачивает контур дома."
	return {"points": next, "a": a, "b": b, "first": first, "last": last} if error.is_empty() else {"error": error}


static func _remap_shell_point(point: Vector2, move: Dictionary) -> Vector2:
	var a: Vector2 = move.a
	var edge: Vector2 = move.b - a
	var t := (point - a).dot(edge) / edge.length_squared()
	if t < -0.0001 or t > 1.0001 or point.distance_to(a + edge * t) > 0.001: return point
	return Vector2(move.first).lerp(move.last, clampf(t, 0.0, 1.0))


static func reshape_shell_rooms(rooms: Array, move: Dictionary, shell: PackedVector2Array,
		upper_layout := {}) -> Dictionary:
	var updated := rooms.duplicate(true)
	for room: Dictionary in updated:
		var level := int(room.get("level", 0))
		if level < 0 or not storey_layout(upper_layout, level).is_empty(): continue
		var original := outline(room)
		var moved := _move_wall_points(original, move.a, move.b, move.first, move.last)
		if moved == original: continue
		var error := Layout.contour_error(moved, true, 0.125)
		if not error.is_empty(): return {"error": error}
		if Geometry2D.is_polygon_clockwise(moved) != Geometry2D.is_polygon_clockwise(original):
			return {"error": "Сдвиг выворачивает контур комнаты."}
		var before := bounds(original)
		var after := bounds(moved)
		if minf(after.size.x, after.size.y) < minf(3.0, minf(before.size.x, before.size.y)) - 0.001:
			return {"error": "После сдвига комната становится слишком узкой."}
		for item: Dictionary in room.get("items", []):
			var at: Vector2 = before.position + item.at
			if not Geometry2D.is_point_in_polygon(at, moved) or _wall_clearance(moved, at) + 0.001 < minf(_wall_clearance(original, at), 0.65):
				return {"error": "Сдвиг заденет предмет в комнате. Освободите место перед стеной."}
			item.at = at - after.position
		for item: Dictionary in room.get("wall_items", []):
			item.wall_at = _remap_shell_point(item.wall_at, move)
		for key in ["passages", "wall_finishes", "windows", "railings"]:
			for record: Dictionary in room.get(key, []):
				record.a = _remap_shell_point(record.a, move)
				record.b = _remap_shell_point(record.b, move)
		var exit: Dictionary = room.get("balcony_exit", {})
		if not exit.is_empty():
			exit.a = _remap_shell_point(exit.a, move)
			exit.b = _remap_shell_point(exit.b, move)
		if not room.has("floor_origin"): room.floor_origin = before.position
		room.erase("bounds")
		room.points = moved
	for index in updated.size():
		var room: Dictionary = updated[index]
		var level := int(room.get("level", 0))
		if level < 0: continue
		var points := outline(room)
		if not Geometry2D.clip_polygons(points, shell_at(int(room.get("level", 0)), shell, upper_layout)).is_empty():
			return {"error": "Комната выходит за новую наружную стену."}
		for other in range(index):
			if int(updated[other].get("level", 0)) == level and not Geometry2D.intersect_polygons(points, outline(updated[other])).is_empty():
				return {"error": "После сдвига комнаты пересекаются."}
	var issue := saved_passage_error(updated)
	if not issue.is_empty(): return {"error": issue}
	for owner in updated.size():
		var room: Dictionary = updated[owner]
		var finishes: Array = room.get("wall_finishes", [])
		if finishes.is_empty(): continue
		var edges := partitions(updated, int(room.get("level", 0)))
		if finishes.any(func(entry: Dictionary):
			return not edges.any(func(wall: Dictionary): return owner in wall.owners and _same_wall_span(entry, wall))):
			return {"error": "Сдвиг затрагивает отделку перегородки. Сохраните её опорную секцию."}
	return {"rooms": updated}


static func contour_validation(points: PackedVector2Array, rooms: Array, level := 0, platform := false) -> String:
	if platform and level != 1: return "Площадки строятся на втором этаже."
	var error := Layout.contour_error(points, true)
	if not error.is_empty(): return error
	var rect := bounds(points)
	var minimum := 1 if platform else 3
	if minf(rect.size.x, rect.size.y) < minimum or maxf(rect.size.x, rect.size.y) > 16:
		return "Ширина и глубина контура должны быть от %d до 16 м." % minimum
	if rooms.size() >= 32: return "В интерьере можно построить до 32 комнат и площадок."
	var on_level := rooms.filter(func(room: Dictionary): return int(room.get("level", 0)) == level)
	for room in on_level:
		var overlap := Geometry2D.intersect_polygons(points, outline(room))
		if not overlap.is_empty(): return "Комнаты пересекаются. Используйте общий край."
	if on_level.is_empty(): return ""
	var segments := _shared_edges(on_level + [{"points": points, "level": level}])
	for edge: Dictionary in segments:
		if on_level.size() not in edge.owners or edge.owners.size() != 2: continue
		var other: Dictionary = on_level[edge.owners[0]]
		var width := 1.25 if platform or is_platform(other) else 2.0
		if edge.a.distance_to(edge.b) >= width - 0.001: return ""
	return "Примкните к соседней комнате или площадке краем от %s м." % ("1,25" if platform else "2")


static func exterior_edges(rooms: Array, level: int) -> Array:
	return _wall_edges(rooms).filter(func(edge: Dictionary): return edge.level == level and edge.owners.size() == 1)


static func room_window(rooms: Array, edge: Dictionary) -> Dictionary:
	for window: Dictionary in rooms[edge.owners[0]].get("windows", []):
		if _same_wall_span(window, edge): return window
	return {}


static func window_layout_error(rooms: Array, depth: float, storeys := PackedFloat32Array()) -> String:
	var peers := {}
	var walls := {}
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		if not room.has("windows"): continue
		var level: int = room.get("level", 0)
		if not walls.has(level): walls[level] = exterior_edges(rooms, level)
		for window: Dictionary in room.windows:
			var match_index: int = walls[level].find_custom(func(edge: Dictionary):
				return edge.owners[0] == index and _same_wall_span(window, edge) and exterior_exit(rooms, edge).is_empty())
			if match_index < 0: return "Окну нужна прежняя наружная стена. Перенеси или убери окно перед правкой стены."
			var edge: Dictionary = walls[level][match_index]
			var opening: Dictionary = window.opening
			if not Plot.opening_fits(opening, room_height(level, depth, storeys)) or not Plot.opening_position_fits(opening, edge.a.distance_to(edge.b)):
				return "Проём окна не помещается в стене."
			var peer: String = opening.daylight.get("peer", "")
			if not peer.is_empty():
				if peers.has(peer): return "Это фасадное окно уже связано с другой комнатой."
				peers[peer] = true
	return ""


static func balcony_edges(rooms: Array, level: int) -> Array:
	return exterior_edges(rooms, level)


static func balcony_exit(rooms: Array, edge: Dictionary) -> Dictionary:
	return exterior_exit(rooms, edge)


static func exterior_exit(rooms: Array, edge: Dictionary) -> Dictionary:
	var key := BASEMENT_EXIT_KEY if edge.level == BASEMENT else "balcony_exit"
	var saved: Dictionary = rooms[edge.owners[0]].get(key, {})
	return saved if not saved.is_empty() and _same_wall_span(saved, edge) else {}


static func balcony_exit_error(rooms: Array, profiles := {}) -> String:
	var blocked: Array = []
	for hole in stair_holes(profiles, 0): blocked.append(_rect_outline(hole))
	for stair: Dictionary in profiles.get(1, []): blocked.append(stair.bottom)
	return _exterior_exit_error(rooms, 1, "balcony_exit", blocked)


static func basement_exit_error(rooms: Array, profiles := {}) -> String:
	var blocked: Array = []
	for stair: Dictionary in profiles.get(BASEMENT, []): blocked.append(stair.bottom)
	for stair: Dictionary in profiles.get(BASEMENT - 1, []): blocked.append(stair.top)
	return _exterior_exit_error(rooms, BASEMENT, BASEMENT_EXIT_KEY, blocked)


static func _exterior_exit_error(rooms: Array, level: int, key: String, blocked: Array) -> String:
	if not rooms.any(func(room: Dictionary): return room.has(key)): return ""
	var edges := exterior_edges(rooms, level)
	var ids := {}
	for room in rooms:
		var exit: Dictionary = room.get(key, {})
		if exit.is_empty(): continue
		if ids.has(exit.id): return "Этот вход уже связан с другой комнатой."
		ids[exit.id] = true
		var index := edges.find_custom(func(edge: Dictionary): return rooms[edge.owners[0]] == room and _same_wall_span(exit, edge))
		if index < 0: return "Сохрани наружную стену с выходом или убери выход перед правкой."
		var edge: Dictionary = edges[index]
		var a: Vector2 = edge.a
		var b: Vector2 = edge.b
		var options := balcony_opening(exit, a.distance_to(b))
		if not Plot.opening_position_fits(options, a.distance_to(b)): return "Дверь не помещается на стене."
		var along := a.direction_to(b)
		var inward := partition_normal(edge)
		if not Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + inward * 0.02, outline(room)): inward = -inward
		var at := a + along * float(options.center)
		var half := along * (float(options.width) * 0.5)
		var approach := PackedVector2Array([at - half + inward * 0.02, at + half + inward * 0.02, at + half + inward * 1.1, at - half + inward * 1.1])
		if not Geometry2D.clip_polygons(approach, outline(room)).is_empty():
			return "Оставь место для подхода к двери внутри комнаты."
		for obstruction: PackedVector2Array in blocked:
			if not Geometry2D.intersect_polygons(approach, obstruction).is_empty():
				return "Выход упирается в лестницу или площадку."
		for item: Dictionary in room.items:
			if not blocks_floor(item): continue
			var size := item_bounds(item)
			var box := Rect2(item_origin(item, room) - size * 0.5, size)
			if not Geometry2D.intersect_polygons(approach, _rect_outline(box)).is_empty():
				return "Мебель перекрывает подход к двери."
	return ""


static func balcony_opening(exit: Dictionary, span: float) -> Dictionary:
	return {"center": float(exit.station) * span, "width": PORTAL_WIDTH, "height": PASSAGE_HEIGHT, "bottom": 0.0, "casing": true}


static func storey_layout(upper_layout: Dictionary, level: int) -> Dictionary:
	if level == 1: return upper_layout
	return upper_layout.get("higher_storeys", {}).get(level, {})


static func shell_at(level: int, shell: PackedVector2Array, upper_layout := {}) -> PackedVector2Array:
	return storey_layout(upper_layout, level).get("walls", shell)


static func round_tower_room_plan(shell: PackedVector2Array, center: Vector2, facing: Vector2,
		half_hall: float, storeys: PackedFloat32Array, doors: bool) -> Dictionary:
	var extent := bounds(shell).size.length() + 1.0
	var frame := Transform2D(facing.angle(), center)
	var rooms: Array = []
	for level in storeys.size():
		for span: Vector2 in [Vector2(-half_hall, half_hall), Vector2(-extent, -half_hall), Vector2(half_hall, extent)]:
			var zone := frame * _rect_outline(Rect2(-extent, span.x, 2.0 * extent, span.y - span.x))
			var clipped := Geometry2D.intersect_polygons(zone, shell)
			if clipped.size() != 1: return {"error": "Боковые комнаты не помещаются вокруг лестницы."}
			rooms.append({"level": level, "points": clipped[0], "items": [], "ceiling": 0, "floor": 0,
				"height_m": room_height(level, STOREY_HEIGHT, storeys)})
		if not doors: continue
		for wall: Dictionary in partitions(rooms, level):
			var options := passage_options(rooms, wall).merged({"door": 1}, true)
			var sweep := door_sweep(wall, options)
			if absf((bounds(sweep).get_center() - center).dot(facing.orthogonal())) < half_hall:
				options.swing = 1
			var issue := set_passage(rooms, wall, options)
			if not issue.is_empty(): return {"error": issue}
	return {"rooms": rooms}


static func build(rooms: Array, stair := {}, basement := {}, shell := PackedVector2Array(),
		storeys := PackedFloat32Array(), upper_layout := {}, roof_open := false, floor_only := false) -> Node3D:
	if not shell.is_empty() or not stair.is_empty() or not basement.is_empty() or not storeys.is_empty():
		return _build_contour_rooms(rooms, stair, basement, shell, storeys, upper_layout, roof_open, floor_only)
	for room in rooms:
		if room.has("points") or room.has("passages") or room.has("windows") or int(room.get("level", 0)) != 0:
			return _build_contour_rooms(rooms)
	return _build_rectangular_rooms(rooms)


static func room_access_error(rooms: Array, shell: PackedVector2Array, layout: Dictionary, landings := {}) -> String:
	var spiral: Dictionary = layout.get("tower_spiral", {})
	if spiral.is_empty() and landings.is_empty(): return ""
	for wall: Dictionary in _wall_edges(rooms):
		var zones: Array = landings.get(wall.level, [])
		if spiral.is_empty() and zones.is_empty(): continue
		if wall.level < 0 or (wall.owners.size() == 1 and _on_shell(wall, shell_at(wall.level, shell, layout))):
			continue
		var options := passage_options(rooms, wall) if _has_passage(wall) else {}
		var issue := wall_access_error(wall, options, spiral, zones)
		if not issue.is_empty(): return issue
	return ""


static func wall_access_error(wall: Dictionary, options: Dictionary, spiral: Dictionary, landings: Array) -> String:
	if spiral.is_empty() and landings.is_empty(): return ""
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var sweep := door_sweep(wall, options)
	if not spiral.is_empty():
		var center: Vector2 = spiral.center
		var radius := float(spiral.radius) + TowerStair.EDGE_CLEARANCE + 0.14
		if Geometry2D.get_closest_point_to_segment(center, a, b).distance_to(center) < radius:
			return "Перегородка перекрывает винтовую лестницу. Отодвинь её от площадки."
		if not sweep.is_empty() and _wall_clearance(sweep, center) < radius:
			return "Дверь открывается на винтовую лестницу. Смести проём или измени сторону открывания."
	if landings.is_empty(): return ""
	var strip := stair_strip(a, b, a.direction_to(b).orthogonal() * 0.09)
	for zone: PackedVector2Array in landings:
		if not Geometry2D.intersect_polygons(strip, zone).is_empty():
			return "Перегородка перекрывает выход из перехода между корпусами."
		if not sweep.is_empty() and not Geometry2D.intersect_polygons(sweep, zone).is_empty():
			return "Дверь открывается поперёк выхода из перехода между корпусами."
	return ""


static func _build_contour_rooms(rooms: Array, stair := {}, basement := {}, shell := PackedVector2Array(),
		storeys := PackedFloat32Array(), upper_layout := {}, roof_open := false, floor_only := false) -> Node3D:
	var profiles := stair_profiles(rooms, stair, basement, storeys)
	if profiles.has("error"): return null
	var opening: PackedVector2Array = upper_layout.get("opening", PackedVector2Array())
	var spiral: Dictionary = upper_layout.get("tower_spiral", {})
	var roof_landing := upper_layout.has("roof_landing")
	if not spiral.is_empty() and (not opening.is_empty() or not all_stair_profiles(profiles).is_empty()): return null
	if not floor_opening_error(opening, rooms, profiles).is_empty(): return null
	var hall := _opening_room(rooms, opening, 0, 0.20) if not opening.is_empty() else -1
	var depth: float = basement.get("depth", STOREY_HEIGHT)
	var root := Node3D.new()
	root.name = NAME
	root.set_meta(PLAN_META, rooms)
	if not stair.is_empty(): root.set_meta(STAIR_META, stair.duplicate(true))
	if not basement.is_empty(): root.set_meta(BASEMENT_META, basement.duplicate(true))
	for i in rooms.size():
		var room: Dictionary = rooms[i]
		var points := outline(room)
		var rect := bounds(points)
		var piece := Node3D.new()
		piece.name = "Комната%d" % (i + 1)
		var level := int(room.get("level", 0))
		var ceiling_y: float = room.get("height_m", room_height(level, depth, storeys))
		if i == hall:
			ceiling_y = room_height(0, depth, storeys)
			piece.set_meta(BasementView.HALL_ROOM_META, true)
		piece.position = Vector3(rect.position.x, level_height(level, depth, storeys), rect.position.y)
		root.add_child(piece)
		var floor_holes := _room_stair_holes(profiles.get(level - 1, []), i, 1, rect.position)
		var ceiling_holes := _room_stair_holes(profiles.get(level, []), i, 0, rect.position)
		var shared_deck := not storey_layout(upper_layout, level).is_empty()
		var open_top := roof_open and level == maxi(0, storeys.size() - 1)
		var local_opening := Transform2D(0, -rect.position) * opening if level in [0, 1] else PackedVector2Array()
		if room.has("points") or level < 0 or not floor_holes.is_empty() or not ceiling_holes.is_empty() or shared_deck or open_top or i == hall:
			for j in points.size(): points[j] -= rect.position
			var tower_cut := spiral.merged({"center": Vector2(spiral.center) - rect.position}, true) if not spiral.is_empty() else {}
			var floors := parts_around_opening(points, floor_holes, local_opening if level == 1 else PackedVector2Array())
			if level > 0 and not tower_cut.is_empty(): floors = TowerStair.floor_parts(points, tower_cut)
			var ceilings: Array = []
			if not is_platform(room) and not open_top:
				if not tower_cut.is_empty() and (level < storeys.size() - 1 or roof_landing):
					ceilings = TowerStair.floor_parts(points, tower_cut)
				else:
					ceilings = parts_around_opening(points, ceiling_holes, local_opening if i == hall else PackedVector2Array())
			var floor_tint: Color = FLOOR_COLORS[room.floor]
			var material := Plot.wall_finish(floor_tint.darkened(0.3), 0, 1.0)
			var phase: Vector2 = room.get("floor_origin", rect.position) - rect.position
			for part in floors:
				if not shared_deck:
					var floor := Plot.make_polygon_slab("Пол", part, -FLOOR_THICKNESS_M, 0.0, material)
					if floor == null:
						root.free()
						return null
					piece.add_child(floor, true)
				piece.add_child(_floor_covering(part, room, phase), true)
			for part in ceilings:
				piece.add_child(_ceiling_covering(part, room, phase, ceiling_y), true)
		else:
			var surfaces := StaticBody3D.new()
			piece.add_child(surfaces)
			_build_surfaces(surfaces, rect.size, room, rect.position)
		for item in room.items: piece.add_child(make_item(item, ceiling_y), true)
		for item: Dictionary in room.get("wall_items", []):
			var mount := make_wall_item(piece, item)
			if mount != null: piece.add_child(mount, true)
	if floor_only: return root
	for level in range(1, maxi(2, storeys.size())):
		var layout := storey_layout(upper_layout, level)
		if layout.is_empty(): continue
		var deck := make_shared_upper_deck(layout, stair_holes(profiles, level - 1),
			level_height(level, depth, storeys), level, spiral)
		if deck == null:
			root.free()
			return null
		root.add_child(deck)
	var walls := Node3D.new()
	walls.name = "Стены"
	root.add_child(walls)
	var neighbors: Array[Node3D] = []
	var edges := _wall_edges(rooms)
	if not saved_passage_error(rooms, edges).is_empty():
		root.free()
		return null
	var partitions := {}
	for index in edges.size():
		var edge: Dictionary = edges[index]
		var shared: bool = edge.owners.size() == 2
		if not shared and edge.level >= 0 and _on_shell(edge, shell_at(edge.level, shell, upper_layout)): continue
		var passage := _has_passage(edge)
		var exit := exterior_exit(rooms, edge) if not shared and edge.level in [BASEMENT, 1] else {}
		var options := passage_options(rooms, edge) if passage else {}
		var kind := Plot.WALL_PASSAGE if passage else Plot.WALL_SOLID
		if not exit.is_empty():
			options = balcony_opening(exit, edge.a.distance_to(edge.b))
			kind = Plot.WALL_DOOR
		elif not shared:
			var window := room_window(rooms, edge)
			if not window.is_empty():
				options = window.opening
				kind = Plot.WALL_WINDOW
		# The same mesh and collider serve both rooms.
		var y := level_height(edge.level, depth, storeys)
		var flat := func(point: Vector2) -> Vector3: return Vector3(point.x, y, point.y)
		var wall := Plot.make_wall(edge.a, edge.b, kind,
			flat, 1.0, y, false, neighbors, options, DEFAULT_WALL_COLOR, 0, 0.18, null, 0.001, room_height(edge.level, depth, storeys))
		if wall == null:
			root.free()
			return null
		wall.name = "Перегородка" if shared else "НаружнаяСтена"
		wall.set_meta(&"_ember_room_owners", edge.owners)
		if int(options.get("door", 0)) > 0: add_swing_door(wall, options)
		if not exit.is_empty():
			var side := 1.0 if partition_owner(rooms, edge, 1.0) >= 0 else -1.0
			var frame := Transform3D(Basis(Vector3.UP, PI if side < 0.0 else 0.0), Vector3(options.center, 0, side * 0.08))
			if edge.level == BASEMENT:
				add_exit_transition(wall, frame, exit, true, "На улицу", "ВыходИзЦоколя", "ТочкаЦоколя")
			else:
				add_balcony_transition(wall, frame, exit, true)
		walls.add_child(wall, true)
		neighbors.append(wall)
		if shared: partitions[index] = wall
	for index: int in partitions:
		_apply_partition_finishes(partitions[index], rooms, edges[index])
	for edge: Dictionary in platform_edges(rooms):
		_add_platform_rail(root.get_child(edge.owners[0]), edge, platform_rail_style(rooms, edge))
	for profile in all_stair_profiles(profiles): _add_interior_stair(root, profile)
	if not spiral.is_empty():
		for level in range(storeys.size() - 1):
			root.add_child(TowerStair.flight(spiral, level_height(level, depth, storeys), storeys[level]), true)
		if roof_landing:
			var last := storeys.size() - 1
			var rise := storeys[last] + float(upper_layout.roof_landing)
			root.add_child(TowerStair.flight(spiral, level_height(last, depth, storeys), rise), true)
	if lowest_level(rooms) < 0:
		root.set_script(BasementView)
		root.set_meta(BasementView.FLOOR_META, level_height(lowest_level(rooms), depth))
	return root


static func _on_shell(edge: Dictionary, shell: PackedVector2Array) -> bool:
	var start: Vector2 = edge.a
	var direction := start.direction_to(edge.b)
	var length := start.distance_to(edge.b)
	var spans: Array[Vector2] = []
	for i in shell.size():
		var a := shell[i] - start
		var b := shell[(i + 1) % shell.size()] - start
		if maxf(absf(a.cross(direction)), absf(b.cross(direction))) >= 0.015: continue
		var first := a.dot(direction)
		var last := b.dot(direction)
		var span := Vector2(minf(first, last), maxf(first, last))
		if span.y >= 0.0 and span.x <= length: spans.append(span)
	spans.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var covered := 0.0
	for span in spans:
		if span.x > covered + 0.015: break
		covered = maxf(covered, span.y)
		if covered >= length - 0.015: return true
	return false


static func _add_platform_rail(piece: Node3D, edge: Dictionary, style: int) -> void:
	var a: Vector2 = edge.a
	var b: Vector2 = edge.b
	var along := a.direction_to(b)
	var panel := StaticBody3D.new()
	panel.name = "Ограждение"
	panel.position = Vector3(a.x - piece.position.x, -Plot.BALCONY_TOP, a.y - piece.position.z)
	panel.rotation.y = -atan2(along.y, along.x)
	piece.add_child(panel, true)
	var styles := [Plot.RAIL_WOOD, Plot.RAIL_METAL, Plot.RAIL_STONE]
	Plot.add_railings(panel, [[Vector2.ZERO, Vector2(a.distance_to(b), 0.0)]], 1.0, styles[style])


static func _room_stair_holes(profiles: Array, room: int, side: int, origin: Vector2) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	for profile: Dictionary in profiles:
		if profile.owners[side] != room: continue
		for cut in stair_profile_holes(profile):
			var hole := cut
			hole.position -= origin
			holes.append(hole)
	return holes


static func _apply_partition_finishes(wall: Node3D, rooms: Array, edge: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var finish := partition_finish(rooms, edge, partition_owner(rooms, edge, side))
		if finish == 0: continue
		var material := Plot.wall_finish(Facade.FINISH_COLORS[finish - 1], 0, 1.0)
		var layer := Facade.finish_surface(wall, side, material)
		if layer != null: wall.add_child(layer)


static func door_sweep(wall: Dictionary, options: Dictionary) -> PackedVector2Array:
	if int(options.get("door", 0)) == 0: return PackedVector2Array()
	var a: Vector2 = wall.a
	var direction := a.direction_to(wall.b)
	var side := 1.0 if int(options.get("swing", 0)) == 0 else -1.0
	var leaf_width := float(options.width) - 2.0 * (Plot.OPENING_BORDER + DOOR_GAP)
	var hinge := a + direction * (float(options.center) - side * leaf_width * 0.5)
	var sweep := PackedVector2Array([hinge])
	for i in range(9):
		sweep.append(hinge + (direction * side).rotated(-PI * 0.5 * i / 8.0) * leaf_width)
	return sweep


static func add_swing_door(wall: Node3D, options: Dictionary) -> EmberInteract:
	var entry := EmberInteract.new()
	entry.name = "МежкомнатнаяДверь"
	entry.door_prompt = "Открыть дверь"
	entry.swing_open_seconds = 0.35
	entry.position = Vector3(options.center, 0.0, 0.0)
	entry.rotation.y = PI if int(options.swing) == 1 else 0.0
	entry.collision_layer = 0
	entry.monitoring = false
	wall.add_child(entry)
	var reach := CollisionShape3D.new()
	reach.name = "Shape"
	var zone := BoxShape3D.new()
	zone.size = Vector3(float(options.width) - 2.0 * Plot.OPENING_BORDER, 1.25, 0.18)
	reach.position.y = 0.625
	reach.shape = zone
	entry.add_child(reach)
	var width := zone.size.x - 2.0 * DOOR_GAP
	var height := float(options.height) - Plot.OPENING_BORDER - DOOR_GAP * 2.0
	var leaf := AnimatableBody3D.new()
	leaf.name = "SwingLeaf"
	leaf.position.x = -width * 0.5
	leaf.sync_to_physics = false
	entry.add_child(leaf)
	var color: Color = DOOR_COLORS[clampi(int(options.door) - 1, 0, DOOR_COLORS.size() - 1)]
	var material := Plot.wall_finish(color, 14, 1.0)
	Plot.add_wall_box(leaf, "Полотно", Vector3(0, DOOR_GAP, -0.026), Vector3(width, height, 0.026), material, 1.0)
	var inset := Plot.wall_finish(color.darkened(0.14), 14, 1.0)
	var brass := Plot.wall_finish(Color("a88751"), 0, 1.0)
	for side: float in [-1.0, 1.0]:
		var name := "Снаружи" if side > 0.0 else "Изнутри"
		var z := side * 0.026
		Plot.add_wall_box(leaf, "Филёнка" + name, Vector3(0.105, 0.22, z - 0.007),
			Vector3(width - 0.105, height - 0.20, z + 0.007), inset, 1.0, false)
		Plot.add_wall_box(leaf, "Ручка" + name, Vector3(width - 0.16, 0.91, z - 0.018),
			Vector3(width - 0.065, 0.946, z + 0.018), brass, 1.0, false)
	return entry


static func animate_facade_door(wall: Node3D, options: Dictionary) -> bool:
	var body := wall.get_node("Wall") as StaticBody3D
	var panel := body.get_node_or_null("DoorPanel") as MeshInstance3D
	if options.get("double_leaf", false) or panel == null or not body.has_node("DoorPanelShape"): return false
	var bounds := body.transform * panel.transform * panel.get_aabb()
	var entry := EmberInteract.new()
	entry.name = "НаружнаяДверь"
	entry.door_prompt = "Открыть дверь"
	entry.swing_open_seconds = 0.35
	entry.swing_open_degrees = -90.0
	entry.collision_layer = 0
	entry.monitoring = false
	entry.position.x = options.center
	wall.add_child(entry)
	var reach := CollisionShape3D.new()
	reach.name = "Shape"
	var volume := BoxShape3D.new()
	volume.size = Vector3(options.width, 1.3, 0.35)
	reach.position.y = 0.65
	reach.shape = volume
	entry.add_child(reach)
	var leaf := AnimatableBody3D.new()
	leaf.name = "SwingLeaf"
	leaf.sync_to_physics = false
	# The handle is on the left. Swing inward around the opposite, inner edge.
	if options.has("asset_hinge"):
		var hinge: Vector3 = options.asset_hinge
		leaf.position = Vector3(hinge.x, float(options.bottom) + hinge.y, hinge.z)
		if hinge.x < 0.0: entry.swing_open_degrees = 90.0
	else:
		leaf.position = Vector3(bounds.end.x - entry.position.x, 0.0, bounds.position.z)
	entry.add_child(leaf)
	for part in body.get_children():
		var title := str(part.name)
		if title not in ["DoorPanel", "DoorPanelShape", str(Facade.DOOR_INSERT)] \
				and not title.begins_with("InnerHandle") and not title.begins_with("OuterHandle"):
			continue
		var from := body.transform * (part as Node3D).transform
		part.owner = null
		body.remove_child(part)
		leaf.add_child(part)
		part.transform = (entry.transform * leaf.transform).affine_inverse() * from
	return true


static func _polygon_floor_pattern(points: PackedVector2Array, style: int, phase: Vector2) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := Plot.wall_finish(Color.WHITE, 0, 1.0)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	var rect := bounds(points)
	var cell_y := 0.36 if style == 0 else 1.0
	var cell_x := 1.0
	var tint: Color = FLOOR_COLORS[style]
	var first_column := floori((rect.position.x - phase.x) / cell_x) if style != 0 else 0
	var last_column := ceili((rect.end.x - phase.x) / cell_x) if style != 0 else 1
	for row in range(floori((rect.position.y - phase.y) / cell_y), ceili((rect.end.y - phase.y) / cell_y)):
		for column in range(first_column, last_column):
			var x := phase.x + column * cell_x if style != 0 else rect.position.x - 0.01
			var z := phase.y + row * cell_y
			var right := x + cell_x - 0.008 if style != 0 else rect.end.x + 0.01
			var end := z + cell_y - 0.008
			var tile := PackedVector2Array([Vector2(x,z), Vector2(right,z), Vector2(right,end), Vector2(x,end)])
			for part in Geometry2D.intersect_polygons(points, tile):
				var triangles := Geometry2D.triangulate_polygon(part)
				surface.set_color(tint if posmod(row + column, 2) == 0 else tint.lightened(0.06))
				for index in triangles:
					var at: Vector2 = part[index]
					surface.set_uv(at)
					surface.add_vertex(Vector3(at.x, 0.001, at.y))
	surface.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = "ПокрытиеПола"
	visual.mesh = surface.commit()
	return visual


static func covering_materials(kind: String) -> Array:
	var ids := CEILING_MATERIALS if kind == "ceiling" else FLOOR_MATERIALS
	return ids.map(func(id: int): return Plot.WALL_FINISHES[id])


static func upper_floor_materials() -> Array:
	return covering_materials("floor") + [Plot.WALL_FINISHES[6]]


static func upper_floor_regions(deck: PackedVector2Array, walls: PackedVector2Array,
		patch := PackedVector2Array()) -> Dictionary:
	var zones := PavingMesh.partition(PavingMesh.triangles(deck), walls)
	var inside: Array[PackedVector2Array] = zones.inside
	var outside: Array[PackedVector2Array] = zones.outside
	var custom: Array[PackedVector2Array] = []
	if not patch.is_empty():
		var room_cut := PavingMesh.partition(inside, patch)
		var terrace_cut := PavingMesh.partition(outside, patch)
		custom.append_array(room_cut.inside)
		custom.append_array(terrace_cut.inside)
		inside = room_cut.outside
		outside = terrace_cut.outside
	return {"interior": inside, "terrace": outside, "custom": custom}


static func make_upper_floor_slab(title: String, deck: PackedVector2Array, walls: PackedVector2Array,
		finish: Dictionary, height: float, frame := Transform2D.IDENTITY) -> Node3D:
	var neutral := Plot.wall_finish(Color("beb29a"), 0, 1.0)
	var top_regions: Array[Dictionary] = []
	if not finish.is_empty():
		var inverse := frame.affine_inverse()
		var patch: PackedVector2Array = finish.get("points", PackedVector2Array()) if finish.has("custom") else PackedVector2Array()
		var regions := upper_floor_regions(deck, walls, frame * patch)
		var materials := upper_floor_materials()
		for zone in regions:
			if regions[zone].is_empty(): continue
			var path: String = finish.get(zone, "")
			var index := materials.find_custom(func(item: Dictionary): return item.texture == path)
			var material := neutral
			var uv := Callable()
			if index >= 0:
				var profile: Dictionary = materials[index]
				material = Plot.wall_finish(Color.WHITE, 0, 1.0)
				material.albedo_texture = load(profile.texture) as Texture2D
				var repeat: float = profile.repeat_m
				uv = func(point: Vector2) -> Vector2: return (inverse * point) / repeat
			top_regions.append({"parts": regions[zone], "material": material, "uv": uv})
	return Plot.make_polygon_slab(title, deck, height - Plot.FLOOR_TOP_M,
		height + FLOOR_FINISH_THICKNESS, neutral, Callable(), top_regions)


static func covering_key(kind: String) -> StringName:
	return StringName(kind + "_covering")


static func floor_underlay(style: int) -> StandardMaterial3D:
	var color: Color = FLOOR_COLORS[style]
	return Plot.wall_finish(color.darkened(0.3), 0, 1.0)


static func covering_visuals(rooms: Array, index: int, profiles: Dictionary, kind: String, depth: float,
		opening := PackedVector2Array(), storeys := PackedFloat32Array(), upper_layout := {}) -> Array[MeshInstance3D]:
	var room: Dictionary = rooms[index]
	if kind == "ceiling" and is_platform(room): return []
	var points := outline(room)
	var origin := bounds(points).position
	for i in points.size(): points[i] -= origin
	var phase: Vector2 = room.get("floor_origin", origin) - origin
	var level: int = room.get("level", 0)
	var ceiling := kind == "ceiling"
	var side := 0 if ceiling else 1
	var holes := _room_stair_holes(profiles.get(level if ceiling else level - 1, []), index, side, origin)
	var cuts_ceiling := ceiling and level == 0 and not opening.is_empty() and _opening_room(rooms, opening, 0, 0.20) == index
	var cut := Transform2D(0, -origin) * opening if cuts_ceiling or (not ceiling and level == 1) else PackedVector2Array()
	var height := room_height(level, depth, storeys)
	if not cuts_ceiling: height = room.get("height_m", height)
	var visuals: Array[MeshInstance3D] = []
	var parts := parts_around_opening(points, holes, cut)
	var spiral: Dictionary = upper_layout.get("tower_spiral", {})
	var at_shaft := (level < storeys.size() - 1 or upper_layout.has("roof_landing")) if ceiling else level > 0
	if not spiral.is_empty() and at_shaft:
		parts = TowerStair.floor_parts(points, spiral.merged({"center": Vector2(spiral.center) - origin}, true))
	for part in parts:
		if ceiling: visuals.append(_ceiling_covering(part, room, phase, height))
		else: visuals.append(_floor_covering(part, room, phase))
	return visuals


static func make_shared_upper_deck(layout: Dictionary, holes: Array[Rect2], y: float, level := 1, spiral := {}) -> Node3D:
	var deck := Node3D.new()
	deck.name = "ПерекрытиеВторогоЭтажа" if level == 1 else ("ПерекрытиеТретьегоЭтажа" if level == 2 else "ПерекрытиеЭтажа%d" % (level + 1))
	deck.position.y = y
	var material := Plot.wall_finish(Color("beb29a"), 0, 1.0)
	var finish: Dictionary = layout.get("finish", {})
	var opening: PackedVector2Array = layout.get("opening", PackedVector2Array())
	var parts := parts_around_opening(layout.deck, holes, opening) if spiral.is_empty() else TowerStair.floor_parts(layout.deck, spiral)
	for polygon in parts:
		var slab := Plot.make_polygon_slab("Настил", polygon, -Plot.FLOOR_TOP_M, 0.0, material) if finish.is_empty() \
			else make_upper_floor_slab("Настил", polygon, layout.walls, finish, 0.0)
		if slab == null:
			deck.free()
			return null
		deck.add_child(slab, true)
	if not opening.is_empty():
		deck.set_meta(BasementView.GALLERY_DECK_META, true)
		for i in opening.size():
			_add_platform_rail(deck, {"a": opening[i], "b": opening[(i + 1) % opening.size()]}, 1)
	if not spiral.is_empty():
		Plot.add_rounded_railing(deck, TowerStair.landing_edge(spiral), 0.0)
	return deck


static func _covering_texture(room: Dictionary, kind: String) -> Texture2D:
	var profile: Dictionary = room.get(covering_key(kind), {})
	var path: String = profile.get("texture", "")
	return ResourceLoader.load(path, "Texture2D") as Texture2D if not path.is_empty() and ResourceLoader.exists(path, "Texture2D") else null


static func _floor_covering(points: PackedVector2Array, room: Dictionary, phase: Vector2) -> MeshInstance3D:
	var texture := _covering_texture(room, "floor")
	if texture == null: return _polygon_floor_pattern(points, int(room.floor), phase)
	return _textured_covering(points, 0.001, texture, room[covering_key("floor")], phase, false)


static func _ceiling_covering(points: PackedVector2Array, room: Dictionary, phase: Vector2, height: float) -> MeshInstance3D:
	var texture := _covering_texture(room, "ceiling")
	var profile: Dictionary = room.get(covering_key("ceiling"), {})
	var tint: Color = CEILING_COLORS[room.ceiling] if texture == null else Color.WHITE
	# Ceiling finish is a separate inward face below the structural roof underside.
	return _textured_covering(points, height - 0.012, texture, profile, phase, true, tint)


static func _textured_covering(points: PackedVector2Array, height: float, texture: Texture2D,
		profile: Dictionary, phase: Vector2, ceiling: bool, tint := Color.WHITE) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := Plot.wall_finish(tint, 0, 1.0)
	material.albedo_texture = texture
	surface.set_material(material)
	var repeat := clampf(float(profile.get("repeat_m", 1.0)), COVER_REPEAT_MIN, COVER_REPEAT_MAX)
	var angle := deg_to_rad(-float(profile.get("angle_deg", 0.0)))
	var triangles := Geometry2D.triangulate_polygon(points)
	for i in triangles.size():
		var point := points[triangles[triangles.size() - i - 1 if ceiling else i]]
		surface.set_uv((point - phase).rotated(angle) / repeat)
		surface.add_vertex(Vector3(point.x, height, point.y))
	surface.generate_normals()
	var result := MeshInstance3D.new()
	result.name = "Потолок" if ceiling else "ПокрытиеПола"
	result.mesh = surface.commit()
	if ceiling: result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result


static func _build_rectangular_rooms(rooms: Array) -> Node3D:
	var root := Node3D.new()
	root.name = NAME
	root.set_meta(PLAN_META, rooms)
	var edges := {}
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		var rect: Rect2i = room.bounds
		var piece := StaticBody3D.new()
		piece.name = "Комната%d" % (index + 1)
		piece.position = Vector3(rect.position.x, 0.0, rect.position.y)
		root.add_child(piece)
		_build_surfaces(piece, Vector2(rect.size), room, Vector2(rect.position))
		for item in room.items:
			piece.add_child(make_item(item), true)
		for item: Dictionary in room.get("wall_items", []):
			var mount := make_wall_item(piece, item)
			if mount != null: piece.add_child(mount, true)
		for x in range(rect.position.x, rect.end.x):
			_mark_edge(edges, Vector3i(0, rect.position.y, x), index)
			_mark_edge(edges, Vector3i(0, rect.end.y, x), index)
		for z in range(rect.position.y, rect.end.y):
			_mark_edge(edges, Vector3i(1, rect.position.x, z), index)
			_mark_edge(edges, Vector3i(1, rect.end.x, z), index)
	_build_walls(root, edges, rooms)
	return root


static func _mark_edge(edges: Dictionary, key: Vector3i, room: int) -> void:
	if not edges.has(key): edges[key] = []
	edges[key].append(room)


static func _build_walls(root: Node3D, edges: Dictionary, rooms: Array) -> void:
	var walls := Node3D.new()
	walls.name = "Стены"
	root.add_child(walls)
	var material := Plot.wall_finish(DEFAULT_WALL_COLOR, 0, 1.0)
	var keys := edges.keys()
	keys.sort()
	for key: Vector3i in keys:
		if not edges.has(key): continue
		var owners: Array = edges[key]
		var end := key.z
		while edges.get(Vector3i(key.x, key.y, end), []) == owners:
			edges.erase(Vector3i(key.x, key.y, end))
			end += 1
		var body := StaticBody3D.new()
		body.name = "Перегородка" if owners.size() == 2 else "НаружнаяСтена"
		body.position = Vector3(key.z, 0, key.y) if key.x == 0 else Vector3(key.y, 0, key.z)
		body.rotation.y = 0.0 if key.x == 0 else -PI * 0.5
		walls.add_child(body, true)
		var length := float(end - key.z)
		if owners.size() == 2 and length >= 2.0:
			var from := (length - PORTAL_WIDTH) * 0.5
			var to := from + PORTAL_WIDTH
			_wall_box(body, "PlasterLeft", 0, from, 0, material)
			_wall_box(body, "PlasterRight", to, length, 0, material)
			_wall_box(body, "Перемычка", from, to, 2.18, material)
			var trim := Plot.wall_finish(Color("805b3f"), 0, 1.0)
			Plot.add_wall_box(body, "Рама", Vector3(from - 0.04, 2.16, -0.12), Vector3(to + 0.04, 2.23, 0.12), trim, 1.0, false)
		else:
			_wall_box(body, "Plaster", 0, length, 0, material)
		if owners.size() != 2: continue
		var a := Vector2(body.position.x, body.position.z)
		var b := a + (Vector2.RIGHT if key.x == 0 else Vector2.DOWN) * length
		var edge := {"a": a, "b": b, "owners": owners}
		if not owners.any(func(owner: int): return partition_finish(rooms, edge, owner) > 0): continue
		var wall := Node3D.new()
		wall.name = "Перегородка"
		wall.transform = body.transform
		wall.set_meta(Plot.WALL_DEPTH_META, 0.18)
		wall.set_meta(&"_ember_room_owners", owners)
		walls.remove_child(body)
		walls.add_child(wall, true)
		body.name = "Wall"
		body.transform = Transform3D.IDENTITY
		wall.add_child(body)
		_apply_partition_finishes(wall, rooms, edge)


static func _wall_box(body: Node3D, title: String, first: float, last: float, low: float, material: Material) -> void:
	Plot.add_wall_box(body, title, Vector3(first, low, -0.09), Vector3(last, HEIGHT, 0.09), material, 1.0)


static func _build_surfaces(body: Node3D, size: Vector2, room: Dictionary, origin: Vector2) -> void:
	var floor_style: int = room.floor
	var points := _rect_outline(Rect2(Vector2.ZERO, size))
	var phase: Vector2 = room.get("floor_origin", origin) - origin
	Plot.add_wall_box(body, "Пол", Vector3(0, -0.15, 0), Vector3(size.x, -0.002, size.y), floor_underlay(floor_style), 1.0)
	if _covering_texture(room, "floor") != null:
		body.add_child(_floor_covering(points, room, phase))
	else:
		_add_rect_floor_tiles(body, size, floor_style)
	body.add_child(_ceiling_covering(points, room, phase, HEIGHT))


static func _add_rect_floor_tiles(body: Node3D, size: Vector2, floor_style: int) -> void:
	var floor_color: Color = FLOOR_COLORS[floor_style]
	var colors := [Plot.wall_finish(floor_color, 0, 1.0), Plot.wall_finish(floor_color.lightened(0.06), 0, 1.0)]
	var row_width := 0.36 if floor_style == 0 else 1.0
	var tile_width := size.x if floor_style == 0 else 1.0
	for row in ceili(size.y / row_width):
		var z := row * row_width
		var end := minf(size.y, z + row_width) - 0.008
		for column in ceili(size.x / tile_width):
			var x := column * tile_width
			var right := minf(size.x, x + tile_width) - 0.008
			Plot.add_wall_box(body, "Покрытие%d_%d" % [row, column], Vector3(x, -0.01, z), Vector3(right, 0, end),
				colors[(row + column) % 2], 1.0, false)


static func wall_items_error(rooms: Array, depth := STOREY_HEIGHT) -> String:
	var levels := {}
	for owner in rooms.size():
		var items: Array = rooms[owner].get("wall_items", [])
		if items.is_empty(): continue
		var level := int(rooms[owner].get("level", 0))
		if not levels.has(level): levels[level] = mount_walls(rooms, level)
		for index in items.size():
			var error := wall_item_error(rooms, owner, items[index], index, levels[level], depth)
			if not error.is_empty(): return error
	return ""


static func wall_item_error(rooms: Array, owner: int, item: Dictionary, skip: int, walls: Array,
		depth := STOREY_HEIGHT) -> String:
	var at: Vector2 = item.wall_at
	var normal: Vector2 = item.normal
	var size: Vector3 = item.size
	var height: float = item.height
	var room: Dictionary = rooms[owner]
	var ceiling: float = room.get("height_m", room_height(int(room.get("level", 0)), depth))
	if not at.is_finite() or not normal.is_normalized() or not size.is_finite() or size.x <= 0 or size.y <= 0 or size.z <= 0 \
			or not is_finite(height) or height - size.y * 0.5 < 0.10 or height + size.y * 0.5 > ceiling - 0.08:
		return "Настенная деталь не помещается по высоте."
	for wall: Dictionary in walls:
		if owner not in wall.owners: continue
		var n := partition_normal(wall)
		if absf(n.dot(normal)) < 0.999 or partition_owner(rooms, wall, signf(n.dot(normal))) != owner: continue
		if Geometry2D.get_closest_point_to_segment(at, wall.a, wall.b).distance_to(at) > 0.005: continue
		var a: Vector2 = wall.a
		var span: float = a.distance_to(wall.b)
		var station := a.distance_to(at)
		var rect := Rect2(station - size.x * 0.5, height - size.y * 0.5, size.x, size.y)
		if rect.position.x < 0.10 or rect.end.x > span - 0.10: continue
		var passage := passage_options(rooms, wall) if _has_passage(wall) else {}
		if wall.level in [BASEMENT, 1] and wall.owners.size() == 1:
			var exit := exterior_exit(rooms, wall)
			if not exit.is_empty(): passage = balcony_opening(exit, span)
		if wall.owners.size() == 1 and passage.is_empty():
			passage = room_window(rooms, wall).get("opening", {})
		if not passage.is_empty() and rect.intersects(Facade.opening_bounds(passage).grow(0.09)):
			return "Настенная деталь перекрывает проём."
		var direction := a.direction_to(wall.b)
		var items: Array = rooms[owner].get("wall_items", [])
		for i in items.size():
			if i == skip: continue
			var other: Dictionary = items[i]
			if normal.dot(other.normal) < 0.999 or absf(normal.dot(other.wall_at - at)) > 0.005: continue
			var center := Vector2(direction.dot(other.wall_at - a), other.height)
			var footprint := Vector2(other.size.x, other.size.y)
			if rect.grow(0.04).intersects(Rect2(center - footprint * 0.5, footprint)):
				return "Здесь уже есть настенная деталь."
		return ""
	return "Настенной детали нужна стена на прежнем месте. Перенеси или убери деталь перед изменением стены."


static func _wall_item_transform(room: Node3D, item: Dictionary) -> Transform3D:
	return wall_item_pose(item, Vector2(room.position.x, room.position.z))


static func wall_item_pose(item: Dictionary, origin := Vector2.ZERO) -> Transform3D:
	var at: Vector2 = item.wall_at - origin + item.normal * float(item.get("wall_offset", 0.092))
	var normal := Vector3(item.normal.x, 0, item.normal.y)
	var basis := Basis(Vector3.UP.cross(normal), Vector3.UP, normal)
	return Transform3D(basis, Vector3(at.x, item.height, at.y))


static func find_wall_item(room: Node3D, item: Dictionary) -> Node3D:
	var pose := _wall_item_transform(room, item)
	for mount: Node3D in room.find_children("НастеннаяДеталь*", "Node3D", false, false):
		if mount.transform.is_equal_approx(pose): return mount
	return null


static func make_wall_item(room: Node3D, item: Dictionary) -> Node3D:
	var mount := make_wall_item_model(item)
	if mount != null:
		mount.transform = _wall_item_transform(room, item)
	return mount


static func make_wall_item_model(item: Dictionary) -> Node3D:
	if not item.has("asset"):
		var shelf := Node3D.new()
		shelf.name = "НастеннаяДеталь"
		var wood := Plot.wall_finish(Color("90623e"), 0, 1.0)
		match int(item.get("variant", 0)):
			HOOKS_VARIANT:
				Plot.add_wall_box(shelf, "Планка", Vector3(-0.36, -0.045, 0), Vector3(0.36, 0.045, 0.035), wood, 1.0, false)
				for x in [-0.24, 0.0, 0.24]:
					Plot.add_wall_box(shelf, "Крючок", Vector3(x - 0.025, -0.04, 0.035),
						Vector3(x + 0.025, 0.025, 0.10), wood, 1.0, false)
				return shelf
			CUPBOARD_VARIANT:
				Plot.add_wall_box(shelf, "Корпус", Vector3(-0.52, -0.30, 0), Vector3(0.52, 0.30, 0.29), wood, 1.0, false)
				for x in [-0.48, 0.025]:
					Plot.add_wall_box(shelf, "Дверца", Vector3(x, -0.26, 0.29),
						Vector3(x + 0.455, 0.26, 0.33), wood, 1.0, false)
				return shelf
		Plot.add_wall_box(shelf, "Полка", Vector3(-0.36, 0.055, 0), Vector3(0.36, 0.12, 0.22), wood, 1.0, false)
		for x in [-0.27, 0.24]:
			Plot.add_wall_box(shelf, "Опора", Vector3(x, -0.12, 0), Vector3(x + 0.03, 0.055, 0.16), wood, 1.0, false)
		return shelf
	var asset := ResourceLoader.load(item.asset, "PackedScene") as PackedScene if ResourceLoader.exists(item.asset) else null
	if asset == null: return null
	var model := asset.instantiate() as Node3D
	var box := SceneAssets.mesh_bounds(model)
	var mount := Node3D.new()
	mount.name = "НастеннаяДеталь"
	align_item_model(model, "room_decor", box)
	mount.add_child(model)
	var light := Facade.mount_light(mount)
	if light != null:
		var settings: Dictionary = item.get("light", {})
		if settings.is_empty():
			settings = {"color": light.light_color, "energy": light.light_energy,
				"range": Facade.WallDecor.light_range(light), "shadows": light.shadow_enabled}
		Facade.configure_mount_light(mount, settings)
	return mount


static func item_origin(item: Dictionary, room: Dictionary) -> Vector2:
	return bounds(outline(room)).position + item.at


static func item_size(item: Dictionary) -> Vector3:
	if item.has("size"): return item.size
	match item.tool:
		"furnish":
			match int(item.get("variant", 0)):
				TABLE_VARIANT: return TABLE_SIZE
				BED_VARIANT: return BED_SIZE
				COUNTER_VARIANT: return COUNTER_SIZE
				CHAIR_VARIANT: return CHAIR_SIZE
				SIDE_TABLE_VARIANT: return SIDE_TABLE_SIZE
				WARDROBE_VARIANT: return WARDROBE_SIZE
				SIDEBOARD_VARIANT: return SIDEBOARD_SIZE
				HEARTH_VARIANT: return Vector3(1.24, 1.37, 0.86)
				FIREWOOD_VARIANT: return Vector3(0.63, 0.37, 0.40)
				STOOL_VARIANT: return Vector3(0.42, 0.49, 0.42)
				BASKET_VARIANT: return Vector3(0.43, 0.37, 0.43)
				DRESSER_VARIANT: return Vector3(1.04, 0.91, 0.48)
				LARGE_TABLE_VARIANT: return Vector3(2.20, TABLE_SIZE.y, 1.0)
				RUG_VARIANT: return Vector3(2.85, 0.018, 2.20)
			return Vector3(0.92, 0.47, 0.48)
		"room_decor":
			match int(item.get("variant", 0)):
				HOOKS_VARIANT: return Vector3(0.72, 0.15, 0.10)
				CUPBOARD_VARIANT: return Vector3(1.04, 0.60, 0.33)
			return SHELF_SIZE
		"room_surface": return PLATE_SIZE
		_: return Vector3(0.52, 0.59, 0.52)


static func item_rotation(item: Dictionary) -> float:
	return -posmod(int(item.get("turn", 0)), 4) * PI * 0.5


static func flue_area(item: Dictionary, room: Dictionary) -> Rect2:
	var forward := Vector2.DOWN.rotated(-item_rotation(item))
	var rear := maxf(0.0, item_size(item).z * 0.5 - 0.10)
	return Rect2(item_origin(item, room) - forward * rear - FLUE_HALF, FLUE_HALF * 2.0)


static func is_hearth(item: Dictionary) -> bool:
	return item.get("tool") == "furnish" and (item.get("furnish_role") == "hearth" or item.get("variant") == HEARTH_VARIANT)


static func is_rug(item: Dictionary) -> bool:
	return item.get("tool") == "furnish" and (item.get("furnish_role") == "rug" or item.get("variant") == RUG_VARIANT)


static func blocks_floor(item: Dictionary) -> bool:
	return item.get("tool") == "furnish" and not is_rug(item)


static func flue_areas(rooms: Array, level: int) -> Array[Rect2]:
	var areas: Array[Rect2] = []
	for room: Dictionary in rooms:
		if int(room.get("level", 0)) >= level: continue
		for item: Dictionary in room.items:
			if is_hearth(item): areas.append(flue_area(item, room))
	return areas


static func flue_facade_openings(house: Node3D) -> Dictionary:
	var result := {}
	if house == null: return result
	for wall in house.get_children():
		if not wall is Node3D or not wall.has_node("Wall"): continue
		var kind := Plot.placed_opening_kind(wall)
		if kind != Plot.WALL_WINDOW and kind != Plot.WALL_DOOR and kind != Plot.WALL_PASSAGE: continue
		var options := Plot.placed_opening_options(wall, 1.0)
		var half := float(options.width) * 0.5
		var first: Vector3 = wall.transform * Vector3(options.center - half, 0, 0)
		var last: Vector3 = wall.transform * Vector3(options.center + half, 0, 0)
		var level: int = wall.get_meta(Plot.LEVEL_META, 0)
		result.get_or_add(level, []).append([Vector2(first.x, first.z), Vector2(last.x, last.z)])
	return result


static func flue_wall_layout(rooms: Array, facade_openings := {}) -> Dictionary:
	var layout := {}
	for index in rooms.size():
		var room: Dictionary = rooms[index]
		if is_platform(room): continue
		var level: int = room.get("level", 0)
		layout.get_or_add(level, {"rooms": {}, "openings": facade_openings.get(level, []).duplicate()})
		layout[level].rooms[index] = {"shape": outline(room), "walls": []}
	for wall: Dictionary in _wall_edges(rooms):
		if not layout.has(wall.level): continue
		var level: Dictionary = layout[wall.level]
		for owner in wall.owners:
			if level.rooms.has(owner): level.rooms[owner].walls.append(wall)
		var opening := passage_options(rooms, wall) if _has_passage(wall) else room_window(rooms, wall).get("opening", {}) as Dictionary
		if wall.owners.size() == 1:
			var door := exterior_exit(rooms, wall)
			if not door.is_empty(): opening = balcony_opening(door, wall.a.distance_to(wall.b))
		if opening.is_empty(): continue
		var start: Vector2 = wall.a
		var tangent := start.direction_to(wall.b)
		var center := start + tangent * float(opening.center)
		var half := tangent * (float(opening.width) * 0.5)
		level.openings.append([center - half, center + half])
	return layout


static func flue_wall_error(layout: Dictionary, base_level: int, area: Rect2) -> String:
	var axis := area.get_center()
	var cover := _rect_outline(area)
	for level: int in layout:
		if level < base_level: continue
		var floor: Dictionary = layout[level]
		for opening: Array in floor.openings:
			if flue_intersects_opening(area, opening[0], opening[1]):
				return "Дымоход пересекает окно или дверной проём."
		for room: Dictionary in floor.rooms.values():
			if Geometry2D.intersect_polygons(cover, room.shape).is_empty(): continue
			var beside_wall: bool = room.walls.any(func(wall: Dictionary) -> bool:
				return Geometry2D.get_closest_point_to_segment(axis, wall.a, wall.b).distance_to(axis) <= 0.32)
			if not beside_wall:
				return "У дымохода нет стены на уровне %s. Переставь печь или измени планировку." % level_label(level)
	return ""


static func flue_intersects_opening(area: Rect2, a: Vector2, b: Vector2) -> bool:
	var face := Geometry2D.get_closest_point_to_segment(area.get_center(), a, b)
	return area.grow(0.14).has_point(face)


static func flue_roof_faces(roof: Node3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	if roof == null: return faces
	for surface: MeshInstance3D in roof.find_children("*", "MeshInstance3D", true, false):
		if surface.mesh == null or (surface.name != &"Surface" and not str(surface.name).ends_with("Slopes")):
			continue
		var to_roof := Transform3D.IDENTITY
		var node: Node3D = surface
		while node != roof:
			to_roof = node.transform * to_roof
			node = node.get_parent()
		var to_house := roof.transform * to_roof
		for point in surface.mesh.get_faces():
			faces.append(to_house * point)
	return faces


static func flue_roof_y(faces: PackedVector3Array, area: Rect2) -> float:
	var highest := -INF
	for corner in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
		var hit_y := -INF
		var start := Vector3(corner.x, -10.0, corner.y)
		var end := Vector3(corner.x, 100.0, corner.y)
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(start, end, faces[i], faces[i + 1], faces[i + 2])
			if hit is Vector3: hit_y = maxf(hit_y, hit.y)
		if not is_finite(hit_y): return -INF
		highest = maxf(highest, hit_y)
	return highest


static func flues(rooms: Array, roof: Node3D, profiles: Dictionary, depth: float,
		storeys: PackedFloat32Array, facade_openings := {}) -> Dictionary:
	if not rooms.any(func(room: Dictionary) -> bool: return room.items.any(is_hearth)):
		return {"node": null}
	var faces := flue_roof_faces(roof)
	var layout := flue_wall_layout(rooms, facade_openings)
	var shafts: StaticBody3D
	for room: Dictionary in rooms:
		for item: Dictionary in room.items:
			if not is_hearth(item): continue
			var level := int(room.get("level", 0))
			var area := flue_area(item, room)
			var wall_error := flue_wall_error(layout, level, area)
			if not wall_error.is_empty():
				if shafts != null: shafts.free()
				return {"error": wall_error}
			var start := level_height(level, depth, storeys) + item_size(item).y - 0.025
			var roof_y := flue_roof_y(faces, area)
			if not is_finite(roof_y) or roof_y < start:
				if shafts != null: shafts.free()
				return {"error": "У печи нет свободного выхода через крышу. Переставь печь или поправь кровлю."}
			for profile in all_stair_profiles(profiles):
				if int(profile.level) < level: continue
				if not stair_profile_holes(profile).any(func(hole: Rect2): return area.grow(0.12).intersects(hole)): continue
				if shafts != null: shafts.free()
				return {"error": "Дымоход пересекает лестничный проём."}
			for above: Dictionary in rooms:
				if int(above.get("level", 0)) <= level: continue
				for furniture: Dictionary in above.items:
					if not blocks_floor(furniture): continue
					var width := item_bounds(furniture)
					if not area.grow(0.06).intersects(Rect2(item_origin(furniture, above) - width * 0.5, width)): continue
					if shafts != null: shafts.free()
					return {"error": "Дымоход пересекает мебель на верхнем этаже."}
			if shafts == null:
				shafts = StaticBody3D.new()
				shafts.name = FLUES
			var finish := Plot.wall_finish(Color("a79a83"), 6, 1.0)
			var a := Vector3(area.position.x, start, area.position.y)
			var b := Vector3(area.end.x, roof_y + 0.66, area.end.y)
			Plot.add_wall_box(shafts, "Шахта", a, b, finish, 1.0)
			var cap := Vector3(0.09, 0.0, 0.09)
			Plot.add_wall_box(shafts, "Оголовок", b - Vector3(area.size.x, 0.08, area.size.y) - cap,
				b + cap, finish, 1.0)
	return {"node": shafts}


static func decorative_chimney(roof: Node3D) -> Array[Node]:
	return roof.find_children("Chimney*", "MeshInstance3D", true, false) if roof != null else []


static func item_bounds(item: Dictionary) -> Vector2:
	var size := item_size(item)
	var footprint := Vector2(size.x, size.z)
	return Vector2(footprint.y, footprint.x) if posmod(int(item.get("turn", 0)), 2) == 1 else footprint


static func item_surface(item: Dictionary) -> Dictionary:
	if item.tool != "furnish": return {}
	if item.has("surface"): return item.surface
	if item.has("asset"): return {}
	var variant := int(item.get("variant", 0))
	if variant in [TABLE_VARIANT, LARGE_TABLE_VARIANT, COUNTER_VARIANT, SIDE_TABLE_VARIANT, SIDEBOARD_VARIANT, DRESSER_VARIANT, 1]:
		var size := CHEST_SIZE if variant == 1 else item_size(item)
		var top := Vector2(size.x, size.z)
		return {"bounds": Rect2(-top * 0.5, top), "y": size.y}
	return {}


static func surface_transform(item: Dictionary, room: Dictionary, level_y: float) -> Transform3D:
	var at := item_origin(item, room)
	return Transform3D(Basis(Vector3.UP, item_rotation(item)),
		Vector3(at.x, level_y + float(item_surface(item).y), at.y))


static func surface_item_error(host: Dictionary, item: Dictionary, skip := -1) -> String:
	var surface := item_surface(host)
	if surface.is_empty(): return "У этой мебели нет поверхности для предметов."
	var at: Vector2 = item.at
	var size := item_bounds(item)
	var zone: Rect2 = surface.bounds
	if not at.is_finite() or not size.is_finite() or minf(size.x, size.y) <= 0.0:
		return "У предмета неверное положение или размер."
	var box := Rect2(at - size * 0.5, size)
	if not zone.encloses(box.grow(0.015)):
		return "Предмет должен целиком помещаться на поверхности."
	var contents: Array = host.get("contents", [])
	for i in contents.size():
		if i == skip: continue
		var other: Dictionary = contents[i]
		var extent := item_bounds(other)
		if box.grow(0.015).intersects(Rect2(other.at - extent * 0.5, extent)):
			return "Здесь уже есть предмет."
	return ""


static func item_error(rooms: Array, room_index: int, item: Dictionary, skip := -1) -> String:
	var contents: Array = item.get("contents", [])
	for i in contents.size():
		var error := surface_item_error(item, contents[i], i)
		if not error.is_empty(): return error
	var room: Dictionary = rooms[room_index]
	if item.tool == "pendant" and is_platform(room): return "У открытой площадки нет потолка."
	var center := item_origin(item, room)
	var size := item_bounds(item)
	var box := Rect2(center - size * 0.5, size)
	var shape := outline(room)
	if item.tool == "furnish" and flue_areas(rooms, int(room.get("level", 0))).any(
			func(area: Rect2) -> bool: return box.grow(0.06).intersects(area)):
		return "Здесь проходит дымоход."
	var fits := item_fits(shape, center)
	var margin := 0.12
	if not fits and item.tool == "furnish":
		fits = Geometry2D.is_point_in_polygon(center, shape)
		margin = 0.20
	if not fits or not Geometry2D.clip_polygons(_rect_outline(box.grow(margin)), shape).is_empty():
		return "Предмет не помещается между стенами."
	var items: Array = room.items
	for i in items.size():
		var other: Dictionary = items[i]
		if i == skip or item.tool != other.tool or (item.tool == "furnish" and is_rug(item) != is_rug(other)): continue
		var other_size := item_bounds(other)
		var other_rect := Rect2(item_origin(other, room) - other_size * 0.5, other_size)
		if box.grow(0.05).intersects(other_rect): return "В этом месте уже есть предмет."
	return ""


static func _add_imported_item(root: Node3D, item: Dictionary) -> bool:
	var packed := ResourceLoader.load(item.asset, "PackedScene") as PackedScene if ResourceLoader.exists(item.asset) else null
	var model := packed.instantiate() as Node3D if packed != null else null
	if model == null: return false
	var box := SceneAssets.mesh_bounds(model)
	align_item_model(model, item.tool, box)
	root.add_child(model)
	if blocks_floor(item):
		var shape := CollisionShape3D.new()
		shape.name = "ОпораПредмета"
		var volume := BoxShape3D.new()
		volume.size = box.size
		shape.shape = volume
		shape.position.y = box.size.y * 0.5
		root.add_child(shape)
	return true


static func align_item_model(model: Node3D, tool: String, box: AABB) -> void:
	if tool == "room_decor":
		model.position -= Vector3(box.get_center().x, box.get_center().y, box.position.z)
		return
	var y := box.end.y if tool == "pendant" else box.position.y
	model.position += Vector3(-box.get_center().x, -y, -box.get_center().z)


static func _add_item_light(root: Node3D, source: Light3D, settings: Dictionary) -> void:
	var light := source
	var spot := Facade.WallDecor.wants_spot(source, settings)
	if spot != (source is SpotLight3D):
		light = Facade.WallDecor.make_light(source, spot)
		light.transform = source.transform
		source.free()
	light.name = "Свет"
	Facade.WallDecor.apply_light(light, settings)
	root.add_child(light)


static func make_item(item: Dictionary, ceiling_y := HEIGHT) -> Node3D:
	var root := _make_item_body(item, ceiling_y)
	var surface := item_surface(item)
	if not surface.is_empty():
		for placed: Dictionary in item.get("contents", []):
			root.add_child(_make_item_body(placed, float(surface.y)), true)
	return root


static func _add_table(root: Node3D, size: Vector3) -> void:
	var wood := Plot.wall_finish(Color("815b3e"), 0, 1.0)
	var half := size * 0.5
	for x in [-half.x + 0.08, half.x - 0.08]:
		for z in [-half.z + 0.075, half.z - 0.075]:
			Plot.add_wall_box(root, "Ножка", Vector3(x - 0.035, 0.0, z - 0.035),
				Vector3(x + 0.035, size.y - 0.055, z + 0.035), wood, 1.0)
	Plot.add_wall_box(root, "Столешница", Vector3(-half.x, size.y - 0.055, -half.z),
		Vector3(half.x, size.y, half.z), Plot.wall_finish(Color("a87c54"), 0, 1.0), 1.0)


static func _add_plate(root: Node3D) -> void:
	var ceramic := Plot.wall_finish(Color("eae7d5"), 0, 1.0)
	var dish := CylinderMesh.new()
	dish.top_radius = PLATE_SIZE.x * 0.5
	dish.bottom_radius = dish.top_radius * 0.65
	dish.height = PLATE_SIZE.y
	dish.radial_segments = 24
	var visual := MeshInstance3D.new()
	visual.name = "Тарелка"
	visual.mesh = dish
	visual.material_override = ceramic
	visual.position.y = dish.height * 0.5
	root.add_child(visual)


static func _add_hearth(root: Node3D) -> void:
	var stone := Plot.wall_finish(Color("a79a83"), 6, 1.0)
	var dark := Plot.wall_material(Color("3b2e26"))
	Plot.add_wall_box(root, "Основание", Vector3(-0.62, 0, -0.43), Vector3(0.62, 0.13, 0.43), stone, 1.0)
	Plot.add_wall_box(root, "Задник", Vector3(-0.54, 0.13, -0.40), Vector3(0.54, 0.89, -0.20), dark, 1.0)
	for x in [-0.54, 0.35]:
		Plot.add_wall_box(root, "Кладка", Vector3(x, 0.13, -0.20), Vector3(x + 0.19, 0.90, 0.34), stone, 1.0)
	Plot.add_wall_box(root, "Перемычка", Vector3(-0.59, 0.84, -0.42), Vector3(0.59, 1.02, 0.39), stone, 1.0)
	Plot.add_wall_box(root, "Сборник", Vector3(-0.40, 1.02, -0.38), Vector3(0.40, 1.37, 0.32), stone, 1.0)


static func _add_firewood(root: Node3D) -> void:
	var wood := Plot.wall_finish(Color("806348"), 0, 1.0)
	Plot.add_wall_box(root, "Подставка", Vector3(-0.31, 0, -0.20), Vector3(0.31, 0.075, 0.20), wood, 1.0)
	for row in 3:
		for column in 5 - row:
			var x := (column - (4 - row) * 0.5) * 0.112
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.054
			log_mesh.bottom_radius = 0.049
			log_mesh.radial_segments = 7
			log_mesh.height = 0.36 + (column % 2) * 0.034
			var log_node := MeshInstance3D.new()
			log_node.mesh = log_mesh
			log_node.material_override = wood
			log_node.rotation.x = PI * 0.5
			log_node.position = Vector3(x, 0.119 + row * 0.093, 0)
			root.add_child(log_node)


static func _add_basket(root: Node3D) -> void:
	var wicker := Plot.wall_material(Color("a78753"))
	var sides := CylinderMesh.new()
	sides.top_radius = 0.205
	sides.bottom_radius = 0.153
	sides.height = 0.32
	sides.radial_segments = 18
	sides.cap_top = false
	var body := MeshInstance3D.new()
	body.mesh = sides
	body.material_override = wicker
	body.position.y = 0.16
	root.add_child(body)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.187
	rim.outer_radius = 0.215
	rim.rings = 18
	rim.ring_segments = 7
	var edge := MeshInstance3D.new()
	edge.mesh = rim
	edge.material_override = wicker
	edge.position.y = 0.32
	root.add_child(edge)
	var shape := CollisionShape3D.new()
	var volume := CylinderShape3D.new()
	volume.radius = 0.21
	volume.height = 0.34
	shape.shape = volume
	shape.position.y = 0.17
	root.add_child(shape)


static func _add_bed(root: Node3D) -> void:
	var wood := Plot.wall_finish(Color("72513a"), 0, 1.0)
	var linen := Plot.wall_finish(Color("e7dfc9"), 0, 1.0)
	var blanket := Plot.wall_finish(Color("61786a"), 0, 1.0)
	Plot.add_wall_box(root, "Рама", Vector3(-0.71, 0, -1.03), Vector3(0.71, 0.29, 1.03), wood, 1.0)
	Plot.add_wall_box(root, "Изголовье", Vector3(-0.71, 0.29, -1.03), Vector3(0.71, 0.85, -0.93), wood, 1.0)
	Plot.add_wall_box(root, "Матрас", Vector3(-0.66, 0.29, -0.92), Vector3(0.66, 0.50, 0.98), linen, 1.0)
	Plot.add_wall_box(root, "Одеяло", Vector3(-0.67, 0.50, -0.35), Vector3(0.67, 0.55, 0.98), blanket, 1.0)
	Plot.add_wall_box(root, "Подушка", Vector3(-0.41, 0.50, -0.89), Vector3(0.41, 0.61, -0.51), linen, 1.0)


static func _add_counter(root: Node3D) -> void:
	var wood := Plot.wall_finish(Color("72513a"), 0, 1.0)
	var door := Plot.wall_finish(Color("947151"), 0, 1.0)
	var stone := Plot.wall_finish(Color("888b84"), 0, 1.0)
	Plot.add_wall_box(root, "Корпус", Vector3(-0.79, 0, -0.28), Vector3(0.79, 0.84, 0.27), wood, 1.0)
	for offset in [-0.52, 0.0, 0.52]:
		Plot.add_wall_box(root, "Фасад", Vector3(offset - 0.25, 0.12, 0.27),
			Vector3(offset + 0.25, 0.79, 0.30), door, 1.0)
	Plot.add_wall_box(root, "Столешница", Vector3(-0.825, 0.84, -0.31), Vector3(0.825, 0.90, 0.31), stone, 1.0)


static func _add_chair(root: Node3D) -> void:
	var wood := Plot.wall_finish(Color("72513a"), 0, 1.0)
	for x in [-0.205, 0.145]:
		for z in [-0.22, 0.14]:
			Plot.add_wall_box(root, "Ножка", Vector3(x, 0, z), Vector3(x + 0.06, 0.44, z + 0.07), wood, 1.0)
	Plot.add_wall_box(root, "Сиденье", Vector3(-0.24, 0.43, -0.25), Vector3(0.24, 0.49, 0.25), wood, 1.0)
	Plot.add_wall_box(root, "Спинка", Vector3(-0.23, 0.49, -0.25), Vector3(0.23, 0.86, -0.19), wood, 1.0)


static func _add_cabinet(root: Node3D, size: Vector3, sideboard: bool) -> void:
	var body := Plot.wall_finish(Color("6e513a"), 0, 1.0)
	var panels := Plot.wall_finish(Color("987552"), 0, 1.0)
	var top := Plot.wall_finish(Color("a68159"), 0, 1.0)
	var iron := Plot.wall_finish(Color("413932"), 0, 1.0)
	var w := size.x * 0.5
	var d := size.z * 0.5
	Plot.add_wall_box(root, "Корпус", Vector3(-w + 0.025, 0.055, -d),
		Vector3(w - 0.025, size.y - 0.04, d - 0.045), body, 1.0)
	Plot.add_wall_box(root, "Цоколь", Vector3(-w + 0.025, 0, -d + 0.01),
		Vector3(w - 0.025, 0.09, d - 0.02), body, 1.0)
	Plot.add_wall_box(root, "Крышка", Vector3(-w, size.y - 0.045, -d),
		Vector3(w, size.y, d), top, 1.0)
	var panel_top := size.y - (0.22 if sideboard else 0.09)
	for side: float in [-1.0, 1.0]:
		var center := side * w * 0.48
		var half := w * 0.44
		Plot.add_wall_box(root, "Створка", Vector3(center - half, 0.13, d - 0.047),
			Vector3(center + half, panel_top, d - 0.015), panels, 1.0, false)
		var handle := side * w * 0.17
		var y := lerpf(0.13, panel_top, 0.63)
		Plot.add_wall_box(root, "Ручка", Vector3(handle - 0.02, y - 0.04, d - 0.015),
			Vector3(handle + 0.02, y + 0.04, d), iron, 1.0, false)
	if sideboard:
		Plot.add_wall_box(root, "Ящик", Vector3(-w + 0.05, panel_top + 0.025, d - 0.047),
			Vector3(w - 0.05, size.y - 0.07, d - 0.015), panels, 1.0, false)
		Plot.add_wall_box(root, "РучкаЯщика", Vector3(-0.04, size.y - 0.16, d - 0.015),
			Vector3(0.04, size.y - 0.13, d), iron, 1.0, false)


static func _make_item_body(item: Dictionary, mount_y: float) -> Node3D:
	var point: Vector2 = item.at
	var is_floor: bool = item.tool == "furnish"
	var is_surface: bool = item.tool == "room_surface"
	var root: Node3D = StaticBody3D.new() if is_floor else Node3D.new()
	root.name = "Предмет" if is_floor else ("НаПоверхности" if is_surface else "Подвес")
	root.position = Vector3(point.x, 0.0 if is_floor else mount_y, point.y)
	root.rotation.y = item_rotation(item)
	if item.has("asset") and _add_imported_item(root, item):
		if item.tool == "pendant":
			var settings: Dictionary = item.get("light", {})
			var light := Facade.mount_light(root)
			if light != null:
				Facade.configure_mount_light(root, settings if not settings.is_empty() else {
					"color": light.light_color, "energy": light.light_energy, "range": Facade.WallDecor.light_range(light)})
			elif not settings.is_empty():
				var source := OmniLight3D.new()
				var size: Vector3 = item.get("size", Vector3(0, 0.55, 0))
				source.position.y = -size.y - 0.06
				_add_item_light(root, source, settings)
		return root
	if is_surface:
		_add_plate(root)
		return root
	if is_floor:
		match int(item.variant):
			TABLE_VARIANT, LARGE_TABLE_VARIANT, SIDE_TABLE_VARIANT, STOOL_VARIANT:
				_add_table(root, item_size(item))
				return root
			BED_VARIANT:
				_add_bed(root)
				return root
			COUNTER_VARIANT:
				_add_counter(root)
				return root
			CHAIR_VARIANT:
				_add_chair(root)
				return root
			WARDROBE_VARIANT, SIDEBOARD_VARIANT, DRESSER_VARIANT:
				_add_cabinet(root, item_size(item), item.variant != WARDROBE_VARIANT)
				return root
			HEARTH_VARIANT:
				_add_hearth(root)
				return root
			FIREWOOD_VARIANT:
				_add_firewood(root)
				return root
			BASKET_VARIANT:
				_add_basket(root)
				return root
			RUG_VARIANT:
				var half := item_size(item) * 0.5
				var fabric := Plot.wall_material(Color("884940"))
				var edge := Plot.wall_material(Color("c99763"))
				Plot.add_wall_box(root, "Ковёр", Vector3(-half.x, 0.003, -half.z), Vector3(half.x, 0.010, half.z), edge, 1.0, false)
				Plot.add_wall_box(root, "Кайма", Vector3(-half.x + 0.10, 0.010, -half.z + 0.10),
					Vector3(half.x - 0.10, 0.018, half.z - 0.10), fabric, 1.0, false)
				return root
		var wood := Plot.wall_finish(Color("72513a") if item.variant == 0 else Color("64726a"), 0, 1.0)
		var top := Plot.wall_finish(Color("aa7b50") if item.variant == 0 else Color("87968b"), 0, 1.0)
		if item.variant == 0:
			for x in [-0.37, 0.27]:
				Plot.add_wall_box(root, "НожкаЛ" if x < 0.0 else "НожкаП", Vector3(x, 0, -0.14),
					Vector3(x + 0.1, 0.39, 0.14), wood, 1.0)
			Plot.add_wall_box(root, "Сиденье", Vector3(-0.46, 0.39, -0.21), Vector3(0.46, 0.46, 0.21), top, 1.0)
		else:
			Plot.add_wall_box(root, "Корпус", Vector3(-0.38, 0, -0.23), Vector3(0.38, 0.41, 0.23), wood, 1.0)
			Plot.add_wall_box(root, "Крышка", Vector3(-0.40, 0.41, -0.24), Vector3(0.40, 0.47, 0.24), top, 1.0)
		return root
	var metal := Plot.wall_finish(Color("514233"), 0, 1.0)
	var glass := StandardMaterial3D.new()
	var glow := Color("ffd38c") if item.variant == 0 else Color("fff0c8")
	glass.albedo_color = glow
	glass.emission_enabled = true
	glass.emission = glow
	Plot.add_wall_box(root, "Крепление", Vector3(-0.09, -0.045, -0.09), Vector3(0.09, 0, 0.09), metal, 1.0, false)
	Plot.add_wall_box(root, "Подвес", Vector3(-0.019, -0.40, -0.019), Vector3(0.019, -0.04, 0.019), metal, 1.0, false)
	var width := 0.18 if item.variant == 0 else 0.26
	Plot.add_wall_box(root, "Плафон", Vector3(-width, -0.53, -width), Vector3(width, -0.39, width), metal, 1.0, false)
	Plot.add_wall_box(root, "Стекло", Vector3(-0.11, -0.59, -0.11), Vector3(0.11, -0.53, 0.11), glass, 1.0, false)
	var light := OmniLight3D.new()
	light.name = "Свет"
	light.position.y = -0.67
	light.light_color = glow
	light.light_energy = 0.95
	light.omni_range = 4.1
	_add_item_light(root, light, item.get("light", {}))
	return root
