@tool
extends RefCounted
## Native river profiles. Terrain3D owns the floor, the plan owns the axis,
## and a scene node carries the water mesh and the reversible terrain edit.

const PlacementMath = preload("res://addons/ember_import/ember_voxel_placement_math.gd")
const Math = preload("res://scripts/prototypes/ember_terrain_plan_math.gd")
const WaterShader = preload("res://world_look/water.gdshader")
const TAG := &"_ember_watercourse_id"
const CUT := &"_ember_watercourse_cut"
const FOOTPRINT := &"_ember_watercourse_footprint"
const LEGACY := &"ember_canal_wet_width_m"
const BANK := 0.85
const MIN_WIDTH := 2.0
const MAX_WIDTH := 12.0
const DEFAULT_WIDTH := 4.0
const DEFAULT_DEPTH := 0.60
const DEFAULT_SHORE := 2.50
const WET_MARGIN := 0.20
const DRAW_MARGIN := 0.65
const MOUTH_APRON := 2.65
const MOUTH_SEAM := -1.0
const MOUTH_UNDER_WALL := 0.40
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
	var outline: PackedVector2Array = node.get_meta(FOOTPRINT, PackedVector2Array())
	var bank := node.get_node_or_null("Берега")
	var stone: bool = node.has_meta(LEGACY) and not outline.is_empty() and bank != null and bank.bank_style == 1
	var shore := _stone_water_outline(site, bank, outline, heights) if stone else \
		_outline_of_water(site, water, transform * water.transform, heights)
	if outline.is_empty(): outline = shore
	if outline.is_empty(): return {}
	var target := _axis_target(site, node.curve, transform, id, outline)
	if not target.is_empty():
		target.node = node
		target.pose = site.props.global_transform
		target.material = water.material_override
		target.shore = shore
		target.shore_heights = heights
		target.stone_canal = stone
	return target


static func _stone_water_outline(site, bank, base: PackedVector2Array, heights: Dictionary) -> PackedVector2Array:
	var shore := base
	var level: float = bank._end_frame(bank.START, site.props.global_transform).origin.y
	for end: int in [bank.START, bank.FINISH]:
		if (bank.open_ends & end) == 0: continue
		var frame: Transform3D = bank._end_frame(end, site.props.global_transform)
		var half := float(bank.opening_width_m) * 0.5 + MOUTH_UNDER_WALL
		var extension := PackedVector2Array()
		for point: Vector2 in [Vector2(-half, MOUTH_SEAM), Vector2(half, MOUTH_SEAM),
				Vector2(half, bank.INSIDE_M), Vector2(-half, bank.INSIDE_M)]:
			extension.append(site.coords(frame * Vector3(point.x, 0.0, point.y)))
		var union := Geometry2D.merge_polygons(shore, extension)
		if union.size() == 1: shore = union[0]
	for point in shore: heights[point] = level
	return shore


static func refresh_canal_surfaces(site, plan: Resource, candidates: Array[Dictionary], update_rivers := false) -> void:
	var linked := {}
	for target in candidates:
		if not target.stone_canal: continue
		var water := (target.node as Path3D).get_node("Вода") as MeshInstance3D
		var shore: PackedVector2Array = target.shore
		if shore.size() < 3: continue
		var faces := Geometry2D.triangulate_polygon(shore)
		if faces.is_empty(): continue
		var heights: Dictionary = target.shore_heights
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in faces:
			var point: Vector2 = shore[index] + site.origin
			surface.set_normal(Vector3.UP)
			surface.add_vertex(water.to_local(Vector3(point.x, heights[shore[index]], point.y)))
		water.mesh = surface.commit()
		linked[target.id] = true
	if not update_rivers or plan == null or linked.is_empty(): return
	for target in candidates:
		var index: int = plan.index_of(target.id)
		if index < 0: continue
		var region: Dictionary = plan.regions[index]
		if not region.get("enabled", true): continue
		if not linked.has(region.get("river_join", {}).get("host")) and not linked.has(region.get("native_water", {}).get("source_host")):
			continue
		var draft := record_profile(site, region, candidates)
		if draft.has("error"): continue
		var water := (target.node as Path3D).get_node("Вода") as MeshInstance3D
		var relative: Transform3D = water.global_transform.affine_inverse() * site.props.global_transform
		var mesh := _surface_mesh(site, draft, relative)
		if mesh != null: water.mesh = mesh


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


static func snap(point: Vector2, candidates: Array[Dictionary], visible_host := "") -> Dictionary:
	var best := JOIN_DISTANCE
	var result := {}
	for target in candidates:
		if not visible_host.is_empty() and target.id != visible_host: continue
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
	var pose: Transform3D = join.target.get("pose", Transform3D.IDENTITY)
	return {"bank": bank, "at": at, "end": bank.end_at(at, pose), "pose": pose}


static func pick_surface(site, ray: Vector3, direction: Vector3, ground: Vector3,
		far: float, candidates: Array[Dictionary], authored_lakes := false) -> Dictionary:
	var limit := minf(far, ray.distance_to(ground)) if ground.is_finite() else far
	var hit := {}
	for target in candidates:
		var water := target.node.get_node_or_null("Вода") as MeshInstance3D
		if water == null or not water.is_visible_in_tree() or water.mesh == null: continue
		var local_ray := water.to_local(ray)
		var local_end := water.to_local(ray + direction * limit)
		if water.get_aabb().intersects_segment(local_ray, local_end) == null: continue
		var local_direction := (local_end - local_ray).normalized()
		var faces := water.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var at: Variant = Geometry3D.ray_intersects_triangle(local_ray, local_direction, faces[i], faces[i + 1], faces[i + 2])
			if at == null: continue
			var world := water.to_global(at)
			var distance := ray.distance_to(world)
			if distance >= limit: continue
			limit = distance
			hit = {"position": world, "host": target.id}
	for water in level_lakes(site) if authored_lakes else _lake_meshes(site):
		var level := water.to_global(water.get_aabb().position).y
		var at: Variant = Plane(Vector3.UP, level).intersects_ray(ray, direction)
		if at == null or ray.distance_to(at) >= limit: continue
		if _mesh_lake_at(site, water, site.coords(at)).is_empty(): continue
		limit = ray.distance_to(at)
		hit = {"position": at}
	var clipmap := _clipmap(site)
	if not clipmap.is_empty():
		var at: Variant = Plane(Vector3.UP, clipmap.level).intersects_ray(ray, direction)
		if at != null and ray.distance_to(at) < limit and _clipmap_wet(site, clipmap, at):
			hit = {"position": at}
	return hit


static func construction_surfaces(site) -> Array[Dictionary]:
	var meshes := _lake_meshes(site)
	for target in targets(site, ""):
		var mesh := target.node.get_node_or_null("Вода") as MeshInstance3D
		if mesh != null and mesh.mesh != null and mesh.is_visible_in_tree(): meshes.append(mesh)
	var root: Node = site.map.get_parent()
	var connected := root.get_node_or_null("ConnectedWater") if root != null else null
	if connected != null and connected.get("map") == site.map:
		# The simulation can hide these meshes visually while their authored footprint still constrains construction.
		var paths: Array = connected.runoff_replaces.duplicate()
		if not connected.runoff_source.is_empty(): paths.append(connected.runoff_source)
		for path: NodePath in paths:
			var mesh := connected.get_node_or_null(path) as MeshInstance3D
			if mesh != null and mesh.mesh != null and site.props.is_ancestor_of(mesh) and not meshes.has(mesh):
				meshes.append(mesh)
	var surfaces: Array[Dictionary] = []
	for mesh in meshes:
		var bounds := mesh.global_transform * mesh.get_aabb()
		surfaces.append({
			"mesh": mesh,
			"bounds": Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)).grow(0.001),
			"top": bounds.end.y + 0.1,
			"bottom": bounds.position.y - 0.1,
		})
	return surfaces


static func construction_level(surfaces: Array[Dictionary], world: Vector2) -> float:
	var height := -INF
	for item in surfaces:
		if not Rect2(item.bounds).has_point(world) or not is_instance_valid(item.mesh): continue
		var hit := PlacementMath.mesh_surface_hit(item.mesh, Vector3(world.x, item.top, world.y),
			Vector3(world.x, item.bottom, world.y))
		if not hit.is_empty(): height = maxf(height, hit.position.y)
	return height


