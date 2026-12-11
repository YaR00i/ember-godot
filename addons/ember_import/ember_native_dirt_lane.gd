@tool
extends RefCounted
## Editor stroke for a dirt road. Preview and commit use the same Terrain3D footprint.

const PlantingMask := preload("res://scripts/ember_terrain3d_planting_mask.gd")
const Surface := preload("res://world_look/meadow/ember_dirt_road_surface.gd")
const PROFILES := [
	{"name": "Просёлок · две колеи", "edge": 1.94, "offset": 0.94, "rut": 0.72, "depth": 0.085},
	{"name": "Тропа · одна полоса", "edge": 0.92, "offset": 0.0, "rut": 0.83, "depth": 0.042},
]


static func stage(terrain: Terrain3D, points: PackedVector2Array, profile_id: int, dry_floor: Callable) -> Dictionary:
	if points.size() < 2 or not dry_floor.is_valid():
		return {"error": "Поставьте хотя бы две точки на суше."}
	var profile: Dictionary = PROFILES[profile_id]
	var curve := Surface.make_curve(points)
	var length := curve.get_baked_length()
	if length < 2.0 or length > 160.0:
		return {"error": "Проведите линию длиной от 2 до 160 м."}
	for i in range(ceili(length) + 1):
		var point := curve.sample_baked(minf(i, length))
		var at := Vector3(point.x, 0.0, point.y)
		if terrain.data.get_region(terrain.data.get_region_location(at)) == null or terrain.data.get_control_hole(at):
			return {"error": "На линии есть разрыв рельефа. Проведите дорогу по целому региону Terrain3D."}
		if not dry_floor.call(point):
			return {"error": "Линия пересекает воду. Разместите точки на сухой земле."}

	var spacing := terrain.vertex_spacing
	var grid := _grid_cells(curve, profile.edge + spacing, spacing)
	var mask := PlantingMask.new(terrain)
	var noise := FastNoiseLite.new()
	noise.seed = 89271
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var patch := {"cells": {}, "plants": [], "regions": {}, "bounds": Rect2(), "low": INF, "high": -INF}
	for cell: Vector2i in grid:
		var point := Vector2(cell) * spacing
		var wear := _wear_at(curve, point, profile, noise)
		if wear <= 0.04: continue
		var at := Vector3(point.x, 0.0, point.y)
		var data := terrain.data
		if data.get_region(data.get_region_location(at)) == null or data.get_control_hole(at): continue
		at.y = data.get_height(at)
		if not is_finite(at.y): continue
		var layers := data.get_texture_id(at)
		var dominant := int(layers.y if layers.z >= 0.5 else layers.x)
		var asset := terrain.assets.get_texture_asset(dominant)
		if asset == null or not asset.get_meta(&"ember_meadow_texture", false): continue
		if mask.blocks_surface(at) or not dry_floor.call(point): continue
		var new_height: float = at.y - profile.depth * wear * wear
		var region: Vector2i = data.get_region_location(at)
		patch.regions[region] = true
		patch.bounds = Rect2(point, Vector2.ZERO) if patch.cells.is_empty() else patch.bounds.expand(point)
		patch.low = minf(patch.low, new_height)
		patch.high = maxf(patch.high, at.y)
		patch.cells[cell] = Vector2(at.y, new_height)
	if patch.cells.is_empty(): return {"error": "Линия не затрагивает луговое покрытие Terrain3D."}
	patch.bounds = patch.bounds.grow(spacing)
	patch.spacing = spacing
	_stage_plants(terrain, curve, profile, noise, patch)
	return patch


static func offset_line(curve: Curve2D, offset: float, spacing: float) -> PackedVector2Array:
	var length := curve.get_baked_length()
	var steps := maxi(1, ceili(length / spacing))
	var result := PackedVector2Array()
	for i in steps + 1:
		var station := length * i / steps
		var axis := (curve.sample_baked(minf(length, station + 0.4)) - curve.sample_baked(maxf(0.0, station - 0.4))).normalized()
		result.append(curve.sample_baked(station) + Vector2(axis.y, -axis.x) * offset)
	return result


static func _grid_cells(curve: Curve2D, reach: float, spacing: float) -> Dictionary:
	var cells := {}
	for point: Vector2 in curve.get_baked_points():
		var lower := Vector2i(((point - Vector2.ONE * reach) / spacing).floor())
		var upper := Vector2i(((point + Vector2.ONE * reach) / spacing).ceil())
		for z in range(lower.y, upper.y + 1):
			for x in range(lower.x, upper.x + 1):
				cells[Vector2i(x, z)] = true
	return cells


