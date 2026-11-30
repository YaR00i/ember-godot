@tool
extends RefCounted

const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const GRID := 0.25
const CLEARANCE := 0.38
const WALL_GAP := 0.025
enum RoomKind { BEDROOM, COMMON, STUDIO, STORAGE, LANDING }
const TYPES := ["Спальня", "Общая с кухней", "Однокомнатный дом", "Кладовая / чердак", "Холл у лестницы"]
const FLOOR_ROLES := [
	[{"variant": Rooms.BED_VARIANT, "wall": true}, {"variant": 1, "wall": true}],
	[{"variant": Rooms.COUNTER_VARIANT, "wall": true}, {"variant": Rooms.TABLE_VARIANT, "wall": false}],
	[{"variant": Rooms.BED_VARIANT, "wall": true}, {"variant": Rooms.COUNTER_VARIANT, "wall": true}],
	[{"variant": 1, "wall": true}, {"variant": Rooms.TABLE_VARIANT, "wall": true}],
	[{"variant": 0, "wall": true}, {"variant": Rooms.SIDE_TABLE_VARIANT, "wall": true}],
]
const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


static func propose(rooms: Array, index: int, kind: int, entries: Array[Vector2],
		profiles: Dictionary, loadout: Variant = null, budget := 0, facade_windows: Array = [], facade_walls: Array = [],
		roof_faces := PackedVector3Array(), facade_openings := {}) -> Dictionary:
	if index < 0 or index >= rooms.size() or Rooms.is_platform(rooms[index]):
		return {"error": "Выбери закрытую комнату на текущем этаже."}
	if kind < 0 or kind >= FLOOR_ROLES.size():
		return {"error": "Выбери назначение комнаты."}
	var room: Dictionary = rooms[index]
	var existing_count := item_count(room)
	if budget > 0 and existing_count >= budget:
		return {"error": "В комнате уже %d предметов при бюджете %d." % [existing_count, budget]}
	var outline := Rooms.outline(room)
	var bounds := Rooms.bounds(outline)
	var grid_count := ceilf(bounds.size.x / GRID) * ceilf(bounds.size.y / GRID)
	if grid_count > 6000:
		return {"error": "Выбери отдельную комнату площадью до 375 м² по её габаритам."}
	var context := _room_access(rooms, index, outline, entries, profiles)
	var cells := _walk_cells(outline, bounds, context.stairs)
	var working := rooms.duplicate(true)
	var added: Array[Dictionary] = []
	var access: Array[Vector2] = context.anchors
	var recipes: Array = FLOOR_ROLES[kind] if loadout == null else loadout
	var placed: Array[Dictionary] = []
	var omitted := PackedStringArray()
	var anchors := {}
	var used_existing := {}
	var level := int(room.get("level", 0))
	var walls := Rooms.mount_walls(rooms, level)
	var windows := _room_windows(rooms, index, walls, facade_windows)
	var wall_faces := _wall_faces(outline, facade_walls)
	var flue_walls := Rooms.flue_wall_layout(rooms, facade_openings) if not roof_faces.is_empty() else {}
	var kitchen := _kitchen_wings(outline, bounds) if kind == RoomKind.COMMON else {}
	var partitions := Rooms.partitions(rooms, level).filter(func(edge: Dictionary) -> bool: return index in edge.owners)
	var exterior := Rooms.exterior_edges(rooms, level)
	var single_storey := not rooms.any(func(other: Dictionary) -> bool: return int(other.get("level", 0)) > level)
	var house_bounds := bounds
	for other: Dictionary in rooms:
		if int(other.get("level", 0)) == level:
			house_bounds = house_bounds.merge(Rooms.bounds(Rooms.outline(other)))
	for recipe: Dictionary in recipes:
		if budget > 0 and existing_count + placed.size() >= budget:
			break
		var model: Dictionary = recipe.get("item", {"tool": "furnish", "variant": recipe.get("variant", 0)}).duplicate()
		var role := str(recipe.get("role", ""))
		if loadout != null:
			model.furnish_slot = recipe.slot
			model.furnish_role = role
		var near_key := str(recipe.get("near", ""))
		var near: Dictionary = anchors.get(near_key, {})
		var title := str(recipe.get("title", "Предмет"))
		if not near_key.is_empty() and near.is_empty() and model.tool != "pendant":
			omitted.append(title)
			continue
		if model.tool == "room_surface":
			var contents: Array = working[index].items[near.index].get("contents", [])
			if contents.any(func(item: Dictionary) -> bool: return item.get("furnish_slot") == recipe.slot):
				continue
			var decoration := _place_decoration(working[index].items[near.index], model, recipe.get("preferred", {}))
			if decoration < 0: omitted.append(title)
			else: placed.append(_placed(recipe, near.index, decoration))
			continue
		if model.tool == "room_decor":
			if room.get("wall_items", []).any(func(item: Dictionary) -> bool: return item.get("furnish_slot") == recipe.slot):
				continue
			var mount := _place_wall_item(working, index, model, walls, near, recipe, wall_faces, windows)
			if mount < 0: omitted.append(title)
			else:
				var placement := _placed(recipe, mount)
				placement.wall = true
				placed.append(placement)
			continue
		if loadout != null:
			var existing := _find_existing(room.items, model, recipe, used_existing)
			if existing >= 0:
				used_existing[existing] = true
				anchors[recipe.slot] = _anchor(room.items[existing], room, existing)
				continue
			if recipe.get("existing_only", false): continue
		if model.tool == "pendant":
			var mount := _place_pendant(working, index, model, context.reserved, near, recipe.get("preferred", {}))
			if mount < 0: omitted.append(title)
			else: placed.append(_placed(recipe, mount))
			continue
		var placed_index := -1
		var zone := Rect2()
		if role in ["hearth", "counter", "sideboard"]: zone = kitchen.get("work", zone)
		if role in ["table", "chair", "rug"]: zone = kitchen.get("dining", zone)
		var pose_rules := {"zone": zone, "windows": windows, "position": recipe.get("position", ""), "wall_faces": wall_faces,
			"hearth_center": house_bounds.get_center(), "partitions": partitions,
			"hearth_box": anchors.get("hearth", {}).get("box", Rect2()),
			"hearth_corners": _partition_corners(partitions, exterior) if role == "hearth" and single_storey else []}
		var poses := _rank_poses(model, recipe.wall, role, near, outline, bounds, recipe.get("preferred", {}), pose_rules)
		for pose: Dictionary in poses:
			var item: Dictionary = pose.item
			var box := item_box(item, room)
			var is_rug := Rooms.is_rug(item)
			var obstacles: Array = context.stairs if is_rug else context.reserved
			if obstacles.any(func(rect: Rect2): return rect.intersects(box)):
				continue
			if role in ["hearth", "counter", "sideboard"] and context.stair_work.any(
					func(area: Rect2) -> bool: return area.intersects(box) or area.has_point(pose.front)):
				continue
			if not Rooms.item_error(working, index, item).is_empty():
				continue
			if role == "hearth" and not _hearth_fits(rooms, index, item, windows, profiles, roof_faces, flue_walls):
				continue
			placed_index = working[index].items.size()
			working[index].items.append(item)
			var targets := access.duplicate()
			if not is_rug and role != "firewood": targets.append(pose.front)
			if _paths_open(cells, working[index], bounds.get_center(), targets) and _doors_clear(working, context.doors):
				added.append(item)
				access = targets
				if loadout != null:
					anchors[recipe.slot] = _anchor(item, room, placed_index)
					placed.append(_placed(recipe, placed_index))
				break
			working[index].items.pop_back()
			placed_index = -1
		if placed_index < 0:
			omitted.append(title)
		if added.is_empty() and loadout == null:
			return {"error": "Крупная мебель не помещается с проходами. Освободи немного места."}
	if loadout != null and placed.is_empty():
		return {"error": "Нет новых предметов для этой комнаты с учётом свободных проходов."}
	return {"items": added, "rooms": working, "keep_clear": context.reserved,
		"missing": omitted.size(), "placements": placed, "omitted": omitted,
		"budget": budget, "total": existing_count + placed.size(), "windows": windows.size(),
		"window_target": 2 if absf(_polygon_area(outline)) >= 22.0 else 1}


