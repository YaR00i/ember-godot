extends RefCounted
## Waterline contours of terrain, quays and piers, shared by swell and local ripples.

const REACH := 2.1
const SURF_REACH := 24.0
# Contact alpha: 1 = masonry (also the legacy value), 0.76 = pile, 0.5 = terrain.
const PILE_CONTACT := 0.76

static func _structures(props: Node3D, level: float, piles: Dictionary = {}) -> Array[Vector4]:
	var sections: Array[Vector4] = []
	for piece in props.get_children():
		if not piece is Node3D or not piece.is_visible_in_tree(): continue
		var supports := piece.get_node_or_null("BridgeSupports") as MeshInstance3D
		if supports != null:
			var first := sections.size()
			_slice(supports, level, sections)
			for index in range(first, sections.size()): piles[index] = true
		for wall in piece.get_children():
			if not str(wall.name).begins_with("ПодпорнаяКладка"): continue
			var masonry := wall.get_node_or_null("Кладка") as MeshInstance3D
			if masonry != null: _slice(masonry, level, sections)
	return sections


static func build(props: Node3D, level: float, field = null) -> Dictionary:
	var piles := {}
	var sections := _structures(props, level, piles)
	var built_count := sections.size()
	if field != null:
		_add_terrain_edges(field, level, sections)
		_block_ripple_neighbors(field, sections, built_count, level)
	if sections.is_empty(): return {}
	var bounds := Rect2(Vector2(sections[0].x, sections[0].y), Vector2.ZERO)
	for edge in sections:
		bounds = bounds.expand(Vector2(edge.x, edge.y)).expand(Vector2(edge.z, edge.w))
	bounds = bounds.grow(REACH + 0.25)
	var spacing := maxf(0.17, maxf(bounds.size.x, bounds.size.y) / 768.0)
	var size := Vector2i((bounds.size / spacing).ceil())
	var pixel := bounds.size / Vector2(size)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 0.5, 0.5, 0.0))
	for edge_index in sections.size():
		var edge := sections[edge_index]
		var built := edge_index < built_count
		var kind := (PILE_CONTACT if piles.has(edge_index) else 1.0) if built else 0.5
		var a := Vector2(edge.x, edge.y)
		var b := Vector2(edge.z, edge.w)
		var pad := Vector2.ONE * REACH
		var low := Vector2i(((a.min(b) - pad - bounds.position) / pixel).floor()).max(Vector2i.ZERO)
		var high := Vector2i(((a.max(b) + pad - bounds.position) / pixel).ceil()).min(size)
		for y in range(low.y, high.y):
			for x in range(low.x, high.x):
				var at := bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * pixel
				var delta := at - Geometry2D.get_closest_point_to_segment(at, a, b)
				var distance := delta.length() / REACH
				var prior := image.get_pixel(x, y)
				if distance >= 1.0 or distance + (0.12 if not built and prior.a > 0.75 else 0.0) >= prior.r: continue
				var normal := delta.normalized() * 0.5 + Vector2(0.5, 0.5)
				image.set_pixel(x, y, Color(distance, normal.x, normal.y, kind))
	return {"image": image, "bounds": bounds, "sections": sections.size(), "built": built_count}

