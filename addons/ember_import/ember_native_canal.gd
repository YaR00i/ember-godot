@tool
extends RefCounted

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Water = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Banks = preload("res://scripts/ember_canal_bank_variant.gd")
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const STONE = preload("res://content/terrain_materials/textures/rock-painted-calm-v2-runtime.png")
const DEPTH := 1.28
const WATER_WIDTH_FRACTION := 0.58
const COPING := 0.28
const GUIDE := &"ember_bank_guide_road"


static func stage(site: Site, plan: Resource, layout: Dictionary, gap: float, ids: PackedStringArray,
		previous := {}) -> Dictionary:
	var shape := draft_boundary(layout, gap, site.terrain.vertex_spacing)
	if shape.has("error"): return shape
	var axis: Curve2D = shape.axis
	var profile: Curve = shape.profile
	var radius: float = shape.radius
	var boundary: PackedVector2Array = shape.outline
	var length := axis.get_baked_length()
	var height := INF
	var highest := -INF
	var rows := ceili(length / 0.25)
	for i in range(rows + 1):
		var fraction := float(i) / rows
		var frame := Site.Math.road_frame(axis, length * fraction)
		var local_gap := profile.sample(fraction) if profile != null else gap
		for side in [-1.0, 1.0]:
			var edge := site.dry(frame.origin + frame.x * local_gap * 0.5 * side)
			if not edge.is_finite(): return {"error": "Береговые улицы должны стоять на сухом Terrain3D."}
			height = minf(height, edge.y)
			highest = maxf(highest, edge.y)
	if highest - height > 0.16: return {"error": "Выровняйте площадку под набережной в Terrain3D."}
	var sea := float(site.terrain.ocean_material.get_shader_parameter("sea_level")) if site.terrain.ocean_enabled and site.terrain.ocean_material is ShaderMaterial else -INF
	var level: float = previous.get("level", height - 0.85)
	if level > height - COPING:
		return {"error": "Поднимите береговые улицы выше существующего уровня воды."}
	if level + site.props.global_position.y < sea + 0.05:
		return {"error": "Поднимите участок под каналом выше уровня моря."}
	var profiles: Array[Dictionary] = []
	for id in ids:
		profiles.append(plan.regions[plan.index_of(id)])
	var sides := _street_edges(profiles)
	var rim_top := _offset_rim(boundary)
	var top := highest + 0.058
	var pavement := _promenade(site, axis, sides, rim_top, top)
	var surface := _flat_mesh(site, boundary, level)
	if pavement == null or surface == null:
		return {"error": "Не удалось построить покрытие на этой линии. Разнесите точки канала."}
	var old: Path3D = previous.get("node")
	var old_outline: PackedVector2Array = old.get_meta(Water.FOOTPRINT, PackedVector2Array()) if old != null else PackedVector2Array()
	var issue := Water.conflict_detail(site, plan, boundary, {"axis": axis, "start": level, "finish": level,
		"width": shape.widest * 2.0, "lake": {}}, {}, old_outline)
	if not issue.is_empty(): return issue
	for target in Water.targets(site, ""):
		if previous.get("exclude", {}).has(target.id): continue
		var overlap := Geometry2D.intersect_polygons(boundary, target.outline)
		if not overlap.is_empty():
			return {"error": "Канал пересекает существующее русло.", "blocker": target.get("node"),
				"outline": target.outline, "point": overlap[0][0], "label": "Существующее русло"}
	for lake in Water._lake_meshes(site):
		var at := site.coords(lake.global_position)
		var lake_data := Water._mesh_lake_at(site, lake, at)
		if not lake_data.is_empty() and not Geometry2D.intersect_polygons(boundary, lake_data.outline).is_empty():
			return {"error": "Канал пересекает озеро. Соедините их отдельным руслом.",
				"blocker": lake, "outline": lake_data.outline, "label": "Озеро"}
	var patch := _excavate(site, boundary, level, previous.get("heights", {}))
	if patch.has("error"): return patch

	var canal := Path3D.new()
	canal.name = "Канал"
	canal.set_meta(Water.LEGACY, radius * 2.0)
	canal.set_meta(Water.FOOTPRINT, boundary)
	canal.set_meta(Water.CUT, patch)
	canal.set_meta(&"ember_canal_depth_m", DEPTH)
	canal.set_meta(GUIDE, ids[0])
	canal.curve = Curve3D.new()
	for point in axis.get_baked_points():
		canal.curve.add_point(_position(site, point, level))
	var water := _add_surface(canal, "Вода", surface, false)
	var material := ShaderMaterial.new()
	material.shader = Water.WaterShader
	material.resource_local_to_scene = true
	material.set_shader_parameter("terrain_clipmap", false)
	material.set_shader_parameter("wave_height", 0.025)
	material.set_shader_parameter("visible_depth", 2.6)
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var bank := Banks.new()
	bank.name = "Берега"
	bank.street_paving = true
	bank.bank_road_ids = ids
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = STONE
	stone.albedo_color = Color(0.91, 0.93, 0.93)
	stone.roughness = 0.9
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.7
	bank.stone_material = stone
	bank.channel_stone = stone
	canal.add_child(bank)
	var quay := Node3D.new()
	quay.name = "КаменнаяКладка"
	bank.add_child(quay)
	_add_quay(site, quay, boundary, rim_top, top, level)
	_add_surface(quay, "ПодводныйЦоколь", _flat_mesh(site, boundary, level - DEPTH + 0.035), false)
	_add_surface(quay, "Променад", pavement)
	if previous.has("node"):
		var old_bank := old.get_node("Берега") as Banks
		var old_water := old.get_node("Вода") as MeshInstance3D
		canal.name = old.name
		water.material_override = old_water.material_override.duplicate()
		bank.bank_style = old_bank.bank_style
		bank.stone_material = old_bank.stone_material
		bank.channel_stone = old_bank.channel_stone
		bank.street_paving = old_bank.street_paving
		bank.stone_bridge_rise = old_bank.stone_bridge_rise
		bank.opening_width_m = old_bank.opening_width_m
		if not bank.prepare_open_ends(old_bank.open_ends):
			canal.free()
			return {"error": "Не удалось восстановить открытые торцы канала."}
	return {"node": canal, "patch": patch}


