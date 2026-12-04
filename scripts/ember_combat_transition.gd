class_name EmberCombatTransition
extends RefCounted
## Process-local handoff between exploration and the existing Combat Lab scene.

const Catalog := preload("res://scripts/prototypes/ember_encounter_catalog.gd")
const CombatResult := preload("res://scripts/prototypes/ember_combat_result.gd")
const COMBAT_SCENE := "res://scenes/combat_lab.tscn"
const LIBRARY_TEST_PREFIX := "--ember-library-encounter="
const LIBRARY_SETUP_PREFIX := "--ember-library-setup="
const LabSetup = preload("res://scripts/prototypes/ember_combat_lab_setup.gd")
const LIBRARY_CHECK_PREFIX := "--ember-library-check="

static var _pending_encounter: EmberEncounterResource
static var _active_encounter: EmberEncounterResource
static var _return_scene_path := ""
static var _return_action_id := ""
static var _return_rewards: Array[Dictionary] = []
static var _pending_party_snapshot: Dictionary = {}
static var _active_party_snapshot: Dictionary = {}
static var _pending_inventory_snapshot: Dictionary = {}
static var _active_inventory_snapshot: Dictionary = {}
static var _pending_strategy_snapshot: Array[String] = []
static var _active_strategy_snapshot: Array[String] = []
static var _result_applied := false
static var _party_ids_snapshot: Array[String] = []
static var _locked_progress: WeakRef
static var _in_place_host: WeakRef
static var last_start_error := ""


static func library_test_requested() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(LIBRARY_TEST_PREFIX) or arg.begins_with(LIBRARY_SETUP_PREFIX): return true
	return false


static func isolated_editor_process_requested() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(LIBRARY_TEST_PREFIX) or arg.begins_with(LIBRARY_SETUP_PREFIX) or arg.begins_with(LIBRARY_CHECK_PREFIX): return true
	return false


static func library_test_request(arguments: PackedStringArray) -> Dictionary:
	var paths := PackedStringArray()
	var setups := PackedStringArray()
	for arg in arguments:
		if arg.begins_with(LIBRARY_TEST_PREFIX): paths.append(arg.trim_prefix(LIBRARY_TEST_PREFIX))
		if arg.begins_with(LIBRARY_SETUP_PREFIX): setups.append(arg.trim_prefix(LIBRARY_SETUP_PREFIX))
	if paths.size() != 1: return {"ok": false, "error": "Укажите одну сохранённую встречу для теста."}
	if setups.size() > 1: return {"ok": false, "error": "Укажите один набор настроек теста."}
	var request := library_test_content(paths[0])
	if not request.get("ok", false): return request
	var prepared := LabSetup.prepare(request.encounter, {}) if setups.is_empty() else LabSetup.read_request(setups[0], request.encounter, paths[0])
	if not prepared.get("ok", false): return prepared
	request["preparedSetup"] = prepared
	request["setupPath"] = "" if setups.is_empty() else setups[0]
	return request


static func library_test_content(path: String) -> Dictionary:
	if path.get_base_dir() != "res://content/combat/encounters" or path.get_extension() != "tres" or path.simplify_path() != path:
		return {"ok": false, "error": "Для теста выберите встречу из native библиотеки."}
	if not ResourceLoader.exists(path): return {"ok": false, "error": "Сохранённая встреча не найдена."}
	var encounter := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EmberEncounterResource
	if encounter == null: return {"ok": false, "error": "Файл не является встречей."}
	var errors := encounter.validation_errors()
	if not errors.is_empty(): return {"ok": false, "error": "Исправьте встречу перед тестом:\n" + "\n".join(errors)}
	return {"ok": true, "path": path, "encounter": encounter}


