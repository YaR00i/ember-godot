@tool
extends RefCounted
## Finish the existing terrain-following road strips without changing their collision.

const Math = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const Ring = preload("res://scripts/ember_paving_ring.gd")
const MeshPaving = preload("res://scripts/ember_paving_mesh.gd")
const INSET_CURBS := &"EmberPavingInsetCurbs"
const RING_CURBS := &"EmberPavingRingCurbs"
const HOUSE_PAVING_BASE := &"_ember_house_paving_base"
const HOUSE_PAVING_MAX_LIFT := 0.12
const UV_ROWS := &"_ember_road_uv_rows"
const UV_SECTIONS := &"_ember_paving_sections"
const UV_REVISION := 5
const BANK_PAVING_SOURCE := &"_ember_canal_road_source"
const PLATFORM_UV := &"_ember_platform_paving_uv"
const PLATFORM_UV_REVISION := 3
const PLATFORM_ROUND_SEAMS := &"_ember_platform_round_seams"
const SEAM_TURN := PI * 20.0 / 180.0
const ROAD := &"_ember_construction_road"
const CURBS := &"EmberRoadCurbs"
const SEAMS := &"EmberRoadSetts"
const MORTAR_GAP := 0.024
const CORNER_JOINT := 0.006
const SETT_WIDTH := 0.21
const SETT_LENGTH := 0.29
const SEAM_END_MARGIN := 0.16
const CURB_PROFILES := {
	"limestone": {"width": 0.15, "length": 0.49, "lift": 0.052,
		"colors": [Color("9b9385"), Color("a39a89"), Color("918979"), Color("aaa294")]},
	"granite": {"width": 0.19, "length": 0.35, "lift": 0.068,
		"colors": [Color("777c80"), Color("83898b"), Color("6f7579"), Color("899092")]},
}
const COLORS := [Color("9b9385"), Color("a39a89"), Color("918979"), Color("aaa294")]


static func rebuild(props: Node3D, regions: Array) -> void:
	var roads := {}
	for region: Dictionary in regions:
		if region.kind == "road" and region.get("enabled", true):
			roads[region.id] = region
	var strips: Array[Dictionary] = []
	var approaches: Array[Dictionary] = []
	var house_paving: Array[MeshInstance3D] = []
	var platforms: Array[Dictionary] = []
	var openings: Array[Dictionary] = []
	var bank_streets := {}
	for canal in props.get_children():
		var bank := canal.get_node_or_null("Берега")
		if bank == null or not bank.has_method("outer_street_side") or not bank.street_paving or bank.bank_style != 1: continue
		for id: String in roads:
			if bank.owns_street(id): bank_streets[id] = bank
	var map := props.get_parent()
	var origin: Vector2 = map.get_meta(&"_ember_construction_origin", Vector2.ZERO) if map != null else Vector2.ZERO
	for node in props.get_children():
		var level: Variant = node.get_meta(Plan.LEVEL_META, {})
		if level is Dictionary and level.has("rect"):
			platforms.append(_platform(props, level, origin, node))
		var road := node as MeshInstance3D
		var id: String = node.get_meta(ROAD, "")
		if road != null and roads.has(id):
			var strip := _strip(road, road.transform)
			if strip.is_empty(): continue
			strip.closed = roads[id].get("closed_loop", false)
			strip.vertical = roads[id].has("road_lift_m") or roads[id].get("road_structure", {}).get("span", false)
			strip.miters = _miters(strip, roads[id], origin)
			strip.bank = bank_streets.get(id)
			strip.bends = _bend_rows(strip, roads[id], origin) if strip.bank == null else PackedInt32Array()
			strip.join = roads[id].get("road_join", roads[id].get("road_end_join", {}))
			strip.finish_join = roads[id].get("road_finish_join", {})
			strip.platform_entry = roads[id].get("road_structure", {}).get("quay_entry", {})
			if strip.closed and roads[id].has("ring_curb_offset_m"):
				strip.ring_curb_offset_m = float(roads[id].ring_curb_offset_m)
			strip.curb = CURB_PROFILES.get(roads[id].get("curb_style", default_curb_style(road)), {})
			if strip.bank != null: strip.curb_sides = [strip.bank.outer_street_side(strip)]
			strips.append(strip)
			openings.append(strip)
		var apron := node.get_node_or_null("КаменнаяОтмостка")
		if apron != null:
			if apron.has_node("Бордюр") and not apron.has_node("Бордюры"):
				load("res://addons/ember_import/ember_house_apron.gd").refresh_legacy_curbs(
					apron, node.get_node_or_null("Подход"))
			for slab in apron.get_children():
				var surface := slab.get_node_or_null("Surface") as MeshInstance3D
				# Restore aprons baked before they became independent paving zones.
				if surface != null and surface.mesh != null and surface.mesh.has_meta(HOUSE_PAVING_BASE):
					surface.mesh = surface.mesh.get_meta(HOUSE_PAVING_BASE)
		var approach := node.get_node_or_null("Подход/Дорожка") as MeshInstance3D
		if approach == null: continue
		house_paving.append(approach)
		var path := _strip(approach, props.global_transform.affine_inverse() * approach.global_transform)
		if path.is_empty(): continue
		path.miters = {}
		path.closed = false
		path.apron = _apron_surfaces(props, apron)
		approaches.append(path)
		openings.append(path)
	# Canal approaches can be baked meshes rather than indexed road strips.
	# Their real footprint still opens the curb on each adjoining street.
	for canal in props.get_children():
		var banks := canal.get_node_or_null("Берега")
		if banks == null or not banks.has_method("bridge_approaches"): continue
		banks.refresh_stone_bridge()
		for approach: MeshInstance3D in banks.bridge_approaches():
			var pose := props.global_transform.affine_inverse() * approach.global_transform
			var points := PackedVector2Array()
			for vertex in approach.mesh.get_faces(): points.append(_xz(pose * vertex))
			var outline := Geometry2D.convex_hull(points)
			if outline.size() < 4: continue
			outline.resize(outline.size() - 1)
			openings.append(_footprint(approach, outline))
	for node in props.find_children("*", "StaticBody3D", true, false):
		if not node.has_meta(&"_ember_bridge_axes"): continue
		var outline: PackedVector2Array = node.get_meta(&"_ember_bridge_outline", PackedVector2Array())
		if not outline.is_empty():
			var points := PackedVector2Array()
			for point in outline:
				points.append(_xz(props.to_local(Vector3(point.x + origin.x, props.global_position.y, point.y + origin.y))))
			var bridge := _footprint(node, points)
			var links: Array = node.get_meta(&"_ember_construction_bridge_links", [])
			var last := int(float(points.size()) / 2) - 1
			if links.size() == 2:
				bridge.entries = []
				for index in 2:
					if not links[index].has("fraction"): continue
					var row := 0 if index == 0 else last
					bridge.entries.append({"road": links[index].road,
						"seam": PackedVector2Array([points[row], points[-1 - row]])})
			openings.append(bridge)
			continue
		var deck := node.get_node_or_null("DeckShape") as CollisionShape3D
		if deck == null or deck.disabled or not deck.shape is BoxShape3D: continue
		var pose := props.global_transform.affine_inverse() * deck.global_transform
		var half: Vector3 = deck.shape.size * 0.5
		var corners := PackedVector2Array()
		for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
			corners.append(_xz(pose * Vector3(corner.x * half.x, 0.0, corner.y * half.z)))
		openings.append(_footprint(node, corners))
	for path in approaches:
		path.host = _approach_host(path, strips)
		path.curb = path.host.get("curb", {})
	var junctions := _street_junctions(strips)
	for strip in strips:
		var road: MeshInstance3D = strip.node
		_add_finish(road, CURBS, _curbs(strip, openings) if not strip.curb.is_empty() else null)
		var native_finish := uses_street_finish(road)
		if native_finish: _map_pavement(strip)
		_add_finish(road, SEAMS, _setts(strip, junctions, platforms, native_finish))
	for pad in platforms:
		var paving := pad.node.get_node_or_null("Мощение") as MeshInstance3D
		if paving != null:
			_map_platform_paving(paving, pad, origin)
			_add_finish(paving, CURBS, _platform_curbs(pad))
			_add_finish(paving, SEAMS, _platform_bends(props, pad, origin, paving))
			_finish_paving_inset(paving, pad)
			_finish_paving_ring(paving, pad, origin)
	for path in approaches:
		_finish_approach(path, openings)
	for piece in house_paving:
		_fit_house_paving(piece, props, platforms)
	for canal in props.get_children():
		var banks := canal.get_node_or_null("Берега")
		if banks == null or not banks.has_method("promenade_seams"): continue
		var streets := strips.filter(func(strip: Dictionary): return strip.bank == banks)
		banks.promenade_seams(streets)
		load("res://scripts/ember_canal_outlet_finish.gd").rebuild(banks, regions, streets)


