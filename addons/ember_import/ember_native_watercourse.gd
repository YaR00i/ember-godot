@tool
extends RefCounted
## Native river profiles. Terrain3D owns the floor, the plan owns the axis,
## and a scene node carries the water mesh and the reversible terrain edit.

const Math = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const WaterShader = preload("res://world_look/water.gdshader")
const TAG := &"_ember_watercourse_id"
const CUT := &"_ember_watercourse_cut"
const FOOTPRINT := &"_ember_watercourse_footprint"
const LEGACY := &"ember_canal_wet_width_m"
const BANK := 0.85
const JOIN_DISTANCE := 2.5


static func targets(site, exclude: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for node in site.props.get_children():
		if not node is Path3D or node.curve == null: continue
		var id := str(node.get_meta(TAG, ""))
		if id == exclude and not id.is_empty(): continue
		if id.is_empty() and not node.has_meta(LEGACY): continue
		var target := _node_target(site, node, id if not id.is_empty() else "@/" + str(site.props.get_path_to(node)))
		if not target.is_empty(): result.append(target)
	return result


static func _node_target(site, node: Path3D, id: String) -> Dictionary:
	var water := node.get_node_or_null("Вода") as MeshInstance3D
	if water == null or not water.material_override is ShaderMaterial: return {}
	var transform: Transform3D = node.global_transform if node.is_inside_tree() else site.props.global_transform * node.transform
	var heights := {}
	var shore := _outline_of_water(site, water, transform * water.transform, heights)
	var outline: PackedVector2Array = node.get_meta(FOOTPRINT, PackedVector2Array())
	if outline.is_empty(): outline = shore
	if outline.is_empty(): return {}
	var target := _axis_target(site, node.curve, transform, id, outline)
	if not target.is_empty():
		target.node = node
		target.material = water.material_override
		target.shore = shore
		target.shore_heights = heights
	return target


static func _axis_target(site, curve: Curve3D, transform: Transform3D, id: String, outline: PackedVector2Array) -> Dictionary:
	var axis := Curve2D.new()
	var levels := PackedFloat32Array()
	for local: Vector3 in curve.get_baked_points():
		var world := transform * local
		var point: Vector2 = site.coords(world)
		if axis.point_count > 0 and axis.get_point_position(axis.point_count - 1).distance_squared_to(point) < 0.00001:
			continue
		axis.add_point(point)
		levels.append(world.y)
	if axis.point_count < 2: return {}
	return {"id": id, "axis": axis, "levels": levels, "outline": outline}


static func _outline_of_water(site, water: MeshInstance3D, transform: Transform3D, heights: Dictionary) -> PackedVector2Array:
	if water.mesh == null: return PackedVector2Array()
	var faces := water.mesh.get_faces()
	var edges := {}
	for index in range(0, faces.size(), 3):
		for side in 3:
			var world_a := transform * faces[index + side]
			var world_b := transform * faces[index + (side + 1) % 3]
			var a: Vector2 = site.coords(world_a).snapped(Vector2.ONE * 0.001)
			var b: Vector2 = site.coords(world_b).snapped(Vector2.ONE * 0.001)
			heights[a] = world_a.y
			if a == b: continue
			if a.x > b.x or (a.x == b.x and a.y > b.y):
				var temp := a
				a = b
				b = temp
			var key := Vector4(a.x, a.y, b.x, b.y)
			if edges.has(key): edges.erase(key)
			else: edges[key] = true
	var neighbors := {}
	for key: Vector4 in edges:
		var a := Vector2(key.x, key.y)
		var b := Vector2(key.z, key.w)
		if not neighbors.has(a): neighbors[a] = []
		if not neighbors.has(b): neighbors[b] = []
		neighbors[a].append(b)
		neighbors[b].append(a)
	if neighbors.is_empty(): return PackedVector2Array()
	var start: Vector2 = neighbors.keys()[0]
	var outline := PackedVector2Array([start])
	var previous := start
	var point: Vector2 = neighbors[start][0]
	while point != start and outline.size() <= neighbors.size():
		outline.append(point)
		var sides: Array = neighbors[point]
		if sides.size() != 2: return PackedVector2Array()
		var next: Vector2 = sides[1] if sides[0] == previous else sides[0]
		previous = point
		point = next
	return outline if point == start and outline.size() == neighbors.size() else PackedVector2Array()


static func snap(point: Vector2, candidates: Array[Dictionary]) -> Dictionary:
	var best := JOIN_DISTANCE
	var result := {}
	for target in candidates:
		var axis: Curve2D = target.axis
		var offset := axis.get_closest_offset(point)
		var at := axis.sample_baked(offset)
		if not Geometry2D.is_point_in_polygon(at, target.outline):
			# The quarry guide runs past the actual rounded ends.
			var valid := INF
			for station in axis.get_baked_points():
				if Geometry2D.is_point_in_polygon(station, target.outline) and point.distance_to(station) < valid:
					valid = point.distance_to(station)
					at = station
			if not is_finite(valid): continue
			offset = axis.get_closest_offset(at)
		var distance := point.distance_to(at)
		if distance >= best and not Geometry2D.is_point_in_polygon(point, target.outline): continue
		if not result.is_empty() and distance >= best: continue
		best = distance
		result = {"target": target, "point": at, "fraction": offset / axis.get_baked_length(),
			"level": _target_level(target, offset)}
	return result


static func resolve(link: Dictionary, candidates: Array[Dictionary]) -> Dictionary:
	for target in candidates:
		if target.id != link.get("host", ""): continue
		var axis: Curve2D = target.axis
		var fraction: float = link.fraction
		var offset := fraction * axis.get_baked_length()
		return {"target": target, "point": axis.sample_baked(offset), "fraction": fraction,
			"level": _target_level(target, offset)}
	return {}


static func stone_end(site, join: Dictionary) -> Dictionary:
	if join.is_empty(): return {}
	var canal: Path3D = join.target.node
	var bank := canal.get_node_or_null("Берега")
	if bank == null or not bank.has_method("end_at") or bank.bank_style != 1: return {}
	var point: Vector2 = join.point + site.origin
	var at := Vector3(point.x, join.level, point.y)
	return {"bank": bank, "at": at, "end": bank.end_at(at)}


static func lake_at(site, point: Vector2) -> Dictionary:
	var world: Vector2 = point + site.origin
	for node in site.props.get_children():
		if node is Path3D: continue
		var water := node as MeshInstance3D
		if water == null: water = node.get_node_or_null("Вода") as MeshInstance3D
		if water == null or not water.visible or water.mesh == null: continue
		var material := water.get_active_material(0) as ShaderMaterial
		if material == null or material.shader != WaterShader:
			continue
		if material.get_shader_parameter("terrain_clipmap") != false: continue
		var bounds := water.get_aabb()
		if bounds.size.y > 0.02 or water.global_basis.y.normalized().dot(Vector3.UP) < 0.999: continue
		var local := water.to_local(Vector3(world.x, water.global_position.y, world.y))
		if not Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)).has_point(Vector2(local.x, local.z)):
			continue
		var polygon := _outline_of_water(site, water, water.global_transform, {})
		if polygon.is_empty() or not Geometry2D.is_point_in_polygon(point, polygon): continue
		return {"outline": polygon, "level": water.to_global(bounds.position).y,
			"material": material, "path": site.props.get_path_to(water)}
	return {}