static func surf_contour(level: float, field) -> Dictionary:
	var edges: Array[Vector4] = []
	_add_terrain_edges(field, level, edges)
	if edges.is_empty(): return {}
	var bounds := Rect2(Vector2(edges[0].x, edges[0].y), Vector2.ZERO)
	for edge in edges:
		bounds = bounds.expand(Vector2(edge.x, edge.y)).expand(Vector2(edge.z, edge.w))
	bounds = bounds.grow(SURF_REACH + 0.5)
	var spacing := maxf(0.45, maxf(bounds.size.x, bounds.size.y) / 512.0)
	var size := Vector2i((bounds.size / spacing).ceil())
	var pixel := bounds.size / Vector2(size)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBAH)
	var nearest := PackedFloat32Array()
	var sources := PackedInt32Array()
	var normals := PackedVector2Array()
	nearest.resize(size.x * size.y)
	nearest.fill(SURF_REACH * SURF_REACH)
	sources.resize(nearest.size())
	sources.fill(-1)
	normals.resize(edges.size())
	var pad := pixel * 1.5
	for source in edges.size():
		var edge := edges[source]
		var a := Vector2(edge.x, edge.y)
		var b := Vector2(edge.z, edge.w)
		var tangent := b - a
		if tangent.length_squared() < 0.000001: continue
		var up := tangent.orthogonal().normalized()
		var mid := (a + b) * 0.5
		if _floor_height(field, mid + up * 0.48) < _floor_height(field, mid - up * 0.48):
			up = -up
		normals[source] = up
		var low := Vector2i(((a.min(b) - pad - bounds.position) / pixel).floor()).max(Vector2i.ZERO)
		var high := Vector2i(((a.max(b) + pad - bounds.position) / pixel).ceil()).min(size)
		for y in range(low.y, high.y):
			for x in range(low.x, high.x):
				var at := bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * pixel
				var delta := at - Geometry2D.get_closest_point_to_segment(at, a, b)
				var squared := delta.length_squared()
				var index := y * size.x + x
				if squared >= nearest[index]: continue
				nearest[index] = squared
				sources[index] = source
	# Carry nearby shoreline segments across the shelf. Evaluate the exact
	# segment distance at each texel to keep the close-in waterline precise.
	var origin := bounds.position + pixel * 0.5
	for stride_y: int in [1, -1]:
		for stride_x: int in [1, -1]:
			_sweep_surf(edges, sources, nearest, size, origin, pixel, Vector2i(stride_x, stride_y))
	for y in size.y:
		for x in size.x:
			var index := y * size.x + x
			var source := sources[index]
			if source < 0: continue
			var at := origin + Vector2(x, y) * pixel
			var up := normals[source]
			var edge := edges[source]
			var delta := at - Geometry2D.get_closest_point_to_segment(at, Vector2(edge.x, edge.y), Vector2(edge.z, edge.w))
			var distance := sqrt(nearest[index])
			var land := delta.dot(up) >= 0.0
			# At corners the side of the closest segment can differ from the
			# actual water/land side. Use the bed when it was sampled.
			if distance > 2.0 and field.bounds.has_point(at):
				var floor := _floor_height(field, at)
				if floor < 9999.0: land = floor >= level
			image.set_pixel(x, y, Color(distance if land else -distance, up.x, up.y, 1.0))
	return {"image": image, "bounds": bounds}


static func _sweep_surf(edges: Array[Vector4], sources: PackedInt32Array, nearest: PackedFloat32Array,
		size: Vector2i, origin: Vector2, pixel: Vector2, step: Vector2i) -> void:
	var x_start := 0 if step.x > 0 else size.x - 1
	var y_start := 0 if step.y > 0 else size.y - 1
	var x_end := size.x if step.x > 0 else -1
	var y_end := size.y if step.y > 0 else -1
	var offsets := [Vector2i(-step.x, 0), Vector2i(-step.x, -step.y),
		Vector2i(0, -step.y), Vector2i(step.x, -step.y)]
	var board := Rect2i(Vector2i.ZERO, size)
	for y in range(y_start, y_end, step.y):
		for x in range(x_start, x_end, step.x):
			var cell := Vector2i(x, y)
			var index := y * size.x + x
			var at := origin + Vector2(cell) * pixel
			for offset: Vector2i in offsets:
				var neighbor := cell + offset
				if not board.has_point(neighbor): continue
				var source := sources[neighbor.y * size.x + neighbor.x]
				if source < 0 or source == sources[index]: continue
				var edge := edges[source]
				var delta := at - Geometry2D.get_closest_point_to_segment(at, Vector2(edge.x, edge.y), Vector2(edge.z, edge.w))
				var squared := delta.length_squared()
				if squared >= nearest[index]: continue
				nearest[index] = squared
				sources[index] = source