static func _polygon_area(outline: PackedVector2Array) -> float:
	var twice := 0.0
	for i in outline.size(): twice += outline[i].cross(outline[(i + 1) % outline.size()])
	return twice * 0.5


static func _hearth_fits(rooms: Array, index: int, item: Dictionary, windows: Array, profiles: Dictionary,
		roof_faces: PackedVector3Array, flue_walls: Dictionary) -> bool:
	var room: Dictionary = rooms[index]
	var level := int(room.get("level", 0))
	if roof_faces.is_empty() or level < 0: return false
	if windows.any(func(window: Dictionary): return window.clear.intersects(item_box(item, room))): return false
	var area := Rooms.flue_area(item, room)
	if not Rooms.flue_wall_error(flue_walls, level, area).is_empty(): return false
	for i in rooms.size():
		var above: Dictionary = rooms[i]
		if int(above.get("level", 0)) <= level: continue
		if above.items.any(func(other: Dictionary): return Rooms.blocks_floor(other) and area.grow(0.10).intersects(item_box(other, above))):
			return false
		var access := _room_access(rooms, i, Rooms.outline(above), [], profiles)
		if access.reserved.any(func(clear: Rect2): return clear.intersects(area)): return false
	for profile in Rooms.all_stair_profiles(profiles):
		if int(profile.level) >= level and Rooms.stair_profile_holes(profile).any(func(hole: Rect2): return area.grow(0.12).intersects(hole)):
			return false
	return is_finite(Rooms.flue_roof_y(roof_faces, area))


