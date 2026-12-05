extends SceneTree
## Production defeat lifecycle gate: the failed attempt never crosses into the
## persistent owner, Retry restores pre-battle copies with a new seed, and the
## result modal can load an existing manual save or autosave.

const Fixture = preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ENCOUNTER_ID := "colored_crossing_demo"
const VISUAL_ARG := "--visual"
const MANUAL_SPAWN := Vector3(43.25, 5.0, 27.5)
const AUTO_SPAWN := Vector3(18.75, 6.0, 38.5)
var _directory := ""
var _source_scene := ""
var _source: PackedScene
var _setup: Dictionary = {}


func _init() -> void:
	_directory = "user://ember-tests/combat-defeat-retry-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	# Shared native items supply the wallet; no historical content is supplied.
	_setup = Fixture.prepare(self, _directory)
	_setup.coverage_texture = Fixture.placeholder_coverage()
	call_deferred("_run")


func _run() -> void:
	var errors: Array[String] = []
	var progress := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
	if progress == null:
		printerr("FAIL combat defeat/retry: progress autoload missing")
		quit(1)
		return
	if _setup.error != OK or not _setup.progress_isolated:
		printerr("FAIL combat defeat/retry: fixture/progress isolation failed")
		quit(1)
		return
	var map_id := "retry_fixture_%d" % OS.get_process_id()
	_source = Fixture.save_map(map_id, _directory)
	if _source == null:
		printerr("FAIL combat defeat/retry: could not save/reopen native exploration fixture")
		quit(1)
		return
	_source_scene = EmberMapTransition.scene_path(map_id)
	var fixture_path := _directory.path_join(map_id + ".tscn")
	var fixture_hash := FileAccess.get_sha256(fixture_path)
	var root_path := _directory
	progress.persistence_enabled = true
	progress.restore_enabled = true
	progress.reset_new_game()
	if not progress.set_active_hero_ids(EmberPartyState.HERO_IDS, false):
		printerr("FAIL combat defeat/retry: four-hero fixture selection was refused")
		quit(1)
		return
	var manual_bytes := PackedByteArray()
	var autosave_bytes := PackedByteArray()

	if change_scene_to_file(_source_scene) != OK:
		errors.append("could not open exploration fixture")
	else:
		await scene_changed
		await process_frame
		var map := current_scene.get_node("Map") as EmberMapLoader
		if map.hydrate_legacy_regions or FileAccess.file_exists(EmberPack.map_path(map_id)):
			errors.append("native source fixture unexpectedly depends on map JSON")
		(current_scene.get_node("Player") as EmberPlayer).global_position = MANUAL_SPAWN
		_set_party_values(progress, 17, 12)
		progress.inventory["herb"] = 3
		progress.flags = {"loaded_marker": "manual"}
		if not progress.save_slot(0):
			errors.append("manual fixture save could not be written")
		(current_scene.get_node("Player") as EmberPlayer).global_position = AUTO_SPAWN
		_set_party_values(progress, 9, 6)
		progress.inventory["herb"] = 1
		progress.flags = {"loaded_marker": "autosave"}
		if not progress.save_autosave():
			errors.append("autosave fixture could not be written")
		manual_bytes = _file_bytes(progress.save_path(0))
		autosave_bytes = _file_bytes(progress.autosave_path())
		# Freeze these isolated files so Retry must preserve their exact bytes.
		progress.persistence_enabled = false
		_set_party_values(progress, 13, 7)
		progress.inventory["herb"] = 2
		progress.flags = {"attempt_marker": "prebattle"}
		var prebattle_party := progress.combat_party_snapshot()
		var prebattle_inventory := progress.combat_inventory_snapshot()
		EmberCombatTransition.clear_for_test()
		var enter_error := EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress)
		if enter_error != OK:
			errors.append("valid authored encounter rejected defeat/retry fixture: %d · %s" % [enter_error, EmberCombatTransition.last_start_error])
		else:
			await scene_changed
			await process_frame
			var hud := current_scene.find_child("CombatHUD", true, false)
			if hud == null:
				errors.append("Combat Lab HUD missing")
			else:
				var first_state: Dictionary = hud.call("state_snapshot")
				var first_seed := int(first_state.get("rngSeed", 0))
				var persistent_party := progress.party.duplicate(true)
				var persistent_inventory := progress.inventory.duplicate(true)
				var persistent_flags := progress.flags.duplicate(true)
				_force_spent_defeat(hud)
				await process_frame
				_assert_defeat_modal(hud, errors)
				if EmberCombatTransition.finish(self, "defeat", progress, hud.call("state_snapshot")) != ERR_UNAVAILABLE:
					errors.append("defeat could still cross the persistent result commit point")
				if progress.party != persistent_party or progress.inventory != persistent_inventory or progress.flags != persistent_flags:
					errors.append("defeated attempt mutated persistent party, inventory or flags")
				var retry := current_scene.find_child("CombatResultRetry", true, false) as Button
				if retry == null:
					errors.append("defeat modal has no Retry button")
				else:
					retry.pressed.emit()
					await process_frame
					var retried: Dictionary = hud.call("state_snapshot")
					_assert_retry_state(
						retried, first_seed, prebattle_party, prebattle_inventory, _hero_cells(first_state), errors
					)
					if progress.party != persistent_party or progress.inventory != persistent_inventory or progress.flags != persistent_flags:
						errors.append("Retry mutated persistent party, inventory or flags")
					if _file_bytes(progress.save_path(0)) != manual_bytes or _file_bytes(progress.autosave_path()) != autosave_bytes:
						errors.append("Retry wrote a manual save or autosave")

					_force_spent_defeat(hud)
					await process_frame
					var mismatched_payload := progress.capture_save("manual", 1)
					mismatched_payload["saveKind"] = "autosave"
					if not _write_json(progress.save_path(1), mismatched_payload):
						errors.append("mismatched save fixture could not be written")
					var progress_before_failed_load := _progress_snapshot(progress)
					var handoff_party_before_failed_load := EmberCombatTransition.active_party_snapshot()
					var handoff_inventory_before_failed_load := EmberCombatTransition.active_inventory_snapshot()
					if EmberCombatTransition.load_save(self, progress, "manual", 1) != ERR_FILE_CORRUPT:
						errors.append("mismatched save was not rejected as corrupt")
					if _progress_snapshot(progress) != progress_before_failed_load:
						errors.append("failed load partially mutated persistent progress")
					if (
						EmberCombatTransition.active_party_snapshot() != handoff_party_before_failed_load
						or EmberCombatTransition.active_inventory_snapshot() != handoff_inventory_before_failed_load
					):
						errors.append("failed load changed the active defeat handoff")
					DirAccess.remove_absolute(ProjectSettings.globalize_path(progress.save_path(1)))
					if EmberCombatTransition.load_save(self, progress, "manual", 2) != ERR_FILE_NOT_FOUND:
						errors.append("missing load slot did not fail without leaving combat")
					var load_button := current_scene.find_child("CombatResultLoad", true, false) as Button
					if load_button == null:
						errors.append("defeat modal has no load-save button")
					else:
						load_button.pressed.emit()
						await process_frame
						_assert_load_choices(errors)
						var state_before_blocked_retry: Dictionary = hud.call("state_snapshot")
						var retry_event := InputEventKey.new()
						retry_event.pressed = true
						retry_event.keycode = KEY_R
						hud.call("_unhandled_input", retry_event)
						await process_frame
						var load_panel_after_retry := current_scene.find_child("CombatDefeatLoadPanel", true, false) as Control
						var first_slot_after_retry := current_scene.find_child("CombatDefeatLoadSlot1", true, false) as Button
						if (
							hud.call("state_snapshot") != state_before_blocked_retry
							or not load_panel_after_retry.visible
							or root.gui_get_focus_owner() != first_slot_after_retry
						):
							errors.append("R bypassed the open defeat load panel")
						if VISUAL_ARG in OS.get_cmdline_user_args():
							await process_frame
							var capture_path := root_path.path_join("defeat-load.png")
							DirAccess.make_dir_recursive_absolute(
								ProjectSettings.globalize_path(capture_path.get_base_dir())
							)
							var capture_error := root.get_texture().get_image().save_png(capture_path)
							print(
								"READY combat defeat/load visual gate · capture=",
								ProjectSettings.globalize_path(capture_path),
								" · error=",
								capture_error,
							)
							return
						var back_button := current_scene.find_child("CombatDefeatLoadBack", true, false) as Button
						back_button.pressed.emit()
						await process_frame
						var load_panel := current_scene.find_child("CombatDefeatLoadPanel", true, false) as Control
						if load_panel.visible or root.gui_get_focus_owner() != retry:
							errors.append("Back did not return load-only choices to focused Retry")
						load_button.pressed.emit()
						await process_frame
						var manual_button := current_scene.find_child("CombatDefeatLoadSlot1", true, false) as Button
						manual_button.pressed.emit()
						await scene_changed
						await process_frame
						_assert_loaded_state(progress, "manual", 17, 12, 3, errors)
						(current_scene.get_node("Player") as EmberPlayer).global_position = AUTO_SPAWN
						_set_party_values(progress, 9, 6)
						progress.inventory["herb"] = 1
						progress.flags = {"loaded_marker": "autosave"}
						progress.persistence_enabled = true
						if not progress.save_autosave():
							errors.append("autosave fixture could not be refreshed")
						progress.persistence_enabled = false
						if not progress.load_slot(0):
							errors.append("manual fixture could not be restored before autosave test")

						var second_enter := EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress)
						if second_enter != OK:
							errors.append("could not re-enter encounter for autosave load")
						else:
							await scene_changed
							await process_frame
							var second_hud := current_scene.find_child("CombatHUD", true, false)
							_force_spent_defeat(second_hud)
							await process_frame
							(current_scene.find_child("CombatResultLoad", true, false) as Button).pressed.emit()
							await process_frame
							(current_scene.find_child("CombatDefeatLoadAutosave", true, false) as Button).pressed.emit()
							await scene_changed
							await process_frame
							_assert_loaded_state(progress, "autosave", 9, 6, 1, errors)

	EmberCombatTransition.clear_for_test()
	if not errors.is_empty():
		printerr("FAIL combat defeat/retry")
		for message in errors:
			printerr(" - ", message)
		quit(1)
		return
	await _test_pair_retry(progress, errors)
	if FileAccess.get_sha256(fixture_path) != fixture_hash:
		errors.append("runtime changed the saved native exploration fixture")
	if not errors.is_empty():
		for message in errors:
			printerr("FAIL active Retry: ", message)
		quit(1)
		return
	print("PASS combat defeat/retry")
	print("  defeated attempts cannot commit HP/MP, inventory, flags or save writes")
	print("  Retry restores pre-battle party/inventory/deployment with a new RNG seed")
	print("  load-only result UI opens three manual slots plus autosave")
	print("  corrupt load failures preserve persistent progress and the active handoff")
	print("  R cannot bypass the load-only panel; Back keeps its focus contract")
	print("  manual save and autosave both clear combat handoff and restore their scene")
	print("  native saved fixture + distinct manual/autosave positions; no historical map/model/JOI input")
	quit(0)


