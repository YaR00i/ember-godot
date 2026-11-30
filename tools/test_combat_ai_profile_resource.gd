extends SceneTree
## D2.2f gate: authored profiles rank legal resolver previews and Unit Inspector
## assigns the reusable policy with Undo/Redo.

const ProfileCatalog := preload("res://scripts/prototypes/ember_combat_ai_profile_catalog.gd")
const UnitCatalog := preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const ProfilePanel := preload("res://addons/ember_import/ember_combat_ai_profile_inspector_panel.gd")
const UnitPanel := preload("res://addons/ember_import/ember_combat_unit_inspector_panel.gd")


func _init() -> void:
	quit(_run())


func _run() -> int:
	var errors: Array[String] = []
	_test_catalog(errors)
	_test_target_and_reaction_priority(errors)
	_test_low_hp_defense(errors)
	_test_grid_positioning(errors)
	_test_tactical_roles(errors)
	_test_defender_barrier(errors)
	_test_inspector_and_assignment(errors)
	if not errors.is_empty():
		printerr("FAIL combat AI profile Resource")
		for error in errors:
			printerr(" - ", error)
		return 1
	print("PASS combat AI profile Resource")
	print("  reusable profiles rank only valid shared-resolver previews")
	print("  target, reaction, positioning and low-HP behavior remain deterministic")
	print("  profile Inspector and enemy assignment support Undo/Redo")
	return 0


