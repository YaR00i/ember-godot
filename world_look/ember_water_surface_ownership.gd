@tool
extends RefCounted
## River meshes own their footprint above the receiving sea plane.

const SAMPLES_PER_M := 12.0
const MAX_MASK_EDGE := 2048
const LEVEL_EPSILON := 0.012


static func outlets(props: Node3D, terrain: Terrain3D, records: Array) -> Array[MeshInstance3D]:
	var ids := {}
	var sea_path := props.get_path_to(terrain)
	for record: Dictionary in records:
		if record.get("native_water", {}).get("end_path", NodePath()) == sea_path:
			ids[record.id] = true
	var result: Array[MeshInstance3D] = []
	for river in props.get_children():
		if not ids.has(river.get_meta(&"_ember_watercourse_id", "")): continue
		var water := river.get_node_or_null("Вода") as MeshInstance3D
		if water != null and water.mesh != null: result.append(water)
	return result


static func build(meshes: Array[MeshInstance3D], sea_level: float) -> Dictionary:
	if meshes.is_empty(): return {}
	var bounds := Rect2()
	for water in meshes:
		var world: AABB = water.global_transform * water.get_aabb()
		var rect := Rect2(Vector2(world.position.x, world.position.z), Vector2(world.size.x, world.size.z))
		bounds = bounds.merge(rect) if bounds.has_area() else rect
	bounds = bounds.grow(0.35)
	var scale := minf(SAMPLES_PER_M, MAX_MASK_EDGE / maxf(bounds.size.x, bounds.size.y))
	var size := Vector2i((bounds.size * scale).ceil())
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_R8)
	var pixels := image.get_data()
	var to_pixel := Vector2(size) / bounds.size
	for water in meshes:
		var faces := water.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := water.to_global(faces[i])
			var b := water.to_global(faces[i + 1])
			var c := water.to_global(faces[i + 2])
			if maxf(a.y, maxf(b.y, c.y)) <= sea_level + LEVEL_EPSILON: continue
			var pa := (Vector2(a.x, a.z) - bounds.position) * to_pixel
			var pb := (Vector2(b.x, b.z) - bounds.position) * to_pixel
			var pc := (Vector2(c.x, c.z) - bounds.position) * to_pixel
			var ab := pb - pa
			var ac := pc - pa
			var area := ab.cross(ac)
			if is_zero_approx(area): continue
			var first := Vector2i(pa.min(pb).min(pc).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			var last := Vector2i(pa.max(pb).max(pc).ceil()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			for y in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					var point := Vector2(x + 0.5, y + 0.5) - pa
					var u := point.cross(ac) / area
					var v := ab.cross(point) / area
					if u < 0.0 or v < 0.0 or u + v > 1.0: continue
					var height := a.y + (b.y - a.y) * u + (c.y - a.y) * v
					if height <= sea_level + LEVEL_EPSILON: continue
					pixels[y * size.x + x] = 255
	image.set_data(size.x, size.y, false, Image.FORMAT_R8, pixels)
	image.generate_mipmaps()
	return from_image(image, bounds)


static func from_image(image: Image, bounds: Rect2) -> Dictionary:
	if image == null or image.is_empty() or image.get_format() != Image.FORMAT_R8 or not bounds.has_area(): return {}
	return {"bounds": bounds, "image": image, "texture": ImageTexture.create_from_image(image),
		"size": image.get_size(), "pixels": image.get_data()}


static func owns_at(ownership: Dictionary, at: Vector2) -> bool:
	if ownership.is_empty(): return false
	var bounds: Rect2 = ownership.bounds
	if not bounds.has_point(at): return false
	var size: Vector2i = ownership.size
	var position := (at - bounds.position) / bounds.size * Vector2(size) - Vector2.ONE * 0.5
	var start := Vector2i(position.floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	var finish := (start + Vector2i.ONE).min(size - Vector2i.ONE)
	var weight := (position - Vector2(start)).clamp(Vector2.ZERO, Vector2.ONE)
	var pixels: PackedByteArray = ownership.pixels
	var bottom := lerpf(pixels[start.y * size.x + start.x], pixels[start.y * size.x + finish.x], weight.x)
	var top := lerpf(pixels[finish.y * size.x + start.x], pixels[finish.y * size.x + finish.x], weight.x)
	return lerpf(bottom, top, weight.y) >= 127.5


static func bind(material: ShaderMaterial, ownership: Dictionary, receiving_river: bool) -> void:
	var rid := material.get_rid()
	RenderingServer.material_set_param(rid, &"_water_ownership_bound", not ownership.is_empty())
	RenderingServer.material_set_param(rid, &"_receiving_river", receiving_river)
	if ownership.is_empty(): return
	RenderingServer.material_set_param(rid, &"_river_ownership", ownership.texture.get_rid())
	RenderingServer.material_set_param(rid, &"_river_ownership_origin", ownership.bounds.position)
	RenderingServer.material_set_param(rid, &"_river_ownership_span", ownership.bounds.size)