static func _target_level(target: Dictionary, offset: float) -> float:
	var axis: Curve2D = target.axis
	var levels: PackedFloat32Array = target.levels
	var walked := 0.0
	for index in range(1, axis.point_count):
		var span := axis.get_point_position(index).distance_to(axis.get_point_position(index - 1))
		if offset <= walked + span:
			return lerpf(levels[index - 1], levels[index], (offset - walked) / span)
		walked += span
	return levels[-1]


static func profile(site, points: PackedVector2Array, settings: Dictionary, join: Dictionary) -> Dictionary:
	var error: String = Math.river_path_error(points, site.extent)
	if not error.is_empty(): return {"error": error}
	var axis := Math.river_curve(points)
	var width: float = settings.width_m
	var lake := lake_at(site, points[0])
	var start: float = lake.get("level", settings.source_m)
	var finish: float = join.get("level", settings.end_m)
	if start < finish - 0.001:
		return {"error": "У истока вода должна быть выше устья или на том же уровне."}
	var line := axis.get_baked_points()
	var shapes := Geometry2D.offset_polyline(line, width * 0.5 + 0.20,
		Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	if shapes.size() != 1:
		return {"error": "Русло пересекает себя. Разведите точки или уменьшите ширину."}
	var outline := shapes[0]
	var surface: Array[PackedVector2Array] = [outline]
	var quay_end := 0
	if not lake.is_empty():
		surface = Geometry2D.clip_polygons(outline, lake.outline)
		if surface.size() != 1:
			return {"error": "Река должна выходить из озера одним концом."}
	if not join.is_empty():
		var host := join.target.get("node") as Path3D
		var quay := host.get_node_or_null("Берега/КаменнаяКладка") as Node3D if host != null else null
		if quay != null and quay.visible:
			var masonry := stone_end(site, join)
			if masonry.is_empty() or masonry.end == 0 or (masonry.bank.open_ends & masonry.end) == 0:
				return {"error": "Канал закрыт кладкой. Выберите один из его торцов и откройте его."}
			var world_outline := PackedVector2Array()
			for point in outline: world_outline.append(point + site.origin)
			quay_end = masonry.bank.opening_for_river(masonry.at, world_outline)
			if quay_end == 0:
				return {"error": "Русло должно войти через открытый торец. Выровняйте или сузьте линию."}
		surface = Geometry2D.clip_polygons(surface[0], join.target.outline)
		if surface.size() != 1 or Geometry2D.is_polygon_clockwise(surface[0]):
			return {"error": "Примыкание должно входить в берег одним концом. Поправьте последние точки."}
	return {"axis": axis, "points": points, "outline": outline, "surface": surface[0],
		"start": start, "finish": finish, "width": width, "depth": settings.depth_m, "join": join,
		"lake": lake, "quay_end": quay_end}


static func dependents(plan: Resource, host: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var children := {}
	for region: Dictionary in plan.regions:
		var parent: String = region.get("river_join", {}).get("host", "")
		if parent.is_empty(): continue
		if not children.has(parent): children[parent] = []
		children[parent].append(region)
	var seen := {host: true}
	var pending := PackedStringArray([host])
	var index := 0
	while index < pending.size():
		for region: Dictionary in children.get(pending[index], []):
			if seen.has(region.id): continue
			seen[region.id] = true
			result.append(region)
			pending.append(region.id)
		index += 1
	return result


static func edit_targets(site, plan: Resource, id: String) -> Array[Dictionary]:
	var excluded := {id: true}
	for region in dependents(plan, id): excluded[region.id] = true
	return targets(site, id).filter(func(target: Dictionary): return not excluded.has(target.id))


static func dependent_preview(site, plan: Resource, id: String, river: Dictionary) -> Dictionary:
	var profiles: Array[Dictionary] = []
	var candidates: Array[Dictionary] = [_preview_target(site, id, river)]
	for region in dependents(plan, id):
		var branch := _record_profile(site, region, candidates)
		if branch.has("error"):
			return {"profiles": profiles, "error": "%s — %s" % [region.name, branch.error]}
		profiles.append(branch)
		candidates.append(_preview_target(site, region.id, branch))
	return {"profiles": profiles}


static func _preview_target(site, id: String, river: Dictionary) -> Dictionary:
	return _axis_target(site, _water_curve(site, river), site.props.global_transform, id, river.outline)


static func _record_profile(site, region: Dictionary, candidates: Array[Dictionary]) -> Dictionary:
	var link: Dictionary = region.get("river_join", {})
	var join := resolve(link, candidates)
	if not link.is_empty() and join.is_empty():
		return {"error": "Выберите принимающее русло вне сети его притоков."}
	var points: PackedVector2Array = region.points_m.duplicate()
	if not join.is_empty(): points[-1] = join.point
	var settings: Dictionary = region.parameters.duplicate()
	settings.merge(region.native_water)
	return profile(site, points, settings, join)


static func stage_edit(site, plan: Resource, root: Dictionary, remove: bool) -> Dictionary:
	var id: String = root.id
	var branches := dependents(plan, id)
	if remove and not branches.is_empty():
		return {"error": "К этому руслу привязан приток. Сначала перенесите или уберите его."}
	var records: Array[Dictionary] = [root]
	records.append_array(branches)
	var previous: Array[Node3D] = []
	var changes: Array[Dictionary] = []
	for region in records:
		var old: Node3D = site.find_piece(TAG, region.id)
		if old != null: previous.append(old)
		elif plan.index_of(region.id) >= 0:
			return {"error": "%s — в сцене отсутствует узел русла." % region.name}
		changes.append({"old": old, "new": null})
	var restored := _restore_cuts(site.terrain, previous)
	if restored.has("error"): return restored
	var heights: Dictionary = restored.heights
	if remove:
		plan.regions.remove_at(plan.index_of(id))
	else:
		var candidates := edit_targets(site, plan, id)
		for index in records.size():
			var region := records[index]
			var river := _record_profile(site, region, candidates)
			if river.has("error"): return _failed_edit(changes, region.name, river.error)
			var cut := _stage_cut(site, plan, river, heights, candidates)
			if cut.has("error"): return _failed_edit(changes, region.name, cut.error)
			var material: ShaderMaterial
			if index > 0:
				var old_water := changes[index].old.get_node_or_null("Вода") as MeshInstance3D
				if old_water != null: material = old_water.material_override as ShaderMaterial
			var node := make_node(site, region.id, river, cut, material)
			if node == null: return _failed_edit(changes, region.name, "Не удалось создать поверхность воды.")
			changes[index].new = node
			candidates.append(_node_target(site, node, region.id))
			var next := region.duplicate(true)
			next.points_m = river.points
			next.bounds = Math.river_bounds(river.points, next.parameters, site.extent)
			next.native_water = {"source_m": river.start, "end_m": river.finish,
				"source_path": river.lake.get("path", NodePath())}
			if int(river.quay_end) != 0: next.river_join.quay_end = river.quay_end
			var plan_index: int = plan.index_of(next.id)
			if plan_index < 0: plan.regions.append(next)
			else: plan.regions[plan_index] = next
	plan.upgrade_local_layers()
	var errors: Array[String] = plan.validation_errors(site.extent)
	if not errors.is_empty(): return _failed_edit(changes, root.name, errors[0])
	return {"changes": changes, "transaction": _terrain_transaction(site.terrain, heights),
		"branches": branches.size()}


static func _failed_edit(changes: Array[Dictionary], title: String, message: String) -> Dictionary:
	for change in changes:
		if change.new != null: change.new.free()
	return {"error": "%s — %s" % [title, message]}


static func _restore_cuts(terrain: Terrain3D, previous: Array[Node3D]) -> Dictionary:
	var spacing := terrain.vertex_spacing
	var cells := {}
	for node in previous:
		var patch: Dictionary = node.get_meta(CUT, {})
		if patch.is_empty(): continue
		if not is_equal_approx(float(patch.spacing), spacing):
			return {"error": "Шаг Terrain3D изменился. Сначала восстановите прежнюю сетку рельефа."}
		for index in patch.cells.size():
			var cell := Vector2i(patch.cells[index])
			if not cells.has(cell): cells[cell] = []
			cells[cell].append(Vector2(patch.after[index], patch.before[index]))
	var heights := {}
	for cell: Vector2i in cells:
		var layers: Array = cells[cell]
		# Each cut lowers the ground. Reverse the actual layers at shared cells,
		# even if the rivers were originally edited in a different order.
		layers.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
		var current := _height_at_cell(terrain, cell, {})
		for layer: Vector2 in layers:
			if not is_equal_approx(current, layer.x):
				return {"error": "Высота дна изменилась после выемки. Сеть русел сохранена в прежнем виде."}
			current = layer.y
		heights[cell] = current
	return {"heights": heights}


static func _height_at_cell(terrain: Terrain3D, cell: Vector2i, heights: Dictionary) -> float:
	if heights.has(cell): return heights[cell]
	var at := Vector2(cell) * terrain.vertex_spacing
	return terrain.data.get_height(Vector3(at.x, 0, at.y))


static func _terrain_transaction(terrain: Terrain3D, heights: Dictionary) -> Dictionary:
	var transaction := _empty_patch(terrain.vertex_spacing)
	for cell: Vector2i in heights:
		_add_change(transaction, cell, _height_at_cell(terrain, cell, {}), heights[cell])
	return transaction


static func _stage_cut(site, plan: Resource, profile_data: Dictionary, heights: Dictionary, candidates: Array[Dictionary]) -> Dictionary:
	var terrain: Terrain3D = site.terrain
	var data := terrain.data
	var spacing := terrain.vertex_spacing
	var axis: Curve2D = profile_data.axis
	var river: PackedVector2Array = profile_data.outline
	var join: Dictionary = profile_data.join
	var host_outline: PackedVector2Array = join.target.outline if not join.is_empty() else PackedVector2Array()
	var lake_outline: PackedVector2Array = profile_data.lake.get("outline", PackedVector2Array())
	var protected := Geometry2D.offset_polygon(river, BANK, Geometry2D.JOIN_ROUND)
	if protected.size() != 1: return {"error": "Берега пересекаются. Разведите точки русла."}
	var exclusion := conflict(site, plan, protected[0], profile_data)
	if not exclusion.is_empty(): return {"error": exclusion}
	for other in candidates:
		if not join.is_empty() and other.id == join.target.id: continue
		if not Geometry2D.intersect_polygons(protected[0], other.outline).is_empty():
			return {"error": "Русло пересекает другую воду. Выберите одну линию для примыкания в конце."}
	var banks := _check_bank_support(site, profile_data, heights)
	if not banks.is_empty(): return {"error": banks}
	var bounds := Rect2(river[0], Vector2.ZERO)
	for point in river: bounds = bounds.expand(point)
	bounds = bounds.grow(BANK + spacing)
	var first := Vector2i(((bounds.position + site.origin) / spacing).floor())
	var last := Vector2i(((bounds.end + site.origin) / spacing).ceil())
	var patch := _empty_patch(spacing)
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var cell := Vector2i(x, z)
			var world := Vector2(cell) * spacing
			var point: Vector2 = world - site.origin
			var offset := axis.get_closest_offset(point)
			var distance := point.distance_to(axis.sample_baked(offset))
			var half := float(profile_data.width) * 0.5
			if distance >= half + BANK: continue
			var pos := Vector3(world.x, 0, world.y)
			var original := _height_at_cell(terrain, cell, heights)
			if not is_finite(original) or data.get_control_hole(pos):
				return {"error": "Русло требует сплошного региона Terrain3D без отверстий."}
			var level := level_at(profile_data, offset)
			var in_lake := not lake_outline.is_empty() and Geometry2D.is_point_in_polygon(point, lake_outline)
			var in_host := not host_outline.is_empty() and Geometry2D.is_point_in_polygon(point, host_outline)
			if (in_lake or in_host) and original < level - 0.05:
				# Preserve the wetted bed of the receiving river.
				continue
			var floor := level - float(profile_data.depth) * (1.0 - 0.87 * smoothstep(half * 0.65, half, distance))
			if distance > half:
				floor = lerpf(floor, original, smoothstep(half, half + BANK, distance))
			var after := minf(original, floor)
			if not is_equal_approx(original, after):
				_add_change(patch, cell, original, after)
	for index in patch.cells.size():
		heights[Vector2i(patch.cells[index])] = patch.after[index]
	return patch


static func conflict(site, plan: Resource, outline: PackedVector2Array, river: Dictionary) -> String:
	for region: Dictionary in plan.regions:
		var kind: String = region.kind
		var shapes: Array[PackedVector2Array] = []
		if kind == "road":
			var curve := Math.road_curve(region)
			shapes = Geometry2D.offset_polyline(curve.get_baked_points(), float(region.parameters.width_m) * 0.5 + 0.10,
				Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
		elif kind == "construction":
			shapes.append(Math.plan_controls(region))
		for shape in shapes:
			if not Geometry2D.intersect_polygons(outline, shape).is_empty():
				return "Берег пересекает «%s». Передвиньте русло или подготовьте мост." % region.name
	for piece in site.props.get_children():
		var terrace: Dictionary = piece.get_meta(&"_ember_terrace_piece", {})
		if not terrace.is_empty():
			var shapes := Geometry2D.offset_polyline(terrace.points, 1.25, Geometry2D.JOIN_SQUARE, Geometry2D.END_SQUARE)
			if not shapes.is_empty() and not Geometry2D.intersect_polygons(outline, shapes[0]).is_empty():
				return "Русло пересекает стену или лестницу. Освободите проход."
		var ends: PackedVector2Array = piece.get_meta(&"_ember_bridge_axes", PackedVector2Array())
		for end in ends:
			if _close_to_polygon(end, outline, 1.35):
				return "Выемка затрагивает въезд на мост."
		if ends.size() != 2: continue
		var line: PackedVector2Array = river.axis.get_baked_points()
		var at: Vector3 = piece.global_position
		for index in range(line.size() - 1):
			var crossing: Variant = Geometry2D.segment_intersects_segment(ends[0], ends[1], line[index], line[index + 1])
			if crossing != null and level_at(river, river.axis.get_closest_offset(crossing)) >= at.y - 0.08:
				return "Уровень воды слишком высок для моста."
	return ""


static func _close_to_polygon(point: Vector2, polygon: PackedVector2Array, distance: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon): return true
	for index in polygon.size():
		var at := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index+1) % polygon.size()])
		if point.distance_to(at) <= distance: return true
	return false


