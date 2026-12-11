extends SceneTree

const Dungeon := preload("res://scenes/ember_dungeon/ember_dungeon.gd")
const Scene := preload("res://scenes/ember_dungeon/ember_dungeon.tscn")
const Floor := preload("res://scenes/ember_dungeon/dungeon_floor.gd")
const Layout := preload("res://scenes/ember_dungeon/dungeon_layout.gd")
const Placements := preload("res://scenes/ember_dungeon/dungeon_field_layout.gd")
const ItemCatalog := preload("res://scripts/ember_item_catalog.gd")
const Cartography := preload("res://scenes/ember_dungeon/dungeon_cartography.gd")

var _failures: PackedStringArray = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--fallback-only" in OS.get_cmdline_user_args():
		_test_fallback()
		return
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	if "--cartography-only" in OS.get_cmdline_user_args():
		_test_cartography(progress)
		return
	var items := ItemCatalog.definitions()
	var units := EmberCombatUnitCatalog.definitions()
	var floor_number := 1
	for token in OS.get_cmdline_user_args():
		if token.begins_with("--floor="):
			floor_number = clampi(int(token.trim_prefix("--floor=")), 1, 3)
	var samples := {}
	var counts := {}
	var stats := {"rooms": [], "forks": [], "cycles": [], "leaves": [], "route": [], "us": [], "fallbacks": 0}
	for seed in range(1, 257):
		var started := Time.get_ticks_usec()
		var dungeon := Scene.instantiate() as Dungeon
		var diagnostic := dungeon.prepare_dungeon(progress, seed, {}, true, floor_number)
		stats.us.append(Time.get_ticks_usec() - started)
		if not diagnostic.is_empty() or not Floor.valid(dungeon.plan, floor_number):
			_failures.append("seed %d: invalid plan %s" % [seed, diagnostic])
			dungeon.free()
			continue
		var other := Scene.instantiate() as Dungeon
		var same := other.prepare_dungeon(progress, seed, {}, true, floor_number)
		if not same.is_empty() or var_to_bytes(dungeon.plan) != var_to_bytes(other.plan) or dungeon._run_cards != other._run_cards:
			_failures.append("seed %d: repeat changed plan or cards" % seed)
		_reclaim(other)
		_population(dungeon, units, items, seed)
		var signature := _signature(dungeon.plan)
		counts[signature] = int(counts.get(signature, 0)) + 1
		if not samples.has(signature):
			samples[signature] = _diagram(dungeon, seed)
		var degrees: Array[int] = _degrees(dungeon.plan)
		stats.rooms.append(dungeon.plan.rooms.size())
		stats.forks.append(degrees.count(3) + degrees.count(4))
		stats.cycles.append(dungeon.plan.edges.size() - dungeon.plan.rooms.size() + 1)
		stats.leaves.append(degrees.count(1) - 1)
		stats.route.append(dungeon.plan.route.size() - 1)
		if dungeon.plan.fallback:
			stats.fallbacks += 1
		_reclaim(dungeon)
	var old := []
	for seed in [4, 5, 9]:
		var legacy := Scene.instantiate() as Dungeon
		if legacy.prepare_dungeon(progress, seed).is_empty():
			old.append(_diagram(legacy, seed))
		_reclaim(legacy)
	if counts.size() < 12:
		_failures.append("insufficient topology diversity: %d" % counts.size())
	for failure in _failures:
		printerr("FLOOR FAIL ", failure)
	var report := {"floor": floor_number, "seeds": 256, "rootedTopologies": counts.size(), "fallbacks": stats.fallbacks}
	for metric in ["rooms", "forks", "cycles", "leaves", "route", "us"]:
		var values: Array = stats[metric]
		if not values.is_empty():
			values.sort()
			report[metric] = [values.front(), values[values.size() / 2], values.back()]
	print("FLOOR_STATS ", JSON.stringify(report))
	var evidence := FileAccess.open("user://floor-diagrams-%d.json" % floor_number, FileAccess.WRITE)
	evidence.store_string(JSON.stringify({"legacy": old, "samples": samples.values(), "stats": report}))
	if _failures.is_empty():
		print("FLOOR PASS geometry, connected graph, repeatable selections, encounter placement and rewards")
	quit(0 if _failures.is_empty() else 1)


