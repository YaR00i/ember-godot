extends SceneTree
## E2 grid gate: staged movement and colored-panel rules reuse D1 resolver.

const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")


func _init() -> void:
	var errors: Array[String] = []
	_test_reachability(errors)
	_test_staged_command(errors)
	_test_auto_approach(errors)
	_test_non_hostile_approach(errors)
	_test_held_target_lifecycle(errors)
	_test_held_ai(errors)
	_test_movement_only_ai(errors)
	_test_enemy_route_around_wall(errors)
	_test_enemy_surface_preference(errors)
	_test_lake_marksman(errors)
	_test_lake_storm_wisp(errors)
	_test_lake_enemy_coordination(errors)
	_test_announced_charge(errors)
	_test_beetle_shove(errors)
	_test_fox_hunt(errors)
	_test_passage_switch(errors)
	_test_tactical_passage_choice(errors)
	_test_grid_conduction(errors)
	_test_focus_and_push(errors)
	_test_height_rules(errors)
	_test_field_mutation(errors)
	if not errors.is_empty():
		printerr("FAIL combat grid")
		for error in errors:
			printerr(" - ", error)
		quit(1)
		return
	print("PASS combat grid")
	print("  7x5 movement respects range, blockers and occupied cells")
	print("  move + action stays a pure staged preview until one commit")
	print("  hostile melee/ranged commands approach, or stop and defend when MOVE is insufficient")
	print("  support, item, cell and lift commands reuse the same approach planner")
	print("  held targets leave the grid and release through synthetic carrier commands")
	print("  AI carriers use the same synthetic legality without moving")
	print("  movement-only AI pursuit commits once instead of rewinding or stalling its turn")
	print("  connected wet panels conduct; focus-linked ember panels boost fire")
	print("  grid forced movement resolves through the shared combat result")
	print("  elevation and linked Frozen/Wet cellChanges share preview and commit")
	quit(0)