static func draft_boundary(layout: Dictionary, gap: float, spacing: float) -> Dictionary:
	if gap < 5.0: return {"error": "Для каменного канала оставьте между улицами не менее 5 м."}
	var axis := Site.Math.road_curve(layout.center)
	var widths: PackedFloat32Array = layout.get("gap_profile_m", PackedFloat32Array())
	var radius := gap * WATER_WIDTH_FRACTION * 0.5
	var widest := radius
	for width: float in widths:
		if width != 0.0 and width < 5.0: return {"error": "Оставьте не менее 5 м между береговыми улицами."}
		widest = maxf(widest, width * WATER_WIDTH_FRACTION * 0.5)
	var margin := spacing * 1.8 + COPING
	if axis.get_baked_length() < maxf(10.0, (widest + margin) * 2.0 + 2.0):
		return {"error": "Удлините канал, чтобы поместились оба торца."}
	var profile := Site.Math.path_value_profile(layout.center.points_m, widths, axis, gap, 5.0, Site.Math.MAX_BANK_GAP)
	return {"axis": axis, "profile": profile, "radius": radius, "widest": widest,
		"outline": _rim(axis, radius, margin, profile)}


static func _rim(axis: Curve2D, radius: float, end_margin: float, profile: Curve = null) -> PackedVector2Array:
	var length := axis.get_baked_length()
	var a_radius := profile.sample(0.0) * WATER_WIDTH_FRACTION * 0.5 if profile != null else radius
	var b_radius := profile.sample(1.0) * WATER_WIDTH_FRACTION * 0.5 if profile != null else radius
	var first_station := a_radius + end_margin
	var last_station := length - b_radius - end_margin
	if profile != null:
		a_radius = profile.sample(first_station / length) * WATER_WIDTH_FRACTION * 0.5
		b_radius = profile.sample(last_station / length) * WATER_WIDTH_FRACTION * 0.5
	var a := Site.Math.road_frame(axis, first_station)
	var b := Site.Math.road_frame(axis, last_station)
	var rows := maxi(1, ceili((last_station - first_station) / 0.22))
	var first := PackedVector2Array()
	var last := PackedVector2Array()
	for i in range(rows + 1):
		var station := lerpf(first_station, last_station, float(i) / rows)
		var frame := Site.Math.road_frame(axis, station)
		var local_radius := profile.sample(station / length) * WATER_WIDTH_FRACTION * 0.5 if profile != null else radius
		first.append(frame.origin + frame.x * local_radius)
		last.append(frame.origin - frame.x * local_radius)
	for i in range(1, 24):
		var angle := PI * float(i) / 24
		first.append(b.origin + (b.x * cos(angle) + b.y * sin(angle)) * b_radius)
	last.reverse()
	first.append_array(last)
	for i in range(1, 24):
		var angle := PI * float(i) / 24
		first.append(a.origin - (a.x * cos(angle) + a.y * sin(angle)) * a_radius)
	return first


static func _street_edges(roads: Array[Dictionary]) -> Array[PackedVector2Array]:
	var sides: Array[PackedVector2Array] = []
	for i in 2:
		var road := roads[i]
		var curve := Site.Math.road_curve(road)
		var edge := PackedVector2Array()
		var half := float(road.parameters.width_m) * (0.5 if i == 0 else -0.5)
		for frame in Site.Math.road_frames(road, curve):
			edge.append(frame.origin - frame.x * half)
		sides.append(edge)
	return sides


static func _position(site: Site, point: Vector2, y: float) -> Vector3:
	var world := point + site.origin
	return site.props.to_local(Vector3(world.x, y + site.props.global_position.y, world.y))