func _test_fallback() -> void:
	var total := 0
	for seed in range(1, 257):
		var graph := Floor.topology(seed, 1, Floor.MAX_ATTEMPTS, true)
		var specs: Array[Dictionary] = []
		for _room: String in graph.roles:
			specs.append(Layout.DEFAULT_SPEC.merged({
				"min_size": Vector2i(16, 16), "max_size": Vector2i(24, 26), "shapes": 7, "door_offset": 5,
			}, true))
		var plan := Floor.spatial(seed, 1, graph, specs)
		if not Floor.valid(plan, 1) or not plan.fallback:
			printerr("FLOOR FALLBACK FAIL seed ", seed)
			quit(1)
			return
		total += 1
	print("FLOOR FALLBACK PASS ", total)
	quit()


func _test_cartography(progress: EmberExploreState) -> void:
	var cases := 0
	var secrets := 0
	for seed in [4, 9, 10, 39, 81, 151]:
		for floor_number in [0, 1, 2, 3]:
			var dungeon := Scene.instantiate() as Dungeon
			var reason := dungeon.prepare_dungeon(progress, seed, {}, floor_number > 0, maxi(1, floor_number))
			if not reason.is_empty():
				_failures.append(reason)
				_reclaim(dungeon)
				continue
			var plan: Dictionary = dungeon.plan
			var entry: Vector2i = plan.rooms[0].center
			var atlas := Cartography.new()
			var visited := {}
			var opened := {}
			atlas.bind_plan(plan, visited, opened, [])
			atlas.observe(Vector2(entry) + Vector2(0.5, 0.5), Vector2.UP)
			if visited.keys() != [0] or atlas.ink.size() >= plan.floor.size() or not atlas.ink.has(entry):
				_failures.append("start reveals only nearby cells on seed %d / %d" % [seed, floor_number])
			for passage: Dictionary in plan.get("passages", []):
				var room: Dictionary = plan.rooms[passage.edge.y]
				if room.role != "secret":
					continue
				secrets += 1
				var threshold := Floor.secret_entry(plan, passage)
				atlas.observe(Vector2(threshold - Vector2i(passage.axis)) + Vector2(0.5, 0.5), Vector2(passage.axis))
				if atlas.ink.has(threshold) or atlas.ink.has(room.center) or Floor.secret_corridor(plan, passage).any(
					func(cell: Vector2i) -> bool: return atlas.ink.has(cell)):
					_failures.append("hidden coordinates leaked on seed %d / %d" % [seed, floor_number])
				opened[room.id] = true
				atlas.observe(Vector2(room.center) + Vector2(0.5, 0.5), Vector2.UP, true)
				if not atlas.ink.has(room.center) or not visited.has(passage.edge.y):
					_failures.append("open room was not charted")
			var rows: Array = JSON.parse_string(JSON.stringify(atlas.records()))
			var restored := Cartography.new()
			restored.bind_plan(plan, visited.duplicate(), opened.duplicate(), rows)
			if not Cartography.valid_records(rows, plan.floor) or restored.ink != atlas.ink:
				_failures.append("survey failed JSON round trip")
			if Cartography.valid_records(rows + [rows[0]], plan.floor) or Cartography.valid_records([[9999, 9999, 1]], plan.floor):
				_failures.append("survey accepted invalid coordinates")
			_reclaim(dungeon)
			cases += 1
	for failure in _failures:
		printerr("CARTOGRAPHY FAIL ", failure)
	if _failures.is_empty() and secrets > 0:
		print("CARTOGRAPHY MODEL PASS cases=", cases, " secretConfigurations=", secrets)
	quit(0 if _failures.is_empty() and secrets > 0 else 1)


func _reclaim(dungeon: Dungeon) -> void:
	for host in dungeon.hosts:
		host.free()
	dungeon.hosts.clear()
	dungeon.free()


