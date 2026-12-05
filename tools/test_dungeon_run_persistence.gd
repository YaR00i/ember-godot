extends "res://tools/test_dungeon_integration.gd"
## Run record, resume, crash and finish in four separate native Godot processes.
## The crash phase writes its PID to crash-ready.txt and waits for the harness.

const Slot := preload("res://scenes/ember_dungeon/dungeon_run_slot.gd")
const Party := preload("res://scripts/ember_party_state.gd")
const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const STORY_FLAG := "dungeon_slot_origin_probe"
var _phase := ""
var _full_party := false
var _progress: EmberExploreState
var _story_bytes := PackedByteArray()


func _fixture_directory() -> String:
	var key := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--run-slot-key="):
			key = arg.trim_prefix("--run-slot-key=")
	return "user://ember-tests/run-slot-" + key if key.is_valid_identifier() else ""


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--run-slot-phase="):
			_phase = arg.trim_prefix("--run-slot-phase=")
		elif arg == "--full-party":
			_full_party = true
	if _phase not in ["record", "resume", "crash", "finish"]:
		quit(2)
		return
	create_timer(160.0, true).timeout.connect(func(): _check(false, "persistent slot phase timed out: " + _phase))
	_progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if not _check(_setup.progress_isolated and _setup.error == OK, "separate fixture save roots"):
		return
	_progress.persistence_enabled = true
	_progress.restore_enabled = true
	if _phase != "record" and not _check(_progress.load_autosave(), "load fixture story save from earlier process"):
		return
	change_scene_to_file(ISLAND)
	await scene_changed
	await physics_frame
	if _phase == "record":
		if _full_party and not _check(_progress.set_active_hero_ids(Party.HERO_IDS, false), "select four heroes on island"):
			return
		_progress.inventory["herb"] = 9
		_progress.set_flag(STORY_FLAG, "before", false)
		_progress.set_party_follow_mode("train")
		if not _check(_progress.save_autosave(), "fixture story save written"):
			return
	_story_bytes = FileAccess.get_file_as_bytes(_progress.autosave_path())
	if not _check(not _story_bytes.is_empty(), "nonempty story bytes"):
		return
	match _phase:
		"record":
			if not await _record():
				return
		"resume", "crash", "finish":
			if not await _resume():
				return
	if not _check(_story_unchanged(), "story autosave stays byte-identical"):
		return
	print("DUNGEON_SLOT PASS phase=", _phase, " pid=", OS.get_process_id(), " evidence=", ProjectSettings.globalize_path(_directory))
	_progress.persistence_enabled = false
	if _phase == "record":
		current_scene._pause_ui._quit_game()
		return
	quit(0)


func _record() -> bool:
	await _choose_dungeon_menu()
	var seed := current_scene.find_child("ExploreDungeonSeed", true, false) as LineEdit
	seed.text = "4"
	current_scene.find_child("ExploreDungeonStartSeed", true, false).pressed.emit()
	await scene_changed
	var dungeon: Node = current_scene
	await process_frame
	var first := _read_slot()
	if not _check(dungeon.run_seed == 4 and not first.is_empty() and first.victories.is_empty(), "seeded start and safe opening checkpoint"):
		return false
	var active: Array[String] = Party.HERO_IDS if _full_party else Party.STARTING_HERO_IDS
	if not _check(first.explore.activeHeroIds == Array(active), "new dungeon keeps the selected roster"):
		return false
	if not await _check_cache(dungeon, dungeon._player, _progress):
		return false
	_progress.party.mira.xp = Party.xp_to_next(1) - 1
	if not await _win_live(dungeon, int(Layout.BATTLE_STAGES[0][0])):
		return false
	if not _check(int(_progress.party_member_view("mira").level) > 1, "victory levels Mira up"):
		return false
	if not await _win_live(dungeon, Layout.HARD_SLOT) or not await _check_branch_reward(dungeon, Layout.HARD_SLOT):
		return false
	await process_frame
	var autosaved := _read_slot()
	if not _check(autosaved.get("victories", []).size() == 2 and "ember_dungeon:branch_reward" in autosaved.explore.openedChests
			and "ember_dungeon:run_chest" in autosaved.explore.openedChests
			and autosaved.explore.worldItems.has("dungeon_cache_crate"),
			"branch, chest and XP reached one safe checkpoint"):
		return false
	if not _check(not _equip_branch_reward(dungeon, Layout.HARD_SLOT).is_empty(), "equip an item from the branch chest"):
		return false
	for _index in active.size():
		if dungeon._player.controlled_hero_id == "protagonist":
			break
		dungeon._player.cycle_controlled_hero()
	_progress.set_party_follow_mode("train")
	await physics_frame
	await _escape()
	dungeon.find_child("ExploreDungeonSave", true, false).pressed.emit()
	var saved := _read_slot()
	if not _check(saved.get("leader") == "protagonist" and saved.get("followMode") == "train"
			and saved.get("heroPoses", {}).size() == active.size() and _same_progress(saved.explore, _progress.capture_save()),
			"manual save includes hero positions, equipment, inventories, levels and resources"):
		return false
	print("DUNGEON_SLOT RECORD ", {"seed": saved.seed, "layout": saved.structure, "leader": saved.leader,
		"miraLevel": saved.explore.party.mira.level, "chests": saved.explore.openedChests, "slots": [1, Layout.HARD_SLOT]})
	return true


