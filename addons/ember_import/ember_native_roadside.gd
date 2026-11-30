@tool
extends RefCounted

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Hedge = preload("res://scripts/ember_hedge_path.gd")
const SceneAssets = preload("res://addons/ember_import/ember_scene_asset_library.gd")
const TAG := &"_ember_roadside_row"
const ASSETS := {
	"lamp": [preload("res://prefabs/voxels/vox_vil_lamp.tscn"), preload("res://prefabs/voxels/vox_fan_lantern_paper.tscn")],
	"tree": [preload("res://prefabs/imported/stylized_oak.tscn"), preload("res://prefabs/voxels/vox_painted_birch.tscn")],
}
const STEP := 0.35
const STREET_LAMP_ENERGY := 2.0
const MAX_ASSET_SPOTS := 64


static func row(props: Node3D, id: String) -> Node3D:
	for child in props.get_children():
		if child.has_meta(TAG) and child.get_meta(TAG).id == id: return child as Node3D
	return null


static func preview_path(kind: String, variant: int) -> String:
	var scene: PackedScene = Hedge.Oak if kind == "hedge" else ASSETS[kind][variant]
	return scene.resource_path


static func asset_path(id: String) -> String:
	if SceneAssets.is_scene_id(id): return SceneAssets.path_for(id)
	return EmberVoxelPrefab.prefab_path(id) if id.is_valid_identifier() else ""


static func asset_entries() -> Array[Dictionary]:
	var entries := EmberVoxelVisuals.entries().filter(func(entry: Dictionary): return entry.ready)
	entries.append_array(SceneAssets.entries())
	return entries


static func road_side(host: Dictionary, point: Vector2, fallback := 1) -> int:
	var curve := Site.Math.road_curve(host)
	var frame := Site.Math.road_frame(curve, curve.get_closest_offset(point))
	var across := frame.x.dot(point - frame.origin)
	return fallback if absf(across) < 0.10 else (1 if across > 0.0 else -1)


static func plot_edge(regions: Array, point: Vector2, reach := 1.2) -> Dictionary:
	var target := {}
	var best := INF
	for region: Dictionary in regions:
		if region.kind != "construction" or not region.get("enabled", true): continue
		if not Rect2(region.bounds).grow(reach).has_point(point) or not Site.Math.plot_has_point(region, point, reach):
			continue
		var corners := Site.Math.plan_controls(region)
		for edge in corners.size():
			var projected := Geometry2D.get_closest_point_to_segment(point, corners[edge], corners[(edge + 1) % corners.size()])
			var distance := point.distance_squared_to(projected)
			if distance >= best: continue
			best = distance
			target = {"host": region.id, "edge": edge}
	return target


static func layout(site: Site, regions: Array, settings: Dictionary) -> Dictionary:
	if settings.kind == "asset":
		var path := asset_path(settings.get("asset_id", ""))
		if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
			return {"error": "Выберите готовую модель из «Ассетов»."}
	if settings.get("area", false): return _area_layout(site, regions, settings)
	var host := {}
	var free := settings.has("path_m")
	if free:
		var points: PackedVector2Array = settings.path_m
		if not Site.Math.path_error(points, site.extent, settings.get("closed", false)).is_empty(): return {}
		host = {"id": "", "kind": "free"}
	else:
		for region: Dictionary in regions:
			if region.id == settings.host and region.get("enabled", true):
				host = region
				break
		if host.is_empty(): return {}
	var curve: Curve2D
	var profile := {}
	var road: bool = host.kind == "road"
	var side: float = settings.side
	if road:
		if settings.edge != -1: return {}
		curve = Site.Math.road_curve(host)
		profile = Site.Math.road_attachment_profile(host, regions)
	elif host.kind == "construction":
		var corners := Site.Math.plan_controls(host)
		var edge: int = settings.edge
		if edge < 0 or edge >= corners.size() or corners.size() < 3: return {}
		curve = Site.Math.path_curve(PackedVector2Array([corners[edge], corners[(edge + 1) % corners.size()]]))
		if Geometry2D.is_polygon_clockwise(corners): side = -side
	elif free:
		curve = Site.Math.path_curve(settings.path_m, settings.get("closed", false))
	else:
		return {}
	var length := curve.get_baked_length()
	if length <= 0.1: return {}
	var first: float = length * settings.start
	var last: float = length * settings.end
	if last - first < 0.1: return {}
	var margins := _blockers(site, regions, host)
	var continuous: bool = settings.kind == "hedge"
	var pitch := STEP if continuous else float(settings.spacing)
	var segments := maxi(1, ceili((last - first) / pitch))
	if settings.kind == "asset" and floori((last - first) / pitch) + 1 > MAX_ASSET_SPOTS:
		return _too_many_assets()
	var slots: Array[Dictionary] = []
	var runs: Array[PackedVector2Array] = []
	var current := PackedVector2Array()
	var usable := 0
	var edge_line := PackedVector2Array()
	for i in range(segments + 1):
		var station := lerpf(first, last, float(i) / segments) if continuous else first + i * pitch
		if station > last + 0.001: break
		if free and settings.get("closed", false) and not continuous and station >= length - 0.01: break
		var frame := Site.Math.road_frame(curve, station)
		if road: frame = Site.Math.road_pavement_frame(host, frame, profile, station)
		var normal := frame.x.normalized() * side
		edge_line.append(frame.origin + normal * (frame.x.length() if road else 0.0))
		var point := frame.origin + normal * ((frame.x.length() if road else 0.0) + float(settings.offset))
		var slot := _placement_slot(site, margins, settings, point, i, station / length, atan2(normal.x, normal.y))
		if slot.reason.is_empty(): usable += 1
		slots.append(slot)
		if not continuous: continue
		if slot.reason.is_empty():
			current.append(point)
		elif not current.is_empty():
			if _run_length(current) >= 0.8: runs.append(current)
			current = PackedVector2Array()
	if _run_length(current) >= 0.8: runs.append(current)
	var center := lerpf(first, last, 0.5)
	var guide := Site.Math.road_frame(curve, center)
	if road: guide = Site.Math.road_pavement_frame(host, guide, profile, center)
	var edge := guide.origin + side * guide.x.normalized() * ((guide.x.length() if road else 0.0) + 0.15)
	return {"slots": slots, "runs": runs, "length": length, "guide": Transform2D(guide.x.normalized(), guide.y, edge),
		"edge_line": edge_line, "usable": runs.size() if continuous else usable}


