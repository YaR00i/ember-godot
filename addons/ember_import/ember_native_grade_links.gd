@tool
extends RefCounted
## Derived construction geometry that follows the authored terrain.

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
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
	if bridge.has_meta(BRIDGE_LINKS): return bridge.get_meta(BRIDGE_LINKS)
	return bridge_links(site, regions, bridge.get_meta(Site.Plot.BRIDGE_AXES_META))


static func rebuild_bridge(site: Site, bridge: StaticBody3D, axes: PackedVector2Array, links: Array[Dictionary]) -> Dictionary:
	var style := Site.BRIDGE_STYLES.find(bridge.get_meta(Site.Plot.BRIDGE_STYLE_META,
		bridge.get_meta(Site.Plot.STREET_BRIDGE_META, "wood")))
	if style < 0: return {"error": "У моста нет поддерживаемого профиля."}
	var options := {"deck": bridge.get_meta(Site.Plot.BRIDGE_DECK_META,"preset"),
		"rail": bridge.get_meta(Site.Plot.BRIDGE_RAIL_META,"preset")}
	var result := site.make_bridge(axes[0], axes[-1], style, options)
	if result.has("error"): return result
	result.node.name = bridge.name
	result.node.set_meta(BRIDGE_LINKS, links)
	return result


static func stage_moved_bridges(site: Site, previous: Array, changed: Dictionary, changes: Array[Dictionary]) -> String:
	for bridge in _bridges(site):
		var links := _links(site, bridge, previous)
		if bridge.is_in_group(NESTED_BRIDGE):
			var staged := _stage_approaches(site, bridge, links, changed)
			if staged.has("error"): return staged.error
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
			var point: Vector2 = road.points_m[0 if links[index].end == 0 else -1]
			moved = moved or not axes[index].is_equal_approx(point)
			axes[index] = point
		if not moved: continue
		var result := rebuild_bridge(site, bridge, axes, links)
		if result.has("error"): return "Въезд «%s» — %s" % [bridge.name, result.error]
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
		if not _near(area, axes, site.origin, 1.4): continue
		var result := rebuild_bridge(site, bridge, axes, links)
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
		var result := site.make_road(id, region.points_m, site.road_style(region), join,
			Site.Math.road_radii(region), host, region.get("closed_loop", false))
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