static func _partition_corners(partitions: Array, exterior: Array) -> Array[Vector2]:
	var corners: Array[Vector2] = []
	for edge: Dictionary in partitions:
		for point: Vector2 in [edge.a, edge.b]:
			if exterior.any(func(outside: Dictionary) -> bool:
				return Geometry2D.get_closest_point_to_segment(point, outside.a, outside.b).distance_to(point) <= 0.02):
				corners.append(point)
	return corners


static func item_count(room: Dictionary) -> int:
	var count: int = room.get("wall_items", []).size()
	for item: Dictionary in room.get("items", []):
		count += 1 + item.get("contents", []).size()
	return count


static func _find_existing(items: Array, model: Dictionary, recipe: Dictionary, used: Dictionary) -> int:
	for i in items.size():
		if not used.has(i) and items[i].get("furnish_slot") == recipe.slot and items[i].get("furnish_role") == recipe.role:
			return i
	for i in items.size():
		if used.has(i): continue
		var item: Dictionary = items[i]
		if item.has("furnish_slot"): continue
		if item.tool != model.tool: continue
		if model.has("asset"):
			if item.get("asset", "") == model.asset: return i
		elif not str(recipe.id).begins_with("warehouse:") and not item.has("asset") and item.variant == model.variant:
			return i
	return -1


static func _anchor(item: Dictionary, room: Dictionary, at: int) -> Dictionary:
	var size := Rooms.item_size(item)
	var facing := Vector2.DOWN.rotated(-Rooms.item_rotation(item))
	var center := Rooms.item_origin(item, room)
	var half := facing * (size.z * 0.5)
	return {"box": item_box(item, room), "index": at, "height": size.y,
		"foot": center + half, "head": center - half, "facing": facing, "width": size.x}


static func _placed(recipe: Dictionary, index: int, surface := -1) -> Dictionary:
	return {"slot": recipe.slot, "role": recipe.role, "id": recipe.id, "title": recipe.title,
		"index": index, "surface": surface}


static func _place_decoration(host: Dictionary, model: Dictionary, preferred: Dictionary) -> int:
	var surface := Rooms.item_surface(host)
	if surface.is_empty():
		return -1
	var area: Rect2 = surface.bounds
	var contents: Array = host.get("contents", [])
	var size := Rooms.item_bounds(model)
	var step := Rooms.SURFACE_GRID
	var margin := size * 0.5 + Vector2.ONE * 0.015
	var start := Vector2i(((area.position + margin) / step).ceil())
	var end := Vector2i(((area.end - margin) / step).floor())
	var target: Vector2 = preferred.get("at", area.get_center())
	if preferred.is_empty() and not contents.is_empty():
		target = area.position.lerp(area.end, 0.32 if contents.size() % 2 == 1 else 0.68)
	var cells: Array[Vector2] = []
	for y in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			cells.append(Vector2(x, y) * step)
	cells.sort_custom(func(a: Vector2, b: Vector2): return a.distance_squared_to(target) < b.distance_squared_to(target))
	for point in cells:
		var item := model.duplicate()
		item.at = point
		if Rooms.surface_item_error(host, item).is_empty():
			host.contents = contents
			contents.append(item)
			return contents.size() - 1
	return -1


