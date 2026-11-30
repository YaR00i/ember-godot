extends RefCounted
## Grid footprint for authored actions. Both preview and release query the
## current battlefield with the same stored aim.

const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func aim_is_visible(state: Dictionary, action: Dictionary, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	return not action.get("aimNeedsSight", true) or Terrain.has_line_of_sight(state, from_cell, to_cell)


static func project(state: Dictionary, action: Dictionary, origin: Vector2i, aim: Vector2i) -> Dictionary:
	var cells: Array[Vector2i] = []
	var barriers: Array[Vector2i] = []
	var projection := {"cells": cells, "barriers": barriers}
	if not _inside(state, origin) or not _inside(state, aim):
		return projection
	var shape := str(action.get("areaShape", "point"))
	var anchor := str(action.get("areaAnchor", "aim"))
	var center := origin if anchor == "actor" or shape == "line" else aim
	var extent := clampi(int(action.get("areaSize", 1)), 1, 12)
	var bounds := _shape_cells(state, shape, center, aim, extent)
	var wall_rule := str(action.get("areaWalls", "stop"))
	var connected := _connected(state, center, extent) if wall_rule == "around" else {}
	for cell: Vector2i in bounds:
		if wall_rule == "through":
			if not _blocked(state, cell):
				cells.append(cell)
			continue
		if wall_rule == "around":
			if connected.has(cell):
				cells.append(cell)
			continue
		var previous := center
		var blocked_ray := false
		for step: Vector2i in Terrain.line_cells(center, cell):
			if Terrain.world_edge_blocked(state, previous, step):
				blocked_ray = true
				break
			if _blocked(state, step):
				var definition := Terrain.cell_definition(state, step)
				if wall_rule == "break" and step not in barriers and "breakable_barrier" in definition.get("tags", []) \
					and not state.get("fieldGeometry", {}).get("blocked", {}).has(step):
					barriers.append(step)
				blocked_ray = true
				break
			previous = step
		if not blocked_ray and Terrain.has_line_of_sight(state, center, cell):
			cells.append(cell)
	return projection


static func _shape_cells(state: Dictionary, shape: String, center: Vector2i, aim: Vector2i, extent: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	match shape:
		"line":
			if center == aim:
				return cells
			var heading := Vector2(aim - center).normalized()
			var major := maxf(absf(heading.x), absf(heading.y))
			for point: Vector2i in Terrain.line_cells(center, center + Vector2i((heading * float(extent) / major).round())):
				if point != center and _inside(state, point):
					cells.append(point)
		"radius":
			for y in range(center.y - extent, center.y + extent + 1):
				for x in range(center.x - extent, center.x + extent + 1):
					var point := Vector2i(x, y)
					if _inside(state, point) and absi(x - center.x) + absi(y - center.y) <= extent:
						cells.append(point)
		_:
			cells.append(center)
	return cells


static func _connected(state: Dictionary, center: Vector2i, extent: int) -> Dictionary:
	if _blocked(state, center):
		return {}
	var visited := {center: 0}
	var queue: Array[Vector2i] = [center]
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		var distance := int(visited[cell]) + 1
		if distance > extent:
			continue
		for direction: Vector2i in SIDES:
			var next := cell + direction
			if not _inside(state, next) or visited.has(next) or _blocked(state, next):
				continue
			if not Terrain.can_step(state, cell, next):
				continue
			visited[next] = distance
			queue.append(next)
	return visited


static func _inside(state: Dictionary, cell: Vector2i) -> bool:
	var grid: Dictionary = state.get("grid", {})
	return cell.x >= 0 and cell.y >= 0 and cell.x < int(grid.get("width", 0)) and cell.y < int(grid.get("height", 0))


static func _blocked(state: Dictionary, cell: Vector2i) -> bool:
	return bool(Terrain.cell_definition(state, cell).get("blocked", true))
