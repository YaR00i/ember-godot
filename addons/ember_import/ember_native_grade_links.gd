@tool
extends RefCounted
## Derived construction geometry that follows the authored terrain.

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Levels = preload("res://addons/ember_import/ember_native_level.gd")
const BRIDGE_LINKS := &"_ember_construction_bridge_links"
const NESTED_BRIDGE := &"ember_construction_bridge"


static func road_along_wall(site: Site, wall: Node3D, id: String, style: int, binding: Dictionary) -> Dictionary:
	var alignment := wall_alignment(site, wall, style, binding)
	if alignment.has("error"): return alignment
	var result := site.make_road(id, alignment.points, style)
	if not result.has("error"):
		result.region.name = "Улица вдоль стены"
		result.region.wall_join = {"host": binding.host, "side": alignment.side}
	return result


static func wall_alignment(site: Site, wall: Node3D, style: int, binding := {}) -> Dictionary:
	var data: Dictionary = wall.get_meta(Site.TERRACE)
	var points: PackedVector2Array = data.points
	var profile := site.terrace_profile("retaining_wall", points[0], points[-1], data.variant)
	if profile.has("error"): return profile
	var side: float = binding.get("side", profile.high_side)
	if not is_equal_approx(side, float(profile.high_side)):
		return {"error": "Высокая сторона стены сменилась. Верните уступ или перенесите дорогу."}
	var width := 6.0 if style >= Site.ROAD_SURFACES.size() else 3.0
	var axis := points[0].direction_to(points[-1])
	var normal := Vector2(-axis.y, axis.x) * side
	var offset := normal * (float(profile.width) + width) * 0.5
	var edge := normal * float(profile.width) * 0.5
	return {"points": PackedVector2Array([points[0]+offset,points[-1]+offset]),
		"edge": PackedVector2Array([points[0]+edge,points[-1]+edge]), "side": side}


static func bridge_anchor(regions: Array, point: Vector2, picked_road := "") -> Dictionary:
	var best := {"point": point, "link": {}}
	var nearest := INF
	for road: Dictionary in regions:
		if road.kind != "road" or not road.get("enabled", true) or road.has("support_placement_id"):
			continue
		if not picked_road.is_empty() and road.id != picked_road: continue
		if picked_road.is_empty() and not Rect2(road.bounds).grow(0.05).has_point(point): continue
		var curve := Site.Math.road_curve(road)
		var station := curve.get_closest_offset(point)
		var length := curve.get_baked_length()
		var center := curve.sample_baked(station)
		var distance := center.distance_squared_to(point)
		if distance >= nearest: continue
		var profile := Site.Math.road_attachment_profile(road, regions)
		if picked_road.is_empty() and not Geometry2D.is_point_in_polygon(point, Site.Math.road_end_outline(road, curve, profile, 0.035)):
			continue
		var link := {"road": road.id}
		var from_start := station <= length * 0.5
		if not road.get("closed_loop", false) and minf(station, length - station) <= 0.9:
			link.end = 0 if from_start else 1
			center = curve.sample_baked(0.0 if from_start else length)
		else:
			link.fraction = station / length
		best = {"point": center, "link": link}
		nearest = distance
	return best


