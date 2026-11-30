extends SceneTree
## Native action constructor -> ordered shared effects -> unit assignment -> battle.
const Catalog = preload("res://addons/ember_import/ember_game_systems_catalog.gd")
const Store = preload("res://addons/ember_import/ember_game_systems_store.gd")
const Session = preload("res://addons/ember_import/ember_game_systems_session.gd")
const Form = preload("res://addons/ember_import/ember_game_systems_draft_editor.gd")
const Workspace := preload("res://addons/ember_import/ember_game_systems_workspace.gd")
const Action = preload("res://scripts/prototypes/ember_combat_action_resource.gd")
const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
const Maps = preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ACTION_ID := "constructor_fixture_action"
const UNIT_ID := "constructor_fixture_unit"
const AREA_ID := "constructor_fixture_area"
var _errors: Array[String] = []
var _history := UndoRedo.new()
var _session
var _form: Control
var _scroller: ScrollContainer

func _init() -> void:
	var path := ProjectSettings.globalize_path("res://").replace("\\", "/").rstrip("/")
	if path != OS.get_environment("EMBER_GAME_SYSTEMS_TEST_ROOT") or not path.contains("ember-game-systems-") or DirAccess.dir_exists_absolute("res://.git"):
		printerr("FAIL action constructor refused non-disposable project")
		quit.call_deferred(2)
		return
	root.size = Vector2i(1280, 720)
	Maps.prepare(self, "user://action-authoring-%d" % OS.get_process_id())
	_run.call_deferred()

func _run() -> void:
	_session = Session.new()
	_session.configure(_history)
	_test_action_form()
	_test_assignment()
	_test_battle()
	_test_universal_preparation()
	_test_area_authoring()
	await _test_live_draft_preview()
	_session.discard()
	if _form != null: _form.free()
	_history.clear_history(false)
	_history.free()
	Store.restore({"path": Store.path_for("unit", UNIT_ID), "exists": false})
	Store.restore({"path": Store.path_for("action", ACTION_ID), "exists": false})
	Store.restore({"path": Store.path_for("action", AREA_ID), "exists": false})
	if _errors.is_empty(): print("PASS action constructor: editing, shared effects, publication, area and prepared actions, live draft preview")
	else: printerr("FAIL action constructor: ", "; ".join(_errors))
	quit(0 if _errors.is_empty() else 1)

func _mount() -> void:
	if _form != null: _form.free()
	if _scroller == null:
		_scroller = ScrollContainer.new()
		_scroller.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(_scroller)
	_form = Form.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroller.add_child(_form)
	_form.setup(_session)

func _pick(name: String, id: String, resource := false) -> bool:
	var choice := _form.find_child(name, true, false) as OptionButton
	for index in choice.item_count:
		var value: Variant = choice.get_item_metadata(index)
		if (str(value.get("effect_id")) if resource else str(value)) == id:
			choice.select(index)
			return not choice.is_item_disabled(index)
	_check(false, "picker missing " + id)
	return false