static func _place_wall_item(rooms: Array, index: int, model: Dictionary, walls: Array,
		near: Dictionary, recipe: Dictionary, wall_faces: Array, windows: Array) -> int:
	var room: Dictionary = rooms[index]
	var preferred: Dictionary = recipe.get("preferred", {})
	var at_head: bool = recipe.get("position") == "head_wall"
	var size := Rooms.item_size(model)
	var bounds := Rooms.bounds(Rooms.outline(room))
	var focus: Rect2 = near.get("box", bounds)
	var target: Vector2 = preferred.get("wall_at", near.head if at_head else focus.get_center())
	var height: float = preferred.get("height", maxf(1.42, near.get("height", 0.0) + size.y * 0.5 + 0.38))
	var poses: Array[Dictionary] = []
	for wall: Dictionary in walls:
		if index not in wall.owners: continue
		var normal := Rooms.partition_normal(wall)
		if Rooms.partition_owner(rooms, wall, 1.0) != index:
			normal = -normal
		if at_head and normal.dot(near.facing) < 0.999: continue
		var start: Vector2 = wall.a
		var direction := start.direction_to(wall.b)
		var padding := size.x * 0.5 + 0.10
		var step := Rooms.WALL_GRID
		for i in range(ceili(padding / step), floori((start.distance_to(wall.b) - padding) / step) + 1):
			var point := start + direction * (i * step)
			if at_head and (absf(normal.dot(point - target)) > 0.38 or absf(direction.dot(point - target)) > 0.50):
				continue
			if windows.any(func(window: Dictionary) -> bool: return window.clear.grow(0.08).has_point(point + normal * 0.04)):
				continue
			var item := model.duplicate()
			item.merge({"wall_at": point, "normal": normal, "height": height, "size": size}, true)
			for face: Dictionary in wall_faces:
				if normal.dot(face.inward) > 0.999 and Geometry2D.get_closest_point_to_segment(point, face.a, face.b).distance_to(point) < 0.02:
					item.wall_offset = float(face.depth) + 0.002
					break
			var cost := point.distance_squared_to(target)
			poses.append({"item": item, "cost": cost + poses.size() * 0.0000001})
	poses.sort_custom(func(a: Dictionary, b: Dictionary): return a.cost < b.cost)
	for pose in poses:
		if not Rooms.wall_item_error(rooms, index, pose.item, -1, walls).is_empty(): continue
		var items: Array = room.get("wall_items", [])
		room.wall_items = items
		items.append(pose.item)
		return items.size() - 1
	return -1


static func _place_pendant(rooms: Array, index: int, model: Dictionary, reserved: Array,
		near: Dictionary, preferred: Dictionary) -> int:
	var room: Dictionary = rooms[index]
	var height: float = room.get("height_m", Rooms.room_height(int(room.get("level", 0))))
	if height - Rooms.item_size(model).y < 2.05:
		return -1
	var outline := Rooms.outline(room)
	var bounds := Rooms.bounds(outline)
	var focus: Rect2 = near.get("box", bounds)
	var target: Vector2 = preferred.get("at", focus.get_center() - bounds.position) + bounds.position
	var grid := _lattice(bounds)
	var candidates: Array[Vector2] = []
	for y in range(grid.position.y, grid.end.y):
		for x in range(grid.position.x, grid.end.x):
			var point := Vector2(x, y) * GRID
			if Geometry2D.is_point_in_polygon(point, outline):
				candidates.append(point)
	candidates.sort_custom(func(a: Vector2, b: Vector2): return a.distance_squared_to(target) < b.distance_squared_to(target))
	for point in candidates:
		var item := model.duplicate()
		item.at = point - bounds.position
		var box := item_box(item, room)
		if reserved.any(func(area: Rect2): return area.intersects(box)): continue
		if not Rooms.item_error(rooms, index, item).is_empty(): continue
		room.items.append(item)
		return room.items.size() - 1
	return -1


static func item_box(item: Dictionary, room: Dictionary) -> Rect2:
	var size := Rooms.item_bounds(item)
	return Rect2(Rooms.item_origin(item, room) - size * 0.5, size)


