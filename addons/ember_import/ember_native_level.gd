@tool
extends RefCounted

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Water = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Ring = preload("res://scripts/ember_paving_ring.gd")
const Paving = preload("res://addons/ember_import/ember_paving_finish.gd")
const MeshPaving = preload("res://scripts/ember_paving_mesh.gd")
const TAG := Site.Plan.LEVEL_META
const BLEND := 4.0
const QUAY_LIFT := Site.Plan.LEVEL_PAVING_LIFT
const RAIL_SEAT_OVERLAP := 0.012
const QUAY_SNAP := 0.85
const QUAY_MASONRY_WIDTH := 0.8
const PAVING_SCALE_MIN := Paving.PAVING_SCALE_MIN
const PAVING_SCALE_MAX := Paving.PAVING_SCALE_MAX
const PAVING_FINISHES := Paving.PAVING_FINISHES


static func stage(site: Site, id: String, rect: Rect2, height: float, old: Node3D,
		points := PackedVector2Array(), walls := PackedInt32Array(), quay := {}, proposed_stair := {}) -> Dictionary:
	if not points.is_empty():
		var error := Site.Layout.contour_error(points, true, 0.075, 128) if quay.has("line") else Site.contour_error(points, true)
		if not error.is_empty(): return {"error": error}
	var spacing := site.terrain.vertex_spacing
	if not Rect2(Vector2.ZERO, Vector2(site.extent)).encloses(rect):
		return {"error": "Граница площадки выходит за Terrain3D."}
	if minf(rect.size.x, rect.size.y) < maxf(4.0, spacing * 3.0) or maxf(rect.size.x, rect.size.y) > 64.0:
		return {"error": "Стороны площадки должны быть от 4 до 64 м и занимать не меньше трёх ячеек Terrain3D."}
	var grade_ground: bool = quay.is_empty() or quay.get("grade_ground", false)
	var area := Rect2(rect.position + site.origin, rect.size).grow(BLEND)
	var old_data: Dictionary = old.get_meta(TAG) if old != null else {}
	var restored := Water._restore_cuts(site.terrain, [old]) if old != null else {"heights": {}}
	if restored.has("error"):
		return {"error": "Рельеф площадки изменён кистью. Отмените эту правку Terrain3D перед перестройкой площадки."}
	var heights: Dictionary = restored.heights
	var footprint := outline(rect, points)
	var shape := Site.Math.rectangle_points(rect.grow(BLEND))
	if not points.is_empty():
		var offsets := Geometry2D.offset_polygon(points, BLEND, Geometry2D.JOIN_ROUND)
		if not offsets.is_empty(): shape = offsets[0]
	var record := {"id": id, "rect": rect, "height": height, "points": points.duplicate(), "walls": walls.duplicate()}
	if not quay.is_empty():
		record.quay = quay.duplicate(true)
		record.quay.grade_ground = grade_ground
		if quay.has("paving_split"):
			var split := paving_split(footprint, quay.paving_split.points)
			if split.has("error"): return split
			record.quay.paving_split.points = split.points
		var ring_error := paving_ring_error(footprint, record.quay)
		if not ring_error.is_empty(): return {"error": ring_error}
		var inset_error := paving_inset_error(footprint, record.quay)
		if not inset_error.is_empty(): return {"error": inset_error}
		for gate: Dictionary in quay.gates:
			var edge: int = gate.edge
			if edge < 0 or edge >= points.size(): return {"error": "На новом краю не помещается проход."}
			var length := points[edge].distance_to(points[(edge + 1) % points.size()])
			if minf(gate.along, 1.0 - gate.along) * length < float(gate.width) * 0.5 - 0.01:
				return {"error": "Проход на ребре %d не помещается между углами." % (edge + 1)}
	var original := old_data if old != null else record
	if old != null and original.has("quay"):
		var unlink_error := _quay_gate_removal_error(site, original, record)
		if not unlink_error.is_empty(): return {"error": unlink_error}
	for node in site.props.get_children():
		if node == old: continue
		if node.has_meta(TAG):
			var other: Dictionary = node.get_meta(TAG)
			if rect.intersects(other.rect) and not Geometry2D.intersect_polygons(footprint, outline(other.rect, other.get("points", PackedVector2Array()))).is_empty():
				return {"error": "Границы площадок пересекаются. Разнесите их края."}
		var water: PackedVector2Array = node.get_meta(Water.FOOTPRINT, PackedVector2Array())
		var clearance := shape if grade_ground else footprint
		if not water.is_empty() and not Geometry2D.intersect_polygons(clearance, water).is_empty():
			return {"error": "Площадка затрагивает берег канала или реки."}
	var passage_cells := {}
	var stairs_at_edges: Array[Dictionary] = []
	var stairs_to_grade: Array[Dictionary] = []
	for node in site.props.get_children():
		var stairs: Dictionary = node.get_meta(Site.TERRACE, {})
		if stairs.get("kind") == "stairs" and node != proposed_stair.get("old"): stairs_to_grade.append(stairs)
	if not proposed_stair.is_empty(): stairs_to_grade.append(proposed_stair)
	for stairs: Dictionary in stairs_to_grade:
		var anchors := stair_connections(stairs.points, original, record)
		var width: float = Site.TERRACE_WIDTHS.stairs[stairs.variant]
		if anchors.size() == 2:
			_grade_stair_lane(site, anchors[0], anchors[-1], record, width, passage_cells, stairs_at_edges)
		else:
			var incoming := anchors[0].direction_to(anchors[1])
			var outgoing := anchors[1].direction_to(anchors[2])
			var setback := width * 0.5 * maxf(1.0, tan(absf(incoming.angle_to(outgoing)) * 0.5))
			_grade_stair_lane(site, anchors[0], anchors[1] - incoming * setback, record, width, passage_cells, stairs_at_edges)
			_grade_stair_lane(site, anchors[1] + outgoing * setback, anchors[2], record, width, passage_cells, stairs_at_edges)
	for cell: Vector2i in passage_cells:
		area = area.expand(Vector2(cell) * spacing)
	var occupied := {}
	for node in site.props.get_children():
		if node == old: continue
		var cut: Dictionary = node.get_meta(Water.CUT, {}) if node.has_meta(Water.CUT) else {}
		for cell: Vector2 in cut.get("cells", PackedVector2Array()): occupied[Vector2i(cell)] = true

	var patch := Water._empty_patch(spacing)
	var low := Vector2i((area.position / spacing).ceil())
	var high := Vector2i((area.end / spacing).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, z)
			var world := Vector2(cell) * spacing
			var point := world - site.origin
			var weight := _weight(point, record, spacing) if grade_ground else 0.0
			if not grade_ground:
				if not contains(record, point, 0.01): continue
				var ground := Water._height_at_cell(site.terrain, cell, heights)
				if is_finite(ground) and ground > height + QUAY_LIFT - 0.01:
					return {"error": "Земля выступает над настилом. Поднимите набережную или включите выравнивание."}
				continue
			if weight <= 0.0 and not passage_cells.has(cell): continue
			var at := Vector3(world.x, 0, world.y)
			var before := Water._height_at_cell(site.terrain, cell, heights)
			if not is_finite(before) or site.terrain.data.get_control_hole(at):
				return {"error": "Площадке нужна сплошная область Terrain3D."}
			var after := lerpf(before, height, weight)
			if passage_cells.has(cell):
				var grade: Vector2 = passage_cells[cell]
				after = clampf(after, grade.x, grade.y)
			if is_equal_approx(before, after): continue
			if occupied.has(cell):
				return {"error": "Откос пересекает правку другой площадки или выемку русла."}
			Water._add_change(patch, cell, before, after)
			heights[cell] = after
	var node := Node3D.new()
	node.name = old.name if old != null else ("Набережная" if not quay.is_empty() else "Площадка")
	record.patch = patch
	node.set_meta(TAG, record)
	node.set_meta(Water.CUT, patch)
	if not old_data.is_empty():
		area = area.merge(Rect2(old_data.rect.position + site.origin, old_data.rect.size).grow(BLEND))
	return {"node": node, "heights": heights, "patch": Water._terrain_transaction(site.terrain, heights),
		"area": area, "stairs": stairs_at_edges}