static func change_scene(
	tree: SceneTree,
	encounter_id: String,
	progress: EmberExploreState = null,
	world_host: Node = null,
) -> Error:
	last_start_error = ""
	if isolated_editor_process_requested(): return ERR_UNAVAILABLE
	if _pending_encounter != null or _active_encounter != null:
		last_start_error = "Боевая встреча уже выполняется."
		return ERR_ALREADY_IN_USE
	var encounter := Catalog.definition(encounter_id) if world_host == null else (
		world_host.encounter_definition() as EmberEncounterResource
	)
	if tree == null or encounter == null:
		last_start_error = "Встреча содержит некорректные данные."
		return ERR_INVALID_DATA
	var validation := encounter.validation_errors()
	if not validation.is_empty():
		last_start_error = "\n".join(validation)
		return ERR_INVALID_DATA
	if progress != null:
		if not progress.can_interrupt_companion_hold():
			last_start_error = "Сначала закрепи проход."
			return ERR_BUSY
		var roster_errors := encounter.active_party_errors(progress.active_hero_ids)
		if not roster_errors.is_empty():
			last_start_error = "\n".join(roster_errors)
			return ERR_INVALID_DATA
	if not encounter.can_start(progress):
		return ERR_ALREADY_EXISTS
	if tree.current_scene == null or tree.current_scene.scene_file_path.is_empty():
		return ERR_CANT_RESOLVE
	_pending_encounter = encounter
	_pending_party_snapshot = progress.combat_party_snapshot() if progress != null else {}
	_pending_inventory_snapshot = progress.combat_inventory_snapshot() if progress != null else {}
	_pending_strategy_snapshot = progress.combat_strategy_snapshot() if progress != null else []
	_party_ids_snapshot = progress.active_hero_ids.duplicate() if progress != null else []
	if progress != null:
		_locked_progress = weakref(progress)
		progress.combat_party_locked = true
	_active_party_snapshot = {}
	_active_inventory_snapshot = {}
	_active_strategy_snapshot = []
	_return_scene_path = tree.current_scene.scene_file_path
	_result_applied = false
	_return_rewards.clear()
	_in_place_host = weakref(world_host) if world_host != null else null
	var error: Error = world_host.begin_in_place(encounter) if world_host != null else tree.change_scene_to_file(COMBAT_SCENE)
	if error != OK:
		clear_for_test()
	return error


static func consume_encounter() -> EmberEncounterResource:
	if _pending_encounter == null:
		return null
	_active_encounter = _pending_encounter
	_pending_encounter = null
	_active_party_snapshot = _pending_party_snapshot.duplicate(true)
	_pending_party_snapshot = {}
	_active_inventory_snapshot = _pending_inventory_snapshot.duplicate(true)
	_pending_inventory_snapshot = {}
	_active_strategy_snapshot = _pending_strategy_snapshot.duplicate()
	_pending_strategy_snapshot = []
	_result_applied = false
	return _active_encounter


static func active_party_snapshot() -> Dictionary:
	return _active_party_snapshot.duplicate(true)


static func active_hero_ids_snapshot() -> Array[String]:
	return _party_ids_snapshot.duplicate()


static func _unlock_party() -> void:
	if _locked_progress != null:
		var progress := _locked_progress.get_ref() as EmberExploreState
		if progress != null:
			progress.combat_party_locked = false
	_locked_progress = null
	_party_ids_snapshot = []


static func active_inventory_snapshot() -> Dictionary:
	return _active_inventory_snapshot.duplicate(true)


static func active_strategy_snapshot() -> Array[String]:
	return _active_strategy_snapshot.duplicate()


