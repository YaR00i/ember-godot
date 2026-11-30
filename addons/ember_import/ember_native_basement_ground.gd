@tool
extends RefCounted
## Moves the Terrain3D hole bit for a cellar while leaving the ground data in place.

const CELLS_META := &"_ember_basement_ground_cells"
const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


static func point(cell: Vector2i, spacing: float) -> Vector3:
	return Vector3(cell.x * spacing, 0, cell.y * spacing)


static func stage(terrain: Terrain3D, frame: Transform3D, outlines: Array[PackedVector2Array],
		saved: PackedVector2Array, shift: Vector2i) -> Dictionary:
	var spacing := terrain.vertex_spacing
	var data := terrain.data
	var found := _existing_cells(terrain, frame, outlines)
	var old := {}
	for cell: Vector2 in saved:
		var vertex := Vector2i(cell)
		if not found.has(vertex):
			return {"error": "Выемка подвала изменена вручную. Проверь землю под домом."}
		old[vertex] = true
	if old.is_empty():
		old = found
		if old.is_empty(): return {"error": "Под подвалом не найдена выемка Terrain3D."}
		# An older house has no record of its cut. Do not adopt part of a larger opening.
		for cell: Vector2i in old:
			for direction: Vector2i in NEIGHBORS:
				var neighbor := cell + direction
				if not old.has(neighbor) and _hole(data, point(neighbor, spacing)):
					return {"error": "Выемка подвала соединена с другой выемкой Terrain3D."}
	var close := {}
	var open := {}
	var next := PackedVector2Array()
	for cell: Vector2i in old:
		if not _hole(data, point(cell, spacing)):
			return {"error": "Выемка подвала изменена вручную. Проверь землю под домом."}
		var target := cell + shift
		var at := point(target, spacing)
		if data.get_region(data.get_region_location(at)) == null:
			return {"error": "Подвал выходит за пределы Terrain3D."}
		if not old.has(target):
			if data.get_control_hole(at):
				return {"error": "Подвал попадает на другую выемку Terrain3D."}
			open[target] = true
		if not old.has(cell - shift): close[cell] = true
		next.append(Vector2(target))
	return {"before": old, "close": close, "open": open, "next": next, "spacing": spacing}


static func stage_new(terrain: Terrain3D, frame: Transform3D, outlines: Array[PackedVector2Array]) -> Dictionary:
	var open := _outline_cells(terrain, frame, outlines)
	if open.is_empty(): return {"error": "Подвал слишком мал для сетки Terrain3D."}
	var next := PackedVector2Array()
	for cell: Vector2i in open:
		var at := point(cell, terrain.vertex_spacing)
		if terrain.data.get_region(terrain.data.get_region_location(at)) == null or _hole(terrain.data, at):
			return {"error": "Подвал выходит за Terrain3D или пересекает другую выемку."}
		for direction: Vector2i in NEIGHBORS:
			if _hole(terrain.data, point(cell + direction, terrain.vertex_spacing)):
				return {"error": "Оставьте место между подвалом и другой выемкой Terrain3D."}
		next.append(Vector2(cell))
	return {"close": {}, "open": open, "next": next, "spacing": terrain.vertex_spacing}


static func relocate(terrain: Terrain3D, source: Transform3D, target: Transform3D,
		outlines: Array[PackedVector2Array], saved: PackedVector2Array) -> Dictionary:
	var previous := stage(terrain, source, outlines, saved, Vector2i.ZERO)
	if previous.has("error"): return previous
	var cells := _outline_cells(terrain, target, outlines)
	if cells.is_empty(): return {"error": "Подвал слишком мал для сетки Terrain3D."}
	var data := terrain.data
	var spacing := terrain.vertex_spacing
	var old: Dictionary = previous.before
	var close := {}
	var open := {}
	var next := PackedVector2Array()
	for cell: Vector2i in cells:
		var at := point(cell, spacing)
		if data.get_region(data.get_region_location(at)) == null:
			return {"error": "Подвал выходит за пределы Terrain3D."}
		for vertex: Vector2i in [cell, cell + Vector2i.LEFT, cell + Vector2i.RIGHT, cell + Vector2i.UP, cell + Vector2i.DOWN]:
			if not old.has(vertex) and _hole(data, point(vertex, spacing)):
				return {"error": "Оставьте место между подвалом и другой выемкой Terrain3D."}
		if not old.has(cell): open[cell] = true
		next.append(Vector2(cell))
	for cell: Vector2i in old:
		if not cells.has(cell): close[cell] = true
	return {"before": old, "close": close, "open": open, "next": next, "spacing": spacing}