static func _check_bank_support(site, river: Dictionary, heights: Dictionary) -> String:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var width: float = river.width
	var end_skip := width if not river.join.is_empty() else 0.0
	var station := minf(width, length * 0.25)
	var terrain: Terrain3D = site.terrain
	while station < length - end_skip:
		var center := axis.sample_baked(station)
		var forward := axis.sample_baked(station - 0.20).direction_to(axis.sample_baked(station + 0.20))
		var across := forward.orthogonal() * (width * 0.5 + BANK)
		var y := level_at(river, station)
		for side in [-1.0, 1.0]:
			var at: Vector2 = center + across * float(side) + site.origin
			var cell := Vector2i((at / terrain.vertex_spacing).round())
			var ground: float = terrain.data.get_surface_height(Vector3(at.x, 0, at.y))
			if heights.has(cell): ground = heights[cell]
			if not is_finite(ground) or ground < y - 0.04:
				return "Вода выше берега у %.1f, %.1f. Опустите её уровень или поднимите берег в Terrain3D." % [at.x, at.y]
		station += 0.5
	return ""


static func _empty_patch(spacing: float) -> Dictionary:
	return {"spacing": spacing, "cells": PackedVector2Array(),
		"before": PackedFloat32Array(), "after": PackedFloat32Array()}