static func bridge_draft(site: Site, regions: Array, first: Dictionary, last: Dictionary, bend: float, rise := 0.0, quay_override: Path3D = null, pier := false, coast := {}) -> Dictionary:
	var first_width := _linked_road_width(regions, first.link)
	var last_width := _linked_road_width(regions, last.link)
	var start_link: Dictionary = {} if first.link.has("quay_gate") else first.link
	var a := _bridge_section(regions, first.point, start_link, last.point, last_width)
	if pier and first.link.has("quay_gate"):
		a = _pier_from_quay(site, first.link, coast)
		first_width = a.get("width", first_width)
	var b := _bridge_section(regions, last.point, {} if pier else last.link, first.point, first_width)
	if a.has("error"): return a
	if b.has("error"): return b
	var quay := _shared_quay(site, a.link, b.link, quay_override)
	if quay != null:
		for entry in [a, b]:
			var height := _quay_height(site, quay, entry.point, entry.direction)
			if is_finite(height):
				entry.deck_y = height
				entry.quay = true
	for entry in [a, b]:
		if entry.has("deck_y") or not entry.link.has("road"): continue
		var index := regions.find_custom(func(road: Dictionary): return road.id == entry.link.road)
		if index < 0: continue
		var road: Dictionary = regions[index]
		var ground := site.construction_floor(entry.point - Vector2(entry.direction) * 0.04)
		if ground.is_finite():
			entry.deck_y = ground.y + site.road_lift_at(road, entry.point) + 0.0625
	var result := site.connected_bridge_profile(a, b, bend, rise, pier)
	result.links = [a.link, b.link]
	result.quay = a.get("quay", false) and b.get("quay", false)
	if result.quay and result.has("stations"):
		var stations: Array = result.stations
		var canal := quay.get_parent() as Path3D
		var rim: PackedVector2Array = canal.get_meta(&"_ember_watercourse_footprint", PackedVector2Array())
		result.quay_rim = rim
		var inside := func(frame: Transform3D) -> bool:
			var point := site.coords(site.props.to_global(frame.origin))
			if rim.size() >= 3:
				if Geometry2D.is_point_in_polygon(point, rim): return true
				for index in rim.size():
					if Geometry2D.get_closest_point_to_segment(point, rim[index - 1], rim[index]).distance_squared_to(point) <= 0.28 ** 2:
						return true
				return false
			var pose := canal.global_transform if canal.is_inside_tree() else site.props.global_transform * canal.transform
			var local := pose.affine_inverse() * site.props.to_global(frame.origin)
			var center := canal.curve.get_closest_point(local)
			var passage := float(canal.get_meta(&"ember_canal_wet_width_m", 0.0)) * 0.5
			return Vector2(local.x, local.z).distance_to(Vector2(center.x, center.z)) <= passage + 0.24
		var first_rail := stations.find_custom(inside)
		var last_rail := stations.rfind_custom(inside)
		if first_rail > 0 and last_rail > first_rail + 1 and last_rail < stations.size() - 1:
			result.rail_rows = Vector2i(first_rail, last_rail)
	if result.has("outline"):
		for road: Dictionary in regions:
			if road.kind != "road" or not road.get("enabled", true) or road.has("support_placement_id"): continue
			if not Rect2(road.bounds).intersects(result.bounds): continue
			var curve := Site.Math.road_curve(road)
			var outline := Site.Math.road_end_outline(road, curve, Site.Math.road_attachment_profile(road, regions))
			for overlap in Geometry2D.intersect_polygons(result.outline, outline):
				var twice_area := 0.0
				for index in overlap.size():
					twice_area += (overlap[index] - overlap[0]).cross(overlap[(index + 1) % overlap.size()] - overlap[0])
				if absf(twice_area) > 0.04:
					result.error = "Настил заходит на «%s». Перенесите въезд или измените изгиб." % road.name
					return result
	return result


static func _pier_from_quay(site: Site, link: Dictionary, coast: Dictionary) -> Dictionary:
	var level := coast
	if level.is_empty():
		for node in site.props.get_children():
			var data: Dictionary = node.get_meta(Levels.TAG, {})
			if data.get("id") == link.level:
				level = data
				break
	for gate: Dictionary in level.get("quay", {}).get("gates", []):
		if gate.id != link.quay_gate: continue
		var height := float(level.height) + Levels.QUAY_LIFT - site.props.global_position.y
		return {"point": Levels.gate_point(level, gate), "direction": Levels.quay_direction(level, gate),
			"width": minf(Site.BRIDGE_WIDTH, gate.width), "link": link, "deck_y": height, "coastal_deck": true}
	return {"error": "Восстановите проход на набережной, к которому привязан причал."}


static func stage_level_piers(site: Site, record: Dictionary, regions: Array, changes: Array[Dictionary]) -> String:
	for bridge in _bridges(site):
		var links: Array = bridge.get_meta(BRIDGE_LINKS, [])
		if links.is_empty() or links[0].get("level", "") != record.id: continue
		var axes: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_AXES_META)
		var updated := rebuild_bridge(site, bridge, axes, links, regions, null, record)
		if updated.has("error"): return "%s — %s" % [bridge.name, updated.error]
		changes.append({"parent": site.props, "added": updated.node, "removed": bridge})
	return ""


