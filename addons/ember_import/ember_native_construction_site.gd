@tool
extends RefCounted
## Adapter from a Terrain3D map to the existing Ember road, lot and house builders.

const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const Math = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const Layout = preload("res://addons/ember_import/ember_building_layout.gd")
const Buildings = preload("res://addons/ember_import/ember_voxel_building_generator.gd")
const ORIGIN := &"_ember_construction_origin"
const HOUSE := &"_ember_construction_house"
const ROAD := &"_ember_construction_road"
const MEDIAN := &"РазделительнаяПолоса"
const STYLES := &"_ember_construction_styles"
const TERRACE := &"_ember_terrace_piece"
const WALL_ID := &"_ember_construction_wall_id"
const LOT_FENCE := &"_ember_construction_lot_fence"
const TERRACE_WIDTHS := {"retaining_wall": [0.8, 1.4], "stairs": [1.6, 2.4, 1.6, 2.4]}
const STEP_TREAD := 0.35
const STEP_RISE_LIMIT := EmberPlayer.STEP_VOXELS / 16.0 * 0.72
const GRIDS := [Vector2i(6, 7), Vector2i(9, 8)]
const WIDTHS := [3.5, 6.0]
const COLORS := [Color("ecdab5"), Color("c68d70"), Color("b2bd9d")]
const ROAD_SURFACES := ["paving", "stone"]
const BRIDGE_STYLES := ["wood", "stone", "broken"]
const ROOF_COLORS := [Color("925e49"), Color("586e78")]
const DOOR_COLORS := [Color("755446"), Color("42676b")]

var map: EmberMapLoader
var props: Node3D
var terrain: Terrain3D
var origin: Vector2
var extent: Vector2i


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


func read_plan() -> Resource:
	var current: Resource = Plan.read(map)
	return current.working_copy() if current != null else Plan.new()


func coords(global_point: Vector3) -> Vector2:
	return Vector2(global_point.x, global_point.z) - origin


func sample(point: Vector2) -> Dictionary:
	var world := point + origin
	var floor := map.surface_floor_sample(Vector3(world.x, 0.0, world.y))
	if not floor.get("solid", false):
		return floor
	var sea := -INF
	if terrain.ocean_enabled and terrain.ocean_material is ShaderMaterial:
		var level: Variant = terrain.ocean_material.get_shader_parameter("sea_level")
		if level is float: sea = level
	var at: Vector3 = floor.position
	return {"solid": true, "position": props.to_local(at), "submerged": at.y <= sea, "water_y": sea - props.global_position.y}


func dry(point: Vector2) -> Vector3:
	var hit := sample(point)
	return hit.position if hit.get("solid", false) and not hit.get("submerged", false) else Vector3.INF


func global_surface(point: Vector2) -> Vector3:
	var at := dry(point)
	return props.to_global(at) if at.is_finite() else Vector3.INF


func make_road(id: String, points: PackedVector2Array, style: int, join := {},
		radii := PackedFloat32Array(), host := {}, loop := false) -> Dictionary:
	var width := 6.0 if style >= ROAD_SURFACES.size() else 3.0
	var parameters := {"width_m": width, "edge_m": 0.5, "grade_percent": 25.0, "surface": ROAD_SURFACES[style % ROAD_SURFACES.size()]}
	var at_end := join.has("end")
	var title := "Кольцевая улица" if loop else ("Продолжение улицы" if at_end else ("Ответвление" if not join.is_empty() else ("Улица с поворотом" if points.size() > 2 else "Улица")))
	var region := {"id": id, "name": title, "kind": "road", "enabled": true, "points_m": points, "parameters": parameters}
	if loop: region.closed_loop = true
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
			error = Math.road_end_error(profile, points, width)
			if not error.is_empty(): return {"error": error}
		region.road_end_join = join
	elif not join.is_empty():
		region.road_join = join
	for radius in radii:
		if radius != -1.0:
			region.corner_radii_m = radii
			break
	error = Math.road_corner_error(region)
	if not error.is_empty(): return {"error": error}
	region.bounds = Math.road_region_bounds(region, extent, profile)
	var output := Plot.make_surface_road(region, sample, 1.0, Callable(), false, 96.0, profile)
	if output.has("error"): return output
	var node: MeshInstance3D = output.node
	node.name = region.name.replace(" ", "")
	node.set_meta(ROAD, id)
	# Keep the host pavement continuous through the junction.
	if region.has("road_join"): node.position.y -= 0.018
	if loop and at_end: node.position.y += 0.012
	node.create_trimesh_collision()
	return {"region": region, "node": node}