func _test_reachability(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	var reachable := Grid.reachable_cells(state, "mira")
	if Vector2i(1, 2) not in reachable or Vector2i(4, 2) not in reachable:
		errors.append("three-cell movement did not include origin and reachable wet panel")
	if Vector2i(5, 2) in reachable or Vector2i(3, 0) in reachable:
		errors.append("movement crossed its range or a blocked cell")
	if Vector2i(0, 1) in reachable:
		errors.append("movement allowed entering an occupied hero cell")


func _test_staged_command(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	var original := state.duplicate(true)
	var destination := Vector2i(4, 2)
	var staged := Grid.stage_move(state, destination)
	if state != original:
		errors.append("staged grid movement mutated the source snapshot")
	if Combat.unit_definition(staged, "mira").get("cell") != destination:
		errors.append("staged snapshot did not move the active hero")
	if "wisp" not in Combat.valid_target_ids(staged, "douse"):
		errors.append("movement did not make the ranged water target available")
	var preview := Grid.command_preview(state, "douse", "wisp", destination)
	if not preview.get("ok", false) or (preview.get("moves", {}) as Dictionary).get("mira") != destination:
		errors.append("compound move + action preview lost staged movement")
	var committed := Combat.commit(state, preview)
	if Combat.unit_definition(committed, "mira").get("cell") != destination:
		errors.append("shared commit did not apply previewed grid movement")
	if int((Combat.unit_definition(committed, "wisp").get("statuses", {}) as Dictionary).get("wet", 0)) != 2:
		errors.append("compound grid command did not apply its elemental action")


func _test_auto_approach(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["mira", "wisp"]))
	_set_cell(state, "mira", Vector2i(0, 2))
	_set_cell(state, "wisp", Vector2i(4, 2))
	_set_unit_value(state, "mira", "moveRange", 3)
	_force_turn(state, "mira")
	var original := state.duplicate(true)
	var melee_plan := Grid.approach_plan(state, "strike", "wisp")
	if (
		not bool(melee_plan.get("willExecute", false))
		or melee_plan.get("destination", Combat.INVALID_CELL) != Vector2i(3, 2)
	):
		errors.append("melee approach did not choose the nearest legal attack cell")
	var melee := Grid.approach_command_preview(state, "strike", "wisp")
	if (
		not bool(melee.get("ok", false))
		or str(melee.get("actionId", "")) != "strike"
		or (melee.get("moves", {}) as Dictionary).get("mira") != Vector2i(3, 2)
		or bool(melee.get("approachFallbackDefend", true))
	):
		errors.append("reachable melee target did not produce one move + strike preview")
	if state != original:
		errors.append("approach preview mutated its source snapshot")

	_set_cell(state, "wisp", Vector2i(6, 2))
	_set_unit_value(state, "mira", "moveRange", 3)
	var ranged := Grid.approach_command_preview(state, "douse", "wisp")
	if (
		not bool(ranged.get("ok", false))
		or str(ranged.get("actionId", "")) != "douse"
		or ranged.get("approachDestination", Combat.INVALID_CELL) != Vector2i(3, 2)
		or not bool(ranged.get("approachWillExecute", false))
	):
		errors.append("ranged action did not reuse movement + range + LOS approach rules")

	_set_unit_value(state, "mira", "moveRange", 2)
	var far_targets := Grid.approach_target_ids(state, "strike")
	if "wisp" not in far_targets:
		errors.append("path-connected target beyond this turn is not selectable for approach")
	var fallback := Grid.approach_command_preview(state, "strike", "wisp")
	if (
		not bool(fallback.get("ok", false))
		or str(fallback.get("actionId", "")) != "defend"
		or str(fallback.get("requestedActionId", "")) != "strike"
		or not bool(fallback.get("approachFallbackDefend", false))
		or fallback.get("approachDestination", Combat.INVALID_CELL) != Vector2i(2, 2)
		or not (fallback.get("damage", {}) as Dictionary).is_empty()
		or int(fallback.get("mpCost", -1)) != 0
	):
		errors.append("insufficient MOVE did not stop at the route frontier and substitute Defend")
	var committed := Combat.commit(state, fallback)
	if (
		Combat.unit_definition(committed, "mira").get("cell", Combat.INVALID_CELL) != Vector2i(2, 2)
		or int((Combat.unit_definition(committed, "mira").get("statuses", {}) as Dictionary).get("guard", 0)) != 1
		or int(Combat.unit_definition(committed, "wisp").get("hp", 0))
		!= int(Combat.unit_definition(state, "wisp").get("hp", 0))
	):
		errors.append("approach fallback commit did not move once and apply canonical guard")

	_set_unit_value(state, "mira", "mp", 0)
	if "wisp" in Grid.approach_target_ids(state, "douse"):
		errors.append("auto approach hid a non-positional MP requirement")


func _test_non_hostile_approach(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["mira", "orik", "raider"]))
	_set_cell(state, "mira", Vector2i(0, 2))
	_set_cell(state, "orik", Vector2i(6, 2))
	_set_cell(state, "raider", Vector2i(5, 2))
	_set_unit_value(state, "orik", "hp", 1)
	_set_unit_value(state, "mira", "moveRange", 2)
	_force_turn(state, "mira")
	var heal_fallback := Grid.approach_command_preview(state, "mira_mend", "orik")
	if (
		not bool(heal_fallback.get("approachFallbackDefend", false))
		or int(heal_fallback.get("mpCost", -1)) != 0
		or not (heal_fallback.get("restoreHp", {}) as Dictionary).is_empty()
	):
		errors.append("out-of-MOVE healing did not stop and defend without spending the action")
	_set_unit_value(state, "mira", "moveRange", 4)
	var heal := Grid.approach_command_preview(state, "mira_mend", "orik")
	if not bool(heal.get("ok", false)) or bool(heal.get("approachFallbackDefend", true)):
		errors.append("reachable healing did not approach and execute")
	_set_unit_value(state, "mira", "hp", 1)
	var self_heal := Grid.approach_command_preview(state, "mira_mend", "mira")
	if (
		not bool(self_heal.get("ok", false))
		or bool(self_heal.get("approachFallbackDefend", true))
		or self_heal.get("approachDestination", Combat.INVALID_CELL) != Vector2i(0, 2)
	):
		errors.append("self healing moved away from the actor or fell back to Defend")

	var item_state := Combat.with_inventory(state, {"test_tonic": 1}, {
		"test_tonic": {
			"id": "test_tonic", "nameRu": "Тоник", "kind": "consumable",
			"useIn": "arena", "hpRestore": 5, "combatRange": 1, "combatDelay": 100,
		},
	})
	_set_unit_value(item_state, "mira", "moveRange", 1)
	var item_fallback := Grid.approach_command_preview(item_state, "item:test_tonic", "orik")
	if (
		not bool(item_fallback.get("approachFallbackDefend", false))
		or not (item_fallback.get("inventoryCost", {}) as Dictionary).is_empty()
	):
		errors.append("out-of-MOVE item command consumed or retained an inventory cost")
	var self_item := Grid.approach_command_preview(item_state, "item:test_tonic", "mira")
	if (
		not bool(self_item.get("ok", false))
		or bool(self_item.get("approachFallbackDefend", true))
		or self_item.get("approachDestination", Combat.INVALID_CELL) != Vector2i(0, 2)
	):
		errors.append("self item use moved away from the actor or fell back to Defend")

	var guard_state := Grid.initial_state()
	_keep_alive(guard_state, PackedStringArray(["orik", "mira", "wisp"]))
	_set_cell(guard_state, "orik", Vector2i(2, 2))
	_force_turn(guard_state, "orik")
	var self_guard := Grid.approach_command_preview(guard_state, "guard", "orik")
	if (
		not bool(self_guard.get("ok", false))
		or bool(self_guard.get("approachFallbackDefend", true))
		or self_guard.get("approachDestination", Combat.INVALID_CELL) != Vector2i(2, 2)
	):
		errors.append("self guard moved away from the actor or fell back to Defend")

	var cell_state := Grid.initial_state()
	_keep_alive(cell_state, PackedStringArray(["orik", "wisp"]))
	_set_cell(cell_state, "orik", Vector2i(0, 2))
	_set_unit_value(cell_state, "orik", "moveRange", 1)
	_force_turn(cell_state, "orik")
	var edge_cell := Vector2i(4, 2)
	var far_cell := Vector2i(6, 4)
	var cell_targets := Grid.approach_target_cells(cell_state, "ice_wall")
	if edge_cell not in cell_targets:
		errors.append("cell command did not include the MOVE + authored range frontier")
	if edge_cell not in Grid.approach_target_cells(cell_state, "ice_wall", Vector2i(0, 2)):
		errors.append("current actor cell was mistaken for a locked manual destination")
	if far_cell in cell_targets:
		errors.append("cell command exposed a remote cell beyond MOVE + authored range")
	var edge_preview := Grid.approach_cell_command_preview(cell_state, "ice_wall", edge_cell)
	if (
		not bool(edge_preview.get("ok", false))
		or bool(edge_preview.get("approachFallbackDefend", true))
		or edge_preview.get("approachDestination", Combat.INVALID_CELL) != Vector2i(1, 2)
	):
		errors.append("cell command frontier did not preview its exact one-cell approach")
	if bool(Grid.approach_cell_command_preview(cell_state, "ice_wall", far_cell).get("ok", false)):
		errors.append("remote cell command produced a misleading fallback preview")

	var lift_state := Grid.initial_state()
	_keep_alive(lift_state, PackedStringArray(["mira", "wisp"]))
	_set_cell(lift_state, "mira", Vector2i(0, 2))
	_set_cell(lift_state, "wisp", Vector2i(4, 2))
	_set_unit_value(lift_state, "mira", "moveRange", 1)
	_force_turn(lift_state, "mira")
	var lift_fallback := Grid.approach_command_preview(lift_state, "lift_throw", "wisp")
	if (
		not bool(lift_fallback.get("approachFallbackDefend", false))
		or lift_fallback.get("approachDestination", Combat.INVALID_CELL) != Vector2i(1, 2)
		or lift_fallback.get("approachPath", []).size() != 2
	):
		errors.append("lift did not expose its exact stop-and-defend approach route")
	_set_unit_value(lift_state, "mira", "moveRange", 3)
	var lift_plan := Grid.approach_plan(lift_state, "lift_throw", "wisp")
	if (
		not bool(lift_plan.get("willExecute", false))
		or lift_plan.get("destination", Combat.INVALID_CELL) != Vector2i(3, 2)
		or lift_plan.get("movementPath", []).size() != 4
	):
		errors.append("reachable lift did not stop adjacent after using at most MOVE")
	var lift_approach := Grid.approach_command_preview(
		lift_state, "lift_throw", "wisp", Combat.INVALID_CELL, Combat.INVALID_CELL, "hold"
	)
	if (
		not bool(lift_approach.get("ok", false))
		or bool(lift_approach.get("approachFallbackDefend", true))
		or (lift_approach.get("moves", {}) as Dictionary).get("mira") != Vector2i(3, 2)
	):
		errors.append("reachable lift preview lost the carrier movement before pickup")