static func line_outline(points: PackedVector2Array, line: Dictionary) -> Dictionary:
	if points.size() < 2: return {}
	var validation := Site.Math.path_error(points)
	if not validation.is_empty(): return {"error": validation}
	var road := Site.Math.platform_line(points, line)
	var error := Site.Math.road_corner_error(road)
	if not error.is_empty(): return {"error": error.replace("дорог", "площадк")}
	var curve := Site.Math.road_curve(road)
	var ribbon := Site.Math.road_end_outline(road, curve, {})
	var half := ribbon.size() / 2
	var outline := PackedVector2Array()
	for edge in [ribbon.slice(0, half), ribbon.slice(half)]:
		outline.append(edge[0])
		_simplify_edge(edge, 0, edge.size() - 1, outline)
	return {"points": outline}


static func _simplify_edge(points: PackedVector2Array, first: int, last: int, out: PackedVector2Array) -> void:
	var largest := 0.06
	var corner := -1
	for i in range(first + 1, last):
		var nearest := Geometry2D.get_closest_point_to_segment(points[i], points[first], points[last])
		var distance := nearest.distance_to(points[i])
		if distance <= largest: continue
		corner = i
		largest = distance
	if corner < 0:
		out.append(points[last])
		return
	_simplify_edge(points, first, corner, out)
	_simplify_edge(points, corner, last, out)


static func project_line_gates(before: PackedVector2Array, after: PackedVector2Array, gates: Array) -> Array:
	var moved := gates.duplicate(true)
	for gate: Dictionary in moved:
		var old_edge: int = gate.edge
		if old_edge < 0 or old_edge >= before.size(): continue
		var at := gate_point({"points": before}, gate)
		var old_axis := before[old_edge].direction_to(before[(old_edge + 1) % before.size()])
		var nearest := INF
		gate.edge = -1
		for i in after.size():
			var start := after[i]
			var finish := after[(i + 1) % after.size()]
			var length := start.distance_to(finish)
			var margin := float(gate.width) * 0.5
			var axis := start.direction_to(finish)
			if length + 0.01 < margin * 2.0 or axis.dot(old_axis) < 0.55: continue
			var station := clampf((at - start).dot(axis), margin, length - margin)
			var distance := at.distance_squared_to(start + axis * station)
			if distance >= nearest: continue
			nearest = distance
			gate.edge = i
			gate.along = station / length
	return moved


static func outline(rect: Rect2, points: PackedVector2Array) -> PackedVector2Array:
	return Site.Math.rectangle_points(rect) if points.is_empty() else points