func _population(dungeon: Dungeon, units: Dictionary, items: Dictionary, seed: int) -> void:
	dungeon._wall_material = StandardMaterial3D.new()
	for index in dungeon.hosts.size():
		var host := dungeon.hosts[index]
		var encounter := dungeon._encounters[index]
		var slot := dungeon._fight_slots[index]
		var room: Dictionary = dungeon.plan.rooms[slot]
		var span := Vector2(encounter.battlefield.width, encounter.battlefield.height) * host.cell_size
		host.position = dungeon._point(room.center) - Vector3(span.x, 0.0, span.y) * 0.5
		if host.scene_file_path.is_empty():
			dungeon._install_card_cover(host, encounter)
		var pool := Rect2()
		if room.pool.has_area():
			dungeon._install_gallery(host, encounter.battlefield, room, dungeon._room_labels[slot])
			if not host.wet_surface_path.is_empty():
				var surface := host.get_node_or_null(host.wet_surface_path) as MeshInstance3D
				var bounds := host.transform * surface.transform * surface.mesh.get_aabb()
				pool = Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
		var radii := PackedFloat32Array()
		var roster := encounter.enemy_instances()
		for member in encounter.field_member_indices():
			var unit := EmberCombatUnitCatalog.resource(str(roster[member].templateId))
			if unit == null or unit.field_profile == null or not units.has(unit.unit_id):
				_failures.append("seed %d slot %d: invalid enemy" % [seed, slot])
				return
			radii.append(unit.field_profile.body_radius)
		var routes := Placements.place(room, dungeon.plan.floor, host, pool, radii, int(dungeon._run_cards[str(slot)].fieldSeed))
		if routes.size() != radii.size():
			_failures.append("seed %d slot %d: insufficient clear field cells" % [seed, slot])
	for card: Dictionary in dungeon._run_cards.values():
		for id in card.get("rewards", []):
			if not items.has(id):
				_failures.append("seed %d: unknown reward %s" % [seed, id])


func _degrees(plan: Dictionary) -> Array[int]:
	var result: Array[int] = []
	result.resize(plan.rooms.size())
	result.fill(0)
	for edge: Vector2i in plan.edges:
		result[edge.x] += 1
		result[edge.y] += 1
	return result


func _signature(plan: Dictionary) -> String:
	var degrees := _degrees(plan)
	var groups := {}
	for index in degrees.size():
		var key := "%d:%d" % [1 if index == 0 else 2 if index == plan.exit else 3, degrees[index]]
		var group: Array = groups.get(key, [])
		group.append(index)
		groups[key] = group
	var keys := groups.keys()
	keys.sort()
	var ordered_groups: Array = []
	for key in keys:
		ordered_groups.append(groups[key])
	var adjacent := {}
	for edge: Vector2i in plan.edges:
		adjacent[edge] = true
		adjacent[Vector2i(edge.y, edge.x)] = true
	return str(degrees.size()) + ":" + _least_order(ordered_groups, [], adjacent, "")


func _least_order(groups: Array, assigned: Array, adjacent: Dictionary, best: String) -> String:
	if groups.is_empty():
		var label := ""
		for a in assigned.size():
			for b in range(a + 1, assigned.size()):
				label += "1" if adjacent.has(Vector2i(assigned[a], assigned[b])) else "0"
		return label if best.is_empty() or label < best else best
	for node in groups[0]:
		var next := groups.duplicate(true)
		next[0].erase(node)
		if next[0].is_empty():
			next.pop_front()
		best = _least_order(next, assigned + [node], adjacent, best)
	return best


func _diagram(dungeon: Dungeon, seed: int) -> Dictionary:
	var room_rows: Array[Dictionary] = []
	for index in dungeon.plan.rooms.size():
		var room: Dictionary = dungeon.plan.rooms[index]
		var box: Rect2i = room.bounds
		room_rows.append({"box": [box.position.x, box.position.y, box.size.x, box.size.y],
			"role": room.get("role", "legacy"), "title": dungeon._room_labels[index]})
	var cells := []
	for cell: Vector2i in dungeon.plan.floor:
		cells.append([cell.x, cell.y])
	var edges := []
	for edge: Vector2i in dungeon.plan.get("edges", []):
		edges.append([edge.x, edge.y])
	return {"seed": seed, "rooms": room_rows, "floor": cells, "edges": edges,
		"route": dungeon.plan.get("route", []), "loop": dungeon.plan.loop}