func _test_held_target_lifecycle(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["mira", "sena", "wisp", "raider"]))
	_set_cell(state, "mira", Vector2i(2, 2))
	_set_cell(state, "wisp", Vector2i(3, 2))
	_set_cell(state, "raider", Vector2i(5, 2))
	_set_cell(state, "sena", Vector2i(4, 2))
	_force_turn(state, "mira")
	_lock_hit_seed(state, "lift_throw", "wisp")
	var hold_preview := Combat.preview(
		state, "lift_throw", "wisp", Combat.INVALID_CELL, Combat.INVALID_CELL, "hold"
	)
	if not bool(hold_preview.get("ok", false)) or (hold_preview.get("setHold", {}) as Dictionary).is_empty():
		errors.append("lift hold choice produced no battle-only hold transition")
		return
	state = Combat.commit(state, hold_preview)
	if (
		Combat.held_target_id(state, "mira") != "wisp"
		or Combat.unit_definition(state, "wisp").has("cell")
		or "wisp" in Combat.valid_target_ids(state, "spark")
		or Grid.reachable_cells(state, "mira").size() != 1
		or Combat.command_ids_for_current_actor(state, false) != [
			Combat.HELD_THROW_COMMAND, Combat.HELD_LOWER_COMMAND, Combat.HELD_GUARD_COMMAND,
		]
	):
		errors.append("held target occupancy, targeting or carrier command lock is inconsistent")
	var queued_ids: Array[String] = []
	for row in Combat.timeline(state, 12):
		queued_ids.append(str(row.get("unitId", "")))
	if "wisp" in queued_ids:
		errors.append("held target remained in the visible/acting timeline")

	var throw_state := state.duplicate(true)
	_force_turn(throw_state, "mira")
	var throw_cells := Combat.valid_target_cells(throw_state, Combat.HELD_THROW_COMMAND)
	if throw_cells.is_empty():
		errors.append("held throw exposed no legal landing cells")
	else:
		var throw_cell: Vector2i = throw_cells[0]
		var delayed_throw := Combat.preview(
			throw_state, Combat.HELD_THROW_COMMAND, "", Combat.INVALID_CELL, throw_cell
		)
		var thrown := Combat.commit(throw_state, delayed_throw)
		var thrown_target := Combat.unit_definition(thrown, "wisp")
		var landed_or_defeated: bool = (
			(
				int(thrown_target.get("hp", 0)) > 0
				and thrown_target.get("cell", Combat.INVALID_CELL) == throw_cell
			)
			or (int(thrown_target.get("hp", 0)) <= 0 and not thrown_target.has("cell"))
		)
		if (
			not bool(delayed_throw.get("ok", false))
			or not Combat.held_target_id(thrown, "mira").is_empty()
			or not landed_or_defeated
			or Combat.unit_definition(thrown, "mira").get("cell", Combat.INVALID_CELL) != Vector2i(2, 2)
		):
			errors.append("delayed held throw did not release onto the selected cell")

	_force_turn(state, "sena")
	var units := state.get("units", {}) as Dictionary
	var held_wisp := units.get("wisp", {}) as Dictionary
	held_wisp["statuses"] = {"wet": 2}
	held_wisp["zone"] = int((units.get("raider", {}) as Dictionary).get("zone", 1))
	units["wisp"] = held_wisp
	var chain_target := units.get("raider", {}) as Dictionary
	chain_target["statuses"] = {"wet": 2}
	units["raider"] = chain_target
	state["units"] = units
	_lock_hit_seed(state, "spark", "wisp")
	var chain := Combat.preview(state, "spark", "raider")
	if (chain.get("damage", {}) as Dictionary).has("wisp") or (chain.get("setStatuses", {}) as Dictionary).has("wisp"):
		errors.append("ordinary AOE/status effects reached a held target")

	_force_turn(state, "mira")
	var guard := Combat.preview(state, Combat.HELD_GUARD_COMMAND, "mira")
	state = Combat.commit(state, guard)
	if Combat.held_target_id(state, "mira") != "wisp":
		errors.append("hold-and-defend released its target")
	_force_turn(state, "mira")
	var lower := Combat.preview(state, Combat.HELD_LOWER_COMMAND, "mira")
	var lowered := Combat.commit(state, lower)
	if not Combat.held_target_id(lowered, "mira").is_empty() or not Combat.unit_definition(lowered, "wisp").has("cell"):
		errors.append("lower command did not deterministically free the held target")

	var stale_state := state.duplicate(true)
	var stale_lower := Combat.preview(stale_state, Combat.HELD_LOWER_COMMAND, "mira")
	stale_state["holds"] = {}
	if Combat.commit(stale_state, stale_lower) != stale_state:
		errors.append("same-turn stale hold preview still applied after the snapshot changed")

	_force_turn(state, "raider")
	_set_unit_value(state, "mira", "hp", 1)
	_set_cell(state, "raider", Vector2i(2, 1))
	_lock_hit_seed(state, "enemy_strike", "mira")
	var lethal := Combat.preview(state, "enemy_strike", "mira")
	var released := Combat.commit(state, lethal)
	if (
		int(Combat.unit_definition(released, "mira").get("hp", 1)) > 0
		or not Combat.held_target_id(released, "mira").is_empty()
		or not Combat.unit_definition(released, "wisp").has("cell")
	):
		errors.append("carrier death did not deterministically release the held target")