static func _lake_meshes(site) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for node in site.props.get_children():
		if node is Path3D: continue
		var water := node as MeshInstance3D
		if water == null: water = node.get_node_or_null("Вода") as MeshInstance3D
		if water == null or not water.is_visible_in_tree() or water.mesh == null: continue
		var material := water.get_active_material(0) as ShaderMaterial
		if material == null or material.shader != WaterShader or material.get_shader_parameter("terrain_clipmap") != false:
			continue
		if water.get_aabb().size.y <= 0.02 and water.global_basis.y.normalized().dot(Vector3.UP) >= 0.999:
			result.append(water)
	return result


static func _mesh_lake_at(site, water: MeshInstance3D, point: Vector2) -> Dictionary:
	var world: Vector2 = point + site.origin
	var bounds := water.get_aabb()
	var local := water.to_local(Vector3(world.x, water.global_position.y, world.y))
	if not Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)).has_point(Vector2(local.x, local.z)):
		return {}
	var polygon := _outline_of_water(site, water, water.global_transform, {})
	if polygon.is_empty() or not Geometry2D.is_point_in_polygon(point, polygon): return {}
	return {"outline": polygon, "level": water.to_global(bounds.position).y,
		"material": water.get_active_material(0), "path": site.props.get_path_to(water)}


static func _clipmap(site) -> Dictionary:
	var terrain: Terrain3D = site.terrain
	var surface := clipmap_surface(terrain)
	if surface.is_empty(): return {}
	if not surface.bounds.has_area():
		surface.bounds = Rect2(site.origin, Vector2(site.extent)).grow(4.0)
	surface.path = site.props.get_path_to(terrain)
	return surface


static func sea_level_target(site) -> Dictionary:
	var surface := _clipmap(site)
	if not surface.is_empty(): return surface
	var root: Node = site.map.get_parent()
	var connected := root.get_node_or_null("ConnectedWater") if root != null else null
	var material := site.terrain.ocean_material as ShaderMaterial
	# GRID keeps the authored sea level in the ocean material while hiding the Terrain3D surface.
	if connected == null or connected.get("map") != site.map or connected.get("water_mode") != 2 \
			or material == null or material.shader != WaterShader: return {}
	return {"level": material.get_shader_parameter("sea_level"), "material": material,
		"bounds": Rect2(site.origin, Vector2(site.extent)).grow(4.0),
		"path": site.props.get_path_to(site.terrain)}


static func level_lakes(site) -> Array[MeshInstance3D]:
	var lakes := _lake_meshes(site)
	var root: Node = site.map.get_parent()
	var connected := root.get_node_or_null("ConnectedWater") if root != null else null
	if connected == null or connected.get("map") != site.map: return lakes
	var source_path: NodePath = connected.get("runoff_source")
	if source_path.is_empty(): return lakes
	var source := connected.get_node_or_null(source_path) as MeshInstance3D
	if source != null and source.mesh != null and site.props.is_ancestor_of(source) and not lakes.has(source):
		lakes.append(source)
	return lakes


static func pick_level_lake(site, ray: Vector3, direction: Vector3, ground: Vector3, limit: float) -> Dictionary:
	var target := {}
	if ground.is_finite(): limit = minf(limit, ray.distance_to(ground) + 0.01)
	for lake in level_lakes(site):
		var level := lake.to_global(lake.get_aabb().position).y
		var at: Variant = Plane(Vector3.UP, level).intersects_ray(ray, direction)
		if at == null or ray.distance_to(at) >= limit: continue
		var candidate := _mesh_lake_at(site, lake, site.coords(at))
		if candidate.is_empty(): continue
		limit = ray.distance_to(at)
		target = candidate.merged({"position": at})
	return target


static func clipmap_surface(terrain: Terrain3D) -> Dictionary:
	var material := terrain.ocean_material as ShaderMaterial
	if not terrain.ocean_enabled or material == null or material.shader != WaterShader \
			or material.get_shader_parameter("terrain_clipmap") != true: return {}
	var center: Vector2 = material.get_shader_parameter("_water_center")
	var half: Vector2 = material.get_shader_parameter("_water_half_size")
	return {"level": material.get_shader_parameter("sea_level"), "material": material,
		"bounds": Rect2(center - half, half * 2.0)}


static func clipmap_surface_at(surface: Dictionary, point: Vector3, floor_height: float) -> float:
	if surface.is_empty() or not is_finite(floor_height): return -INF
	var bounds: Rect2 = surface.bounds
	var flat := Vector2(point.x, point.z)
	if bounds.has_area() and flat != flat.clamp(bounds.position, bounds.end): return -INF
	var level: float = surface.level
	return level if floor_height < level - 0.01 else -INF


static func _clipmap_wet(site, clipmap: Dictionary, at: Vector3) -> bool:
	if not clipmap.bounds.has_point(Vector2(at.x, at.z)): return false
	var floor: float = site.terrain.data.get_surface_height(at)
	return is_finite(floor) and floor < clipmap.level - 0.01


static func lake_at(site, point: Vector2, authored_lakes := false) -> Dictionary:
	for water in level_lakes(site) if authored_lakes else _lake_meshes(site):
		var lake := _mesh_lake_at(site, water, point)
		if not lake.is_empty() and not water.is_visible_in_tree():
			var world: Vector2 = point + site.origin
			var floor: float = site.surface_height(Vector3(world.x, lake.level, world.y))
			if not is_finite(floor) or floor >= float(lake.level) - 0.01: continue
		if not lake.is_empty(): return lake
	var clipmap := _clipmap(site)
	var world: Vector2 = point + site.origin
	if not clipmap.is_empty() and _clipmap_wet(site, clipmap, Vector3(world.x, clipmap.level, world.y)):
		return clipmap
	return {}


static func adjustable_outlet(site, receiving: Dictionary) -> bool:
	if not receiving.has("bounds") or receiving.has("outline"): return false
	var connected: Node = site.map.get_parent().get_node_or_null("ConnectedWater")
	return connected != null and (connected.sea_wave_wrap_coast or connected.sea_wave_area.has_area())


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


