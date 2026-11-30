extends SceneTree
## Scene lifecycle gate: exploration -> authored encounter -> exploration ->
## outcome action. No outgoing Node/UI reference is allowed to survive.

const Fixture = preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ENCOUNTER_ID := "colored_crossing_demo"
var _source_scene := ""
var _source: PackedScene
var _directory := ""
var _setup: Dictionary = {}
var _story_fixture := ""
var _story_encounter: EmberEncounterResource


func _init() -> void:
	_directory = "user://ember-tests/encounter-transition-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	# Wallet is still legacy-only; the fixture supplies its display definition,
	# not any historical map/model/shop/action data. Other items are native.
	_setup = Fixture.prepare(self, _directory)
	_setup.coverage_texture = Fixture.placeholder_coverage()
	call_deferred("_run")


func _run() -> void:
	var errors: Array[String] = []
	var progress := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
	if progress == null:
		printerr("FAIL encounter transition: progress autoload missing")
		quit(1)
		return
	progress.persistence_enabled = false
	progress.restore_enabled = false
	if _setup.error != OK or not _setup.progress_isolated:
		printerr("FAIL encounter transition: fixture/progress isolation failed")
		quit(1)
		return
	var map_id := "encounter_fixture_%d" % OS.get_process_id()
	_source = Fixture.save_map(map_id, _directory)
	if _source == null:
		printerr("FAIL encounter transition: could not save/reopen native source fixture")
		quit(1)
		return
	_source_scene = EmberMapTransition.scene_path(map_id)
	var fixture_path := _directory.path_join(map_id + ".tscn")
	var fixture_hash := FileAccess.get_sha256(fixture_path)
	if "--victory-story" in OS.get_cmdline_user_args() and not _seed_victory_story():
		printerr("FAIL: victory story fixture requires a disposable project")
		quit(2)
		return
	progress.reset_new_game()
	progress.set_active_hero_ids(EmberPartyState.HERO_IDS, false)
	var persistent_mira: Dictionary = progress.party.get("mira", {})
	persistent_mira["hp"] = 11
	persistent_mira["mp"] = 13
	progress.party["mira"] = persistent_mira
	progress.inventory["herb"] = 2
	var transition_strategy: Array[String] = ["sena", "orik", "mira", "protagonist"]
	progress.set_battle_strategy(transition_strategy)
	EmberCombatTransition.clear_for_test()
	if change_scene_to_file(_source_scene) != OK:
		errors.append("could not open exploration fixture")
	else:
		await scene_changed
		await process_frame
		# Real autosave/position handoff, exclusively in this fixture's storage.
		progress.persistence_enabled = true
		progress.restore_enabled = true
		var source_player := current_scene.get_node("Player") as EmberPlayer
		source_player.global_position = Vector3(43.25, 5.0, 27.5)
		var departure := Vector2(source_player.global_position.x, source_player.global_position.z)
		if not progress.save_autosave():
			errors.append("could not capture isolated pre-battle position")
		var before_coins := int(progress.inventory.get("coin", 0))
		var before_herbs := int(progress.inventory.get("herb", 0))
		var before_tea := int(progress.inventory.get("qingxin_tea", 0))
		var error := EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress)
		progress.set_battle_strategy(["protagonist", "mira", "orik", "sena"])
		if error != OK:
			errors.append("encounter transition rejected a valid authored battle")
		else:
			await scene_changed
			await process_frame
			var hud := current_scene.find_child("CombatHUD", true, false)
			if EmberCombatTransition.active_strategy_snapshot() != transition_strategy:
				errors.append("combat transition did not keep a deep process-local strategy copy")
			var state: Dictionary = hud.call("state_snapshot") if hud != null else {}
			if str(state.get("encounterId", "")) != ENCOUNTER_ID:
				errors.append("Combat Lab did not consume the pending encounter")
			var battle_mira: Dictionary = (state.get("units", {}) as Dictionary).get("mira", {})
			if int(battle_mira.get("hp", -1)) != 11 or int(battle_mira.get("mp", -1)) != 13:
				errors.append("Combat Lab did not receive the persistent party snapshot")
			if (
				int((state.get("inventory", {}) as Dictionary).get("herb", 0)) != 2
				or (state.get("itemDefinitions", {}) as Dictionary).get("herb", {}).is_empty()
			):
				errors.append("Combat Lab did not receive the shared inventory snapshot")
			var radial := current_scene.find_child("CombatRadialMenu", true, false) as Control
			if radial == null or not radial.visible or radial.get_child_count() < 7:
				errors.append("authored battle did not expose radial movement/actions around the active hero (visible=%s, children=%d)" % [
					str(radial != null and radial.visible), radial.get_child_count() if radial != null else -1,
				])
			var victory_state := state.duplicate(true)
			var units := victory_state.get("units", {}) as Dictionary
			for raw_id in units:
				var unit := units[raw_id] as Dictionary
				if str(unit.get("team", "")) == "enemy":
					unit["hp"] = 0
				elif str(raw_id) == "mira":
					unit["hp"] = 4
					unit["mp"] = 5
				elif str(raw_id) == "orik":
					unit["hp"] = 0
				units[raw_id] = unit
			victory_state["units"] = units
			var spent_inventory := (victory_state.get("inventory", {}) as Dictionary).duplicate(true)
			spent_inventory["herb"] = 1
			victory_state["inventory"] = spent_inventory
			var expected_report := EmberCombatResult.build(
				EmberEncounterCatalog.definition(ENCOUNTER_ID), victory_state, "victory"
			)
			var expected_mira := _xp_row(expected_report.get("xpRows", []), "mira")
			hud.set("_state", victory_state)
			hud.call("_refresh")
			await process_frame
			var result_overlay := current_scene.find_child("CombatResultOverlay", true, false) as Control
			var continue_button := current_scene.find_child("CombatResultContinue", true, false) as Button
			if result_overlay == null or not result_overlay.visible or continue_button == null or not continue_button.visible:
				errors.append("victory did not open a centered Continue result window")
			var result_body := current_scene.find_child("CombatResultPanel", true, false) as Control
			var result_text := _label_texts(result_body) if result_body != null else ""
			if result_body == null or "Монета ×" not in result_text or "Чай цинсинь ×1" not in result_text:
				errors.append("victory result did not preview fixed reward and enemy loot")
			if "+35 XP каждому герою" not in result_text or "Повышение уровня" not in result_text:
				errors.append("victory result did not explain equal XP and level-ups")
			if continue_button == null:
				errors.append("victory could not return to exploration")
			else:
				var first_victory_save: Array[Dictionary] = []
				var on_save := func(path: String) -> void:
					if path == progress.autosave_path():
						var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
						if data is Dictionary:
							first_victory_save.append(data)
				progress.saved.connect(on_save)
				if "--victory-write-failure" in OS.get_cmdline_user_args():
					if not _check_failed_victory_write(progress, victory_state, errors):
						for message in errors:
							printerr("FAIL: ", message)
						quit(1)
						return
				# A repeated UI signal must not start two transitions or apply rewards twice.
				continue_button.pressed.emit()
				continue_button.pressed.emit()
				await scene_changed
				await process_frame
				await process_frame
				if EmberCombatTransition.finish(self, "victory", progress) != ERR_ALREADY_IN_USE:
					errors.append("result transaction accepted a second victory application")
				var returned_mira := progress.party_member_view("mira")
				if (
					int(returned_mira.get("hp", -1)) != int(expected_mira.get("hpAfter", -2))
					or int(returned_mira.get("mp", -1)) != int(expected_mira.get("mpAfter", -2))
				):
					errors.append("battle result did not return progressed HP/MP exactly once")
				for hero_id in EmberPartyState.HERO_IDS:
					var returned_member := progress.party_member_view(hero_id)
					if int(returned_member.get("level", 0)) != 2 or int(returned_member.get("xp", -1)) != 5:
						errors.append("victory XP was not applied exactly once to %s" % hero_id)
				if int(progress.party_member_view("orik").get("hp", -1)) != 1:
					errors.append("fallen Orik did not return from victory at 1 HP")
				if current_scene.scene_file_path != _source_scene:
					errors.append("battle returned to the wrong scene")
				var returned_player := current_scene.get_node_or_null("Player") as EmberPlayer
				if returned_player == null or not Vector2(returned_player.global_position.x, returned_player.global_position.z).is_equal_approx(departure):
					errors.append("battle return lost the saved departure position")
				if not bool(progress.flags.get("colored_crossing_won", false)):
					errors.append("victory result flag was not applied")
				if int(progress.flags.get("combat_victories", 0)) != 1:
					errors.append("victory counter was not applied exactly once")
				if int(progress.flags.get("combat_encounter_colored_crossing_demo_victories", 0)) != 1:
					errors.append("encounter-specific quest counter was not applied")
				if int(progress.flags.get("combat_defeated_total", 0)) != 3:
					errors.append("defeated-enemy counter lost the encounter result")
				if int(progress.flags.get("combat_defeated_tag_swamp", 0)) != 3:
					errors.append("enemy tag counter lost defeated swamp units")
				var expected_loot := _reward_totals(expected_report.get("lootRewards", []))
				var ui := current_scene.find_child("InteractionUI", true, false) as EmberInteractionUi
				if ui == null or (_story_fixture.is_empty() and ui.blocks_movement()):
					errors.append("battle rewards blocked input after return to exploration")
				var toast := current_scene.find_child("CombatRewardUpdate", true, false) as Control
				var receipt := _label_texts(toast) if toast != null else ""
				var granted_coins := 5 + int(expected_loot.get("coin", 0))
				if first_victory_save.is_empty() or int(first_victory_save[0].inventory.get("coin", 0)) != before_coins + granted_coins:
					errors.append("the first victory autosave did not contain the authored reward")
				if first_victory_save.size() != 1:
					errors.append("victory did not publish exactly one autosave")
				if not first_victory_save.is_empty():
					var committed := first_victory_save[0]
					if not committed.flags.get("colored_crossing_won", false) or int(committed.flags.get("combat_victories", 0)) != 1:
						errors.append("the first victory autosave did not contain the once-applied victory flags")
					if int(committed.party.mira.level) != 2 or int(committed.party.mira.xp) != 5:
						errors.append("the first victory autosave did not contain the once-applied XP")
				if not _story_fixture.is_empty():
					if first_victory_save.is_empty() or not first_victory_save[0].flags.get("fixture_victory_story_done", false):
						errors.append("the first victory autosave did not contain the story flag after the presentation wait")
					if ui == null or ui.view_state().mode != EmberInteractionUi.MODE_WAIT:
						errors.append("optional victory presentation did not start")
					else:
						ui.close()
						if not progress.flags.get("fixture_victory_story_done", false):
							errors.append("closing the presentation lost the already committed story progress")
				progress.saved.disconnect(on_save)
				if toast == null or not toast.is_visible_in_tree() or toast.mouse_filter != Control.MOUSE_FILTER_IGNORE:
					errors.append("the battle reward notification is missing or consumes pointer input")
				elif not ("Монета +%d" % granted_coins) in receipt or not "Чай цинсинь +1" in receipt:
					errors.append("the notification did not combine fixed and rolled loot: " + receipt)
				if int(progress.inventory.get("coin", 0)) != before_coins + 5 + int(expected_loot.get("coin", 0)):
					errors.append("victory queue did not grant fixed coins and rolled coins once")
				if int(progress.inventory.get("herb", 0)) != before_herbs - 1 + int(expected_loot.get("herb", 0)):
					errors.append("battle consumption and victory herb loot were not applied exactly once")
				if int(progress.inventory.get("qingxin_tea", 0)) != before_tea + int(expected_loot.get("qingxin_tea", 0)):
					errors.append("victory queue did not grant elite loot once")
				var saved := EmberExploreState.new()
				saved.storage_root = progress.storage_root
				if not saved.load_autosave() or saved.inventory != progress.inventory:
					errors.append("victory inventory was not saved before the notification expired")
				saved.free()
	if not _story_fixture.is_empty():
		_story_encounter.victory_action_script_id = "colored_crossing_victory"
		EmberActionCatalog.delete_native(_story_fixture)
	EmberCombatTransition.clear_for_test()
	if not errors.is_empty():
		printerr("FAIL encounter transition")
		for message in errors:
			printerr(" - ", message)
		quit(1)
		return
	await _test_active_transition(progress, errors)
	if FileAccess.get_sha256(fixture_path) != fixture_hash:
		errors.append("combat round-trip changed the saved source fixture")
	if not errors.is_empty():
		for message in errors:
			printerr("FAIL active encounter transition: ", message)
		quit(1)
		return
	print("PASS encounter transition")
	print("  saved/reopened native exploration fixture; no historical map/model/JOI input")
	print("  isolated progress before autoload readiness; native item catalog, no item JSON input")
	print("  actual fixture autosave restores departure XZ; saved source scene remains unchanged")
	print("  radial battle HUD -> victory modal -> Continue returns to exploration")
	print("  party XP/level-up, fallen-at-1 rule and spent inventory return once")
	print("  fixed and rolled rewards share a click-through notification and survive autosave; repeated Continue grants once")
	quit(0)