static func _room_access(rooms: Array, index: int, outline: PackedVector2Array,
		entries: Array[Vector2], profiles: Dictionary) -> Dictionary:
	var room: Dictionary = rooms[index]
	var level := int(room.get("level", 0))
	var anchors: Array[Vector2] = []
	var reserved: Array[Rect2] = []
	var stairs: Array[Rect2] = []
	var stair_work: Array[Rect2] = []
	for shaft in Rooms.flue_areas(rooms, level):
		stairs.append(shaft)
		reserved.append(shaft.grow(0.06))
	var doors := Rooms.shared_walls(rooms, level).filter(func(edge: Dictionary): return index in edge.owners)
	for wall: Dictionary in doors:
		_add_door_access(wall, Rooms.passage_options(rooms, wall), outline, anchors, reserved)
	for edge: Dictionary in Rooms.exterior_edges(rooms, level):
		if index not in edge.owners:
			continue
		var exit := Rooms.exterior_exit(rooms, edge)
		if not exit.is_empty():
			var a: Vector2 = edge.a
			_add_door_access(edge, Rooms.balcony_opening(exit, a.distance_to(edge.b)), outline, anchors, reserved)
	if level == 0:
		for at in entries:
			if Geometry2D.is_point_in_polygon(at, outline) or _edge_distance(at, outline) <= 0.05:
				anchors.append(at)
				reserved.append(Rect2(at - Vector2.ONE * 0.65, Vector2.ONE * 1.30))
	for stair in Rooms.all_stair_profiles(profiles):
		var bottom: bool = level == stair.level and index == stair.owners[0]
		var top: bool = level == stair.level + 1 and index == stair.owners[1]
		if not bottom and not top:
			continue
		var area: PackedVector2Array = stair.bottom if bottom else stair.top
		reserved.append(Rooms.bounds(area).grow(Rooms.STAIR_ITEM_MARGIN))
		for hole in Rooms.stair_profile_holes(stair):
			stairs.append(hole)
			if bottom: stair_work.append(hole.grow(0.50))
		var direction: Vector2 = (stair.b - stair.a).normalized()
		anchors.append(stair.a - direction * 0.85 if bottom else stair.b + direction * 0.85)
	return {"anchors": anchors, "reserved": reserved, "doors": doors, "stairs": stairs, "stair_work": stair_work}


static func _add_door_access(wall: Dictionary, options: Dictionary, outline: PackedVector2Array,
		anchors: Array[Vector2], reserved: Array[Rect2]) -> void:
	var a: Vector2 = wall.a
	var direction := a.direction_to(wall.b)
	var at := a + direction * float(options.center)
	var inward := direction.orthogonal()
	if not Geometry2D.is_point_in_polygon(at + inward * 0.05, outline):
		inward = -inward
	var half := direction * (float(options.width) * 0.5 + 0.10)
	reserved.append(Rooms.bounds(PackedVector2Array([at - half, at + half,
		at + inward * 1.15 + half, at + inward * 1.15 - half])))
	anchors.append(at + inward * 0.70)


static func _doors_clear(rooms: Array, doors: Array) -> bool:
	for wall: Dictionary in doors:
		if not Rooms.passage_error(rooms, wall, Rooms.passage_options(rooms, wall)).is_empty():
			return false
	return true


static func _edge_distance(point: Vector2, outline: PackedVector2Array) -> float:
	var nearest := INF
	for i in outline.size():
		var edge := Geometry2D.get_closest_point_to_segment(point, outline[i], outline[(i + 1) % outline.size()])
		nearest = minf(nearest, point.distance_squared_to(edge))
	return sqrt(nearest)


static func _lattice(bounds: Rect2) -> Rect2i:
	var start := Vector2i((bounds.position / GRID).ceil())
	var end := Vector2i((bounds.end / GRID).floor())
	return Rect2i(start, end - start + Vector2i.ONE)


static func facade_windows(house: Node3D, level: int) -> Array:
	var windows := []
	for wall: Node in house.get_children():
		if not wall is Node3D or wall.get_meta(Rooms.Plot.LEVEL_META, 0) != level:
			continue
		if Rooms.Plot.placed_opening_kind(wall) != Rooms.Plot.WALL_WINDOW: continue
		var opening := Rooms.Plot.placed_opening_options(wall, 1.0)
		var half := float(opening.width) * 0.5
		var first: Vector3 = wall.transform * Vector3(opening.center - half, 0, 0)
		var last: Vector3 = wall.transform * Vector3(opening.center + half, 0, 0)
		windows.append({"a": Vector2(first.x, first.z), "b": Vector2(last.x, last.z)})
	return windows


static func facade_wall_spans(house: Node3D, level: int) -> Array:
	var spans := []
	for wall: Node in house.get_children():
		if not wall is Node3D or not wall.has_node("Wall") or wall.get_meta(Rooms.Plot.LEVEL_META, 0) != level:
			continue
		if wall.has_meta(Rooms.Plot.ARC_ENDS_META): continue
		var length := Rooms.Plot.wall_end(wall)
		if length <= 0.0: continue
		var start: Vector3 = wall.position
		var end: Vector3 = wall.transform * Vector3(length, 0, 0)
		spans.append({"a": Vector2(start.x, start.z), "b": Vector2(end.x, end.z),
			"depth": Rooms.Plot.wall_depth(wall) * wall.transform.basis.z.length()})
	return spans