func _test_action_form() -> void:
	_check(_session.create("action", ACTION_ID, "Лечебная вода"), "create action failed")
	for pair in [["hint", "Лечит союзника и накладывает Мокрый."], ["requirements_text", "Союзник рядом; текст не исполняет условия."], ["menu_group", Action.MenuGroup.MAGIC], ["element", Action.Element.WATER], ["effect", Action.Effect.EFFECT_CHAIN], ["target", Action.Target.ALLY], ["scaling", Action.Scaling.NONE], ["mp_cost", 2], ["delay", 145], ["range_cells", 2]]:
		_session.set_value(pair[0], pair[1])
	_mount()
	_check(not (_form.find_child("DraftField_partner_unit_id", true, false) as Control).visible, "non-duo form showed partner")
	_check(not (_form.find_child("DraftField_throw_range_cells", true, false) as Control).visible, "non-lift form showed throw range")
	var preset := _form.find_child("DraftField_effect", true, false) as OptionButton
	preset.select(Action.Effect.LIFT_THROW)
	preset.item_selected.emit(Action.Effect.LIFT_THROW)
	_check((_form.find_child("DraftField_throw_range_cells", true, false) as Control).visible and not (_form.find_child("DraftField_partner_unit_id", true, false) as Control).visible, "lift context fields incorrect")
	preset.select(Action.Effect.DUO_PULSE)
	preset.item_selected.emit(Action.Effect.DUO_PULSE)
	_check((_form.find_child("DraftField_partner_unit_id", true, false) as Control).visible and not (_form.find_child("DraftField_throw_range_cells", true, false) as Control).visible, "duo context fields incorrect")
	preset.select(Action.Effect.EFFECT_CHAIN)
	preset.item_selected.emit(Action.Effect.EFFECT_CHAIN)
	_check(_session.draft.mp_cost == 2 and _session.draft.range_cells == 2, "preset switch changed unrelated parameters")
	for id in ["restore_major_hp", "apply_wet"]:
		_check(_pick("DraftEffectChoice", id, true), "could not select new shared step")
		(_form.find_child("DraftAddEffect", true, false) as Button).pressed.emit()
	_check(_session.draft.effect_steps.size() == 2 and _session.draft.effect_steps[0] == Catalog.Effects.resource("restore_major_hp"), "shared references lost")
	_check(not _pick("DraftEffectChoice", "apply_wet", true), "duplicate step enabled")
	(_form.find_child("DraftAddEffect", true, false) as Button).pressed.emit()
	_check(_session.draft.effect_steps.size() == 2, "duplicate step appended")
	(_form.find_child("DraftRowUp_effect_steps_1", true, false) as Button).pressed.emit()
	_check(_session.draft.effect_steps[0].effect_id == "apply_wet", "step reorder failed")
	_form.call("_undo_draft")
	_check(_session.draft.effect_steps[0].effect_id == "restore_major_hp", "step reorder Undo failed")
	_form.call("_redo_draft")
	(_form.find_child("DraftRowRemove_effect_steps_0", true, false) as Button).pressed.emit()
	_check(_session.draft.effect_steps.size() == 1, "remove step failed")
	_form.call("_undo_draft")
	_session.set_value("force", 1)
	_mount()
	_check((_form.find_child("DraftField_force", true, false) as Control).visible, "incompatible stored force became unreachable")
	_check(not _session.save(), "invalid force published")
	(_form.find_child("DraftField_force", true, false) as SpinBox).value = 0
	_check(not (_form.find_child("DraftField_force", true, false) as Control).visible, "corrected force did not hide")
	_check("подсказка" in (_form.find_child("DraftRulesSummary", true, false) as Label).text, "text conditions not distinguished")
	var path := Store.path_for("action", ACTION_ID)
	_check(not FileAccess.file_exists(path), "draft wrote before Save")
	_check(_session.save(), "action Save failed: " + _session.last_error)
	var sha := Store.signature(path)
	var uid := ResourceLoader.get_resource_uid(path)
	_history.undo()
	_check(not FileAccess.file_exists(path), "action publication Undo failed")
	_history.redo()
	_check(Store.signature(path) == sha and ResourceLoader.get_resource_uid(path) == uid, "action publication Redo changed bytes/UID")
	var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Resource
	_check(reopened.effect_steps.size() == 2 and reopened.effect_steps[0].effect_id == "apply_wet" and reopened.effect_steps[1].resource_path == Catalog.Effects.resource("restore_major_hp").resource_path, "step order/shared reference failed reopen")
	_session.set_value("mp_cost", 99)
	_session.discard()
	_check(Catalog.Actions.resource(ACTION_ID).mp_cost == 2, "Discard changed published MP")

