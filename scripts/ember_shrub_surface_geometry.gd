@tool
extends RefCounted
## The detailed surface uses the same saved shoots as the voxel source.

const SurfaceGeometry = preload("res://scripts/ember_tree_surface_geometry.gd")
const MAX_BERRY_CLUSTERS := 4
const MIN_LEAF_SIZE := 65
const MAX_LEAF_SIZE := 140


static func build(layout: Array, offset: Vector3, density: float, settings: Dictionary, random_seed: int) -> ArrayMesh:
	var stems := SurfaceGeometry.wood_mesh(layout, offset, density, 4)
	var tool := SurfaceTool.new()
	tool.create_from_arrays(stems.surface_get_arrays(0))
	var random := RandomNumberGenerator.new()
	random.seed = random_seed + 538763
	var leaf_length := float(settings.spread_radius) / density * float(settings.leaf_size) / 100.0
	var tiers := [0.48, 0.75, 1.0]
	var leaf_counts := [3, 3, 4]
	var fruit_mesh := SphereMesh.new()
	fruit_mesh.radial_segments = 5
	fruit_mesh.rings = 2
	var fruit_arrays := fruit_mesh.get_mesh_arrays()
	var foliage := SurfaceTool.new()
	foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pigments: Array[Color] = [settings.foliage_shadow_color, settings.foliage_color, settings.foliage_highlight_color]
	var fruit_shoots: Array[int] = []
	var cluster_count := mini(int(settings.berry_clusters), layout.size() - 1)
	for cluster in cluster_count:
		fruit_shoots.append(1 + int(float(cluster * (layout.size() - 1)) / cluster_count))

	for index in range(1, layout.size()):
		var shoot: Dictionary = layout[index]
		var tip: Vector3 = shoot.path[-1]
		var radial := Vector3(tip.x, 0, tip.z).normalized()
		var phase := atan2(radial.z, radial.x)
		for tier in tiers.size():
			var origin := (SurfaceGeometry.point_at(shoot, tiers[tier]) + offset) / density
			var count := roundi(float(leaf_counts[tier]) * lerpf(0.50, 1.35, float(settings.foliage_density) / 100.0))
			for leaf in count:
				var azimuth := phase + float(leaf) * TAU / count + float(tier) * 0.94 + random.randf_range(-0.31, 0.31)
				var pitch := float([-0.45, -0.18, 0.05][tier]) + random.randf_range(-0.19, 0.21)
				if index in fruit_shoots and cos(azimuth - phase) > 0.60:
					pitch -= 0.37
				var direction := Vector3(cos(azimuth), pitch, sin(azimuth)).normalized()
				var length := leaf_length * random.randf_range(0.43, 0.78) * (1.0 if tier < 2 else 0.84)
				var color := pigments[tier].lerp(pigments[1], random.randf_range(0.12, 0.62))
				_add_leaf(foliage, origin, direction, length, length * random.randf_range(0.26, 0.36), color)

	# Use a separate stream so changes to foliage density don't shuffle fruit.
	random.seed = random_seed + 829799
	for index in fruit_shoots:
		var shoot: Dictionary = layout[index]
		var tip: Vector3 = shoot.path[-1]
		var radial := Vector3(tip.x, 0, tip.z).normalized()
		var side := Vector3.UP.cross(radial)
		var root := (SurfaceGeometry.point_at(shoot, 0.95) + offset) / density
		var fruit_radius := minf(float(settings.height), float(settings.spread_radius)) * 0.070 / density
		var fork := root + radial * leaf_length * 0.27 + Vector3.UP * fruit_radius * 0.66
		_add_stalk(foliage, root, fork, fruit_radius * 0.19, settings.stem_color)
		for index_in_cluster in 3:
			var lateral := float(index_in_cluster - 1)
			var size := fruit_radius * random.randf_range(0.83, 1.14)
			var center := fork + radial * size * (1.05 + absf(lateral) * 0.38)
			center += side * lateral * fruit_radius * 1.8 + Vector3.UP * size * (0.24 if lateral == 0.0 else -0.54)
			_add_stalk(foliage, fork, center + Vector3.UP * size * 0.64, fruit_radius * 0.14, settings.stem_color)
			var fruit_color: Color = settings.berry_color
			_add_berry(foliage, fruit_arrays, center, size, fruit_color.lerp(Color("f8ad93"), random.randf_range(0.03, 0.26)))
			_add_calyx(foliage, center, size, settings.stem_color)

	var mesh := ArrayMesh.new()
	var stem_arrays := tool.commit_to_arrays()
	var stem_colors: PackedColorArray = stem_arrays[Mesh.ARRAY_COLOR]
	stem_colors.fill((settings.stem_color as Color).srgb_to_linear())
	stem_arrays[Mesh.ARRAY_COLOR] = stem_colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stem_arrays)
	foliage.index()
	foliage.commit(mesh)
	return mesh