static func profile(site, points: PackedVector2Array, settings: Dictionary, join: Dictionary, levels := {}) -> Dictionary:
	var error: String = Math.river_path_error(points, site.extent)
	if not error.is_empty(): return {"error": error}
	var axis := Math.river_curve(points)
	var width: float = settings.width_m
	var widths := _width_profile(axis, points, width, settings.get("point_widths", {}))
	if widths.has("error"): return widths
	var shore_width := clampf(settings.get("shore_m", BANK), 0.5, 8.0)
	var depth_profile := _section_values(axis, points, settings.get("point_depths", {}), float(settings.depth_m), 0.25, 8.0)
	var shore_profile := _section_values(axis, points, settings.get("point_shores", {}), shore_width, 0.5, 8.0)
	var authored_lakes: bool = settings.get("authored_lake_ends", false)
	var lake: Dictionary = settings.get("source_water", {})
	if lake.is_empty(): lake = lake_at(site, points[0], authored_lakes)
	if lake.has("path"): lake.level = levels.get(lake.path, lake.level)
	var start: float = lake.get("level", settings.source_m)
	var receiving_lake := lake_at(site, points[-1], authored_lakes) if join.is_empty() else {}
	if not receiving_lake.is_empty(): receiving_lake.level = levels.get(receiving_lake.path, receiving_lake.level)
	var finish: float = join.get("level", receiving_lake.get("level", settings.end_m))
	if start < finish - 0.001:
		return {"error": "У истока вода должна быть выше устья или на том же уровне (%.2f → %.2f м)." % [start, finish]}
	var line := axis.get_baked_points()
	var same_lake: bool = lake.has("outline") and lake.has("path") and lake.path == receiving_lake.get("path")
	if authored_lakes and same_lake and not _lake_return_crossings(line, lake.outline):
		return {"error": "Проведите русло от одного берега к другому через сушу. Нужны отдельные выход и вход."}
	var outline := _ribbon(axis, widths, WET_MARGIN)
	if outline.is_empty():
		return {"error": "Русло пересекает себя. Разведите точки или уменьшите ширину."}
	var surface: Array[PackedVector2Array] = [outline]
	var exclusions: Array[PackedVector2Array] = []
	var quay_end := 0
	var mouth: Dictionary = lake.get("opening", {})
	if not mouth.is_empty() and not _fits_mouth(site, mouth, outline):
		return {"error": "Выход должен пройти через открытый торец. Выровняйте русло или уменьшите ширину начальной точки."}
	if lake.has("outline"):
		exclusions.append(lake.get("render_shore", lake.outline))
		surface = Geometry2D.clip_polygons(outline, lake.outline)
		if surface.size() != 1 or Geometry2D.is_polygon_clockwise(surface[0]):
			if same_lake: return {"error": "У возврата в озеро должен быть один связный участок русла снаружи берега."}
			return {"error": "Река должна выходить из озера одним концом."}
	if receiving_lake.has("outline") and not same_lake:
		exclusions.append(receiving_lake.outline)
		surface = Geometry2D.clip_polygons(surface[0], receiving_lake.outline)
		if surface.size() != 1 or Geometry2D.is_polygon_clockwise(surface[0]):
			return {"error": "Река должна входить в озеро одним концом."}
	if not join.is_empty():
		var host := join.target.get("node") as Path3D
		var quay := host.get_node_or_null("Берега/КаменнаяКладка") as Node3D if host != null else null
		if quay != null and quay.visible:
			var masonry := stone_end(site, join)
			if masonry.is_empty() or masonry.end == 0 or (masonry.bank.open_ends & masonry.end) == 0:
				return {"error": "Канал закрыт кладкой. Выберите один из его торцов и откройте его."}
			if not _fits_mouth(site, masonry, outline):
				return {"error": "Русло должно войти через открытый торец. Выровняйте русло или уменьшите ширину последней точки."}
			quay_end = masonry.end
			mouth = masonry
		exclusions.append(join.target.get("shore", join.target.outline))
		surface = Geometry2D.clip_polygons(surface[0], join.target.outline)
		if surface.size() != 1 or Geometry2D.is_polygon_clockwise(surface[0]):
			return {"error": "Примыкание должно входить в берег одним концом. Поправьте последние точки."}
	var mouth_frame: Transform3D
	var mouth_half := 0.0
	var mouth_grade := MOUTH_APRON + maxf(0.0, shore_width - BANK)
	var connector := PackedVector2Array()
	if not mouth.is_empty():
		mouth_frame = mouth.bank._end_frame(mouth.end, mouth.pose)
		mouth_half = float(mouth.bank.opening_width_m) * 0.5
		connector = _mouth_apron(site, mouth_frame, mouth_half, mouth_grade, axis, widths)
	var render_surface := _render_surface(axis, widths, exclusions, surface[0], connector)
	var river := {"axis": axis, "points": points, "outline": outline, "surface": render_surface,
		"start": start, "finish": finish, "width": width, "depth": settings.depth_m, "shore": shore_width, "join": join,
		"lake": lake, "receiving_lake": receiving_lake, "quay_end": quay_end, "clipmap": _clipmap(site),
		"same_lake": same_lake, "authored_lake_ends": authored_lakes}
	river.merge(widths)
	river.point_depths = depth_profile.fields
	river.point_shores = shore_profile.fields
	if depth_profile.curve != null: river.depth_curve = depth_profile.curve
	if shore_profile.curve != null: river.shore_curve = shore_profile.curve
	river.max_shore = shore_profile.maximum
	if mouth_half > 0.0:
		var apron_bounds := Rect2(connector[0], Vector2.ZERO)
		for point in connector: apron_bounds = apron_bounds.expand(point)
		river.mouth_bounds = apron_bounds
		river.mouth_frame = mouth_frame
		river.mouth_half = mouth_half
		river.mouth_grade = mouth_grade
		river.mouth_level = mouth.at.y
	var clipmap: Dictionary = river.clipmap
	if not clipmap.is_empty(): clipmap.level = levels.get(clipmap.path, clipmap.level)
	var point_levels: Dictionary = settings.get("point_levels", {})
	var marine := adjustable_outlet(site, receiving_lake)
	if marine or not point_levels.is_empty():
		var height_profile := _height_profile(site, river, point_levels, marine, settings.get("outlet_m", NAN))
		if height_profile.has("error"): return height_profile
		river.merge(height_profile)
	var fitted := _bank_fit_profile(river, settings.get("bank_fit", PackedVector2Array()))
	if fitted.has("error"): return fitted
	river.merge(fitted, true)
	if not clipmap.is_empty() and finish < clipmap.level - 0.001:
		var basin: Rect2 = clipmap.bounds.grow(float(river.max_width) * 0.5 + shore_width)
		for point in line:
			if basin.has_point(point + site.origin) and level_at(river, axis.get_closest_offset(point)) < clipmap.level - 0.001:
				return {"error": "В пределах озера русло нельзя опустить ниже %.2f м. Продлите линию за его водную область или поднимите устье." % clipmap.level}
	return river


static func _lake_return_crossings(line: PackedVector2Array, outline: PackedVector2Array) -> bool:
	var inside := true
	var crossings := 0
	for point in line:
		var wet := Geometry2D.is_point_in_polygon(point, outline)
		if wet != inside: crossings += 1
		inside = wet
	return crossings == 2 and inside


static func _fits_mouth(site, mouth: Dictionary, outline: PackedVector2Array) -> bool:
	var world_outline := PackedVector2Array()
	for point in outline: world_outline.append(point + site.origin)
	return mouth.bank.opening_for_river(mouth.at, world_outline, mouth.pose) != 0


static func _width_profile(axis: Curve2D, points: PackedVector2Array, width: float, overrides: Dictionary) -> Dictionary:
	var saved := {}
	var result := {"width": width, "max_width": width, "point_widths": saved}
	if overrides.is_empty(): return result
	var curve := Curve.new()
	curve.min_value = MIN_WIDTH
	curve.max_value = MAX_WIDTH
	var length := axis.get_baked_length()
	for index in points.size():
		if not overrides.has(index) and index > 0 and index < points.size() - 1: continue
		var value: float = overrides.get(index, width)
		if not is_finite(value) or value < MIN_WIDTH or value > MAX_WIDTH:
			return {"error": "Ширина точки %d должна быть от %.0f до %.0f м." % [index + 1, MIN_WIDTH, MAX_WIDTH]}
		var station := axis.get_closest_offset(points[index]) / length
		curve.add_point(Vector2(station, value))
		if overrides.has(index): saved[index] = value
		result.max_width = maxf(result.max_width, value)
	if saved.values().any(func(value: float): return not is_equal_approx(value, width)):
		result.width_curve = curve
		result.width_length = length
	return result


static func width_at(river: Dictionary, station: float) -> float:
	if not river.has("width_curve"): return river.width
	return (river.width_curve as Curve).sample(clampf(station / float(river.width_length), 0.0, 1.0))


static func _section_values(axis: Curve2D, points: PackedVector2Array, fields: Dictionary,
		fallback: float, low: float, high: float) -> Dictionary:
	var kept := {}
	var maximum := fallback
	var values := PackedFloat32Array()
	for index in points.size():
		var value := clampf(float(fields.get(index, fallback)), low, high)
		if fields.has(index): kept[index] = value
		values.append(value)
		maximum = maxf(maximum, value)
	var curve := Math.path_value_profile(points, values, axis, fallback, low, high) if not kept.is_empty() else null
	return {"fields": kept, "curve": curve, "maximum": maximum}


static func section_at(river: Dictionary, field: String, station: float) -> float:
	var curve := river.get(field + "_curve") as Curve
	if curve == null: return float(river[field])
	var axis: Curve2D = river.axis
	return curve.sample(clampf(station / axis.get_baked_length(), 0.0, 1.0))


static func protected_bank(river: Dictionary) -> PackedVector2Array:
	if river.has("shore_curve"):
		return _ribbon(river.axis, river, WET_MARGIN, river.shore_curve)
	var banks := Geometry2D.offset_polygon(river.outline, river.shore, Geometry2D.JOIN_ROUND)
	return banks[0] if banks.size() == 1 else PackedVector2Array()


