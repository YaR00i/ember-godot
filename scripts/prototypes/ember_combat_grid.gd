class_name EmberCombatGrid
extends RefCounted
## Pure semantic grid adapter. Movement is staged until the shared combat
## preview is confirmed, so move + action remain one reversible lab command.

const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Mechanisms = preload("res://scripts/ember_combat_mechanisms.gd")
const DEFAULT_E2_FIELD := preload("res://content/combat/battlefields/colored_crossing.tres")
const DEFAULT_E3_FIELD := preload("res://content/combat/battlefields/thaw_keeper.tres")
const VERTICAL_10X8_FIELD := preload("res://content/combat/battlefields/vertical_forge_10x8.tres")
const STRESS_16X12_FIELD := preload("res://content/combat/battlefields/vertical_forge_16x12.tres")
const WIDTH := 7
const HEIGHT := 5
const MOVE_UNIT := 100
const DIAGONAL_COST := 141


class MovementFrontier:
	# All costs are small non-negative integers. Scan cost buckets once in
	# ascending order and preserve insertion order inside each cost.
	var cost := 0
	var pending := 0
	var buckets := {}

	func push(cell: Vector2i, distance: int) -> void:
		if not buckets.has(distance):
			buckets[distance] = []
		buckets[distance].append(cell)
		pending += 1

	func pop_bucket() -> Array:
		while not buckets.has(cost):
			cost += 1
		var cells: Array = buckets[cost]
		buckets.erase(cost)
		pending -= cells.size()
		return cells


static func initial_state(
	field: EmberBattlefieldResource = DEFAULT_E2_FIELD,
	rng_seed: int = 1,
) -> Dictionary:
	var state := Combat.initial_state(rng_seed)
	var active_field := field if field != null else DEFAULT_E2_FIELD
	state["encounterId"] = active_field.field_id
	state["log"] = [active_field.preview_intro]
	state["grid"] = active_field.to_grid_dictionary()
	var units: Dictionary = state.get("units", {})
	var party_index := 0
	var enemy_index := 0
	for raw_id in units:
		var unit_id := str(raw_id)
		var unit: Dictionary = units[unit_id]
		if str(unit.get("team", "")) == "hero":
			if party_index < active_field.party_deployment_cells.size():
				unit["cell"] = active_field.party_deployment_cells[party_index]
			party_index += 1
		else:
			if enemy_index < active_field.enemy_deployment_cells.size():
				unit["cell"] = active_field.enemy_deployment_cells[enemy_index]
			enemy_index += 1
		units[unit_id] = unit
	state["units"] = units
	return state