static func _shared_quay(site: Site, a: Dictionary, b: Dictionary, draft: Path3D = null) -> Node3D:
	if not a.has("fraction") or not b.has("fraction") or a.road == b.road: return null
	var canals := site.props.get_children()
	if draft != null: canals.push_front(draft)
	for canal in canals:
		if not canal is Path3D or canal.curve == null: continue
		var bank := canal.get_node_or_null("Берега")
		if bank != null and bank.has_method("owns_street") and bank.owns_street(a.road) and bank.owns_street(b.road):
			return bank
	return null


static func _quay_height(site: Site, bank: Node3D, point: Vector2, direction: Vector2) -> float:
	var surface := bank.get_node_or_null("КаменнаяКладка/Променад") as MeshInstance3D
	if surface == null or surface.mesh == null: return INF
	var canal := bank.get_parent() as Path3D
	var surface_pose := surface.global_transform if surface.is_inside_tree() else site.props.global_transform * canal.transform \
		* bank.transform * (surface.get_parent() as Node3D).transform * surface.transform
	var pose := surface_pose.affine_inverse()
	var faces := surface.mesh.get_faces()
	var down := (pose.basis * Vector3.DOWN).normalized()
	for inset in [0.10, 0.30, 0.60]:
		var probe: Vector2 = point + direction * float(inset) + site.origin
		var start := pose * Vector3(probe.x, surface_pose.origin.y + 8.0, probe.y)
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(start, down, faces[i], faces[i + 1], faces[i + 2])
			if hit is Vector3: return site.props.to_local(surface_pose * hit).y
	return INF


static func _linked_road_width(regions: Array, link: Dictionary) -> float:
	if not link.has("road"): return Site.BRIDGE_WIDTH
	for road: Dictionary in regions:
		if road.id != link.road: continue
		var curve := Site.Math.road_curve(road)
		var station := curve.get_baked_length() * float(link.get("fraction", link.get("end", 0)))
		var profile := Site.Math.road_attachment_profile(road, regions)
		return Site.Math.road_half_width(road, profile, station) * 2.0
	return Site.BRIDGE_WIDTH


static func bridge_at_entries(site: Site, links: Array) -> StaticBody3D:
	if links[0].is_empty() or links[1].is_empty(): return null
	for bridge in _bridges(site):
		if bridge.is_in_group(NESTED_BRIDGE): continue
		var existing: Array = bridge.get_meta(BRIDGE_LINKS, [])
		if existing.size() != 2: continue
		if (_same_bridge_entry(existing[0], links[0]) and _same_bridge_entry(existing[1], links[1])) \
				or (_same_bridge_entry(existing[1], links[0]) and _same_bridge_entry(existing[0], links[1])):
			return bridge
	return null