func make_median(road: MeshInstance3D, region: Dictionary, regions: Array) -> MeshInstance3D:
	if float(region.parameters.width_m) <= 3.0: return null
	var curve := Math.road_curve(region)
	var branch := region.has("road_join")
	var profile := Math.road_attachment_profile(region, regions)
	var first := 3.6 if branch else 0.65
	if not profile.is_empty() and profile.width < 6.0: first = 4.0
	var length := curve.get_baked_length()
	var end := length - 0.65
	if end <= first: return null
	var openings := PackedVector2Array()
	for arm: Dictionary in regions:
		var join: Dictionary = arm.get("road_join", {})
		if join.get("host") != region.id or not arm.get("enabled", true): continue
		var center := length * float(join.fraction)
		var axis := Math.road_frame(curve, center).y
		var lead: Vector2 = arm.points_m[0].direction_to(arm.points_m[1])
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


func road_grade(road: Dictionary) -> Dictionary:
	if not Math.road_corner_error(road).is_empty(): return {}
	var curve := Math.road_curve(road)
	var length := curve.get_baked_length()
	if length < 1.0: return {}
	var window := minf(2.0, length)
	var maximum := -1.0
	var gaps := false
	var warnings := PackedVector2Array()
	var limit: float = road.parameters.get("grade_percent", 25.0)
	for i in range(ceili(length - window) + 1):
		var start := minf(float(i), length - window)
		var a := curve.sample_baked(start)
		var mid := curve.sample_baked(start + window * 0.5)
		var b := curve.sample_baked(start + window)
		var first := dry(a)
		var middle := dry(mid)
		var last := dry(b)
		if not first.is_finite() or not middle.is_finite() or not last.is_finite():
			gaps = true
			continue
		var grade := absf(last.y - first.y) * 100.0 / window
		maximum = maxf(maximum, grade)
		if grade > limit: warnings.append_array(PackedVector2Array([a, mid, mid, b]))
	return {"max_percent": maximum, "gaps": gaps, "warnings": warnings, "limit": limit, "window": window}


func road_endpoint(regions: Array, point: Vector2) -> Dictionary:
	var best := {}
	var distance := 0.9
	var occupied := {}
	for road: Dictionary in regions:
		if not road.get("enabled", true) or not road.has("road_end_join"): continue
		var join: Dictionary = road.road_end_join
		occupied[[join.host, join.end]] = true
	for road: Dictionary in regions:
		if road.get("kind") != "road" or not road.get("enabled", true) or road.has("support_placement_id") or road.get("closed_loop", false): continue
		var points: PackedVector2Array = road.points_m
		for end in 2:
			if end == 0 and (road.has("road_join") or road.has("road_end_join")): continue
			var gap := points[0 if end == 0 else -1].distance_to(point)
			if gap >= distance: continue
			distance = gap
			best = {"road": road, "end": end, "occupied": occupied.has([road.id, end])}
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
	return closest_road(regions, Math.plot_frame(lot) * Math.plot_rect(lot).get_center())