func _test_assignment() -> void:
	_check(_session.create("unit", UNIT_ID, "Автор лечебной воды", Catalog.Units.resource("mira")), "create unit failed")
	_mount()
	_check(_pick("DraftActionChoice", ACTION_ID), "new action missing from assignment")
	(_form.find_child("DraftAddAction", true, false) as Button).pressed.emit()
	var original := PackedStringArray(_session.draft.action_ids)
	_check(ACTION_ID in original, "assignment lost action ID")
	var last := original.size() - 1
	(_form.find_child("DraftActionUp_%d" % last, true, false) as Button).pressed.emit()
	_check(_session.draft.action_ids[last - 1] == ACTION_ID, "assignment reorder failed")
	_form.call("_undo_draft")
	_check(_session.draft.action_ids == original, "assignment Undo failed")
	(_form.find_child("DraftActionRemove_%d" % last, true, false) as Button).pressed.emit()
	_check(ACTION_ID not in _session.draft.action_ids, "assignment removal failed")
	_form.call("_undo_draft")
	var missing := PackedStringArray(_session.draft.action_ids)
	missing.append("missing_saved_action")
	_session.set_value("action_ids", missing)
	_mount()
	_check(_session.draft.action_ids == missing and not _session.save(), "unknown saved ID dropped or published")
	(_form.find_child("DraftActionRemove_%d" % (missing.size() - 1), true, false) as Button).pressed.emit()
	_check(_session.save(), "assigned unit Save failed: " + _session.last_error)
	var reopened := ResourceLoader.load(Store.path_for("unit", UNIT_ID), "", ResourceLoader.CACHE_MODE_IGNORE) as Resource
	_check(reopened.action_ids == original and reopened.to_definition().actions.has(ACTION_ID), "unit assignment failed reopen/runtime projection")

func _test_battle() -> void:
	var state := Grid.initial_state(null, 17)
	var unit := Catalog.Units.definition(UNIT_ID)
	if unit.is_empty():
		_errors.append("new native unit absent from combat library")
		return
	state.units[UNIT_ID] = unit
	for id in state.units: state.units[id].nextAt = 1000.0
	state.units[UNIT_ID].nextAt = 0.0
	state.units[UNIT_ID].cell = Vector2i(0, 0)
	state.units[UNIT_ID].mp = 8
	state.units.orik.cell = Vector2i(1, 0)
	state.units.orik.hp = 1
	var before := state.duplicate(true)
	var preview := Combat.preview(state, ACTION_ID, "orik")
	_check(preview.get("ok", false) and state == before, "authored preview failed or mutated source")
	_check(preview.get("mpCost") == 2 and preview.get("setStatuses", {}).get("orik", {}).get("wet") == 2 and preview.get("restoreHp", {}).get("orik", 0) > 1, "shared effects/cost not in real preview")
	var after := Combat.commit(state, preview)
	_check(after.units[UNIT_ID].mp == 6 and after.units[UNIT_ID].nextAt > 0 and after.units.orik.hp > 1 and after.units.orik.statuses.get("wet") == 2, "authored result did not commit effects/cost/delay")
	_check(Combat.command_definition(state, ACTION_ID).menuGroup == "magic", "authored menu group missing")
	state.units[UNIT_ID].mp = 1
	_check(not Combat.preview(state, ACTION_ID, "orik").get("ok", true), "insufficient MP accepted")
	state.units[UNIT_ID].mp = 8
	state.units.orik.cell = Vector2i(6, 4)
	_check(not Combat.preview(state, ACTION_ID, "orik").get("ok", true), "out of range target accepted")
	_check(not Combat.preview(state, ACTION_ID, "wisp").get("ok", true), "hostile target accepted for ally action")

