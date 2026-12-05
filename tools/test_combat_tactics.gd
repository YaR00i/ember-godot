extends SceneTree
## Native data audit and resolver gates for the first tactical playtest.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Effects := preload("res://scripts/prototypes/ember_combat_effect_rules.gd")
const Terrain := preload("res://scripts/prototypes/ember_combat_terrain.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Units := preload("res://scripts/prototypes/ember_combat_unit_catalog.gd")
const Actions := preload("res://scripts/prototypes/ember_combat_action_catalog.gd")
var _errors: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_matrix()
	if "--matrix-only" not in OS.get_cmdline_user_args():
		_burning()
		_self_buff()
		_ai_observation()
		_published()
	for message in _errors:
		printerr("TACTICS FAIL ", message)
	if _errors.is_empty():
		print("TACTICS PASS ", "matrix only" if "--matrix-only" in OS.get_cmdline_user_args() else "published data, burn timing, dual sources, observation and AI")
	quit(0 if _errors.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)


func _matrix() -> void:
	for id in Combat.action_ids():
		var action := Combat.action_definition(id)
		var steps := PackedStringArray()
		for step: Dictionary in action.get("effects", []):
			steps.append("%s:%s" % [step.get("operation", ""), step.get("id", "")])
		var actor := {"str": 12, "mag": 8, "acc": 92}
		var row := {"id": id, "name": action.name, "channel": action.get("attackChannel", "legacy"),
			"element": action.element, "kind": action.get("damageKind", ""), "casting": action.get("requiresCasting", false),
			"scaling": action.get("scaling", "strength"), "impacts": Effects.impacts(action),
			"rules": action.get("effect", ""), "steps": steps, "mp": action.get("mpCost", 0), "damage": []}
		if int(action.get("power", 0)) > 0:
			for target in [{"def": 18, "res": 4}, {"def": 4, "res": 18}]:
				row.damage.append(Damage.scaled_action_damage(actor, target, action, int(action.power), false))
		print("TACTICS_CARD ", JSON.stringify(row))
	for level in [1, 5, 12, 20]:
		for id in ["protagonist", "mira"]:
			var stats := Party.derived_stats(id, {"level": level})
			var action := Combat.action_definition("kindle" if id == "protagonist" else "mira_water_shot")
			var target := {"def": stats.def, "res": stats.res, "eva": stats.eva, "resistances": {}}
			var outcomes: Array[int] = []
			for makeup in [{}, {"physical_defense_up": 2}, {"physical_defense_down": 2}]:
				target.statuses = makeup
				outcomes.append(Damage.scaled_action_damage(stats, target, action, int(action.power), false))
			var hit := Damage.hit_chance(stats, target, action)
			stats.statuses = {"blind": 2}
			print("TACTICS_LEVEL ", JSON.stringify({"level": level, "hero": id, "damage": outcomes, "hit": hit,
				"blind": Damage.hit_chance(stats, target, action), "def": target.def, "res": target.res}))


func _turn(state: Dictionary, actor: String) -> void:
	for unit: Dictionary in state.units.values():
		unit.nextAt = 100.0
	state.units[actor].nextAt = 0.0


func _burning() -> void:
	var state := Grid.initial_state()
	_turn(state, "mira")
	var mira: Dictionary = state.units.mira
	mira.hp = 15
	mira.statuses = {"burning": 2}
	mira.resistances.fire = 50
	state.grid.cells[Terrain.cell_key(mira.cell)].tags = ["burning_oil"]
	var wait := Combat.preview(state, "defend", "mira")
	var forecast := Combat.turn_end_preview(state, wait)
	var after := Combat.commit(state, wait)
	_check(forecast.get("damage") == 1 and forecast.get("surfaceDamage") == 1 and forecast.get("hp") == 13,
		"status and field flames each read resistance exactly once")
	_check(after.units.mira.hp == 13 and after.units.mira.statuses.get("burning") == 1
		and "Горение" in str(after.log.back()) and "Горящая поверхность" in str(after.log.back()), "both fire sources commit and have distinct names")
	_turn(after, "mira")
	after = Combat.commit(after, Combat.preview(after, "defend", "mira"))
	_check(after.units.mira.hp == 11 and not Status.has(after.units.mira, "burning"), "second own burn tick runs before expiry")
	mira.resistances.fire = 100
	var immune := Combat.turn_end_preview(state, Combat.preview(state, "defend", "mira"))
	_check(immune.get("damage") == 0 and immune.get("surfaceDamage") == 0 and immune.get("statuses", {}).get("burning") == 1,
		"fire immunity does not remove the status or skip its timer")
	var reapplied := {"setStatuses": {}, "notes": []}
	mira.statuses.burning = 1
	_check(Status.set_hostile_status(reapplied, mira, "burning", 0) and reapplied.setStatuses.mira.burning == 2,
		"repeat burning refreshes two own turns")
	mira.statusResistances.burning = -1
	mira.resistances.fire = 0
	_check(not Status.set_hostile_status({"notes": []}, mira, "burning", 2), "status immunity is independent of fire")
	mira.statuses = {"burning": 2}
	var cleanse := Combat.preview(state, "mira_cleanse", "mira")
	after = Combat.commit(state, cleanse)
	_check(not Status.has(after.units.mira, "burning") and after.units.mira.hp == 13,
		"cleansing removes the fighter tick and leaves the burning ground")


func _ai_observation() -> void:
	var state := Grid.initial_state()
	_turn(state, "wisp")
	var wisp: Dictionary = state.units.wisp
	wisp.actions = ["spark", "enemy_strike"]
	wisp.mp = 20
	wisp.maxMp = 20
	wisp.moveRange = 0
	wisp.cell = Vector2i(1, 1)
	for unit: Dictionary in state.units.values():
		if unit.id != "mira" and unit.team == "hero":
			unit.hp = 0
	state.units.mira.cell = Vector2i(1, 2)
	state.units.mira.resistances.lightning = 100
	for cell in [wisp.cell, state.units.mira.cell]:
		state.grid.cells[Terrain.cell_key(cell)].merge({"blocked": false, "elevation": 0, "tags": []}, true)
	var regular := ""
	var hit := {}
	var hit_state := {}
	for seed in range(1, 15):
		state.rngSeed = seed
		var selected := Grid.enemy_command(state)
		if seed == 1:
			regular = str(selected.get("actionId", ""))
		_check(selected.get("actionId") == regular, "AI choice changed with an unobserved roll")
		if selected.get("hit", false):
			hit = selected
			hit_state = state.duplicate(true)
	_check(regular == "spark" and not hit.is_empty(), "AI first decision with unknown immunity: " + regular)
	if hit.is_empty():
		return
	var known := Combat.commit(hit_state, hit)
	_turn(known, "wisp")
	_check(Combat.observed_resistances(known, "enemy", "mira", "damage").get("lightning") == 100
		and Grid.enemy_command(known).get("actionId") == "enemy_strike", "confirmed immunity changes the common AI decision")


func _self_buff() -> void:
	var state := Grid.initial_state()
	_turn(state, "orik")
	var actor: Dictionary = state.units.orik
	var applied := Combat.commit(state, Combat.preview(state, "orik_fortify", "orik"))
	_check(Status.stat(applied.units.orik, "def") == int(actor.def) + 6
		and applied.units.orik.statuses.get("physical_defense_up") == 1, "self buff uses the current own-turn boundary")
	_turn(applied, "orik")
	var expired := Combat.commit(applied, Combat.preview(applied, "defend", "orik"))
	_check(not Status.has(expired.units.orik, "physical_defense_up"), "self buff expires exactly once")


func _published() -> void:
	for id in Combat.action_ids():
		var action := Actions.resource(id)
		_check(action != null and action.validation_errors().is_empty()
			and action.to_definition().attackChannel != "legacy", "bad published action " + id)
	for id in ["protagonist", "mira", "orik", "sena", "lake_forest_fox", "lake_storm_wisp"]:
		var unit := Units.resource(id)
		_check(unit != null and unit.validation_errors().is_empty(), "bad published loadout " + id)
