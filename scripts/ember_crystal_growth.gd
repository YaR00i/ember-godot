@tool
extends RefCounted

const MaterialShader := preload("res://shaders/ember_crystal_growth.gdshader")
static var _material: ShaderMaterial


static func project(frame: Transform3D, region: Rect2, texture_region: Rect2, texture: Texture2D,
		floor_sample: Callable, unit: float, limit: int, target: ArrayMesh = null) -> ArrayMesh:
	if not floor_sample.is_valid(): return target
	var image := texture.get_image()
	var size := Vector2(image.get_size())
	var inverse := frame.affine_inverse()
	var spacing := unit * 0.22
	var steps := Vector2i((region.size / spacing).ceil())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(frame * Vector3(region.position.x, 0.0, region.position.y))
	var points: Array[Vector2] = []
	for z in steps.y:
		for x in steps.x:
			var point := region.position + (Vector2(x, z) + Vector2(rng.randf(), rng.randf())) * spacing
			if not region.has_point(point): continue
			var uv := (point - texture_region.position) / texture_region.size
			var pixel := Vector2i(uv * size).clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
			var weight := image.get_pixelv(pixel).a
			var chance := rng.randf()
			if chance < smoothstep(0.23, 0.88, weight):
				points.append(point)
	var mesh := _builder()
	var added := false
	var count := mini(points.size(), limit)
	for i in count:
		var point := points[floori(float(i * points.size()) / count)]
		var hit: Dictionary = floor_sample.call(frame * Vector3(point.x, 0.0, point.y))
		if not hit.get("solid", false): continue
		var normal: Vector3 = (frame.basis.transposed() * hit.get("normal", Vector3.UP)).normalized()
		rng.seed = hash(point)
		_cluster(mesh, inverse * Vector3(hit.position), normal, unit, rng)
		added = true
	return mesh.commit(target) if added else target


static func on_mesh(source: Mesh, bounds: AABB, mask: PackedByteArray, mask_size: int, unit: float) -> ArrayMesh:
	var faces := source.get_faces()
	var areas := PackedFloat32Array()
	var total := 0.0
	for i in range(0, faces.size(), 3):
		total += (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).length() * 0.5
		areas.append(total)
	if total <= 0.0: return null
	const LIMIT := 22
	var rng := RandomNumberGenerator.new()
	rng.seed = 2281
	var shape := RandomNumberGenerator.new()
	var visited := {}
	var mesh := _builder()
	for i in LIMIT * 90:
		var index := areas.bsearch(rng.randf() * total) * 3
		if index >= faces.size(): continue
		var start := faces[index]
		var ab := faces[index + 1] - start
		var ac := faces[index + 2] - start
		var normal := ac.cross(ab).normalized()
		var t := sqrt(rng.randf())
		var s := rng.randf()
		var point := start + ab * (t * (1.0 - s)) + ac * (t * s)
		var cell := Vector3i((((point - bounds.position) / bounds.size) * mask_size).floor())
		cell = cell.clamp(Vector3i.ZERO, Vector3i.ONE * (mask_size - 1))
		var weight := float(mask[cell.x + mask_size * (cell.y + mask_size * cell.z)]) / 255.0
		var slot := Vector3i((point / (unit * 0.19)).floor())
		if weight < 0.37 or visited.has(slot): continue
		visited[slot] = true
		shape.seed = hash(slot)
		_cluster(mesh, point, normal, unit, shape)
		if visited.size() == LIMIT: break
	return mesh.commit() if not visited.is_empty() else null


static func _builder() -> SurfaceTool:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = MaterialShader
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(_material)
	return builder


static func _cluster(mesh: SurfaceTool, center: Vector3, normal: Vector3, unit: float, rng: RandomNumberGenerator) -> void:
	var orientation := Basis(Quaternion(Vector3.UP, normal))
	var group_size := rng.randf_range(0.68, 1.20)
	for index in rng.randi_range(2, 4):
		var direction := rng.randf_range(0.0, TAU)
		var side := orientation * Vector3(cos(direction), 0.0, sin(direction))
		var axis := (normal + side * rng.randf_range(0.08, 0.52)).normalized()
		var base := center - normal * unit * 0.035 + side * rng.randf_range(0.008, 0.038) * unit
		var height := (rng.randf_range(0.20, 0.31) if index == 0 else rng.randf_range(0.085, 0.18)) * unit * group_size
		_prism(mesh, base, axis, height, height * rng.randf_range(0.12, 0.18), rng)


static func _prism(mesh: SurfaceTool, base: Vector3, axis: Vector3, height: float, radius: float,
		rng: RandomNumberGenerator) -> void:
	var basis := Basis(Quaternion(Vector3.UP, axis))
	var phase := rng.randf_range(0.0, TAU)
	var rim := PackedVector3Array()
	for i in 6:
		var angle := phase + float(i) * TAU / 6.0
		rim.append(basis * Vector3(cos(angle), 0.0, sin(angle)) * radius)
	var shoulder := base + axis * height * 0.73
	var tip := base + axis * height
	var tint := rng.randf()
	for i in 6:
		var j := (i + 1) % 6
		var a := base + rim[i] * 0.92
		var b := base + rim[j] * 0.92
		var c := shoulder + rim[i]
		var d := shoulder + rim[j]
		var side := (rim[i] + rim[j]).normalized()
		var variation := rng.randf()
		_triangle(mesh, a, c, b, side, [0.0, 0.73, 0.0], variation, tint)
		_triangle(mesh, b, c, d, side, [0.0, 0.73, 0.73], variation, tint)
		_triangle(mesh, c, tip, d, side, [0.73, 1.0, 0.73], variation, tint)


static func _triangle(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outside: Vector3,
		levels: Array[float], facet: float, tint: float) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var order := [0, 1, 2] if normal.dot(outside) >= 0.0 else [0, 2, 1]
	var vertices := [a, b, c]
	if order[1] == 2: normal = -normal
	for index: int in order:
		mesh.set_normal(normal)
		mesh.set_color(Color(levels[index], facet, tint))
		mesh.add_vertex(vertices[index])