func _test_universal_preparation() -> void:
	var path := Store.path_for("action", ACTION_ID)
	if not _session.open("action", {"path": path}):
		_errors.append("could not open the ordinary single-target action")
		return
	_mount()
	var prepare := _form.find_child("DraftField_prepare_enabled", true, false) as CheckBox
	var duration := _form.find_child("DraftField_windup", true, false) as SpinBox
	if prepare == null or duration == null:
		_errors.append("the ordinary action does not show its preparation control")
		return
	_check(prepare.visible and not prepare.button_pressed and not duration.visible,
		"the ordinary action defaults to immediate use")
	prepare.button_pressed = true
	duration.value = 30
	prepare.button_pressed = false
	_check(_session.draft.windup == 0 and not duration.visible, "turning off preparation did not restore immediate use")
	_form.call("_undo_draft")
	prepare = _form.find_child("DraftField_prepare_enabled", true, false) as CheckBox
	duration = _form.find_child("DraftField_windup", true, false) as SpinBox
	_check(prepare.button_pressed and duration.visible and duration.value == 30, "Undo lost the enabled preparation time")
	_form.call("_redo_draft")
	prepare = _form.find_child("DraftField_prepare_enabled", true, false) as CheckBox
	duration = _form.find_child("DraftField_windup", true, false) as SpinBox
	_check(not prepare.button_pressed and not duration.visible, "Redo lost the immediate state")
	prepare.button_pressed = true
	_check(duration.value == 30, "turning preparation back on lost the edited duration")
	_check(_session.save(), "single-target preparation Save failed: " + _session.last_error)
	if not _session.open("action", {"path": path}):
		return
	_mount()
	prepare = _form.find_child("DraftField_prepare_enabled", true, false) as CheckBox
	duration = _form.find_child("DraftField_windup", true, false) as SpinBox
	_check(prepare.button_pressed and duration.value == 30 and _session.draft.area_shape == Action.AreaShape.LEGACY,
		"save/reopen lost the checkbox or changed the authored target rule")
	_session.set_value("windup", 80)
	_session.discard()
	_check(Catalog.Actions.resource(ACTION_ID).windup == 30, "Discard published a new preparation time")

	var state := Grid.initial_state(null, 29)
	for id in state.units.keys():
		if id not in ["mira", "orik", "wisp"]:
			state.units.erase(id)
	for tile: Dictionary in state.grid.cells.values():
		tile.merge({"elevation": 0, "blocked": false, "tags": []}, true)
	state.grid.focus = {}
	state.units.mira.merge({"cell": Vector2i(0, 2), "nextAt": 0.0, "speed": 10, "mp": 2}, true)
	state.units.mira.actions.append(ACTION_ID)
	state.units.orik.merge({"cell": Vector2i(1, 2), "nextAt": 5.0, "hp": 1}, true)
	state.units.wisp.nextAt = 500.0
	var start := Grid.action_plan(state, ACTION_ID, Vector2i(1, 2), Vector2i(0, 2))
	if not start.get("ok", false):
		_errors.append("could not prepare the published ordinary spell")
		return
	var pending := Combat.commit(state, start.resolved)
	_check(start.footprint == [Vector2i(1, 2)] and pending.units.orik.hp == 1 and pending.units.mira.mp == 0,
		"the ally warning, initial cost or healing timing is wrong")
	var moved := Combat.commit(pending, Grid.command_preview(pending, "defend", "orik", Vector2i(1, 3)))
	var cast := Combat.prepared_action(moved)
	var done := Combat.commit(moved, cast)
	_check(cast.get("areaCells") == [Vector2i(1, 3)] and done.units.orik.hp > 1 and done.units.mira.mp == 0
		and done.units.orik.statuses.has("wet") and not done.has("charges"),
		"the ordinary spell did not follow the same ally, release its effects or pay once")

	var self_action := Combat.action_definition("defend")
	self_action.windup = 30
	state["authoringActions"] = {"defend": self_action}
	var self_cast := Combat.commit(state, Combat.preview(state, "defend", "mira"))
	_check(Combat.charge_cells(self_cast).has(Vector2i(0, 2)) and not self_cast.units.mira.statuses.has("guard"),
		"self preparation did not warn on the caster or fired early")
	self_cast.units.orik.nextAt = 500.0
	var shield := Combat.commit(self_cast, Combat.prepared_action(self_cast))
	_check(shield.units.mira.statuses.has("guard") and not shield.has("charges"),
		"the self-targeted action did not release")


