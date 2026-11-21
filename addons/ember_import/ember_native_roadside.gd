@tool
extends RefCounted

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Hedge = preload("res://scripts/ember_hedge_path.gd")
const TAG := &"_ember_roadside_row"
const ASSETS := {
	"lamp": [preload("res://prefabs/voxels/vox_vil_lamp.tscn"), preload("res://prefabs/voxels/vox_fan_lantern_paper.tscn")],
	"tree": [preload("res://prefabs/imported/stylized_oak.tscn"), preload("res://prefabs/voxels/vox_painted_birch.tscn")],
}
const STEP := 0.35
const STREET_LAMP_ENERGY := 2.0


static func row(props: Node3D, id: String) -> Node3D:
	for child in props.get_children():
		if child.has_meta(TAG) and child.get_meta(TAG).id == id: return child as Node3D
	return null


static func road_side(host: Dictionary, point: Vector2, fallback := 1) -> int:
	var curve := Site.Math.road_curve(host)
	var frame := Site.Math.road_frame(curve, curve.get_closest_offset(point))
	var across := frame.x.dot(point - frame.origin)
	return fallback if absf(across) < 0.10 else (1 if across > 0.0 else -1)


static func layout(site: Site, regions: Array, settings: Dictionary) -> Dictionary:
	var host := {}
	for region: Dictionary in regions:
		if region.id == settings.host and region.get("enabled", true):
			host = region
			break
	if host.is_empty(): return {}
	var curve: Curve2D
	var profile := {}
	var road: bool = host.kind == "road"
	if road:
		curve = Site.Math.road_curve(host)
		profile = Site.Math.road_attachment_profile(host, regions)
	else:
		var corners := Site.Math.plan_controls(host)
		var edge: int = settings.edge
		curve = Site.Math.path_curve(PackedVector2Array([corners[edge], corners[(edge + 1) % 4]]))
	var length := curve.get_baked_length()
	if length <= 0.1: return {}
	var first: float = length * settings.start
	var last: float = length * settings.end
	if last - first < 0.1: return {}
	var margins := _blockers(site, regions, host)
	var continuous: bool = settings.kind == "hedge"
	var pitch := STEP if continuous else float(settings.spacing)
	var segments := maxi(1, ceili((last - first) / pitch))
	var slots: Array[Dictionary] = []
	var runs: Array[PackedVector2Array] = []
	var current := PackedVector2Array()
	var clearance: float = {"hedge": 0.65, "lamp": 0.38, "tree": 0.65}[settings.kind]
	var side: float = settings.side
	if not road:
		var middle := Site.Math.road_frame(curve, length * 0.5)
		if middle.x.dot(Site.Math.plan_anchor(host) - middle.origin) > 0: side = -side
	for i in range(segments + 1):
		var station := lerpf(first, last, float(i) / segments) if continuous else first + i * pitch
		if station > last + 0.001: break
		var frame := Site.Math.road_frame(curve, station)
		if road: frame = Site.Math.road_pavement_frame(host, frame, profile, station)
		var normal := frame.x.normalized() * side
		var point := frame.origin + normal * ((frame.x.length() if road else 0.0) + float(settings.offset))
		var reason := ""
		if _excluded(settings, station / length, i):
			reason = "Ручной пропуск"
		elif not site.dry(point).is_finite():
			reason = "Нет сухой опоры"
		else:
			for blocker in margins:
				var padding := minf(clearance, blocker.padding)
				if blocker.bounds.grow(padding + 0.001).has_point(point) and _covers(blocker.shape, point, padding):
					reason = blocker.reason
					break
		slots.append({"point": point, "fraction": station / length, "index": i, "reason": reason,
			"yaw": atan2(normal.x, normal.y)})
		if not continuous: continue
		if reason.is_empty():
			current.append(point)
		elif not current.is_empty():
			if _run_length(current) >= 0.8: runs.append(current)
			current = PackedVector2Array()
	if _run_length(current) >= 0.8: runs.append(current)
	var center := lerpf(first, last, 0.5)
	var guide := Site.Math.road_frame(curve, center)
	if road: guide = Site.Math.road_pavement_frame(host, guide, profile, center)
	var edge := guide.origin + side * guide.x.normalized() * ((guide.x.length() if road else 0.0) + 0.15)
	return {"slots": slots, "runs": runs, "length": length, "guide": Transform2D(guide.x.normalized(), guide.y, edge)}


static func _excluded(settings: Dictionary, fraction: float, slot: int) -> bool:
	if settings.kind != "hedge": return slot in settings.skipped
	for gap: Vector2 in settings.gaps:
		if fraction >= gap.x and fraction <= gap.y: return true
	return false


static func _run_length(points: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, points.size()): length += points[i - 1].distance_to(points[i])
	return length


static func _covers(polygon: PackedVector2Array, point: Vector2, padding: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon): return true
	for i in polygon.size():
		var edge := Geometry2D.get_closest_point_to_segment(point, polygon[i - 1], polygon[i])
		if edge.distance_squared_to(point) <= padding * padding: return true
	return false