static func default_curb_style(road: MeshInstance3D) -> String:
	return Plan.CURB_DEFAULT if uses_street_finish(road) else "none"


static func uses_street_finish(road: MeshInstance3D) -> bool:
	return road.material_override == null and road.get_surface_override_material(0) == null


static func _add_finish(road: Node3D, part: StringName, mesh: ArrayMesh, saved := false) -> void:
	var old := road.get_node_or_null(NodePath(part))
	if old != null: old.free()
	if mesh == null: return
	var visual := MeshInstance3D.new()
	visual.name = part
	visual.mesh = mesh
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.vertex_color_is_srgb = true
	stone.roughness = 0.92
	visual.material_override = stone
	road.add_child(visual, false, Node.INTERNAL_MODE_DISABLED if saved else Node.INTERNAL_MODE_BACK)


static func _strip(node: MeshInstance3D, pose: Transform3D) -> Dictionary:
	var source := node.mesh.get_meta(BANK_PAVING_SOURCE, node.mesh) as ArrayMesh if node.mesh != null else null
	if source == null or source.get_surface_count() != 1: return {}
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if not indices is PackedInt32Array or indices.size() < 6 or indices[0] != 0: return {}
	# Native surface roads save an indexed grid, ordered by cross-section.
	var stride: int = indices[1]
	if stride < 3 or indices[2] != stride + 1: return {}
	var rows := int(source.get_meta(UV_ROWS, vertices.size() / float(stride)))
	if rows < 2 or rows * stride > vertices.size() or indices.size() != (rows - 1) * (stride - 1) * 6: return {}
	vertices = vertices.slice(0, rows * stride)
	var outline := PackedVector2Array()
	var right := PackedVector2Array()
	for row in rows:
		outline.append(_xz(pose * vertices[row * stride]))
		right.append(_xz(pose * vertices[(row + 1) * stride - 1]))
	right.reverse()
	outline.append_array(right)
	var centers := PackedVector3Array()
	for row in rows: centers.append(vertices[row * stride].lerp(vertices[(row + 1) * stride - 1], 0.5))
	var strip := _footprint(node, outline)
	strip.merge({"vertices": vertices, "arrays": arrays, "stride": stride, "rows": rows, "pose": pose, "centers": centers, "source": source})
	return strip


static func _footprint(node: Node, outline: PackedVector2Array) -> Dictionary:
	var bounds := Rect2(outline[0], Vector2.ZERO)
	var edge_bounds: Array[Rect2] = []
	for i in outline.size():
		var point := outline[i]
		bounds = bounds.expand(point)
		edge_bounds.append(Rect2(point,Vector2.ZERO).expand(outline[(i+1)%outline.size()]).grow(0.001))
	return {"node": node, "outline": outline, "bounds": bounds.grow(0.01),
		"edge_bounds": edge_bounds, "clockwise": Geometry2D.is_polygon_clockwise(outline)}


static func _miters(strip: Dictionary, region: Dictionary, origin: Vector2, corner_paving := {}) -> Dictionary:
	if not region.has("corner_radii_m"): return {}
	var node: MeshInstance3D = strip.node
	var centers := PackedVector2Array()
	for center: Vector3 in strip.centers: centers.append(_xz(node.to_global(center)))
	var points: PackedVector2Array = region.points_m
	var miters := {}
	for index in range(1, points.size() - 1):
		if region.corner_radii_m[index] != 0.0 or corner_paving.get(index) == "continuous": continue
		var point := points[index] + origin
		var limits := Math.road_corner_limits(region, index)
		if limits.is_empty(): continue
		var row := 0
		for sample in centers.size():
			if centers[sample].distance_squared_to(point) < centers[row].distance_squared_to(point):
				row = sample
		if row == 0 or row == centers.size() - 1 or centers[row].distance_squared_to(point) > 0.0025:
			continue
		var incoming := points[index - 1].direction_to(points[index])
		var outgoing := points[index].direction_to(points[index + 1])
		if absf(incoming.angle_to(outgoing)) < SEAM_TURN: continue
		miters[row] = {"incoming": incoming, "outgoing": outgoing, "reach": limits.miter}
	return miters


static func _map_pavement(strip: Dictionary) -> void:
	var road: MeshInstance3D = strip.node
	var bank: Node3D = strip.get("bank")
	var source: ArrayMesh = strip.source
	var material := source.surface_get_material(0) as StandardMaterial3D
	if material == null or material.albedo_texture == null: return
	if bank != null:
		bank.map_road_paving(road, source, material)
		return
	if road.mesh != source: road.mesh = source
	if road.mesh.get_meta(UV_SECTIONS, 0) == UV_REVISION and not road.mesh.has_meta(&"_ember_bank_paving_frame"): return
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	var centers: PackedVector3Array = strip.centers
	var stations := PackedFloat32Array([0.0])
	for row in range(1, strip.rows):
		stations.append(stations[-1] + centers[row - 1].distance_to(centers[row]))
	var total := stations[-1] * material.uv1_scale.y
	var fit := maxf(1.0, roundf(total)) / total if strip.closed and total > 0.0 else 1.0
	var use_fields: bool = not strip.closed
	var cuts := PackedInt32Array()
	if use_fields:
		cuts = PackedInt32Array(strip.miters.keys())
		for row: int in strip.get("bends", PackedInt32Array()):
			if not cuts.has(row): cuts.append(row)
		cuts.sort()

	var basis := road.global_basis
	var fields: Array[Transform3D] = []
	if use_fields:
		var limits := PackedInt32Array([0])
		limits.append_array(cuts)
		limits.append(strip.rows - 1)
		for i in range(1, limits.size()):
			var first := limits[i - 1]
			var last := limits[i]
			var mid := int(float((first + last)) / 2)
			var along := (basis * (centers[mini(last, mid + 1)] - centers[maxi(first, mid - 1)])).normalized()
			var across := along.cross(Vector3.UP).normalized()
			fields.append(Transform3D(Basis(along, Vector3.UP, across), centers[first]))
	var uvs := PackedVector2Array()
	var field := 0
	for row in strip.rows:
		if use_fields:
			for column in stride:
				uvs.append(_field_uv(basis, fields[field], vertices[row * stride + column]))
			if field < cuts.size() and cuts[field] == row: field += 1
		else:
			var width := _xz(vertices[row * stride]).distance_to(_xz(vertices[(row + 1) * stride - 1]))
			for column in stride:
				uvs.append(Vector2(width * (float(column) / (stride - 1) - 0.5), stations[row] * fit))

	var arrays: Array = strip.arrays
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX].duplicate()
	if road.mesh.has_meta(UV_ROWS):
		normals.resize(vertices.size())
		if not tangents.is_empty(): tangents.resize(vertices.size() * 4)
		for row in range(strip.rows - 1):
			for column in range(stride - 1):
				var a := row * stride + column
				var offset := (row * (stride - 1) + column) * 6
				var quad := [a, a + stride, a + stride + 1, a, a + stride + 1, a + 1]
				for i in 6: indices[offset + i] = quad[i]
	for section in cuts.size():
		var row := cuts[section]
		var start := row * stride
		var split := vertices.size()
		for column in stride:
			var i := start + column
			vertices.append(vertices[i])
			normals.append(normals[i])
			if not tangents.is_empty(): tangents.append_array(tangents.slice(i * 4, i * 4 + 4))
			uvs.append(_field_uv(basis, fields[section + 1], vertices[i]))
		var first := row * (stride - 1) * 6
		for i in range(first, first + (stride - 1) * 6):
			if indices[i] >= start and indices[i] < start + stride: indices[i] = split + indices[i] - start
	var turn: float = strip.get("paving_angle", 0.0)
	if not is_zero_approx(turn):
		for i in uvs.size(): uvs[i] = uvs[i].rotated(-turn)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty(): arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mapped := material.duplicate() as StandardMaterial3D
	mapped.uv1_triplanar = false
	mapped.uv1_world_triplanar = false
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mesh.get_surface_count() == 0: return
	mesh.surface_set_material(0, mapped)
	mesh.set_meta(UV_ROWS, strip.rows)
	mesh.set_meta(UV_SECTIONS, UV_REVISION)
	road.mesh = mesh