static func _same_bridge_entry(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or a.road != b.road: return false
	if a.has("end") or b.has("end"): return a.get("end", -1) == b.get("end", -2)
	return absf(a.fraction - b.fraction) < 0.002 and a.get("side", 0.0) == b.get("side", 0.0)


static func _bridge_section(regions: Array, point: Vector2, link: Dictionary, toward: Vector2,
		free_width: float) -> Dictionary:
	if link.is_empty():
		return {"point": point, "direction": Vector2.ZERO, "width": Site.BRIDGE_WIDTH, "link": {}}
	for road: Dictionary in regions:
		if road.id != link.road: continue
		var curve := Site.Math.road_curve(road)
		var length := curve.get_baked_length()
		var end: int = link.get("end", -1)
		var station := (0.0 if end == 0 else length) if end >= 0 else length * float(link.fraction)
		var frame := Site.Math.road_frame(curve, station)
		var attachment := Site.Math.road_attachment_profile(road, regions)
		var section := Site.Math.road_pavement_frame(road, frame, attachment, station)
		var direction := Vector2(-section.x.y, section.x.x).normalized()
		var width := section.x.length() * 2.0
		var clean := link.duplicate()
		clean.erase("inset_m")
		if end >= 0:
			if end == 0 and (road.has("road_join") or road.has("road_end_join")):
				return {"error": "Выберите свободный конец дороги или её боковую кромку."}
			return {"point": section.origin, "direction": direction * (-1.0 if end == 0 else 1.0),
				"width": width, "link": clean}
		var outward := section.x.normalized()
		var side: float = clean.get("side", -1.0 if outward.dot(toward - section.origin) < 0.0 else 1.0)
		clean.side = side
		# Use the actual side direction over the width of the opening.
		var half := minf(width, free_width) * 0.5
		if not road.get("closed_loop", false) and minf(station, length - station) < half:
			return {"error": "Для бокового въезда отступите дальше от конца дороги."}
		var edge := Site.Math.road_end_outline(road, curve, attachment)
		var center := section.origin + section.x * side
		var edge_axis := frame.y
		var left := _side_edge(edge, center - edge_axis * half)
		var right := _side_edge(edge, center + edge_axis * half)
		var seam := (left + right) * 0.5
		var normal := left.direction_to(right).orthogonal()
		if normal.dot(outward * side) < 0.0: normal = -normal
		return {"point": seam, "direction": normal, "width": left.distance_to(right), "link": clean}
	return {"error": "Связанная дорога не найдена."}


static func _side_edge(outline: PackedVector2Array, point: Vector2) -> Vector2:
	var best := Vector2.INF
	var distance := INF
	for index in outline.size():
		var hit := Geometry2D.get_closest_point_to_segment(point, outline[index], outline[(index + 1) % outline.size()])
		var gap := point.distance_squared_to(hit)
		if gap < distance:
			best = hit
			distance = gap
	return best


static func _bridge_road_point(link: Dictionary, curve: Curve2D) -> Vector2:
	var length := curve.get_baked_length()
	if not link.has("end"): return curve.sample_baked(length * float(link.fraction))
	var inset := minf(link.get("inset_m", 0.0), length * 0.25)
	return curve.sample_baked(inset if link.end == 0 else length - inset)


static func bridge_links(site: Site, regions: Array, axes: PackedVector2Array) -> Array[Dictionary]:
	var links: Array[Dictionary] = []
	for point in axes:
		var end := site.road_endpoint(regions, point)
		if end.is_empty() or end.points[-1].distance_to(point) > 0.015:
			links.append({})
		else:
			links.append({"road": end.road.id, "end": end.end})
	return links


static func _bridges(site: Site) -> Array[StaticBody3D]:
	var result: Array[StaticBody3D] = []
	var candidates := site.props.get_children()
	for node in site.props.get_tree().get_nodes_in_group(NESTED_BRIDGE):
		if node.get_parent() != site.props and site.props.is_ancestor_of(node):
			candidates.append(node)
	for node in candidates:
		var axes: Variant = node.get_meta(Site.Plot.BRIDGE_AXES_META, null) if node.has_meta(Site.Plot.BRIDGE_AXES_META) else null
		if node is StaticBody3D and axes is PackedVector2Array and axes.size() == 2 and node.has_node("DeckShape"):
			result.append(node)
	return result


static func _links(site: Site, bridge: StaticBody3D, regions: Array) -> Array[Dictionary]:
	if bridge.has_meta(BRIDGE_LINKS):
		var links: Array[Dictionary] = []
		links.assign(bridge.get_meta(BRIDGE_LINKS))
		return links
	return bridge_links(site, regions, bridge.get_meta(Site.Plot.BRIDGE_AXES_META))


static func rebuild_bridge(site: Site, bridge: StaticBody3D, axes: PackedVector2Array,
		links: Array, regions: Array, quay_override: Path3D = null, coast := {}) -> Dictionary:
	var style := Site.BRIDGE_STYLES.find(bridge.get_meta(Site.Plot.BRIDGE_STYLE_META,
		bridge.get_meta(Site.Plot.STREET_BRIDGE_META, "wood")))
	if style < 0: return {"error": "У моста нет поддерживаемого профиля."}
	var options := {"deck": bridge.get_meta(Site.Plot.BRIDGE_DECK_META,"preset"),
		"rail": bridge.get_meta(Site.Plot.BRIDGE_RAIL_META,"preset")}
	if bridge.has_meta(Site.Plot.BRIDGE_PROFILE_META):
		var saved: Dictionary = bridge.get_meta(Site.Plot.BRIDGE_PROFILE_META)
		var bend: float = saved.bend
		var profile := bridge_draft(site, regions, {"point": axes[0], "link": links[0]},
			{"point": axes[-1], "link": links[1]}, bend, saved.get("rise", 0.0), quay_override, saved.get("pier", false), coast)
		if profile.has("error"): return profile
		var supports := site.bridge_piers(profile, int(saved.get("piers", 0)))
		if supports.has("error"): return supports
		options.piers = supports.piers
		var fresh := site.make_connected_bridge(profile, style, bend, options)
		fresh.name = bridge.name
		fresh.set_meta(BRIDGE_LINKS, profile.links)
		return {"node": fresh}
	var deck := bridge.get_node("DeckShape").shape as BoxShape3D
	if deck == null: return {"error": "У моста нет редактируемого настила."}
	options.width = deck.size.x
	var result := site.make_bridge(axes[0], axes[-1], style, options)
	if result.has("error"): return result
	result.node.name = bridge.name
	result.node.set_meta(BRIDGE_LINKS, links)
	return result


static func stage_moved_bridges(site: Site, previous: Array, changed: Dictionary, changes: Array[Dictionary],
		conflict := {}) -> String:
	var quay_override: Path3D
	for change in changes:
		var node := change.get("added") as Path3D
		if node != null and node.has_node("Берега"): quay_override = node
	for bridge in _bridges(site):
		var links := _links(site, bridge, previous)
		if bridge.is_in_group(NESTED_BRIDGE):
			var staged := _stage_approaches(site, bridge, links, changed)
			if staged.has("error"):
				conflict.erase("point")
				conflict.blocker = bridge
				conflict.label = "Въезд на мост"
				return staged.error
			for item in staged.get("items", []):
				for change in changes:
					var old := change.get("removed") as MeshInstance3D
					if old != null and old.get_meta(Site.ROAD, "") == item.road:
						change.added.name = old.name
						change.added.material_override = old.material_override
				changes.append({"parent": item.old.get_parent(), "added": item.new, "removed": item.old})
			continue
		var axes: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_AXES_META).duplicate()
		var moved := false
		for index in links.size():
			var road: Dictionary = changed.get(links[index].get("road", ""), {})
			if road.is_empty(): continue
			var point := _bridge_road_point(links[index], Site.Math.road_curve(road))
			moved = moved or not axes[index].is_equal_approx(point)
			axes[index] = point
		var connected := bridge.has_meta(Site.Plot.BRIDGE_PROFILE_META)
		if connected:
			for link in links: moved = moved or changed.has(link.get("road", ""))
		if not moved: continue
		var regions := previous.map(func(road: Dictionary): return changed.get(road.id, road)) if connected else previous
		var result := rebuild_bridge(site, bridge, axes, links, regions, quay_override)
		if result.has("error"):
			conflict.erase("point")
			conflict.blocker = bridge
			conflict.label = "Въезд на мост"
			return "Въезд «%s» — %s" % [bridge.name, result.error]
		changes.append({"parent": site.props, "added": result.node, "removed": bridge})
	return ""


