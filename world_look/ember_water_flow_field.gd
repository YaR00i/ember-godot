extends RefCounted
## A world-space velocity texture shared by every water surface in the scene.

const Water = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Ownership = preload("res://world_look/ember_water_surface_ownership.gd")
const STEP := 0.16

var bounds: Rect2
var ribbons: Array[Dictionary] = []
var texture: ImageTexture
var lake_transition_texture: ImageTexture
var images_to_bake: Array[Image]
var terrain: Terrain3D
var targets: Array[Dictionary]
var origin: Vector2
var lake_surfaces: Array[Dictionary] = []
var terrain_lake: Dictionary
var river_ownership := {}
var marine_outlets := {}


func build(site, targets_for_map: Array[Dictionary], lakes: Array[MeshInstance3D], prepared = null, baking := false) -> void:
	ribbons.clear()
	lake_surfaces.clear()
	bounds = Rect2()
	terrain = site.terrain
	targets = targets_for_map
	origin = site.origin
	terrain_lake = Water._clipmap(site)
	var plan: Resource = site.read_plan()
	var canal_inlets := {}
	for region: Dictionary in plan.regions:
		var join := Water.resolve(region.get("river_join", {}), targets)
		if join.is_empty() or not str(join.target.id).begins_with("@/"): continue
		var canal_id: String = join.target.id
		var fraction: float = join.fraction
		var prior: float = canal_inlets.get(canal_id, fraction)
		if absf(fraction - 0.5) >= absf(prior - 0.5): canal_inlets[canal_id] = fraction
	for target in targets:
		var axis: Curve2D = target.axis
		var node: Path3D = target.node
		var plan_index: int = plan.index_of(target.id)
		var settings: Dictionary = plan.regions[plan_index].get("parameters", {}) if plan_index >= 0 else {}
		var width := float(settings.get("width_m", node.get_meta(Water.LEGACY, 2.9)))
		var record: Dictionary = plan.regions[plan_index] if plan_index >= 0 else {}
		var water: Dictionary = record.get("native_water", {})
		var source: NodePath = water.get("source_path", NodePath())
		var end: NodePath = water.get("end_path", NodePath())
		# Previously saved rivers may lack an explicit receiving lake path.
		if plan_index >= 0 and end.is_empty() and record.get("river_join", {}).is_empty():
			end = Water.lake_at(site, axis.sample_baked(axis.get_baked_length())).get("path", NodePath())
		var lake_source := lake_for_path(site, source)
		var lake_end := lake_for_path(site, end)
		var flow := float(settings.get("flow", 0.85 if plan_index >= 0 else 0.58))
		var direction := 1.0 if float(canal_inlets.get(target.id, 0.0)) <= 0.5 else -1.0
		var length_m := axis.get_baked_length()
		var stride := ceili(length_m / 0.45)
		var points := PackedVector2Array()
		for step in range(stride + 1):
			points.append(axis.sample_baked(length_m * float(step) / stride) + site.origin)
		var area := Rect2(points[0], Vector2.ZERO)
		for point in points: area = area.expand(point)
		# Keep a slow approach from farther back and from both shoulders of the lake.
		var lake_reach := maxf(8.0, width * 5.0)
		area = area.grow(maxf(width * 0.55, 1.0) + (lake_reach if not lake_source.is_empty() or not lake_end.is_empty() else 2.1))
		bounds = area if ribbons.is_empty() else bounds.merge(area)
		ribbons.append({"id": target.id, "points": points, "area": area, "width": width,
			"flow": clampf(flow, 0.0, 2.5), "direction": direction,
			"source_fan": lake_fan(axis, lake_source, width, true),
			"end_fan": lake_fan(axis, lake_end, width, false), "lake_reach": lake_reach})
	for lake in lakes:
		lake_surfaces.append({"outline": Water._outline_of_water(site, lake, lake.global_transform, {}),
			"level": lake.to_global(lake.get_aabb().position).y})
		var box := lake.global_transform * lake.get_aabb()
		var area := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(0.5)
		bounds = bounds.merge(area) if bounds.has_area() else area
	if not bounds.has_area():
		bounds = Rect2(Vector2.ZERO, Vector2.ONE)
	if prepared != null:
		lake_transition_texture = ImageTexture.create_from_image(prepared.transition_image)
		texture = ImageTexture.create_from_image(prepared.flow_image)
		return
	var spacing := maxf(STEP, maxf(bounds.size.x, bounds.size.y) / 1024.0)
	var size := Vector2i((bounds.size / spacing).ceil()).max(Vector2i.ONE)
	var pixel := bounds.size / Vector2(size)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBAF)
	var transition := Image.create_empty(size.x, size.y, false, Image.FORMAT_RF)
	for y in size.y:
		for x in size.x:
			var at := bounds.position + (Vector2(x,y) + Vector2(0.5,0.5)) * pixel
			var sample := current_at(at)
			var floor_height := terrain.data.get_surface_height(Vector3(at.x, 0.0, at.y))
			image.set_pixel(x, y, Color(sample.x, sample.y, floor_height if is_finite(floor_height) else 10000.0, sample.z))
			transition.set_pixel(x, y, Color(sample.w, 0, 0))
	if baking: images_to_bake.assign([image, transition])
	lake_transition_texture = ImageTexture.create_from_image(transition)
	texture = ImageTexture.create_from_image(image)


