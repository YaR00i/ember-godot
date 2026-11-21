@tool
extends RefCounted
## Shared summer hedge materials and rounded planting surface. Coordinates are metres.
const SUMMER_LEAVES := "res://content/material_studies/trees/leaf_cluster_atlas_v8_separate_leaves.png"
const INNER_LEAVES := "res://content/material_studies/trees/painterly_foliage_v1.png"
const LEAF_PATCH_M := 0.72

static func summer_material(leaf_scale := 1.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/ember_hedge_leaf_atlas.gdshader")
	material.set_shader_parameter("leaf_atlas", load(SUMMER_LEAVES))
	material.set_shader_parameter("leaf_patch_m", LEAF_PATCH_M * leaf_scale)
	return material


static func interior_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("829064")
	material.albedo_texture = load(INNER_LEAVES)
	material.uv1_scale = Vector3(1.4, 1.4, 1.0)
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.roughness = 0.85
	return material


static func new_mound_layer(interior: bool) -> MeshInstance3D:
	var layer := MeshInstance3D.new()
	layer.name = "Interior" if interior else "Leaves"
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.material_override = (interior_material() as Variant) if interior else summer_material(0.24)
	return layer


static func prepare_mound_rendering(host: Node3D) -> void:
	# Forward+ can precompile surfaces as they enter the scene, even hidden.
	# Hold the material variants for this map without activating distant patches.
	var warmup := Node3D.new()
	warmup.name = "PlantingMoundRenderPreparation"
	warmup.hide()
	var mesh := mound_mesh(Rect2(0.0, 0.0, 1.0, 1.0), 0.1, 1.0)
	for interior in [true, false]:
		var layer := new_mound_layer(interior)
		layer.mesh = mesh
		warmup.add_child(layer)
	host.add_child(warmup, false, Node.INTERNAL_MODE_BACK)


static func mound_height(bounds: Rect2, point: Vector2, height: float) -> float:
	if not bounds.has_area() or height <= 0.0: return 0.0
	var radius := minf(bounds.size.x, bounds.size.y) * 0.5
	var center := bounds.get_center()
	var axis := point - center
	if bounds.size.x >= bounds.size.y:
		axis.x -= clampf(axis.x, -bounds.size.x * 0.5 + radius, bounds.size.x * 0.5 - radius)
	else:
		axis.y -= clampf(axis.y, -bounds.size.y * 0.5 + radius, bounds.size.y * 0.5 - radius)
	var square := axis.length_squared() / (radius * radius)
	return height * sqrt(maxf(0.0, 1.0 - square))


static func mound_mesh(bounds: Rect2, height: float, unit: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long_x := bounds.size.x >= bounds.size.y
	var length := maxf(bounds.size.x, bounds.size.y)
	var radius := minf(bounds.size.x, bounds.size.y) * 0.5
	var center := bounds.get_center()
	var rings: Array[PackedVector3Array] = []
	for layer in 5:
		var ring := PackedVector3Array()
		var rise := float(layer) * PI / 8.0
		for segment in 16:
			var angle := float(segment) * TAU / 16.0
			var along := cos(angle)
			var extension := (length * 0.5 - radius) * (1.0 if along >= 0.0 else -1.0)
			var p := Vector2(extension + along * radius * cos(rise), sin(angle) * radius * cos(rise))
			if not long_x: p = Vector2(p.y, p.x)
			p += center
			ring.append(Vector3(p.x, height * sin(rise), p.y))
		rings.append(ring)
	for layer in 4:
		for segment in 16:
			var next := (segment + 1) % 16
			var points := [rings[layer][segment], rings[layer][next], rings[layer + 1][next], rings[layer + 1][segment]]
			# Godot uses clockwise front faces; the opaque inner layer must face out.
			for index in ([0, 1, 2, 0, 2, 3] if long_x else [0, 2, 1, 0, 3, 2]):
				var p: Vector3 = points[index]
				var foot := Vector2(p.x, p.z) - center
				var axis := clampf(foot.x, -length * 0.5 + radius, length * 0.5 - radius) if long_x else clampf(foot.y, -length * 0.5 + radius, length * 0.5 - radius)
				var outward := foot - (Vector2(axis, 0.0) if long_x else Vector2(0.0, axis))
				surface.set_normal(Vector3(outward.x / (radius * radius), p.y / (height * height), outward.y / (radius * radius)).normalized())
				surface.set_color(Color.WHITE)
				# Arc length across the crown keeps leaves from stretching down its sides.
				var across := foot.y if long_x else foot.x
				var arc := radius * acos(clampf(-across / radius, -1.0, 1.0))
				surface.set_uv(Vector2(p.x if long_x else p.z, arc))
				surface.add_vertex(p * unit)
	surface.index()
	return surface.commit()


static func mound_normal(bounds: Rect2, point: Vector2, height: float) -> Vector3:
	if not bounds.has_area() or height <= 0.0: return Vector3.UP
	var radius := minf(bounds.size.x, bounds.size.y) * 0.5
	var axis := point - bounds.get_center()
	if bounds.size.x >= bounds.size.y:
		axis.x -= clampf(axis.x, -bounds.size.x * 0.5 + radius, bounds.size.x * 0.5 - radius)
	else:
		axis.y -= clampf(axis.y, -bounds.size.y * 0.5 + radius, bounds.size.y * 0.5 - radius)
	return Vector3(axis.x / (radius * radius), mound_height(bounds, point, height) / (height * height),
		axis.y / (radius * radius)).normalized()
