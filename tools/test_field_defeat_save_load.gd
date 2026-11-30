extends SceneTree
## Native Lake encounter. Each case requires a freshly isolated Windows user profile.

const MAP := "res://scenes/ember_workshop_lake.tscn"
const CASES := ["autosave", "manual", "refusal-retry", "recovery", "isolated-autosave",
	"legacy", "previous", "ordinary-exit", "victory-recovery", "seed-recovery"]
const LEGACY_HP_RATIO := 0.6

var progress: EmberExploreState
var errors: Array[String] = []
var autosave_path := ""
var manual_path := ""
var tracked_paths: Array[String] = []
var write_paths: Array[String] = []
var departure_signals: Array[String] = []
var progress_signals: Array[String] = []


class DepartingListener extends Node:
	var events: Array[String]

	func record(event: String) -> void:
		events.append(event)

	func record_leader(_leader_id: String) -> void:
		record("leader")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sandbox := OS.get_environment("EMBER_FIELD_DEFEAT_TEST_ROOT").replace("\\", "/").trim_suffix("/")
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	var args := OS.get_cmdline_user_args()
	if sandbox.is_empty() or not actual.to_lower().begins_with(sandbox.path_join("appdata").to_lower() + "/"):
		_setup_error("isolated APPDATA profile required")
		return
	if args.size() != 1 or args[0] not in CASES:
		_setup_error("select one case: " + ", ".join(CASES))
		return
	var test_case := args[0]
	progress = root.get_node("EmberExploreProgress") as EmberExploreState
	autosave_path = progress.autosave_path()
	manual_path = progress.save_path(0)
	if test_case == "seed-recovery":
		# Metadata can identify the file, but the save owner rejects the wrong kind.
		var invalid := {"packId": EmberExploreState.PACK_ID, "version": EmberExploreState.SAVE_VERSION, "saveKind": "manual"}
		if FileAccess.file_exists(autosave_path) or not _write_fixture(autosave_path, JSON.stringify(invalid).to_utf8_buffer()):
			_setup_error("could not seed a fresh profile")
		else:
			quit(0)
		return

	var blocked := test_case in ["recovery", "victory-recovery"]
	var intentionally_isolated := test_case == "isolated-autosave"
	var legacy := test_case == "legacy"
	var previous := test_case == "previous"
	if not progress.persistence_enabled or (not progress.save_block_reason().is_empty()) != blocked:
		_setup_error("unexpected startup persistence / recovery state")
		return
	if change_scene_to_file(MAP) != OK:
		_setup_error("could not open the native Lake map")
		return
	await scene_changed
	for frame in 4:
		await physics_frame
	if test_case == "ordinary-exit":
		await _test_ordinary_exit()
		_finish(test_case)
		return
	var world := current_scene
	var player := world.get_node("Player") as EmberPlayer
	var start_position := player.global_position
	var auto := _arrange_profile(player, start_position + Vector3(0, 0, 4), ["protagonist", "orik"], "autosave", 9, 6, 1)
	if not blocked and not progress.save_autosave():
		_setup_error("could not write the autosave fixture")
		return
	var manual := _arrange_profile(player, start_position + Vector3(2, 0, 0), ["orik", "sena"], "legacy" if legacy else "manual", 17, 12, 3)
	var manual_written: bool
	if legacy:
		manual.heroes = EmberPartyState.HERO_IDS.duplicate()
		manual_written = _seed_legacy(manual)
	elif blocked:
		manual_written = _write_fixture(manual_path, JSON.stringify(progress.capture_save("manual", 0)).to_utf8_buffer())
	else:
		manual_written = progress.save_slot(0)
	if not manual_written:
		_setup_error("could not write the manual fixture")
		return
	var corrupt_path := progress.save_path(1)
	if test_case == "refusal-retry":
		var invalid := progress.capture_save("manual", 1)
		invalid["saveKind"] = "autosave"
		if not _write_fixture(corrupt_path, JSON.stringify(invalid).to_utf8_buffer()):
			_setup_error("could not write the invalid slot fixture")
			return
	tracked_paths.assign([autosave_path, manual_path, corrupt_path, progress.save_path(2)])
	if legacy:
		tracked_paths.append_array([progress.legacy_save_path(0), progress.migration_backup_path(0)])
	if previous:
		tracked_paths.append(autosave_path + ".previous")
	var seeded := _disk()
	var manual_source := progress.legacy_save_path(0) if legacy else manual_path
	_expect(_saved_marker(manual_source) == manual.flags.fixture and _saved_marker(autosave_path) == ("" if blocked else "autosave"),
		"initial files do not contain the arranged profiles")
	if intentionally_isolated:
		progress.persistence_enabled = false

	_arrange_profile(player, start_position, ["protagonist", "mira"], "departing", 13, 7, 2)
	progress.set_exploration_leader("protagonist")
	var host := world.get_node("Map/Props/LakeTactics")
	var entry := host.get_node("BattleEntry") as Area3D
	var map := world.get_node("Map") as EmberMapLoader
	var arrival: Vector3 = map.surface_floor_sample(entry.global_position + Vector3.UP * 2.0).position
	player.global_position = arrival + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	player.party_followers.reset_to_leader()
	for frame in 420:
		if host.battle != null and host.presentation_complete:
			break
		await physics_frame
	if host.battle == null or not host.presentation_complete:
		_setup_error("native entry did not open the Lake encounter: " + host.last_error)
		return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	if current_scene != world or not world.is_ancestor_of(hud) or not progress.combat_party_locked:
		_setup_error("battle was not opened in the existing world scene")
		return
	if hud.deployment_snapshot().active and not hud._confirm_deployment():
		_setup_error("could not confirm deployment")
		return
	var first: Dictionary = hud.state_snapshot()
	if first.encounterId != "lake_tactics" or progress.has_pending_spawn_restore():
		_setup_error("expected the live Lake encounter without a pending restore")
		return
	# The route into the arena can cross an exploration autosave trigger. Publish
	# the original test-owned files again before exercising defeat and its UI.
	if not _restore_seeded_saves(seeded):
		_setup_error("could not restore the distinct prearranged save fixtures")
		return
	if previous:
		var recovery_path := autosave_path + ".previous"
		if DirAccess.rename_absolute(autosave_path, recovery_path) != OK:
			_setup_error("could not arrange the orphaned .previous autosave")
			return
		seeded[recovery_path] = seeded[autosave_path]
		seeded[autosave_path] = null
	var bytes_before := _disk()
	_expect(bytes_before == seeded, "save fixtures no longer match their seed bytes")
	print("FIELD_BEFORE case=", test_case, " disk_autosave=", _saved_marker(autosave_path),
		" disk_manual=", _saved_marker(manual_path), " live=", progress.flags.get("fixture"),
		" persistence=", progress.persistence_enabled, " blocked=", blocked)
	var world_before := _world(player)
	var handoff_before := _handoff()
	progress.saved.connect(func(path: String): write_paths.append(path))
	_watch_notifications(world)
	if test_case == "victory-recovery":
		await _test_unwritten_victory(hud, world.get_instance_id(), manual, bytes_before)
		_finish(test_case)
		return
	_force_defeat(hud)
	_expect(_world(player) == world_before and _handoff() == handoff_before and _disk() == bytes_before,
		"defeat itself changed world, handoff or save files")
	if not _button(hud, "CombatResultLoad").is_visible_in_tree():
		_setup_error("the real defeat overlay did not expose Load")
		return

	if test_case == "refusal-retry":
		await _test_refusal_and_retry(hud, world, player, first, world_before, handoff_before, bytes_before)
	else:
		if blocked:
			var reason := progress.save_block_reason()
			var refused := EmberCombatTransition.load_save(self, progress, "autosave")
			_expect(refused == ERR_FILE_CORRUPT and current_scene == world and progress.save_block_reason() == reason
				and _handoff() == handoff_before and _disk() == bytes_before and write_paths.is_empty(),
				"failed recovery changed the emergency block, encounter or save files")
			print("FIELD_RECOVERY_REFUSAL result=", refused, " still_blocked=", not progress.save_block_reason().is_empty())
		var use_autosave := test_case in ["autosave", "isolated-autosave", "previous"]
		var expected := auto if use_autosave else manual
		var choice := "CombatDefeatLoadAutosave" if use_autosave else "CombatDefeatLoadSlot1"
		await _test_valid_load(hud, world.get_instance_id(), expected, choice, bytes_before, test_case)
	_finish(test_case)