func lake_for_path(site, path: NodePath) -> Dictionary:
	if path.is_empty(): return {}
	if site.props.get_node_or_null(path) == terrain: return Water._clipmap(site)
	var mesh := site.props.get_node_or_null(path) as MeshInstance3D
	if mesh == null: return {}
	return {"outline": Water._outline_of_water(site, mesh, mesh.global_transform, {}),
		"level": mesh.to_global(mesh.get_aabb().position).y}


func lake_fan(axis: Curve2D, lake: Dictionary, width: float, from_lake: bool) -> Dictionary:
	if lake.is_empty(): return {}
	var length := axis.get_baked_length()
	var end := 0.0 if from_lake else length
	var direction := 1.0 if from_lake else -1.0
	var at := axis.sample_baked(end) + origin
	var inward := at.direction_to(axis.sample_baked(end + direction * minf(1.0, length)) + origin)
	var outline: PackedVector2Array = lake.get("outline", PackedVector2Array())
	var across := inward.orthogonal() * width * 0.85
	var wet_station := 0.0
	for step in range(1, ceili(minf(length, width * 4.0) / 0.25)):
		var station := step * 0.25
		var center := axis.sample_baked(end + station * direction) + origin
		var both_wet := true
		for side in [-1.0, 1.0]:
			var sample: Vector2 = center + across * float(side)
			if not outline.is_empty():
				both_wet = both_wet and Geometry2D.is_point_in_polygon(sample - origin, outline)
			else:
				var depth: float = lake.level - terrain.data.get_surface_height(Vector3(sample.x, 0.0, sample.y))
				both_wet = both_wet and depth > 0.03
		if not both_wet: break
		wet_station = station
	at = axis.sample_baked(end + wet_station * direction) + origin
	return {"at": at, "inward": inward, "from_lake": from_lake, "level": lake.level}


func velocity_at(at: Vector2) -> Vector2:
	var sample := current_at(at)
	return Vector2(sample.x, sample.y)