## A starting surface uses the same control points as construction, over the existing terrain.
static func starting_profile(points: PackedVector2Array, settings: Dictionary) -> Dictionary:
	if points.size() < 2: return {"error": "Нужны две точки русла."}
	var axis := Math.river_curve(points)
	if axis.get_baked_length() < 0.01: return {"error": "Точки русла совпадают."}
	var widths := _width_profile(axis, points, float(settings.width_m), settings.get("point_widths", {}))
	if widths.has("error"): return widths
	var river := {"axis": axis, "points": points, "start": float(settings.source_m),
		"finish": float(settings.end_m), "lake": {}, "join": {}, "receiving_lake": {}}
	if river.start < river.finish - 0.001: return {"error": "Исток должен быть выше устья."}
	river.merge(widths)
	var heights := _height_profile(null, river, settings.get("point_levels", {}), false, NAN)
	if heights.has("error"): return heights
	river.merge(heights)
	var fitted := _bank_fit_profile(river, settings.get("bank_fit", PackedVector2Array()))
	if fitted.has("error"): return fitted
	river.merge(fitted, true)
	var area := Rect2(points[0], Vector2.ZERO)
	for point in axis.get_baked_points(): area = area.expand(point)
	river.area = area.grow(float(river.max_width) * 0.5)
	return river