func _watch_notifications(world: Node) -> void:
	var listener := DepartingListener.new()
	listener.events = departure_signals
	world.add_child(listener)
	progress.progress_changed.connect(listener.record.bind("progress"))
	progress.economy_changed.connect(listener.record.bind("economy"))
	progress.exploration_leader_changed.connect(listener.record_leader)
	progress.progress_changed.connect(func(): progress_signals.append("progress"))
	progress.economy_changed.connect(func(): progress_signals.append("economy"))
	progress.exploration_leader_changed.connect(func(_id: String): progress_signals.append("leader"))


func _test_valid_load(hud: Node, world_id: int, expected: Dictionary, choice: String,
		bytes_before: Dictionary, test_case: String) -> void:
	_button(hud, "CombatResultLoad").pressed.emit()
	var slot := _button(hud, choice)
	if not slot.is_visible_in_tree() or slot.disabled:
		_expect(false, "selected save was unavailable in the defeat UI")
		return
	slot.pressed.emit()
	if not await _until(func() -> bool: return current_scene != null and current_scene.get_instance_id() != world_id):
		_expect(false, "load did not reach an exploration scene")
		return
	var loaded_player := current_scene.get_node("Player") as EmberPlayer
	var actual := _world(loaded_player)
	_expect(current_scene.scene_file_path == MAP and _same_xz(actual.position, expected.position), "loaded spawn does not match the selected save")
	_expect(actual.bag == expected.bag and actual.flags == expected.flags and actual.heroes == expected.heroes,
		"loaded inventory, flags or active party differ from the selected save")
	if test_case == "legacy":
		_expect(actual.party.protagonist.x == roundi(progress.max_hp * LEGACY_HP_RATIO), "v1 migration changed the saved HP ratio")
	else:
		_expect(actual.party == expected.party, "loaded HP/MP differ from the selected save")
	_expect(not progress.combat_party_locked and _handoff().values().all(func(value): return value.is_empty()),
		"completed load retained the combat handoff")
	_expect(progress.exploration_leader_id in expected.heroes and loaded_player.controlled_hero_id == progress.exploration_leader_id,
		"the resumed scene did not get an active leader")
	_expect(departure_signals.is_empty() and "economy" in progress_signals and "progress" in progress_signals,
		"save adoption notified the outgoing scene or failed to notify the game after loading")
	if "protagonist" not in expected.heroes:
		_expect("leader" in progress_signals, "the required leader change was never announced")
	_expect(progress.persistence_enabled == (test_case != "isolated-autosave") and progress.save_block_reason().is_empty(),
		"valid load changed the intentional persistence setting or retained the emergency block")
	if test_case in ["recovery", "victory-recovery"]:
		var warning := current_scene.get_node("CanvasLayer/SaveRecoveryWarning") as PanelContainer
		_expect(not warning.visible, "valid load retained the recovery warning")
	var disk_after := _disk()
	var expected_disk := bytes_before.duplicate()
	match test_case:
		"legacy":
			var backup_path := progress.migration_backup_path(0)
			expected_disk[backup_path] = bytes_before[progress.legacy_save_path(0)]
			expected_disk[manual_path] = disk_after[manual_path]
			var migrated: Variant = JSON.parse_string(FileAccess.get_file_as_string(manual_path))
			_expect(migrated is Dictionary and migrated.get("migratedFromVersion") == EmberExploreState.LEGACY_SAVE_VERSION
				and migrated.get("version") == EmberExploreState.SAVE_VERSION and migrated.get("migrationBackup") == backup_path,
				"v1 migration did not publish the converted slot with its verified backup")
			print("FIELD_LEGACY_MIGRATION backup_exact=", disk_after[backup_path] == expected_disk[backup_path],
				" source_exact=", disk_after[progress.legacy_save_path(0)] == bytes_before[progress.legacy_save_path(0)])
		"previous":
			expected_disk[autosave_path] = bytes_before[autosave_path + ".previous"]
			expected_disk[autosave_path + ".previous"] = null
			print("FIELD_PREVIOUS_RECOVERY promoted_exact=", disk_after[autosave_path] == expected_disk[autosave_path])
	print("FIELD_LOAD selected=", expected.flags.fixture, " autosave_same=", disk_after[autosave_path] == bytes_before[autosave_path],
		" manual_same=", disk_after[manual_path] == bytes_before[manual_path], " disk_marker=", _saved_marker(autosave_path),
		" runtime_marker=", actual.flags.get("fixture"), " save_events=", write_paths.size(), " blocked_before=", test_case == "recovery",
		" pending_after=", progress.has_pending_spawn_restore(), " departing_signals=", departure_signals,
		" game_signals=", progress_signals, " expected=", expected, " actual=", actual)
	_expect(disk_after == expected_disk, "load changed save bytes beyond the expected recovery or migration")
	_expect(write_paths.is_empty(), "the departing scene emitted saved during load")