func _check_failed_victory_write(progress: EmberExploreState, victory: Dictionary, errors: Array[String]) -> bool:
	var battle := current_scene
	var original := progress.storage_root
	var path := progress.autosave_path()
	var before := FileAccess.get_file_as_bytes(path)
	var party := progress.party.duplicate(true)
	var flags := progress.flags.duplicate(true)
	var inventory := progress.inventory.duplicate(true)
	var blocked_root := _directory.path_join("blocked-victory-save-root")
	var blocker := FileAccess.open(blocked_root, FileAccess.WRITE)
	if blocker == null:
		errors.append("could not arrange a real write refusal")
		return false
	blocker.store_string("an ordinary file cannot be used as a save directory")
	blocker.close()
	progress.storage_root = blocked_root
	var result := EmberCombatTransition.finish(self, "victory", progress, victory)
	progress.storage_root = original
	print("VICTORY_WRITE_REFUSAL result=", result, " same_battle=", current_scene == battle,
		" previous_bytes_preserved=", FileAccess.get_file_as_bytes(path) == before)
	if result != ERR_FILE_CANT_WRITE or current_scene != battle or not progress.combat_party_locked:
		errors.append("failed victory autosave did not leave the encounter available to retry")
		return false
	if FileAccess.get_file_as_bytes(path) != before or progress.party != party or progress.flags != flags or progress.inventory != inventory:
		errors.append("failed victory changed the previous autosave or live progress")
		return false
	return true