static func bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for point in points: rect = rect.expand(point)
	return rect


static func contains(level: Dictionary, point: Vector2, tolerance := 0.0) -> bool:
	var rect: Rect2 = level.rect
	var points: PackedVector2Array = level.get("points", PackedVector2Array())
	if not rect.grow(tolerance).has_point(point): return false
	if points.is_empty() or Geometry2D.is_point_in_polygon(point, points): return true
	return tolerance > 0.0 and edge_at(points, point).distance <= tolerance


static func gate_point(level: Dictionary, gate: Dictionary) -> Vector2:
	var points: PackedVector2Array = level.points
	var edge: int = gate.edge
	return points[edge].lerp(points[(edge + 1) % points.size()], gate.along)


static func quay_gate(site: Site, point: Vector2, margin := QUAY_SNAP, draft := {}) -> Dictionary:
	var best := {}
	var levels: Array[Dictionary] = []
	if not draft.is_empty(): levels.append(draft)
	for node in site.props.get_children():
		var level: Dictionary = node.get_meta(TAG, {})
		if level.has("quay") and level.id != draft.get("id", ""): levels.append(level)
	for level in levels:
		for gate: Dictionary in level.get("quay", {}).get("gates", []):
			var at := gate_point(level, gate)
			var distance := point.distance_to(at)
			if distance > margin: continue
			margin = distance
			best = {"point": at, "level": level, "gate": gate}
	return best


static func _quay_gate_removal_error(site: Site, original: Dictionary, current: Dictionary) -> String:
	var gates: Array = current.get("quay", {}).get("gates", [])
	var removed := PackedVector2Array()
	for gate: Dictionary in original.quay.gates:
		if not gates.any(func(other: Dictionary): return other.id == gate.id):
			removed.append(gate_point(original, gate))
	if removed.is_empty(): return ""
	for road: Dictionary in site.read_plan().regions:
		if road.kind == "road" and _uses_quay_points(road.points_m, removed):
			return "Сначала отсоедините дорогу от удаляемого прохода."
	for node in site.props.get_children():
		var stairs: Dictionary = node.get_meta(Site.TERRACE, {})
		if stairs.get("kind") == "stairs" and _uses_quay_points(stairs.points, removed):
			return "Сначала отсоедините лестницу от удаляемого прохода."
	return ""


static func _uses_quay_points(ends: PackedVector2Array, gates: PackedVector2Array) -> bool:
	for point in gates:
		if ends[0].is_equal_approx(point) or ends[-1].is_equal_approx(point): return true
	return false


static func follow_quay_edges(original: PackedVector2Array, current: PackedVector2Array, gates: Array) -> Array:
	var next := gates.duplicate(true)
	for gate: Dictionary in next:
		var edge: int = gate.edge
		var end := (edge + 1) % current.size()
		var length := current[edge].distance_to(current[end])
		if length < 0.1: continue
		var at := original[edge].lerp(original[end], gate.along)
		var axis := current[edge].direction_to(current[end])
		if absf(axis.cross(at - current[edge])) < 0.04:
			gate.along = clampf(axis.dot(at - current[edge]) / length, 0.0, 1.0)
	return next


static func move_quay_ends(points: PackedVector2Array, original: Dictionary, current: Dictionary) -> PackedVector2Array:
	var moved := points.duplicate()
	for gate: Dictionary in original.get("quay", {}).get("gates", []):
		var position := gate_point(original, gate)
		for end in [0, moved.size() - 1]:
			if not moved[end].is_equal_approx(position): continue
			for target: Dictionary in current.quay.gates:
				if target.id == gate.id: moved[end] = gate_point(current, target)
	return moved


static func quay_direction(level: Dictionary, gate: Dictionary) -> Vector2:
	var points: PackedVector2Array = level.points
	var edge: int = gate.edge
	var axis := points[edge].direction_to(points[(edge + 1) % points.size()])
	var normal := axis.orthogonal()
	return -normal if Geometry2D.is_point_in_polygon(gate_point(level, gate) + normal * 0.05, points) else normal


static func pick_quay_surface(site: Site, ray: Vector3, direction: Vector3, ground: Vector3, limit: float) -> Vector3:
	var best := ground
	if ground.is_finite(): limit = minf(limit, ray.distance_to(ground))
	for node in site.props.get_children():
		var level: Dictionary = node.get_meta(TAG, {})
		if not level.has("quay"): continue
		var at: Variant = Plane(Vector3.UP, float(level.height) + QUAY_LIFT).intersects_ray(ray, direction)
		if not at is Vector3 or not contains(level, site.coords(at), 0.08): continue
		var distance := ray.distance_to(at)
		if distance >= limit: continue
		limit = distance
		best = at
	return best


static func road_quay_entry(site: Site, points: PackedVector2Array, saved := {}, draft := {}) -> Dictionary:
	if not saved.is_empty():
		var record := draft
		if record.is_empty():
			for node in site.props.get_children():
				var data: Dictionary = node.get_meta(TAG, {})
				if data.get("id") == saved.level:
					record = data
					break
		for gate: Dictionary in record.get("quay", {}).get("gates", []):
			if gate.id == saved.gate:
				return _road_gate_entry(site, record, gate, saved.end, points[-1 if saved.end == 0 else 0])
		return {"error": "Проход, к которому привязана дорога, отсутствует."}
	for end in [0, 1]:
		var anchor := quay_gate(site, points[0 if end == 0 else -1], 0.06, draft)
		if anchor.is_empty(): continue
		var far := points[-1 if end == 0 else 0]
		if contains(anchor.level, far, 0.08): continue
		var bed := site.sample(far)
		if not bed.get("solid", false): continue
		return _road_gate_entry(site, anchor.level, anchor.gate, end, far)
	return {}