func _test_unwritten_victory(hud: Node, world_id: int, manual: Dictionary, bytes_before: Dictionary) -> void:
	var won: Dictionary = hud.state_snapshot()
	for unit: Dictionary in won.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	hud.set("_state", won)
	hud.call("_refresh")
	var load := _button(hud, "CombatResultLoad")
	var continue_button := _button(hud, "CombatResultContinue")
	var reason := progress.save_block_reason()
	var party_before := progress.party.duplicate(true)
	var inventory_before := progress.inventory.duplicate(true)
	var flags_before := progress.flags.duplicate(true)
	var handoff_before := _handoff()
	_expect(continue_button.is_visible_in_tree() and not load.is_visible_in_tree(),
		"fresh victory must offer Continue before showing recovery")
	continue_button.pressed.emit()
	if not await _until(func() -> bool: return not continue_button.disabled):
		_expect(false, "failed victory write did not return control to the result")
		return
	if not load.is_visible_in_tree() or load.disabled:
		_expect(false, "failed victory write did not offer the existing save choices")
		return
	load.pressed.emit()
	var panel := hud.find_child("CombatDefeatLoadPanel", true, false) as Control
	var corrupt := _button(hud, "CombatDefeatLoadAutosave")
	_expect(panel.is_visible_in_tree() and corrupt.is_visible_in_tree() and not corrupt.disabled,
		"victory did not open the regular choices")
	continue_button.pressed.emit()
	_expect(not hud.get("_transition_in_progress"), "Continue could bypass the open load menu")
	corrupt.pressed.emit()
	if not await _until(func() -> bool: return not corrupt.disabled):
		_expect(false, "rejected autosave did not return to the choices")
		return
	_expect(panel.is_visible_in_tree() and progress.save_block_reason() == reason,
		"rejected autosave cleared recovery protection or closed the choices")
	var feedback := hud.find_child("CombatDefeatLoadFeedback", true, false) as Label
	_expect(feedback.text.contains(str(ERR_FILE_CORRUPT)), "the load menu did not report the rejected autosave")
	_button(hud, "CombatDefeatLoadBack").pressed.emit()
	_expect(continue_button.is_visible_in_tree() and not continue_button.disabled,
		"Back did not restore Continue for a write retry")
	continue_button.pressed.emit()
	if not await _until(func() -> bool: return not continue_button.disabled):
		_expect(false, "the repeated write refusal did not return to the result")
		return
	_expect(current_scene.get_instance_id() == world_id and progress.combat_party_locked
		and progress.save_block_reason() == reason and progress.party == party_before and progress.flags == flags_before
		and progress.inventory == inventory_before
		and _handoff() == handoff_before and _disk() == bytes_before and write_paths.is_empty(),
		"write or load refusal changed the battle, progress or original save bytes")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	hud.call("_unhandled_input", escape)
	var pause := hud.find_child("CombatPauseOverlay", true, false) as Control
	_expect(pause.is_visible_in_tree() and _button(hud, "CombatPauseQuit").is_visible_in_tree(),
		"permanent refusal left no pause exit when saves cannot be loaded")
	var resume := _button(hud, "CombatPauseResume")
	await process_frame
	resume.pressed.emit()
	_expect(root.gui_get_focus_owner() == continue_button, "resuming from pause did not refocus Continue")
	print("VICTORY_RECOVERY choices_available=true retry_available=true original_bytes_exact=", _disk() == bytes_before)
	await _test_valid_load(hud, world_id, manual, "CombatDefeatLoadSlot1", bytes_before, "victory-recovery")