static func _flat_mesh(site: Site, polygon: PackedVector2Array, y: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_polygon(tool, site, polygon, y)
	return _commit(tool)


static func _add_polygon(tool: SurfaceTool, site: Site, polygon: PackedVector2Array, y: float) -> void:
	var triangles := Geometry2D.triangulate_polygon(polygon)
	for i in range(0, triangles.size(), 3):
		var a := _position(site, polygon[triangles[i]], y)
		var b := _position(site, polygon[triangles[i + 1]], y)
		var c := _position(site, polygon[triangles[i + 2]], y)
		tool.add_vertex(a)
		if (c - a).cross(b - a).y < 0:
			tool.add_vertex(c)
			tool.add_vertex(b)
		else:
			tool.add_vertex(b)
			tool.add_vertex(c)


static func _offset_rim(rim: PackedVector2Array) -> PackedVector2Array:
	var outer := PackedVector2Array()
	var winding := 1.0 if Geometry2D.is_polygon_clockwise(rim) else -1.0
	for i in rim.size():
		var before := rim[i - 1].direction_to(rim[i]).orthogonal() * winding
		var after := rim[i].direction_to(rim[(i + 1) % rim.size()]).orthogonal() * winding
		outer.append(rim[i] + (before + after) * COPING / maxf(0.5, 1.0 + before.dot(after)))
	return outer


static func _add_quay(site: Site, quay: Node3D, rim: PackedVector2Array, outer: PackedVector2Array, top: float, level: float) -> void:
	var wall := SurfaceTool.new()
	var cap := SurfaceTool.new()
	for tool in [wall, cap]: tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clockwise := Geometry2D.is_polygon_clockwise(rim)
	for i in rim.size():
		var next := (i + 1) % rim.size()
		var a := _position(site, rim[i], top)
		var b := _position(site, rim[next], top)
		var c := _position(site, outer[next], top)
		var d := _position(site, outer[i], top)
		if (c - a).cross(b - a).y < 0: Plot.add_arc_quad(cap, d, c, b, a)
		else: Plot.add_arc_quad(cap, a, b, c, d)
		var floor := level - DEPTH - 0.2
		var bottom_a := _position(site, rim[i], floor)
		var bottom_b := _position(site, rim[next], floor)
		if clockwise: Plot.add_arc_quad(wall, b, a, bottom_a, bottom_b)
		else: Plot.add_arc_quad(wall, a, b, bottom_b, bottom_a)
	_add_surface(quay, "ПодпорнаяСтена", _commit(wall))
	_add_surface(quay, "КаменныйБорт", _commit(cap), false)


static func _promenade(site: Site, axis: Curve2D, sides: Array[PackedVector2Array],
		outer: PackedVector2Array, top: float) -> ArrayMesh:
	var promenade := SurfaceTool.new()
	promenade.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Split the pavement at the centerline so the channel hole opens on each half.
	var center := axis.get_baked_points()
	var other := center.duplicate()
	other.reverse()
	var second := sides[1].duplicate()
	second.reverse()
	for polygon in [sides[0] + other, second + center]:
		for part in Geometry2D.clip_polygons(polygon, outer):
			_add_polygon(promenade, site, part, top)
	return _commit(promenade)


static func _commit(tool: SurfaceTool) -> ArrayMesh:
	tool.generate_normals()
	var mesh := tool.commit()
	return mesh if mesh != null and mesh.get_surface_count() > 0 else null


static func _add_surface(parent: Node3D, title: String, mesh: ArrayMesh, collidable := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	parent.add_child(node)
	if collidable: node.create_trimesh_collision()
	return node


static func _excavate(site: Site, rim: PackedVector2Array, level: float, heights: Dictionary) -> Dictionary:
	var spacing := site.terrain.vertex_spacing
	# Dig a little behind the wall so Terrain3D interpolation cannot show through it.
	var expanded := Geometry2D.offset_polygon(rim, spacing * 1.8, Geometry2D.JOIN_ROUND)
	if expanded.size() != 1: return {"error": "Берега канала пересекаются."}
	var excavation := expanded[0]
	var bounds := Rect2(excavation[0], Vector2.ZERO)
	for point in excavation: bounds = bounds.expand(point)
	var first := Vector2i(((bounds.position + site.origin) / spacing).floor())
	var last := Vector2i(((bounds.end + site.origin) / spacing).ceil())
	var patch := Water._empty_patch(spacing)
	var floor := level + site.props.global_position.y - DEPTH
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var world := Vector2(x, z) * spacing
			var point := world - site.origin
			if not Geometry2D.is_point_in_polygon(point, rim) and not Geometry2D.is_point_in_polygon(point, excavation): continue
			var at := Vector3(world.x, 0, world.y)
			var old := Water._height_at_cell(site.terrain, Vector2i(x, z), heights)
			if not is_finite(old) or site.terrain.data.get_control_hole(at):
				return {"error": "Под каналом нужен сплошной участок Terrain3D."}
			if old > floor: Water._add_change(patch, Vector2i(x, z), old, floor)
	return patch if not patch.cells.is_empty() else {"error": "Под каналом не удалось подготовить выемку Terrain3D."}