static func _road_gate_entry(site: Site, level: Dictionary, gate: Dictionary, end: int, far: Vector2) -> Dictionary:
	var height := float(level.height) + QUAY_LIFT - site.props.global_position.y
	var point := gate_point(level, gate)
	var bed := site.sample(far)
	var shore := site.sample(point)
	var elevated: bool = not shore.get("solid", false) or shore.get("submerged", false) \
		or (bed.get("solid", false) and absf(height - bed.position.y) >= 0.35)
	return {"level": level.id, "gate": gate.id, "end": end, "height": height,
		"point": point, "axis": quay_direction(level, gate), "width": gate.width, "elevated": elevated}


static func quay_stair_ends(record: Dictionary, points: PackedVector2Array) -> bool:
	for gate: Dictionary in record.get("quay", {}).get("gates", []):
		var at := gate_point(record, gate)
		if at.is_equal_approx(points[0]) or at.is_equal_approx(points[-1]): return true
	return false


static func quay_stair_profile(site: Site, stair: Dictionary, record: Dictionary) -> Dictionary:
	var points: PackedVector2Array = stair.points
	if points.size() != 2:
		return {"error": "Для спуска без правки земли выберите прямую лестницу."}
	var first := points[0]
	var last := points[-1]
	if contains(record, first, 0.02):
		first = points[-1]
		last = points[0]
	var from := site.dry(first)
	var length := first.distance_to(last)
	if not from.is_finite() or contains(record, first, 0.02):
		return {"error": "Нижнюю точку спуска поставьте на берегу за пределами набережной."}
	if length < 1.0 or length > 32.0:
		return {"error": "Между точками лестницы должно быть от 1 до 32 м."}
	var forward := first.direction_to(last)
	var across := forward.orthogonal()
	var width: float = Site.TERRACE_WIDTHS.stairs[stair.variant]
	var rim := edge_at(record.points, last)
	var outward := quay_direction(record, {"edge": rim.index, "along": 0.5})
	if forward.dot(outward) >= -0.05:
		return {"error": "Подведите лестницу к проходу со стороны берега."}
	var shift := -across.dot(outward) * width * 0.5 / forward.dot(outward)
	var run := length - absf(shift)
	var foot_support := _quay_stair_bed(site, first, across, width)
	if not foot_support.is_finite(): return {"error": "Под спуском нужна опора Terrain3D."}
	from.y = foot_support.y + 0.025
	var end := last + site.origin
	var to := site.props.to_local(Vector3(end.x, float(record.height) + QUAY_LIFT, end.y))
	var height := to.y - from.y
	if height < 0.10: return {"error": "Поднимите набережную или выберите нижнюю точку спуска ниже."}
	var count := ceili(height / Site.STEP_RISE_LIMIT)
	var tread := run / count
	if tread < Site.STEP_TREAD: return {"error": "Для такого перепада нужна более длинная лестница."}
	var rise := height / count
	var bottoms := PackedFloat32Array()
	for step in count:
		var start := tread * step
		var finish := start + tread
		var top := from.y + rise * (step + 1)
		var bottom := top
		var samples := maxi(2, ceili((finish - start) / (site.terrain.vertex_spacing * 0.5)))
		for row in samples + 1:
			var bed := _quay_stair_bed(site, first + forward * lerpf(start, finish, float(row) / samples), across, width)
			if not bed.is_finite() or bed.y >= top - 0.005:
				return {"error": "Земля пересекает ступени. Передвиньте нижнюю точку или включите выравнивание."}
			bottom = minf(bottom, bed.x)
		bottoms.append(bottom - 0.15)
	var upper_cap := PackedVector2Array()
	if absf(shift) > 0.002:
		var side := across * width * 0.5
		var near := -forward * absf(shift)
		upper_cap = Geometry2D.convex_hull(PackedVector2Array([near - side, near + side,
			-side - forward * shift, side + forward * shift]))
		upper_cap.remove_at(upper_cap.size() - 1)
	return {"edge": PackedVector3Array([from, to]), "width": width, "forward": forward,
		"bottoms": bottoms, "rise": rise, "tread": tread, "upper_cap": upper_cap, "foot_y": foot_support.x}


static func make_quay_stair(site: Site, stair: Dictionary, record: Dictionary) -> Dictionary:
	var profile := quay_stair_profile(site, stair, record)
	if profile.has("error"): return profile
	var root := Node3D.new()
	root.name = "ЛестницаМеждуУровнями"
	var from: Vector3 = profile.edge[0]
	var forward: Vector2 = profile.forward
	site._append_steps(root, from, forward, profile.rise, profile.tread,
		profile.tread, profile.width, profile.bottoms)
	if profile.upper_cap.size() >= 3:
		var landing := StaticBody3D.new()
		landing.name = "СтыкСтупени"
		root.add_child(landing)
		var top: Vector3 = profile.edge[-1]
		var depth := maxf(0.05, top.y - float(profile.bottoms[-1]))
		Site.Plot.add_convex_prism(landing, profile.upper_cap, top - Vector3.UP * depth, depth,
			Site.Plot.wall_finish(Color("b6a68f"), 0, 1.0), "Проступь")
	var foot := site.coords(site.props.to_global(from))
	_add_quay_stair_foot(site, root, foot - forward * 1.35, forward.orthogonal(), profile.width, from, profile.foot_y)
	root.set_meta(Site.TERRACE, {"kind": "stairs", "points": stair.points, "variant": stair.variant,
		"edge": profile.edge, "bottoms": profile.bottoms})
	return {"node": root}