static func _wall_faces(outline: PackedVector2Array, facade: Array) -> Array:
	var walls := []
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var direction := a.direction_to(b)
		if maxf(absf(direction.x), absf(direction.y)) < 0.999: continue
		var inward := direction.orthogonal()
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.04, outline): inward = -inward
		# Offset from the centerline on a partition. Shell walls supply actual depth.
		var half_depth := 0.09
		for span: Dictionary in facade:
			if absf(inward.dot(span.a - a)) > 0.03 or absf(inward.dot(span.b - a)) > 0.03: continue
			var left := direction.dot(span.a - a)
			var right := direction.dot(span.b - a)
			if maxf(left, right) <= 0.0 or minf(left, right) >= a.distance_to(b): continue
			half_depth = maxf(half_depth, float(span.depth) * 0.5)
		walls.append({"a": a, "b": b, "inward": inward, "depth": half_depth, "gap": maxf(0.205, half_depth + WALL_GAP)})
	return walls


static func _wall_snap(center: Vector2, facing: Vector2, size: Vector3, faces: Array) -> Vector2:
	var back := center - facing * size.z * 0.5
	var best := Vector2.INF
	var distance := 0.74
	for face: Dictionary in faces:
		if facing.dot(face.inward) < 0.999: continue
		var a: Vector2 = face.a
		var b: Vector2 = face.b
		var along := a.direction_to(b)
		var station := along.dot(back - a)
		if station < size.x * 0.5 or station > a.distance_to(b) - size.x * 0.5: continue
		var projected := a + along * station
		var gap := (back - projected).dot(facing)
		if gap < -0.05 or gap > distance: continue
		best = projected + facing * (float(face.gap) + size.z * 0.5)
		distance = gap
	return best


static func _room_windows(rooms: Array, index: int, walls: Array, facade: Array) -> Array:
	var windows := []
	for wall: Dictionary in walls:
		if wall.owners != [index]: continue
		var start: Vector2 = wall.a
		var end: Vector2 = wall.b
		var inward := Rooms.partition_normal(wall)
		if Rooms.partition_owner(rooms, wall, 1.0) != index: inward = -inward
		var candidates := facade.duplicate()
		var opening: Dictionary = Rooms.room_window(rooms, wall).get("opening", {})
		if not opening.is_empty():
			var direction := start.direction_to(end)
			var center := start + direction * float(opening.center)
			var half := direction * float(opening.width) * 0.5
			candidates.append({"a": center - half, "b": center + half})
		for window: Dictionary in candidates:
			var a: Vector2 = window.a
			var b: Vector2 = window.b
			var center := (a + b) * 0.5
			if Geometry2D.get_closest_point_to_segment(center, start, end).distance_to(center) > 0.06:
				continue
			if windows.any(func(existing: Dictionary) -> bool: return existing.center.distance_to(center) < 0.12): continue
			windows.append({"point": center + inward * 0.75, "inward": inward,
				"center": center,
				"clear": Rooms.bounds(PackedVector2Array([a, b, b + inward * 0.75, a + inward * 0.75])).grow(0.10)})
	return windows


# At the inside corner of an orthogonal L, exclude the missing quadrant and
# the bend. The two remaining rectangles are the usable wings.
static func _kitchen_wings(outline: PackedVector2Array, bounds: Rect2) -> Dictionary:
	for corner in outline:
		if not bounds.grow(-0.01).has_point(corner): continue
		var quadrants := [
			Rect2(bounds.position, corner - bounds.position),
			Rect2(Vector2(corner.x, bounds.position.y), Vector2(bounds.end.x - corner.x, corner.y - bounds.position.y)),
			Rect2(Vector2(bounds.position.x, corner.y), Vector2(corner.x - bounds.position.x, bounds.end.y - corner.y)),
			Rect2(corner, bounds.end - corner),
		]
		var missing: Array[int] = []
		for i in quadrants.size():
			if not Geometry2D.is_point_in_polygon(quadrants[i].get_center(), outline): missing.append(i)
		if missing.size() != 1: continue
		var hole := quadrants[missing[0]] as Rect2
		var clipped := Geometry2D.intersect_polygons(outline, Rooms._rect_outline(hole))
		if not clipped.is_empty(): continue
		var bend := quadrants[missing[0] ^ 3] as Rect2
		if not Geometry2D.clip_polygons(Rooms._rect_outline(bend), outline).is_empty(): continue
		var legs := [quadrants[missing[0] ^ 1], quadrants[missing[0] ^ 2]]
		if not legs.all(func(wing: Rect2): return minf(wing.size.x, wing.size.y) >= 1.75 \
				and Geometry2D.clip_polygons(Rooms._rect_outline(wing), outline).is_empty()):
			continue
		legs.sort_custom(func(a: Rect2, b: Rect2): return minf(a.size.x, a.size.y) < minf(b.size.x, b.size.y))
		return {"work": legs[0], "dining": legs[1]}
	return {}