func make_bridge(first: Vector2, last: Vector2, style: int, options := {}) -> Dictionary:
	var length := first.distance_to(last)
	if length < 2.0 or length > 32.0:
		return {"error": "Между въездами моста нужно от 2 до 32 м."}
	var a := dry(first)
	var b := dry(last)
	if not a.is_finite() or not b.is_finite():
		return {"error": "Оба въезда должны быть на сухой земле."}
	if absf(a.y - b.y) > length * 0.20:
		return {"error": "Слишком большой перепад между въездами."}
	var width := 2.4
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
	var finish: String = BRIDGE_STYLES[style]
	var bridge := Plot.make_street_bridge(a, b, width, 1.0, finish, options)
	bridge.name = "Мост"
	bridge.set_meta(Plot.STREET_BRIDGE_META, finish)
	bridge.set_meta(Plot.BRIDGE_AXES_META, PackedVector2Array([first, last]))
	return {"node": bridge}


func terrace_profile(kind: String, first: Vector2, last: Vector2, variant: int, landing := Vector2.INF) -> Dictionary:
	var width: float = TERRACE_WIDTHS[kind][variant]
	if kind == "stairs" and variant >= 2:
		return _turn_stair_profile(first, landing, last, width)
	var length := first.distance_to(last)
	if length < 1.0 or length > 32.0:
		return {"error": "Между точками нужно от 1 до 32 м."}
	if kind == "stairs":
		return _stair_profile(first, last, length, width)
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


func _stair_profile(first: Vector2, last: Vector2, length: float, width: float) -> Dictionary:
	var low := dry(first)
	var high := dry(last)
	if not low.is_finite() or not high.is_finite():
		return {"error": "Оба конца лестницы должны быть на сухих площадках."}
	if low.y > high.y:
		return _stair_profile(last, first, length, width)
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
		var samples := maxi(2, ceili(tread / maxf(0.10, terrain.vertex_spacing * 0.5)))
		for row in range(samples + 1):
			var station := tread * (index + float(row) / samples)
			for cross in [-width * 0.5, -width * 0.25, 0.0, width * 0.25, width * 0.5]:
				var ground := dry(first + forward * station + across * cross)
				if not ground.is_finite() or ground.y >= top - 0.005:
					return {"error": "Ступени упираются в землю или воду. Передвиньте точки или поправьте склон."}
				if (index == 0 and row == 0 and absf(ground.y - low.y) > 0.08) or (index == count - 1 and row == samples and absf(ground.y - high.y) > 0.08):
					return {"error": "На обоих концах нужна ровная опора по всей ширине лестницы."}
				bottom = minf(bottom, ground.y - 0.09)
		bottoms.append(bottom)
	return {"edge": PackedVector3Array([low + Vector3.UP * 0.04, high + Vector3.UP * 0.04]),
		"bottoms": bottoms, "width": width, "forward": forward, "rise": rise, "tread": tread}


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


func make_terrace_piece(kind: String, first: Vector2, last: Vector2, variant: int, landing := Vector2.INF) -> Dictionary:
	var profile := terrace_profile(kind, first, last, variant, landing)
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
			profile.tread, profile.width, profile.bottoms)
	else:
		_append_retaining_wall(root, profile)
	var points := PackedVector2Array([first, landing, last]) if profile.has("flights") else PackedVector2Array([first, last])
	var record := {"kind": kind, "points": points, "variant": variant, "edge": profile.edge, "bottoms": profile.bottoms}
	if profile.has("high_side"): record.high_side = profile.high_side
	if profile.has("flights"):
		record.flights = profile.flights
		record.landing = profile.landing
		record.angle = profile.angle
	root.set_meta(TERRACE, record)
	return {"node": root}