static func _wear_at(curve: Curve2D, point: Vector2, profile: Dictionary, noise: FastNoiseLite) -> float:
	var station := curve.get_closest_offset(point)
	var length := curve.get_baked_length()
	var axis := (curve.sample_baked(minf(length, station + 0.4)) - curve.sample_baked(maxf(0.0, station - 0.4))).normalized()
	var side := axis.cross(point - curve.sample_baked(station))
	var start := (point - curve.get_point_position(0)).dot(axis)
	var end_fade := (smoothstep(-0.45, 0.65, start) if station < 0.65 else 1.0)
	end_fade *= smoothstep(0.0, 3.2, length - station)

	var edge := float(profile.edge)
	var width := float(profile.rut)
	var offset := float(profile.offset)
	var outer := 1.0 - smoothstep(edge - 0.37, edge, absf(side))
	var wear := _wheel_wear(noise, station, side, width, offset, 1.0)
	if offset > 0.0:
		wear = maxf(wear, _wheel_wear(noise, station, side, width, offset, -1.0))
	return wear * end_fade * outer


static func _wheel_wear(noise: FastNoiseLite, station: float, side: float, width: float, offset: float, lane: float) -> float:
	var channel := 12.0 + lane * 17.0
	var spread := noise.get_noise_2d(station * 0.17, channel)
	var center := lane * offset + noise.get_noise_2d(station * 0.21, channel + 7.3) * 0.27
	var half_width := width * lerpf(0.67, 1.55, smoothstep(-0.43, 0.45, spread))
	var distance := absf(side - center)
	var wear := 1.0 - smoothstep(half_width * 0.13, half_width, distance)
	var growth := noise.get_noise_2d(station * 0.43 + side * 0.25, channel + 48.0)
	var inner_edge := smoothstep(-0.33, 0.22, (center - side) * lane)
	var grass := smoothstep(0.07, 0.52, growth) * lerpf(0.28, 0.92, inner_edge)
	return wear * (1.0 - grass)


static func _stage_plants(terrain: Terrain3D, curve: Curve2D, profile: Dictionary, noise: FastNoiseLite, patch: Dictionary) -> void:
	var spacing := terrain.vertex_spacing
	var bounds: Rect2 = patch.bounds
	for location: Vector2i in patch.regions:
		var region := terrain.data.get_region(location)
		var origin := Vector2(location) * float(region.region_size) * spacing
		for id: int in region.instances:
			var asset := terrain.assets.get_mesh_asset(id)
			if asset == null: continue
			var meadow: bool = asset.get_meta(&"ember_requires_meadow", false)
			for key: Vector2i in region.instances[id]:
				var before: Array = region.instances[id][key]
				var transforms: Array = []
				var colors := PackedColorArray()
				var ground := {}
				for i in before[0].size():
					var at: Vector3 = before[0][i].origin
					var point := origin + Vector2(at.x, at.z)
					if bounds.has_point(point):
						if meadow and patch.cells.has(Vector2i((point / spacing).round())):
							if _wear_at(curve, point, profile, noise) > 0.52: continue
						var cell := Vector2i((point / spacing).floor())
						for corner in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
							if not patch.cells.has(cell + corner): continue
							var old_height := terrain.data.get_surface_height(Vector3(point.x, 0.0, point.y))
							if is_finite(old_height): ground[transforms.size()] = Vector3(point.x, old_height, point.y)
							break
					transforms.append(before[0][i])
					colors.append(before[1][i])
				if ground.is_empty() and transforms.size() == before[0].size(): continue
				patch.plants.append([location, id, key, before.duplicate(true), [transforms, colors, true], ground])


static func apply(terrain: Terrain3D, patch: Dictionary, forward: bool) -> void:
	if not is_instance_valid(terrain): return
	var data := terrain.data
	for cell: Vector2i in patch.cells:
		var record: Vector2 = patch.cells[cell]
		var point := Vector2(cell) * float(patch.spacing)
		var at := Vector3(point.x, 0.0, point.y)
		data.set_height(at, record.y if forward else record.x)
	for record: Array in patch.plants:
		var region := data.get_region(record[0])
		# Terrain3D removes the MultiMesh on the dirty empty cell; undo restores its exact instances.
		if not region.instances.has(record[1]): region.instances[record[1]] = {}
		var instances: Array = record[4 if forward else 3].duplicate(true)
		instances[2] = true
		if forward:
			for i: int in record[5]:
				var sample: Vector3 = record[5][i]
				var floor_y := data.get_surface_height(sample)
				if not is_finite(floor_y): continue
				var pose: Transform3D = instances[0][i]
				pose.origin.y += floor_y - sample.y
				instances[0][i] = pose
		region.instances[record[1]][record[2]] = instances
	for location: Vector2i in patch.regions:
		var region := data.get_region(location)
		region.modified = true
		region.edited = true
	data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	var bounds: Rect2 = patch.bounds
	var area := AABB(Vector3(bounds.position.x, patch.low - 2.0, bounds.position.y),
		Vector3(bounds.size.x, patch.high - patch.low + 4.0, bounds.size.y))
	terrain.instancer.update_mmis()
	for location: Vector2i in patch.regions:
		data.get_region(location).edited = false
	var collision := terrain.collision
	if collision != null and collision.is_enabled() and (not Engine.is_editor_hint() or collision.is_editor_mode()):
		collision.update(Vector2i(2147483647, 2147483647), true)
	data.maps_edited.emit(area)