func _test_held_ai(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["warden", "protagonist"]))
	_set_cell(state, "warden", Vector2i(4, 2))
	_set_cell(state, "protagonist", Vector2i(3, 2))
	_force_turn(state, "warden")
	state["holds"] = {"warden": "protagonist"}
	var units := state.get("units", {}) as Dictionary
	var held := units.get("protagonist", {}) as Dictionary
	held.erase("cell")
	units["protagonist"] = held
	state["units"] = units
	var command := Grid.enemy_command(state)
	if (
		not bool(command.get("ok", false))
		or str(command.get("actionId", "")) not in [
			Combat.HELD_THROW_COMMAND, Combat.HELD_LOWER_COMMAND, Combat.HELD_GUARD_COMMAND,
		]
		or (command.get("moves", {}) as Dictionary).get("warden", Vector2i(4, 2)) != Vector2i(4, 2)
	):
		errors.append("AI carrier bypassed shared synthetic commands or moved while holding")


func _test_movement_only_ai(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["warden", "protagonist"]))
	_force_turn(state, "warden")
	_set_unit_value(state, "warden", "actions", [])
	var origin: Vector2i = Combat.unit_definition(state, "warden").get("cell", Combat.INVALID_CELL)
	var command := Grid.enemy_command(state)
	var destination: Vector2i = (command.get("moves", {}) as Dictionary).get(
		"warden", origin
	)
	if (
		not bool(command.get("ok", false))
		or not bool(command.get("movementOnly", false))
		or destination == origin
	):
		errors.append("movement-only AI pursuit does not satisfy the canonical result contract")
		return
	var committed := Combat.commit(state, command)
	if (
		int(committed.get("turn", 0)) != int(state.get("turn", 0)) + 1
		or Combat.unit_definition(committed, "warden").get("cell", origin) != destination
	):
		errors.append("movement-only AI pursuit was rejected and left the enemy turn stuck")


func _test_enemy_route_around_wall(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["warden", "protagonist"]))
	_force_turn(state, "warden")
	_set_unit_value(state, "warden", "actions", [])
	_set_unit_value(state, "warden", "moveRange", 1)
	_set_cell(state, "warden", Vector2i(2, 2))
	_set_cell(state, "protagonist", Vector2i(4, 2))
	state.grid.cells[Grid.cell_key(Vector2i(3, 0))].blocked = false
	var blocked := {}
	for y in range(1, int(state.grid.height)): blocked[Vector2i(3, y)] = true
	state["fieldGeometry"] = {"blocked": blocked}
	var command := Grid.enemy_command(state, true)
	if not command.get("movementOnly", false) or command.get("aiDecision", {}).get("reason") != "pursuit" or command.get("moves", {}).get("warden") != Vector2i(2, 1):
		errors.append("enemy did not begin detour: " + str(command.get("moves", {})) + str(command.get("aiDecision", {})))
	blocked[Vector2i(3, 0)] = true
	command = Grid.enemy_command(state, true)
	if command.get("aiDecision", {}).get("reason") != "wait" or not command.get("moves", {}).is_empty():
		errors.append("unreachable target did not produce a clean wait")
	var after := Combat.commit(state, command)
	if int(after.turn) != int(state.turn) + 1 or Combat.current_unit_id(after) == "warden":
		errors.append("waiting enemy did not advance the turn")


func _test_enemy_surface_preference(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["wisp", "mira"]))
	_force_turn(state, "wisp")
	_set_unit_value(state, "wisp", "actions", ["enemy_strike", "chill"])
	_set_unit_value(state, "wisp", "mp", 20)
	_set_unit_value(state, "wisp", "moveRange", 0)
	_set_cell(state, "wisp", Vector2i(3, 2))
	_set_cell(state, "mira", Vector2i(3, 3))
	var cells: Dictionary = state.grid.cells
	var wet_cell := Vector2i(4, 2)
	cells[Grid.cell_key(wet_cell)].tags = ["wet"]
	var before := state.duplicate(true)
	var command := Grid.enemy_command(state, true)
	var trace: Dictionary = command.get("aiDecision", {})
	var alternatives: Array = trace.get("alternatives", [])
	if command.get("actionId") != "freeze_surface" or alternatives.is_empty() or not alternatives[0].reactionPreferred:
		errors.append("elemental profile ignored a valid surface reaction: " + str(alternatives))
	if state != before or Grid.enemy_command(state, true) != command:
		errors.append("enemy explanation changed state or was not deterministic")
	for candidate: Dictionary in alternatives:
		if candidate.has("hitRoll") or candidate.has("damage") or candidate.has("resolved"):
			errors.append("enemy explanation exposes hidden action results")


func _lake_tactics_state() -> Dictionary:
	var encounter := preload("res://content/combat/encounters/lake_tactics.tres")
	assert(encounter.validation_errors().is_empty(), str(encounter.validation_errors()))
	return encounter.initial_state()


func _test_lake_marksman(errors: Array[String]) -> void:
	var state := _lake_tactics_state()
	_keep_alive(state, PackedStringArray(["lake_marksman", "mira"]))
	_force_turn(state, "lake_marksman")
	_set_cell(state, "lake_marksman", Vector2i(5, 1))
	_set_cell(state, "mira", Vector2i(2, 1))
	var command := Grid.enemy_command(state, true)
	var destination: Vector2i = command.get("moves", {}).get("lake_marksman", Combat.INVALID_CELL)
	if not command.get("ok", false) or command.get("actionId") != "raider_shot" or destination == Combat.INVALID_CELL 		or not Terrain.has_line_of_sight(state, destination, Vector2i(2, 1)):
		errors.append("marksman did not move to a legal firing line: " + str(command.get("summary", "")))
	_set_cell(state, "mira", Vector2i(5, 2))
	command = Grid.enemy_command(state, true)
	destination = command.get("moves", {}).get("lake_marksman", Vector2i(5, 1))
	if command.get("actionId") != "raider_shot" or destination.distance_to(Vector2i(5, 2)) < 2.0:
		errors.append("marksman did not create distance before shooting: " + str(command.get("summary", "")))
	if int(Combat.commit(state, command).turn) != int(state.turn) + 1:
		errors.append("marksman shot did not commit")