func _test_area_authoring() -> void:
	var sample := Catalog.Actions.resource("frost_line")
	if sample == null or not _session.create("action", AREA_ID, "Пробная полоса", sample):
		_errors.append("could not duplicate the area template")
		return
	_mount()
	var anchor := _form.find_child("DraftField_area_anchor", true, false) as OptionButton
	var walls := _form.find_child("DraftField_area_walls", true, false) as OptionButton
	var windup := _form.find_child("DraftField_windup", true, false) as SpinBox
	_check(anchor.visible and walls.visible and windup.visible, "area fields hidden")
	windup.value = 30
	_form.call("_undo_draft")
	_check(_session.draft.windup == sample.windup, "windup Undo did not restore the draft")
	_form.call("_redo_draft")
	_session.set_value("target", Action.Target.ENEMY)
	var path := Store.path_for("action", AREA_ID)
	if not _session.save():
		_errors.append("area Save failed: " + _session.last_error)
		return
	var reopened := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberCombatActionResource
	_check(reopened.area_shape == Action.AreaShape.LINE and reopened.windup == 30
		and reopened.area_size == 3 and reopened.area_anchor == Action.AreaAnchor.AIM, "area fields lost on disk")
	_check(_history.undo() and not FileAccess.file_exists(path), "area publication Undo did not remove the file")
	_check(_history.redo() and FileAccess.file_exists(path), "area publication Redo did not recreate the file")
	_test_prepared_line(false)
	if not _session.open("action", {"path": path}): return
	_mount()
	anchor = _form.find_child("DraftField_area_anchor", true, false) as OptionButton
	anchor.select(Action.AreaAnchor.TARGET)
	anchor.item_selected.emit(Action.AreaAnchor.TARGET)
	_check(_session.save(), "following target could not be saved")
	_test_prepared_line(true)
	_test_enemy_preparation()
	_test_wall_modes()
	_session.set_value("windup", 99)
	_session.discard()
	_check(Catalog.Actions.resource(AREA_ID).windup == 30, "discard published a new preparation time")


func _area_fixture() -> Dictionary:
	var state := Grid.initial_state(null, 29)
	for id in state.units.keys():
		if id not in ["mira", "wisp"]: state.units.erase(id)
	for cell: Dictionary in state.grid.cells.values():
		cell.merge({"elevation": 0, "blocked": false, "tags": []}, true)
	state.grid["focus"] = {}
	state.units.mira.merge({"cell": Vector2i(1, 2), "nextAt": 0.0, "speed": 10, "mp": 12}, true)
	state.units.wisp.merge({"cell": Vector2i(3, 2), "nextAt": 5.0, "speed": 10}, true)
	state.units.mira.actions.append(AREA_ID)
	if "defend" not in state.units.wisp.actions: state.units.wisp.actions.append("defend")
	return state


func _test_prepared_line(follows: bool) -> void:
	var state := _area_fixture()
	var actor_cell: Vector2i = state.units.mira.cell
	var preview := Grid.action_plan(state, AREA_ID, state.units.wisp.cell, actor_cell)
	if not preview.get("ok", false):
		_errors.append("area plan rejected: " + str(preview.get("reason", "")))
		return
	var started := Combat.commit(state, preview.resolved)
	if not started.get("charges", {}).has("mira"):
		_errors.append("confirm did not start preparing")
		return
	var visible: Array = started.charges.mira.cells
	_check(visible == preview.footprint and visible == [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]
		and started.units.wisp.hp == state.units.wisp.hp and started.units.mira.mp == 9
		and Combat.current_unit_id(started) == "wisp", "three-cell footprint, windup or cost disagrees with the plan")
	var answer := Grid.command_preview(started, "defend", "wisp", Vector2i(3, 3))
	var answered := Combat.commit(started, answer)
	var release := Combat.prepared_action(answered)
	if release.is_empty():
		_errors.append("no release after the intervening move: " + str(answer))
		return
	_check(release.areaCells == answered.charges.mira.cells
		and ("wisp" in release.areaTargets) == follows
		and (visible != release.areaCells) == follows, "fixed/following area lost its declared behavior")
	var finished := Combat.commit(answered, release)
	_check(finished.units.mira.mp == 9 and not finished.get("charges", {}).has("mira")
		and finished.turn == answered.turn + 1 and Combat.commit(finished, release) == finished,
		"release charged twice, failed to advance, or repeated")
	if follows: return
	var interrupted := started.duplicate(true)
	interrupted.units.wisp.cell = Vector2i(2, 2)
	interrupted.units.mira.cell = Vector2i(0, 2)
	interrupted = Combat.commit(interrupted, Combat.preview(interrupted, "defend", "wisp"))
	_check(not interrupted.get("charges", {}).has("mira"), "displaced caster kept its pending cast")