static func _area_layout(site: Site, regions: Array, settings: Dictionary) -> Dictionary:
	var outline: PackedVector2Array = settings.path_m
	if outline.size() < 3: return {}
	var error := Site.Math.path_error(outline, site.extent, true)
	if not error.is_empty(): return {"error": error}
	if settings.kind == "hedge": return {"error": "Для площади выберите отдельные объекты."}
	var right := outline[0].direction_to(outline[1])
	var frame := Transform2D(right, -right.orthogonal(), outline[0])
	var local := frame.affine_inverse() * outline
	var bounds := Site.Math.outline_rect(local)
	var step := clampf(float(settings.spacing), 1.5, 30.0)
	var grid := Vector2i((bounds.size / step).ceil())
	var margins := _blockers(site, regions, {"id": "", "kind": "free"})
	var slots: Array[Dictionary] = []
	var usable := 0
	var seed := int(settings.get("seed", 0))
	for z in grid.y:
		for x in grid.x:
			var cell := Vector2i(x, z)
			var offset := Vector2(Site.Math.grove_random(seed, cell, 0), Site.Math.grove_random(seed, cell, 1))
			var at := bounds.position + (Vector2(cell) + Vector2.ONE * 0.5 + (offset - Vector2.ONE * 0.5) * 0.4) * step
			if not Geometry2D.is_point_in_polygon(at, local): continue
			if slots.size() == MAX_ASSET_SPOTS: return _too_many_assets()
			var yaw := TAU * Site.Math.grove_random(seed, cell, 2) if settings.get("vary_yaw", true) else frame.get_rotation()
			var slot := _placement_slot(site, margins, settings, frame * at, z * grid.x + x, 0.0, yaw)
			if slot.reason.is_empty(): usable += 1
			slots.append(slot)
	return {"slots": slots, "runs": [], "usable": usable, "edge_line": outline + PackedVector2Array([outline[0]])}


static func _too_many_assets() -> Dictionary:
	return {"error": "В группе помещается до %d объектов. Увеличьте шаг или уменьшите границу." % MAX_ASSET_SPOTS}


static func _placement_slot(site: Site, margins: Array[Dictionary], settings: Dictionary, point: Vector2,
		index: int, fraction: float, yaw: float) -> Dictionary:
	var surface := site.crossing_sample(point)
	var floor: Vector3 = surface.get("position", Vector3.INF)
	var reason := ""
	if _excluded(settings, fraction, index):
		reason = "Ручной пропуск"
	elif not floor.is_finite() or surface.get("submerged", false):
		reason = "Нет сухой опоры"
	else:
		var clearance: float = {"hedge": 0.65, "lamp": 0.38, "tree": 0.65, "asset": 0.45}[settings.kind]
		for blocker in margins:
			var padding := minf(clearance, blocker.padding)
			if blocker.bounds.grow(padding + 0.001).has_point(point) and _covers(blocker.shape, point, padding):
				reason = blocker.reason
				break
	return {"point": point, "floor": floor, "fraction": fraction, "index": index, "reason": reason, "yaw": yaw}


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
			if host.kind != "free" and region.id != host.id:
				_add_blocker(lots, Site.Math.plan_controls(region), "Участок", 0.12)
			var road := site.road_for_lot(regions, region)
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
				if host.kind == "free": _add_blocker(result, site.lot_house_outline(region, house), "Дом")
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
		if draft.is_empty() or draft.has("error"): continue
		if settings.kind == "hedge":
			for points: PackedVector2Array in draft.runs:
				_add_hedge(group, site, points)
			continue
		var from_library: bool = settings.kind == "asset"
		var scene: PackedScene
		if from_library:
			scene = ResourceLoader.load(asset_path(settings.asset_id), "PackedScene") as PackedScene
		else:
			scene = ASSETS[settings.kind][settings.variant]
		if scene == null: continue
		var lift := NAN
		for slot: Dictionary in draft.slots:
			if not slot.reason.is_empty(): continue
			var instance := scene.instantiate()
			var prop := instance as Node3D
			if prop == null:
				if instance != null: instance.free()
				break
			if prop is EmberVoxelProp: prop.configure_voxel_scale(prop.voxels_per_block, 1.0)
			var light := prop.get_node_or_null("Omni") as OmniLight3D
			if light != null and not from_library: light.light_energy = STREET_LAMP_ENERGY
			if is_nan(lift):
				lift = -SceneAssets.mesh_bounds(prop).position.y * prop.scale.y if from_library else 0.0
			prop.position = slot.floor + Vector3.UP * lift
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