static func _existing_cells(terrain: Terrain3D, frame: Transform3D, outlines: Array[PackedVector2Array]) -> Dictionary:
	var cells := _outline_cells(terrain, frame, outlines)
	for cell: Vector2i in cells.keys():
		if not _hole(terrain.data, point(cell, terrain.vertex_spacing)): cells.erase(cell)
	return cells


static func _outline_cells(terrain: Terrain3D, frame: Transform3D, outlines: Array[PackedVector2Array]) -> Dictionary:
	var cells := {}
	var spacing := terrain.vertex_spacing
	for outline in outlines:
		if outline.size() < 3: continue
		var polygon := PackedVector2Array()
		for vertex in outline:
			var at := frame * Vector3(vertex.x, 0, vertex.y)
			polygon.append(Vector2(at.x, at.z) / spacing)
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for vertex in polygon: bounds = bounds.expand(vertex)
		for z in range(ceili(bounds.position.y - 0.001), floori(bounds.end.y + 0.001) + 1):
			for x in range(ceili(bounds.position.x - 0.001), floori(bounds.end.x + 0.001) + 1):
				var at := Vector2(x, z)
				if Geometry2D.is_point_in_polygon(at, polygon):
					cells[Vector2i(x, z)] = true
	return cells


static func _hole(data: Terrain3DData, at: Vector3) -> bool:
	return data.get_region(data.get_region_location(at)) != null and data.get_control_hole(at)


static func restored_height(terrain: Terrain3D, at: Vector2, restored: Dictionary) -> float:
	var grid := at / terrain.vertex_spacing
	var cell := Vector2i(grid.floor())
	var corners := [cell, cell + Vector2i.RIGHT, cell + Vector2i.DOWN, cell + Vector2i.ONE]
	if not corners.any(func(vertex: Vector2i): return restored.has(vertex)): return NAN
	var fraction := grid - Vector2(cell)
	var heights := PackedFloat32Array()
	for vertex: Vector2i in corners:
		var pos := point(vertex, terrain.vertex_spacing)
		if _hole(terrain.data, pos) and not restored.has(vertex): return NAN
		var height := terrain.data.get_pixel(Terrain3DRegion.TYPE_HEIGHT, pos).r
		if not is_finite(height): return NAN
		heights.append(height)
	return lerpf(lerpf(heights[0], heights[1], fraction.x), lerpf(heights[2], heights[3], fraction.x), fraction.y)


static func apply(terrain: Terrain3D, patch: Dictionary, forward: bool) -> void:
	var data := terrain.data
	var touched := {}
	for key: String in ["close", "open"]:
		for cell: Vector2i in patch[key]:
			var at := point(cell, patch.spacing)
			data.set_control_hole(at, (key == "open") == forward)
			touched[data.get_region_location(at)] = true
	for key: Vector2i in touched:
		var region := data.get_region(key)
		region.modified = true
		region.edited = true
	data.update_maps(Terrain3DRegion.TYPE_CONTROL, false, false)
	var collision := terrain.collision
	if collision != null and collision.is_enabled() and (not Engine.is_editor_hint() or collision.is_editor_mode()):
		collision.update(Vector2i(2147483647, 2147483647), true)
	for key: Vector2i in touched:
		data.get_region(key).edited = false