static func finish(
	tree: SceneTree,
	outcome: String,
	progress: EmberExploreState,
	combat_state: Dictionary = {},
) -> Error:
	if tree == null or outcome not in ["victory", "defeat"]:
		return ERR_INVALID_DATA
	if isolated_editor_process_requested(): return ERR_UNAVAILABLE
	# A defeated attempt is never a persistent result. The defeat screen must
	# either rebuild the active encounter from its pre-battle copies or load an
	# existing save through `load_save`; only victory crosses this commit point.
	if outcome == "defeat":
		return ERR_UNAVAILABLE
	if _result_applied:
		return ERR_ALREADY_IN_USE
	var encounter := _active_encounter
	if encounter == null:
		return ERR_INVALID_DATA
	# Set this before mutating progress or changing scenes. A double click, Enter
	# repeat, or a delayed UI signal must never grant the outcome twice.
	_result_applied = true
	var flag_id := encounter.flag_for_outcome(outcome).strip_edges()
	var report := CombatResult.build(encounter, combat_state, outcome, false)
	var host: Node = _in_place_host.get_ref() if _in_place_host != null else null
	if is_instance_valid(host): host.prepare_return(combat_state, outcome == "victory")
	_return_rewards.clear()
	var xp_rows: Array[Dictionary] = []
	if progress != null:
		xp_rows = progress.apply_combat_result(
			combat_state,
			false,
			int(report.get("xpReward", 0)),
			outcome == "victory",
		)
		if not flag_id.is_empty():
			progress.set_flag(flag_id, true, false)
		progress.apply_combat_counters(report.get("counterDeltas", {}), false)
		# Loot and the victory flag share one save boundary. The return queue only
		# presents the receipt; closing it or loading immediately cannot lose loot.
		for raw_step in report.get("lootSteps", []):
			var item_id := str(raw_step.get("itemId", ""))
			var before := int(progress.inventory.get(item_id, 0))
			var granted := progress.grant_item(item_id, int(raw_step.get("count", 1)), false)
			var added := int(progress.inventory.get(item_id, before)) - before
			if granted.get("ok", false) and added > 0:
				_return_rewards.append({
					"itemId": item_id,
					"nameRu": str(granted.nameRu),
					"count": added,
				})
		progress.save_autosave()
		if not is_instance_valid(host): progress.arm_saved_spawn_restore()
	if is_instance_valid(host) and host.get("victory_receipt") is Dictionary:
		host.set("victory_receipt", {
			"encounterId": encounter.encounter_id,
			"name": encounter.display_name,
			"turns": int(combat_state.get("turn", 1)),
			"defeated": (report.get("defeatedEnemyIds", []) as Array).size(),
			"xpRows": xp_rows,
			"loot": _return_rewards.duplicate(true),
		})
	_return_action_id = encounter.action_for_outcome(outcome).strip_edges()
	var return_path := _return_scene_path
	_active_encounter = null
	_active_party_snapshot = {}
	_unlock_party()
	_active_inventory_snapshot = {}
	_active_strategy_snapshot = []
	_return_scene_path = ""
	_in_place_host = null
	if is_instance_valid(host):
		host.call_deferred("finish_in_place")
		return OK
	if return_path.get_file().get_basename() in EmberMapTransition.RETIRED_MAP_IDS or return_path.is_empty() or not ResourceLoader.exists(return_path):
		return_path = progress.resume_scene_path() if progress != null else EmberMapTransition.scene_path(EmberMapTransition.DEFAULT_MAP_ID)
	if return_path.is_empty() or not ResourceLoader.exists(return_path):
		_return_action_id = ""
		_return_rewards.clear()
		return ERR_FILE_NOT_FOUND
	return tree.change_scene_to_file(return_path)


static func load_save(
	tree: SceneTree,
	progress: EmberExploreState,
	save_kind: String,
	slot := -1,
) -> Error:
	if tree == null or progress == null or _active_encounter == null:
		return ERR_INVALID_DATA
	var metadata := {}
	if save_kind == "autosave":
		metadata = progress.autosave_metadata()
	elif save_kind == "manual":
		metadata = progress.slot_metadata(slot)
	else:
		return ERR_INVALID_DATA
	if not bool(metadata.get("exists", false)):
		return ERR_FILE_NOT_FOUND
	# Parse, migrate and normalize through the existing save owner, but keep the
	# live autoload untouched until both the save and destination scene are valid.
	var staged := EmberExploreState.new()
	staged.active_slot = progress.active_slot
	staged.storage_root = progress.storage_root
	staged.legacy_storage_root = progress.legacy_storage_root
	staged.persistence_enabled = progress.persistence_enabled
	staged.restore_enabled = progress.restore_enabled
	var loaded := (
		staged.load_autosave()
		if save_kind == "autosave"
		else staged.load_slot(slot)
	)
	if not loaded:
		staged.free()
		return ERR_FILE_CORRUPT
	var target_path := staged.resume_scene_path()
	if target_path.is_empty() or not ResourceLoader.exists(target_path):
		staged.free()
		return ERR_FILE_NOT_FOUND
	var target_scene := ResourceLoader.load(target_path) as PackedScene
	if target_scene == null:
		staged.free()
		return ERR_CANT_OPEN
	var error := tree.change_scene_to_packed(target_scene)
	if error != OK:
		staged.free()
		return error
	progress.adopt_loaded_save(staged)
	staged.free()
	abandon_active_encounter()
	return OK


static func abandon_active_encounter() -> void:
	_in_place_host = null
	_unlock_party()
	_pending_encounter = null
	_active_encounter = null
	_pending_party_snapshot = {}
	_active_party_snapshot = {}
	_pending_inventory_snapshot = {}
	_active_inventory_snapshot = {}
	_pending_strategy_snapshot = []
	_active_strategy_snapshot = []
	_return_scene_path = ""
	_return_action_id = ""
	_return_rewards.clear()
	_result_applied = false


static func consume_return_action() -> String:
	var result := _return_action_id
	_return_action_id = ""
	return result


static func consume_return_rewards() -> Array[Dictionary]:
	var result := _return_rewards
	_return_rewards = []
	return result


static func clear_for_test() -> void:
	abandon_active_encounter()