static func _floor_height(field, at: Vector2) -> float:
	var grid: Vector2 = (at - field.bounds.position) / field.spacing
	var size: Vector2i = field.size
	var base := Vector2i(grid.floor()).clamp(Vector2i.ZERO, size - Vector2i(2, 2))
	var fraction := (grid - Vector2(base)).clamp(Vector2.ZERO, Vector2.ONE)
	var i := base.x + base.y * size.x
	var heights: PackedFloat32Array = field.floors
	return lerpf(lerpf(heights[i], heights[i + 1], fraction.x),
		lerpf(heights[i + size.x], heights[i + size.x + 1], fraction.x), fraction.y)


static func swell_exposure(props: Node3D, level: float, field) -> Dictionary:
	# Eight incoming headings. A blocked cell stops that heading. A little energy
	# spreads sideways from open water into the shadow on subsequent rows.
	var bounds: Rect2 = field.bounds
	var step := maxf(0.80, maxf(bounds.size.x, bounds.size.y) / 256.0)
	var size := Vector2i((bounds.size / step).ceil()).max(Vector2i(2, 2))
	var pixel := bounds.size / Vector2(size)
	var floor_size: Vector2i = field.size
	var floor_spacing: float = field.spacing
	var floors: PackedFloat32Array = field.floors
	var blocked := PackedByteArray()
	blocked.resize(size.x * size.y)
	for y in size.y:
		var fy := mini(roundi((y + 0.5) * pixel.y / floor_spacing), floor_size.y - 1)
		for x in size.x:
			var fx := mini(roundi((x + 0.5) * pixel.x / floor_spacing), floor_size.x - 1)
			var floor_height := floors[fy * floor_size.x + fx]
			blocked[y * size.x + x] = int(floor_height > level + 0.075 and floor_height < 9999.0)
	for section in _structures(props, level):
		var a := (Vector2(section.x, section.y) - bounds.position) / pixel
		var b := (Vector2(section.z, section.w) - bounds.position) / pixel
		var count := maxi(1, ceili(a.distance_to(b) * 3.0))
		for sample in count + 1:
			var cell := Vector2i(a.lerp(b, float(sample) / count).floor())
			if Rect2i(Vector2i.ZERO, size).has_point(cell):
				blocked[cell.y * size.x + cell.x] = 1
	var channels := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
		Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var images: Array[Image] = []
	for group in 2:
		var pixels := PackedByteArray()
		pixels.resize(blocked.size() * 4)
		for channel in 4:
			var exposure := _propagate_swell(blocked, size, channels[group * 4 + channel])
			for cell in blocked.size():
				pixels[cell * 4 + channel] = exposure[cell]
		images.append(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, pixels))
	return {"images": images, "bounds": bounds}


static func _propagate_swell(blocked: PackedByteArray, size: Vector2i, direction: Vector2i) -> PackedByteArray:
	var field := PackedByteArray()
	field.resize(blocked.size())
	var along_x := direction.y == 0
	var along := direction.x if along_x else direction.y
	var across := 0 if along_x else direction.x
	var rows := size.x if along_x else size.y
	var columns := size.y if along_x else size.x
	for row in rows:
		var at := row if along > 0 else rows - 1 - row
		var prior := at - along
		for column in columns:
			var cell := column * size.x + at if along_x else at * size.x + column
			if blocked[cell] != 0: continue
			if row == 0 or column - across < 0 or column - across >= columns:
				field[cell] = 255
				continue
			var previous_column := column - across
			var previous := previous_column * size.x + prior if along_x else prior * size.x + previous_column
			var stride := size.x if along_x else 1
			var left: int = field[previous - stride] if previous_column > 0 else 255
			var right: int = field[previous + stride] if previous_column + 1 < columns else 255
			field[cell] = roundi(field[previous] * 0.76 + (left + right) * 0.12)
	return field