static func _rank_poses(model: Dictionary, wall: bool, role: String, near: Dictionary,
		outline: PackedVector2Array, bounds: Rect2, preferred: Dictionary, rules: Dictionary) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = []
	var grid := _lattice(bounds)
	var size := Rooms.item_size(model)
	var nearby: Rect2 = near.get("box", Rect2())
	var zone: Rect2 = rules.zone
	var position: String = rules.position
	var windows: Array = rules.windows
	var wall_faces: Array = rules.wall_faces
	var snapped_poses := {}
	for y in range(grid.position.y, grid.end.y):
		for x in range(grid.position.x, grid.end.x):
			var cell := Vector2(x, y) * GRID
			for turn in 4:
				var facing := Vector2.DOWN.rotated(turn * PI / 2.0)
				if position in ["foot", "bedside"] and not near.is_empty() and facing.dot(near.facing) < 0.999:
					continue
				if position == "under" and absf(facing.dot(near.facing)) < 0.999: continue
				var center := cell
				var snapped := wall and not wall_faces.is_empty()
				if snapped:
					center = _wall_snap(cell, facing, size, wall_faces)
					if not center.is_finite(): continue
					var key := Vector3i(roundi(center.x * 1000.0), roundi(center.y * 1000.0), turn)
					if snapped_poses.has(key): continue
					snapped_poses[key] = true
				if not Geometry2D.is_point_in_polygon(center, outline): continue
				var target := center.clamp(nearby.position, nearby.end)
				var distance := center.distance_to(target)
				if not near.is_empty() and position not in ["bedside", "under", "prefer_head_wall"] and (distance < 0.27 or distance > 1.25): continue
				var footprint := Vector2(size.x, size.z) if turn % 2 == 0 else Vector2(size.z, size.x)
				var box := Rect2(center - footprint * 0.5, footprint)
				if role != "hearth" and zone.has_area() and not zone.encloses(box): continue
				if role == "wardrobe" and windows.any(func(window: Dictionary): return window.clear.intersects(box)):
					continue
				var back := center - facing * size.z * 0.5
				var front := center + facing * (size.z * 0.5 + CLEARANCE + 0.12)
				if role == "bed":
					var side := facing.orthogonal() * (size.x * 0.5 + CLEARANCE + 0.12)
					var left := center + side
					var right := center - side
					var left_open := Geometry2D.is_point_in_polygon(left, outline)
					if left_open: front = left
					if Geometry2D.is_point_in_polygon(right, outline) and (not left_open or _edge_distance(right, outline) > _edge_distance(left, outline)):
						front = right
				if (role == "chair" or position == "seat") and not near.is_empty():
					if facing.dot(center.direction_to(target)) < 0.91:
						continue
					front = center - facing * (size.z * 0.5 + CLEARANCE + 0.12)
				if not Geometry2D.is_point_in_polygon(back, outline) or not Geometry2D.is_point_in_polygon(front, outline):
					continue
				var wall_gap := _edge_distance(back, outline)
				if wall and not snapped and wall_gap > 0.72:
					continue
				var center_cost := center.distance_squared_to(zone.get_center() if zone.has_area() else bounds.get_center())
				var desired_gap := 0.15 if role in ["wardrobe", "sideboard", "counter"] else 0.25
				var cost := center_cost * 0.04 if wall else center_cost
				if wall and not snapped: cost += absf(wall_gap - desired_gap) * 40.0
				var hearth_box: Rect2 = rules.get("hearth_box", Rect2())
				if role == "counter" and hearth_box.has_area():
					cost += center.distance_squared_to(hearth_box.get_center()) * 0.5
				if role == "hearth":
					var interior: bool = rules.partitions.any(func(edge: Dictionary) -> bool:
						return Geometry2D.get_closest_point_to_segment(back, edge.a, edge.b).distance_to(back) < 0.40)
					if wall_gap > 0.32: continue
					cost = center.distance_squared_to(rules.hearth_center) * 1.5
					if not interior: cost += 12.0
					if interior and not rules.hearth_corners.is_empty():
						var nearest := INF
						for corner: Vector2 in rules.hearth_corners:
							nearest = minf(nearest, back.distance_squared_to(corner))
						cost = nearest * 2.0
					if zone.has_area() and not zone.encloses(box): cost += 8.0 if interior else 36.0
				if role == "bed":
					var chest_access := center + facing * (size.z * 0.5 + Rooms.CHEST_SIZE.z + CLEARANCE + 0.22)
					if not Geometry2D.is_point_in_polygon(chest_access, outline): cost += 10.0
				if not near.is_empty():
					cost = absf(distance - (0.48 if role == "chair" else 0.38)) * 20.0
					cost += center.distance_squared_to(nearby.get_center()) * 0.25
				if position == "foot" and not near.is_empty():
					var foot: Vector2 = near.foot
					if (back - foot).dot(facing) < 0.05: continue
					cost = center.distance_squared_to(foot + facing * (size.z * 0.5 + 0.13)) * 30.0
				if position == "bedside" and not near.is_empty():
					var head: Vector2 = near.head
					var delta := back - head
					var lateral := absf(delta.dot(facing.orthogonal()))
					var neighbor_gap := lateral - (float(near.width) + size.x) * 0.5
					if absf(delta.dot(facing)) > 0.22 or neighbor_gap < 0.05 or neighbor_gap > 0.60:
						continue
					cost = absf(neighbor_gap - 0.10) * 20.0
				if position == "under":
					if not box.encloses(nearby): continue
					cost = center.distance_squared_to(nearby.get_center())
				if position == "prefer_head_wall":
					var head: Vector2 = near.head
					var offset := back - head
					cost = offset.length_squared() * 0.2 + absf(offset.dot(facing)) * 5.0
					cost += (1.0 - facing.dot(near.facing)) * 5.0
				if position == "stove_side":
					var side_offset: Vector2 = center - nearby.get_center()
					var forward: float = absf(side_offset.dot(near.facing))
					cost = absf(distance - 0.36) * 15.0 + forward * 10.0 + (1.0 - facing.dot(near.facing)) * 2.0
					if forward > 0.48: cost += 20.0
				if position == "window" and not windows.is_empty():
					cost = INF
					for window: Dictionary in windows:
						cost = minf(cost, center.distance_squared_to(window.point) * 20.0 \
							+ (1.0 - facing.dot(window.inward)) * 3.0)
				var item := model.duplicate()
				item.at = center - bounds.position
				item.turn = turn
				if item.at == preferred.get("at") and turn == preferred.get("turn", -1):
					cost -= 100000.0
				ranked.append({"item": item, "front": front, "cost": cost + ranked.size() * 0.0000001})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary): return a.cost < b.cost)
	return ranked