func _test_pair_retry(progress: EmberExploreState, errors: Array[String]) -> void:
	progress.set_active_hero_ids(["mira", "orik"], false)
	var party_before := progress.combat_party_snapshot()
	var inventory_before := progress.combat_inventory_snapshot()
	if EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress) != OK:
		errors.append("pair battle was rejected")
		return
	await scene_changed
	await process_frame
	var hud := current_scene.find_child("CombatHUD", true, false)
	if "--capture-active" in OS.get_cmdline_user_args():
		await _capture_active("ready")
	if not bool(hud.call("_confirm_deployment")):
		errors.append("pair ready deployment could not be confirmed")
	var first: Dictionary = hud.call("state_snapshot")
	var placement := _hero_cells(first)
	_force_spent_defeat(hud)
	hud.call("_retry_encounter")
	var retried: Dictionary = hud.call("state_snapshot")
	if EmberPartyState.combat_hero_ids(retried) != ["mira", "orik"] or retried.get("rngSeed") == first.get("rngSeed"):
		errors.append("Retry lost pair roster or reused seed")
	if _hero_cells(retried) != placement or retried.get("inventory") != inventory_before:
		errors.append("pair Retry lost confirmed placement or inventory")
	for hero_id in ["mira", "orik"]:
		if retried["units"][hero_id]["hp"] != party_before[hero_id]["hp"] or retried["units"][hero_id]["mp"] != party_before[hero_id]["mp"]:
			errors.append("pair Retry did not restore HP/MP")
	if progress.party != party_before or progress.inventory != inventory_before or progress.active_hero_ids != ["mira", "orik"]:
		errors.append("pair Retry changed world")
	if "--capture-active" in OS.get_cmdline_user_args():
		await _capture_active("retry")
	EmberCombatTransition.clear_for_test()