func _test_lake_storm_wisp(errors: Array[String]) -> void:
	var state := _lake_tactics_state()
	_keep_alive(state, PackedStringArray(["lake_storm_wisp", "lake_marksman", "mira", "protagonist"]))
	_force_turn(state, "lake_storm_wisp")
	_set_unit_value(state, "lake_storm_wisp", "moveRange", 0)
	_set_cell(state, "lake_storm_wisp", Vector2i(5, 3))
	_set_cell(state, "mira", Vector2i(4, 3))
	_set_cell(state, "protagonist", Vector2i(4, 2))
	_set_cell(state, "lake_marksman", Vector2i(5, 1))
	var safe := Grid.enemy_command(state, true)
	if safe.get("actionId") != "spark" or not safe.get("aiDecision", {}).get("alternatives", [{}])[0].get("reactionPreferred", false):
		errors.append("storm wisp did not take a safe chain: " + str(safe.get("summary", "")))
	_set_cell(state, "lake_marksman", Vector2i(3, 3))
	var risk := Grid.enemy_command(state, true)
	if risk.get("actionId") == "spark" or not risk.get("ok", false):
		errors.append("storm wisp chose a chain through its ally: " + str(risk.get("summary", "")))
	_set_cell(state, "lake_marksman", Vector2i(5, 1))
	_set_cell(state, "lake_storm_wisp", Vector2i(3, 3))
	var self_risk := Grid.enemy_command(state)
	if self_risk.get("actionId") == "spark":
		errors.append("storm wisp ignored itself in the chain")


func _test_lake_enemy_coordination(errors: Array[String]) -> void:
	var state := _lake_tactics_state()
	_keep_alive(state, PackedStringArray(["lake_marksman", "lake_storm_wisp", "mira", "protagonist"]))
	_force_turn(state, "lake_marksman")
	_set_cell(state, "lake_marksman", Vector2i(3, 3))
	_set_unit_value(state, "lake_marksman", "moveRange", 1)
	_set_cell(state, "lake_storm_wisp", Vector2i(5, 3))
	_set_cell(state, "mira", Vector2i(4, 3))
	_set_cell(state, "protagonist", Vector2i(4, 2))
	var paired := Grid.enemy_command(state, true)
	var decision: Dictionary = paired.get("aiDecision", {})
	var paired_cell: Vector2i = paired.get("moves", {}).get("lake_marksman", Vector2i(3, 3))
	if paired.get("actionId") != "raider_shot" or not decision.get("allyChainAvailable", false) \
		or "wet" in Terrain.cell_definition(state, paired_cell).get("tags", []):
		errors.append("marksman did not clear the open chain: " + str(decision))
	if paired != Grid.enemy_command(state, true):
		errors.append("coordination changed with the same battle state")
	var spent := state.duplicate(true)
	_set_unit_value(spent, "lake_storm_wisp", "mp", 0)
	var unpaired := Grid.enemy_command(spent, true)
	var unpaired_cell: Vector2i = unpaired.get("moves", {}).get("lake_marksman", Vector2i(3, 3))
	if unpaired.get("actionId") != "raider_shot" or unpaired.get("aiDecision", {}).get("allyChainAvailable", true) \
		or "wet" not in Terrain.cell_definition(state, unpaired_cell).get("tags", []):
		errors.append("marksman should use its ordinary shot selection when the wisp has no MP: " + str(unpaired.get("aiDecision", {})))
	var following := Combat.commit(state, paired)
	_force_turn(following, "lake_storm_wisp")
	var spark := Grid.enemy_command(following, true)
	if spark.get("actionId") != "spark" or not spark.get("aiDecision", {}).get("alternatives", [{}])[0].get("reactionPreferred", false):
		errors.append("wisp could not use the opening created by the marksman")


func _test_announced_charge(errors: Array[String]) -> void:
	var encounter := preload("res://content/combat/encounters/workshop_lakeside_boar.tres")
	var state := encounter.initial_state({}, 1, ["mira"])
	_force_turn(state, "shore_boar")
	_set_cell(state, "shore_boar", Vector2i(4, 2))
	_set_cell(state, "mira", Vector2i(1, 2))
	var warning := Grid.enemy_command(state)
	if not warning.has("prepareCharge") or not warning.damage.is_empty() or not warning.moves.is_empty():
		errors.append("charge warning is missing or attacks before its response turn")
		return
	var prepared := Combat.commit(state, warning)
	var line := {Vector2i(3, 2): true, Vector2i(2, 2): true, Vector2i(1, 2): true}
	if Combat.current_unit_id(prepared) != "mira" or Combat.charge_cells(prepared) != line:
		errors.append("charge did not preserve the marked line and hero response")
	var stationary := prepared.duplicate(true)
	_force_turn(stationary, "shore_boar")
	for seed in range(1, 20):
		stationary.rngSeed = seed
		if Grid.enemy_command(stationary).damage.has("mira"): break
	var strike := Grid.enemy_command(stationary)
	var struck := Combat.commit(stationary, strike)
	if not strike.get("releaseCharge", false) or struck.units.mira.hp >= stationary.units.mira.hp 		or struck.units.shore_boar.cell != Vector2i(2, 2) or not Combat.charge_cells(struck).is_empty():
		errors.append("charge did not hit the hero on the fixed line, stop before them and clear the warning")
	var moved := Grid.command_preview(prepared, "defend", "mira", Vector2i(1, 1))
	var dodged := Combat.commit(prepared, moved)
	var miss := Grid.enemy_command(dodged)
	var after := Combat.commit(dodged, miss)
	if not miss.get("releaseCharge", false) or not miss.damage.is_empty() 		or after.units.shore_boar.cell != Vector2i(1, 2) or not Combat.charge_cells(after).is_empty():
		errors.append("charge retargeted or failed to run along the announced line after a dodge")
	var blocked := stationary.duplicate(true)
	blocked["fieldGeometry"] = {"blocked": {Vector2i(3, 2): true}}
	var stopped := Grid.enemy_command(blocked)
	if not stopped.get("releaseCharge", false) or not stopped.damage.is_empty() or not stopped.moves.is_empty():
		errors.append("charge passed a newly placed obstacle")
	var interrupt := Grid.command_preview(prepared, "defend", "mira", Vector2i(1, 2))
	interrupt.moves["shore_boar"] = Vector2i(4, 3)
	var interrupted := Combat.commit(prepared, interrupt)
	if not Combat.charge_cells(interrupted).is_empty():
		errors.append("forced movement did not cancel the announced charge")
	var freeze := Grid.command_preview(prepared, "defend", "mira", Vector2i(1, 2))
	freeze.setStatuses["shore_boar"] = {"frozen": 2}
	if not Combat.charge_cells(Combat.commit(prepared, freeze)).is_empty():
		errors.append("freezing the boar did not cancel charge preparation")
	if not Combat.charge_cells(encounter.initial_state({}, 1, ["mira"])).is_empty():
		errors.append("a new attempt inherited the previous charge")