static func stage_terrain_edit(site: Site, area: Rect2) -> Dictionary:
	var plan := site.read_plan()
	var items: Array[Dictionary] = []
	var roads := {}
	var regions := {}
	for region: Dictionary in plan.regions:
		if region.kind == "road": regions[region.id] = region
	for bridge in _bridges(site):
		var axes: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_AXES_META)
		var links := _links(site, bridge, plan.regions)
		if bridge.is_in_group(NESTED_BRIDGE):
			var staged := _stage_approaches(site, bridge, links, regions, area)
			if staged.has("error"): return _failed(items, staged.error)
			items.append_array(staged.items)
			for item in staged.items: roads[item.road] = true
			continue
		var deck: Shape3D = bridge.get_node("DeckShape").shape
		var outline: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_OUTLINE_META, PackedVector2Array())
		var affected := _near(area, axes, site.origin, deck.size.x * 0.5 + 0.2) if deck is BoxShape3D \
			else _near(area, outline, site.origin, 0.2)
		if not affected: continue
		var result := rebuild_bridge(site, bridge, axes, links, plan.regions)
		if result.has("error"): return _failed(items, "Въезд «%s» — %s" % [bridge.name, result.error])
		items.append({"kind": "bridge", "old": bridge, "new": result.node})
		for link in links:
			if link.has("road"): roads[link.road] = true
	var walls := {}
	for region: Dictionary in plan.regions:
		var wall_join: Dictionary = region.get("wall_join", {})
		if wall_join.is_empty(): continue
		var wall := site.find_piece(Site.WALL_ID, wall_join.host)
		if wall == null: continue
		var data: Dictionary = wall.get_meta(Site.TERRACE)
		var wall_changed := _near(area, data.points, site.origin, 1.0)
		if not wall_changed and not _near(area, region.points_m, site.origin, float(region.parameters.width_m)*0.5):
			continue
		if wall_changed and not walls.has(wall):
			var result := site.make_terrace_piece("retaining_wall", data.points[0], data.points[-1], data.variant)
			if result.has("error"): return _failed(items, "%s — %s" % [wall.name,result.error])
			walls[wall] = true
			items.append({"kind": "wall", "old": wall, "new": result.node})
		var linked := road_along_wall(site, wall, region.id, site.road_style(region), wall_join)
		if linked.has("error"): return _failed(items, "%s — %s" % [region.name,linked.error])
		var old := site.find_piece(Site.ROAD, region.id)
		if old == null:
			linked.node.free()
			continue
		items.append({"kind": "road", "old": old, "new": linked.node})
		roads.erase(region.id)
	for id: String in roads:
		var index: int = plan.index_of(id)
		var old := site.find_piece(Site.ROAD, id)
		if index < 0 or old == null: continue
		var region: Dictionary = plan.regions[index]
		var join: Dictionary = region.get("road_end_join", region.get("road_join", {}))
		var host_index: int = plan.index_of(join.get("host", ""))
		var host: Dictionary = plan.regions[host_index] if host_index >= 0 else {}
		var finish: Dictionary = region.get("road_finish_join", {})
		var finish_index: int = plan.index_of(finish.get("host", ""))
		var finish_host: Dictionary = plan.regions[finish_index] if finish_index >= 0 else {}
		var result := site.make_road(id, region.points_m, site.road_style(region), join,
			Site.Math.road_radii(region), host, region.get("closed_loop", false), finish, region.get("road_lift_m", PackedFloat32Array()),
			region.get("road_structure", {}), finish_host, true, region.parameters.width_m,
			region.get("road_widths_m", PackedFloat32Array()))
		if result.has("error"): return _failed(items, "%s — %s" % [region.name,result.error])
		items.append({"kind": "road", "old": old, "new": result.node})
	return {"items": items}