func _test_refusal_and_retry(hud: Node, world: Node, player: EmberPlayer, first: Dictionary,
		world_before: Dictionary, handoff_before: Dictionary, bytes_before: Dictionary) -> void:
	var defeated: Dictionary = hud.state_snapshot()
	var missing := EmberCombatTransition.load_save(self, progress, "manual", 2)
	_expect(missing == ERR_FILE_NOT_FOUND, "missing slot did not return ERR_FILE_NOT_FOUND")
	var live := _live_field(world, hud, player)
	var no_scene := _test_uninstantiable_destination(bytes_before)
	_expect(no_scene == ERR_CANT_CREATE and current_scene == world and hud.state_snapshot() == defeated and progress.combat_party_locked,
		"rejected destination did not leave the same defeated encounter active")
	_expect(_world(player) == world_before and _handoff() == handoff_before and _disk() == bytes_before and write_paths.is_empty(),
		"rejected destination changed data, position, handoff or files")
	_expect(_live_field(world, hud, player) == live and departure_signals.is_empty() and progress_signals.is_empty(),
		"engine rejection changed live battle presentation, mechanism state, input or progress signals")
	_button(hud, "CombatResultLoad").pressed.emit()
	var corrupt := _button(hud, "CombatDefeatLoadSlot2")
	if not corrupt.is_visible_in_tree() or corrupt.disabled:
		_expect(false, "corrupt file could not be selected for the refusal check")
		return
	corrupt.pressed.emit()
	if not await _until(func() -> bool: return not bool(hud.get("_transition_in_progress"))):
		_expect(false, "failed load did not return to the defeat UI")
		return
	var failure_feedback := hud.get("_result_load_feedback") as Label
	_expect(failure_feedback.text.contains(str(ERR_FILE_CORRUPT)), "UI did not report corrupt save")
	_expect(current_scene == world and hud.state_snapshot() == defeated and progress.combat_party_locked,
		"failed load left or modified the defeated battle")
	_expect(_world(player) == world_before and _handoff() == handoff_before and _disk() == bytes_before and write_paths.is_empty(),
		"failed load changed progress, position, handoff or save bytes")
	_button(hud, "CombatDefeatLoadBack").pressed.emit()
	var retry := _button(hud, "CombatResultRetry")
	_expect(retry.is_visible_in_tree() and not retry.disabled, "Retry unavailable after load failure")
	retry.pressed.emit()
	var retried: Dictionary = hud.state_snapshot()
	_expect(current_scene == world and EmberCombatPrototype.outcome(retried) == "active", "Retry did not rebuild the same in-place encounter")
	_expect(_combat_values(retried) == _combat_values(first) and retried.inventory == first.inventory,
		"Retry failed to restore HP/MP, confirmed cells, or battle inventory")
	_expect(_world(player) == world_before and _handoff() == handoff_before and _disk() == bytes_before and write_paths.is_empty(),
		"Retry changed world, handoff or save files")
	_expect(progress_signals.is_empty() and departure_signals.is_empty(), "rejected load or Retry announced a live progress change")
	print("FIELD_REFUSAL_RETRY missing=", missing, " destination_refused=", no_scene, " corrupt_feedback=", failure_feedback.text,
		" roster=", progress.active_hero_ids, " save_events=", write_paths.size(),
		" state=", EmberCombatPrototype.outcome(retried), " changed_seed=", retried.rngSeed != first.rngSeed)