func _test_beetle_shove(errors: Array[String]) -> void:
	var encounter := preload("res://content/combat/encounters/lake_beetle_pass.tres")
	if not encounter.validation_errors().is_empty():
		errors.append("beetle encounter failed validation: " + str(encounter.validation_errors()))
		return
	var state := encounter.initial_state({}, 1, ["mira"])
	_force_turn(state, "lake_armored_beetle")
	_set_cell(state, "mira", Vector2i(2, 2))
	var warning := Grid.enemy_command(state)
	if not warning.has("prepareCharge"):
		errors.append("beetle did not mark its line")
		return
	var prepared := Combat.commit(state, warning)
	_force_turn(prepared, "lake_armored_beetle")
	for seed in range(1, 100):
		prepared.rngSeed = seed
		if Grid.enemy_command(prepared).get("damage", {}).has("mira"):
			break
	var clear := Grid.enemy_command(prepared)
	if clear.get("moves", {}).get("mira") != Vector2i(1, 2):
		errors.append("beetle did not apply the authored push effect")
	var blocked := prepared.duplicate(true)
	blocked["fieldGeometry"] = {"blocked": {Vector2i(1, 2): true}}
	var stopped := Grid.enemy_command(blocked)
	if not stopped.get("damage", {}).has("mira") or stopped.get("moves", {}).has("mira"):
		errors.append("beetle hit either failed or pushed the hero into a blocker")
	var braced := prepared.duplicate(true)
	_set_unit_value(braced, "mira", "pushResistance", 2)
	var resisted := Grid.enemy_command(braced)
	if not resisted.get("damage", {}).has("mira") or resisted.get("moves", {}).has("mira"):
		errors.append("beetle shove ignored the target's push resistance")
	var firing := prepared.duplicate(true)
	_force_turn(firing, "lake_marksman")
	_set_cell(firing, "lake_marksman", Vector2i(4, 2))
	_set_cell(firing, "mira", Vector2i(4, 1))
	var paired := Grid.enemy_command(firing, true)
	var lane := Combat.charge_cells(firing)
	firing.erase("charges")
	var ordinary := Grid.enemy_command(firing, true)
	var ordinary_cell: Vector2i = ordinary.get("moves", {}).get("lake_marksman", Vector2i(4, 2))
	var paired_cell: Vector2i = paired.get("moves", {}).get("lake_marksman", Vector2i(4, 2))
	if paired.get("actionId") != "raider_shot" or ordinary.get("actionId") != "raider_shot" \
		or lane.has(paired_cell) or not lane.has(ordinary_cell):
		errors.append("announced ally charge did not change the marksman's firing position")
	var second := encounter.initial_state({}, 1, ["mira"])
	if not Combat.charge_cells(second).is_empty():
		errors.append("beetle warning persisted into a fresh encounter")


func _test_fox_hunt(errors: Array[String]) -> void:
	var encounter := preload("res://content/combat/encounters/lake_fox_copse.tres")
	if not encounter.validation_errors().is_empty():
		errors.append("fox encounter failed validation: " + str(encounter.validation_errors()))
		return
	var state := encounter.initial_state({}, 1, ["mira", "orik", "protagonist"])
	_force_turn(state, "lake_forest_fox")
	_set_cell(state, "lake_forest_fox", Vector2i(5, 2))
	_set_cell(state, "mira", Vector2i(1, 2))
	_set_cell(state, "orik", Vector2i(1, 5))
	_set_cell(state, "protagonist", Vector2i(2, 5))
	var approach := Grid.enemy_command(state)
	var route: Array = approach.get("movementPath", [])
	if approach.get("targetId") != "mira" or route.size() < 2 or Vector2i(3, 2) in route:
		errors.append("fox failed to start a detour toward the isolated hero: " + str(approach.get("summary", "")))

	_set_cell(state, "lake_forest_fox", Vector2i(5, 3))
	_set_cell(state, "mira", Vector2i(2, 3))
	_set_cell(state, "orik", Vector2i(5, 5))
	_set_cell(state, "protagonist", Vector2i(6, 5))
	_set_unit_value(state, "mira", "nextAt", 120.0)
	var warning := Grid.enemy_command(state)
	var intent: Dictionary = warning.get("prepareCharge", {})
	if intent.get("responseUnitId") != "mira" or not intent.get("cells", []).has(Vector2i(2, 3)):
		errors.append("fox took the closer grouped hero instead of the isolated hero")
	var prepared := Combat.commit(state, warning)
	if float(prepared.units.lake_forest_fox.nextAt) <= float(prepared.units.mira.nextAt):
		errors.append("fox did not leave the marked hero a response turn")
	var regrouped := state.duplicate(true)
	_set_cell(regrouped, "protagonist", Vector2i(2, 4))
	if Grid.enemy_command(regrouped).get("prepareCharge", {}).get("responseUnitId") != "orik":
		errors.append("fox did not update its target after the heroes regrouped")
	if not Combat.charge_cells(encounter.initial_state({}, 1, ["mira"])).is_empty():
		errors.append("fox's previous warning leaked into a fresh attempt")