func _test_enemy_preparation() -> void:
	var state := _area_fixture()
	state.units.wisp.actions = [AREA_ID]
	state.units.wisp.nextAt = 0.0
	state.units.wisp.maxMp = 12
	state.units.wisp.mp = 12
	state.units.mira.nextAt = 5.0
	var command := Combat.enemy_command(state)
	var started := Combat.commit(state, command)
	if not started.get("charges", {}).has("wisp"):
		_errors.append("enemy could not start the same authored action")
		return
	started.grid.cells["2:2"]["blocked"] = true
	var ready := Combat.commit(started, Combat.preview(started, "defend", "mira"))
	var release := Combat.enemy_command(ready)
	_check(release.get("releaseAuthored", false) and release.get("areaCells", [null]).is_empty()
		and ready.charges.wisp.cells.is_empty()
		and Combat.commit(ready, release).get("charges", {}).is_empty(),
		"enemy release ignored a wall added during preparation")


func _test_wall_modes() -> void:
	var state := _area_fixture()
	var wall := Vector2i(2, 2)
	var behind := Vector2i(3, 2)
	state.grid.cells["2:2"].merge({"blocked": true, "tags": ["breakable_barrier"]}, true)
	var action := Combat.action_definition(AREA_ID).duplicate(true)
	action.merge({"areaShape": "radius", "areaAnchor": "actor", "areaSize": 4}, true)
	for mode in ["stop", "around", "through", "break"]:
		action.areaWalls = mode
		var shape := Combat.Area.project(state, action, state.units.mira.cell, state.units.mira.cell)
		_check((behind in shape.cells) == (mode in ["around", "through"])
			and (wall in shape.barriers) == (mode == "break"), "wall mode mismatch: " + mode)
	_session.set_value("area_walls", Action.AreaWalls.BREAK)
	_session.set_value("area_anchor", Action.AreaAnchor.AIM)
	_session.set_value("aim_needs_sight", false)
	_session.set_value("target", Action.Target.CELL)
	_session.set_value("windup", 0)
	_check(_session.save(), "break-through test could not publish")
	var command := Grid.action_plan(state, AREA_ID, behind, state.units.mira.cell)
	var result := Combat.commit(state, command.resolved)
	_check(command.get("ok", false) and wall in command.footprint and behind not in command.footprint
		and not result.grid.cells["2:2"].blocked and result.units.wisp.hp == state.units.wisp.hp,
		"break failed to open the barrier safely: " + str(command))
	_session.set_value("windup", 30)
	_check(_session.save(), "could not restore windup after breach test: " + _session.last_error)


func _test_live_draft_preview() -> void:
	if _scroller != null: _scroller.hide()
	var hub := Workspace.new()
	hub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hub)
	hub.configure(_history)
	hub.setup()
	await _test_live_action(hub)
	hub.discard_changes()
	await _test_live_effect(hub)
	hub.discard_changes()
	hub.select_module("unit", "mira")
	await process_frame
	_check(not hub._draft_preview_scroll.visible and hub._draft_preview_scroll.get_child_count() == 0,
		"leaving the action/effect draft did not release the live preview")
	hub.free()