static func _add_leaf(tool: SurfaceTool, origin: Vector3, direction: Vector3, length: float, width: float, color: Color) -> void:
	var side := direction.cross(Vector3.UP).normalized()
	var points := [
		origin,
		origin + direction * length * 0.30 + side * width * 0.78,
		origin + direction * length * 0.75 + side * width * 0.88,
		origin + direction * length - Vector3.UP * length * 0.13,
		origin + direction * length * 0.75 - side * width * 0.88,
		origin + direction * length * 0.30 - side * width * 0.78,
	]
	var ridge := origin + direction * length * 0.49 + Vector3.UP * length * 0.075
	for edge in points.size():
		var pigment := color.lightened(0.025) if edge < 3 else color.darkened(0.045)
		_add_triangle(tool, points[(edge + 1) % points.size()], points[edge], ridge, pigment, 0.74)


static func _add_stalk(tool: SurfaceTool, start: Vector3, finish: Vector3, radius: float, color: Color) -> void:
	var axis := (finish - start).normalized()
	var across := axis.cross(Vector3.FORWARD).normalized()
	if across.is_zero_approx():
		across = axis.cross(Vector3.RIGHT).normalized()
	for segment in 3:
		var first := across.rotated(axis, TAU * segment / 3.0) * radius
		var second := across.rotated(axis, TAU * (segment + 1) / 3.0) * radius
		_add_triangle(tool, start + first, finish + first * 0.6, start + second, color)
		_add_triangle(tool, start + second, finish + first * 0.6, finish + second * 0.6, color)


static func _add_berry(tool: SurfaceTool, sphere: Array, center: Vector3, radius: float, color: Color) -> void:
	var shape := Vector3(0.94, 1.09, 0.94)
	var vertices: PackedVector3Array = sphere[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = sphere[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = sphere[Mesh.ARRAY_INDEX]
	for face in range(0, indices.size(), 3):
		var a := vertices[indices[face]]
		var b := vertices[indices[face + 1]]
		var c := vertices[indices[face + 2]]
		# SphereMesh repeats vertices around its poles.
		if (b - a).cross(c - a).length_squared() < 0.000001:
			continue
		for corner in range(face, face + 3):
			var index := indices[corner]
			var position := vertices[index] * 2.0
			tool.set_normal((normals[index] / shape).normalized())
			tool.set_color(color.darkened(0.16 * maxf(0.0, -position.y)).srgb_to_linear())
			tool.add_vertex(center + position * shape * radius)


static func _add_calyx(tool: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	var top := center + Vector3.UP * radius * 1.10
	for lobe in 3:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * lobe / 3.0)
		var tip := center + direction * radius * 0.48 + Vector3.UP * radius * 0.98
		var shoulder := top.lerp(tip, 0.44) + direction.cross(Vector3.UP) * radius * 0.17
		_add_triangle(tool, top, tip, shoulder, color)


static func _add_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, soften := 0.0) -> void:
	var normal := (c - a).cross(b - a).normalized().lerp(Vector3.UP, soften).normalized()
	tool.set_normal(normal)
	tool.set_color(color.srgb_to_linear())
	for point in [a, b, c]:
		tool.add_vertex(point)

