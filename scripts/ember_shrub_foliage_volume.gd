@tool
extends RefCounted
## Crown groups describe the silhouette in voxel coordinates. All shapes use
## the same folded cards and the same tree foliage material.

const SHRUB := 0
const HEDGE := 1
const STRAIGHT := 2
const CORNER := 3
const CAP := 4
const MODULE_SPAN := 48
const MODULE_META := &"ember_hedge_module"
const CROWN_SETTINGS_META := &"ember_hedge_crown_settings"
const OAK_GREEN := Color("72a348")
const OAK_AUTUMN := Color("c58942")
const SHAPE_NAMES := ["Свободный куст", "Стриженая изгородь", "Изгородь · прямая секция",
	"Изгородь · угол 90°", "Изгородь · торец"]


static func module_profile(settings: Dictionary) -> Vector4:
	var shape := int(settings.get("foliage_shape", SHRUB))
	if shape not in [STRAIGHT, CORNER, CAP]:
		return Vector4.ZERO
	return Vector4(shape, settings.hedge_length, settings.height, settings.spread_radius)


static func module_ports(profile: Vector4, voxel_size: float) -> Array[Dictionary]:
	var reach := profile.y * voxel_size * 0.5
	var ports: Array[Dictionary] = [{"position": Vector3.LEFT * reach, "out": Vector3.LEFT}]
	match int(profile.x):
		STRAIGHT: ports.append({"position": Vector3.RIGHT * reach, "out": Vector3.RIGHT})
		CORNER: ports.append({"position": Vector3.BACK * reach, "out": Vector3.BACK})
	return ports


static func module_path(profile: Vector4, voxel_size: float) -> PackedVector3Array:
	var half := profile.y * voxel_size * 0.5
	var start := Vector3.LEFT * half
	match int(profile.x):
		STRAIGHT: return PackedVector3Array([start, Vector3.RIGHT * half])
		CAP: return PackedVector3Array([start, Vector3.ZERO])
	var radius := _corner_radius(half, profile.w * voxel_size)
	var points := PackedVector3Array([start, Vector3(-radius, 0.0, 0.0)])
	for index in range(1, 9):
		var angle := PI * 0.5 * (float(index) / 8.0 - 1.0)
		points.append(Vector3(radius * (cos(angle) - 1.0), 0.0, radius * (sin(angle) + 1.0)))
	points.append(Vector3.BACK * half)
	return points


static func _corner_radius(half: float, spread: float) -> float:
	return minf(spread * 0.64, (half - spread * 0.34) * 0.62)