static func _ribbon(axis: Curve2D, widths: Dictionary, padding: float, bank: Curve = null) -> PackedVector2Array:
	if not widths.has("width_curve") and bank == null:
		var shapes := Geometry2D.offset_polyline(axis.get_baked_points(), width_at(widths, 0.0) * 0.5 + padding,
			Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
		return shapes[0] if shapes.size() == 1 else PackedVector2Array()
	var length := axis.get_baked_length()
	var steps := maxi(2, ceili(length / 0.30))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in range(steps + 1):
		var station := length * float(index) / steps
		var center := axis.sample_baked(station, true)
		var tangent := axis.sample_baked(station - 0.20, true).direction_to(axis.sample_baked(station + 0.20, true))
		var extra := bank.sample(station / length) if bank != null else 0.0
		var across := tangent.orthogonal() * (width_at(widths, station) * 0.5 + padding + extra)
		left.append(center + across)
		right.append(center - across)

	var contour := left.duplicate()
	_append_round_cap(contour, axis.sample_baked(length), left[-1])
	right.reverse()
	contour.append_array(right)
	_append_round_cap(contour, axis.sample_baked(0.0), right[-1])
	# Clean up local overlaps on the inside of bends before triangulating.
	var shapes := Geometry2D.merge_polygons(contour, contour)
	if shapes.size() != 1 or Geometry2D.is_polygon_clockwise(shapes[0]): return PackedVector2Array()
	return shapes[0]


static func _append_round_cap(contour: PackedVector2Array, center: Vector2, edge: Vector2) -> void:
	var radius := edge - center
	for index in range(1, 10):
		contour.append(center + radius.rotated(PI * float(index) / 10.0))


static func _mouth_taper(grade: float, z: float) -> float:
	return smoothstep(-grade, MOUTH_SEAM, z)


static func _mouth_section(site, frame: Transform3D, opening_half: float, grade: float,
		axis: Curve2D, widths: Dictionary, z: float) -> Vector2:
	var at: Vector2 = site.coords(frame * Vector3(0.0, 0.0, z))
	var station := axis.get_closest_offset(at)
	var center: Vector2 = axis.sample_baked(station) + site.origin
	var center_x := (frame.affine_inverse() * Vector3(center.x, frame.origin.y, center.y)).x
	var taper := _mouth_taper(grade, z)
	var river_half := width_at(widths, station) * 0.5
	return Vector2(lerpf(center_x, 0.0, taper),
		lerpf(river_half, opening_half + MOUTH_UNDER_WALL, taper))


static func _mouth_apron(site, frame: Transform3D, opening_half: float, grade: float,
		axis: Curve2D, widths: Dictionary) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var rows := ceili((MOUTH_SEAM + grade) / 0.3)
	for index in range(rows + 2):
		var z := 3.0 if index == rows + 1 else lerpf(-grade, MOUTH_SEAM, float(index) / rows)
		var section := _mouth_section(site, frame, opening_half, grade, axis, widths, z)
		var half := section.y + DRAW_MARGIN - MOUTH_UNDER_WALL * _mouth_taper(grade, z)
		left.append(site.coords(frame * Vector3(section.x - half, 0.0, z)))
		right.append(site.coords(frame * Vector3(section.x + half, 0.0, z)))
	right.reverse()
	left.append_array(right)
	return left


static func _render_surface(axis: Curve2D, widths: Dictionary, exclusions: Array[PackedVector2Array],
		fallback: PackedVector2Array, mouth: PackedVector2Array) -> PackedVector2Array:
	# The water continues behind the shore. The host still owns its side of the seam.
	var surface := _ribbon(axis, widths, DRAW_MARGIN)
	if surface.is_empty(): return fallback
	if not mouth.is_empty():
		var merged := Geometry2D.merge_polygons(surface, mouth)
		if merged.size() == 1: surface = merged[0]
	for exclusion in exclusions:
		var pieces := Geometry2D.clip_polygons(surface, exclusion)
		if pieces.size() == 1 and not Geometry2D.is_polygon_clockwise(pieces[0]):
			surface = pieces[0]
			continue
		var main := PackedVector2Array()
		var best_overlap := 0.0
		for piece in pieces:
			if Geometry2D.is_polygon_clockwise(piece): return fallback
			var shared := 0.0
			for common in Geometry2D.intersect_polygons(piece, fallback):
				for i in common.size():
					shared += common[i].cross(common[(i + 1) % common.size()])
			if shared > best_overlap:
				main = piece
				best_overlap = shared
		if main.is_empty(): return fallback
		surface = main
	return surface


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
		var branch := record_profile(site, region, candidates)
		if branch.has("error"):
			return {"profiles": profiles, "error": "%s — %s" % [region.name, branch.error]}
		profiles.append(branch)
		candidates.append(_preview_target(site, region.id, branch))
	return {"profiles": profiles}


static func _preview_target(site, id: String, river: Dictionary) -> Dictionary:
	return _axis_target(site, _water_curve(site, river), site.props.global_transform, id, river.outline)


static func record_profile(site, region: Dictionary, candidates: Array[Dictionary], levels := {}) -> Dictionary:
	var link: Dictionary = region.get("river_join", {})
	var join := resolve(link, candidates)
	if not join.is_empty() and join.target.get("edited_canal", false) and int(link.get("quay_end", 0)) != 0:
		join = _canal_mouth(site, join.target, link.quay_end, region.points_m[-1])
	if not link.is_empty() and join.is_empty():
		return {"error": "Выберите принимающее русло вне сети его притоков."}
	var points: PackedVector2Array = region.points_m.duplicate()
	if not join.is_empty(): points[-1] = join.point
	var settings: Dictionary = region.parameters.duplicate()
	settings.merge(region.native_water)
	var source_host: String = settings.get("source_host", "")
	if not source_host.is_empty():
		for target in candidates:
			if target.id != source_host: continue
			var end: int = settings.get("source_quay_end", 0)
			var intake := _canal_mouth(site, target, end, points[0]) if target.get("edited_canal", false) and end != 0 \
				else snap(points[0], [target], source_host)
			var opening := stone_end(site, intake)
			if intake.is_empty() or (not opening.is_empty() and (opening.end == 0 or (opening.bank.open_ends & opening.end) == 0)):
				return {"error": "Исток должен выходить через открытый торец канала."}
			points[0] = intake.point
			settings.source_water = {"outline": target.outline, "level": intake.level,
				"material": target.material, "host": source_host, "render_shore": target.get("shore", target.outline)}
			if not opening.is_empty(): settings.source_water.opening = opening
			break
		if not settings.has("source_water"): return {"error": "Канал истока отсутствует."}
	return profile(site, points, settings, join, levels)


static func _canal_mouth(site, target: Dictionary, end: int, saved: Vector2) -> Dictionary:
	if Geometry2D.is_point_in_polygon(saved, target.outline):
		var retained := snap(saved, [target], target.id)
		if not retained.is_empty():
			retained.point = saved
			var opening := stone_end(site, retained)
			if not opening.is_empty() and opening.end == end: return retained
	var bank := (target.node as Path3D).get_node("Берега")
	var frame: Transform3D = bank._end_frame(end, target.pose)
	return snap(site.coords(frame.origin), [target], target.id)


static func canal_records(plan: Resource, id: String) -> Array[Dictionary]:
	var affected := {}
	for region: Dictionary in plan.regions:
		if region.get("native_water", {}).get("source_host", "") != id and region.get("river_join", {}).get("host", "") != id:
			continue
		affected[region.id] = region
		for child in dependents(plan, region.id): affected[child.id] = child
	return _ordered_records(affected)


static func stage_canal_rivers(site, plan: Resource, records: Array[Dictionary], target: Dictionary,
		heights: Dictionary, bridges := {}) -> Dictionary:
	return _stage_records(site, plan, records, false, {}, {"target": target, "heights": heights, "bridges": bridges})


static func stage_edit(site, plan: Resource, root: Dictionary, remove: bool) -> Dictionary:
	var id: String = root.id
	var branches := dependents(plan, id)
	if remove and not branches.is_empty():
		return {"error": "К этому руслу привязан приток. Сначала перенесите или уберите его."}
	var records: Array[Dictionary] = [root]
	records.append_array(branches)
	return _stage_records(site, plan, records, remove)


static func level_records(plan: Resource, path: NodePath) -> Array[Dictionary]:
	var affected := {}
	for region: Dictionary in plan.regions:
		var link: Dictionary = region.get("native_water", {})
		if link.is_empty() or path not in [link.get("source_path"), link.get("end_path")]: continue
		affected[region.id] = region
		for child in dependents(plan, region.id): affected[child.id] = child
	return _ordered_records(affected)


static func _ordered_records(affected: Dictionary) -> Array[Dictionary]:
	var ordered: Array[Dictionary] = []
	while not affected.is_empty():
		var before := affected.size()
		for id in affected.keys():
			var region: Dictionary = affected[id]
			if affected.has(region.get("river_join", {}).get("host", "")): continue
			ordered.append(region)
			affected.erase(id)
		if affected.size() == before: return []
	return ordered


static func stage_level(site, plan: Resource, path: NodePath, level: float) -> Dictionary:
	return _stage_records(site, plan, level_records(plan, path), false, {path: level})


static func set_water_level(site, path: NodePath, level: float) -> void:
	var target: Node = site.props.get_node_or_null(path)
	if target == site.terrain:
		var material := site.terrain.ocean_material.duplicate() as ShaderMaterial
		material.set_shader_parameter("sea_level", level)
		site.terrain.ocean_material = material
	elif target is MeshInstance3D:
		var water := target as MeshInstance3D
		var offset := water.to_global(water.get_aabb().position).y - water.global_position.y
		water.global_position.y = level - offset


static func _stage_records(site, plan: Resource, records: Array[Dictionary], remove: bool, levels := {}, canal := {}) -> Dictionary:
	var previous: Array[Node3D] = []
	var changes: Array[Dictionary] = []
	var profiles := {}
	for region in records:
		var old: Node3D = site.find_piece(TAG, region.id)
		if old != null: previous.append(old)
		elif plan.index_of(region.id) >= 0:
			return {"error": "%s — в сцене отсутствует узел русла." % region.name}
		changes.append({"old": old, "new": null})
	var fitting: bool = not remove and not records.is_empty() and records[0].native_water.has("bank_fit")
	var restored := _restore_cuts(site.terrain, previous, fitting) if canal.is_empty() else {"heights": canal.heights}
	if restored.has("error"): return restored
	var heights: Dictionary = restored.heights
	if remove:
		plan.regions.remove_at(plan.index_of(records[0].id))
	else:
		var affected := {}
		for region in records: affected[region.id] = true
		if not canal.is_empty(): affected[canal.target.id] = true
		var installed := targets(site, "")
		var candidates := installed.filter(func(target: Dictionary): return not affected.has(target.id))
		if not canal.is_empty(): candidates.append(canal.target)
		for index in records.size():
			var region := records[index]
			var river := record_profile(site, region, candidates, levels)
			if river.has("error"): return _failed_edit(changes, region.name, river.error)
			profiles[region.id] = river
			var baseline := {}
			if not canal.is_empty():
				baseline = river.duplicate() if _same_reach(region, river) else record_profile(site, region, installed)
				if baseline.has("error"): baseline = {}
				else: baseline.outline = changes[index].old.get_meta(FOOTPRINT, baseline.outline)
			var cut := _stage_cut(site, plan, river, heights, candidates, baseline, canal.get("bridges", {}))
			if cut.has("error"):
				if not cut.has("blocker"): cut.blocker = changes[index].old
				return _failed_edit(changes, region.name, cut.error).merged(cut)
			var material: ShaderMaterial
			if index > 0 or not canal.is_empty():
				var old_water := changes[index].old.get_node_or_null("Вода") as MeshInstance3D
				if old_water != null: material = old_water.material_override as ShaderMaterial
			var node := make_node(site, region.id, river, cut, material)
			if node == null: return _failed_edit(changes, region.name, "Не удалось создать поверхность воды.")
			changes[index].new = node
			candidates.append(_node_target(site, node, region.id))
			var next := region.duplicate(true)
			next.points_m = river.points
			var bounds_parameters: Dictionary = next.parameters.merged({"width_m": river.max_width, "shore_m": river.max_shore}, true)
			next.bounds = Math.river_bounds(river.points, bounds_parameters, site.extent)
			next.native_water = {"source_m": river.start, "end_m": river.finish,
				"source_path": river.lake.get("path", NodePath()),
				"end_path": river.receiving_lake.get("path", NodePath())}
			if river.authored_lake_ends: next.native_water.authored_lake_ends = true
			if river.has("outlet_m"): next.native_water.outlet_m = river.outlet_m
			if river.has("point_levels"): next.native_water.point_levels = river.point_levels.duplicate()
			if river.has("bank_fit"): next.native_water.bank_fit = river.bank_fit
			if not river.point_widths.is_empty(): next.native_water.point_widths = river.point_widths.duplicate()
			if not river.point_depths.is_empty(): next.native_water.point_depths = river.point_depths.duplicate()
			if not river.point_shores.is_empty(): next.native_water.point_shores = river.point_shores.duplicate()
			if river.lake.has("host"): next.native_water.source_host = river.lake.host
			if river.lake.has("opening"): next.native_water.source_quay_end = river.lake.opening.end
			if int(river.quay_end) != 0:
				next.river_join.quay_end = river.quay_end
				next.river_join.fraction = river.join.fraction
			var plan_index: int = plan.index_of(next.id)
			if plan_index < 0: plan.regions.append(next)
			else: plan.regions[plan_index] = next
	plan.upgrade_local_layers()
	var errors: Array[String] = plan.validation_errors(site.extent)
	if not errors.is_empty(): return _failed_edit(changes, "Вода", errors[0])
	return {"changes": changes, "transaction": _terrain_transaction(site.terrain, heights), "profiles": profiles,
		"branches": maxi(0, records.size() - 1)}


static func _failed_edit(changes: Array[Dictionary], title: String, message: String) -> Dictionary:
	for change in changes:
		if change.new != null: change.new.free()
	return {"error": "%s — %s" % [title, message]}


static func _restore_cuts(terrain: Terrain3D, previous: Array[Node3D], preserve_sculpted := false) -> Dictionary:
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
		var original := current
		for layer: Vector2 in layers:
			if not is_equal_approx(current, layer.x):
				if not preserve_sculpted or not is_finite(original):
					return {"error": "Высота дна изменилась после выемки. Сеть русел сохранена в прежнем виде."}
				# Keep newer terrain as the baseline. Dig again only inside the new cut.
				current = original
				break
			current = layer.y
		if current != original: heights[cell] = current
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


static func _same_reach(region: Dictionary, river: Dictionary) -> bool:
	var points: PackedVector2Array = region.points_m
	var water: Dictionary = region.native_water
	if points.size() != river.points.size() or not is_equal_approx(water.source_m, river.start) \
			or not is_equal_approx(water.end_m, river.finish):
		return false
	for index in points.size():
		if not points[index].is_equal_approx(river.points[index]): return false
	return true


static func _stage_cut(site, plan: Resource, profile_data: Dictionary, heights: Dictionary,
		candidates: Array[Dictionary], baseline := {}, bridges := {}) -> Dictionary:
	var terrain: Terrain3D = site.terrain
	var data := terrain.data
	var spacing := terrain.vertex_spacing
	var axis: Curve2D = profile_data.axis
	var river: PackedVector2Array = profile_data.outline
	var join: Dictionary = profile_data.join
	var host_outline: PackedVector2Array = join.target.outline if not join.is_empty() else PackedVector2Array()
	var lake: Dictionary = profile_data.lake
	var lake_outline: PackedVector2Array = lake.get("outline", PackedVector2Array())
	var lake_bounds: Rect2 = lake.get("bounds", Rect2())
	var receiving: Dictionary = profile_data.receiving_lake
	var receiving_outline: PackedVector2Array = receiving.get("outline", PackedVector2Array())
	var receiving_bounds: Rect2 = receiving.get("bounds", Rect2())
	var shore_width: float = profile_data.max_shore
	var protected := protected_bank(profile_data)
	if protected.is_empty(): return {"error": "Берега пересекаются. Разведите точки русла."}
	var exclusion := conflict_detail(site, plan, protected, profile_data, bridges,
		protected_bank(baseline) if not baseline.is_empty() else PackedVector2Array())
	if not exclusion.is_empty(): return exclusion
	for other in candidates:
		if not join.is_empty() and other.id == join.target.id: continue
		if other.id == lake.get("host", ""): continue
		var overlap := Geometry2D.intersect_polygons(protected, other.outline)
		if not overlap.is_empty():
			return {"error": "Русло пересекает другую воду. Выберите одну линию для примыкания в конце.",
				"blocker": other.get("node"), "outline": other.outline, "point": overlap[0][0], "label": "Существующее русло"}
	var banks := _bank_support_issue(site, profile_data, heights, baseline)
	if not banks.is_empty(): return banks
	var bounds := Rect2(river[0], Vector2.ZERO)
	for point in river: bounds = bounds.expand(point)
	bounds = bounds.grow(shore_width + spacing)
	var mouth_local: Transform3D
	var mouth_span: float = profile_data.get("mouth_half", 0.0)
	var mouth_grade: float = profile_data.get("mouth_grade", 0.0)
	if mouth_span > 0.0:
		var frame: Transform3D = profile_data.mouth_frame
		mouth_local = frame.affine_inverse()
		bounds = bounds.merge((profile_data.mouth_bounds as Rect2).grow(shore_width + spacing))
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
			var half := width_at(profile_data, offset) * 0.5
			var mouth_blend := 0.0
			var bank_width := section_at(profile_data, "shore", offset)
			var softness := smoothstep(BANK, DEFAULT_SHORE, bank_width)
			var depth := section_at(profile_data, "depth", offset)
			var level := level_at(profile_data, offset)
			if mouth_span > 0.0:
				var local := mouth_local * Vector3(world.x, 0.0, world.y)
				mouth_blend = _mouth_taper(mouth_grade, local.z) * (1.0 - smoothstep(1.4, 2.8, local.z))
				if mouth_blend > 0.0:
					# Blend the cross-section before cutting. Two overlapping cuts leave a kink where they meet.
					distance = lerpf(distance, absf(local.x), mouth_blend)
					half = lerpf(half, mouth_span + MOUTH_UNDER_WALL, mouth_blend)
					bank_width = lerpf(bank_width, BANK, mouth_blend)
					depth = lerpf(depth, minf(depth, 0.55), mouth_blend)
					level = lerpf(level, float(profile_data.mouth_level), mouth_blend)
			if distance >= half + bank_width: continue
			var pos := Vector3(world.x, 0, world.y)
			var original := _height_at_cell(terrain, cell, heights)
			if not is_finite(original) or data.get_control_hole(pos):
				return {"error": "Русло требует сплошного региона Terrain3D без отверстий."}
			var in_lake := not lake_outline.is_empty() and Geometry2D.is_point_in_polygon(point, lake_outline)
			var lake_fade := smoothstep(-0.35, 0.55, float(lake.level) - original) if lake_bounds.has_point(world) else 0.0
			if not receiving_outline.is_empty() and Geometry2D.is_point_in_polygon(point, receiving_outline):
				in_lake = true
			if receiving_bounds.has_point(world):
				lake_fade = maxf(lake_fade, smoothstep(-0.35, 0.55, float(receiving.level) - original))
			var in_host := not host_outline.is_empty() and Geometry2D.is_point_in_polygon(point, host_outline)
			# Preserve the wetted host except where the stone inlet is eased.
			var preserve := (in_lake or in_host) and original < level - 0.05
			if preserve and mouth_blend <= 0.0: continue
			var shelf_fraction := lerpf(0.65, 0.18, softness)
			var edge_fraction := lerpf(0.13, 0.09, softness)
			var depth_fraction := lerpf(1.0, edge_fraction, smoothstep(half * shelf_fraction, half, distance))
			var floor := level - depth * depth_fraction
			if distance > half:
				floor = lerpf(floor, original, smoothstep(half, half + bank_width, distance))
			floor = lerpf(floor, original, lake_fade * (1.0 - mouth_blend))
			var after := minf(original, floor)
			if not is_equal_approx(original, after):
				_add_change(patch, cell, original, after)
	for index in patch.cells.size():
		heights[Vector2i(patch.cells[index])] = patch.after[index]
	return patch


static func conflict(site, plan: Resource, outline: PackedVector2Array, river: Dictionary) -> String:
	return conflict_detail(site, plan, outline, river).get("error", "")


static func conflict_detail(site, plan: Resource, outline: PackedVector2Array, river: Dictionary,
		bridges := {}, old_outline := PackedVector2Array()) -> Dictionary:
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
			var overlap := Geometry2D.intersect_polygons(outline, shape)
			if not overlap.is_empty():
				return {"error": "Берег пересекает «%s». Передвиньте русло или подготовьте мост." % region.name,
					"label": region.name, "outline": shape, "point": overlap[0][0]}
	for piece in site.props.get_children():
		var terrace: Dictionary = piece.get_meta(&"_ember_terrace_piece", {})
		if not terrace.is_empty():
			var shapes := Geometry2D.offset_polyline(terrace.points, 1.25, Geometry2D.JOIN_SQUARE, Geometry2D.END_SQUARE)
			if not shapes.is_empty() and not Geometry2D.intersect_polygons(outline, shapes[0]).is_empty():
				return {"error": "Русло пересекает стену или лестницу. Освободите проход.",
					"blocker": piece, "outline": shapes[0]}
		var original_ends: PackedVector2Array = piece.get_meta(&"_ember_bridge_axes", PackedVector2Array())
		if original_ends.is_empty(): continue
		var bridge: Node3D = bridges.get(piece, piece)
		var ends: PackedVector2Array = bridge.get_meta(&"_ember_bridge_axes", PackedVector2Array())
		for index in ends.size():
			var clearance := _polygon_clearance(ends[index], outline)
			if clearance >= 1.35: continue
			if not old_outline.is_empty() and index < original_ends.size() \
					and clearance >= _polygon_clearance(original_ends[index], old_outline) - 0.005:
				continue
			return {"error": "Выемка затрагивает въезд на мост.",
				"blocker": piece, "point": ends[index], "label": "Въезд на мост · %s" % piece.name}
		if ends.size() != 2: continue
		var line: PackedVector2Array = river.axis.get_baked_points()
		var at: Vector3 = site.props.to_global(bridge.position) if bridge != piece else piece.global_position
		for index in range(line.size() - 1):
			var crossing: Variant = Geometry2D.segment_intersects_segment(ends[0], ends[1], line[index], line[index + 1])
			if crossing != null and level_at(river, river.axis.get_closest_offset(crossing)) >= at.y - 0.08:
				return {"error": "Уровень воды слишком высок для моста.",
					"blocker": piece, "point": crossing, "label": "Настил моста"}
	return {}


static func _polygon_clearance(point: Vector2, polygon: PackedVector2Array) -> float:
	var distance := INF
	for index in polygon.size():
		var at := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index+1) % polygon.size()])
		distance = minf(distance, point.distance_squared_to(at))
	var separation := sqrt(distance)
	return -separation if Geometry2D.is_point_in_polygon(point, polygon) else separation