func _append_retaining_wall(root: Node3D, profile: Dictionary) -> void:
	var edge: PackedVector3Array = profile.edge
	var bottoms: PackedFloat32Array = profile.bottoms
	var axis := edge[-1] - edge[0]
	axis.y = 0.0
	var side := axis.normalized().cross(Vector3.UP) * float(profile.width) * 0.5
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(Plot.wall_finish(Color("a39a83"), 2, 1.0))
	for index in range(edge.size() - 1):
		var a := edge[index]
		var b := edge[index + 1]
		var bottom_a := Vector3(a.x, bottoms[index], a.z)
		var bottom_b := Vector3(b.x, bottoms[index + 1], b.z)
		_wall_face(mesh, a + side, b + side, bottom_b + side, bottom_a + side)
		_wall_face(mesh, b - side, a - side, bottom_a - side, bottom_b - side)
		_wall_face(mesh, a - side, b - side, b + side, a + side)
		_wall_face(mesh, bottom_a + side, bottom_b + side, bottom_b - side, bottom_a - side)
		if index == 0:
			_wall_face(mesh, a + side, bottom_a + side, bottom_a - side, a - side)
		if index == edge.size() - 2:
			_wall_face(mesh, b - side, bottom_b - side, bottom_b + side, b + side)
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


func make_lot(id: String, regions: Array, point: Vector2, style: int, custom := Vector2i.ZERO) -> Dictionary:
	var road := closest_road(regions, point)
	if road.is_empty(): return {"error": "Выберите место рядом с улицей."}
	var size := _lot_size(style, custom)
	var options := Math.street_plot_candidates(road, regions, extent, size, 1, 1, 0, 1, _dry_lot, point)
	if options.is_empty():
		return {"error": "Здесь участок не помещается. Проверьте берег, расстояние до концов улицы и соседей."}
	var lot: Dictionary = options[0]
	_name_lot(lot, id, road.id, style)
	return {"region": lot}


func propose_quarter(selected_id: String, plan: Resource, style: int, network: bool, custom := Vector2i.ZERO) -> Array[Dictionary]:
	var roads: Array[Dictionary] = Math.connected_streets(selected_id, plan.regions)
	var lots: Array[Dictionary] = []
	if roads.is_empty(): return lots
	if not network: roads.resize(1)
	var capacity := mini(40, Plan.MAX_REGIONS - plan.regions.size())
	var size := _lot_size(style, custom)
	var taken: Array = plan.regions.duplicate()
	var obstacles := _quarter_obstacles()
	for road in roads:
		for side in [-1, 1]:
			var limit := mini(20, capacity - lots.size())
			if side == -1: limit = mini(limit, ceili((capacity - lots.size()) * 0.5))
			if limit <= 0: return lots
			for lot in Math.street_plot_candidates(road, taken, extent, size, side, 1, 0, limit,
					_quarter_lot_available.bind(obstacles)):
				_name_lot(lot, "", road.id, style)
				lots.append(lot)
				taken.append(lot)
	return lots


func _lot_size(style: int, custom: Vector2i) -> Vector2i:
	if style >= 0 and style < GRIDS.size(): return GRIDS[style]
	return custom.clamp(Vector2i.ONE * 4, Vector2i.ONE * 24)


func _quarter_lot_available(lot: Dictionary, obstacles: Array[Rect2]) -> bool:
	var bounds := Rect2(lot.bounds)
	var shape := Math.plan_controls(lot)
	for occupied in obstacles:
		if bounds.intersects(occupied) and not Geometry2D.intersect_polygons(shape, Math.rectangle_points(occupied)).is_empty():
			return false
	var frame := Math.plot_frame(lot)
	var size: Vector2i = lot.plot_size_m
	for x in range(size.x + 1):
		for z in range(size.y + 1):
			if not dry(frame * Vector2(x, z)).is_finite(): return false
	return true


func _quarter_obstacles() -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for node in props.get_children():
		var root := node as Node3D
		if root == null or not root.is_visible_in_tree() or root.has_meta(ROAD) or root.has_meta(HOUSE):
			continue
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
	for corner in Math.plan_controls(lot):
		if not dry(corner).is_finite(): return false
	return dry(Math.plot_frame(lot) * Math.plot_rect(lot).get_center()).is_finite()


func find_piece(key: StringName, id: String) -> Node3D:
	for child in props.get_children():
		if child.get_meta(key, "") == id: return child as Node3D
	return null