static func paving_turn(previous: Vector2, corner: Vector2, next: Vector2) -> bool:
	return absf(previous.direction_to(corner).angle_to(corner.direction_to(next))) >= SEAM_TURN


static func _field_uv(basis: Basis, field: Transform3D, vertex: Vector3) -> Vector2:
	var offset := basis * (vertex - field.origin)
	return Vector2(offset.dot(field.basis.x), offset.dot(field.basis.z))


static func _bend_rows(strip: Dictionary, region: Dictionary, origin: Vector2) -> PackedInt32Array:
	var result := PackedInt32Array()
	if strip.closed: return result
	var points: PackedVector2Array = region.points_m
	var radii := Math.road_radii(region)
	var centers := PackedVector2Array()
	for center: Vector3 in strip.centers: centers.append(_xz(strip.node.to_global(center)))
	for i in range(1, points.size() - 1):
		if radii[i] == 0.0: continue
		if not paving_turn(points[i - 1], points[i], points[i + 1]): continue
		var target := points[i] + origin
		var row := 0
		for sample in centers.size():
			if centers[sample].distance_squared_to(target) < centers[row].distance_squared_to(target): row = sample
		if row > 2 and row < centers.size() - 3 and not strip.miters.has(row) and not result.has(row): result.append(row)
	result.sort()
	return result