static func _quay_stair_bed(site: Site, center: Vector2, across: Vector2, width: float) -> Vector2:
	var support := Vector2(INF, -INF)
	for side in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		var point := center + across * (float(side) * width)
		var hit := site.sample(point)
		if not hit.get("solid", false): return Vector2.INF
		var floor: float = hit.position.y
		support = Vector2(minf(support.x, floor), maxf(support.y, floor))
	return support


static func _add_quay_stair_foot(site: Site, root: Node3D, toe: Vector2, across: Vector2,
		width: float, top: Vector3, bottom: float) -> void:
	var front := PackedVector3Array()
	var back := PackedVector3Array()
	var bed := PackedVector3Array()
	for column in 9:
		var side := lerpf(-0.5, 0.5, column / 8.0)
		var hit := site.sample(toe + across * (side * width * 0.84))
		if not hit.get("solid", false): return
		var at: Vector3 = hit.position
		bed.append(at - Vector3.UP * 0.12)
		at.y = minf(top.y, maxf(at.y + 0.025, float(hit.water_y) + 0.02))
		front.append(at)
		back.append(top + Vector3(across.x, 0.0, across.y) * (side * width))
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	mesh.set_material(Site.Plot.wall_finish(Color("b6a68f"), 0, 1.0))
	for i in range(1, front.size()):
		site._wall_face(mesh, front[i - 1], front[i], back[i], back[i - 1])
		site._wall_face(mesh, front[i], front[i - 1], bed[i - 1], bed[i])
	var low_left := Vector3(back[0].x, bottom - 0.15, back[0].z)
	var low_right := Vector3(back[-1].x, bottom - 0.15, back[-1].z)
	site._wall_face(mesh, front[0], back[0], low_left, bed[0])
	site._wall_face(mesh, back[-1], front[-1], bed[-1], low_right)
	site._wall_face(mesh, back[0], back[-1], low_right, low_left)
	mesh.generate_normals()
	var foundation := MeshInstance3D.new()
	foundation.name = "КаменныйПодход"
	foundation.mesh = mesh.commit()
	root.add_child(foundation)
	foundation.create_trimesh_collision()


static func paving_ring_error(boundary: PackedVector2Array, quay: Dictionary) -> String:
	var ring: Dictionary = quay.get("paving_ring", {})
	if ring.is_empty(): return ""
	return Ring.error(ring, boundary)


static func paving_inset_error(boundary: PackedVector2Array, quay: Dictionary) -> String:
	var zone: Dictionary = quay.get("paving_inset", {})
	if zone.is_empty(): return ""
	var points: PackedVector2Array = zone.points
	var error := Site.Layout.contour_error(points, true, 0.125, 32)
	if not error.is_empty(): return error
	var radii: Variant = zone.get("corner_radii_m", PackedFloat32Array())
	if not radii is PackedFloat32Array or (not radii.is_empty() and radii.size() != points.size()):
		return "У вершин вставки должны быть корректные радиусы."
	for radius in radii:
		if not is_finite(radius) or radius < 0.0: return "Радиус угла должен быть неотрицательным."
	var outline: PackedVector2Array = MeshPaving.inset_shape(zone).points
	if outline != points:
		error = Site.Layout.contour_error(outline, true, 0.001, 32 * 17)
		if not error.is_empty(): return "Скругления пересекаются или слишком близки. Уменьшите один из радиусов."
	for point in outline:
		if not Geometry2D.is_point_in_polygon(point, boundary) or edge_at(boundary, point).distance < 0.02:
			return "Вершины зоны должны лежать внутри площадки."
	if not Geometry2D.clip_polygons(outline, boundary).is_empty():
		return "Граница зоны пересекает край площадки."
	var ring: Dictionary = quay.get("paving_ring", {})
	if ring.is_empty(): return ""
	var rim := Ring.curb_half_width(ring)
	if Geometry2D.intersect_polygons(outline, Ring.circle(ring.center, ring.outer_m + rim)).is_empty(): return ""
	if Geometry2D.clip_polygons(outline, Ring.circle(ring.center, ring.inner_m - rim)).is_empty(): return ""
	return "Граница и мощение вставки должны помещаться вне кольца или внутри его свободного центра."


