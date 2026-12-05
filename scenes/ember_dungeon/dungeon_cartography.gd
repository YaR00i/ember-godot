extends RefCounted
## Observed floor cells are part of the existing run record. A room visit uses
## the dungeon's room flags. Neither camera position nor UI changes discover tiles.

signal chart_changed
signal party_moved

const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const STEPS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const SIGHT_STEPS := 5
const MAX_CELLS := 18000
const UNSEEN := Vector2i(1 << 29, 1 << 29)

var ink: Dictionary[Vector2i, int] = {}
var markers: Array[Dictionary] = []
var party := Vector2.ZERO
var heading := Vector2.UP
var _floor: Dictionary
var _visited: Dictionary
var _opened: Dictionary
var _survey: Dictionary[Vector2i, int] = {}
var _room_by_cell: Dictionary[Vector2i, int] = {}
var _rooms: Array[Dictionary] = []
var _secret_cells: Dictionary[Vector2i, String] = {}
var _landmarks: Array[Dictionary] = []
var _doors: Array[Dictionary] = []
var _last_cell := UNSEEN
var _current_room := -1


func bind_plan(plan: Dictionary, visited: Dictionary, opened: Dictionary, saved: Array) -> void:
	_floor = plan.get("floor", {})
	_visited = visited
	_opened = opened
	for slot in plan.get("rooms", []).size():
		var room: Dictionary = plan.rooms[slot]
		var bounds: Rect2i = room.bounds
		var cells: Array[Vector2i] = []
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				var cell := Vector2i(x, y)
				if not _floor.has(cell):
					continue
				_room_by_cell[cell] = slot
				cells.append(cell)
				if room.get("role") == "secret":
					_secret_cells[cell] = room.id
		_rooms.append({"cells": cells, "secret": str(room.id) if room.get("role") == "secret" else ""})
	for passage: Dictionary in plan.get("passages", []):
		var destination: Dictionary = plan.rooms[passage.edge.y]
		if destination.get("role") == "secret":
			for cell in Floor.secret_corridor(plan, passage):
				_secret_cells[cell] = destination.id
			var tangent := Vector2i(-passage.axis.y, passage.axis.x)
			for cell: Vector2i in [passage.door - tangent, passage.door, passage.door + tangent]:
				_secret_cells[cell] = destination.id
	for row: Array in saved:
		var cell := Vector2i(int(row[0]), int(row[1]))
		if _floor.has(cell) and not _hidden(cell):
			_survey[cell] = int(row[2])
	_rebuild_ink()


func add_landmark(cell: Vector2i, kind: StringName, node: Node3D) -> void:
	_landmarks.append({"cell": cell, "kind": kind, "node": node})
	_last_cell = UNSEEN


func add_door(cell: Vector2i, axis: Vector2i, node: Node3D, secret := "") -> void:
	var tangent := Vector2i(-axis.y, axis.x)
	_doors.append({"cell": cell, "cells": [cell - tangent, cell, cell + tangent], "node": node, "secret": secret})
	if node != null:
		node.tree_exited.connect(func(): _last_cell = UNSEEN, CONNECT_ONE_SHOT)
	_last_cell = UNSEEN


func observe(at: Vector2, facing: Vector2, force := false) -> int:
	if at.distance_squared_to(party) > 0.0025 or facing.distance_squared_to(heading) > 0.0016:
		party = at
		heading = facing
		party_moved.emit()
	var cell := Vector2i(at.floor())
	if not force and _last_cell == cell:
		return _current_room
	var modified := force or _last_cell == UNSEEN
	_last_cell = cell
	_current_room = int(_room_by_cell.get(cell, -1)) if not _hidden(cell) else -1
	if _current_room >= 0 and not _visited.has(_current_room):
		_visited[_current_room] = true
		modified = true
	if not _floor.has(cell) or _hidden(cell):
		return _current_room
	if int(_survey.get(cell, 0)) != 2:
		_survey[cell] = 2
		modified = modified or _current_room < 0
	var barriers := {}
	for door in _doors:
		if _door_closed(door):
			for stop: Vector2i in door.cells:
				barriers[stop] = not str(door.secret).is_empty()
	var scanned := {cell: true}
	var frontier: Array[Vector2i] = [cell]
	for step in SIGHT_STEPS:
		var next: Array[Vector2i] = []
		for origin in frontier:
			for offset: Vector2i in STEPS:
				var candidate := origin + offset
				if scanned.has(candidate) or not _floor.has(candidate) or _hidden(candidate) or bool(barriers.get(candidate, false)):
					continue
				scanned[candidate] = true
				if not _survey.has(candidate):
					_survey[candidate] = 1
					modified = true
				if not barriers.has(candidate):
					next.append(candidate)
		frontier = next
		if frontier.is_empty():
			break
	if modified:
		_rebuild_ink()
	return _current_room


func _hidden(cell: Vector2i) -> bool:
	return _secret_cells.has(cell) and not _opened.has(_secret_cells[cell])


func _door_closed(door: Dictionary) -> bool:
	return is_instance_valid(door.node) and not door.node.is_queued_for_deletion()


func _rebuild_ink() -> void:
	ink = _survey.duplicate()
	for slot: int in _visited:
		if slot < 0 or slot >= _rooms.size():
			continue
		var room: Dictionary = _rooms[slot]
		if str(room.secret).is_empty() or _opened.has(room.secret):
			for cell: Vector2i in room.cells:
				if not _hidden(cell):
					ink[cell] = 2
	markers.clear()
	for row in _landmarks:
		if not _survey.has(row.cell) or _hidden(row.cell) or not is_instance_valid(row.node) or not row.node.visible:
			continue
		var kind: StringName = row.kind
		if kind == &"chest" and row.node is EmberRegion and row.node._chest_is_open():
			kind = &"opened"
		markers.append({"cell": row.cell, "kind": kind})
	for door in _doors:
		var cell: Vector2i = door.cell
		if (str(door.secret).is_empty() or _opened.has(door.secret)) and _survey.has(cell):
			markers.append({"cell": cell, "kind": &"locked" if _door_closed(door) else &"door"})
	chart_changed.emit()


func records() -> Array:
	var rows := []
	for cell in _survey:
		rows.append([cell.x, cell.y, _survey[cell]])
	return rows


static func valid_records(value: Variant, floor := {}) -> bool:
	if not value is Array or value.size() > MAX_CELLS:
		return false
	var unique := {}
	for row: Variant in value:
		if not row is Array or row.size() != 3 or not row.all(_whole_number):
			return false
		var cell := Vector2i(int(row[0]), int(row[1]))
		if unique.has(cell) or int(row[2]) not in [1, 2] or (not floor.is_empty() and not floor.has(cell)):
			return false
		unique[cell] = true
	return true


static func _whole_number(value: Variant) -> bool:
	return (value is int or value is float) and absf(float(value)) < 100000.0 and float(value) == floorf(float(value))
