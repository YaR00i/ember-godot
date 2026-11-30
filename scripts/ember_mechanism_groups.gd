extends RefCounted
## Group ports are aliases of component ports. The stored signal graph stays flat.
const Model = preload("res://scripts/ember_mechanism_graph.gd")

static func make_group(id: String, members: Array[String], document: Dictionary, positions: Dictionary) -> Dictionary:
	var at: Vector2 = positions.get(members[0], Vector2.ZERO)
	for member in members:
		at = at.min(positions.get(member, at))
	var group := {"id": id, "label": "Группа", "members": members, "position": at, "inputs": [], "outputs": []}
	var membership := member_index([group])
	for wire in document.links:
		_expose_wire(wire, membership)
	return group

static func add_wire(document: Dictionary, wire: Dictionary) -> void:
	_expose_wire(wire, member_index(document.get("groups", [])))
	document.links.append(wire)

static func _expose_wire(wire: Dictionary, membership: Dictionary) -> void:
	var source: Dictionary = membership.get(str(wire.from), {})
	var target: Dictionary = membership.get(str(wire.to), {})
	if source != target:
		if not source.is_empty(): _expose_port(source.outputs, str(wire.from), 0, "Выход")
		if not target.is_empty(): _expose_port(target.inputs, str(wire.to), int(wire.port), "Вход")

static func _expose_port(sockets: Array, node: String, port: int, prefix: String) -> void:
	if port_index(sockets, node, port) == -1:
		sockets.append({"node": node, "port": port, "label": "%s %d" % [prefix, sockets.size() + 1]})

static func port_index(sockets: Array, node: String, port: int) -> int:
	return sockets.find_custom(func(socket): return str(socket.node) == node and int(socket.port) == port)

static func member_index(groups: Array) -> Dictionary:
	var result := {}
	for group in groups:
		for member in group.members:
			result[member] = group
	return result

static func errors(document: Dictionary) -> Array[String]:
	var groups: Variant = document.get("groups", [])
	if not groups is Array: return ["Некорректный список групп схемы."]
	var kinds := {}
	var rows := {}
	for row in document.nodes:
		kinds[str(row.id)] = str(row.kind)
		rows[str(row.id)] = row
	var seen := {}
	var membership := {}
	for group in groups:
		if not group is Dictionary: return ["Некорректная группа схемы."]
		var id := str(group.get("id", ""))
		var members: Variant = group.get("members")
		var position: Variant = group.get("position")
		if not id.is_valid_identifier() or kinds.has(id) or seen.has(id) or str(group.get("label", "")).strip_edges().is_empty():
			return ["У группы должны быть уникальный ID и название."]
		if not position is Vector2 or not position.is_finite() or not members is Array or members.is_empty():
			return ["У группы должны быть положение и хотя бы один блок."]
		seen[id] = true
		for member in members:
			if not kinds.has(member) or membership.has(member): return ["Блок может входить только в одну группу."]
			membership[member] = group
		for side in ["inputs", "outputs"]:
			var sockets: Variant = group.get(side)
			if not sockets is Array: return ["Некорректный список портов группы."]
			var endpoints := {}
			for socket in sockets:
				if not socket is Dictionary: return ["Некорректный порт группы."]
				var member := str(socket.get("node", ""))
				var port: Variant = socket.get("port")
				if not member in members or not port is int or str(socket.get("label", "")).strip_edges().is_empty():
					return ["У порта группы должны быть название и внутренний блок."]
				var kind := str(kinds[member])
				var limit := Model.inputs(kind, rows[member]) if side == "inputs" else int(Model.output(kind))
				var endpoint := Vector2i(members.find(member), port)
				if port < 0 or port >= limit or endpoints.has(endpoint): return ["Некорректный внутренний порт группы."]
				endpoints[endpoint] = true
	for wire in document.links:
		var source: Dictionary = membership.get(str(wire.from), {})
		var target: Dictionary = membership.get(str(wire.to), {})
		if source == target: continue
		if (not source.is_empty() and port_index(source.outputs, str(wire.from), 0) < 0) or (not target.is_empty() and port_index(target.inputs, str(wire.to), int(wire.port)) < 0):
			return ["Для внешнего провода нужен порт группы."]
	return []

static func remove_members(groups: Array, members: Array) -> void:
	for index in range(groups.size() - 1, -1, -1):
		var group: Dictionary = groups[index]
		if StringName(str(group.id)) in members:
			groups.remove_at(index)
			continue
		group.members = group.members.filter(func(member): return StringName(str(member)) not in members)
		if group.members.is_empty():
			groups.remove_at(index)
			continue
		for side in ["inputs", "outputs"]:
			group[side] = group[side].filter(func(socket): return socket.node in group.members)

static func remap(groups: Array, ids: Dictionary) -> Array:
	var result := groups.duplicate(true)
	for group in result:
		group.id = "group_" + Crypto.new().generate_random_bytes(8).hex_encode()
		group.members = group.members.map(func(member): return ids[member])
		for side in ["inputs", "outputs"]:
			for socket in group[side]:
				socket.node = ids[socket.node]
	return result