func _test_uninstantiable_destination(bytes_before: Dictionary) -> Error:
	var map_id := "field_defeat_empty_%d" % OS.get_process_id()
	var empty_scene := PackedScene.new()
	empty_scene.take_over_path(EmberMapTransition.scene_path(map_id))
	_expect(ResourceLoader.exists(EmberMapTransition.scene_path(map_id)), "empty destination alias not registered")
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manual_path))
	payload["mapId"] = map_id
	payload["slot"] = 2
	var path := progress.save_path(2)
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	if not _write_fixture(path, bytes):
		_expect(false, "could not write the destination refusal fixture")
		return ERR_INVALID_PARAMETER
	bytes_before[path] = bytes
	var staged := EmberExploreState.new()
	staged.storage_root = progress.storage_root
	staged.legacy_storage_root = progress.legacy_storage_root
	var validated := staged.load_slot(2) and ResourceLoader.load(staged.resume_scene_path()) == empty_scene
	staged.free()
	_expect(validated and not empty_scene.can_instantiate(), "expected a validated slot with a PackedScene rejected by SceneTree")
	return EmberCombatTransition.load_save(self, progress, "manual", 2)


func _live_field(world: Node, hud: Node, player: EmberPlayer) -> Dictionary:
	var host := world.get_node("Map/Props/LakeTactics")
	var mechanisms := {}
	for circuit_name in ["LakeBridge", "LakeKeyCircuit"]:
		var circuit := world.get_node("Map/Props/" + circuit_name)
		var components := {}
		for component: Node in circuit.components():
			components[component.component_id] = [component.get_instance_id(), component.value, component.openness]
		mechanisms[circuit_name] = [circuit.get_instance_id(), circuit.values.duplicate(), components,
			circuit.timer_remaining.duplicate(), circuit.counter_progress.duplicate()]
	var load := _button(hud, "CombatResultLoad")
	var retry := _button(hud, "CombatResultRetry")
	return {"host": host.get_instance_id(), "battle": host.battle.get_instance_id(),
		"hud": hud.get_instance_id(), "presented": host.presentation_complete,
		"camera": root.get_camera_3d().get_instance_id(), "paused": paused, "player_mode": player.process_mode,
		"hud_mode": hud.process_mode, "load": [load.visible, load.disabled], "retry": [retry.visible, retry.disabled],
		"mechanisms": mechanisms}