func make_lot_fence(lot: Dictionary, road: Dictionary) -> Dictionary:
	if road.is_empty(): return {"error": "Участку нужна улица для подхода к калитке."}
	var layout := Math.street_frontage(road, lot)
	if layout.is_empty(): return {"error": "Ограда с проходом не помещается вдоль этой улицы."}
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
	for offset in [1, 2]:
		perimeter.append(corners[posmod(corner_index + direction * offset, corners.size())])
	perimeter.append(first)
	layout.runs.append(perimeter)
	var fence := Plot.make_street_front(layout, dry, 1.0)
	if fence == null:
		return {"error": "Для ограды и прохода к дороге нужна сухая опора."}
	fence.name = "ОградаУчастка"
	fence.set_meta(LOT_FENCE, lot.id)
	var approach := fence.get_node("Approach") as MeshInstance3D
	approach.create_trimesh_collision()
	return {"node": fence}


func make_house(lot: Dictionary, road: Dictionary, styles: Dictionary) -> Dictionary:
	var size := int(styles.get("house", 0))
	var preset := clampi(size, 0, WIDTHS.size() - 1)
	var roof := int(styles.get("roof", 0))
	var width: float = styles.get("width_m", WIDTHS[preset])
	var depth: float = styles.get("depth_m", 3.75 if preset == 0 else 4.5)
	var floors := int(styles.get("floors", preset + 1))
	var windows := int(styles.get("window", 0))
	var door := int(styles.get("door", 0))
	var decor := int(styles.get("decor", 0))
	var settings := Buildings.normalize({"width_m": width, "depth_m": depth, "floors": floors,
		"roof_shape": Layout.ROOF_GABLE if roof == 0 else Layout.ROOF_HIP,
		"roof_height_m": 1.25 if floors == 1 else 1.65, "roof_color": ROOF_COLORS[roof],
		"wall_color": COLORS[int(styles.get("wall", 0))], "gable_timbers": true, "opening_casing": true,
		"editable_finish": {"window_grid": 1 if windows == 0 else 2, "window_top": windows,
			"door_finish": 0, "door_color": DOOR_COLORS[door], "window_boxes": decor == 1}})
	width = settings.width_m
	depth = settings.depth_m
	var frame := Math.plot_frame(lot)
	var rect := Math.plot_rect(lot)
	var envelope := Plot.editable_house_envelope(settings)
	var center := rect.get_center()
	if not rect.encloses(Rect2(center + Vector2(envelope.position.x, envelope.position.z),
			Vector2(envelope.size.x, envelope.size.z))):
		return {"error": "Этот дом вместе со свесами не помещается на участке."}
	var pose := Transform2D(frame.x, frame.y, frame * center)
	var half := Vector2(width, depth) * 0.5 + Vector2.ONE * Plot.HOUSE_PLINTH_MARGIN
	var support := _foundation(pose, half)
	if support.is_empty(): return {"error": "Для дома нужна сухая площадка с перепадом до 1 м."}
	var plane := func(point: Vector2) -> Vector3:
		var at := dry(point)
		at.y = support.high
		return at
	var layout := Layout.defaults(settings.floors, width)
	var pieces := Plot.make_editable_house(settings, layout, pose, plane, support.high, 1.0, support.high - support.low + 0.16)
	if pieces.is_empty(): return {"error": "Не удалось собрать стены и проёмы."}
	var house := Node3D.new()
	house.name = "УзкийДом" if size == 0 else "ШирокийДом"
	if size >= WIDTHS.size(): house.name = "ДомСвоихРазмеров"
	house.set_meta(HOUSE, lot.id)
	house.set_meta(STYLES, styles.duplicate())
	for part in pieces:
		part.set_meta(Plot.META, lot.id)
		house.add_child(part, true)
	if not road.is_empty():
		var approach := build_approach(house, road)
		if approach == null:
			house.free()
			return {"error": "К двери не получается провести сухой подход. Выберите более ровное место."}
		house.add_child(approach, true)
	return {"node": house}