static func _add_change(patch: Dictionary, cell: Vector2i, before: float, after: float) -> void:
	if is_equal_approx(before, after): return
	patch.cells.append(Vector2(cell))
	patch.before.append(before)
	patch.after.append(after)


static func level_at(river: Dictionary, offset: float) -> float:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var settle := minf(length * 0.25, float(river.width) * 0.75)
	var source_settle := settle if not river.lake.is_empty() else 0.0
	return lerpf(float(river.start), float(river.finish),
		clampf((offset - source_settle) / (length - settle - source_settle), 0.0, 1.0))


static func make_node(site, id: String, river: Dictionary, cut: Dictionary, keep_material: ShaderMaterial = null) -> Path3D:
	var outline: PackedVector2Array = river.surface
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.is_empty(): return null
	var material: ShaderMaterial = site.terrain.ocean_material as ShaderMaterial
	if not river.lake.is_empty(): material = river.lake.material
	if not river.join.is_empty(): material = river.join.target.material
	if keep_material != null: material = keep_material
	if material == null or material.shader != WaterShader:
		material = ShaderMaterial.new()
		material.shader = WaterShader
	else:
		material = material.duplicate() as ShaderMaterial
	material.resource_local_to_scene = true
	material.set_shader_parameter("terrain_clipmap", false)
	material.set_shader_parameter("_water_half_size", Vector2.ZERO)
	if river.join.is_empty() and river.lake.is_empty():
		material.set_shader_parameter("wave_height", 0.015)
		material.set_shader_parameter("visible_depth", float(river.depth) + 1.2)
	var path := Path3D.new()
	path.name = "Река_" + id.get_slice("_", 1)
	path.set_meta(TAG, id)
	path.set_meta(CUT, cut)
	path.set_meta(FOOTPRINT, river.outline)
	path.curve = _water_curve(site, river)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertices := PackedVector3Array()
	for point in outline: vertices.append(_surface_point(site, river, point))
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		if (c-a).cross(b-a).y < 0.0:
			var tmp := b
			b = c
			c = tmp
		for point in [a,b,c]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(point)
	var water := MeshInstance3D.new()
	water.name = "Вода"
	water.mesh = surface.commit()
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	path.add_child(water)
	return path