## Pre-battle deployment is process-local combat setup. The Battlefield's
## ordered party cells remain the only authored owner: the first active-party
## entries are defaults and any remaining entries widen the legal setup zone.
static func deployment_hero_ids(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		if str(Combat.unit_definition(state, unit_id).get("team", "")) == "hero":
			result.append(unit_id)
	return result


static func deployment_enabled(
	state: Dictionary,
	allowed_cells: Array[Vector2i],
) -> bool:
	var hero_count := deployment_hero_ids(state).size()
	return hero_count > 0 and allowed_cells.size() > hero_count


static func deployment_default_placement(
	state: Dictionary,
	allowed_cells: Array[Vector2i],
) -> Dictionary:
	var result := {}
	var hero_ids := deployment_hero_ids(state)
	for index in mini(hero_ids.size(), allowed_cells.size()):
		result[hero_ids[index]] = allowed_cells[index]
	return result


static func deployment_strategy_placement(
	state: Dictionary,
	allowed_cells: Array[Vector2i],
	strategy: Array[String],
) -> Dictionary:
	var heroes := deployment_hero_ids(state)
	var ordered: Array[String] = []
	for hero_id in strategy:
		if hero_id in heroes and hero_id not in ordered:
			ordered.append(hero_id)
	for hero_id in heroes:
		if hero_id not in ordered:
			ordered.append(hero_id)
	var result := {}
	for index in mini(ordered.size(), allowed_cells.size()):
		result[ordered[index]] = allowed_cells[index]
	return result


static func deployment_validation_errors(
	state: Dictionary,
	allowed_cells: Array[Vector2i],
	placement: Dictionary,
) -> Array[String]:
	var errors: Array[String] = []
	var occupied := {}
	for hero_id in deployment_hero_ids(state):
		if not placement.has(hero_id) or not placement[hero_id] is Vector2i:
			errors.append("Для героя %s не выбрана клетка." % hero_id)
			continue
		var cell := placement[hero_id] as Vector2i
		if not is_inside(state, cell):
			errors.append("Клетка %s находится вне поля." % cell_label(cell))
		elif cell not in allowed_cells:
			errors.append("Клетка %s не входит в зону расстановки." % cell_label(cell))
		elif is_blocked(state, cell):
			errors.append("Клетка %s заблокирована." % cell_label(cell))
		elif is_focus_cell(state, cell):
			errors.append("Клетка %s занята фокусом поля." % cell_label(cell))
		else:
			var enemy_id := _deployment_enemy_at(state, cell)
			if not enemy_id.is_empty():
				errors.append("Клетка %s занята врагом." % cell_label(cell))
		if occupied.has(cell):
			errors.append("Клетка %s назначена нескольким героям." % cell_label(cell))
		else:
			occupied[cell] = hero_id
	return errors


static func deployment_move(
	state: Dictionary,
	allowed_cells: Array[Vector2i],
	placement: Dictionary,
	hero_id: String,
	target_cell: Vector2i,
) -> Dictionary:
	if hero_id not in deployment_hero_ids(state):
		return {"ok": false, "error": "Герой не участвует в этом бою."}
	if not is_inside(state, target_cell):
		return {"ok": false, "error": "Клетка находится вне поля."}
	if target_cell not in allowed_cells:
		return {"ok": false, "error": "Клетка не входит в зону расстановки."}
	if is_blocked(state, target_cell):
		return {"ok": false, "error": "Клетка заблокирована."}
	if is_focus_cell(state, target_cell):
		return {"ok": false, "error": "Клетка занята фокусом поля."}
	if not _deployment_enemy_at(state, target_cell).is_empty():
		return {"ok": false, "error": "Клетка занята врагом."}
	if not placement.has(hero_id) or not placement[hero_id] is Vector2i:
		return {"ok": false, "error": "У героя нет исходной клетки для перестановки."}
	var next := placement.duplicate(true)
	var origin := next[hero_id] as Vector2i
	var swapped_id := ""
	for other_id in deployment_hero_ids(state):
		if other_id != hero_id and next.get(other_id, Combat.INVALID_CELL) == target_cell:
			swapped_id = other_id
			break
	next[hero_id] = target_cell
	if not swapped_id.is_empty():
		next[swapped_id] = origin
	var errors := deployment_validation_errors(state, allowed_cells, next)
	if not errors.is_empty():
		return {"ok": false, "error": errors[0]}
	return {"ok": true, "placement": next, "swappedHeroId": swapped_id}


static func with_deployment(state: Dictionary, placement: Dictionary) -> Dictionary:
	var result := state.duplicate(true)
	var units := result.get("units", {}) as Dictionary
	for hero_id in deployment_hero_ids(result):
		if not placement.has(hero_id) or not placement[hero_id] is Vector2i:
			continue
		var unit := units.get(hero_id, {}) as Dictionary
		unit["cell"] = placement[hero_id]
		units[hero_id] = unit
	result["units"] = units
	Mechanisms.advance(result, 0.0, true)
	return result


static func _deployment_enemy_at(state: Dictionary, cell: Vector2i) -> String:
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		var unit := Combat.unit_definition(state, unit_id)
		if str(unit.get("team", "")) == "enemy" and unit.get("cell", Combat.INVALID_CELL) == cell:
			return unit_id
	return ""


static func field_mutation_state(
	field: EmberBattlefieldResource = DEFAULT_E3_FIELD,
	rng_seed: int = 1,
) -> Dictionary:
	var state := initial_state(field if field != null else DEFAULT_E3_FIELD, rng_seed)
	var next_at := {
		"orik": 0.0,
		"wisp": 8.0,
		"sena": 16.0,
		"raider": 24.0,
		"mira": 32.0,
		"warden": 40.0,
	}
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit_id := str(raw_id)
		var unit: Dictionary = units[unit_id]
		unit["nextAt"] = float(next_at.get(unit_id, unit.get("nextAt", 0.0)))
		units[unit_id] = unit
	state["units"] = units
	return state


static func reachable_cells(state: Dictionary, unit_id: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for raw_cell in reachable_cell_costs(state, unit_id):
		if raw_cell is Vector2i:
			result.append(raw_cell as Vector2i)
	return result


static func reachable_cell_costs(state: Dictionary, unit_id: String) -> Dictionary:
	return (movement_field(state, unit_id).get("costs", {}) as Dictionary).duplicate()


static func movement_field(state: Dictionary, unit_id: String) -> Dictionary:
	var unit := Combat.unit_definition(state, unit_id)
	if unit.is_empty() or not unit.has("cell"):
		return {"costs": {}, "previous": {}}
	if not Combat.held_target_id(state, unit_id).is_empty():
		var origin: Vector2i = unit.get("cell", Vector2i.ZERO)
		return {"costs": {origin: 0}, "previous": {}}
	var max_distance := Combat.StatusRules.movement_budget(unit)
	return _navigation_field(state, unit_id, max_distance)


static func _navigation_field(
	state: Dictionary,
	unit_id: String,
	max_distance: int = -1,
	incoming: Dictionary = {},
	collect_edges := false,
) -> Dictionary:
	var unit := Combat.unit_definition(state, unit_id)
	if unit.is_empty() or not unit.has("cell"):
		return {"costs": {}, "previous": {}}
	var start: Vector2i = unit.get("cell", Vector2i.ZERO)
	if not Combat.StatusRules.movement_block_reason(unit).is_empty():
		return {"costs": {start: 0}, "previous": {}}
	var result := {start: 0}
	var previous := {}
	var slide_segments := {}
	var ice_entries := {}
	var frontier := MovementFrontier.new()
	frontier.push(start, 0)
	var batch: Array = []
	var danger := {start: 0}
	var limit := max_distance * MOVE_UNIT
	var jump_height := maxi(0, int(unit.get("jumpHeight", Terrain.MAX_STEP_HEIGHT)))
	# This field is also used for long approach routes on 16x12 arenas. Resolve
	# dense cell/occupancy lookups once instead of duplicating Resources and unit
	# dictionaries for every neighbor expansion.
	var grid := state.get("grid", {}) as Dictionary
	var width := int(grid.get("width", WIDTH))
	var height := int(grid.get("height", HEIGHT))
	var cells := grid.get("cells", {}) as Dictionary
	var passages: Dictionary = state.get("mechanismPassages", {})
	var physical_blocks: Dictionary = state.get("fieldGeometry", {}).get("blocked", {})
	var physical_edges: Dictionary = state.get("fieldGeometry", {}).get("edges", {})
	var physical_levels: Dictionary = state.get("fieldGeometry", {}).get("levels", {})
	var walk_edges: Dictionary = state.get("fieldGeometry", {}).get("walkEdges", {})
	var focus_cell: Vector2i = (grid.get("focus", {}) as Dictionary).get(
		"cell", Combat.INVALID_CELL
	)
	var occupied := {}
	for raw_id in state.get("units", {}):
		var other_id := str(raw_id)
		if other_id == unit_id:
			continue
		var other := Combat.unit_definition(state, other_id)
		if int(other.get("hp", 0)) > 0 and other.has("cell"):
			occupied[cell_key(other.get("cell", Combat.INVALID_CELL))] = true
	var can_slide_to := func(cell: Vector2i) -> bool: return cell != focus_cell and not occupied.has(cell_key(cell))
	while not batch.is_empty() or frontier.pending > 0:
		if batch.is_empty():
			batch = frontier.pop_bucket()
			batch.reverse()
		var cell: Vector2i = batch.pop_back()
		var distance := frontier.cost
		if int(result[cell]) != distance or (max_distance >= 0 and distance >= limit):
			continue
		var cell_height := int(physical_levels.get(cell, (cells.get(cell_key(cell), {}) as Dictionary).get("elevation", 0)))
		for neighbor in _neighbors(cell):
			var flanks := Terrain.diagonal_flanks(cell, neighbor)
			var step_cost := MOVE_UNIT if flanks.is_empty() else DIAGONAL_COST
			var next_cost := distance + step_cost
			var key := cell_key(neighbor)
			if (
				(max_distance >= 0 and next_cost > limit)
				or neighbor.x < 0
				or neighbor.y < 0
				or neighbor.x >= width
				or neighbor.y >= height
				or (not physical_edges.is_empty() and physical_edges.has(Terrain.world_edge_key(cell, neighbor)))
			):
				continue
			var definition := cells.get(key, {}) as Dictionary
			var icy: bool = "frozen" in definition.get("tags", [])
			if not collect_edges and int(result.get(neighbor, 2147483647)) < next_cost and not icy:
				continue
			if (
				(not passages[neighbor] if passages.has(neighbor) else bool(definition.get("blocked", true)))
				or physical_blocks.has(neighbor)
				or neighbor == focus_cell
				or (int(physical_levels.get(neighbor, definition.get("elevation", 0))) - cell_height > jump_height
					and (walk_edges.is_empty() or not walk_edges.has(Terrain.world_edge_key(cell, neighbor))))
				or occupied.has(key)
			):
				continue
			if not flanks.is_empty():
				if not Terrain.can_step(state, cell, neighbor, jump_height):
					continue
				if flanks.any(func(flank: Vector2i) -> bool: return not can_slide_to.call(flank)):
					continue
			var landing := neighbor
			var run: Array[Vector2i] = []
			if icy:
				run = Terrain.ice_run(state, neighbor, neighbor - cell, can_slide_to)
				landing = run[-1]
			if collect_edges:
				if not incoming.has(landing): incoming[landing] = {}
				incoming[landing][cell] = mini(step_cost, int(incoming[landing].get(cell, step_cost)))
			var old_cost: int = result.get(landing, 2147483647)
			if next_cost > old_cost:
				continue
			var next_danger: int = danger[cell]
			for visited_cell in ([neighbor] if run.is_empty() else run):
				next_danger += _surface_risk(cells.get(cell_key(visited_cell), {}))
			if next_cost == old_cost and next_danger >= danger[landing]:
				continue
			if next_cost < old_cost:
				frontier.push(landing, next_cost)
			result[landing] = next_cost
			danger[landing] = next_danger
			previous[landing] = cell
			slide_segments.erase(landing)
			if run.size() > 1:
				slide_segments[landing] = run
	for landing in slide_segments:
		var segment: Array = slide_segments[landing]
		for index in range(segment.size() - 1):
			if not ice_entries.has(segment[index]) or result[landing] < result[ice_entries[segment[index]]]:
				ice_entries[segment[index]] = landing
	var move_costs := {}
	for cell in result:
		move_costs[cell] = float(result[cell]) / MOVE_UNIT
	return {"costs": move_costs, "danger": danger, "previous": previous, "slideSegments": slide_segments, "iceEntries": ice_entries}


static func _surface_risk(cell: Dictionary) -> int:
	var tags: Array = Array(cell.get("tags", []))
	return int("burning_oil" in tags or "burning_leaves" in tags or "ember" in tags)


static func movement_path(
	state: Dictionary, unit_id: String, destination: Vector2i, field: Dictionary = {},
) -> Array[Vector2i]:
	var unit := Combat.unit_definition(state, unit_id)
	if unit.is_empty() or not unit.has("cell"):
		return []
	var start: Vector2i = unit.get("cell", Vector2i.ZERO)
	var navigation := movement_field(state, unit_id) if field.is_empty() else field
	return _path_from_field(start, destination, navigation)


static func _path_from_field(
	start: Vector2i,
	destination: Vector2i,
	field: Dictionary,
) -> Array[Vector2i]:
	if not (field.get("costs", {}) as Dictionary).has(destination):
		return []
	var previous: Dictionary = field.get("previous", {})
	var slides: Dictionary = field.get("slideSegments", {})
	var reversed: Array[Vector2i] = []
	var cursor := destination
	while cursor != start:
		if not previous.has(cursor):
			return []
		if slides.has(cursor):
			var run: Array = slides[cursor]
			for index in range(run.size() - 1, -1, -1):
				reversed.append(run[index])
		else:
			reversed.append(cursor)
		cursor = previous[cursor]
	reversed.append(start)
	reversed.reverse()
	return reversed


static func _pursuit_routes(state: Dictionary, actor_id: String) -> Dictionary:
	var incoming := {}
	var reachable: Dictionary = _navigation_field(state, actor_id, -1, incoming, true).costs
	var result := {}
	for unit: Dictionary in state.get("units", {}).values():
		if unit.get("team") != "hero" or int(unit.get("hp", 0)) <= 0 or not unit.has("cell"): continue
		var target: Vector2i = unit.cell
		var distance := {}
		var frontier := MovementFrontier.new()
		for cell in _neighbors(target):
			if not reachable.has(cell) or not _is_melee_approach(state, cell, target): continue
			distance[cell] = 0
			frontier.push(cell, 0)
		while frontier.pending > 0:
			for cell: Vector2i in frontier.pop_bucket():
				if distance[cell] != frontier.cost: continue
				var links: Dictionary = incoming.get(cell, {})
				for predecessor: Vector2i in links:
					var next: int = frontier.cost + links[predecessor]
					if next >= int(distance.get(predecessor, 2147483647)): continue
					distance[predecessor] = next
					frontier.push(predecessor, next)
		for cell in distance:
			distance[cell] = float(distance[cell]) / MOVE_UNIT
		result[str(unit.id)] = distance
	return result


static func _barrier_detour(
	state: Dictionary, protected_cell: Vector2i, changes: Dictionary, cache: Dictionary,
) -> float:
	# Look for longer routes to any legal melee approach, using the same
	# directed edges, occupancy, gates and jump limits as actual movement.
	var defender_id := Combat.current_unit_id(state)
	var destination: Vector2i = state.units[defender_id].cell
	if not cache.has(destination):
		var routes := {}
		for unit: Dictionary in state.units.values():
			if unit.team != "hero" or int(unit.get("hp", 0)) <= 0 or not unit.has("cell") or Combat.is_held(state, unit.id):
				continue
			var field := _navigation_field(state, unit.id)
			var end := _nearest_approach(state, protected_cell, field.costs)
			if end.is_empty():
				continue
			routes[unit.id] = {
				"distance": end.distance,
				"path": _path_from_field(unit.cell, end.cell, field),
			}
		cache[destination] = routes
	var affected: Array[String] = []
	for id: String in cache[destination]:
		var route: Dictionary = cache[destination][id]
		for cell: Vector2i in route.path:
			if changes.get(cell_key(cell), {}).get("blocked", false):
				affected.append(id)
				break
	if affected.is_empty():
		return 0
	var fenced := Terrain.apply_cell_changes(state, changes)
	var benefit := 0.0
	for id in affected:
		var after := _nearest_approach(fenced, protected_cell, _navigation_field(fenced, id).costs)
		if after.is_empty():
			return 0
		benefit += maxf(0.0, float(after.distance) - float(cache[destination][id].distance))
	return benefit


static func _nearest_approach(state: Dictionary, target: Vector2i, costs: Dictionary) -> Dictionary:
	var result := {}
	var best := 1000000.0
	for cell in _neighbors(target):
		var cost := float(costs.get(cell, 1000000))
		if cost < best and _is_melee_approach(state, cell, target):
			best = cost
			result = {"cell": cell, "distance": cost}
	return result


static func _is_melee_approach(state: Dictionary, cell: Vector2i, target: Vector2i) -> bool:
	return Terrain.command_distance(state, {"id": "strike"}, cell, target) <= 1 and Terrain.open_corner(state, cell, target)


static func _choose_passage_pair(state: Dictionary, pairs: Array[Dictionary]) -> Dictionary:
	var controller: Dictionary = state.units[Combat.current_unit_id(state)]
	var heroes: Array = []
	var allies: Array = []
	for unit: Dictionary in state.units.values():
		if not unit.has("cell") or int(unit.hp) <= 0 or Combat.is_held(state, unit.id):
			continue
		if unit.team == "hero":
			heroes.append(unit)
		elif unit.team == controller.team and unit.id != controller.id:
			allies.append(unit)
	if heroes.is_empty():
		return {}
	var guarded: Array = allies if not allies.is_empty() else [controller]
	var base := _passage_routes(state, heroes, guarded, allies)
	var best := {}
	var best_score := 0.0
	for pair in pairs:
		var swapped := Terrain.apply_cell_changes(state, {
			cell_key(pair.closeCell): {"blocked": true},
			cell_key(pair.openCell): {"blocked": false},
		})
		var next := _passage_routes(swapped, heroes, guarded, allies)
		var hero_delay := 0.0
		var ally_gain := 0.0
		var sealed := false
		for id in base:
			if base[id] < 0:
				if next[id] >= 0:
					if state.units[id].team == "hero": hero_delay -= 3
					else: ally_gain += 3
				continue
			if next[id] < 0:
				sealed = true
				break
			if state.units[id].team == "hero":
				hero_delay += float(next[id]) - float(base[id])
			else:
				ally_gain += float(base[id]) - float(next[id])
		if sealed:
			continue
		var score := hero_delay * 2 + ally_gain
		if score > best_score:
			best_score = score
			best = pair.merged({"heroDelay": hero_delay, "allyGain": ally_gain})
	return best


static func _passage_routes(state: Dictionary, heroes: Array, guarded: Array, allies: Array) -> Dictionary:
	var result := {}
	for unit: Dictionary in heroes + allies:
		var destinations := guarded if unit.team == "hero" else heroes
		var costs: Dictionary = _navigation_field(state, unit.id).costs
		var distance := INF
		for target: Dictionary in destinations:
			var approach := _nearest_approach(state, target.cell, costs)
			distance = minf(distance, float(approach.get("distance", INF)))
		result[unit.id] = -1.0 if is_inf(distance) else distance
	return result


static func enemy_command(state: Dictionary, explain := false) -> Dictionary:
	var automatic := automatic_command(state)
	if not automatic.is_empty():
		return automatic
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	if str(actor.get("team", "")) != "enemy" or not actor.has("cell"):
		return Combat.enemy_command(state, [], Callable(), explain)
	var options := _enemy_movement_options(state, actor)
	var barrier_cache := {}
	var resolved := Combat.enemy_command(
		state, options, _pursuit_routes.bind(state, actor_id), explain,
		_barrier_detour.bind(barrier_cache), _choose_passage_pair, _enemy_movement_options,
	)
	if bool(resolved.get("ok", false)):
		resolved["stateHash"] = hash(state)
		var action_id := str(resolved.get("actionId", ""))
		if not action_id.is_empty():
			var action := Combat.command_definition(state, action_id)
			var destination: Vector2i = (resolved.get("moves", {}) as Dictionary).get(actor_id, actor.get("cell", Combat.INVALID_CELL))
			if Combat.action_moves_actor(action):
				destination = actor.get("cell", Combat.INVALID_CELL)
			var center: Vector2i = resolved.get("targetCell", Combat.INVALID_CELL)
			var aim_mode := str(resolved.get("aimMode", "cell" if action.get("target") == "cell" else "unit"))
			if aim_mode == "unit":
				center = Combat.unit_definition(state, str(resolved.get("targetId", ""))).get("cell", Combat.INVALID_CELL)
			var context := {
				"stateHash": hash(state), "actionId": action_id, "destination": destination, "fixedDestination": true,
				"eligibleIds": Combat.eligible_target_ids(state, action_id), "eligibleCells": Combat.eligible_target_cells(state, action_id),
			}
			var plan := action_plan(state, action_id, center, destination, resolved.get("secondaryCell", Combat.INVALID_CELL), "throw", context, str(resolved.get("targetId", "")), aim_mode)
			var unified: Dictionary = plan.get("resolved", {})
			if not bool(unified.get("ok", false)):
				return {"ok": false, "error": plan.get("reason", "")}
			unified["aiProfileId"] = resolved.get("aiProfileId", "")
			if resolved.has("aiDecision"): unified["aiDecision"] = resolved.aiDecision
			if bool(resolved.get("approachFallbackDefend", false)):
				for key in ["approachTargetId", "approachDestination", "approachPath", "approachWillExecute", "approachFallbackDefend", "summary"]:
					unified[key] = resolved.get(key)
			resolved = unified
	return resolved


static func automatic_command(state: Dictionary) -> Dictionary:
	return Combat.automatic_command(state, func(action_id: String, target_id: String) -> Dictionary:
		var target := Combat.unit_definition(state, target_id)
		return action_plan(state, action_id, target.get("cell", Combat.INVALID_CELL), Combat.INVALID_CELL,
			Combat.INVALID_CELL, "throw", {}, target_id))


static func _enemy_movement_options(state: Dictionary, actor: Dictionary) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var field := movement_field(state, str(actor.id))
	var costs: Dictionary = field.costs
	var origin: Vector2i = actor.cell
	for raw_cell in costs:
		if not raw_cell is Vector2i:
			continue
		var cell := raw_cell as Vector2i
		var staged := _state_at_destination(state, str(actor.id), cell)
		var path := _path_from_field(origin, cell, field)
		options.append({
			"state": staged,
			"destination": cell,
			"movementCost": float(costs.get(cell, 0)),
			"movementPath": path,
			"fallDamage": Terrain.path_fall_damage(state, path),
		})
	return options


static func stage_move(state: Dictionary, destination: Vector2i) -> Dictionary:
	var actor_id := Combat.current_unit_id(state)
	if destination not in reachable_cells(state, actor_id):
		return {}
	return _state_at_destination(state, actor_id, destination)


static func _state_at_destination(state: Dictionary, actor_id: String, destination: Vector2i) -> Dictionary:
	var result := state.duplicate(true)
	var units: Dictionary = result.get("units", {})
	var actor: Dictionary = units.get(actor_id, {})
	var moved: bool = actor.get("cell") != destination
	actor["cell"] = destination
	units[actor_id] = actor
	result["units"] = units
	if moved:
		Mechanisms.advance(result, 0.0)
	return result


static func command_preview(
	state: Dictionary,
	action_id: String,
	target_id: String,
	destination: Vector2i,
	secondary_cell: Vector2i = Combat.INVALID_CELL,
	target_cell: Vector2i = Combat.INVALID_CELL,
	lift_choice: String = "throw",
) -> Dictionary:
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	var origin: Vector2i = actor.get("cell", Vector2i.ZERO)
	var staged := stage_move(state, destination)
	if staged.is_empty():
		var reason := Combat.StatusRules.movement_block_reason(actor)
		if reason.is_empty():
			reason = "Клетка недоступна для перемещения."
		return {"ok": false, "error": reason, "summary": reason}
	var resolved := Combat.preview(staged, action_id, target_id, secondary_cell, target_cell, lift_choice)
	if not bool(resolved.get("ok", false)):
		return resolved
	# Commit receives the unstaged battle snapshot; movement is already encoded in
	# the resolved command, so stale validation must bind to that owner snapshot.
	resolved["stateHash"] = hash(state)
	if destination != origin:
		var path := movement_path(state, actor_id, destination)
		var moves: Dictionary = resolved.get("moves", {})
		var action_moves_actor := moves.has(actor_id)
		if not action_moves_actor:
			moves[actor_id] = destination
		resolved["moves"] = moves
		var combined_path := path.duplicate()
		if action_moves_actor:
			for raw_cell in resolved.get("movementPath", []):
				if raw_cell is Vector2i and (
					combined_path.is_empty() or combined_path[-1] != raw_cell
				):
					combined_path.append(raw_cell)
		resolved["movementPath"] = combined_path
		_apply_fall_preview(state, resolved, actor_id, path)
		if resolved.has("counter"):
			var remaining_hp := int(resolved.get("restoreHp", {}).get(actor_id, int(actor.hp) - int(resolved.damage.get(actor_id, 0))))
			if remaining_hp <= 0:
				resolved.erase("counter")
		resolved["summary"] = Combat.describe_preview(staged, resolved)
		resolved["summary"] = "Перемещение: %s\n%s" % [
			_format_path(combined_path), str(resolved.get("summary", "")),
		]
	return resolved


## Ephemeral cell plan, never serialized. The resolved command stays private to
## the controller; public projections receive only deterministic intent fields.
static func action_plan_context(state: Dictionary, action_id: String, destination: Vector2i = Combat.INVALID_CELL, fixed_destination: bool = false) -> Dictionary:
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	var origin: Vector2i = actor.get("cell", Combat.INVALID_CELL)
	var movement := movement_field(state, actor_id)
	if action_id == "__move":
		return {
			"stateHash": hash(state), "actionId": action_id, "destination": destination,
			"movementField": movement, "movementCells": movement.get("costs", {}).keys(),
			"iceMoveCells": movement.get("iceEntries", {}).keys(),
		}
	var action := Combat.command_definition(state, action_id)
	var cast_origin := destination if (movement.get("costs", {}) as Dictionary).has(destination) else origin
	var envelope: Array[Vector2i] = []
	var grid: Dictionary = state.get("grid", {})
	for y in int(grid.get("height", 0)):
		for x in int(grid.get("width", 0)):
			var cell := Vector2i(x, y)
			if Terrain.command_distance(state, action, cast_origin, cell) <= int(action.get("range", 0)) \
					and (action_id == Combat.HELD_THROW_COMMAND or Combat.Area.aim_is_visible(state, action, cast_origin, cell)):
				envelope.append(cell)
	return {
		"stateHash": hash(state), "actionId": action_id, "destination": destination, "fixedDestination": fixed_destination,
		"movementField": movement,
		"movementCells": (movement.get("costs", {}) as Dictionary).keys(),
		"castCells": envelope,
		"castOrigin": cast_origin,
		"eligibleIds": Combat.eligible_target_ids(state, action_id),
		"eligibleCells": Combat.eligible_target_cells(state, action_id),
	}


static func action_plan(
	state: Dictionary, action_id: String, cell: Vector2i,
	destination: Vector2i = Combat.INVALID_CELL,
	secondary_cell: Vector2i = Combat.INVALID_CELL, lift_choice: String = "hold",
	context: Dictionary = {}, target_override: String = "", aim_override: String = "",
) -> Dictionary:
	if context.get("stateHash", 0) != hash(state) or context.get("actionId", "") != action_id or context.get("destination", Combat.INVALID_CELL) != destination:
		context = action_plan_context(state, action_id, destination, bool(context.get("fixedDestination", false)))
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	var origin: Vector2i = actor.get("cell", Combat.INVALID_CELL)
	var action := Combat.command_definition(state, action_id)
	var staged := {} if action_id == "__move" else stage_move(state, destination)
	var selection := state if staged.is_empty() else staged
	if str(action.get("target", "")) == "self":
		cell = Combat.unit_definition(selection, actor_id).get("cell", origin)
	var target_id := action_occupant_id(selection, action_id, cell)
	if not target_override.is_empty() and Combat.unit_definition(selection, target_override).get("cell") == cell:
		target_id = target_override
	var cell_target := str(action.get("target", "")) == "cell"
	if not cell_target and Combat.aims_at_cells(action):
		cell_target = aim_override == "cell" or (aim_override.is_empty() and target_id not in context.get("eligibleIds", []) and cell in context.get("eligibleCells", []))
	var aim_mode := "cell" if cell_target else "unit"
	var field: Dictionary = context.get("movementField", {})
	if field.is_empty():
		field = movement_field(state, actor_id)
	var plan := {
		"stateHash": hash(state), "actorId": actor_id, "requestedActionId": action_id, "originCell": origin,
		"applicationCell": cell, "occupantId": target_id, "cellContent": cell_definition(state, cell), "aimMode": aim_mode,
		"destination": origin, "movementPath": [origin], "footprint": [],
		"ok": false, "willExecute": false, "fallbackDefend": false,
		"commitRule": "unavailable", "reason": "Эта клетка недоступна для выбранного действия.",
		"movementCost": 0.0, "moveBudget": Combat.StatusRules.movement_budget(actor),
		"mpCost": int(action.get("mpCost", 0)), "itemCost": 1 if Combat.is_item_command(action_id) else 0,
		"resolved": {},
	}
	if action_id == "__move":
		var movement_reason := Combat.StatusRules.movement_block_reason(actor)
		if not movement_reason.is_empty():
			plan["reason"] = movement_reason
			return plan
		var stop: Vector2i = cell if field.costs.has(cell) else field.get("iceEntries", {}).get(cell, Combat.INVALID_CELL)
		var path := _path_from_field(origin, stop, field)
		plan["ok"] = not path.is_empty() and not is_focus_cell(state, stop)
		plan["willExecute"] = plan["ok"]
		plan["destination"] = stop if plan["ok"] else origin
		plan["movementPath"] = path
		plan["movementCost"] = float(field.costs.get(stop, 0.0))
		plan["reason"] = "" if plan["ok"] else "Клетка недоступна для перемещения."
		plan["commitRule"] = "stage_move" if plan["ok"] else "unavailable"
		plan["resolved"] = {
			"ok": plan["ok"], "requestedActionId": "__move",
			"approachDestination": stop if plan["ok"] else Combat.INVALID_CELL,
			"approachPath": path, "approachWillExecute": plan["ok"],
		}
		return plan
	if not is_inside(state, cell) or action.is_empty():
		return plan
	var restriction := Combat.StatusRules.action_block_reason(actor, action)
	if not restriction.is_empty():
		plan["reason"] = restriction
		return plan
	plan["effectCell"] = secondary_cell if str(action.get("effect", "")) == "lift_throw" and lift_choice == "throw" else cell
	var approach := {}
	if supports_auto_approach(state, action_id):
		if (cell_target and cell not in context.get("eligibleCells", [])) or (not cell_target and target_id not in context.get("eligibleIds", [])):
			plan["reason"] = Combat.target_unavailable_reason(selection, action_id, cell, target_id)
			return plan
		if bool(context.get("fixedDestination", false)):
			approach = {"destination": destination, "willExecute": (
				cell in Combat.valid_target_cells(selection, action_id) if cell_target
				else target_id in Combat.valid_target_ids(selection, action_id)
			)} if not staged.is_empty() else {}
		else:
			approach = _approach_plan_to_cell_with_field(
				state, action_id, "" if cell_target else target_id, cell, destination, field,
			)
		if not bool(approach.get("willExecute", false)):
			var movement_reason := Combat.StatusRules.movement_block_reason(actor)
			plan["reason"] = (
				movement_reason if not movement_reason.is_empty()
				else "Из выбранной позиции действие недоступно." if bool(context.get("fixedDestination", false))
				else "За этот ход нет доступной позиции в дальности и с линией обзора."
			)
			return plan
	else:
		approach = {"destination": origin if destination == Combat.INVALID_CELL else destination, "willExecute": true}
	var stop: Vector2i = approach.get("destination", origin)
	var resolved := command_preview(
		state, action_id, "" if cell_target else target_id, stop, secondary_cell,
		cell if cell_target else Combat.INVALID_CELL, lift_choice,
	)
	plan["destination"] = (resolved.get("moves", {}) as Dictionary).get(actor_id, stop) if Combat.action_moves_actor(action) else stop
	plan["movementPath"] = resolved.get("movementPath", approach.get("movementPath", [origin]))
	plan["ok"] = bool(resolved.get("ok", false))
	plan["movementCost"] = float(field.costs.get(stop, 0.0))
	if plan["ok"]:
		var applied_from := _state_at_destination(state, actor_id, stop)
		var subject := str(resolved.get("targetId", "")) if cell_target else target_id
		var protection := Combat.defense_intent(applied_from, action, Combat.unit_definition(applied_from, subject), not cell_target)
		plan["defenseIntent"] = protection.lines
		var intent := Combat.elemental_intent(applied_from, action, plan["effectCell"], aim_mode, subject)
		plan["elementalIntent"] = intent
		var status_targets: Array = resolved.get("areaTargets", [])
		if status_targets.is_empty() and not subject.is_empty():
			status_targets = [protection.get("targetId", subject)]
		var timeline_intent := Combat.public_status_initiative(applied_from, action, status_targets)
		plan["timing"] = Combat.action_initiative(state, str(resolved.get("actionId", "")), timeline_intent.actor)
		plan["waitingInitiative"] = timeline_intent.waiting
		plan["conditionalInitiative"] = timeline_intent.conditional
		var status_labels := PackedStringArray()
		var observer := str(Combat.unit_definition(applied_from, actor_id).get("team", ""))
		for id in status_targets:
			var recipient := Combat.unit_definition(applied_from, str(id))
			var labels := Combat.status_intent(action, Combat.perceived_status_target(applied_from, observer, recipient))
			if not labels.is_empty():
				var prefix := str(recipient.get("name", id)) + " · " if status_targets.size() > 1 else ""
				status_labels.append(prefix + " · ".join(labels))
		if not status_labels.is_empty():
			plan["statusIntent"] = status_labels
		plan["footprint"] = Combat.action_footprint(applied_from, action_id, plan["effectCell"], aim_mode, subject, intent)
		for affected: Vector2i in resolved.get("areaCells", []):
			if affected not in plan["footprint"]: plan["footprint"].append(affected)
	plan["willExecute"] = plan["ok"]
	plan["reason"] = str(resolved.get("error", "")) if not plan["ok"] else ""
	plan["commitRule"] = "move_action" if plan["ok"] else "unavailable"
	# Existing animation/intent consumers retain their adapter keys.
	resolved["requestedActionId"] = action_id
	resolved["approachTargetId"] = target_id
	resolved["approachTargetCell"] = cell
	resolved["approachDestination"] = plan["destination"] if plan["ok"] else Combat.INVALID_CELL
	resolved["approachAttackPosition"] = stop
	resolved["approachPath"] = plan["movementPath"]
	resolved["approachWillExecute"] = plan["willExecute"]
	resolved["approachFallbackDefend"] = plan["fallbackDefend"]
	plan["resolved"] = resolved
	return plan


static func supports_auto_approach(state: Dictionary, action_id: String) -> bool:
	var action := Combat.command_definition(state, action_id)
	return (
		state.has("grid")
		and not action.is_empty()
		and str(action.get("target", "")) not in ["self", ""]
		and str(action.get("partnerId", "")).is_empty()
		and action_id not in [Combat.HELD_THROW_COMMAND, Combat.HELD_LOWER_COMMAND, Combat.HELD_GUARD_COMMAND]
		and not Combat.action_moves_actor(action)
	)


static func approach_target_ids(
	state: Dictionary,
	action_id: String,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Array[String]:
	if not supports_auto_approach(state, action_id):
		var staged := stage_move(state, preferred_destination)
		return Combat.valid_target_ids(state if staged.is_empty() else staged, action_id)
	var result: Array[String] = []
	var actor_id := Combat.current_unit_id(state)
	var field := movement_field(state, actor_id)
	for raw_target_id in Combat.eligible_target_ids(state, action_id):
		var target_id := str(raw_target_id)
		if not _approach_plan_with_field(
			state, action_id, target_id, preferred_destination, field
		).is_empty():
			result.append(target_id)
	return result


static func approach_plan(
	state: Dictionary,
	action_id: String,
	target_id: String,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Dictionary:
	if not supports_auto_approach(state, action_id):
		return {}
	if target_id not in Combat.eligible_target_ids(state, action_id):
		return {}
	var actor_id := Combat.current_unit_id(state)
	return _approach_plan_with_field(
		state, action_id, target_id, preferred_destination,
		movement_field(state, actor_id),
	)


static func approach_target_cells(
	state: Dictionary,
	action_id: String,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Array[Vector2i]:
	if not supports_auto_approach(state, action_id):
		var staged := stage_move(state, preferred_destination)
		return Combat.valid_target_cells(state if staged.is_empty() else staged, action_id)
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	var actor_origin: Vector2i = actor.get("cell", Combat.INVALID_CELL)
	if preferred_destination != Combat.INVALID_CELL and preferred_destination != actor_origin:
		var staged := stage_move(state, preferred_destination)
		return [] if staged.is_empty() else Combat.valid_target_cells(staged, action_id)
	var result: Array[Vector2i] = []
	# Cell commands only expose places where their authored effect can actually
	# happen this turn. A remote empty cell is not a useful fallback target.
	# Bounding the field by MOVE also avoids a full-board route scan per cell.
	var field := movement_field(state, actor_id)
	var eligible_cells := Combat.eligible_target_cells(state, action_id)
	var eligible_lookup := {}
	for cell in eligible_cells:
		eligible_lookup[cell] = true
	var action := Combat.command_definition(state, action_id)
	var action_range := maxi(0, int(action.get("range", 0)))
	var grid: Dictionary = state.get("grid", {})
	var width := int(grid.get("width", 0))
	var height := int(grid.get("height", 0))
	var reachable_lookup := {}
	for raw_origin in (field.get("costs", {}) as Dictionary):
		if not raw_origin is Vector2i:
			continue
		var origin := raw_origin as Vector2i
		var staged := _state_at_destination(state, actor_id, origin)
		var min_x := maxi(0, origin.x - action_range)
		var max_x := mini(width - 1, origin.x + action_range)
		var min_y := maxi(0, origin.y - action_range)
		var max_y := mini(height - 1, origin.y + action_range)
		for y in range(min_y, max_y + 1):
			for x in range(min_x, max_x + 1):
				var target_cell := Vector2i(x, y)
				if (
					not eligible_lookup.has(target_cell)
					or reachable_lookup.has(target_cell)
					or Terrain.action_distance(state, origin, target_cell) > action_range
					or not Combat.can_target_cell(staged, action_id, target_cell)
				):
					continue
				reachable_lookup[target_cell] = true
	for cell in eligible_cells:
		if reachable_lookup.has(cell):
			result.append(cell)
	return result


static func approach_cell_plan(
	state: Dictionary,
	action_id: String,
	target_cell: Vector2i,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Dictionary:
	if not supports_auto_approach(state, action_id) or target_cell not in Combat.eligible_target_cells(state, action_id):
		return {}
	var actor_id := Combat.current_unit_id(state)
	var plan := _approach_plan_to_cell_with_field(
		state, action_id, "", target_cell, preferred_destination, movement_field(state, actor_id)
	)
	return plan if bool(plan.get("willExecute", false)) else {}


static func approach_secondary_cells(
	state: Dictionary,
	action_id: String,
	target_id: String,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Array[Vector2i]:
	var plan := approach_plan(state, action_id, target_id, preferred_destination)
	if plan.is_empty() or not bool(plan.get("willExecute", false)):
		return []
	var staged := stage_move(state, plan.get("destination", Combat.INVALID_CELL))
	return Combat.valid_secondary_cells(staged, action_id, target_id)


static func _approach_plan_with_field(
	state: Dictionary,
	action_id: String,
	target_id: String,
	preferred_destination: Vector2i,
	field: Dictionary,
) -> Dictionary:
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	var target := Combat.unit_definition(state, target_id)
	if actor.is_empty() or target.is_empty() or not actor.has("cell") or not target.has("cell"):
		return {}
	return _approach_plan_to_cell_with_field(
		state, action_id, target_id, target.get("cell", Combat.INVALID_CELL), preferred_destination, field
	)


static func _approach_plan_to_cell_with_field(
	state: Dictionary,
	action_id: String,
	target_id: String,
	target_cell: Vector2i,
	preferred_destination: Vector2i,
	field: Dictionary,
	fixed_destination: bool = false,
) -> Dictionary:
	var actor_id := Combat.current_unit_id(state)
	var actor := Combat.unit_definition(state, actor_id)
	if actor.is_empty() or not actor.has("cell") or target_cell == Combat.INVALID_CELL:
		return {}
	var origin: Vector2i = actor.get("cell", Vector2i.ZERO)
	var action := Combat.command_definition(state, action_id)
	var action_range := maxi(0, int(action.get("range", 0)))
	var costs: Dictionary = field.get("costs", {})
	var manual_destination := preferred_destination != Combat.INVALID_CELL and (fixed_destination or preferred_destination != origin)
	var candidates := [preferred_destination] if manual_destination else costs.keys()
	var best_cell := Combat.INVALID_CELL
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	var best_score := INF
	var best_terrain_cost := 2147483647
	for raw_cell in candidates:
		if not raw_cell is Vector2i or not costs.has(raw_cell):
			continue
		var cell := raw_cell as Vector2i
		if (
			(not target_id.is_empty() and target_id != actor_id and cell == target_cell)
			or Terrain.command_distance(state, action, cell, target_cell) > action_range
			or not Combat.Area.aim_is_visible(state, action, cell, target_cell)
			or (action.get("areaShape") == "line" and cell == target_cell)
		):
			continue
		var path := _path_from_field(origin, cell, field)
		if path.is_empty():
			continue
		var cost := float(costs[cell])
		var terrain_cost := int(field.get("danger", {}).get(cell, 0)) + Terrain.path_fall_damage(state, path)
		var score := cost + terrain_cost
		if is_equal_approx(score, best_score):
			if terrain_cost >= best_terrain_cost:
				continue
		elif score > best_score:
			continue
		var staged := state if cell == origin else _state_at_destination(state, actor_id, cell)
		var legal := Combat.can_target_cell(staged, action_id, target_cell) if target_id.is_empty() else target_id in Combat.valid_target_ids(staged, action_id)
		if not legal:
			continue
		best_cell = cell
		best_path = path
		best_cost = cost
		best_score = score
		best_terrain_cost = terrain_cost
		if cell == origin:
			break
	if best_cell == Combat.INVALID_CELL or best_path.is_empty():
		return {}
	return {
		"ok": true,
		"actorId": actor_id,
		"targetId": target_id,
		"requestedActionId": action_id,
		"destination": best_cell,
		"attackPosition": best_cell,
		"movementPath": best_path,
		"willExecute": true,
		"fallbackDefend": false,
		"manualDestination": manual_destination,
		"fullDistance": best_cost,
		"moveRange": Combat.StatusRules.movement_budget(actor),
	}


static func approach_command_preview(
	state: Dictionary,
	action_id: String,
	target_id: String,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
	secondary_cell: Vector2i = Combat.INVALID_CELL,
	lift_choice: String = "throw",
) -> Dictionary:
	var cell: Vector2i = Combat.unit_definition(state, target_id).get("cell", Combat.INVALID_CELL)
	var plan := action_plan(state, action_id, cell, preferred_destination, secondary_cell, lift_choice, {}, target_id)
	var resolved: Dictionary = plan.get("resolved", {})
	return resolved if not resolved.is_empty() else {"ok": false, "error": plan.get("reason", ""), "summary": plan.get("reason", "")}


static func approach_cell_command_preview(
	state: Dictionary,
	action_id: String,
	target_cell: Vector2i,
	preferred_destination: Vector2i = Combat.INVALID_CELL,
) -> Dictionary:
	var plan := action_plan(state, action_id, target_cell, preferred_destination, Combat.INVALID_CELL, "hold", {}, "", "cell")
	var resolved: Dictionary = plan.get("resolved", {})
	return resolved if not resolved.is_empty() else {"ok": false, "error": plan.get("reason", ""), "summary": plan.get("reason", "")}


## Target lookup includes eligible fallen units for revival, while navigation
## occupancy still excludes them. Both use the same cell as their address.
static func action_occupant_id(state: Dictionary, action_id: String, cell: Vector2i) -> String:
	var occupant := occupant_id(state, cell)
	var eligible := Combat.eligible_target_ids(state, action_id)
	if occupant in eligible:
		return occupant
	for unit_id in eligible:
		if Combat.unit_definition(state, unit_id).get("cell", Combat.INVALID_CELL) == cell:
			return unit_id
	return occupant


static func occupant_id(state: Dictionary, cell: Vector2i, except_id: String = "") -> String:
	for raw_id in state.get("units", {}):
		var unit_id := str(raw_id)
		if unit_id == except_id:
			continue
		var unit := Combat.unit_definition(state, unit_id)
		if int(unit.get("hp", 0)) > 0 and unit.get("cell", Vector2i(-1, -1)) == cell:
			return unit_id
	return ""


static func cell_definition(state: Dictionary, cell: Vector2i) -> Dictionary:
	return Terrain.cell_definition(state, cell)


static func elevation(state: Dictionary, cell: Vector2i) -> int:
	return Terrain.elevation(state, cell)


static func focus_definition(state: Dictionary) -> Dictionary:
	var focus: Dictionary = (state.get("grid", {}) as Dictionary).get("focus", {})
	return {} if str(focus.get("id", "")).is_empty() else focus.duplicate(true)


static func is_focus_cell(state: Dictionary, cell: Vector2i) -> bool:
	return focus_definition(state).get("cell", Vector2i(-1, -1)) == cell


static func active_focus_group(state: Dictionary) -> String:
	var focus := focus_definition(state)
	var cell: Vector2i = focus.get("cell", Vector2i(-1, -1))
	return str(cell_definition(state, cell).get("group", ""))


static func is_inside(state: Dictionary, cell: Vector2i) -> bool:
	var grid: Dictionary = state.get("grid", {})
	return (
		cell.x >= 0 and cell.y >= 0
		and cell.x < int(grid.get("width", WIDTH))
		and cell.y < int(grid.get("height", HEIGHT))
	)


static func is_blocked(state: Dictionary, cell: Vector2i) -> bool:
	return bool(cell_definition(state, cell).get("blocked", true))


static func cell_key(cell: Vector2i) -> String:
	return Terrain.cell_key(cell)


static func cell_label(cell: Vector2i) -> String:
	return "%s%d" % [String.chr(65 + cell.x), cell.y + 1]


static func _neighbors(cell: Vector2i) -> Array[Vector2i]:
	return [
		cell + Vector2i.LEFT,
		cell + Vector2i.RIGHT,
		cell + Vector2i.UP,
		cell + Vector2i.DOWN,
		cell + Vector2i(-1, -1),
		cell + Vector2i(1, -1),
		cell + Vector2i(-1, 1),
		cell + Vector2i(1, 1),
	]


static func _apply_fall_preview(
	state: Dictionary,
	resolved: Dictionary,
	unit_id: String,
	path: Array[Vector2i],
) -> void:
	var amount := Terrain.path_fall_damage(state, path)
	if amount <= 0:
		return
	var damage: Dictionary = resolved.get("damage", {})
	damage[unit_id] = int(damage.get(unit_id, 0)) + amount
	resolved["damage"] = damage
	resolved["fallDamage"] = amount
	(resolved.get("notes", []) as Array).append("Падение по пути наносит %d HP." % amount)


static func _format_path(path: Array[Vector2i]) -> String:
	var labels := PackedStringArray()
	for cell in path:
		labels.append(cell_label(cell))
	return " → ".join(labels)