static func _add_terrain_edges(field, level: float, sections: Array[Vector4]) -> void:
	var size: Vector2i = field.size
	var floors: PackedFloat32Array = field.floors
	var origin: Vector2 = field.bounds.position
	var spacing: float = field.spacing
	var corners := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	for z in size.y - 1:
		for x in size.x - 1:
			var index := z * size.x + x
			var a := floors[index]
			var b := floors[index + 1]
			var c := floors[index + size.x + 1]
			var d := floors[index + size.x]
			if minf(minf(a, b), minf(c, d)) >= level or maxf(maxf(a, b), maxf(c, d)) < level:
				continue
			if maxf(maxf(a, b), maxf(c, d)) >= 9999.0: continue
			var heights := [a, b, c, d]
			var at := origin + Vector2(x, z) * spacing
			var ends := PackedVector2Array()
			for edge in 4:
				var other := (edge + 1) % 4
				if (heights[edge] >= level) == (heights[other] >= level): continue
				var fraction := inverse_lerp(heights[edge], heights[other], level)
				ends.append(at + Vector2(corners[edge]).lerp(corners[other], fraction) * spacing)
			if ends.size() == 2:
				sections.append(Vector4(ends[0].x, ends[0].y, ends[1].x, ends[1].y))
			elif ends.size() == 4:
				var center_matches_corner := (a >= level) == ((a + b + c + d) * 0.25 >= level)
				var first := 1 if center_matches_corner else 0
				var second := (first + 2) % 4
				for edge: int in [first, second]:
					var next := (edge + 1) % 4
					sections.append(Vector4(ends[edge].x, ends[edge].y, ends[next].x, ends[next].y))


static func _block_ripple_neighbors(field, sections: Array[Vector4], built_count: int, level: float) -> void:
	if built_count == 0: return
	var size: Vector2i = field.size
	var wet := PackedInt32Array()
	wet.resize(size.x * size.y)
	wet.fill(-1)
	for index in field.wet_indices.size(): wet[field.wet_indices[index]] = index
	var origin: Vector2 = field.bounds.position
	var spacing: float = field.spacing
	var levels: PackedFloat32Array = field.levels
	var neighbors: PackedInt32Array = field.neighbors
	var advection: PackedInt32Array = field.advection_neighbors
	var blocked := 0
	for index in built_count:
		var edge := sections[index]
		var a := (Vector2(edge.x, edge.y) - origin) / spacing
		var b := (Vector2(edge.z, edge.w) - origin) / spacing
		var low := (Vector2i(a.min(b).floor()) - Vector2i.ONE).max(Vector2i.ZERO)
		var high := Vector2i(a.max(b).ceil()).min(size - Vector2i(2, 2))
		for z in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := z * size.x + x
				var here := wet[cell]
				if here < 0 or absf(levels[cell] - level) >= 0.10: continue
				var pos := Vector2(x, z)
				for axis in 2:
					var across := cell + (1 if axis == 0 else size.x)
					var there := wet[across]
					if there < 0 or absf(levels[across] - level) >= 0.10 or neighbors[here * 4 + axis * 2 + 1] != across: continue
					var delta := Vector2.RIGHT if axis == 0 else Vector2.DOWN
					if Geometry2D.segment_intersects_segment(a, b, pos, pos + delta) == null: continue
					neighbors[here * 4 + axis * 2 + 1] = cell
					neighbors[there * 4 + axis * 2] = across
					if advection[here * 2 + axis] == across: advection[here * 2 + axis] = cell
					if advection[there * 2 + axis] == cell: advection[there * 2 + axis] = across
					blocked += 1
	field.neighbors = neighbors
	field.advection_neighbors = advection
	print("MARINE_RIPPLE_CONTACTS blocked=", blocked)


static func _slice(mesh_node: MeshInstance3D, level: float, sections: Array[Vector4]) -> void:
	if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): return
	var pose := mesh_node.global_transform
	var box: AABB = pose * mesh_node.get_aabb()
	if level < box.position.y or level > box.end.y: return
	var triangles := mesh_node.mesh.get_faces()
	for i in range(0, triangles.size(), 3):
		var ends := PackedVector2Array()
		for edge in 3:
			var a := pose * triangles[i + edge]
			var b := pose * triangles[i + (edge + 1) % 3]
			if (a.y > level) == (b.y > level): continue
			var at := a.lerp(b, (level - a.y) / (b.y - a.y))
			ends.append(Vector2(at.x, at.z))
		if ends.size() == 2 and ends[0].distance_squared_to(ends[1]) > 0.00001:
			sections.append(Vector4(ends[0].x, ends[0].y, ends[1].x, ends[1].y))