static func _stage_approaches(site: Site, bridge: StaticBody3D, links: Array[Dictionary],
		roads: Dictionary, area := Rect2()) -> Dictionary:
	var items: Array[Dictionary] = []
	var deck := bridge.get_node("DeckShape").shape as BoxShape3D
	for index in links.size():
		var link := links[index]
		if not roads.has(link.get("road", "")): continue
		var old := bridge.get_parent().get_node_or_null(NodePath(link.approach)) as MeshInstance3D
		if old == null or old.mesh == null or deck == null:
			return _failed(items, "У моста «%s» отсутствует геометрия въезда." % bridge.get_parent().name)
		var road: Dictionary = roads[link.road]
		var frame := Site.Math.road_branch_frame(road, link.fraction)
		var end := bridge.to_global(Vector3(0, 0, deck.size.z * (-0.5 if index == 0 else 0.5)))
		var head := site.coords(end)
		var side := signf(frame.x.dot(head - frame.origin))
		# Overlap the inner edge of the road so the two collision surfaces meet.
		var landing := frame.origin + frame.x * side * (float(road.parameters.width_m) * 0.5 - 0.26)
		if area.has_area() and not _near(area, PackedVector2Array([head, landing]), site.origin, deck.size.x * 0.5):
			continue
		var outward := Vector2(bridge.global_basis.z.x, bridge.global_basis.z.z) * (-1.0 if index == 0 else 1.0)
		var fresh := _make_approach(site, old, head, end.y, landing, outward.normalized(), deck.size.x)
		if fresh == null:
			return _failed(items, "Въезд «%s» — нужна сухая площадка и плавный уклон." % bridge.get_parent().name)
		items.append({"kind": "road", "road": road.id, "old": old, "new": fresh})
	return {"items": items}