static func paving_split(boundary: PackedVector2Array, draft: PackedVector2Array) -> Dictionary:
	if draft.size() < 2: return {"error": "Проведите стык от края до края площадки."}
	var path := draft.duplicate()
	var start := edge_at(boundary, path[0])
	var finish := edge_at(boundary, path[-1])
	if maxf(start.distance, finish.distance) > QUAY_SNAP:
		return {"error": "Начало и конец стыка должны лежать на краю площадки."}
	path[0] = start.point
	path[-1] = finish.point
	var error := Site.Layout.contour_error(path, false, 0.125, 32)
	if not error.is_empty(): return {"error": error}
	for i in range(1, path.size() - 1):
		if not Geometry2D.is_point_in_polygon(path[i], boundary) or edge_at(boundary, path[i]).distance < 0.01:
			return {"error": "Промежуточные точки стыка должны быть внутри площадки."}
	for i in range(path.size() - 1):
		var a := path[i]
		var b := path[i + 1]
		var middle := a.lerp(b, 0.5)
		if not Geometry2D.is_point_in_polygon(middle, boundary) or edge_at(boundary, middle).distance < 0.01:
			return {"error": "Стык должен проходить внутри площадки."}
		for edge in boundary.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, boundary[edge], boundary[(edge + 1) % boundary.size()])
			if hit is Vector2 and hit.distance_to(path[0]) > 0.001 and hit.distance_to(path[-1]) > 0.001:
				return {"error": "Стык пересекает край площадки. Перенесите промежуточную точку."}
	var first := path.duplicate()
	first.append_array(_paving_outer_arc(boundary, finish, start))
	var second := path.duplicate()
	second.reverse()
	second.append_array(_paving_outer_arc(boundary, start, finish))
	for zone in [first, second]:
		if Geometry2D.triangulate_polygon(zone).is_empty():
			return {"error": "Стык должен разделять площадку на две зоны."}
	return {"points": path, "zones": [first, second]}


static func _paving_outer_arc(boundary: PackedVector2Array, a: Dictionary, b: Dictionary) -> PackedVector2Array:
	var vertices := PackedVector2Array()
	var start: int = a.index
	var end: int = b.index
	var origin := boundary[start]
	if start == end and origin.distance_to(a.point) <= origin.distance_to(b.point): return vertices
	for count in range(1, boundary.size() + 1):
		var index := (start + count) % boundary.size()
		var point := boundary[index]
		if not point.is_equal_approx(a.point) and not point.is_equal_approx(b.point): vertices.append(point)
		if index == end: break
	return vertices


static func paving_material(finish: String, scale: float) -> StandardMaterial3D:
	return Paving.paving_material(finish, scale)


static func build_paving(site: Site, level: Dictionary) -> String:
	var record: Dictionary = level.node.get_meta(TAG)
	var quay: Dictionary = record.get("quay", {})
	if quay.is_empty(): return ""
	var points: PackedVector2Array = record.points
	var triangles := Geometry2D.triangulate_polygon(points)
	if triangles.is_empty(): return "Не удалось замостить этот контур."
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(paving_material(quay.paving, quay.get("paving_scale", 1.0)))
	for index in triangles:
		var at := points[index] + site.origin
		mesh.set_uv(at)
		mesh.add_vertex(site.props.to_local(Vector3(at.x, float(record.height) + QUAY_LIFT, at.y)))
	mesh.generate_normals()
	var paving := MeshInstance3D.new()
	paving.name = "Мощение"
	paving.mesh = mesh.commit()
	level.node.add_child(paving)
	paving.create_trimesh_collision()
	if quay.has("paving_split"):
		var split := paving_split(points, quay.paving_split.points)
		if split.has("error"): return split.error
		paving.mesh = _zoned_paving_mesh(site, record, split.zones)
	if quay.has("paving_inset"):
		var zone: Dictionary = quay.paving_inset
		var error := paving_inset_error(points, quay)
		if not error.is_empty(): return error
		var inset := ArrayMesh.new()
		_add_paving_surface(inset, site, record, MeshPaving.inset_shape(zone).points, zone,
			zone.points[0].direction_to(zone.points[1]))
		paving.set_meta(MeshPaving.INSET_SURFACE, inset)
	if quay.has("paving_ring"):
		var config: Dictionary = quay.paving_ring
		var material := paving_material(config.paving, config.paving_scale)
		material.uv1_triplanar = false
		material.uv1_world_triplanar = false
		paving.set_meta(Ring.MATERIAL_META, material)
	return ""