func _seed_victory_story() -> bool:
	var expected := OS.get_environment("EMBER_VICTORY_TEST_PROJECT").replace("\\", "/").trim_suffix("/")
	var actual := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if expected.is_empty() or expected != actual or FileAccess.file_exists("res://.git") or DirAccess.dir_exists_absolute("res://.git"):
		return false
	_story_fixture = "fixture_victory_%d" % OS.get_process_id()
	var steps := [{"type":"wait", "sec":10.0}, {"type":"give_item", "itemId":"coin", "count":5},
		{"type":"set_flag", "flag":"fixture_victory_story_done", "value":true}]
	if EmberActionCatalog.write_native({"id": _story_fixture, "steps": steps}) != OK:
		return false
	_story_encounter = EmberEncounterCatalog.definition(ENCOUNTER_ID)
	_story_encounter.victory_action_script_id = _story_fixture
	return true


func _test_active_transition(progress: EmberExploreState, errors: Array[String]) -> void:
	progress.set_active_hero_ids(["orik"], false)
	var encounter := EmberEncounterCatalog.definition(ENCOUNTER_ID)
	var authored_roster := encounter.party_unit_ids.duplicate()
	var world_scene := current_scene
	var original_party := progress.combat_party_snapshot()
	var original_inventory := progress.inventory.duplicate(true)
	# Temporarily narrow only the cached in-memory fixture; never write the Resource.
	encounter.party_unit_ids = PackedStringArray(["mira"])
	var rejected := EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress)
	encounter.party_unit_ids = authored_roster
	if rejected != ERR_INVALID_DATA or EmberCombatTransition.last_start_error.is_empty():
		errors.append("unsupported active roster did not return a readable transition failure")
	if current_scene != world_scene or progress.combat_party_locked or progress.active_hero_ids != ["orik"] or progress.party != original_party or progress.inventory != original_inventory or not EmberCombatTransition.active_party_snapshot().is_empty():
		errors.append("rejected transition mutated scene, world or handoff")
	for roster in [["mira"], ["mira", "orik"]]:
		progress.reset_new_game()
		progress.set_active_hero_ids(roster, false)
		var before := progress.combat_party_snapshot()
		if EmberCombatTransition.change_scene(self, ENCOUNTER_ID, progress) != OK:
			errors.append("active roster transition rejected")
			return
		if progress.set_active_hero_ids(["sena"], false):
			errors.append("pending battle allowed roster mutation")
		await scene_changed
		await process_frame
		var hud := current_scene.find_child("CombatHUD", true, false)
		var state: Dictionary = hud.call("state_snapshot")
		if EmberPartyState.combat_hero_ids(state).size() != roster.size() or progress.set_active_hero_ids(["sena"], false):
			errors.append("active battle gained phantom heroes or allowed roster mutation")
		var copy := EmberCombatTransition.active_hero_ids_snapshot()
		copy.clear()
		if EmberCombatTransition.active_hero_ids_snapshot() != roster:
			errors.append("roster snapshot was not isolated")
		for hero_id in state["units"]:
			if state["units"][hero_id]["team"] == "enemy":
				state["units"][hero_id]["hp"] = 0
		var preview := EmberPartyState.combat_progression_preview(state, 35, true, EmberInteractionContent.item_definitions())
		if EmberCombatTransition.finish(self, "victory", progress, state) != OK:
			errors.append("active victory rejected")
			return
		await scene_changed
		await process_frame
		for hero_id in EmberPartyState.HERO_IDS:
			if hero_id in roster:
				if progress.party[hero_id] != preview["party"][hero_id]:
					errors.append("active victory differs from preview")
			elif progress.party[hero_id] != before[hero_id]:
				errors.append("inactive persistent member changed on victory")
		if progress.combat_party_locked:
			errors.append("victory did not release roster lock")
	EmberCombatTransition.clear_for_test()


func _label_texts(root_node: Node) -> String:
	var result: Array[String] = []
	for child in root_node.find_children("*", "Label", true, false):
		result.append((child as Label).text)
	return "\n".join(result)


func _reward_totals(rewards: Array) -> Dictionary:
	var result := {}
	for raw_reward in rewards:
		var reward: Dictionary = raw_reward
		var item_id := str(reward.get("itemId", ""))
		result[item_id] = int(result.get(item_id, 0)) + int(reward.get("count", 0))
	return result


func _xp_row(rows: Array, hero_id: String) -> Dictionary:
	for raw_row in rows:
		var row: Dictionary = raw_row
		if str(row.get("heroId", "")) == hero_id:
			return row
	return {}