func _foundation(pose: Transform2D, half: Vector2) -> Dictionary:
	var low := INF
	var high := -INF
	for z in range(5):
		for x in range(7):
			var at := dry(pose * Vector2(lerpf(-half.x, half.x, x / 6.0), lerpf(-half.y, half.y, z / 4.0)))
			if not at.is_finite(): return {}
			low = minf(low, at.y)
			high = maxf(high, at.y)
	return {"low": low, "high": high} if high - low <= 1.0 else {}


func build_approach(house: Node3D, road: Dictionary) -> Node3D:
	if road.is_empty(): return null
	var entrance := entrance_frame(house)
	if entrance == Transform3D.IDENTITY: return null
	var door := entrance.origin
	var finish := Vector2(door.x, door.z) - origin
	var curve := Math.road_curve(road)
	var road_center := curve.get_closest_point(finish)
	var distance := road_center.distance_to(finish)
	var forward := road_center.direction_to(finish)
	var lateral := Vector2(forward.y, -forward.x)
	var walk_start := minf(float(road.parameters.width_m) * 0.23, distance * 0.2)
	var tread := STEP_TREAD
	var landing := 0.72
	var approach := Node3D.new()
	approach.name = "Подход"
	var count := 1
	while landing + (count - 1) * tread <= distance - walk_start - 1.0:
		var foot := finish - forward * (landing + (count - 1) * tread)
		var ground := dry(foot)
		var rise := (door.y - (ground.y + 0.0625)) / count
		if ground.is_finite() and absf(rise) <= STEP_RISE_LIMIT and _add_supported_steps(approach, foot, forward, lateral, ground.y + 0.0625, rise, count, tread, landing):
			var walkway := {"id": str(house.get_meta(HOUSE)) + "_approach",
				"points_m": PackedVector2Array([road_center + forward * walk_start, foot]),
				"parameters": {"width_m": 1.2, "surface": road.parameters.get("surface", "paving")}}
			var output := Plot.make_surface_road(walkway, sample, 1.0, Callable(), false)
			if output.has("error"):
				approach.free()
				return null
			var path: MeshInstance3D = output.node
			path.name = "Дорожка"
			path.create_trimesh_collision()
			approach.add_child(path)
			approach.transform = house.transform.affine_inverse()
			return approach
		count += 1
	approach.free()
	return null


func entrance_frame(house: Node3D) -> Transform3D:
	for wall in house.get_children():
		if not wall is Node3D or int(wall.get_meta(Plot.LEVEL_META, 0)) != 0:
			continue
		if Plot.placed_opening_kind(wall) != Plot.WALL_DOOR: continue
		var door := Plot.placed_opening_options(wall, 1.0)
		var offset := Transform3D(Basis.IDENTITY, Vector3(door.center, door.bottom, Plot.wall_depth(wall) * 0.5 - 0.012))
		return house.transform * wall.transform * offset
	return Transform3D.IDENTITY


func _add_supported_steps(root: Node3D, foot: Vector2, forward: Vector2, lateral: Vector2,
		base: float, rise: float, count: int, tread: float, landing: float) -> bool:
	var bottoms := PackedFloat32Array()
	for index in count:
		var top := base + rise * (index + 1)
		var length := landing if index == count - 1 else tread
		var bottom := INF
		for station in [0.0, length * 0.5, length]:
			for cross in [-0.6, 0.0, 0.6]:
				var at := dry(foot + forward * (index * tread + station) + lateral * cross)
				if not at.is_finite() or at.y >= top - 0.005: return false
				bottom = minf(bottom, at.y - 0.09)
		bottoms.append(bottom)
	var origin_at := dry(foot)
	_append_steps(root, Vector3(origin_at.x, base, origin_at.z), forward, rise, tread, landing, 1.2, bottoms)
	return true


func _append_steps(root: Node3D, start: Vector3, forward: Vector2, rise: float, tread: float,
		landing: float, width: float, bottoms: PackedFloat32Array) -> void:
	var stairs := StaticBody3D.new()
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