static func connected_mesh(points: PackedVector3Array, height: float, spread: float,
		start_cap: bool, end_cap: bool, closed: bool, appearance: Vector2) -> ArrayMesh:
	var curve := Curve3D.new()
	curve.bake_interval = spread * 0.08
	for point in points:
		curve.add_point(point)
	var length := curve.get_baked_length()
	var start := 0.0 if start_cap or closed else spread * 0.34
	var finish := length if end_cap or closed else length - spread * 0.34
	if finish <= start:
		return null
	var steps := maxi(1, ceili((finish - start) / (spread * 0.76)))
	var lobes: Array = []
	var station_count := steps if closed else steps + 1
	for index in station_count:
		var distance := lerpf(start, finish, float(index) / steps)
		var station := curve.sample_baked(distance)
		var before := curve.sample_baked(fposmod(distance - spread * 0.13, length) if closed else maxf(0.0, distance - spread * 0.13))
		var after := curve.sample_baked(fposmod(distance + spread * 0.13, length) if closed else minf(length, distance + spread * 0.13))
		var side_axis := Vector3.UP.cross(after - before).normalized()
		var tip := minf(distance if start_cap else INF, length - distance if end_cap else INF)
		var taper := clampf(tip / spread, 0.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var center := station + side_axis * side * spread * lerpf(0.26, 0.36, taper)
			center.y += height * (lerpf(0.48, 0.52, taper) + sin(float(index) * 2.39 + side) * 0.019)
			lobes.append(_group(center, Vector3(spread * 0.65, height * 0.43, spread * 0.65)))
	var settings := {"foliage_density": appearance.x, "leaf_size": appearance.y}
	return mesh(lobes, Vector3.ZERO, 1.0, settings, 173).mesh


static func strip_mesh(span: float, depth: float, height: float, leaf_scale: float) -> ArrayMesh:
	var end_margin := minf(span * 0.24, depth * 0.31)
	var run := span - 2.0 * end_margin
	var stations := clampi(ceili(run / maxf(0.66, depth * 0.53)) + 1, 2, 65)
	var spacing := run / (stations - 1)
	var radius := maxf(spacing * 0.74, end_margin)
	var lobes: Array = []
	for index in stations:
		var x := end_margin + spacing * index
		for side: float in [-1.0, 1.0]:
			var center := Vector3(x, height * (0.52 + sin(float(index) * 2.39 + side) * 0.025), depth * (0.5 + side * 0.19))
			lobes.append(_group(center, Vector3(radius, height * 0.43, depth * 0.31)))
	var result := mesh(lobes, Vector3.ZERO, 1.0, {"foliage_density": 88, "leaf_size": leaf_scale * 100.0}, 173)
	return result.mesh


static func groups(settings: Dictionary, random_seed: int) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = random_seed + 624293
	var spread := float(settings.spread_radius)
	var height := float(settings.height)
	if int(settings.foliage_shape) >= STRAIGHT:
		return _module_groups(settings, random)
	var lobes: Array = []
	if settings.foliage_shape == HEDGE:
		var length := float(settings.hedge_length)
		var segments := clampi(ceili(length / (spread * 1.03)), 2, 8)
		var end_margin := minf(spread * 0.56, length * 0.23)
		var spacing := (length - 2.0 * end_margin) / (segments - 1)
		for index in segments:
			var x := lerpf(-length * 0.5 + end_margin, length * 0.5 - end_margin, float(index) / (segments - 1))
			for side: float in [-1.0, 1.0]:
				var center := Vector3(x + random.randf_range(-0.04, 0.04) * spread,
					height * random.randf_range(0.49, 0.55), side * spread * random.randf_range(0.36, 0.42))
				var radii := Vector3(maxf(end_margin * 1.15, spacing * 0.75), height * random.randf_range(0.38, 0.44), spread * 0.60)
				lobes.append(_group(center, radii))
	else:
		lobes.append(_group(Vector3(0, height * 0.60, 0), Vector3(spread * 0.56, height * 0.42, spread * 0.57)))
		var phase := random.randf() * TAU
		for index in 6:
			var angle := phase + TAU * float(index) / 6.0 + random.randf_range(-0.22, 0.22)
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var center := radial * spread * random.randf_range(0.42, 0.54) + Vector3.UP * height * random.randf_range(0.33, 0.50)
			var radius := spread * random.randf_range(0.39, 0.52)
			lobes.append(_group(center, Vector3(radius, height * random.randf_range(0.32, 0.45), radius * random.randf_range(0.86, 1.12))))
	return lobes


static func _module_groups(settings: Dictionary, random: RandomNumberGenerator) -> Array:
	var shape := int(settings.foliage_shape)
	var height := float(settings.height)
	var spread := float(settings.spread_radius)
	# The port is half a span from the pivot. Put the end lobes just
	# inside it, so joining pieces overlap with the usual station spacing.
	var reach := float(settings.hedge_length) * 0.5 - spread * 0.34
	var radius := _corner_radius(float(settings.hedge_length) * 0.5, spread)
	var run := reach - radius
	var arc := radius * PI * 0.5
	var path_length := [reach * 2.0, run * 2.0 + arc, reach][shape - STRAIGHT] as float
	var stations := ceili(path_length / (spread * 0.69)) + 1
	var lobes: Array = []
	for index in stations:
		var distance := path_length * float(index) / float(stations - 1)
		var position := Vector2(distance - reach, 0.0)
		var direction := Vector2.RIGHT
		if shape == CORNER and distance > run:
			if distance < run + arc:
				var angle := (distance - run) / radius - PI * 0.5
				position = Vector2(-radius + radius * cos(angle), radius + radius * sin(angle))
				direction = Vector2(-sin(angle), cos(angle))
			else:
				position = Vector2(0.0, radius + distance - run - arc)
				direction = Vector2.DOWN
		var is_port := index == 0 or (index == stations - 1 and shape != CAP)
		var is_tip := index == stations - 1 and shape == CAP
		var lateral := Vector2(-direction.y, direction.x)
		for side: float in [-1.0, 1.0]:
			var width := 0.27 if is_tip else 0.38
			var center_2d := position + lateral * side * spread * width
			var level := 0.48 if is_tip else 0.52
			if not is_port:
				level += random.randf_range(-0.026, 0.026)
			var center := Vector3(center_2d.x, height * level, center_2d.y)
			lobes.append(_group(center, Vector3(spread * 0.61, height * 0.43, spread * 0.61)))
	return lobes


static func _group(center: Vector3, radii: Vector3) -> Dictionary:
	return {"branch_id": 0, "center": center, "radii": radii, "radius": minf(radii.x, radii.z),
		"top": true, "along": false}


static func mesh(groups_in_voxels: Array, offset: Vector3, density: float, settings: Dictionary, random_seed: int) -> Dictionary:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	tool.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var random := RandomNumberGenerator.new()
	random.seed = random_seed + 175669
	var coverage := float(settings.foliage_density) / 100.0
	var size := float(settings.leaf_size) / 100.0
	var card_count := 0
	for group: Dictionary in groups_in_voxels:
		var center := (Vector3(group.center) + offset) / density
		var radii := Vector3(group.radii) / density
		var phase := random.randf() * TAU
		var broad_side := maxf(radii.x, radii.z)
		var across := minf(radii.x, radii.z)
		for ring in 3:
			var count := roundi(float([8, 8, 5][ring]) * lerpf(0.41, 1.30, coverage))
			for card in count:
				var angle := phase + float(card) * TAU / float(count) + 0.55 * ring + random.randf_range(-0.17, 0.17)
				var radial := Vector3(cos(angle), 0.0, sin(angle))
				var reach := float([0.72, 0.54, 0.21][ring])
				var level := float([-0.25, 0.33, 0.72][ring]) + random.randf_range(-0.18, 0.15)
				var origin := center + radial * radii * reach + Vector3.UP * radii.y * level
				var plane_normal := (radial * float([0.92, 0.61, 0.22][ring]) + Vector3.UP * float([0.52, 0.83, 1.0][ring])).normalized()
				var side := Vector3.UP.cross(radial).rotated(plane_normal, random.randf_range(-0.60, 0.60))
				var forward := plane_normal.cross(side).normalized()
				var span := lerpf(across, broad_side, 0.35) * size * random.randf_range(1.16, 1.50)
				var depth := span * random.randf_range(0.79, 1.04)
				var tone := float([0.69, 0.87, 1.0][ring]) * random.randf_range(0.92, 1.03)
				_card(tool, origin, side * span, forward * depth, plane_normal, random.randi_range(0, 3), tone)
				card_count += 1
	tool.index()
	return {"mesh": tool.commit(), "cards": card_count}


static func _card(tool: SurfaceTool, origin: Vector3, across: Vector3, along: Vector3, normal: Vector3, tile: int, tone: float) -> void:
	var cell := Vector2(tile % 2, int(float(tile) / 2))
	var fold := normal * across.length() * 0.09
	for index in [0, 2, 1, 1, 2, 3, 2, 4, 3, 3, 4, 5]:
		var uv := Vector2(index % 2, float(index / 2) * 0.5)
		var point := origin + (uv.x - 0.5) * across + (0.5 - uv.y) * along
		if index in [2, 3]:
			point += fold
		tool.set_uv((cell + uv.clamp(Vector2.ONE * 0.002, Vector2.ONE * 0.998)) * 0.5)
		tool.set_normal(normal)
		tool.set_color(Color(tone, tone, tone).srgb_to_linear())
		tool.set_custom(0, Color(0, 0, 0, 0))
		tool.set_custom(1, Color(normal.x, normal.y, normal.z, 0.0))
		tool.add_vertex(point)