func current_at(at: Vector2) -> Vector4:
	var sum := Vector2.ZERO
	var total_weight := 0.0
	var lake_transition := 0.0
	for ribbon in ribbons:
		if not ribbon.area.has_point(at): continue
		var nearest := INF
		var heading := Vector2.ZERO
		var along_end := 0.0
		var points: PackedVector2Array = ribbon.points
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			var line := b - a
			var fraction := (at - a).dot(line) / maxf(line.length_squared(), 0.000001)
			var distance := (at - a - line * clampf(fraction, 0.0, 1.0)).length_squared()
			if distance >= nearest: continue
			nearest = distance
			heading = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 2, 0)]).normalized()
			along_end = maxf(-fraction, 0.0) * line.length() if i == 1 else 0.0
			if i == points.size() - 1: along_end = maxf(along_end, (fraction - 1.0) * line.length())
		var half_width := maxf(float(ribbon.width) * 0.5, 0.35)
		var fan: Dictionary = ribbon.source_fan
		if fan.is_empty() or (not ribbon.end_fan.is_empty()
				and at.distance_squared_to(ribbon.end_fan.at) < at.distance_squared_to(fan.at)):
			fan = ribbon.end_fan
		var lateral := sqrt(maxf(nearest - along_end * along_end, 0.0))
		if not fan.is_empty():
			var into_river: Vector2 = fan.inward
			var relative: Vector2 = at - fan.at
			var longitudinal := relative.dot(into_river)
			var across := relative.dot(into_river.orthogonal())
			var reach: float = ribbon.lake_reach
			# The throat and both sides are one continuous fan.
			var openness := 1.0 - smoothstep(-reach * 0.63, half_width * 5.0, longitudinal)
			var width := half_width * (1.0 + 3.10 * openness)
			var side_fade := 0.75 + half_width * 2.65 * openness
			var weight_at_axis := smoothstep(-reach, -reach * 0.12, longitudinal)
			var weight_across := 1.0 - smoothstep(width * 0.48, width + side_fade, absf(across))
			var turn := across * openness / maxf(half_width * 2.0, 0.6)
			var converge := into_river - into_river.orthogonal() * turn
			var fan_heading := converge.normalized() * (1.0 if fan.from_lake else -1.0)
			var channel_weight := (1.0 - smoothstep(half_width * 0.75, half_width + 0.75, lateral)) \
				* (1.0 - smoothstep(0.0, 2.1, along_end))
			var fan_mix := 1.0 - smoothstep(-half_width * 0.35, half_width * 1.4, longitudinal)
			var fan_weight := lerpf(channel_weight, weight_at_axis * weight_across, fan_mix)
			lake_transition = maxf(lake_transition, fan_mix * weight_at_axis)
			heading = heading.lerp(fan_heading, fan_mix).normalized()
			sum += heading * float(ribbon.direction) * float(ribbon.flow) * fan_weight
			total_weight += fan_weight
			continue
		var weight := (1.0 - smoothstep(half_width * 0.75, half_width + 0.75, lateral)) \
			* (1.0 - smoothstep(0.0, 2.1, along_end))
		sum += heading * float(ribbon.direction) * float(ribbon.flow) * weight
		total_weight += weight
	var velocity := sum / maxf(1.0, total_weight)
	var ripple_mix := smoothstep(0.0, lerpf(1.0, 0.72, lake_transition), total_weight)
	return Vector4(velocity.x, velocity.y, ripple_mix, lake_transition)


func top_surface_at(at: Vector3, floor_height := NAN) -> float:
	# Sample from above so the visible water wins when a stream overlaps a lake.
	if is_nan(floor_height): floor_height = terrain.data.get_surface_height(at)
	return surface_at(Vector3(at.x, INF, at.z), floor_height)


func surface_at(at: Vector3, floor_height := NAN) -> float:
	var point := Vector2(at.x, at.z) - origin
	if is_nan(floor_height): floor_height = terrain.data.get_surface_height(at)
	if not is_finite(floor_height): return -INF
	var height := -INF
	var nearest_above := INF
	var sea_here := false
	var sea_point := Vector2(at.x, at.z)
	if not terrain_lake.is_empty() and floor_height < float(terrain_lake.level) - 0.01:
		var extent: Rect2 = terrain_lake.bounds
		sea_here = sea_point == sea_point.clamp(extent.position, extent.end)
	var river_at_sea := sea_here and Ownership.owns_at(river_ownership, sea_point)
	for target in targets:
		if not Geometry2D.is_point_in_polygon(point, target.shore): continue
		if sea_here and not river_at_sea and marine_outlets.has(target.id): continue
		var axis: Curve2D = target.axis
		var level := Water._target_level(target, axis.get_closest_offset(point))
		if level > floor_height + 0.02:
			if level >= at.y - 0.01: nearest_above = minf(nearest_above, level)
			else: height = maxf(height, level)
	for lake in lake_surfaces:
		if lake.level > floor_height + 0.02 and Geometry2D.is_point_in_polygon(point, lake.outline):
			if lake.level >= at.y - 0.01: nearest_above = minf(nearest_above, lake.level)
			else: height = maxf(height, lake.level)
	if sea_here and not river_at_sea:
		var level: float = terrain_lake.level
		if level >= at.y - 0.01: nearest_above = minf(nearest_above, level)
		else: height = maxf(height, level)
	return nearest_above if is_finite(nearest_above) else height