func _resume() -> bool:
	var saved := _read_slot()
	if not _check(not saved.is_empty(), "prior-process dungeon checkpoint present"):
		return false
	var original := current_scene
	var slot_bytes := FileAccess.get_file_as_bytes(_progress.dungeon_run_path())
	_progress.set_flag(STORY_FLAG, "updated in current process", false)
	_progress.set_exploration_leader("protagonist")
	await _choose_dungeon_menu()
	var new_button := original.find_child("ExploreVisitTestLocation", true, false) as Button
	new_button.pressed.emit()
	var replace := original.find_child("ExploreDungeonReplaceConfirm", true, false) as ConfirmationDialog
	if not _check(replace.visible and current_scene == original and FileAccess.get_file_as_bytes(_progress.dungeon_run_path()) == slot_bytes,
			"new attempt requires confirmation and leaves the saved run in place"):
		return false
	replace.hide()
	original.find_child("ExploreDungeonContinue", true, false).pressed.emit()
	await scene_changed
	var dungeon: Node = current_scene
	if not _check(dungeon._run_structure == saved.structure and Slot.cards_match(saved.cards, dungeon._run_cards) and dungeon.run_seed == int(saved.seed)
			and _same_progress(saved.explore, _progress.capture_save()) and _progress.exploration_leader_id == saved.leader
			and dungeon._player.controlled_hero_id == saved.leader and _progress.party_follow_mode == saved.followMode,
			"new process restores the same maps, cards, party, items, equipment, HP/MP and XP"):
		return false
	if not _check(dungeon.cleared_count == 2 and dungeon.chosen_branch_slot == Layout.HARD_SLOT
			and dungeon.get_node_or_null("Map/Props/SkippedBranchGate") != null and _entries_match(dungeon, [Layout.FINAL_SLOT]),
			"only the unfinished encounter is active and the unused branch is sealed"):
		return false
	for id in saved.heroPoses:
		var before: Array = saved.heroPoses[id].position
		var after: Array = dungeon._capture_run_poses()[id].position
		if not _check(Vector3(before[0], before[1], before[2]).distance_to(Vector3(after[0], after[1], after[2])) < 0.15,
				"world position restored for " + str(id)):
			return false
	var cache: Node3D = dungeon.get_node_or_null("Map/Props/PressureCache")
	var crate: Node3D = cache.get_node("CacheCrate")
	var crate_at: Array = saved.explore.worldItems.dungeon_cache_crate.position
	for frame in range(120):
		if cache.get("openness") > 0.98:
			break
		await physics_frame
	if not _check(cache.get("openness") > 0.98 and crate.global_position.distance_to(Vector3(crate_at[0], crate_at[1], crate_at[2])) < 0.15,
			"restored crate still opens the physical pressure-cache grate"):
		return false
	var pocket := _progress.inventory.duplicate()
	dungeon.get_node("Map/Regions/BranchReward").activate()
	if not _check(_progress.inventory == pocket, "restored chest cannot grant again"):
		return false
	if _phase == "resume":
		await _escape()
		dungeon.find_child("ExploreReturnFromDungeon", true, false).pressed.emit()
		var leave := dungeon.find_child("ExploreDungeonLeaveConfirmation", true, false) as ConfirmationDialog
		if not _check(leave.visible, "early save and leave asks for confirmation"):
			return false
		leave.get_ok_button().pressed.emit()
		await scene_changed
		return _check(_on_origin() and _read_slot().get("victories", []).size() == 2, "early exit saves the current run and restores live story state")
	if _phase == "crash":
		await process_frame
		var checkpoint := FileAccess.get_file_as_bytes(_progress.dungeon_run_path())
		var hud: Node = await _live_hud(dungeon, Layout.FINAL_SLOT)
		if hud == null:
			return false
		hud._state.units.mira.hp = 0
		hud._state.turn += 4
		_progress.save_autosave()
		await process_frame
		if not _check(not dungeon.save_run_checkpoint() and _story_unchanged()
				and FileAccess.get_file_as_bytes(_progress.dungeon_run_path()) == checkpoint,
				"active battle cannot publish temporary state"):
			return false
		var marker := FileAccess.open(_directory.path_join("crash-ready.txt"), FileAccess.WRITE)
		marker.store_string(str(OS.get_process_id()))
		marker.close()
		print("DUNGEON_SLOT CRASH_READY pid=", OS.get_process_id())
		await create_timer(100).timeout
		return _check(false, "external crash harness did not terminate active battle")
	return await _finish(dungeon)


