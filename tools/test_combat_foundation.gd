extends SceneTree
## Shared damage/status contracts, Game Systems draft UI and native Compass.

const Combat := preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Damage := preload("res://scripts/prototypes/ember_combat_damage_rules.gd")
const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")
const Unit := preload("res://scripts/prototypes/ember_combat_unit_resource.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const Store := preload("res://addons/ember_import/ember_game_systems_store.gd")
const Session := preload("res://addons/ember_import/ember_game_systems_session.gd")
const Form := preload("res://addons/ember_import/ember_game_systems_draft_editor.gd")
const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")

var _failures: Array[String] = []


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_damage()
	_resolution()
	_authoring()
	if "--native" in OS.get_cmdline_user_args():
		await _native()
	for failure in _failures:
		printerr("FAIL foundation: ", failure)
	if _failures.is_empty():
		print("PASS foundation: defenses, immunity, modifiers, authored removal, cast restriction, AI and editor")
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, failure: String) -> void:
	if not condition:
		_failures.append(failure)


func _damage() -> void:
	var actor := {"str": 16, "mag": 16, "acc": 96}
	var target := {"def": 26, "res": 4, "resistances": {}}
	var fire := {"element": "fire", "scaling": "strength", "attackChannel": "physical"}
	var neutral := {"element": "physical", "scaling": "magic", "attackChannel": "magical"}
	_check(Damage.scaled_action_damage(actor, target, fire, 8, false) == 7, "fire technique ignored physical defense")
	target.def = 4
	target.res = 26
	_check(Damage.scaled_action_damage(actor, target, neutral, 8, false) == 7, "neutral spell ignored magic defense")
	fire.erase("attackChannel")
	_check(Damage.scaled_action_damage(actor, target, fire, 8, false) == 7, "legacy cards changed defense")
	for value in [-50, 50, 100]:
		target.resistances.fire = value
		_check(Damage.scaled_action_damage(actor, target, fire, 8, false) == roundi(7.0 * (100 - value) / 100.0), "elemental resistance arithmetic")
	target.resistances.clear()
	target.statuses = {"physical_defense_up": 2}
	neutral.attackChannel = "physical"
	var guarded := Damage.scaled_action_damage(actor, target, neutral, 8, false)
	target.statuses = {"physical_defense_down": 2}
	_check(guarded < Damage.scaled_action_damage(actor, target, neutral, 8, false), "defense status ignored")
	var aim := Damage.hit_chance(actor, {}, fire)
	actor.statuses = {"blind": 2}
	_check(Damage.hit_chance(actor, {}, fire) == aim - 25, "blind ignored by hit math")


func _equip_trial_action(state: Dictionary, actor: String, effect_id: String, target: String) -> void:
	var effect := Store.Catalog.Effects.resource(effect_id)
	if effect == null:
		_check(false, "missing effect " + effect_id)
		return
	var action := Combat.action_definition("defend").duplicate(true)
	action.merge({
		"id": effect_id, "name": effect.display_name, "effects": [effect.to_definition()],
		"effect": "effect_chain", "element": "support", "target": target,
		"scaling": "none", "accuracyModifier": 99, "range": 99,
	}, true)
	if not state.has("authoringActions"):
		state["authoringActions"] = {}
	state.authoringActions[effect_id] = action
	state.units[actor].actions.append(effect_id)


func _hit(state: Dictionary, action: String, target: String) -> Dictionary:
	for seed in range(1, 200):
		state.rngSeed = seed
		var result := Combat.preview(state, action, target)
		if result.get("ok", false) and result.get("hit", true):
			return result
	_check(false, "no valid preview for " + action)
	return {}


func _state_for(actor: String) -> Dictionary:
	var state := Combat.initial_state(4)
	for id in state.units:
		state.units[id].nextAt = 1000.0
	state.units[actor].nextAt = 0.0
	return state