func _test_ordinary_exit() -> void:
	var player := current_scene.get_node("Player") as EmberPlayer
	progress.flags = {"fixture": "ordinary-exit"}
	var departure := player.global_position
	progress.saved.connect(func(path: String): write_paths.append(path))
	if EmberMapTransition.change_scene(self, "ember_workshop_quarry_rooms", "") != OK:
		_expect(false, "ordinary map transition was rejected")
		return
	await scene_changed
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(autosave_path))
	_expect(write_paths == [autosave_path] and payload is Dictionary and payload.flags.get("fixture") == "ordinary-exit"
		and _same_xz(Vector3(float(payload.x), 0, float(payload.y)), departure),
		"ordinary map transition stopped saving the departing world")
	print("FIELD_ORDINARY_EXIT writes=", write_paths.size(), " marker=", _saved_marker(autosave_path))


func _seed_legacy(expected: Dictionary) -> bool:
	var position: Vector3 = expected.position
	var legacy := {"version": EmberExploreState.LEGACY_SAVE_VERSION, "packId": EmberExploreState.PACK_ID, "slot": 0,
		"mapId": "ember_workshop_lake", "x": position.x, "y": position.z, "elev": position.y,
		"hp": LEGACY_HP_RATIO * 100.0, "maxHp": 100.0, "inventory": expected.bag, "flags": expected.flags}
	return _write_fixture(progress.legacy_save_path(0), JSON.stringify(legacy).to_utf8_buffer())