static func _surface_point(site, river: Dictionary, point: Vector2) -> Vector3:
	var join: Dictionary = river.join
	if not join.is_empty():
		var shore: PackedVector2Array = join.target.shore
		var heights: Dictionary = join.target.shore_heights
		for index in shore.size():
			var a := shore[index]
			var b := shore[(index + 1) % shore.size()]
			var edge := Geometry2D.get_closest_point_to_segment(point, a, b)
			if point.distance_squared_to(edge) > 0.000004: continue
			var level := lerpf(heights[a], heights[b], a.distance_to(edge) / a.distance_to(b))
			var world: Vector2 = point + site.origin
			return site.props.to_local(Vector3(world.x, level, world.y))
	return _water_point(site, river, point)


static func _water_curve(site, river: Dictionary) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.25
	var axis: Curve2D = river.axis
	for point in axis.get_baked_points():
		curve.add_point(_water_point(site, river, point))
	return curve


static func _water_point(site, river: Dictionary, point: Vector2) -> Vector3:
	var world: Vector2 = point + site.origin
	var axis: Curve2D = river.axis
	var y := level_at(river, axis.get_closest_offset(point))
	return site.props.to_local(Vector3(world.x, y, world.y))


static func apply(terrain: Terrain3D, patch: Dictionary, use_after: bool) -> void:
	var data := terrain.data
	var heights: PackedFloat32Array = patch.after if use_after else patch.before
	var touched := {}
	var bounds := Rect2()
	var low := INF
	var high := -INF
	for index in heights.size():
		var world: Vector2 = patch.cells[index] * float(patch.spacing)
		var position := Vector3(world.x, 0, world.y)
		data.set_height(position, heights[index])
		touched[data.get_region_location(position)] = true
		bounds = Rect2(world, Vector2.ZERO) if index == 0 else bounds.expand(world)
		low = minf(low, minf(patch.before[index], patch.after[index]))
		high = maxf(high, maxf(patch.before[index], patch.after[index]))
	if touched.is_empty(): return
	for key: Vector2i in touched:
		var region := data.get_region(key)
		region.modified = true
		region.edited = true
	data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	bounds = bounds.grow(float(patch.spacing))
	var area := AABB(Vector3(bounds.position.x, low - 3.0, bounds.position.y),
		Vector3(bounds.size.x, high - low + 6.0, bounds.size.y))
	terrain.instancer.update_transforms(area)
	terrain.collision.update(Vector2i(2147483647, 2147483647), true)
	for key: Vector2i in touched:
		data.get_region(key).edited = false