func _finish(dungeon: Node) -> bool:
	if not await _win_live(dungeon, Layout.FINAL_SLOT):
		return false
	var receipt := _read_slot()
	if not _check(receipt.get("victories", []).size() == 3 and dungeon._run_exit.is_in_group("ember_interact"),
			"final victory records rewards and opens the exit in the same checkpoint"):
		return false
	var valid_bytes := FileAccess.get_file_as_bytes(_progress.dungeon_run_path())
	var invalid := receipt.duplicate(true)
	invalid.explore.erase("party")
	if not _check(not _progress.write_dungeon_run(Slot.seal(invalid), Slot.error_for.bind(_progress))
			and FileAccess.get_file_as_bytes(_progress.dungeon_run_path()) == valid_bytes,
			"an invalid candidate cannot replace the last valid save"):
		return false
	if not _check(dungeon.save_run_and_leave() == OK, "leave a victorious run before collecting its summary"):
		return false
	await scene_changed
	var resumed := EmberMapTransition.start_dungeon(self, _progress, 0, false, true)
	if not _check(resumed.code == OK, "resume from the final victory checkpoint"):
		return false
	await scene_changed
	dungeon = current_scene
	if not _check(dungeon._run_exit.is_in_group("ember_interact") and _same_progress(receipt.explore, _progress.capture_save()),
			"restored final exit remains unlocked and awards stay identical"):
		return false
	var totals := _progress.capture_save()
	dungeon._player.global_position = dungeon._run_exit.global_position + Vector3.UP * 0.04
	dungeon._player.reset_physics_interpolation()
	dungeon._player._try_interact()
	if not _check(dungeon._run_summary.visible and "Опыт и уровни" in dungeon._run_summary.dialog_text, "F opens the run receipt"):
		return false
	dungeon._run_summary.hide()
	dungeon._player._try_interact()
	if not _check(dungeon._run_summary.visible and _same_progress(totals, _progress.capture_save()), "repeat interaction releases no payout"):
		return false
	dungeon._run_summary.get_ok_button().pressed.emit()
	await scene_changed
	if not _check(_on_origin() and not _progress.read_dungeon_run().present, "completed run returns and frees active slot"):
		return false
	if not await _check_bad_slots(receipt):
		return false
	var new_run := EmberMapTransition.start_dungeon(self, _progress, 11)
	if not _check(new_run.code == OK, "fresh attempt after completed run"):
		return false
	await scene_changed
	dungeon = current_scene
	await process_frame
	await _escape()
	dungeon.find_child("ExploreDungeonRestart", true, false).pressed.emit()
	var restart := dungeon._restart_confirmation as ConfirmationDialog
	if not _check(restart.visible, "restart requires confirmation"):
		return false
	restart.get_ok_button().pressed.emit()
	await scene_changed
	dungeon = current_scene
	await process_frame
	if not _check(dungeon.run_seed == 11 and dungeon.cleared_count == 0 and _read_slot().get("victories", []).is_empty(),
			"restart preserves seed and recreates the starting checkpoint"):
		return false
	await _escape()
	dungeon.find_child("ExploreDungeonDiscard", true, false).pressed.emit()
	var abandon := dungeon.find_child("ExploreDungeonDiscardConfirm", true, false) as ConfirmationDialog
	if not _check(abandon.visible and _progress.read_dungeon_run().present, "discard is confirmed before removing the slot"):
		return false
	abandon.get_ok_button().pressed.emit()
	await scene_changed
	return _check(_on_origin() and not _progress.read_dungeon_run().present, "explicit discard removes run without writing story")