func _arrange_profile(player: EmberPlayer, position: Vector3, heroes: Array[String],
		marker: String, hp: int, mp: int, herbs: int) -> Dictionary:
	_expect(progress.set_active_hero_ids(heroes, false), "could not set active party in fixture")
	for member: Dictionary in progress.party.values():
		member["hp"] = hp
		member["mp"] = mp
	progress.hp = hp
	progress.inventory["herb"] = herbs
	progress.flags = {"fixture": marker}
	player.global_position = position
	return _world(player)


func _world(player: EmberPlayer) -> Dictionary:
	var values := {}
	for hero_id: String in progress.party:
		var member: Dictionary = progress.party_member_view(hero_id)
		values[hero_id] = Vector2i(int(member.hp), int(member.mp))
	return {"party": values, "bag": progress.inventory.duplicate(true), "flags": progress.flags.duplicate(true),
		"position": player.global_position, "heroes": progress.active_hero_ids.duplicate()}


func _force_defeat(hud: Node) -> void:
	var state: Dictionary = hud.state_snapshot()
	for hero_id in EmberPartyState.combat_hero_ids(state):
		state.units[hero_id]["hp"] = 0
		state.units[hero_id]["mp"] = 0
		state.units[hero_id]["cell"] = Vector2i.ZERO
	state.inventory["herb"] = 0
	hud.set("_state", state)
	hud.call("_refresh")


func _combat_values(state: Dictionary) -> Dictionary:
	var result := {}
	for hero_id in EmberPartyState.combat_hero_ids(state):
		var unit: Dictionary = state.units[hero_id]
		result[hero_id] = [unit.hp, unit.mp, unit.cell]
	return result


func _handoff() -> Dictionary:
	return {"party": EmberCombatTransition.active_party_snapshot(), "bag": EmberCombatTransition.active_inventory_snapshot(),
		"order": EmberCombatTransition.active_strategy_snapshot(), "heroes": EmberCombatTransition.active_hero_ids_snapshot()}


func _disk() -> Dictionary:
	var result := {}
	for path in tracked_paths:
		result[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	return result


func _saved_marker(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return str(payload.get("flags", {}).get("fixture", "")) if payload is Dictionary else ""


func _restore_seeded_saves(seeded: Dictionary) -> bool:
	for path: String in seeded:
		var bytes: Variant = seeded[path]
		if bytes != null and FileAccess.get_file_as_bytes(path) != bytes and not _write_fixture(path, bytes):
			return false
	return true


func _button(hud: Node, name: String) -> Button:
	return hud.find_child(name, true, false) as Button


func _same_xz(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x, a.z).is_equal_approx(Vector2(b.x, b.z))


func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()


func _write_fixture(path: String, contents: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_buffer(contents)
	file.close()
	return written


func _expect(condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)


func _finish(test_case: String) -> void:
	print("FIELD_DEFEAT_RESULT case=", test_case, " failures=", errors.size())
	for message in errors:
		printerr("FAIL: ", message)
	progress.persistence_enabled = false # Prevent an ordinary application-exit save in the fixture.
	quit(0 if errors.is_empty() else 1)


func _setup_error(message: String) -> void:
	printerr("SETUP ERROR: ", message)
	if progress != null:
		progress.persistence_enabled = false
	quit(2)