func _test_catalog(errors: Array[String]) -> void:
	var ids := ProfileCatalog.ids()
	for required in ["guardian", "opportunist", "relentless", "lake_marksman", "forest_hunter"]:
		if required not in ids: errors.append("AI profile missing from catalog: " + required)
	for profile in ProfileCatalog.resources():
		var validation := profile.validation_errors()
		if not validation.is_empty():
			errors.append("AI profile %s is invalid: %s" % [profile.profile_id, " | ".join(validation)])
	var source := ProfileCatalog.resource("lake_marksman")
	var path := "user://combat_ai_profile_roundtrip.tres"
	if source == null or not source.to_definition().get("avoidAllyChains", false) or ResourceSaver.save(source, path) != OK:
		errors.append("AI profile Resource could not be saved")
	else:
		var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as EmberCombatAiProfileResource
		if reopened == null or reopened.content_signature() != source.content_signature():
			errors.append("AI profile Resource changed after save/reopen")
	var hunter := ProfileCatalog.resource("forest_hunter")
	if hunter == null or hunter.target_priority_id() != "isolated" or ResourceSaver.save(hunter, path) != OK:
		errors.append("isolated target priority could not be saved")
	else:
		var reopened_hunter := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as EmberCombatAiProfileResource
		if reopened_hunter == null or reopened_hunter.target_priority_id() != "isolated":
			errors.append("isolated target priority changed after save/reopen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_target_and_reaction_priority(errors: Array[String]) -> void:
	var state := Combat.initial_state()
	_force_turn(state, "wisp")
	_set_hp(state, "mira", 12)
	_set_hp(state, "orik", 2)
	_set_hp(state, "sena", 10)
	_lock_hit_seed(state, "enemy_strike", "orik")
	var command := Combat.enemy_command(state)
	if str(command.get("targetId", "")) != "orik":
		errors.append("lowest-HP target priority did not select Orik")
	var units: Dictionary = state.get("units", {})
	var wisp := (units.get("wisp", {}) as Dictionary).duplicate(true)
	wisp["actions"] = ["enemy_strike", "douse"]
	wisp["mp"] = 10
	units["wisp"] = wisp
	var mira := (units.get("mira", {}) as Dictionary).duplicate(true)
	mira["statuses"] = {"burning": 1}
	units["mira"] = mira
	state["units"] = units
	_lock_hit_seed(state, "douse", "mira")
	command = Combat.enemy_command(state)
	if str(command.get("actionId", "")) != "douse" or str(command.get("targetId", "")) != "mira":
		errors.append("reaction preference did not override ordinary card order")


func _test_low_hp_defense(errors: Array[String]) -> void:
	var state := Combat.initial_state()
	_force_turn(state, "warden")
	_set_hp(state, "warden", 8)
	var command := Combat.enemy_command(state)
	if (
		str(command.get("actionId", "")) != "defend"
		or str(command.get("targetId", "")) != "warden"
	):
		errors.append("guardian did not defend itself below the authored HP threshold")
	_set_hp(state, "warden", 24)
	command = Combat.enemy_command(state)
	if str(command.get("actionId", "")) != "enemy_strike":
		errors.append("guardian defended above its authored HP threshold")


func _test_grid_positioning(errors: Array[String]) -> void:
	var state := Grid.initial_state()
	_keep_alive(state, PackedStringArray(["mira", "wisp"]))
	_set_cell(state, "mira", Vector2i(2, 2))
	_set_cell(state, "wisp", Vector2i(5, 2))
	_force_turn(state, "wisp")
	var original := state.duplicate(true)
	var command := Grid.enemy_command(state)
	if state != original:
		errors.append("enemy grid positioning mutated the source snapshot")
	if (
		not bool(command.get("ok", false))
		or str(command.get("actionId", "")) != "enemy_strike"
		or str(command.get("targetId", "")) != "mira"
		or (command.get("moves", {}) as Dictionary).get("wisp") != Vector2i(3, 2)
	):
		errors.append("enemy did not stage the shortest legal move + melee action")
	var repeated := Grid.enemy_command(state)
	if repeated != command:
		errors.append("enemy grid positioning is not deterministic")
	var committed := Combat.commit(state, command)
	if (
		Combat.unit_definition(committed, "wisp").get("cell") != Vector2i(3, 2)
		or int(Combat.unit_definition(committed, "mira").get("hp", 0)) >= int(Combat.unit_definition(state, "mira").get("hp", 0))
	):
		errors.append("shared commit did not apply the compound enemy move + action")

	state = Grid.initial_state()
	_keep_alive(state, PackedStringArray(["mira", "wisp", "raider"]))
	_set_cell(state, "mira", Vector2i(1, 2))
	_set_cell(state, "wisp", Vector2i(5, 2))
	_set_cell(state, "raider", Vector2i(4, 2))
	_force_turn(state, "wisp")
	command = Grid.enemy_command(state)
	var destination: Variant = (command.get("moves", {}) as Dictionary).get("wisp")
	if (
		not bool(command.get("movementOnly", false))
		or destination == Vector2i(4, 2)
		or destination not in Grid.reachable_cells(state, "wisp")
	):
		errors.append("pursuit fallback ignored occupancy or shared reachability")
	if not str(command.get("summary", "")).contains("без атаки"):
		errors.append("movement-only enemy turn is not explained in the combat log")


func _test_tactical_roles(errors: Array[String]) -> void:
	var field := preload("res://content/combat/battlefields/lake_beetle_pass.tres")
	var state := Grid.initial_state(field)
	_keep_alive(state, PackedStringArray(["mira", "wisp", "raider"]))
	_set_cell(state, "mira", Vector2i(1, 2))
	_set_cell(state, "wisp", Vector2i(4, 3))
	_set_cell(state, "raider", Vector2i(5, 2))
	_force_turn(state, "wisp")
	state.units.wisp.aiProfileId = "reed_guard"
	state.units.wisp.moveRange = 1
	state.units.wisp.actions = ["enemy_strike", "defend"]
	var command := Grid.enemy_command(state, true)
	if command.get("moves", {}).get("wisp") != Vector2i(4, 2) or command.aiDecision.tacticalRole != "defender":
		errors.append("defender did not move into the open screen lane: " + str(command.get("summary", "")))
	if command != Grid.enemy_command(state, true):
		errors.append("defender choice changed on identical state")
	var committed := Combat.commit(state, command)
	if committed.units.wisp.cell != Vector2i(4, 2):
		errors.append("shared commit did not apply the defender's legal move")
	var blocked := state.duplicate(true)
	blocked.grid.cells["4:2"].blocked = true
	command = Grid.enemy_command(blocked, true)
	if command.get("moves", {}).get("wisp") == Vector2i(4, 2) or not command.get("ok", false):
		errors.append("defender did not adapt when its preferred cell was blocked")
	var flanked := state.duplicate(true)
	_set_cell(flanked, "mira", Vector2i(5, 4))
	command = Grid.enemy_command(flanked, true)
	if command.get("moves", {}).get("wisp") != Vector2i(5, 3):
		errors.append("defender did not turn toward the alternate approach: " + str(command.get("summary", "")))

	var pushed := committed.duplicate(true)
	_set_cell(pushed, "mira", Vector2i(4, 1))
	# Open the target cell for the same shove that the player previews.
	pushed.grid.cells["4:1"].blocked = false
	_force_turn(pushed, "mira")
	_lock_hit_seed(pushed, "gust", "wisp")
	var shove := Combat.preview(pushed, "gust", "wisp")
	if shove.get("moves", {}).get("wisp") != Vector2i(4, 3):
		errors.append("player could not displace the screening defender using the normal shove")
	else:
		var after_shove := Combat.commit(pushed, shove)
		if after_shove.units.wisp.cell != Vector2i(4, 3):
			errors.append("shove did not open the original lane on commit")

	var assault := state.duplicate(true)
	assault.units.wisp.aiProfileId = "shore_charge"
	assault.units.wisp.actions = ["enemy_strike"]
	assault.units.wisp.moveRange = 2
	command = Grid.enemy_command(assault)
	if not command.get("movementOnly", false) or command.get("moves", {}).get("wisp", Vector2i(4, 3)).distance_to(Vector2i(1, 2)) >= Vector2i(4, 3).distance_to(Vector2i(1, 2)):
		errors.append("assault did not close distance without its special attack")

	var flank := state.duplicate(true)
	_set_cell(flank, "mira", Vector2i(3, 2))
	_set_cell(flank, "raider", Vector2i(2, 2))
	flank.units.wisp.aiProfileId = "forest_hunter"
	flank.units.wisp.actions = ["enemy_strike"]
	flank.units.wisp.moveRange = 1
	command = Grid.enemy_command(flank, true)
	if command.get("moves", {}).get("wisp") != Vector2i(4, 2):
		errors.append("flanker did not choose the opposite side from its ally: " + str(command.get("summary", "")))

	var guard_profile := ProfileCatalog.resource("reed_guard")
	var path := "user://combat_ai_tactical_role.tres"
	if guard_profile == null or ResourceSaver.save(guard_profile, path) != OK:
		errors.append("tactical role Resource could not be saved")
	else:
		var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberCombatAiProfileResource
		if reopened == null or reopened.tactical_role_id() != "defender":
			errors.append("tactical role did not survive reopen")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_defender_barrier(errors: Array[String]) -> void:
	var field := preload("res://content/combat/battlefields/lake_beetle_pass.tres")
	var state := Grid.initial_state(field)
	_keep_alive(state, PackedStringArray(["mira", "wisp", "raider"]))
	_set_cell(state, "mira", Vector2i(2, 2))
	_set_cell(state, "wisp", Vector2i(5, 3))
	_set_cell(state, "raider", Vector2i(6, 2))
	_force_turn(state, "wisp")
	state.units.wisp.aiProfileId = "reed_guard"
	state.units.wisp.moveRange = 0
	state.units.wisp.actions = ["reed_barricade", "defend"]
	state.units.wisp.mp = 4
	state.units.wisp.maxMp = 4
	var barrier := Grid.enemy_command(state, true)
	if barrier.get("actionId") != "reed_barricade" or barrier.get("aiDecision", {}).get("alternatives", [{}])[0].get("barrierDetour", 0) <= 0:
		errors.append("defender did not place a useful authored barrier: " + str(barrier.get("summary", "")))
		return
	var cell: Vector2i = barrier.targetCell
	var placed := Combat.commit(state, barrier)
	if not Grid.is_blocked(placed, cell) or Grid.is_blocked(state, cell):
		errors.append("barrier did not commit through the existing cell patch preview")
	var no_mana := state.duplicate(true)
	no_mana.units.wisp.mp = 0
	if Grid.enemy_command(no_mana).get("actionId") == "reed_barricade":
		errors.append("defender used a barrier without MP")
	var no_cast := state.duplicate(true)
	no_cast.units.wisp.actions = ["defend"]
	if Grid.enemy_command(no_cast).get("actionId") == "reed_barricade":
		errors.append("defender used a barrier absent from its card")
	var adjacent := state.duplicate(true)
	_set_cell(adjacent, "mira", Vector2i(5, 2))
	if Grid.enemy_command(adjacent).get("actionId") == "reed_barricade":
		errors.append("defender built when a hero already reached the protected ally")
	var corridor := state.duplicate(true)
	for y in int(corridor.grid.height):
		if y == 2: continue
		for x in int(corridor.grid.width):
			var key := Grid.cell_key(Vector2i(x, y))
			if Vector2i(x, y) != corridor.units.wisp.cell:
				corridor.grid.cells[key].blocked = true
	if Grid.enemy_command(corridor).get("actionId") == "reed_barricade":
		errors.append("defender sealed the only route")
	_force_turn(placed, "mira")
	var cleared := Grid.approach_cell_command_preview(placed, "break_barrier", cell)
	if not cleared.get("ok", false):
		errors.append("player could not reach a neighboring cell to break the barrier")
	else:
		var after_break := Combat.commit(placed, cleared)
		if Grid.is_blocked(after_break, cell) or "breakable_barrier" in Grid.cell_definition(after_break, cell).get("tags", []):
			errors.append("breaking the barrier did not restore the grid cell")
	var static_wall := placed.duplicate(true)
	static_wall["fieldGeometry"] = {"blocked": {cell: true}}
	_force_turn(static_wall, "mira")
	if cell in Combat.eligible_target_cells(static_wall, "break_barrier"):
		errors.append("break command offered for a physical wall")


func _test_inspector_and_assignment(errors: Array[String]) -> void:
	var profile := ProfileCatalog.resource("opportunist")
	var profile_panel := ProfilePanel.new() as EmberCombatAiProfileInspectorPanel
	profile_panel.setup(profile)
	if (
		profile_panel.find_child("CombatAiProfileSwatch", true, false) == null
		or profile_panel.find_child("CombatAiProfileSummary", true, false) == null
		or profile_panel.find_child("CombatAiProfileValidation", true, false) == null
	):
		errors.append("AI profile Inspector lost visual summary or validation")
	var summary := profile_panel.find_child("CombatAiProfileSummary", true, false) as Label
	if summary == null or not summary.text.contains("Позиция:"):
		errors.append("AI profile Inspector does not explain authored positioning")
	profile_panel.free()
	var unit := UnitCatalog.resource("wisp")
	var history := UndoRedo.new()
	var unit_panel := UnitPanel.new() as EmberCombatUnitInspectorPanel
	unit_panel.setup(unit, null, history)
	if (
		unit_panel.find_child("CombatUnitAiProfileEditor", true, false) == null
		or unit_panel.find_child("CombatUnitAiProfilePicker", true, false) == null
	):
		errors.append("enemy Inspector has no visual AI profile assignment")
	var before := unit.ai_profile_id
	unit_panel.call("_commit_profile", "guardian")
	if unit.ai_profile_id != "guardian":
		errors.append("visual profile assignment did not change the enemy Resource")
	history.undo()
	if unit.ai_profile_id != before:
		errors.append("Undo did not restore the enemy AI profile")
	history.clear_history(false)
	history.free()
	unit_panel.free()


func _force_turn(state: Dictionary, active_id: String) -> void:
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit: Dictionary = units[raw_id]
		unit["nextAt"] = 0.0 if str(raw_id) == active_id else 100.0
		units[raw_id] = unit
	state["units"] = units


func _lock_hit_seed(state: Dictionary, action_id: String, target_id: String) -> void:
	for seed in range(1, 1000):
		state["rngSeed"] = seed
		if bool(Combat.preview(state, action_id, target_id).get("hit", false)):
			return


func _set_hp(state: Dictionary, unit_id: String, hp: int) -> void:
	var units: Dictionary = state.get("units", {})
	var unit := (units.get(unit_id, {}) as Dictionary).duplicate(true)
	unit["hp"] = hp
	units[unit_id] = unit
	state["units"] = units


func _set_cell(state: Dictionary, unit_id: String, cell: Vector2i) -> void:
	var units: Dictionary = state.get("units", {})
	var unit := (units.get(unit_id, {}) as Dictionary).duplicate(true)
	unit["cell"] = cell
	units[unit_id] = unit
	state["units"] = units


func _keep_alive(state: Dictionary, alive_ids: PackedStringArray) -> void:
	var units: Dictionary = state.get("units", {})
	for raw_id in units:
		var unit := (units.get(raw_id, {}) as Dictionary).duplicate(true)
		if str(raw_id) not in alive_ids:
			unit["hp"] = 0
		units[raw_id] = unit
	state["units"] = units