func _test_live_action(hub: Control) -> void:
	var fingerprint := Store.signature(Store.path_for("action", "frost_line"))
	hub.select_module("action", "frost_line")
	hub.begin_edit()
	await process_frame
	await process_frame
	var stage := hub.find_child("DraftCombatPreview", true, false)
	if stage == null or stage._trial.get("frames", []).size() < 2:
		_errors.append("no live battle preview for the saved template")
		return
	_check(stage.global_position.x > hub._draft_editor.global_position.x,
		"preview was not to the right of the editing form at desktop width")
	var size_field := hub.find_child("DraftField_area_size", true, false) as SpinBox
	_check(stage._trial.frames.front().zone.size() == 3, "initial draft did not use the real three-cell path")
	size_field.value = 5
	await process_frame
	await process_frame
	_check(stage._trial.frames.front().zone.size() == 5, "unsaved area-size edit did not update the live footprint")
	hub._draft_editor.call("_undo_draft")
	await process_frame
	await process_frame
	_check(stage._trial.frames.front().zone.size() == 3, "Undo left a stale live footprint")
	var cover := stage.find_child("CombatDraft_wall", true, false) as CheckButton
	cover.button_pressed = true
	_check(stage._play.disabled and not stage._reason.text.is_empty(), "cover was ignored by the trial")
	var sight := hub.find_child("DraftField_aim_needs_sight", true, false) as BaseButton
	var walls := hub.find_child("DraftField_area_walls", true, false) as OptionButton
	sight.button_pressed = false
	walls.select(Action.AreaWalls.THROUGH)
	walls.item_selected.emit(Action.AreaWalls.THROUGH)
	await process_frame
	await process_frame
	_check(not stage._play.disabled and Vector2i(3, 2) in stage._trial.frames.front().zone,
		"draft wall policy did not allow reaching the target")
	stage._play.pressed.emit()
	_check(stage._phase.text == "До применения", "play skipped the initial frame")
	await create_timer(0.52).timeout
	_check(stage._phase.text == "Подготовка", "play did not show preparation on the same field")
	await _capture_live_panel("action")
	await create_timer(0.52).timeout
	_check(stage._phase.text == "После применения", "play did not reach combat resolution")
	var profile := stage.find_child("CombatDraftTargetProfile", true, false) as OptionButton
	profile.select(1)
	profile.item_selected.emit(1)
	var reroll := stage.find_child("CombatDraftNextRoll", true, false) as Button
	for attempt in 16:
		if stage._trial.command.get("damage", {}).has("target"): break
		reroll.pressed.emit()
	var cold_damage := int(stage._trial.command.get("damage", {}).get("target", 0))
	var element := hub.find_child("DraftField_element", true, false) as OptionButton
	element.select(Action.Element.PHYSICAL)
	element.item_selected.emit(Action.Element.PHYSICAL)
	await process_frame
	await process_frame
	var physical_damage := int(stage._trial.command.get("damage", {}).get("target", 0))
	_check(cold_damage > 0 and physical_damage > 0 and physical_damage != cold_damage
		and stage._stats.text.contains("Панцирный жук"), "damage type did not resolve against the selected enemy profile")
	_check(Store.signature(Store.path_for("action", "frost_line")) == fingerprint,
		"trial changed the published action")


func _test_live_effect(hub: Control) -> void:
	var fingerprint := Store.signature(Store.path_for("effect", "apply_frozen"))
	hub.select_module("effect", "apply_frozen")
	hub.begin_edit()
	await process_frame
	await process_frame
	var stage := hub.find_child("DraftCombatPreview", true, false)
	if stage == null:
		_errors.append("effect draft has no live combat panel")
		return
	var duration := hub.find_child("DraftField_status_duration", true, false) as SpinBox
	duration.value = 5
	await process_frame
	await process_frame
	var remaining: int = Combat.StatusRules.remaining(stage._frame.state.units.target.statuses.get("frozen", 0))
	_check(remaining >= 3 and stage._stats.text.contains("Замороз"), "unsaved duration did not apply to the target")
	await _capture_live_panel("effect")
	stage._next.pressed.emit()
	var after_turn: int = Combat.StatusRules.remaining(stage._frame.state.units.target.statuses.get("frozen", 0))
	_check(after_turn == remaining - 1 and stage._phase.text == "После хода цели",
		"target turn did not age the real status once")
	_check(Store.signature(Store.path_for("effect", "apply_frozen")) == fingerprint, "trial changed the published effect")
	hub.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	hub.size = Vector2(615, 680)
	await process_frame
	await process_frame
	_check(hub._detail_split.vertical and hub._draft_preview_scroll.visible
		and hub._draft_preview_scroll.get_global_rect().end.x <= hub.get_global_rect().end.x + 1.0,
		"tight workspace did not stack the preview below the form: " + str(hub.size))


func _capture_live_panel(kind: String) -> void:
	if "--capture-live" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://ember-live-draft-%s.png" % kind)


func _check(condition: bool, message: String) -> void:
	if not condition: _errors.append(message)