static func _check_bank_support(site, river: Dictionary, heights: Dictionary) -> String:
	return _bank_support_issue(site, river, heights, {}).get("error", "")


static func _bank_support_issue(site, river: Dictionary, heights: Dictionary, baseline: Dictionary) -> Dictionary:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var end_skip := width_at(river, length) if not river.join.is_empty() else 0.0
	var station := minf(width_at(river, 0.0), length * 0.25)
	var terrain: Terrain3D = site.terrain
	while station < length - end_skip:
		var center := axis.sample_baked(station)
		var y := level_at(river, station)
		var edges := _bank_edges(site, river, station, heights)
		for edge in edges.size():
			var at := edges[edge]
			if _bank_in_canal_apron(river, at, station): continue
			var ground: float = site.surface_height(Vector3(at.x, 0, at.y), heights)
			if river.has("sea_station") and y <= float(river.finish) + 0.035 and is_finite(ground) and ground <= river.finish:
				continue
			if not is_finite(ground) or ground < y - 0.04:
				if not baseline.is_empty() and is_finite(ground):
					var old_axis: Curve2D = baseline.axis
					var old_station := old_axis.get_closest_offset(center)
					var old_forward := old_axis.sample_baked(old_station - 0.20).direction_to(old_axis.sample_baked(old_station + 0.20))
					var old_across := old_forward.orthogonal() * (width_at(baseline, old_station) * 0.5 + section_at(baseline, "shore", old_station))
					var old_at: Vector2 = old_axis.sample_baked(old_station) + old_across * (-1.0 if edge == 0 else 1.0) + site.origin
					var old_level := level_at(baseline, old_station)
					var old_ground := terrain.data.get_surface_height(Vector3(at.x, 0, at.y))
					# Keep an existing low bank only where the edit leaves its bank, water and ground intact.
					if old_at.distance_to(at) <= terrain.vertex_spacing * 0.25 and y <= old_level + 0.005 \
							and is_finite(old_ground) and old_ground < old_level - 0.04 and ground >= old_ground - 0.001:
						continue
				return {"error": "Берег у %.1f, %.1f на высоте %.2f м, вода на %.2f м. Опустите ближайшую точку русла или поднимите этот берег." % [at.x, at.y, ground, y],
					"point": at - site.origin, "label": "Низкий берег"}
		station += 0.5
	return {}