func _capture_active(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var directory := "user://ember-tests/active-party-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := directory.path_join("pair-%s.png" % label)
	var error := root.get_texture().get_image().save_png(path)
	print("CAPTURE active party: ", ProjectSettings.globalize_path(path), " error=", error)


func _hero_cells(state: Dictionary) -> Dictionary:
	var result := {}
	for hero_id in EmberPartyState.combat_hero_ids(state):
		result[hero_id] = state["units"][hero_id]["cell"]
	return result


func _set_party_values(progress: EmberExploreState, hp: int, mp: int) -> void:
	for hero_id in EmberPartyState.HERO_IDS:
		var member: Dictionary = progress.party.get(hero_id, {})
		member["hp"] = hp
		member["mp"] = mp
		progress.party[hero_id] = member


func _force_spent_defeat(hud: Node) -> void:
	var state: Dictionary = hud.call("state_snapshot")
	var units := state.get("units", {}) as Dictionary
	var moved_hero := false
	for raw_id in units:
		var unit := units[raw_id] as Dictionary
		if str(unit.get("team", "")) == "hero":
			unit["hp"] = 0
			unit["mp"] = 0
			if not moved_hero:
				unit["cell"] = Vector2i(0, 0)
				moved_hero = true
			units[raw_id] = unit
	state["units"] = units
	var inventory := (state.get("inventory", {}) as Dictionary).duplicate(true)
	inventory["herb"] = 0
	state["inventory"] = inventory
	hud.set("_state", state)
	hud.call("_refresh")


func _assert_defeat_modal(hud: Node, errors: Array[String]) -> void:
	var state: Dictionary = hud.call("state_snapshot")
	if EmberCombatPrototype.outcome(state) != "defeat":
		errors.append("fixture did not reach defeat")
	var overlay := current_scene.find_child("CombatResultOverlay", true, false) as Control
	var load := current_scene.find_child("CombatResultLoad", true, false) as Button
	var old_return := current_scene.find_child("CombatResultReturn", true, false)
	if overlay == null or not overlay.visible:
		errors.append("defeat did not open the result modal")
	if load == null or not load.visible or old_return != null:
		errors.append("defeat still exposes world return instead of load-save")


func _assert_retry_state(
	state: Dictionary,
	first_seed: int,
	prebattle_party: Dictionary,
	prebattle_inventory: Dictionary,
	first_hero_cells: Dictionary,
	errors: Array[String],
) -> void:
	if EmberCombatPrototype.outcome(state) != "active":
		errors.append("Retry did not rebuild an active encounter")
	if int(state.get("rngSeed", 0)) == first_seed:
		errors.append("Retry reused the previous encounter RNG seed")
	if (state.get("inventory", {}) as Dictionary) != prebattle_inventory:
		errors.append("Retry did not restore the exact pre-battle inventory")
	var units := state.get("units", {}) as Dictionary
	for hero_id in EmberPartyState.HERO_IDS:
		var unit := units.get(hero_id, {}) as Dictionary
		var member := prebattle_party.get(hero_id, {}) as Dictionary
		if int(unit.get("hp", -1)) != int(member.get("hp", -2)) or int(unit.get("mp", -1)) != int(member.get("mp", -2)):
			errors.append("Retry did not restore pre-battle HP/MP for %s" % hero_id)
	if first_hero_cells.size() != EmberPartyState.HERO_IDS.size() or _hero_cells(state) != first_hero_cells:
		errors.append("Retry did not restore the four deployed positions")


func _assert_load_choices(errors: Array[String]) -> void:
	var panel := current_scene.find_child("CombatDefeatLoadPanel", true, false) as Control
	var slot_1 := current_scene.find_child("CombatDefeatLoadSlot1", true, false) as Button
	var slot_2 := current_scene.find_child("CombatDefeatLoadSlot2", true, false) as Button
	var slot_3 := current_scene.find_child("CombatDefeatLoadSlot3", true, false) as Button
	var autosave := current_scene.find_child("CombatDefeatLoadAutosave", true, false) as Button
	if panel == null or not panel.visible:
		errors.append("load-only save choices did not open")
		return
	if slot_1 == null or slot_1.disabled or slot_2 == null or not slot_2.disabled or slot_3 == null or not slot_3.disabled:
		errors.append("manual load choices do not reflect slot metadata")
	if autosave == null or autosave.disabled:
		errors.append("autosave is missing from defeat load choices")
	if root.gui_get_focus_owner() != slot_1:
		errors.append("load-only choices did not focus the first available save")


func _assert_loaded_state(
	progress: EmberExploreState,
	marker: String,
	hp: int,
	mp: int,
	herbs: int,
	errors: Array[String],
) -> void:
	if current_scene == null or current_scene.scene_file_path != _source_scene:
		errors.append("%s did not restore the saved exploration scene" % marker)
	else:
		var player := current_scene.get_node_or_null("Player") as EmberPlayer
		var expected := MANUAL_SPAWN if marker == "manual" else AUTO_SPAWN
		if player == null or not Vector2(player.global_position.x, player.global_position.z).is_equal_approx(Vector2(expected.x, expected.z)):
			errors.append("%s did not restore its own saved player position" % marker)
	if str(progress.flags.get("loaded_marker", "")) != marker:
		errors.append("%s did not restore its saved flags" % marker)
	var mira := progress.party_member_view("mira")
	if int(mira.get("hp", -1)) != hp or int(mira.get("mp", -1)) != mp:
		errors.append("%s did not restore saved party HP/MP" % marker)
	if int(progress.inventory.get("herb", -1)) != herbs:
		errors.append("%s did not restore saved inventory" % marker)
	if not EmberCombatTransition.active_party_snapshot().is_empty() or not EmberCombatTransition.active_inventory_snapshot().is_empty():
		errors.append("%s load left a stale active combat handoff" % marker)


func _file_bytes(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var result := file.get_buffer(file.get_length())
	file.close()
	return result


func _write_json(path: String, payload: Dictionary) -> bool:
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir())
	)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	return true


func _progress_snapshot(progress: EmberExploreState) -> Dictionary:
	return {
		"activeSlot": progress.active_slot,
		"inventory": progress.inventory.duplicate(true),
		"shopStock": progress.shop_stock.duplicate(true),
		"party": progress.party.duplicate(true),
		"equipment": progress.equipment.duplicate(true),
		"openedChests": progress.opened_chests.duplicate(true),
		"flags": progress.flags.duplicate(true),
		"hp": progress.hp,
		"maxHp": progress.max_hp,
		"playtimeSeconds": progress.playtime_seconds,
		"mapId": progress.get("_map_id"),
		"restorePending": progress.get("_restore_pending"),
		"savedMapId": progress.get("_saved_map_id"),
		"savedX": progress.get("_saved_x"),
		"savedY": progress.get("_saved_y"),
		"savedElev": progress.get("_saved_elev"),
		"savedTile": (progress.get("_saved_tile") as Dictionary).duplicate(true),
	}
