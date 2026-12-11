extends RefCounted
## An embedded room graph. Every edge owns a separate walkable corridor.

const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const REVISION := 1
const MAX_ATTEMPTS := 8
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const ROLES := ["entry", "exit", "battle", "hard", "rest", "loot", "cache", "puzzle", "secret"]


static func seed_for(run_seed: int, floor_number: int, stream: String, slot := 0) -> int:
	return 1 + ("%d/%d/%d/%s/%d" % [REVISION, run_seed, floor_number, stream, slot]).hash()


static func topology(run_seed: int, floor_number: int, attempt := 0, fallback := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(run_seed, floor_number, "graph", attempt)
	var main_count := 4 if fallback else rng.randi_range(4, 5)
	var room_count := 5 if fallback else rng.randi_range(main_count + 1, 8)
	var positions: Array[Vector2i] = [Vector2i.ZERO]
	var edges: Array[Vector2i] = []
	var route: Array[int] = [0]
	var roles: Array[String] = ["entry"]
	var required: Array[int] = []
	for index in range(1, main_count):
		var before := index - 1
		var choices := _unoccupied_neighbours(positions[before], positions)
		if choices.is_empty():
			return {}
		positions.append(choices[0] if fallback else choices[rng.randi_range(0, choices.size() - 1)])
		edges.append(Vector2i(before, index))
		route.append(index)
		if index == main_count - 1:
			roles.append("exit")
		elif index == 1 or index == main_count - 2:
			roles.append("battle")
			required.append(index)
		else:
			roles.append("rest")
	var purpose := RandomNumberGenerator.new()
	purpose.seed = seed_for(run_seed, floor_number, "purpose", attempt)
	var encounters := required.size()
	for index in range(main_count, room_count):
		var parents: Array[int] = []
		for slot in range(0, index):
			if roles[slot] not in ["exit", "secret"] and not _unoccupied_neighbours(positions[slot], positions).is_empty():
				parents.append(slot)
		if parents.is_empty():
			return {}
		var parent := 0 if fallback else parents[rng.randi_range(0, parents.size() - 1)]
		var choices := _unoccupied_neighbours(positions[parent], positions)
		positions.append(positions[parent] + Vector2i.UP if fallback else choices[rng.randi_range(0, choices.size() - 1)])
		edges.append(Vector2i(parent, index))
		if index == main_count:
			var supply_types := ["cache", "puzzle", "secret"]
			roles.append("cache" if fallback else supply_types[purpose.randi_range(0, supply_types.size() - 1)])
		elif encounters < 4 and purpose.randi_range(0, 2) != 0:
			roles.append("hard")
			encounters += 1
		else:
			roles.append("loot" if "rest" in roles else "rest")
	if not fallback and rng.randi_range(0, 2) != 0:
		var extra: Array[Vector2i] = []
		for a in positions.size():
			for b in range(a + 1, positions.size()):
				var edge := Vector2i(a, b)
				if ((positions[a] - positions[b]).length_squared() == 1 and edge not in edges
					and Vector2i(b, a) not in edges and roles[a] not in ["exit", "secret"] and roles[b] not in ["exit", "secret"]):
					extra.append(edge)
		if not extra.is_empty():
			edges.append(extra[rng.randi_range(0, extra.size() - 1)])
	return {"positions": positions, "edges": edges, "route": route, "roles": roles,
		"required": required, "exit": main_count - 1, "attempt": attempt, "fallback": fallback}


static func _unoccupied_neighbours(origin: Vector2i, positions: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction in DIRECTIONS:
		if origin + direction not in positions:
			result.append(origin + direction)
	return result


static func spatial(run_seed: int, floor_number: int, graph: Dictionary, specs: Array[Dictionary]) -> Dictionary:
	if graph.is_empty() or specs.size() != graph.roles.size():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(run_seed, floor_number, "geometry", int(graph.attempt))
	var pitch := 26
	for spec in specs:
		var size: Vector2i = spec.max_size
		pitch = maxi(pitch, maxi(size.x, size.y) + 10)
	var rooms: Array[Dictionary] = []
	var members := {}
	var cells := {}
	for index in specs.size():
		var room := Layout._room(specs[index], rng)
		var point: Vector2i = graph.positions[index]
		if index != 0 and not graph.fallback:
			point = point * pitch + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		else:
			point *= pitch
		Layout._place(room, point)
		for prior in rooms:
			if room.bounds.intersects(prior.bounds):
				return {}
		room["cache"] = Vector2i.ZERO
		room["cache_facing"] = -1
		room["role"] = graph.roles[index]
		room["id"] = room_id(floor_number, index)
		room["wallTop"] = 1.38 if room.role in ["hard", "exit"] else 0.88 if room.role in ["rest", "cache", "entry"] else 1.08
		var local := {}
		Layout._carve_room(local, room)
		for cell: Vector2i in local:
			members[cell] = index
		cells.merge(local)
		rooms.append(room)
	var passages: Array[Dictionary] = []
	var corridors := {}
	for edge: Vector2i in graph.edges:
		var a: Dictionary = rooms[edge.x]
		var b: Dictionary = rooms[edge.y]
		var direction: Vector2i = graph.positions[edge.y] - graph.positions[edge.x]
		var start := _door(a, direction)
		var finish := _door(b, -direction)
		var path := _corridor(start, finish, direction)
		var gate := finish + direction * -3
		if graph.roles[edge.x] == "exit" or graph.roles[edge.x] == "secret":
			gate = start + direction * 3
		for cell: Vector2i in path:
			if members.has(cell):
				if int(members[cell]) not in [edge.x, edge.y]:
					return {}
				continue
			for offset: Vector2i in DIRECTIONS + [Vector2i.ZERO]:
				if int(members.get(cell + offset, edge.x)) not in [edge.x, edge.y]:
					return {}
				if corridors.has(cell + offset):
					return {}
		var outside := {}
		for cell: Vector2i in path:
			if not members.has(cell):
				outside[cell] = edge
		corridors.merge(outside)
		cells.merge(path)
		passages.append({"edge": edge, "door": gate, "axis": direction})
	var result := {"rooms": rooms, "floor": cells, "edges": graph.edges, "route": graph.route,
		"passages": passages, "exit": graph.exit, "required": graph.required,
		"loop": graph.edges.size() >= rooms.size(), "fallback": graph.fallback}
	return result if valid(result, floor_number) else {}


static func room_id(floor_number: int, slot: int) -> String:
	return "f%d_r%d" % [floor_number, slot]


static func _door(room: Dictionary, direction: Vector2i) -> Vector2i:
	if direction.x != 0:
		return room.east if direction.x > 0 else room.west
	var bounds: Rect2i = room.bounds
	return Vector2i(room.center.x, bounds.end.y - 2 if direction.y > 0 else bounds.position.y + 1)


static func _corridor(start: Vector2i, finish: Vector2i, direction: Vector2i) -> Dictionary:
	var cells := {}
	var middle := Vector2i((start + finish) / 2)
	var a := Vector2i(middle.x, start.y) if direction.x != 0 else Vector2i(start.x, middle.y)
	var b := Vector2i(middle.x, finish.y) if direction.x != 0 else Vector2i(finish.x, middle.y)
	Layout._passage(cells, start, a)
	Layout._passage(cells, a, b)
	Layout._passage(cells, b, finish)
	return cells


static func secret_entry(plan: Dictionary, passage: Dictionary) -> Vector2i:
	var approach: Dictionary = plan.rooms[passage.edge.x]
	var axis: Vector2i = passage.axis
	var cell := _door(approach, axis)
	while (approach.bounds as Rect2i).has_point(cell):
		cell += axis
	return cell


static func secret_corridor(plan: Dictionary, passage: Dictionary) -> Array[Vector2i]:
	var edge: Vector2i = passage.edge
	var axis: Vector2i = passage.axis
	var approach: Dictionary = plan.rooms[edge.x]
	var result: Array[Vector2i] = []
	for cell: Vector2i in _corridor(_door(approach, axis), _door(plan.rooms[edge.y], -axis), axis):
		if not (approach.bounds as Rect2i).has_point(cell):
			result.append(cell)
	return result


static func secret_footprint(plan: Dictionary) -> Dictionary[Vector2i, String]:
	var result: Dictionary[Vector2i, String] = {}
	for passage: Dictionary in plan.get("passages", []):
		var room: Dictionary = plan.rooms[passage.edge.y]
		if room.role != "secret":
			continue
		for cell: Vector2i in secret_corridor(plan, passage):
			result[cell] = room.id
		var bounds: Rect2i = room.bounds
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				var cell := Vector2i(x, y)
				if plan.floor.has(cell):
					result[cell] = room.id
	return result


static func valid(plan: Dictionary, floor_number: int) -> bool:
	var rooms: Variant = plan.get("rooms")
	var edges: Variant = plan.get("edges")
	var cells: Variant = plan.get("floor")
	if (not rooms is Array or rooms.size() < 5 or rooms.size() > 8 or not edges is Array
		or not cells is Dictionary or cells.is_empty() or cells.size() > 18000):
		return false
	var route: Variant = plan.get("route")
	var required: Variant = plan.get("required")
	var exit: Variant = plan.get("exit")
	var passages: Variant = plan.get("passages")
	if (not route is Array or route.size() < 4 or route.front() != 0 or route.back() != exit
		or not required is Array or required.size() < 2 or not exit is int or exit <= 0 or exit >= rooms.size()
		or not passages is Array or edges.size() != passages.size() or edges.size() not in [rooms.size() - 1, rooms.size()]):
		return false
	var seen_edges := {}
	for index in edges.size():
		var edge: Variant = edges[index]
		if not edge is Vector2i or edge.x < 0 or edge.y < 0 or edge.x >= rooms.size() or edge.y >= rooms.size() or edge.x == edge.y:
			return false
		if seen_edges.has(edge) or seen_edges.has(Vector2i(edge.y, edge.x)):
			return false
		seen_edges[edge] = true
		var passage: Variant = passages[index]
		if (not passage is Dictionary or passage.get("edge") != edge or passage.get("axis") not in DIRECTIONS
			or not passage.get("door") is Vector2i or not cells.has(passage.door)):
			return false
	if route.size() > rooms.size() or required.size() > 4:
		return false
	var route_seen := {0: true}
	for index in range(1, route.size()):
		if not route[index - 1] is int or not route[index] is int or not _joined(seen_edges, route[index - 1], route[index]):
			return false
		if route_seen.has(route[index]):
			return false
		route_seen[route[index]] = true
	var fights := 0
	for slot in rooms.size():
		var room: Variant = rooms[slot]
		if (not room is Dictionary or room.get("id") != room_id(floor_number, slot)
			or not room.get("bounds") is Rect2i or not room.get("center") is Vector2i
			or not room.get("pool") is Rect2i or room.get("role") not in ROLES
			or not cells.has(room.center) or not room.bounds.has_point(room.center)):
			return false
		if room.role in ["battle", "hard"]:
			fights += 1
		for prior in range(slot):
			if room.bounds.intersects(rooms[prior].bounds):
				return false
	var required_seen := {}
	for slot in required:
		if not slot is int or slot <= 0 or slot >= rooms.size() or slot not in route or rooms[slot].role != "battle":
			return false
		required_seen[slot] = true
	if (rooms[0].role != "entry" or rooms[exit].role != "exit" or required_seen.size() != required.size()
		or fights < required.size() or fights > 4):
		return false
	var graph_seen := {0: true}
	var graph_queue: Array[int] = [0]
	var index := 0
	while index < graph_queue.size():
		var slot := graph_queue[index]
		index += 1
		for edge: Vector2i in edges:
			if slot not in [edge.x, edge.y]:
				continue
			var neighbour := edge.y if slot == edge.x else edge.x
			if not graph_seen.has(neighbour):
				graph_queue.append(neighbour)
				graph_seen[neighbour] = true
	if graph_seen.size() != rooms.size():
		return false
	var visited := {rooms[0].center: true}
	var queue: Array[Vector2i] = [rooms[0].center]
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for offset: Vector2i in DIRECTIONS:
			var next := cell + offset
			if cells.has(next) and not visited.has(next):
				queue.append(next)
				visited[next] = true
	if visited.size() != cells.size():
		return false
	return rooms.all(func(room: Dictionary) -> bool: return visited.has(room.center))


static func _joined(edges: Dictionary, a: int, b: int) -> bool:
	return edges.has(Vector2i(a, b)) or edges.has(Vector2i(b, a))