static func _bank_edges(site, river: Dictionary, station: float, heights: Dictionary) -> PackedVector2Array:
	var axis: Curve2D = river.axis
	var center := axis.sample_baked(station)
	var world: Vector2 = center + site.origin
	var spacing: float = site.terrain.vertex_spacing
	var ground := _height_at_cell(site.terrain, Vector2i((world / spacing).round()), heights)
	for lake: Dictionary in [river.lake, river.receiving_lake]:
		var outline: PackedVector2Array = lake.get("outline", PackedVector2Array())
		var bounds: Rect2 = lake.get("bounds", Rect2())
		var sea: bool = river.has("sea_station") and lake.get("path", NodePath()) == river.receiving_lake.get("path", NodePath())
		if (sea and station >= river.sea_station) \
				or (not sea and bounds.has_point(world) and ground < lake.level - 0.01) \
				or (not outline.is_empty() and Geometry2D.is_point_in_polygon(center, outline)):
			return PackedVector2Array()
	var forward := axis.sample_baked(station - 0.20).direction_to(axis.sample_baked(station + 0.20))
	var across := forward.orthogonal() * (width_at(river, station) * 0.5 + section_at(river, "shore", station))
	return PackedVector2Array([world - across, world + across])


static func _bank_in_canal_apron(river: Dictionary, point: Vector2, station: float) -> bool:
	if not river.has("mouth_frame"): return false
	var frame: Transform3D = river.mouth_frame
	var local := frame.affine_inverse() * Vector3(point.x, frame.origin.y, point.y)
	return local.z >= -float(river.mouth_grade) and local.z <= 3.0 \
		and absf(local.x) <= float(river.mouth_half) + MOUTH_UNDER_WALL + section_at(river, "shore", station)


static func fit_to_banks(site, river: Dictionary, heights: Dictionary) -> Dictionary:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var end_skip := width_at(river, length) if not river.join.is_empty() else 0.0
	var locked_end: bool = not river.join.is_empty() or not river.receiving_lake.is_empty()
	var finish: float = river.finish
	var sea_station: float = river.get("sea_station", length)
	var stations := PackedFloat32Array([0.0])
	var fitting := PackedFloat32Array([river.start])
	var changed := false
	var station := minf(width_at(river, 0.0), length * 0.25)
	while station < sea_station:
		var original := level_at(river, station)
		var limit := original
		var low_bank := Vector2.INF
		var edges := _bank_edges(site, river, station, heights) if station < length - end_skip else PackedVector2Array()
		for edge in edges:
			if _bank_in_canal_apron(river, edge, station): continue
			var ground: float = site.surface_height(Vector3(edge.x, 0.0, edge.y), heights)
			if not is_finite(ground):
				return {"error": "У берега нет сплошного рельефа.", "point": edge - site.origin, "label": "Нет опоры"}
			var cap := ground - 0.025
			if river.has("sea_station") or (locked_end and ground >= finish - 0.04): cap = maxf(cap, finish)
			if ground < original - 0.04 and cap < limit:
				limit = cap
				low_bank = edge - site.origin
		if limit < original - 0.005:
			if locked_end and limit < finish - 0.001:
				return {"error": "Здесь берег ниже уровня стыка (%.2f м). Поднимите отмеченный берег или измените линию русла." % finish,
					"point": low_bank, "label": "Берег ниже стыка"}
			if locked_end: limit = maxf(limit, finish)
			changed = true
			var blend := maxf(2.0, width_at(river, station) * 1.5)
			for index in range(stations.size() - 1, 0, -1):
				var distance := station - stations[index]
				if distance >= blend: break
				var old := level_at(river, stations[index])
				var adjusted := lerpf(old, limit, 1.0 - smoothstep(0.0, blend, distance))
				fitting[index] = minf(fitting[index], adjusted)
		stations.append(station)
		fitting.append(limit)
		station += 0.5
	if not changed: return {}
	var knots := PackedVector2Array()
	var previous: float = river.start
	for index in range(1, stations.size()):
		previous = minf(previous, fitting[index])
		knots.append(Vector2(stations[index] / length, previous))
	if sea_station < length - 0.01 and sea_station > stations[-1]:
		knots.append(Vector2(sea_station / length, finish))
	return {"bank_fit": knots, "end_m": finish if locked_end else minf(previous, finish)}


static func _bank_fit_profile(river: Dictionary, knots: PackedVector2Array) -> Dictionary:
	if knots.is_empty(): return {}
	var stations := PackedFloat32Array([0.0])
	var heights := PackedFloat32Array([river.start])
	for knot in knots:
		if not knot.is_finite() or knot.x <= stations[-1] or knot.x >= 1.0:
			return {"error": "Не удалось прочитать подогнанный профиль воды."}
		stations.append(knot.x)
		heights.append(clampf(knot.y, river.finish, heights[-1]))
	stations.append(1.0)
	heights.append(river.finish)
	var axis: Curve2D = river.axis
	return {"bank_fit": knots, "height_curve": _river_height_curve(stations, heights, 1.0, false, false),
		"height_length": axis.get_baked_length()}


static func _empty_patch(spacing: float) -> Dictionary:
	return {"spacing": spacing, "cells": PackedVector2Array(),
		"before": PackedFloat32Array(), "after": PackedFloat32Array()}


static func _add_change(patch: Dictionary, cell: Vector2i, before: float, after: float) -> void:
	if is_equal_approx(before, after): return
	patch.cells.append(Vector2(cell))
	patch.before.append(before)
	patch.after.append(after)


static func _marine_join_station(site, river: Dictionary) -> float:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var station := length - 0.25
	var sea_level: float = river.finish
	# Find where both banks are already under the sea. Sample beyond the carved bed.
	while station > length * 0.35:
		var width := width_at(river, station)
		var shoulder := width * 0.5 + float(river.shore) + 0.5
		var center: Vector2 = axis.sample_baked(station) + site.origin
		var across := axis.sample_baked(station - 0.25).direction_to(axis.sample_baked(station + 0.25)).orthogonal() * shoulder
		for side in [-1.0, 1.0]:
			var at := center + across * float(side)
			var ground: float = site.terrain.data.get_surface_height(Vector3(at.x, sea_level, at.y))
			if not is_finite(ground) or ground >= sea_level - 0.03:
				return minf(length, station + maxf(1.0, width * 0.6))
		station -= 0.5
	return length


