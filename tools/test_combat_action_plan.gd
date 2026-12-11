extends SceneTree

const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")


func _init() -> void:
	var errors: Array[String] = []
	var state := Grid.initial_state()
	for id in state.units:
		state.units[id].nextAt = 0.0 if id == "mira" else 100.0
		if id not in ["mira", "orik", "wisp"]:
			state.units[id].hp = 0
	state.units.mira.cell = Vector2i(0, 2)
	state.units.orik.cell = Vector2i(2, 3)
	state.units.orik.hp = 5
	state.units.wisp.cell = Vector2i(4, 2)
	state.units.mira.moveRange = 3
	state.units.mira.actions = ["strike", "spark", "guard", "mira_mend", "lift_throw", "earth_wall", "wind_spread", "defend", "forge_leap"]
	var before := hash(state)
	for action_id in ["strike", "spark", "guard", "mira_mend", "lift_throw", "earth_wall", "wind_spread", "defend", "forge_leap"]:
		var cell := Vector2i(4, 2)
		if action_id in ["guard", "mira_mend"]:
			cell = Vector2i(2, 3)
		elif action_id in ["earth_wall", "forge_leap"]:
			cell = Vector2i(1, 2)
		var plan := Grid.action_plan(state, action_id, cell)
		for key in ["originCell", "movementPath", "destination", "applicationCell", "occupantId", "cellContent", "footprint", "reason", "commitRule"]:
			if not plan.has(key):
				errors.append("%s lacks %s" % [action_id, key])
		if not plan.ok:
			errors.append("%s unexpectedly unavailable: %s" % [action_id, plan.reason])
			continue
		if plan.movementPath[-1] != plan.destination:
			errors.append("%s path and stop disagree" % action_id)
		var after := Combat.commit(state, plan.resolved)
		if after.turn != state.turn + 1 or hash(Combat.commit(after, plan.resolved)) != hash(after):
			errors.append("%s commit was not exactly once" % action_id)
	if hash(state) != before:
		errors.append("planning or commit mutated original snapshot")
	var context := Grid.action_plan_context(state, "strike")
	var a := Grid.action_plan(state, "strike", Vector2i(4, 2), Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", context)
	var b := Grid.action_plan(state, "strike", Vector2i(2, 3), Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", context)
	if not a.ok or b.ok or b.reason.is_empty() or not b.resolved.is_empty():
		errors.append("compatible to incompatible hover retained executable preview")
	if a.get("executionCell") != a.destination or a.movementCost != 6:
		errors.append("automatic attack publishes its confirmed approach position and point cost")
	state.units.mira.moveRange = 1
	var partial := Grid.action_plan(state, "strike", Vector2i(4, 2), Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", context)
	if partial.ok or not partial.resolved.is_empty() or partial.commitRule != "unavailable":
		errors.append("state mutation did not invalidate cached movement")
	var manual := Grid.action_plan_context(state, "strike", Vector2i(0, 2), true)
	var anchored := Grid.action_plan(state, "strike", Vector2i(4, 2), Vector2i(0, 2), Combat.INVALID_CELL, "hold", manual)
	if anchored.destination != Vector2i(0, 2) or anchored.ok or not anchored.resolved.is_empty():
		errors.append("M at the origin did not lock the selected stop")
	var remote := Grid.action_plan(state, "earth_wall", Vector2i(6, 4))
	if remote.ok or remote.fallbackDefend:
		errors.append("earth wall escaped MOVE plus authored range")
	var movement := Grid.action_plan(state, "__move", Vector2i(1, 2))
	if not movement.ok or movement.commitRule != "stage_move" or movement.movementPath.size() != 2:
		errors.append("manual movement lacks a cell plan")
	state.units.orik.hp = 0
	state = Combat.with_inventory(state, {"revive": 1}, {"revive": {"id": "revive", "nameRu": "Возвращение", "kind": "consumable", "useIn": "arena", "reviveHp": 1, "combatRange": 2}})
	var revival := Grid.action_plan(state, "item:revive", Vector2i(2, 3))
	if not revival.ok or revival.occupantId != "orik" or not revival.willExecute:
		errors.append("cell lookup lost the fallen ally for revival")
	state.units.mira.moveRange = 3
	var lower := Grid.action_plan(state, "lift_throw", Vector2i(4, 2), Combat.INVALID_CELL, Combat.INVALID_CELL, "lower")
	if not lower.ok or not lower.resolved.get("setHold", {}).is_empty():
		errors.append("lower created a persistent hold")
	var big := Grid.initial_state(Grid.STRESS_16X12_FIELD)
	for id in big.units:
		big.units[id].nextAt = 0.0 if id == "orik" else 100.0
	var cached := Grid.action_plan_context(big, "ice_wall")
	var targets := Grid.approach_target_cells(big, "ice_wall")
	var started := Time.get_ticks_usec()
	for index in 80:
		Grid.action_plan(big, "ice_wall", targets[index % targets.size()], Combat.INVALID_CELL, Combat.INVALID_CELL, "hold", cached)
	var elapsed := float(Time.get_ticks_usec() - started) / 80000.0
	if elapsed >= 20.0:
		errors.append("cached hover exceeds 20 ms: %.2f" % elapsed)
	print("16x12 cached cell ActionPlan: %.2f ms" % elapsed)
	_spatial_checks(errors)
	if not errors.is_empty():
		for error in errors:
			printerr("FAIL action plan: ", error)
		quit(1)
	else:
		print("PASS combat ActionPlan: diagonal rules, hazards, all categories, anchored M, revive, stale context and once-only commit")
		quit(0)


func _spatial_checks(errors: Array[String]) -> void:
	var state := Grid.initial_state(Grid.STRESS_16X12_FIELD)
	state.units.mira.actions.append("strike")
	state.grid.focus = {}
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"blocked": false, "elevation": 0, "tags": []}, true)
	for id in state.units:
		state.units[id].nextAt = 0.0 if id == "mira" else 100.0
		if id not in ["mira", "wisp"]:
			state.units[id].hp = 0
	var origin := Vector2i(4, 4)
	var flank := Vector2i(5, 4)
	var diagonal := Vector2i(5, 5)
	var distant := Vector2i(6, 6)
	state.units.mira.cell = origin
	state.units.mira.moveRange = 3
	state.units.wisp.cell = Vector2i(10, 10)
	var field := Grid.movement_field(state, "mira")
	if field.costs.size() != 29 or not (field.costs.get(diagonal) is int) or field.costs.get(diagonal) != 3 \
			or field.costs.get(flank) != 2 or field.costs.get(distant) != 6:
		errors.append("6 MOVE should reach 28 cells with straight/diagonal costs of 2/3")
	state.units.mira.moveRange = 5
	field = Grid.movement_field(state, "mira")
	if field.costs.get(origin + Vector2i(2, 2)) != 6 or field.costs.has(origin + Vector2i(4, 3)) \
			or field.costs.get(origin + Vector2i(5, 0)) != 10:
		errors.append("10 MOVE must stop at five straight steps or three diagonals, not a path costing eleven")
	state.units.mira.moveRange = 3
	state.grid.cells[Grid.cell_key(flank)].blocked = true
	var around := Grid.action_plan(state, "__move", diagonal)
	if around.movementPath != [origin, Vector2i(4, 5), diagonal]:
		errors.append("movement cut a blocked diagonal corner")
	if around.movementCost != 4 or around.moveBudget != 6:
		errors.append("a two-step corner detour must spend four of six points")
	state.grid.cells[Grid.cell_key(flank)].blocked = false
	state.units.orik.hp = 1
	state.units.orik.cell = flank
	if Grid.action_plan(state, "__move", diagonal).movementPath != around.movementPath:
		errors.append("movement cut through an occupied flank")
	state.units.orik.hp = 0
	state.grid.cells[Grid.cell_key(flank)].elevation = 5
	if Grid.action_plan(state, "__move", diagonal).movementPath != around.movementPath:
		errors.append("movement cut through an inaccessible change of height")
	state.grid.cells[Grid.cell_key(flank)].elevation = 0
	state.units.wisp.cell = diagonal
	var adjacent := Grid.action_plan(state, "strike", diagonal)
	if not adjacent.ok or adjacent.destination != origin or adjacent.movementPath != [origin]:
		errors.append("ordinary diagonal strike moved before hitting")
	var enemy_turn := state.duplicate(true)
	enemy_turn.units.mira.nextAt = 100.0
	enemy_turn.units.wisp.nextAt = 0.0
	enemy_turn.units.wisp.actions = ["enemy_strike"]
	enemy_turn.units.wisp.moveRange = 0
	var response := Grid.enemy_command(enemy_turn)
	if not response.get("ok", false) or response.get("actionId") != "enemy_strike" or response.get("targetId") != "mira":
		errors.append("enemy basic strike did not share the diagonal rule")
	enemy_turn.grid.cells[Grid.cell_key(flank)].blocked = true
	if "mira" in Combat.valid_target_ids(enemy_turn, "enemy_strike"):
		errors.append("enemy basic strike passed through a blocked diagonal corner")
	state.units.mira.moveRange = 0
	state.grid.cells[Grid.cell_key(flank)].blocked = true
	var blocked := Grid.action_plan(state, "strike", diagonal)
	if blocked.ok or not blocked.resolved.is_empty() or blocked.reason.is_empty():
		errors.append("diagonal strike ignored a blocked corner or offered a substitute")
	state.grid.cells[Grid.cell_key(flank)].blocked = false
	state.units.mira.moveRange = 3
	state.units.wisp.cell = distant
	var approach := Grid.action_plan(state, "strike", distant)
	if not approach.ok or approach.destination != diagonal or approach.movementPath != [origin, diagonal]:
		errors.append("ordinary strike beyond one diagonal failed to choose the short approach")
	if approach.ok:
		var before := state.duplicate(true)
		var after := Combat.commit(state, approach.resolved)
		if after.units.mira.cell != approach.destination or hash(state) != hash(before):
			errors.append("commit diverged from the ActionPlan movement or mutated preview input")
		state.units.mira.mp -= 1
		if hash(Combat.commit(state, approach.resolved)) != hash(state):
			errors.append("stale ActionPlan committed after resources changed")
	state.grid.cells[Grid.cell_key(diagonal)].tags = ["burning_oil"]
	var caution := Grid.action_plan(state, "strike", distant)
	if not caution.ok or diagonal in caution.movementPath:
		errors.append("auto approach ignored an available safer firing position")