func _resolution() -> void:
	var state := _state_for("mira")
	var wisp: Dictionary = state.units.wisp
	wisp.resistances.fire = 100
	wisp.statusResistances.burning = 0
	wisp.statusResistances.poison = -1
	_equip_trial_action(state, "mira", "apply_poison", "enemy")
	_equip_trial_action(state, "mira", "apply_burning", "enemy")
	var poison := _hit(state, "apply_poison", "wisp")
	_check(poison.get("setStatuses", {}).is_empty() and not poison.get("statusFeedback", []).is_empty(), "poison immunity not reported")
	var burn := _hit(state, "apply_burning", "wisp")
	var after := Combat.commit(state, burn)
	_check(Status.has(after.units.wisp, "burning"), "elemental immunity incorrectly blocked a status")
	_check(Combat.commit(after, burn) == after, "a preview can be committed twice")
	for sample in [
		["apply_blind", "wisp", "blind", "enemy"],
		["apply_silence", "wisp", "silence", "enemy"],
		["apply_regeneration", "orik", "regeneration", "ally"],
		["apply_physical_defense_up", "orik", "physical_defense_up", "ally"],
		["apply_physical_defense_down", "wisp", "physical_defense_down", "enemy"],
	]:
		_equip_trial_action(state, "mira", sample[0], sample[3])
		var applied := _hit(state, sample[0], sample[1])
		_check(Status.has(Combat.commit(state, applied).units[sample[1]], sample[2]), "catalog effect did not apply " + str(sample[0]))

	for id in ["cleanse_debuffs", "dispel_buffs"]:
		var cleanse: bool = id == "cleanse_debuffs"
		var unit_id := "orik" if cleanse else "wisp"
		state.units[unit_id].statuses = {"poison": 2, "regeneration": 2, "physical_defense_up": 2}
		_equip_trial_action(state, "mira", id, "ally" if cleanse else "enemy")
		var result := _hit(state, id, unit_id)
		after = Combat.commit(state, result)
		var expected := ["physical_defense_up", "regeneration"] if cleanse else ["poison"]
		_check(after.units[unit_id].statuses.size() == expected.size(), "wrong removal count " + id)
		for status in expected:
			_check(Status.has(after.units[unit_id], status), "wrong removal category " + id)

	state = _state_for("wisp")
	state.units.wisp.actions = ["spark", "enemy_strike", "defend"]
	state.units.wisp.statuses = {"silence": 1}
	state.units.mira.zone = state.units.wisp.zone
	var refused := Combat.preview(state, "spark", "mira")
	_check(not refused.ok and "Молчание" in str(refused.error), "spell rejection lacks status explanation")
	_check(Combat.enemy_command(state).get("actionId") == "enemy_strike", "AI did not switch to a legal attack")
	after = Combat.commit(state, Combat.preview(state, "defend", "wisp"))
	_check(not Status.has(after.units.wisp, "silence"), "silence did not expire")

	state = _state_for("mira")
	state.units.mira.statuses = {"silence": 2}
	state.units.wisp.zone = state.units.mira.zone
	state.charges = {"mira": {"preparedAction": "mira_mend", "name": "Исцеление", "targetId": "mira", "aim": Combat.INVALID_CELL}}
	var release := Combat.prepared_action(state)
	_check(release.get("releaseAuthored", false) and release.get("mpCost") == 0 and release.get("restoreHp", {}).is_empty()
		and not release.get("statusFeedback", []).is_empty(), "prepared spell did not fizzle cleanly under silence")


func _authoring() -> void:
	var unit := Unit.new()
	unit.unit_id = "foundation_fixture"
	unit.status_resistance_turns["poison"] = -1
	unit.neutral_damage_resistance = 20
	unit.wet_resistance = 2
	var snapshot := unit.to_definition()
	_check(unit.validation_errors().is_empty() and snapshot.resistances.physical == 20
		and snapshot.statusResistances.poison == -1 and snapshot.statusResistances.wet == 2, "unit resource lost resilience")
	unit.status_resistance_turns["wet"] = -1
	var projected := Party.derived_stats_for_unit(unit, {"level": 1})
	_check(projected.statusResistances.wet == -1 and projected.statusResistances.poison == -1,
		"hero derivation lost a generic immunity")
	var history := UndoRedo.new()
	var session := Session.new()
	session.configure(history)
	var form := Form.new()
	root.add_child(form)
	session.create("status", "foundation_status_fixture", "Проверка", Store.Catalog.Statuses.resource("blind"))
	form.setup(session)
	var field := form.find_child("DraftRule_acc", true, false) as SpinBox
	_check(field != null, "status modifier field missing from Game Systems")
	if field != null:
		field.value = -12
		_check(session.draft.stat_modifiers.get("acc") == -12, "status editor input lost")
		form.call("_undo_draft")
		_check(session.draft.stat_modifiers.get("acc") == -25, "status editor undo failed")
		form.call("_redo_draft")
		_check(session.draft.stat_modifiers.get("acc") == -12, "status editor redo failed")
	form.free()
	history.clear_history(false)
	history.free()


func _native() -> void:
	_check(RenderingServer.get_current_rendering_method() == "forward_plus", "wrong native renderer")
	Fixture.prepare(self, "user://ember-tests/foundation-%d" % OS.get_process_id())
	change_scene_to_file("res://scenes/combat_lab.tscn")
	await scene_changed
	for _frame in 15:
		await process_frame
	var hud := current_scene.find_child("CombatHUD", true, false)
	_check(hud != null, "native Lab HUD is missing")
	if hud == null:
		return
	var camera := current_scene.find_child("CombatCamera3D", true, false)
	hud.set("in_place_context", {"fieldView": camera})
	hud.set("_deployment_active", false)
	var state: Dictionary = hud.call("state_snapshot")
	var actor := Combat.current_unit_id(state)
	var target := "wisp"
	var enemy: Dictionary = state.units.get(target, {})
	_check(not enemy.is_empty(), "native enemy missing")
	if enemy.is_empty():
		return
	enemy.statusResistances.poison = -1
	_equip_trial_action(state, actor, "apply_poison", "enemy")
	hud.set("_state", state)
	hud.call("_select_action", "apply_poison")
	hud.set("_hover_cell", enemy.cell)
	hud.set("_selected_target", target)
	hud.call("_refresh")
	var plan: Dictionary = hud.get("_action_plan")
	var compass := hud.get("_compass") as Control
	_check(compass != null and compass.visible and plan.get("ok", false), "native Compass plan is not visible or valid")
	_check(_has_text(compass, "Устойчивость блокирует"), "Compass omitted immunity forecast")
	for _frame in 10:
		await process_frame
	RenderingServer.force_draw(false)
	var path := "user://foundation-compass.png"
	_check(root.get_texture().get_image().save_png(path) == OK, "native screenshot failed")
	print("FOUNDATION_CAPTURE ", ProjectSettings.globalize_path(path))


func _has_text(node: Node, value: String) -> bool:
	if (node is Label or node is RichTextLabel) and value in node.get("text"):
		return true
	for child in node.get_children():
		if _has_text(child, value):
			return true
	return false