static func _add_corridor(result: Array[Dictionary], points: PackedVector2Array, width: float, reason: String) -> void:
	if points.size() < 2: return
	for shape in Geometry2D.offset_polyline(points, width, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		_add_blocker(result, shape, reason)


static func _blockers(site: Site, regions: Array, host: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var lots: Array[Dictionary] = []
	for region: Dictionary in regions:
		if not region.get("enabled", true): continue
		if region.kind == "road":
			var curve := Site.Math.road_curve(region)
			var profile := Site.Math.road_attachment_profile(region, regions)
			_add_blocker(result, Site.Math.road_end_outline(region, curve, profile), "Проезжая часть")
		elif region.kind == "construction":
			if region.id != host.id:
				_add_blocker(lots, Site.Math.plan_controls(region), "Участок", 0.12)
			var road := site.road_for_lot(regions, region)
			if road.is_empty(): continue
			var house := site.find_piece(Site.HOUSE, region.id)
			var fence := site.find_piece(Site.LOT_FENCE, region.id)
			if house == null and fence == null: continue
			var frontage := Site.Math.street_frontage(road, region)
			if not frontage.is_empty():
				var points: PackedVector2Array = frontage.approach.duplicate()
				points.reverse()
				var inward := points[0].direction_to(points[1])
				points.append(points[1] + inward * 1.45)
				_add_corridor(result, points, 0.72, "Калитка или вход")
			if house != null:
				var path := house.get_node_or_null("Подход/Дорожка") as MeshInstance3D
				if path != null and path.mesh != null:
					_add_mesh_footprint(result, site, path, "Подход к двери")
	for child in site.props.get_children():
		var piece: Dictionary = child.get_meta(Site.TERRACE, {})
		if piece.get("kind", "") == "stairs":
			var width: float = Site.TERRACE_WIDTHS.stairs[piece.variant]
			_add_corridor(result, piece.points, width * 0.5, "Лестница")
	for bridge in site.props.find_children("*", "StaticBody3D", true, false):
		if not bridge.has_meta(Site.Plot.BRIDGE_AXES_META): continue
		var outline: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_OUTLINE_META, PackedVector2Array())
		if outline.size() >= 3:
			_add_blocker(result, outline, "Въезд на мост")
		else:
			var deck := bridge.get_node_or_null("DeckShape") as CollisionShape3D
			if deck != null and deck.shape is BoxShape3D:
				var half: Vector3 = deck.shape.size * 0.5
				var points := PackedVector2Array()
				for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					points.append(site.coords(deck.to_global(Vector3(corner.x * half.x, 0, corner.y * half.z))))
				_add_blocker(result, points, "Въезд на мост")
	for canal in site.props.get_children():
		var bank := canal.get_node_or_null("Берега")
		if bank == null or not bank.has_method("bridge_approaches"): continue
		for approach: MeshInstance3D in bank.bridge_approaches():
			_add_mesh_footprint(result, site, approach, "Въезд на мост")
	result.append_array(lots)
	return result


static func _add_blocker(result: Array[Dictionary], shape: PackedVector2Array, reason: String, padding := INF) -> void:
	if shape.size() < 3: return
	var bounds := Rect2(shape[0], Vector2.ZERO)
	for point in shape: bounds = bounds.expand(point)
	result.append({"shape": shape, "bounds": bounds, "reason": reason, "padding": padding})


static func _add_mesh_footprint(result: Array[Dictionary], site: Site, mesh: MeshInstance3D, reason: String) -> void:
	var points := PackedVector2Array()
	for vertex in mesh.mesh.get_faces():
		points.append(site.coords(mesh.to_global(vertex)))
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4: return
	hull.resize(hull.size() - 1)
	_add_blocker(result, hull, reason)


static func rebuild_map(map: EmberMapLoader, regions: Array) -> void:
	var site := Site.new(map)
	for group in site.props.get_children():
		if not group.has_meta(TAG): continue
		var settings: Dictionary = group.get_meta(TAG)
		var draft := layout(site, regions, settings)
		for child in group.get_children(true):
			group.remove_child(child)
			child.queue_free()
		if draft.is_empty(): continue
		if settings.kind == "hedge":
			for points: PackedVector2Array in draft.runs:
				_add_hedge(group, site, points)
			continue
		for slot: Dictionary in draft.slots:
			if not slot.reason.is_empty(): continue
			var variants: Array = ASSETS[settings.kind]
			var scene: PackedScene = variants[settings.variant]
			var prop := scene.instantiate() as Node3D
			if prop is EmberVoxelProp: prop.configure_voxel_scale(prop.voxels_per_block, 1.0)
			var light := prop.get_node_or_null("Omni") as OmniLight3D
			if light != null: light.light_energy = STREET_LAMP_ENERGY
			prop.position = site.dry(slot.point)
			prop.rotation.y = slot.yaw
			group.add_child(prop, false, Node.INTERNAL_MODE_BACK)


static func _add_hedge(group: Node3D, site: Site, points: PackedVector2Array) -> void:
	var current := PackedVector2Array([points[0]])
	var length := 0.0
	for i in range(1, points.size()):
		length += site.dry(points[i - 1]).distance_to(site.dry(points[i]))
		if length > Hedge.MAX_LENGTH - 1.0:
			_attach_hedge(group, site, current)
			current = PackedVector2Array([points[i - 1]])
			length = site.dry(points[i - 1]).distance_to(site.dry(points[i]))
		current.append(points[i])
	_attach_hedge(group, site, current)


static func _attach_hedge(group: Node3D, site: Site, points: PackedVector2Array) -> void:
	if points.size() < 2: return
	var hedge := Hedge.new()
	hedge.position = site.dry(points[0])
	var path := Curve3D.new()
	for point in points: path.add_point(site.dry(point) - hedge.position)
	hedge.curve = path
	group.add_child(hedge, false, Node.INTERNAL_MODE_BACK)