func _test_passage_switch(errors: Array[String]) -> void:
	var encounter := preload("res://content/combat/encounters/lake_beaver_dam.tres")
	if not encounter.validation_errors().is_empty():
		errors.append("passage encounter validation failed: " + str(encounter.validation_errors()))
		return
	var beaver := "lake_bank_beaver"
	var initial := encounter.initial_state({}, 1, ["mira", "protagonist"])
	var north := Vector2i(3, 1)
	var south := Vector2i(3, 4)
	initial.passageRule.candidates.clear()
	initial.passageRule.closeCell = north
	initial.passageRule.openCell = south
	_force_turn(initial, beaver)
	var prepare := Grid.enemy_command(initial)
	if prepare.get("prepareCharge", {}).get("openCell") != south or not prepare.get("cellChanges", {}).is_empty():
		errors.append("passage preparation missing or changed blockers prematurely")
		return
	var pending := Combat.commit(initial, prepare)
	if Combat.current_unit_id(pending) == beaver:
		errors.append("passage warning did not leave a hero response")
	_force_turn(pending, beaver)
	var release := Grid.enemy_command(pending)
	var result := Combat.commit(pending, release)
	if release.get("cellChanges", {}).size() != 2 or not Grid.is_blocked(result, north) or Grid.is_blocked(result, south):
		errors.append("passage switch did not atomically swap the two blockers")
	_force_turn(result, beaver)
	if Grid.enemy_command(result).has("prepareCharge"):
		errors.append("beaver attempted a second completed switch")
	var occupied := pending.duplicate(true)
	_set_cell(occupied, "mira", north)
	var canceled := Grid.enemy_command(occupied)
	if not canceled.get("releaseCharge", false) or not canceled.get("cellChanges", {}).is_empty():
		errors.append("occupied cell failed to prevent both parts of the passage switch")
	var physically_blocked := pending.duplicate(true)
	physically_blocked["fieldGeometry"] = {"blocked": {south: true}}
	if not Grid.enemy_command(physically_blocked).get("cellChanges", {}).is_empty():
		errors.append("passage switch tried to remove immutable world geometry")
	var retry := encounter.initial_state({}, 1, ["mira"])
	if retry.has("passageSwitched") or not Combat.charge_cells(retry).is_empty() \
		or Grid.is_blocked(retry, north) or not Grid.is_blocked(retry, south):
		errors.append("new beaver attempt did not restore the original passages")


func _test_tactical_passage_choice(errors: Array[String]) -> void:
	var encounter := preload("res://content/combat/encounters/lake_beaver_dam.tres")
	var beaver := "lake_bank_beaver"
	var fox := "lake_forest_fox"
	var state := encounter.initial_state({}, 1, ["mira", "protagonist"])
	_set_cell(state, "mira", Vector2i(2, 1))
	_set_cell(state, "protagonist", Vector2i(1, 1))
	_set_cell(state, fox, Vector2i(5, 1))
	_force_turn(state, beaver)
	var command := Grid.enemy_command(state, true)
	var first: Dictionary = command.get("passageChoice", {})
	if first.get("closeCell") != Vector2i(3, 1) or first.get("openCell") != Vector2i(3, 4):
		errors.append("tactical passage did not select a useful northern closure: " + str(first))
		return
	var allies_moved := state.duplicate(true)
	_set_cell(allies_moved, fox, Vector2i(5, 2))
	var second: Dictionary = Grid.enemy_command(allies_moved, true).get("passageChoice", {})
	if second.get("closeCell") != Vector2i(3, 3) or second.get("allyGain") != 0:
		errors.append("moving only the ally did not change the chosen closure")
	var heroes_moved := state.duplicate(true)
	_set_cell(heroes_moved, "mira", Vector2i(2, 4))
	_set_cell(heroes_moved, "protagonist", Vector2i(1, 4))
	if Grid.enemy_command(heroes_moved).has("prepareCharge"):
		errors.append("controller announced a swap that does not improve routes")
	var different_opening := allies_moved.duplicate(true)
	_set_cell(different_opening, "mira", Vector2i(2, 2))
	_set_cell(different_opening, "protagonist", Vector2i(1, 2))
	_set_cell(different_opening, fox, Vector2i(5, 4))
	var third: Dictionary = Grid.enemy_command(different_opening, true).get("passageChoice", {})
	if third.get("openCell") != Vector2i(3, 2):
		errors.append("changing the formation did not change the chosen opening")

	var announced := Combat.commit(state, command)
	_set_cell(announced, fox, Vector2i(5, 2))
	_force_turn(announced, beaver)
	var release := Grid.enemy_command(announced)
	var after := Combat.commit(announced, release)
	if not Grid.is_blocked(after, first.closeCell) or Grid.is_blocked(after, first.openCell):
		errors.append("controller retargeted a previously announced passage pair")

	var blocked := announced.duplicate(true)
	_set_cell(blocked, "mira", first.closeCell)
	var denied := Grid.enemy_command(blocked)
	if not denied.get("releaseCharge", false) or not denied.get("cellChanges", {}).is_empty():
		errors.append("occupying the announced cell did not cancel both passage changes")