static func _make_approach(site: Site, old: MeshInstance3D, head: Vector2, height: float,
		landing: Vector2, outward: Vector2, width: float) -> MeshInstance3D:
	var length := head.distance_to(landing)
	if outward.dot(landing - head) < 0.5: return null
	var across := Vector2(-outward.y, outward.x) * width
	var rows := ceili(length / 0.24)
	var bottom := old.mesh.get_aabb().position.y
	var heights := PackedFloat32Array()
	for column in range(9):
		var end := site.global_surface(landing + across * (float(column) / 8.0 - 0.5))
		if not end.is_finite() or absf(end.y + 0.067 - height) > length * 0.30: return null
		heights.append(end.y + 0.067)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(old.mesh.surface_get_material(0))
	var previous := PackedVector3Array()
	for row in range(rows + 1):
		var t := float(row) / rows
		var section := PackedVector3Array()
		for column in range(9):
			var offset := across * (float(column) / 8.0 - 0.5)
			var point := head.lerp(landing, t) + offset
			var ground := site.global_surface(point)
			var y := lerpf(height, heights[column], t)
			if row == 0 and ground.is_finite() and ground.y > y + 0.035: return null
			if row > 0 and ground.is_finite(): y = maxf(y, ground.y + 0.064)
			var at := point + site.origin
			section.append(old.to_local(Vector3(at.x, y, at.y)))
			if row > 0 and absf(section[column].y - previous[column].y) > 0.16: return null
		if row > 0:
			surface.set_normal(Vector3.UP)
			for column in range(8):
				Site.Plot.add_arc_quad(surface, previous[column], section[column], section[column + 1], previous[column + 1])
			for edge in [0, 8]:
				var a := previous[edge]
				var b := section[edge]
				var normal := across.normalized() * (-1.0 if edge == 0 else 1.0)
				surface.set_normal(Vector3(normal.x, 0, normal.y))
				if edge == 8:
					Site.Plot.add_arc_quad(surface, a, b, Vector3(b.x, bottom, b.z), Vector3(a.x, bottom, a.z))
				else:
					Site.Plot.add_arc_quad(surface, b, a, Vector3(a.x, bottom, a.z), Vector3(b.x, bottom, b.z))
		previous = section
	var fresh := MeshInstance3D.new()
	fresh.name = old.name
	fresh.transform = old.transform
	fresh.material_override = old.material_override
	for key in old.get_meta_list(): fresh.set_meta(key, old.get_meta(key))
	fresh.mesh = surface.commit()
	fresh.create_trimesh_collision()
	return fresh


static func _near(area: Rect2, points: PackedVector2Array, origin: Vector2, margin: float) -> bool:
	var bounds := Rect2(points[0] + origin, Vector2.ZERO)
	for point in points: bounds = bounds.expand(point + origin)
	return area.intersects(bounds.grow(margin), true)


static func _failed(items: Array[Dictionary], message: String) -> Dictionary:
	for item in items: item.new.free()
	return {"error": message}


static func apply_terrain_edit(scene: Node, items: Array[Dictionary]) -> void:
	for item in items:
		var old: Node3D = item.old
		var fresh: Node3D = item.new
		match item.kind:
			"bridge":
				old.transform = fresh.transform
				var overrides := {}
				for child in old.get_children():
					if not _bridge_part(child): continue
					if child is MeshInstance3D and child.material_override != null:
						overrides[child.name] = child.material_override
					old.remove_child(child)
					child.free()
				for child in fresh.get_children():
					if not _bridge_part(child): continue
					fresh.remove_child(child)
					if child is MeshInstance3D and overrides.has(child.name):
						child.material_override = overrides[child.name]
					Site.Plot.attach(scene, old, child)
				old.set_meta(BRIDGE_LINKS, fresh.get_meta(BRIDGE_LINKS))
				for key in [Site.Plot.BRIDGE_AXES_META, Site.Plot.BRIDGE_OUTLINE_META]:
					if fresh.has_meta(key): old.set_meta(key, fresh.get_meta(key))
			"wall":
				_replace_mesh(old.get_node("Кладка"), fresh.get_node("Кладка"))
				old.set_meta(Site.TERRACE, fresh.get_meta(Site.TERRACE))
			"road":
				_replace_mesh(old, fresh)
		fresh.free()


static func _bridge_part(child: Node) -> bool:
	return child.name in [&"DeckShape", &"SideGuard", &"SideGuard2"] or child.has_meta(Site.Plot.BRIDGE_STYLE_META)


static func _replace_mesh(old: MeshInstance3D, fresh: MeshInstance3D) -> void:
	old.transform = fresh.transform
	old.mesh = fresh.mesh
	for body in old.get_children():
		if not body is StaticBody3D or not str(body.name).ends_with("_col"): continue
		var shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if shape != null and shape.shape is ConcavePolygonShape3D:
			shape.shape = fresh.mesh.create_trimesh_shape()
			return