static func _zoned_paving_mesh(site: Site, record: Dictionary, zones: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var quay: Dictionary = record.quay
	var split: Dictionary = quay.paving_split
	var line: Dictionary = quay.get("line", {})
	var axis := Vector2.RIGHT
	var longest := 0.0
	for i in record.points.size():
		var edge: Vector2 = record.points[(i + 1) % record.points.size()] - record.points[i]
		if edge.length_squared() <= longest + 0.001: continue
		longest = edge.length_squared()
		axis = edge.normalized()
	var course := Site.Math.road_curve(Site.Math.platform_line(line.points, line)) if not line.is_empty() else null
	for i in zones.size():
		var polygon: PackedVector2Array = zones[i]
		var direction := axis
		if course != null: direction = Site.Math.road_frame(course, course.get_closest_offset(bounds(polygon).get_center())).y
		_add_paving_surface(mesh, site, record, polygon, split.zones[i], direction)
	return mesh


static func _add_paving_surface(mesh: ArrayMesh, site: Site, record: Dictionary,
		polygon: PackedVector2Array, settings: Dictionary, direction: Vector2) -> void:
	var material := paving_material(settings.paving, settings.paving_scale)
	material.uv1_triplanar = false
	material.uv1_world_triplanar = false
	var center := bounds(polygon).get_center()
	var turn := -deg_to_rad(float(settings.paving_angle_deg))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for index in Geometry2D.triangulate_polygon(polygon):
		var vertex := polygon[index]
		var at := vertex + site.origin
		var delta: Vector2 = vertex - center
		surface.set_uv(Vector2(delta.dot(direction), -delta.dot(direction.orthogonal())).rotated(turn))
		surface.add_vertex(site.props.to_local(Vector3(at.x, float(record.height) + QUAY_LIFT, at.y)))
	surface.generate_normals()
	surface.commit(mesh)


static func edge_at(points: PackedVector2Array, at: Vector2) -> Dictionary:
	var best := {"index": -1, "point": at, "distance": INF}
	for index in points.size():
		var nearest := Geometry2D.get_closest_point_to_segment(at, points[index], points[(index + 1) % points.size()])
		var distance := at.distance_to(nearest)
		if distance < best.distance: best = {"index": index, "point": nearest, "distance": distance}
	return best


static func _weight(point: Vector2, level: Dictionary, spacing: float) -> float:
	var rect: Rect2 = level.rect
	var points: PackedVector2Array = level.points
	if points.is_empty():
		return 1.0 - clampf(point.distance_to(point.clamp(rect.position, rect.end)) / BLEND, 0.0, 1.0)
	if Geometry2D.is_point_in_polygon(point, points): return 1.0
	var edge := edge_at(points, point)
	var run := maxf(spacing, 0.5) if edge.index in level.walls else BLEND
	return 1.0 - clampf(float(edge.distance) / run, 0.0, 1.0)


static func stair_connections(anchors: PackedVector2Array, old: Dictionary, current: Dictionary) -> PackedVector2Array:
	if old.has("quay"): return move_quay_ends(anchors, old, current)
	var points: PackedVector2Array = old.get("points", PackedVector2Array())
	if points.is_empty(): return stair_anchors(anchors, old.rect, current.rect)
	var target: PackedVector2Array = current.points
	var updated := anchors.duplicate()
	for i in updated.size():
		var edge := edge_at(points, updated[i])
		if edge.distance > 0.10: continue
		var index: int = edge.index
		var next := (index + 1) % points.size()
		var anchor: Vector2 = edge.point
		var nearest := Geometry2D.get_closest_point_to_segment(anchor, target[index], target[next])
		if nearest.is_equal_approx(anchor): continue
		var fraction := points[index].distance_to(anchor) / points[index].distance_to(points[next])
		updated[i] += target[index].lerp(target[next], fraction) - anchor
	return updated


static func build_walls(site: Site, level: Dictionary) -> String:
	var record: Dictionary = level.node.get_meta(TAG)
	var points: PackedVector2Array = record.points
	var quay: Dictionary = record.get("quay", {})
	var edges: Array = range(points.size()) if not quay.is_empty() else Array(record.walls)
	var side := -1.0 if Geometry2D.is_polygon_clockwise(points) else 1.0
	for index: int in edges:
		var first := points[index]
		var last := points[(index + 1) % points.size()]
		var axis := first.direction_to(last)
		var length := first.distance_to(last)
		var gaps: Array[Vector2] = []
		for stair: Dictionary in level.stairs:
			if stair.edge != index: continue
			var center := (Vector2(stair.at) - first).dot(axis)
			var half := float(stair.width) / (2.0 * maxf(0.1, absf(axis.cross(stair.axis)))) + 0.13
			gaps.append(Vector2(maxf(0, center - half), minf(length, center + half)))
		var rail_gaps := gaps.duplicate()
		for gate: Dictionary in quay.get("gates", []):
			if gate.edge != index: continue
			var center := float(gate.along) * length
			var half := float(gate.width) * 0.5
			var opening := Vector2(maxf(0.0, center - half), minf(length, center + half))
			rail_gaps.append(opening)
		var wall_gaps: Array[Vector2] = []
		if quay.is_empty(): wall_gaps = gaps
		var outside := axis.orthogonal() * side
		if not quay.is_empty() and Geometry2D.is_point_in_polygon(first.lerp(last, 0.5) + outside * 0.04, points):
			outside = -outside
		for run in _wall_segments(length, wall_gaps):
			var error := _build_wall_run(site, level.node, first + axis * run.x, first + axis * run.y,
				outside, record.height, quay)
			if not error.is_empty(): return error
		var rail_style: int = quay.get("rail", -1)
		if rail_style < 0 or index not in record.walls: continue
		for run in _wall_segments(length, rail_gaps):
			var a := first + axis * run.x + site.origin
			var b := first + axis * run.y + site.origin
			var height := float(record.height) + QUAY_LIFT
			var start := site.props.to_local(Vector3(a.x, height, a.y))
			var end := site.props.to_local(Vector3(b.x, height, b.y))
			var railing := Site.Plot.make_railing(start, end, _paved_rail_y(start.y), 1.0, rail_style,
				0.1 if quay.has("line") else 0.5)
			if railing != null: level.node.add_child(railing, true)
	return ""


static func _paved_rail_y(paving_y: float) -> float:
	return paving_y - Site.Plot.BALCONY_TOP - RAIL_SEAT_OVERLAP


static func refresh_saved_contacts(props: Node3D) -> void:
	for node in props.get_children():
		if node.has_meta(Site.Rooms.SHELL_META): Site.close_house_plinth_joint(node)
		var record: Variant = node.get_meta(TAG, {})
		if record is Dictionary and record.has("quay"): _seat_saved_quay_railings(node, record)


static func _seat_saved_quay_railings(level: Node3D, record: Dictionary) -> void:
	var paving_y := float(record.height) + QUAY_LIFT
	for part in level.get_children():
		if part is Node3D and part.has_node("Railing/RailingShape") and is_equal_approx(part.global_position.y, paving_y):
			part.global_position.y = _paved_rail_y(paving_y)


static func _wall_segments(length: float, openings: Array[Vector2]) -> PackedVector2Array:
	var gaps := openings.duplicate()
	gaps.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	gaps.append(Vector2.ONE * length)
	var runs := PackedVector2Array()
	var cursor := 0.0
	for gap in gaps:
		if gap.x - cursor >= 0.20: runs.append(Vector2(cursor, gap.x))
		cursor = maxf(cursor, gap.y)
	return runs


static func _build_wall_run(site: Site, parent: Node3D, first: Vector2, last: Vector2, outside: Vector2, height: float, quay: Dictionary) -> String:
	var width := QUAY_MASONRY_WIDTH
	var count := ceili(first.distance_to(last) / minf(0.5, site.terrain.vertex_spacing))
	var edge := PackedVector3Array()
	var bottoms := PackedFloat32Array()
	for i in count + 1:
		var point := first.lerp(last, float(i) / count)
		var side := site.sample(point + outside * (site.terrain.vertex_spacing + width * 0.5))
		if not side.get("solid", false): return "Вдоль кладки нужна опора Terrain3D."
		var low: float = side.position.y
		var center := point
		if not quay.is_empty():
			center -= outside * width * 0.5
			for probe in [point, center, point - outside * width]:
				var hit := site.sample(probe)
				if hit.get("solid", false): low = minf(low, hit.position.y)
		var at := center + site.origin
		var top := site.props.to_local(Vector3(at.x, height, at.y))
		top.y = maxf(top.y, low) + 0.045 if quay.is_empty() else top.y + QUAY_LIFT - 0.008
		edge.append(top)
		bottoms.append(minf(top.y, low) - (0.10 if quay.is_empty() else site.terrain.vertex_spacing))
	var wall := Node3D.new()
	wall.name = "ПодпорнаяКладка"
	parent.add_child(wall, true)
	site._append_retaining_wall(wall, {"edge": edge, "bottoms": bottoms, "width": width,
		"finish": quay.get("masonry", 2)})
	return ""


static func move_anchor(point: Vector2, from: Rect2, to: Rect2) -> Vector2:
	var on_rect := point.clamp(from.position, from.end)
	return to.position + (on_rect - from.position) / from.size * to.size + (point - on_rect)


static func wall_follows(points: PackedVector2Array, rect: Rect2, spacing: float) -> bool:
	var axis := points[0].direction_to(points[-1])
	var middle := (points[0] + points[-1]) * 0.5
	if not rect.grow(BLEND).has_point(middle): return false
	var tolerance := spacing * 0.5 + BLEND
	var x := minf(absf(middle.x - rect.position.x), absf(middle.x - rect.end.x))
	var z := minf(absf(middle.y - rect.position.y), absf(middle.y - rect.end.y))
	return (absf(axis.x) > 0.98 and z <= tolerance and middle.x >= rect.position.x and middle.x <= rect.end.x) \
		or (absf(axis.y) > 0.98 and x <= tolerance and middle.y >= rect.position.y and middle.y <= rect.end.y)



static func stair_anchors(points: PackedVector2Array, from: Rect2, to: Rect2) -> PackedVector2Array:
	var result := points.duplicate()
	for i in result.size():
		if from.grow(0.1).has_point(result[i]): result[i] = move_anchor(result[i], from, to)
	return result


static func _grade_stair_lane(site: Site, first: Vector2, last: Vector2, level: Dictionary,
		width: float, cells: Dictionary, stairs: Array[Dictionary]) -> void:
	if contains(level, first, 0.1):
		var swap := first
		first = last
		last = swap
	if contains(level, first, 0.1) or not contains(level, last, 0.1): return
	var rim := edge_at(outline(level.rect, level.get("points", PackedVector2Array())), last)
	if rim.distance > 0.10: return
	var high: float = level.height
	var low := site.dry(first)
	var local_high := site.props.to_local(Vector3(site.props.global_position.x, high, site.props.global_position.z)).y
	if not low.is_finite() or local_high <= low.y: return
	var spacing := site.terrain.vertex_spacing
	var length := first.distance_to(last)
	if length < spacing: return
	var axis := first.direction_to(last)
	stairs.append({"edge": rim.index, "at": last, "axis": axis, "width": width})
	if level.has("quay") and not level.quay.grade_ground: return
	var half := width * 0.5 + spacing
	var bounds := Rect2(first + site.origin, Vector2.ZERO).expand(last + site.origin).grow(half)
	var start := Vector2i((bounds.position / spacing).ceil())
	var end := Vector2i((bounds.end / spacing).floor())
	var foot := site.props.to_global(low).y
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var cell := Vector2i(x, z)
			var point := Vector2(cell) * spacing - site.origin
			var delta := point - first
			var along := axis.dot(delta)
			if along < -spacing or along >= length or absf(axis.cross(delta)) > half: continue
			var ceiling := lerpf(foot, high, clampf(along / length, 0.0, 1.0))
			var limits: Vector2 = cells.get(cell, Vector2(-INF, INF))
			# Flatten the foot of a coastal stair so every tread starts from firm, dry ground.
			if level.has("quay") and along <= spacing:
				limits.x = foot
			cells[cell] = Vector2(limits.x, minf(limits.y, ceiling))