static func _height_profile(site, river: Dictionary, point_levels: Dictionary, marine: bool, old_outlet: float) -> Dictionary:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var last: float = _marine_join_station(site, river) if marine else length
	var points: PackedVector2Array = river.points
	var stations := PackedFloat32Array([0.0])
	var heights := PackedFloat32Array([river.start])
	var saved := {}
	if marine and is_finite(old_outlet):
		if old_outlet < river.finish - 0.001 or old_outlet > river.start + 0.001:
			return {"error": "Уровень перед морем должен быть между морем и истоком (%.2f–%.2f м)." % [river.finish, river.start]}
	for index in range(1, points.size() - 1):
		var station := axis.get_closest_offset(points[index])
		var height: float = point_levels.get(index, NAN)
		if point_levels.has(index):
			# Keep an authored point while moving it offshore, where the sea takes over.
			if not is_finite(height): return {"error": "Недопустимая высота точки %d." % (index + 1)}
			saved[index] = height
		elif marine and index == points.size() - 2 and is_finite(old_outlet):
			height = old_outlet
		if not is_finite(height) or station <= stations[-1] + 0.01 or station >= last - 0.05: continue
		if height > heights[-1] + 0.001 or height < river.finish - 0.001:
			return {"error": "Точка %d должна быть между %.2f и %.2f м, чтобы вода текла вниз." % [index + 1, river.finish, heights[-1]]}
		stations.append(station)
		heights.append(height)
	stations.append(last)
	heights.append(river.finish)
	var curve := _river_height_curve(stations, heights, last, river.lake.is_empty(),
		not marine and river.join.is_empty() and river.receiving_lake.is_empty())
	var result := {"height_curve": curve, "height_length": last, "point_levels": saved}
	if marine:
		result.sea_station = last
		if is_finite(old_outlet): result.outlet_m = old_outlet
	return result


static func _river_height_curve(stations: PackedFloat32Array, heights: PackedFloat32Array,
		length: float, start_tangent: bool, end_tangent: bool) -> Curve:
	var slope := PackedFloat32Array()
	for index in heights.size() - 1:
		slope.append((heights[index + 1] - heights[index]) * length / (stations[index + 1] - stations[index]))
	var curve := Curve.new()
	curve.min_value = minf(-1.0, heights[-1] - 0.1)
	curve.max_value = maxf(1.0, heights[0] + 0.1)
	for index in heights.size():
		var tangent := 0.0
		if index == 0 and start_tangent: tangent = slope[0]
		if index == heights.size() - 1 and end_tangent: tangent = slope[-1]
		if index > 0 and index < heights.size() - 1:
			var a := slope[index - 1]
			var b := slope[index]
			if a * b > 0.0:
				var before := stations[index] - stations[index - 1]
				var after := stations[index + 1] - stations[index]
				tangent = (3.0 * (before + after)) / ((before + 2.0 * after) / a + (2.0 * before + after) / b)
		curve.add_point(Vector2(stations[index] / length, heights[index]), tangent, tangent)
	return curve


static func level_at(river: Dictionary, offset: float) -> float:
	var axis: Curve2D = river.axis
	var length := axis.get_baked_length()
	var settle := minf(length * 0.25, float(river.width) * 0.75)
	var source_settle := settle if not river.lake.is_empty() else 0.0
	if river.has("height_curve"):
		return (river.height_curve as Curve).sample(clampf(offset / float(river.height_length), 0.0, 1.0))
	return lerpf(float(river.start), float(river.finish),
		clampf((offset - source_settle) / (length - settle - source_settle), 0.0, 1.0))


static func make_node(site, id: String, river: Dictionary, cut: Dictionary, keep_material: ShaderMaterial = null) -> Path3D:
	var mesh := _surface_mesh(site, river)
	if mesh == null: return null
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
	var clipmap: Dictionary = river.clipmap
	if not clipmap.is_empty():
		var bounds: Rect2 = clipmap.bounds
		material.set_shader_parameter("river_clipmap_cutout", Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))
		material.set_shader_parameter("river_clipmap_level", clipmap.level)
	else:
		material.set_shader_parameter("river_clipmap_cutout", Vector4.ZERO)
	if river.join.is_empty() and river.lake.is_empty():
		material.set_shader_parameter("wave_height", 0.015)
		material.set_shader_parameter("visible_depth", float(river.depth) + 1.2)
	if keep_material == null or not material.has_meta(&"_ember_river_preview_style"):
		configure_river_preview(material)
	var path := Path3D.new()
	path.name = "Река_" + id.get_slice("_", 1)
	path.set_meta(TAG, id)
	path.set_meta(CUT, cut)
	path.set_meta(FOOTPRINT, river.outline)
	path.curve = _water_curve(site, river)
	var water := MeshInstance3D.new()
	water.name = "Вода"
	water.mesh = mesh
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	path.add_child(water)
	return path


static func _surface_mesh(site, river: Dictionary, pose := Transform3D.IDENTITY) -> ArrayMesh:
	var outline: PackedVector2Array = river.surface
	var indices := Geometry2D.triangulate_polygon(outline)
	if indices.is_empty(): return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertices := {}
	for i in range(0, indices.size(), 3):
		_add_surface_triangle(site, river, surface, outline[indices[i]], outline[indices[i + 1]], outline[indices[i + 2]], pose, vertices)
	return surface.commit()


static func _add_surface_triangle(site, river: Dictionary, surface: SurfaceTool, a: Vector2, b: Vector2, c: Vector2,
		pose: Transform3D, vertices: Dictionary) -> void:
	var triangle_bounds := Rect2(a, Vector2.ZERO).expand(b).expand(c)
	var mouth_bounds: Rect2 = river.get("mouth_bounds", Rect2())
	if river.has("height_curve") or (mouth_bounds.has_area() and mouth_bounds.intersects(triangle_bounds)):
		# Long triangles at a graded reach or an opening need intermediate heights.
		var ab := a.distance_squared_to(b)
		var bc := b.distance_squared_to(c)
		var ca := c.distance_squared_to(a)
		if maxf(ab, maxf(bc, ca)) > 2.25:
			if bc > ab and bc >= ca:
				_add_surface_triangle(site, river, surface, b, c, a, pose, vertices)
				return
			if ca > ab and ca > bc:
				_add_surface_triangle(site, river, surface, c, a, b, pose, vertices)
				return
			var middle := (a + b) * 0.5
			_add_surface_triangle(site, river, surface, a, middle, c, pose, vertices)
			_add_surface_triangle(site, river, surface, middle, b, c, pose, vertices)
			return
	if (b - a).cross(c - a) < 0.0:
		var swap := b
		b = c
		c = swap
	for point in [a, b, c]:
		if not vertices.has(point): vertices[point] = pose * _surface_point(site, river, point)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(vertices[point])


static func configure_river_preview(material: ShaderMaterial) -> void:
	# The authoring shader reads the rendered floor. At sharp bends this can
	# place its stationary shore foam across the river. Play mode binds flow foam separately.
	material.set_shader_parameter("foam_strength", 0.0)
	material.set_shader_parameter("refraction_strength", 0.004)
	material.set_shader_parameter("shore_width", 0.24)
	material.set_shader_parameter("wave_length", 2.8)
	material.set_shader_parameter("ripple_scale", 1.45)
	material.set_meta(&"_ember_river_preview_style", true)


static func _surface_point(site, river: Dictionary, point: Vector2) -> Vector3:
	for lake: Dictionary in [river.lake, river.receiving_lake]:
		var shore_of_lake: PackedVector2Array = lake.get("render_shore", lake.get("outline", PackedVector2Array()))
		for index in shore_of_lake.size():
			var edge := Geometry2D.get_closest_point_to_segment(point, shore_of_lake[index], shore_of_lake[(index + 1) % shore_of_lake.size()])
			if point.distance_squared_to(edge) <= 0.000004:
				var world: Vector2 = point + site.origin
				return site.props.to_local(Vector3(world.x, lake.level, world.y))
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
	if river.has("mouth_frame"):
		var frame: Transform3D = river.mouth_frame
		var world: Vector2 = point + site.origin
		var local := frame.affine_inverse() * Vector3(world.x, frame.origin.y, world.y)
		var weight := _mouth_taper(float(river.mouth_grade), local.z) * (1.0 - smoothstep(1.4, 2.8, local.z))
		if weight > 0.0:
			var axis: Curve2D = river.axis
			var height := level_at(river, axis.get_closest_offset(point))
			return site.props.to_local(Vector3(world.x, lerpf(height, river.mouth_level, weight), world.y))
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