func _check_bad_slots(valid: Dictionary) -> bool:
	var path := _progress.dungeon_run_path()
	_write_fixture(path, "{bad json")
	var corrupt := EmberMapTransition.start_dungeon(self, _progress, 0, false, true)
	if not _check(corrupt.code != OK and "повреждён" in corrupt.message and FileAccess.get_file_as_string(path) == "{bad json",
			"damaged slot is refused and preserved"):
		return false
	var incompatible := valid.duplicate(true)
	incompatible.layoutRevision = int(incompatible.layoutRevision) + 1
	var text := JSON.stringify(Slot.seal(incompatible))
	_write_fixture(path, text)
	var old_revision := EmberMapTransition.start_dungeon(self, _progress, 0, false, true)
	if not _check(old_revision.code != OK and "версией генератора" in old_revision.message and FileAccess.get_file_as_string(path) == text,
			"incompatible layout revision is explained without overwriting"):
		return false
	incompatible = valid.duplicate(true)
	incompatible.structure = "changed"
	_write_fixture(path, JSON.stringify(Slot.seal(incompatible)))
	if not _check(EmberMapTransition.start_dungeon(self, _progress, 0, false, true).code != OK and _on_origin(),
			"same revision with different selected geometry also refuses resume"):
		return false
	_progress.archive_dungeon_run()
	_write_fixture(path + ".previous", JSON.stringify(valid))
	if not _check(_read_slot().get("seed") == valid.seed and FileAccess.file_exists(path), "interrupted atomic publish recovers .previous"):
		return false
	return _progress.archive_dungeon_run()


func _write_fixture(path: String, data: String) -> void:
	var output := FileAccess.open(path, FileAccess.WRITE)
	output.store_string(data)
	output.close()


func _choose_dungeon_menu() -> void:
	await _escape()
	if not current_scene.find_child("ExploreTestLocations", true, false).is_visible_in_tree():
		current_scene.find_child("ExploreMaps", true, false).pressed.emit()
	var option := current_scene.find_child("ExploreTestLocations", true, false) as OptionButton
	for index in option.item_count:
		if option.get_item_metadata(index) == MapId:
			option.select(index)
			option.item_selected.emit(index)
			return


func _live_hud(dungeon: Node, slot: int) -> Node:
	var host: Node = dungeon.hosts[dungeon._fight_slots.find(slot)]
	_place_for_field_contact(dungeon, host)
	for frame in range(350):
		if host.battle != null and host.presentation_complete:
			var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
			if hud.deployment_snapshot().active:
				hud.find_child("CombatDeploymentReadyStart", true, false).pressed.emit()
			return hud
		await physics_frame
	_check(false, "live encounter did not start for slot %d" % slot)
	return null


func _win_live(dungeon: Node, slot: int) -> bool:
	var hud: Node = await _live_hud(dungeon, slot)
	if hud == null:
		return false
	for unit: Dictionary in hud._state.units.values():
		if unit.team == "enemy":
			unit.hp = 0
	hud._refresh()
	var before: int = dungeon.cleared_count
	for frame in range(240):
		await physics_frame
		if dungeon.cleared_count == before + 1 and dungeon._player.can_process():
			await process_frame
			return true
	return _check(false, "victory did not apply room and reward transaction")


func _read_slot() -> Dictionary:
	var slot := _progress.read_dungeon_run()
	var data: Dictionary = slot.get("data", {})
	return data if Slot.error_for(data, _progress).is_empty() else {}


func _same_progress(left: Dictionary, right: Dictionary) -> bool:
	var canonical: Dictionary = JSON.parse_string(JSON.stringify(right))
	var reference: Dictionary = JSON.parse_string(JSON.stringify(left))
	for key in ["inventory", "equipment", "party", "activeHeroIds", "partySlotOrder", "battleStrategy", "openedChests", "flags"]:
		if reference.get(key) != canonical.get(key):
			return false
	return true


func _story_unchanged() -> bool:
	return FileAccess.get_file_as_bytes(_progress.autosave_path()) == _story_bytes


func _on_origin() -> bool:
	return current_scene.scene_file_path == ISLAND and _progress.inventory.get("herb") == 9 \
		and _progress.flags.get(STORY_FLAG) == "updated in current process" \
		and current_scene._player.controlled_hero_id == "protagonist" and _story_unchanged()