static func _walk_cells(outline: PackedVector2Array, bounds: Rect2, stairs: Array[Rect2]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var grid := _lattice(bounds)
	for y in range(grid.position.y, grid.end.y):
		for x in range(grid.position.x, grid.end.x):
			var at := Vector2(x, y) * GRID
			if not Geometry2D.is_point_in_polygon(at, outline) or _edge_distance(at, outline) < CLEARANCE:
				continue
			if stairs.any(func(rect: Rect2): return rect.grow(CLEARANCE).has_point(at)):
				continue
			cells.append(Vector2i(x, y))
	return cells


static func _paths_open(cells: Array[Vector2i], room: Dictionary, center: Vector2, targets: Array[Vector2]) -> bool:
	var obstacles: Array[Rect2] = []
	for item: Dictionary in room.items:
		if Rooms.blocks_floor(item):
			obstacles.append(item_box(item, room).grow(CLEARANCE))
	var free := {}
	for cell in cells:
		var at := Vector2(cell) * GRID
		if not obstacles.any(func(box: Rect2): return box.has_point(at)):
			free[cell] = true
	var required: Array[Vector2i] = []
	for target in targets:
		var nearest := _nearest_cell(free, target, 0.55)
		if not free.has(nearest):
			return false
		required.append(nearest)
	var start := _nearest_cell(free, center, INF) if required.is_empty() else required[0]
	if not free.has(start):
		return false
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for direction: Vector2i in NEIGHBORS:
			var step := cell + direction
			if free.has(step) and not visited.has(step):
				visited[step] = true
				queue.append(step)
	return visited.size() >= free.size() * 0.95 and required.all(func(cell: Vector2i): return visited.has(cell))


static func _nearest_cell(cells: Dictionary, point: Vector2, limit: float) -> Vector2i:
	var nearest := Vector2i(2147483647, 2147483647)
	var distance := limit * limit
	for cell: Vector2i in cells:
		var candidate := (Vector2(cell) * GRID).distance_squared_to(point)
		if candidate < distance:
			distance = candidate
			nearest = cell
	return nearest

