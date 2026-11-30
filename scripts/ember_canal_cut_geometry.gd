@tool
extends RefCounted
## Subtract vertical openings from the baked quay while preserving its materials.

const EPSILON := 0.00001


static func cut(mesh: Mesh, world: Transform3D, openings: Array[Dictionary]) -> ArrayMesh:
	var result := ArrayMesh.new()
	var cuts: Array[Dictionary] = []
	for opening in openings:
		cuts.append({"frame": opening.frame.affine_inverse() * world, "bounds": opening.bounds})
	for surface_index in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface_index) != Mesh.PRIMITIVE_TRIANGLES: return null
		var arrays := mesh.surface_get_arrays(surface_index)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := positions.size() if indices.is_empty() else indices.size()
		var output := SurfaceTool.new()
		output.begin(Mesh.PRIMITIVE_TRIANGLES)
		output.set_material(mesh.surface_get_material(surface_index))
		for index in range(0, count, 3):
			var polygon: Array[Dictionary] = []
			for corner in 3:
				var at := index + corner if indices.is_empty() else indices[index + corner]
				polygon.append({"position": positions[at],
					"normal": normals[at] if not normals.is_empty() else Vector3.UP,
					"uv": uvs[at] if not uvs.is_empty() else Vector2.ZERO,
					"color": colors[at] if not colors.is_empty() else Color.WHITE})
			var pieces: Array[Array] = [polygon]
			for opening in cuts:
				var split: Array[Array] = []
				for piece: Array[Dictionary] in pieces:
					split.append_array(_outside(piece, opening.frame, opening.bounds))
				pieces = split
			for piece: Array[Dictionary] in pieces:
				_emit(output, piece, not uvs.is_empty(), not colors.is_empty())
		if output.get_primitive_type() == Mesh.PRIMITIVE_TRIANGLES:
			output.commit(result)
	return result if result.get_surface_count() > 0 else null


static func _outside(polygon: Array[Dictionary], frame: Transform3D, bounds: Rect2) -> Array[Array]:
	var rectangle := Rect2()
	for index in polygon.size():
		var at: Vector3 = frame * polygon[index].position
		var point := Vector2(at.x, at.z)
		rectangle = Rect2(point, Vector2.ZERO) if index == 0 else rectangle.expand(point)
	if not bounds.intersects(rectangle.grow(EPSILON), true): return [polygon]
	var outside: Array[Array] = []
	var remainder := polygon
	for plane in [Vector3(1,0,-bounds.position.x), Vector3(-1,0,bounds.end.x),
			Vector3(0,1,-bounds.position.y), Vector3(0,-1,bounds.end.y)]:
		if remainder.is_empty(): break
		var outside_count := 0
		for vertex in remainder:
			if _distance(frame * vertex.position, plane) < -EPSILON: outside_count += 1
		# Triangles on a cut plane belong to only one side.
		if outside_count == 0: continue
		if outside_count == remainder.size():
			outside.append(remainder)
			break
		var part := _half_plane(remainder, frame, plane, false)
		if part.size() >= 3: outside.append(part)
		remainder = _half_plane(remainder, frame, plane, true)
	return outside


static func _half_plane(polygon: Array[Dictionary], frame: Transform3D,
		plane: Vector3, inside: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var previous: Dictionary = polygon[-1]
	var previous_distance := _distance(frame * previous.position, plane)
	for current in polygon:
		var distance := _distance(frame * current.position, plane)
		var keep_previous := previous_distance >= 0.0 if inside else previous_distance <= 0.0
		var keep_current := distance >= 0.0 if inside else distance <= 0.0
		if keep_previous != keep_current:
			var fraction := previous_distance / (previous_distance - distance)
			result.append({"position": previous.position.lerp(current.position, fraction),
				"normal": previous.normal.lerp(current.normal, fraction).normalized(),
				"uv": previous.uv.lerp(current.uv, fraction),
				"color": previous.color.lerp(current.color, fraction)})
		if keep_current: result.append(current)
		previous = current
		previous_distance = distance
	return result


static func _distance(point: Vector3, plane: Vector3) -> float:
	return point.x * plane.x + point.z * plane.y + plane.z


static func _emit(output: SurfaceTool, polygon: Array[Dictionary], has_uv: bool, has_color: bool) -> void:
	for index in range(1, polygon.size() - 1):
		var a: Vector3 = polygon[0].position
		var b: Vector3 = polygon[index].position
		var c: Vector3 = polygon[index + 1].position
		if (b - a).cross(c - a).length_squared() < EPSILON * EPSILON: continue
		for vertex in [polygon[0], polygon[index], polygon[index + 1]]:
			output.set_normal(vertex.normal)
			if has_uv: output.set_uv(vertex.uv)
			if has_color: output.set_color(vertex.color)
			output.add_vertex(vertex.position)