static func _curbs(strip: Dictionary, openings: Array[Dictionary]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	var count := 0
	var profile: Dictionary = strip.curb
	var curb_width: float = profile.width
	var entry_roads := openings.filter(func(road: Dictionary) -> bool: return _ring_entry(strip, road))
	var curb_offset: float = strip.get("ring_curb_offset_m", 0.0)
	var curb_openings := openings.filter(func(road: Dictionary) -> bool: return not _ring_entry(strip, road)) \
		if not entry_roads.is_empty() else openings
	for side in strip.get("curb_sides", [0, stride - 1]):
		var outer := PackedVector3Array()
		var inner := PackedVector3Array()
		var stations := PackedFloat32Array([0.0])
		for row in strip.rows:
			var edge := vertices[row * stride + side]
			var across := vertices[row * stride + stride - 1 - side] - edge
			var width := _xz(across).length()
			if strip.miters.has(row):
				width = absf(_xz(strip.node.global_basis * across).dot(strip.miters[row].incoming.orthogonal()))
			if row > 0: stations.append(stations[-1] + outer[-1].distance_to(edge))
			outer.append(edge)
			inner.append(edge + across * minf(0.5, curb_width / maxf(0.01, width)))
		var cuts := _openings_on_edge(strip, outer, stations, curb_openings)
		var entry_cuts := _openings_on_edge(strip, outer, stations, entry_roads) if not is_zero_approx(curb_offset) else {}
		# At zero offset the ring keeps its original block rhythm across the mouth.
		for cut in entry_cuts: cuts[cut] = _xz(_edge_point(stations, inner, cut))
		for row: int in strip.miters:
			if not cuts.has(stations[row]): cuts[stations[row]] = _xz(inner[row])
		var breaks := PackedFloat64Array([0.0, stations[-1]])
		var bridge_gaps := _bridge_curb_gaps(strip, outer, stations, openings)
		for gap in bridge_gaps:
			breaks.append(gap.x)
			breaks.append(gap.y)
		for cut in cuts: breaks.append(cut)
		breaks.sort()
		for run in range(1, breaks.size()):
			var offset := breaks[run - 1]
			var end := breaks[run]
			var length := end - offset
			var midpoint := (offset + end) * 0.5
			var middle := _edge_point(stations, outer, midpoint)
			if length <= MORTAR_GAP or bridge_gaps.any(func(gap: Vector2) -> bool: return midpoint > gap.x and midpoint < gap.y) \
					or _covered(strip, middle, curb_openings):
				continue
			var shift := not entry_cuts.is_empty() and _covered(strip, middle, entry_roads)
			var blocks := maxi(1, roundi(length / float(profile.length)))
			var pitch := length / blocks
			for index in blocks:
				var starts_corner := index == 0 and _has_curb_miter(cuts, offset)
				var ends_corner := index == blocks - 1 and _has_curb_miter(cuts, end)
				var a := offset + index * pitch + (CORNER_JOINT if starts_corner else MORTAR_GAP * 0.5)
				var b := offset + (index + 1) * pitch - (CORNER_JOINT if ends_corner else MORTAR_GAP * 0.5)
				var first := _curb_section(stations, outer, inner, a, offset, cuts if starts_corner else {})
				var last := _curb_section(stations, outer, inner, b, end, cuts if ends_corner else {})
				if shift:
					first = _shift_ring_curb(first, a, stations[-1], entry_cuts, curb_offset)
					last = _shift_ring_curb(last, b, stations[-1], entry_cuts, curb_offset)
				_block(tool, PackedVector3Array([first[0], last[0], last[1], first[1]]),
					profile.colors[(index * 7 + int(side)) % profile.colors.size()], profile.lift, starts_corner, ends_corner)
				count += 1
	if count == 0: return null
	tool.generate_normals()
	return tool.commit()


static func _bridge_curb_gaps(strip: Dictionary, edge: PackedVector3Array,
		stations: PackedFloat32Array, openings: Array[Dictionary]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var road: String = strip.node.get_meta(ROAD, "")
	if road.is_empty(): return result
	for bridge in openings:
		for entry in bridge.get("entries", []):
			if entry.road != road: continue
			var ends := PackedFloat32Array()
			for point: Vector2 in entry.seam:
				var segment := 1
				var distance := INF
				for index in range(1, edge.size()):
					var a := _xz(strip.pose * edge[index - 1])
					var b := _xz(strip.pose * edge[index])
					var near := Geometry2D.get_closest_point_to_segment(point, a, b)
					var gap := near.distance_squared_to(point)
					if gap >= distance: continue
					distance = gap
					segment = index
				if distance > 0.15 * 0.15: break
				var start := _xz(strip.pose * edge[segment - 1])
				var finish := _xz(strip.pose * edge[segment])
				var closest := Geometry2D.get_closest_point_to_segment(point, start, finish)
				var t := start.distance_to(closest) / maxf(start.distance_to(finish), 0.00001)
				ends.append(lerpf(stations[segment - 1], stations[segment], t))
			if ends.size() == 2:
				result.append(Vector2(minf(ends[0], ends[1]), maxf(ends[0], ends[1])))
	return result


static func _edge_point(stations: PackedFloat32Array, edge: PackedVector3Array, at: float) -> Vector3:
	var index := clampi(stations.bsearch(at), 1, stations.size() - 1)
	return edge[index - 1].lerp(edge[index], inverse_lerp(stations[index - 1], stations[index], at))


static func _ring_entry(ring: Dictionary, approach: Dictionary) -> bool:
	if not ring.has("ring_curb_offset_m") or ring.curb.is_empty() or not approach.has("join"): return false
	var host: String = ring.node.get_meta(ROAD, "")
	var road: String = approach.node.get_meta(ROAD, "")
	return not host.is_empty() and not road.is_empty() and host != road and (
		ring.join.get("host", "") == road or approach.join.get("host", "") == host
		or approach.finish_join.get("host", "") == host)


static func _shift_ring_curb(section: PackedVector3Array, at: float, length: float,
		mouth_edges: Dictionary, offset: float) -> PackedVector3Array:
	var distance := length
	for edge: float in mouth_edges:
		var delta := absf(edge - at)
		distance = minf(distance, minf(delta, length - delta))
	var across := _xz(section[1] - section[0]).normalized() * offset * smoothstep(0.0, 0.6, distance)
	var movement := Vector3(across.x, 0.0, across.y)
	return PackedVector3Array([section[0] + movement, section[1] + movement])


static func _has_curb_miter(cuts: Dictionary, at: float) -> bool:
	return Vector2(cuts.get(at, Vector2.INF)).is_finite()


static func _curb_section(stations: PackedFloat32Array, outer: PackedVector3Array,
		inner: PackedVector3Array, at: float, boundary: float, cuts: Dictionary) -> PackedVector3Array:
	var edge := _edge_point(stations, outer, at)
	var inset := _edge_point(stations, inner, at)
	if cuts.has(boundary) and Vector2(cuts[boundary]).is_finite():
		var cut: Vector2 = cuts[boundary]
		var base := _edge_point(stations, outer, boundary)
		inset.x = cut.x + edge.x - base.x
		inset.z = cut.y + edge.z - base.z
	return PackedVector3Array([edge, inset])


static func _openings_on_edge(strip: Dictionary, edge: PackedVector3Array, stations: PackedFloat32Array,
		openings: Array[Dictionary]) -> Dictionary:
	var pose: Transform3D = strip.pose
	var cuts := {}
	for gap in openings:
		if gap.node == strip.node or not strip.bounds.intersects(gap.bounds): continue
		var bounds: Rect2 = gap.bounds
		var outline: PackedVector2Array = gap.outline
		for index in range(1, edge.size()):
			var a := _xz(pose * edge[index - 1])
			var b := _xz(pose * edge[index])
			var edge_bounds := Rect2(a,Vector2.ZERO).expand(b).grow(0.001)
			if a.is_equal_approx(b) or not bounds.intersects(edge_bounds): continue
			var direction := a.direction_to(b)
			for j in outline.size():
				# The first and last rows of a ring coincide. Its radial caps are internal.
				if gap.get("closed", false) and j in [gap.rows - 1, outline.size() - 1]: continue
				if not edge_bounds.intersects(gap.edge_bounds[j]): continue
				var c := outline[j]
				var d := outline[(j + 1) % outline.size()]
				var hit: Variant = Geometry2D.segment_intersects_segment(a,b,c,d)
				if hit == null: continue
				var fraction := a.distance_to(hit) / a.distance_to(b)
				if not _same_road_level(strip, gap, edge[index - 1].lerp(edge[index], fraction)): continue
				var station := float(lerpf(stations[index - 1], stations[index], fraction))
				# The two inset lines meet inside the roadway at the same corner.
				var other := c.direction_to(d)
				var across := _xz(pose * strip.centers[index]) - b
				var inward := Vector2(-direction.y,direction.x) * signf(direction.cross(across))
				var target := Vector2(-other.y,other.x) * (-1.0 if gap.clockwise else 1.0)
				if not cuts.has(station): cuts[station] = Vector2.INF
				var other_curb: Dictionary = gap.get("curb", {})
				if other_curb.is_empty() or not _carries_curb(gap, j) or _ring_entry(gap, strip): continue
				var miter := _curb_miter(hit, direction, other, inward * float(strip.curb.width),
					target * float(other_curb.width))
				cuts[station] = _xz(pose.affine_inverse() * Vector3(miter.x, pose.origin.y, miter.y))
	return cuts


static func _carries_curb(strip: Dictionary, edge: int) -> bool:
	if not strip.has("rows"): return true
	if edge in [strip.rows - 1, strip.outline.size() - 1]: return false
	var side := 0 if edge < strip.rows else int(strip.stride) - 1
	return strip.get("curb_sides", [0, int(strip.stride) - 1]).has(side)


static func _curb_miter(at: Vector2, a: Vector2, b: Vector2, inset_a: Vector2, inset_b: Vector2) -> Vector2:
	var hit: Variant = Geometry2D.line_intersects_line(at + inset_a, a, at + inset_b, b)
	var offset: Vector2 = (inset_a + inset_b) * 0.5 if hit == null else Vector2(hit) - at
	return at + offset.limit_length(maxf(inset_a.length(), inset_b.length()) * 2.2)


static func _covered(strip: Dictionary, local: Vector3, openings: Array[Dictionary]) -> bool:
	var pose: Transform3D = strip.pose
	var point := _xz(pose * local)
	for gap in openings:
		if gap.node != strip.node and gap.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, gap.outline) \
				and _same_road_level(strip, gap, local):
			return true
	return false


static func _same_road_level(strip: Dictionary, other: Dictionary, point: Vector3) -> bool:
	if not other.has("vertices") or not (strip.get("vertical", false) or other.get("vertical", false)): return true
	var pose: Transform3D = other.pose
	var local: Vector3 = pose.affine_inverse() * (strip.pose * point)
	var height := _pavement_height(other, local)
	return not is_finite(height) or absf(local.y - height) < 0.28


static func _street_junctions(streets: Array[Dictionary]) -> Array[Dictionary]:
	var joints: Array[Dictionary] = []
	for strip in streets:
		if not strip.closed:
			_collect_street_joint(joints, streets, strip, strip.join, false)
			_collect_street_joint(joints, streets, strip, strip.finish_join, true)
		for ring in streets:
			if ring.closed and ring.join.get("host", "") == strip.node.get_meta(ROAD, "") and not _ring_entry(ring, strip):
				_add_street_joint(joints, strip, ring, _join_seam(strip, ring, ring.join.end == 1))
	return joints


static func _collect_street_joint(joints: Array[Dictionary], streets: Array[Dictionary], strip: Dictionary,
		link: Dictionary, reverse: bool) -> void:
	if link.is_empty(): return
	for host in streets:
		if host.node.get_meta(ROAD, "") != link.host: continue
		if _ring_entry(host, strip): return
		var cap: bool = link.has("end") or (reverse and link.fraction in [0.0, 1.0])
		var vertices: PackedVector3Array = strip.vertices
		var stride: int = strip.stride
		var line := (vertices.slice(-stride) if reverse else vertices.slice(0, stride)) if cap else _join_seam(strip, host, reverse)
		_add_street_joint(joints, strip, host, line)
		return


static func _add_street_joint(joints: Array[Dictionary], strip: Dictionary, host: Dictionary, line: PackedVector3Array) -> void:
	if line.size() < 2 or not uses_street_finish(strip.node): return
	var pose: Transform3D = strip.pose
	var ends := PackedVector3Array([pose * line[0], pose * line[-1]])
	if _seam_near_junction(strip, ends, joints): return
	joints.append({"owner": strip.node, "host": host.node, "style": host, "line": line, "ends": ends})


static func _seam_near_junction(strip: Dictionary, ends: PackedVector3Array, joints: Array[Dictionary]) -> bool:
	var axis := _xz(ends[-1] - ends[0]).normalized()
	var center := ends[0].lerp(ends[-1], 0.5)
	for joint in joints:
		if joint.owner != strip.node and joint.host != strip.node: continue
		var other: PackedVector3Array = joint.ends
		var across := _xz(other[0] - other[-1]).normalized()
		if absf(axis.dot(across)) < 0.88: continue
		var midpoint := other[0].lerp(other[-1], 0.5)
		if absf(center.y - midpoint.y) > 0.16: continue
		var projected := Geometry2D.get_closest_point_to_segment(_xz(center), _xz(other[0]), _xz(other[-1]))
		if projected.distance_squared_to(_xz(center)) <= 0.38 ** 2: return true
	return false


static func _setts(strip: Dictionary, junctions: Array[Dictionary], platforms: Array[Dictionary], native_finish: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	if not strip.closed:
		count += _platform_setts(tool, strip, platforms, 0, junctions)
		count += _platform_setts(tool, strip, platforms, 1, junctions)
	if not native_finish: return _finish_setts(tool, count)
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	var pose: Transform3D = strip.pose
	if strip.bank == null:
		var bends: PackedInt32Array = strip.get("bends", PackedInt32Array())
		for row: int in PackedInt32Array(strip.miters.keys()) + bends:
			var line := vertices.slice(row * stride, (row + 1) * stride)
			if not _seam_near_junction(strip, PackedVector3Array([pose * line[0], pose * line[-1]]), junctions):
				count += _lay_setts(tool, line, strip, {}, SETT_WIDTH * 0.5, bends.has(row))
	for joint in junctions:
		if joint.owner == strip.node: count += _lay_setts(tool, joint.line, strip, joint.style)
	return _finish_setts(tool, count)


static func _platform(props: Node3D, level: Dictionary, origin: Vector2, node: Node3D) -> Dictionary:
	var outline: PackedVector2Array = level.get("points", PackedVector2Array())
	if outline.is_empty(): outline = Math.rectangle_points(level.rect)
	var height: float = level.height + (Plan.LEVEL_PAVING_LIFT if level.has("quay") else 0.0)
	var boundary := PackedVector2Array()
	for point in outline:
		boundary.append(_xz(props.to_local(Vector3(point.x + origin.x, height, point.y + origin.y))))
	var box := Rect2(boundary[0], Vector2.ZERO)
	for point in boundary: box = box.expand(point)
	var quay: Dictionary = level.get("quay", {})
	var ring: Dictionary = quay.get("paving_ring", {})
	var ring_center: Vector2 = ring.get("center", Vector2.ZERO) + origin
	ring_center = _xz(props.to_local(Vector3(ring_center.x, height, ring_center.y)))
	var inset: Dictionary = quay.get("paving_inset", {})
	var shape := MeshPaving.inset_shape(inset)
	var inset_outline := PackedVector2Array()
	for point: Vector2 in shape.points:
		var at := point + origin
		inset_outline.append(_xz(props.to_local(Vector3(at.x, height, at.y))))
	return {"id": level.id, "outline": boundary, "bounds": box, "pose": Transform3D.IDENTITY, "node": node,
		"flat_y": props.to_local(Vector3(0, height, 0)).y, "seams": [], "gates": quay.get("gates", []),
		"plan_outline": outline, "world_height": height, "paving_angle": deg_to_rad(quay.get("paving_angle_deg", 0.0)),
		"paving_split": quay.get("paving_split", {}), "paving_ring": ring, "ring_center": ring_center,
		"paving_inset": inset, "inset_outline": inset_outline, "inset_sharp": shape.sharp,
		"curb": CURB_PROFILES.get(quay.get("curb", Plan.CURB_DEFAULT), {}), "line": quay.get("line", {})}


static func _map_platform_paving(paving: MeshInstance3D, pad: Dictionary, origin: Vector2) -> void:
	if not paving.mesh is ArrayMesh or paving.mesh.get_surface_count() != 1: return
	if int(paving.mesh.get_meta(PLATFORM_UV, 0)) == PLATFORM_UV_REVISION: return
	var material := paving.mesh.surface_get_material(0) as StandardMaterial3D
	if material == null or material.albedo_texture == null: return
	var line: Dictionary = pad.line
	var points: PackedVector2Array = line.get("points", PackedVector2Array())
	if points.size() >= 2:
		var region := Math.platform_line(points, line)
		var local_mesh := _platform_strip(paving, pad, region, origin, material)
		if local_mesh != null:
			paving.mesh = local_mesh
			var strip := _strip(paving, paving.transform)
			var corners: Dictionary = line.get("corner_paving", {})
			strip.miters = _miters(strip, region, origin, corners)
			strip.paving_angle = pad.paving_angle
			strip.closed = false
			strip.bends = _bend_rows(strip, region, origin)
			_map_pavement(strip)
			paving.mesh.set_meta(PLATFORM_UV, PLATFORM_UV_REVISION)
			var dividers: Array[PackedVector3Array] = []
			var vertices: PackedVector3Array = strip.vertices
			var stride: int = strip.stride
			for row: int in strip.bends:
				dividers.append(vertices.slice(row * stride, (row + 1) * stride))
			paving.mesh.set_meta(PLATFORM_ROUND_SEAMS, dividers)
			return
	var arrays := paving.mesh.surface_get_arrays(0)
	var outline: PackedVector2Array = pad.outline
	var axis := Vector2.RIGHT
	var longest := 0.0
	for i in outline.size():
		var side := outline[(i + 1) % outline.size()] - outline[i]
		if side.length_squared() <= longest + 0.001: continue
		longest = side.length_squared()
		axis = side.normalized()
	var uv := PackedVector2Array()
	for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var at := _xz(vertex) - outline[0]
		uv.append(Vector2(at.dot(axis), -at.dot(axis.orthogonal())).rotated(-float(pad.paving_angle)))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mapped := material.duplicate() as StandardMaterial3D
	mapped.uv1_triplanar = false
	mapped.uv1_world_triplanar = false
	mesh.surface_set_material(0, mapped)
	mesh.set_meta(PLATFORM_UV, PLATFORM_UV_REVISION)
	paving.mesh = mesh


static func _platform_strip(paving: MeshInstance3D, pad: Dictionary, region: Dictionary,
		origin: Vector2, material: Material) -> ArrayMesh:
	var ribbon := Math.road_end_outline(region, Math.road_curve(region), {})
	var boundary: PackedVector2Array = pad.plan_outline
	var rows := int(float(ribbon.size()) / 2)
	# Keep the authoring polygon verbatim. The denser UV rows end on its straight chords.
	var previous := -1
	var edge := ribbon.duplicate()
	for point in boundary:
		var knot := previous + 1
		while knot < ribbon.size() and ribbon[knot].distance_squared_to(point) > 0.00001:
			knot += 1
		if knot == ribbon.size(): return null
		if previous >= 0:
			for i in range(previous + 1, knot):
				edge[i] = Geometry2D.get_closest_point_to_segment(ribbon[i], edge[previous], point)
		edge[knot] = point
		previous = knot
	if rows < 2 or previous != ribbon.size() - 1: return null
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	const COLUMNS := 5
	for row in rows:
		for column in COLUMNS:
			var at := edge[row].lerp(edge[-row - 1], float(column) / (COLUMNS - 1)) + origin
			vertices.append(paving.to_local(Vector3(at.x, pad.world_height, at.y)))
			if row == rows - 1 or column == COLUMNS - 1: continue
			var a := row * COLUMNS + column
			indices.append_array(PackedInt32Array([a, a + COLUMNS, a + COLUMNS + 1, a, a + COLUMNS + 1, a + 1]))
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func _platform_setts(tool: SurfaceTool, strip: Dictionary, platforms: Array[Dictionary], end: int,
		junctions: Array[Dictionary]) -> int:
	var pose: Transform3D = strip.pose
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	var cap := vertices.slice(0, stride) if end == 0 else vertices.slice(vertices.size() - stride)
	var center := pose * cap[0].lerp(cap[-1], 0.5)
	var entry: Dictionary = strip.platform_entry
	var expected: String = entry.get("level", "") if entry.get("end", -1) == end else ""
	var point := _xz(center)
	var width := _xz(pose * cap[-1] - pose * cap[0]).length()
	for pad: Dictionary in platforms:
		if not expected.is_empty() and expected != pad.id: continue
		if strip.curb.is_empty() and pad.curb.is_empty(): continue
		if not pad.bounds.grow(0.26).has_point(point): continue
		var polygon: PackedVector2Array = pad.outline
		var line := _join_seam(strip, pad, end == 1) if Geometry2D.is_point_in_polygon(point, polygon) else PackedVector3Array()
		if line.is_empty():
			if absf(center.y - pad.flat_y) > 0.25: continue
			var distance := 0.26
			for index in polygon.size():
				var local_a := polygon[index]
				var local_b := polygon[(index + 1) % polygon.size()]
				var anchor := Geometry2D.get_closest_point_to_segment(point, local_a, local_b)
				if anchor.distance_to(point) > distance: continue
				distance = anchor.distance_to(point)
				var axis := local_a.direction_to(local_b)
				var cap_axis := _xz(pose.basis * (cap[-1] - cap[0])).normalized()
				var reach := width / (2.0 * maxf(0.45, absf(axis.dot(cap_axis))))
				var first := Geometry2D.get_closest_point_to_segment(anchor - axis * reach, local_a, local_b)
				var last := Geometry2D.get_closest_point_to_segment(anchor + axis * reach, local_a, local_b)
				var inverse := pose.affine_inverse()
				line = PackedVector3Array([inverse * Vector3(first.x, center.y, first.y),
					inverse * Vector3(last.x, center.y, last.y)])
		if line.is_empty() or absf((pose * line[0].lerp(line[-1], 0.5)).y - pad.flat_y) > 0.25: continue
		var a := _xz(pose * line[0])
		var b := _xz(pose * line[-1])
		pad.seams.append(PackedVector2Array([a, b]))
		if _seam_near_junction(strip, PackedVector3Array([pose * line[0], pose * line[-1]]), junctions): return 0
		var style := strip if not strip.curb.is_empty() else strip.merged({"curb": pad.curb}, true)
		return _lay_setts(tool, line, style, pad, SETT_WIDTH * 0.5, false, 0.033)
	return 0


static func _platform_bends(props: Node3D, pad: Dictionary, origin: Vector2, paving: MeshInstance3D) -> ArrayMesh:
	if not pad.paving_split.is_empty(): return _platform_paving_joint(props, pad, origin)
	var line: Dictionary = pad.line
	if line.is_empty(): return null
	var axis: PackedVector2Array = line.points
	var radii: PackedFloat32Array = line.get("radii", PackedFloat32Array())
	var corner_paving: Dictionary = line.get("corner_paving", {})
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	for i in range(1, axis.size() - 1):
		if i < radii.size() and radii[i] != 0.0: continue
		var layout: String = corner_paving.get(i, "")
		if layout == "continuous" or (layout.is_empty() and pad.curb.is_empty()): continue
		var incoming := axis[i - 1].direction_to(axis[i])
		var outgoing := axis[i].direction_to(axis[i + 1])
		if absf(incoming.angle_to(outgoing)) < SEAM_TURN: continue
		var offset := (incoming + outgoing).orthogonal() * float(line.width) * 0.5 / (1.0 + incoming.dot(outgoing))
		var seam := PackedVector3Array()
		for p: Vector2 in [axis[i] - offset, axis[i] + offset]:
			var at := props.to_local(Vector3(p.x + origin.x, 0.0, p.y + origin.y))
			seam.append(Vector3(at.x, pad.flat_y, at.z))
		for part in _outside_paving_zones(seam, pad):
			count += _lay_setts(tool, part, pad, {}, SETT_WIDTH * 0.5, true)
	if not pad.curb.is_empty():
		for saved: PackedVector3Array in paving.mesh.get_meta(PLATFORM_ROUND_SEAMS, []):
			var edge := saved.duplicate()
			for i in edge.size(): edge[i] = paving.transform * edge[i]
			for part in _outside_paving_zones(edge, pad):
				count += _lay_setts(tool, part, pad, {}, SETT_WIDTH * 0.5, true)
	return _finish_setts(tool, count)


static func _finish_paving_inset(paving: MeshInstance3D, pad: Dictionary) -> void:
	if pad.inset_outline.is_empty() or not paving.has_meta(MeshPaving.INSET_SURFACE): return
	var outline: PackedVector2Array = pad.inset_outline
	if not paving.mesh.has_meta(MeshPaving.INSET_META):
		var patch := paving.get_meta(MeshPaving.INSET_SURFACE) as ArrayMesh
		paving.mesh = MeshPaving.insert(paving.mesh, patch, outline, pad.flat_y)
	var profile: Dictionary = CURB_PROFILES.get(pad.paving_inset.curb, {})
	if profile.is_empty(): return
	var style := profile.merged({"width": pad.paving_inset.width}, true)
	var insets := _curb_outline_insets(outline, style.width)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	if pad.inset_sharp.size() == outline.size():
		for i in outline.size():
			count += _lay_outline_curb(tool, outline, insets, i, pad.flat_y, style, [])
	else:
		count = _lay_rounded_inset_curb(tool, outline, insets, pad.inset_sharp, pad.flat_y, style)
	_add_finish(paving, INSET_CURBS, _finish_setts(tool, count))


static func _lay_rounded_inset_curb(tool: SurfaceTool, outline: PackedVector2Array, insets: PackedVector2Array,
		sharp: PackedInt32Array, y: float, style: Dictionary) -> int:
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	var stations := PackedFloat32Array([0.0])
	var cuts := {}
	var breaks := PackedFloat32Array([0.0])
	var start := sharp[0] if not sharp.is_empty() else 0
	for i in outline.size() + 1:
		var index := (i + start) % outline.size()
		var a := outline[index]
		var b := insets[index]
		var point := Vector3(a.x, y, a.y)
		if i > 0: stations.append(stations[-1] + outer[-1].distance_to(point))
		outer.append(point)
		inner.append(Vector3(b.x,y,b.y))
		if sharp.has(index):
			cuts[stations[-1]] = b
			if i > 0 and i < outline.size(): breaks.append(stations[-1])
	breaks.append(stations[-1])
	var count := 0
	for i in range(1, breaks.size()):
		var from := breaks[i - 1]
		var to := breaks[i]
		if to - from <= MORTAR_GAP: continue
		var blocks := maxi(1, roundi((to - from) / float(style.length)))
		var step := (to - from) / blocks
		for j in blocks:
			var starts_corner := j == 0 and cuts.has(from)
			var ends_corner := j == blocks - 1 and cuts.has(to)
			var a := from + j * step + (CORNER_JOINT if starts_corner else MORTAR_GAP * 0.5)
			var b := from + (j + 1) * step - (CORNER_JOINT if ends_corner else MORTAR_GAP * 0.5)
			var first := _curb_section(stations, outer, inner, a, from, cuts if starts_corner else {})
			var last := _curb_section(stations, outer, inner, b, to, cuts if ends_corner else {})
			_block(tool, PackedVector3Array([first[0], last[0], last[1], first[1]]),
				style.colors[count % style.colors.size()], style.lift, starts_corner, ends_corner)
			count += 1
	return count


static func _finish_paving_ring(paving: MeshInstance3D, pad: Dictionary, origin: Vector2) -> void:
	var ring: Dictionary = pad.paving_ring
	if ring.is_empty() or not paving.has_meta(Ring.MATERIAL_META): return
	var at: Vector2 = ring.center + origin
	var center := paving.to_local(Vector3(at.x, pad.world_height, at.y))
	var revision := int(paving.mesh.get_meta(Ring.META, 0))
	var material := paving.get_meta(Ring.MATERIAL_META) as StandardMaterial3D
	if revision == 0:
		paving.mesh = Ring.rebuild(paving.mesh, center, ring, material)
	elif revision < Ring.UV_REVISION:
		var updated := paving.mesh.duplicate() as ArrayMesh
		updated.surface_remove(updated.get_surface_count() - 1)
		Ring._add_annulus(updated, _xz(center), center.y, ring, material)
		updated.set_meta(Ring.META, Ring.UV_REVISION)
		paving.mesh = updated
	var profile: Dictionary = CURB_PROFILES.get(ring.curb, {})
	if profile.is_empty(): return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var half := Ring.curb_half_width(ring)
	var count := 0
	for radius: float in [ring.inner_m, ring.outer_m]:
		var edge := PackedVector3Array()
		for point in Ring.circle(_xz(center), radius):
			edge.append(Vector3(point.x, center.y, point.y))
		edge.append(edge[0])
		count += _lay_setts(tool, edge, pad.merged({"curb": profile}, true), {}, half, false, 0.02, half, 0.0)
	_add_finish(paving, RING_CURBS, _finish_setts(tool, count))


static func _platform_paving_joint(props: Node3D, pad: Dictionary, origin: Vector2) -> ArrayMesh:
	var joint: Dictionary = pad.paving_split
	var profile: Dictionary = CURB_PROFILES.get(joint.get("curb", Plan.CURB_DEFAULT), {})
	if profile.is_empty(): return null
	var line := PackedVector3Array()
	for point: Vector2 in joint.points:
		var at := point + origin
		line.append(props.to_local(Vector3(at.x, pad.world_height, at.y)))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var half := float(joint.get("width", SETT_WIDTH)) * 0.5
	var count := 0
	var style := pad.merged({"curb": profile}, true)
	for part in _outside_paving_zones(line, pad):
		var start_trim := _inset_joint_end(part[0], pad.inset_outline)
		var end_trim := _inset_joint_end(part[-1], pad.inset_outline)
		count += _lay_setts(tool, part, style, {}, half, false, 0.02, half, -1.0, Vector2i(int(start_trim), int(end_trim)))
	return _finish_setts(tool, count)


static func _inset_joint_end(at: Vector3, outline: PackedVector2Array) -> bool:
	for i in outline.size():
		var nearest := Geometry2D.get_closest_point_to_segment(_xz(at), outline[i], outline[(i + 1) % outline.size()])
		if nearest.distance_squared_to(_xz(at)) < 0.000001: return true
	return false


static func _outside_paving_zones(line: PackedVector3Array, pad: Dictionary) -> Array[PackedVector3Array]:
	var ring: Dictionary = pad.paving_ring
	var parts: Array[PackedVector3Array] = [line]
	if not ring.is_empty(): parts = Ring.outside_path(line, pad.ring_center, ring.outer_m)
	if pad.inset_outline.is_empty(): return parts
	var result: Array[PackedVector3Array] = []
	for part in parts: result.append_array(MeshPaving.outside_path(part, pad.inset_outline))
	return result


static func _platform_curbs(pad: Dictionary) -> ArrayMesh:
	var profile: Dictionary = pad.curb
	if profile.is_empty(): return null
	var polygon: PackedVector2Array = pad.outline
	var insets := _curb_outline_insets(polygon, profile.width)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	for i in polygon.size():
		var start := polygon[i]
		var finish := polygon[(i + 1) % polygon.size()]
		var axis := start.direction_to(finish)
		var length := start.distance_to(finish)
		var gaps: Array[Vector2] = []
		for gate: Dictionary in pad.gates:
			if gate.edge == i:
				var middle := float(gate.along) * length
				gaps.append(Vector2(middle - gate.width * 0.5, middle + gate.width * 0.5))
		for seam: PackedVector2Array in pad.seams:
			var middle := seam[0].lerp(seam[1], 0.5)
			if Geometry2D.get_closest_point_to_segment(middle, start, finish).distance_to(middle) > 0.19: continue
			var a := (seam[0] - start).dot(axis)
			var b := (seam[1] - start).dot(axis)
			gaps.append(Vector2(minf(a, b), maxf(a, b)))
		count += _lay_outline_curb(tool, polygon, insets, i, float(pad.flat_y), profile, gaps)
	return _finish_setts(tool, count)


static func _curb_outline_insets(outline: PackedVector2Array, width: float) -> PackedVector2Array:
	var side := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	var result := PackedVector2Array()
	for i in outline.size():
		var at := outline[i]
		var before := at - outline[posmod(i - 1, outline.size())]
		var after := outline[(i + 1) % outline.size()] - at
		var a := before.normalized()
		var b := after.normalized()
		var inset_a := -a.orthogonal() * side * width
		var inset_b := -b.orthogonal() * side * width
		var corner := _curb_miter(at, a, b, inset_a, inset_b)
		var offset := corner - at
		# Keep the terminal faces ordered even on short chamfers.
		var fit := minf(1.0, minf(before.length() * 0.42 / maxf(0.0001, absf(offset.dot(a))),
			after.length() * 0.42 / maxf(0.0001, absf(offset.dot(b)))))
		result.append(at + offset * fit)
	return result


static func _lay_outline_curb(tool: SurfaceTool, outline: PackedVector2Array, insets: PackedVector2Array,
		i: int, y: float, profile: Dictionary, gaps: Array[Vector2], joint := MORTAR_GAP * 0.5) -> int:
	var next := (i + 1) % outline.size()
	var start := outline[i]
	var finish := outline[next]
	var axis := start.direction_to(finish)
	var length := start.distance_to(finish)
	var side := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	var inset := -axis.orthogonal() * side * float(profile.width)
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	gaps.append(Vector2(length, length))
	var from := 0.0
	var count := 0
	for gap in gaps:
		var end := clampf(gap.x, 0.0, length)
		if end - from > joint * 2.0 + 0.01:
			var blocks := maxi(1, roundi((end - from) / float(profile.length)))
			var pitch := (end - from) / blocks
			for j in blocks:
				var starts_corner := j == 0 and is_zero_approx(from)
				var ends_corner := j == blocks - 1 and is_equal_approx(end, length)
				var first := from + j * pitch + (CORNER_JOINT if starts_corner else joint)
				var last := from + (j + 1) * pitch - (CORNER_JOINT if ends_corner else joint)
				var a := start + axis * first
				var b := start + axis * last
				var inner_a := insets[i] + axis * first if starts_corner else a + inset
				var inner_b := insets[next] + axis * (last - length) if ends_corner else b + inset
				var corners := PackedVector3Array()
				for p: Vector2 in [a, b, inner_b, inner_a]: corners.append(Vector3(p.x, y, p.y))
				_block(tool, corners, profile.colors[(i + j) % profile.colors.size()], profile.lift, starts_corner, ends_corner)
				count += 1
		from = maxf(from, gap.y)
	return count


static func _approach_host(path: Dictionary, streets: Array[Dictionary]) -> Dictionary:
	var host := {}
	var nearest := INF
	var pose: Transform3D = path.pose
	var start := _xz(pose * path.centers[0])
	for road in streets:
		if not road.bounds.has_point(start) or not Geometry2D.is_point_in_polygon(start, road.outline): continue
		var distance := INF
		var road_pose: Transform3D = road.pose
		for center: Vector3 in road.centers:
			distance = minf(distance, _xz(road_pose * center).distance_squared_to(start))
		if distance < nearest:
			nearest = distance
			host = road
	return host


static func _apron_surfaces(props: Node3D, apron: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if apron == null: return result
	var inverse := props.global_transform.affine_inverse()
	for slab in apron.get_children():
		var mesh := slab.get_node_or_null("Surface") as MeshInstance3D
		if mesh == null or mesh.mesh == null: continue
		var pose := inverse * mesh.global_transform
		var points := PackedVector2Array()
		var top := -INF
		for vertex in mesh.mesh.get_faces():
			var at := pose * vertex
			points.append(_xz(at))
			top = maxf(top, at.y)
		var outline := Geometry2D.convex_hull(points)
		if outline.size() < 4: continue
		outline.resize(outline.size() - 1)
		var surface := _footprint(mesh, outline)
		surface.merge({"pose": Transform3D.IDENTITY, "flat_y": top})
		result.append(surface)
	return result


static func _finish_approach(path: Dictionary, openings: Array[Dictionary]) -> void:
	var node: MeshInstance3D = path.node
	var host: Dictionary = path.host
	var apron: Array[Dictionary] = path.apron
	if not apron.is_empty() and path.curb.is_empty(): path.curb = CURB_PROFILES.limestone
	_add_finish(node, CURBS, _curbs(path, openings + apron) if not path.curb.is_empty() else null)
	_map_pavement(path)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var count := 0
	if not host.is_empty():
		count = _lay_setts(tool, _join_seam(path, host), path, host)
	var vertices: PackedVector3Array = path.vertices
	var cap := vertices.slice(-int(path.stride))
	var threshold := _xz(path.pose * cap[0].lerp(cap[-1], 0.5))
	var meets_apron := false
	for slab in apron:
		if not slab.bounds.has_point(threshold) or not Geometry2D.is_point_in_polygon(threshold, slab.outline): continue
		meets_apron = true
		var seam := _join_seam(path, slab, true)
		if seam.is_empty(): continue
		count += _lay_setts(tool, seam, path, slab)
		break
	if not meets_apron: count += _lay_setts(tool, cap, path, {}, 0.0)
	_add_finish(node, SEAMS, _finish_setts(tool, count))


static func _fit_house_paving(piece: MeshInstance3D, props: Node3D, platforms: Array[Dictionary]) -> void:
	if not piece.mesh is ArrayMesh or not uses_street_finish(piece): return
	var base := piece.mesh.get_meta(HOUSE_PAVING_BASE, piece.mesh) as ArrayMesh
	if base.get_surface_count() != 1: return
	var pose := props.global_transform.affine_inverse() * piece.global_transform
	var box := pose * base.get_aabb()
	var footprint := Rect2(_xz(box.position), _xz(box.size))
	var nearest := HOUSE_PAVING_MAX_LIFT
	var finish := {}
	for pad in platforms:
		var lift := box.end.y - float(pad.flat_y)
		if lift < -0.01 or lift >= nearest or not pad.bounds.encloses(footprint): continue
		var paving := pad.node.get_node_or_null("Мощение") as MeshInstance3D
		if paving == null or not paving.mesh is ArrayMesh: continue
		var projection := paving.global_transform.affine_inverse() * piece.global_transform
		var candidate := _sample_house_paving(base.surface_get_arrays(0), paving.mesh, projection)
		if candidate.is_empty(): continue
		nearest = lift
		finish = candidate
	if finish.is_empty():
		if piece.mesh != base: piece.mesh = base
		return
	if piece.mesh.surface_get_material(0) == finish.material and piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] == finish.uv:
		return
	var arrays := base.surface_get_arrays(0)
	arrays[Mesh.ARRAY_TEX_UV] = finish.uv
	var matched := ArrayMesh.new()
	matched.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	matched.surface_set_material(0, finish.material)
	for key in base.get_meta_list(): matched.set_meta(key, base.get_meta(key))
	matched.set_meta(HOUSE_PAVING_BASE, base)
	piece.mesh = matched


static func _sample_house_paving(arrays: Array, paving: ArrayMesh, pose: Transform3D) -> Dictionary:
	if arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_TEX_UV] == null: return {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in paving.get_surface_count():
		var material := paving.surface_get_material(i) as StandardMaterial3D
		if material == null or material.albedo_texture == null or material.uv1_triplanar: continue
		var target := paving.surface_get_arrays(i)
		if target[Mesh.ARRAY_TEX_UV] == null: continue
		var covered := true
		for j in vertices.size():
			if normals[j].y < 0.5: continue
			var at := _paving_uv_at(target, _xz(pose * vertices[j]))
			if not at.is_finite():
				covered = false
				break
			uv[j] = at
		if covered: return {"material": material, "uv": uv}
	return {}


static func _paving_uv_at(arrays: Array, at: Vector2) -> Vector2:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var count: int = indices.size() if indices != null else vertices.size()
	for first in range(0, count, 3):
		var ids := Vector3i(first, first + 1, first + 2)
		if indices != null: ids = Vector3i(indices[first], indices[first + 1], indices[first + 2])
		var origin := _xz(vertices[ids.x])
		var a := _xz(vertices[ids.y]) - origin
		var b := _xz(vertices[ids.z]) - origin
		var area := a.cross(b)
		if absf(area) < 0.000001: continue
		var delta := at - origin
		var u := delta.cross(b) / area
		var v := a.cross(delta) / area
		if u < -0.00001 or v < -0.00001 or u + v > 1.00001: continue
		return uv[ids.x] + (uv[ids.y] - uv[ids.x]) * u + (uv[ids.z] - uv[ids.x]) * v
	return Vector2.INF


static func _finish_setts(tool: SurfaceTool, count: int) -> ArrayMesh:
	if count == 0: return null
	tool.generate_normals()
	return tool.commit()


static func _join_seam(strip: Dictionary, host: Dictionary, reverse := false) -> PackedVector3Array:
	var seam := PackedVector3Array()
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	var pose: Transform3D = strip.pose
	var start: int = strip.rows - 1 if reverse else 0
	var direction := -1 if reverse else 1
	for column in stride:
		var first := vertices[start * stride + column]
		if not Geometry2D.is_point_in_polygon(_xz(pose * first),host.outline): return PackedVector3Array()
		for i in range(1, strip.rows):
			var next := vertices[(start + i * direction) * stride + column]
			if Geometry2D.is_point_in_polygon(_xz(pose * next),host.outline):
				first = next
				continue
			var low := first
			var high := next
			for step in 8:
				var mid := low.lerp(high,0.5)
				if Geometry2D.is_point_in_polygon(_xz(pose * mid),host.outline): low = mid
				else: high = mid
			seam.append(low.lerp(high,0.5))
			break
	return seam if seam.size() == stride else PackedVector3Array()


static func _lay_setts(tool: SurfaceTool, line: PackedVector3Array, strip: Dictionary, host: Dictionary,
		forward_width := SETT_WIDTH * 0.5, bend := false, lift := 0.012, backward_width := SETT_WIDTH * 0.5,
		trim_override := -1.0, inset_ends := Vector2i.ZERO) -> int:
	if line.size() < 2: return 0
	var stations := PackedFloat32Array([0.0])
	for i in range(1,line.size()): stations.append(stations[-1] + line[i - 1].distance_to(line[i]))
	var trim := maxf(SEAM_END_MARGIN, maxf(strip.curb.get("width", 0.0), host.get("curb", {}).get("width", 0.0)))
	var trim_left := trim if trim_override < 0.0 else trim_override
	var trim_right := trim_left
	if inset_ends.x: trim_left = 0.0
	if inset_ends.y: trim_right = 0.0
	if bend and strip.has("curb_sides"):
		if strip.curb_sides.has(0): trim_right = 0.0
		else: trim_left = 0.0
	var length := stations[-1] - trim_left - trim_right
	if length < SETT_LENGTH: return 0
	var count := maxi(1, roundi(length / SETT_LENGTH))
	var pitch := length / count
	for i in count:
		var a := _edge_point(stations,line,trim_left+i*pitch+0.006)
		var b := _edge_point(stations,line,trim_left+(i+1)*pitch-0.006)
		var edge := _xz(a.direction_to(b))
		var normal := Vector2(-edge.y,edge.x).normalized()
		if forward_width == 0.0 and normal.dot(_xz(line[-1]-strip.centers[-2])) < 0.0:
			normal = -normal
		var offset := Vector3(normal.x,0,normal.y) * backward_width
		var other := Vector3(normal.x,0,normal.y) * forward_width
		var corners := PackedVector3Array([a-offset,b-offset,b+other,a+other])
		for j in corners.size():
			var point := corners[j]
			var height := _pavement_height(strip,point)
			if not host.is_empty():
				var inverse: Transform3D = strip.pose.affine_inverse()
				var pose: Transform3D = host.pose
				var local: Vector3 = pose.affine_inverse() * (strip.pose * point)
				local.y = _pavement_height(host,local)
				if is_finite(local.y): height = maxf(height,(inverse * (pose * local)).y)
			if is_finite(height): corners[j].y = height
		var palette: Array = CURB_PROFILES.granite.colors if bend else strip.curb.get("colors", COLORS)
		_block(tool, corners, palette[(i + 1) % palette.size()].darkened(0.04), 0.030 if bend else lift)
	return count


static func _pavement_height(strip: Dictionary, local: Vector3) -> float:
	var point := _xz(local)
	if strip.has("flat_y"):
		return strip.flat_y if Geometry2D.is_point_in_polygon(point, strip.outline) else -INF
	var vertices: PackedVector3Array = strip.vertices
	var stride: int = strip.stride
	for row in range(1, strip.rows):
		var previous := (row - 1) * stride
		var current := row * stride
		var bounds := Rect2(_xz(vertices[previous]),Vector2.ZERO).expand(_xz(vertices[current]))
		bounds = bounds.expand(_xz(vertices[previous+stride-1])).expand(_xz(vertices[current+stride-1])).grow(0.001)
		if not bounds.has_point(point): continue
		for column in stride - 1:
			var a := previous + column
			var b := current + column
			var c := b + 1
			var d := a + 1
			for face in [[a,b,c],[a,c,d]]:
				var origin := _xz(vertices[face[0]])
				var u := _xz(vertices[face[1]]) - origin
				var v := _xz(vertices[face[2]]) - origin
				var area := u.cross(v)
				if absf(area) < 0.000001: continue
				var offset := point - origin
				var t := offset.cross(v) / area
				var k := u.cross(offset) / area
				if t >= -0.001 and k >= -0.001 and t + k <= 1.001:
					return vertices[face[0]].y * (1.0-t-k) + vertices[face[1]].y * t + vertices[face[2]].y * k
	return -INF


static func _block(tool: SurfaceTool, corners: PackedVector3Array, color: Color, height := 0.082,
		start_joint := false, end_joint := false) -> void:
	var top := PackedVector3Array()
	for i in 4:
		var across := 3 - i
		var along := i ^ 1
		var joint := start_joint if i in [0, 3] else end_joint
		var bevel := (corners[across] - corners[i]) * 0.035
		if not joint: bevel += (corners[along] - corners[i]) * 0.035
		top.append(corners[i] + bevel + Vector3.UP * height)
	if (corners[2] - corners[0]).cross(corners[1] - corners[0]).y < 0.0:
		corners.reverse()
		top.reverse()
	tool.set_color(color)
	_quad(tool, top[0], top[1], top[2], top[3])
	var bevel_base := Vector3.UP * (height - minf(0.027, height * 0.45))
	var bottom := Vector3.DOWN * maxf(0.014, height - 0.027)
	for i in 4:
		var j := (i + 1) % 4
		var a := corners[i] + bevel_base
		var b := corners[j] + bevel_base
		_quad(tool, top[i], a, b, top[j])
		_quad(tool, a, corners[i] + bottom, corners[j] + bottom, b)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]: tool.add_vertex(point)


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