func _test_grid_conduction(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_set_cell(state, "sena", Vector2i(3, 1))
	_set_cell(state, "wisp", Vector2i(4, 1))
	_set_cell(state, "raider", Vector2i(4, 2))
	_force_turn(state, "sena")
	var preview := Combat.preview(state, "spark", "wisp")
	var damage: Dictionary = preview.get("damage", {})
	if str(preview.get("reaction", "")) != "Проводящая цепь":
		errors.append("grid wet panels did not trigger conduction")
	if not damage.has("wisp") or not damage.has("raider") or damage.has("warden"):
		errors.append("conduction did not follow the connected wet panel group")


func _test_focus_and_push(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_set_cell(state, "protagonist", Vector2i(3, 3))
	_set_cell(state, "raider", Vector2i(4, 3))
	_force_turn(state, "protagonist")
	var units: Dictionary = state.get("units", {})
	var raider: Dictionary = units.get("raider", {})
	raider["statuses"] = {"frozen": 1}
	units["raider"] = raider
	state["units"] = units
	var no_focus := state.duplicate(true)
	var no_focus_grid: Dictionary = no_focus.get("grid", {})
	no_focus_grid["focus"] = {}
	no_focus["grid"] = no_focus_grid
	_lock_hit_seed(state, "kindle", "raider")
	no_focus["rngSeed"] = state.get("rngSeed", 1)
	var preview := Combat.preview(state, "kindle", "raider")
	var without_bonus := Combat.preview(no_focus, "kindle", "raider")
	if (
		int((preview.get("damage", {}) as Dictionary).get("raider", 0))
		<= int((without_bonus.get("damage", {}) as Dictionary).get("raider", 0))
	):
		errors.append("ember focus did not add +2 before Steam Break bonus")
	if (preview.get("moves", {}) as Dictionary).get("raider") != Vector2i(5, 3):
		errors.append("grid Steam Break did not push along the attacker-target axis")
	if not str(preview.get("summary", "")).contains("Жар-фокус"):
		errors.append("field rule bonus is absent from consequence preview")


func _test_height_rules(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_set_elevation(state, Vector2i(0, 0), 2)
	_set_elevation(state, Vector2i(1, 0), 0)
	_set_elevation(state, Vector2i(2, 0), 0)
	_set_elevation(state, Vector2i(4, 1), 1)
	_set_cell(state, "mira", Vector2i(1, 1))
	var units: Dictionary = state.get("units", {})
	var mira: Dictionary = units.get("mira", {})
	mira["jumpHeight"] = 1
	units["mira"] = mira
	state["units"] = units
	var reachable := Grid.reachable_cells(state, "mira")
	if Vector2i(4, 1) not in reachable:
		errors.append("movement could not climb the one-level terrace")
	if Vector2i(0, 0) in reachable:
		errors.append("Jump 1 climbed a two-level cliff in one step")
	mira["jumpHeight"] = 2
	units["mira"] = mira
	state["units"] = units
	if Vector2i(0, 0) not in Grid.reachable_cells(state, "mira"):
		errors.append("Jump 2 did not unlock the two-level cliff")
	if Terrain.elevation(state, Vector2i(4, 1)) != 1 or Terrain.elevation(state, Vector2i(0, 0)) != 2:
		errors.append("semantic elevation fixture is absent from grid cells")
	_set_cell(state, "mira", Vector2i(2, 0))
	_set_cell(state, "wisp", Vector2i(1, 0))
	_force_turn(state, "mira")
	var push := Combat.preview(state, "gust", "wisp")
	if (push.get("moves", {}) as Dictionary).has("wisp"):
		errors.append("forced movement ignored the shared two-level cliff rule")


func _test_field_mutation(errors: Array[String]) -> void:
	var state := Grid.field_mutation_state()
	# The authored 9x7 E3 deployments intentionally begin outside immediate
	# spell range. Position the actors for this pure resolver gate; movement/UI
	# legality is covered separately by Combat Lab.
	_set_cell(state, "orik", Vector2i(3, 2))
	_set_cell(state, "warden", Vector2i(5, 2))
	_force_turn(state, "orik")
	_lock_hit_seed(state, "chill", "warden")
	var original := state.duplicate(true)
	var freeze := Combat.preview(state, "chill", "warden")
	var frozen_changes: Dictionary = freeze.get("cellChanges", {})
	if state != original:
		errors.append("field mutation preview changed its source snapshot")
	var wet_count := 0
	for definition in (state.get("grid", {}) as Dictionary).get("cells", {}).values():
		if "wet" in (definition as Dictionary).get("tags", []):
			wet_count += 1
	if frozen_changes.size() != wet_count:
		errors.append("cold did not preview every panel in the linked wet group")
	if not str(freeze.get("summary", "")).contains("Frozen"):
		errors.append("field mutation is absent from the consequence preview")
	state = Combat.commit(state, freeze)
	var frozen_cell := Grid.cell_definition(state, Vector2i(3, 2))
	if "frozen" not in frozen_cell.get("tags", []) or "wet" in frozen_cell.get("tags", []):
		errors.append("confirm did not atomically replace Wet with Frozen")
	_force_turn(state, "protagonist")
	_set_cell(state, "protagonist", Vector2i(3, 3))
	_lock_hit_seed(state, "kindle", "warden")
	var thaw := Combat.preview(state, "kindle", "warden")
	if not str(thaw.get("summary", "")).contains("Wet"):
		errors.append("fire did not preview thawing the linked Frozen panels")
	state = Combat.commit(state, thaw)
	var thawed_cell := Grid.cell_definition(state, Vector2i(3, 2))
	if "wet" not in thawed_cell.get("tags", []) or "frozen" in thawed_cell.get("tags", []):
		errors.append("thaw commit did not restore the linked panels to Wet")


func _set_cell(state: Dictionary, unit_id: String, cell: Vector2i) -> void:
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	unit["cell"] = cell
	units[unit_id] = unit
	state["units"] = units


func _set_unit_value(state: Dictionary, unit_id: String, key: String, value: Variant) -> void:
	var units: Dictionary = state.get("units", {})
	var unit: Dictionary = units.get(unit_id, {})
	unit[key] = value
	units[unit_id] = unit
	state["units"] = units


func _keep_alive(state: Dictionary, unit_ids: PackedStringArray) -> void:
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit_id := str(raw_id)
		var unit: Dictionary = units[raw_id]
		if unit_id not in unit_ids:
			unit["hp"] = 0
		units[raw_id] = unit
	state["units"] = units


func _set_elevation(state: Dictionary, cell: Vector2i, elevation: int) -> void:
	var grid: Dictionary = state.get("grid", {})
	var cells: Dictionary = grid.get("cells", {})
	var definition: Dictionary = cells.get(Grid.cell_key(cell), {})
	definition["elevation"] = elevation
	cells[Grid.cell_key(cell)] = definition
	grid["cells"] = cells
	state["grid"] = grid


func _force_turn(state: Dictionary, active_id: String) -> void:
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit: Dictionary = units[raw_id]
		unit["nextAt"] = 0.0 if str(raw_id) == active_id else 100.0
		units[raw_id] = unit
	state["units"] = units


func _lock_hit_seed(
	state: Dictionary,
	action_id: String,
	target_id: String,
	secondary_cell: Vector2i = Combat.INVALID_CELL,
) -> void:
	for seed in range(1, 1000):
		state["rngSeed"] = seed
		if bool(Combat.preview(state, action_id, target_id, secondary_cell).get("hit", false)):
			return
