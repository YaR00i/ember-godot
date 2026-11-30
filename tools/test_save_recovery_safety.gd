extends SceneTree
## Run with tools/run_save_recovery_safety_tests.ps1 in a disposable copy.

const OLD_STAMP := 1700000000000
const NEW_STAMP := OLD_STAMP + 1000

var errors: Array[String] = []
var arrangement_errors: Array[String] = []
var fixture := ""


class FaultState extends EmberExploreState:
	var short_archive_write := false
	var blocked_removal := ""

	func _store_staged_save(path: String, bytes: PackedByteArray) -> Error:
		if short_archive_write and "/deleted_saves/" in path and "_recovery_" in path:
			# Simulate a storage backend that reported success after a short write.
			return super._store_staged_save(path, bytes.slice(0, 7))
		return super._store_staged_save(path, bytes)

	func _remove_save_file(path: String) -> Error:
		if path == blocked_removal:
			return ERR_FILE_CANT_WRITE
		return super._remove_save_file(path)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sandbox := OS.get_environment("EMBER_SAVE_SAFETY_DIR").replace("\\", "/").trim_suffix("/")
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	var expected := sandbox.path_join("appdata").to_lower() + "/"
	if sandbox.is_empty() or not actual.to_lower().begins_with(expected):
		printerr("SETUP ERROR: refusing to use user data outside the save safety sandbox")
		quit(2)
		return
	var options := OS.get_cmdline_user_args()
	if "setup-locked-save" in options or "archive-locked-save" in options:
		var run_id := OS.get_environment("EMBER_SAVE_SAFETY_LOCK_RUN")
		if run_id.is_empty() or not run_id.is_valid_identifier():
			printerr("SETUP ERROR: invalid archive fixture identifier")
			quit(2)
			return
		fixture = "user://ember-tests/save-safety/" + run_id
		if "setup-locked-save" in options:
			_prepare_locked_archive()
		else:
			_test_locked_archive()
	else:
		fixture = "user://ember-tests/save-safety/suite_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		_test_latest("autosave")
		_test_latest("manual")
		_test_boot_with_unreadable_files()
		_test_normal_empty_boot()
		_test_archive_open_denied()
		_test_normal_archive()
		_test_empty_archive()
		_test_archive_after_write_fault()
		_test_partial_removal()
	for message in arrangement_errors:
		printerr("SETUP ERROR: " + message)
	for message in errors:
		printerr("FAIL: " + message)
	quit(2 if not arrangement_errors.is_empty() else (1 if not errors.is_empty() else 0))


func _new_state(directory: String) -> FaultState:
	var state := FaultState.new()
	state.storage_root = fixture.path_join(directory).path_join("v2")
	state.legacy_storage_root = fixture.path_join(directory).path_join("v1")
	return state


func _require(ok: bool, message: String) -> bool:
	if not ok:
		arrangement_errors.append(message)
	return ok


func _expect(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)


func _write_fixture(path: String, payload: Dictionary) -> bool:
	var parent := ProjectSettings.globalize_path(path.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(parent) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(JSON.stringify(payload))
	file.close()
	return stored


func _test_latest(newest_kind: String) -> void:
	var directory := "fallback_" + newest_kind
	var writer := _new_state(directory)
	if not _require(writer.reset_new_game(), "the shipped new-game recipe must be valid"):
		writer.free()
		return
	var old := writer.capture_save("manual", 1)
	old.savedAtMs = OLD_STAMP
	old.flags = {"qa_recovered_old_slot": true}
	var old_path := writer.save_path(1)
	var latest_path := writer.autosave_path() if newest_kind == "autosave" else writer.save_path(2)
	var latest := writer.capture_save(newest_kind, 2)
	latest.savedAtMs = NEW_STAMP
	latest.flags = {"qa_selected_latest": true}
	if not _require(_write_fixture(old_path, old) and _write_fixture(latest_path, latest), "could not write timestamped saves"):
		writer.free()
		return

	var control := _new_state(directory)
	var picked_latest := control.load_latest_available() and bool(control.flags.get("qa_selected_latest", false))
	_require(picked_latest, "healthy %s must win over the older manual slot" % newest_kind)
	control.free()

	if newest_kind == "autosave":
		latest.saveKind = "manual"
	else:
		latest.slot = 0
	if not _require(_write_fixture(latest_path, latest), "could not invalidate latest " + newest_kind):
		writer.free()
		return
	var invalid_hash := FileAccess.get_sha256(latest_path)
	var old_hash := FileAccess.get_sha256(old_path)
	var probe := _new_state(directory)
	var old_ok := probe.load_slot(1)
	var invalid_accepted := probe.load_autosave() if newest_kind == "autosave" else probe.load_slot(2)
	if not _require(old_ok and not invalid_accepted, "latest must be rejected by the real loader while slot 1 loads"):
		probe.free()
		writer.free()
		return
	probe.free()

	var restarted := _new_state(directory)
	var recovered := restarted.load_latest_available()
	var restored_old_flag := bool(restarted.flags.get("qa_recovered_old_slot", false))
	print("FALLBACK kind=", newest_kind, " healthy_latest=", picked_latest, " invalid_load=", invalid_accepted,
		" recovered=", recovered, " active_slot=", restarted.active_slot, " older_flag=", restored_old_flag)
	_expect(recovered and restarted.active_slot == 1 and restored_old_flag,
		"invalid latest %s must fall back to valid manual slot 1" % newest_kind)
	_expect(FileAccess.get_sha256(old_path) == old_hash and FileAccess.get_sha256(latest_path) == invalid_hash,
		"fallback must leave both test files unchanged")
	if recovered:
		_test_replacement_backup(restarted, newest_kind, latest_path, invalid_hash, latest)
	restarted.free()
	writer.free()


func _test_replacement_backup(state: EmberExploreState, kind: String, path: String, original_hash: String, payload: Dictionary) -> void:
	var previous := path + ".previous"
	if not _require(_write_fixture(previous, payload), "could not arrange leftover recovery copy"):
		return
	var previous_hash := FileAccess.get_sha256(previous)
	var backup_dir := path.get_base_dir().path_join("rejected_save_backups")
	if not _require(_write_fixture(backup_dir, {"qa": "directory obstructed"}), "could not block the recovery backup directory"):
		return
	var saved_with_blocker := state.save_autosave() if kind == "autosave" else state.save_slot(2)
	_expect(not saved_with_blocker and FileAccess.get_sha256(path) == original_hash
		and FileAccess.get_sha256(previous) == previous_hash, "failed backup must leave the rejected slot and its recovery copy intact")
	if not _require(DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_dir)) == OK, "could not remove the test blocker"):
		return
	var saved := state.save_autosave() if kind == "autosave" else state.save_slot(2)
	var original_backup := backup_dir.path_join(path.get_file() + "-" + original_hash + ".json")
	var previous_backup := backup_dir.path_join(previous.get_file() + "-" + previous_hash + ".json")
	var preserved := FileAccess.get_sha256(original_backup) == original_hash and FileAccess.get_sha256(previous_backup) == previous_hash
	print("REJECTED_BACKUP kind=", kind, " refused_when_blocked=", not saved_with_blocker, " saved=", saved, " both_exact=", preserved)
	_expect(saved and preserved and FileAccess.get_sha256(path) != original_hash, "replacement must first keep both original byte sequences")


func _test_boot_with_unreadable_files() -> void:
	var directory := "boot_unreadable"
	var writer := _new_state(directory)
	var auto_path := writer.autosave_path()
	var manual_path := writer.save_path(0)
	if not _require(writer.reset_new_game(), "the shipped new-game recipe must be valid"):
		writer.free()
		return
	var wrong_kind := writer.capture_save("manual", 0)
	var wrong_version := writer.capture_save("manual", 0)
	wrong_version.version = EmberExploreState.SAVE_VERSION + 1
	if not _require(_write_fixture(auto_path, wrong_kind) and _write_fixture(manual_path, wrong_version), "could not create unreadable-save fixture"):
		writer.free()
		return
	var before_auto := FileAccess.get_sha256(auto_path)
	var before_manual := FileAccess.get_sha256(manual_path)
	var probe := _new_state(directory)
	if not _require(not probe.load_autosave() and not probe.load_slot(0), "both fixture files must be rejected by the real loader"):
		probe.free()
		writer.free()
		return
	probe.free()

	var isolated := _new_state(directory)
	isolated.persistence_enabled = false
	root.add_child(isolated)
	_expect(isolated.save_block_reason().is_empty() and isolated.save_slot(0) and isolated.save_autosave()
		and FileAccess.get_sha256(auto_path) == before_auto and FileAccess.get_sha256(manual_path) == before_manual,
		"intentional isolation must not activate the recovery write block")
	isolated.free()

	var restarted := _new_state(directory)
	var writes: Array[String] = []
	restarted.saved.connect(func(path: String) -> void: writes.append(path))
	root.add_child(restarted)
	_require(not restarted.party.is_empty(), "normal startup must enter a playable session")
	_expect(restarted.persistence_enabled and not restarted.save_block_reason().is_empty(),
		"recovery protection must be independent of intentionally disabled persistence")
	var changed := restarted.set_flag("qa_progress_after_failed_restore", true)
	var same_auto := FileAccess.get_sha256(auto_path) == before_auto
	var auto_signal := writes.has(auto_path)
	var manual_saved := restarted.save_slot(0)
	var same_manual := FileAccess.get_sha256(manual_path) == before_manual
	var manual_signal := writes.has(manual_path)
	print("FAILED_BOOT persistence=", restarted.persistence_enabled, " progress_changed=", changed,
		" same_autosave=", same_auto, " autosave_signal=", auto_signal,
		" same_manual=", same_manual, " manual_signal=", manual_signal)
	_expect(changed and same_auto and not auto_signal, "startup after failed recovery must preserve the existing autosave")
	_expect(not manual_saved and same_manual and not manual_signal, "startup after failed recovery must refuse manual writing")
	var menu := EmberExplorePauseMenu.new()
	menu.progress_state = restarted
	root.add_child(menu)
	menu.open_menu()
	var block_reason := restarted.save_block_reason()
	_expect(menu._feedback.text == block_reason and not block_reason.is_empty(), "the pause menu must show the recovery reason on open")
	menu._save_game(0)
	_expect(menu._feedback.text == block_reason, "a blocked save must not report success in the pause menu")
	menu.close_menu()
	menu.free()

	restarted.persistence_enabled = false
	_expect(restarted.save_slot(0) and restarted.save_autosave() and writes.is_empty(),
		"isolated sessions must keep the intentional no-op save contract")
	restarted.persistence_enabled = true
	var valid_path := writer.save_path(1)
	if _require(_write_fixture(valid_path, writer.capture_save("manual", 1)), "could not add a valid save for explicit recovery"):
		var staged := _new_state(directory)
		var previous := _new_state(directory)
		previous.adopt_loaded_save(restarted)
		if _require(staged.load_slot(1), "the recovered slot must be loadable"):
			restarted.adopt_loaded_save(staged)
			_expect(restarted.save_block_reason().is_empty(), "adopting a valid load must remove the write block")
			restarted.adopt_loaded_save(previous)
			_expect(restarted.save_block_reason() == block_reason, "a transition rollback must restore the write block")
		previous.free()
		staged.free()
		var resumed := restarted.load_slot(1) and restarted.save_block_reason().is_empty()
		_expect(resumed and restarted.save_autosave() and writes.has(auto_path),
			"an explicit valid load must allow normal persistence again")
		print("RECOVERY_UNLOCK restored=", resumed, " autosave_signal=", writes.has(auto_path))
	restarted.free()
	writer.free()


func _test_normal_empty_boot() -> void:
	var state := _new_state("boot_empty")
	root.add_child(state)
	var written := state.set_flag("qa_clean_boot", true) and FileAccess.file_exists(state.autosave_path())
	print("EMPTY_BOOT wrote_autosave=", written)
	_expect(written, "a fresh installation without saves must still permit autosave")
	state.free()


func _save_for_archive(state: EmberExploreState) -> bool:
	return state.reset_new_game() and state.set_flag("qa_archive_fixture", true, false) and state.save_autosave()


func _test_archive_open_denied() -> void:
	var state := _new_state("archive_open_denied")
	if not _require(_save_for_archive(state), "could not save the archive error fixture"):
		state.free()
		return
	var source := state.autosave_path()
	var hash := FileAccess.get_sha256(source)
	# The owner creates deleted_saves but does not create this additional child.
	# The real FileAccess.open call for the archive therefore fails.
	var result := state._archive_and_remove_saves([source], "missing_child/autosave")
	var preserved := FileAccess.file_exists(source) and FileAccess.get_sha256(source) == hash
	print("ARCHIVE_OPEN_DENIED ok=", result.ok, " reason=", result.reason, " unchanged=", preserved)
	_expect(not result.ok and result.deleted == 0 and result.reason == "archive_write" and preserved,
		"when the archive cannot be opened the original must stay byte-for-byte intact")
	state.free()


func _test_normal_archive() -> void:
	var state := _new_state("archive_healthy")
	if not _require(_save_for_archive(state), "could not create the normal archive fixture"):
		state.free()
		return
	var source := state.autosave_path()
	var bytes := FileAccess.get_file_as_bytes(source)
	var result := state.delete_autosave()
	var exact: bool = result.archivedPaths.size() == 1 and FileAccess.get_file_as_bytes(result.archivedPaths[0]) == bytes
	var deleted := not FileAccess.file_exists(source)
	print("ARCHIVE_HEALTHY ok=", result.ok, " archived_exactly=", exact, " original_deleted=", deleted)
	_expect(result.ok and result.deleted == 1 and exact and deleted, "a verified normal archive must retain the exact original bytes")
	state.free()


func _test_archive_after_write_fault() -> void:
	var state := _new_state("archive_short_write")
	if not _require(_save_for_archive(state), "could not seed the archive write fault"):
		state.free()
		return
	var source := state.autosave_path()
	var previous := source + ".previous"
	if not _require(_write_fixture(previous, state.capture_save("autosave")), "could not seed the recovery file"):
		state.free()
		return
	var bytes := FileAccess.get_file_as_bytes(source)
	var previous_bytes := FileAccess.get_file_as_bytes(previous)
	state.short_archive_write = true
	var result := state.delete_autosave()
	var archive_dir := source.get_base_dir().path_join("deleted_saves")
	var exact: bool = result.archivedPaths.size() == 1 and FileAccess.get_file_as_bytes(result.archivedPaths[0]) == bytes
	var originals := FileAccess.get_file_as_bytes(source) == bytes and FileAccess.get_file_as_bytes(previous) == previous_bytes
	print("ARCHIVE_SHORT_WRITE ok=", result.ok, " first_archive_exact=", exact, " originals_intact=", originals)
	_expect(not result.ok and result.deleted == 0 and exact and originals
		and DirAccess.get_files_at(archive_dir).size() == 1, "short second archive must preserve both originals and only publish the verified copy")
	state.free()


func _test_empty_archive() -> void:
	var state := _new_state("archive_empty_original")
	if not _require(_save_for_archive(state), "could not create the empty archive fixture"):
		state.free()
		return
	var source := state.autosave_path()
	var empty := FileAccess.open(source, FileAccess.WRITE)
	if not _require(empty != null, "could not truncate the test fixture"):
		state.free()
		return
	empty.close()
	var result := state.delete_autosave()
	var exact: bool = result.archivedPaths.size() == 1 and FileAccess.file_exists(result.archivedPaths[0]) \
		and FileAccess.get_size(result.archivedPaths[0]) == 0
	_expect(result.ok and result.deleted == 1 and exact and not FileAccess.file_exists(source),
		"an originally empty save can be archived exactly and removed")
	state.free()


func _test_partial_removal() -> void:
	_test_partial_removal_case("recovery")
	_test_partial_removal_case("primary")
	_test_partial_removal_case("legacy")


func _test_partial_removal_case(blocked: String) -> void:
	var state := _new_state("archive_partial_removal_" + blocked)
	var manual := blocked == "legacy"
	if not _require(state.reset_new_game() and (state.save_slot(0) if manual else state.save_autosave()),
		"could not seed the partial deletion fixture"):
		state.free()
		return
	var source := state.save_path(0) if manual else state.autosave_path()
	var previous := source + ".previous"
	var legacy := state.legacy_save_path(0)
	var recovery := state.capture_save("manual" if manual else "autosave", 0)
	recovery.savedAtMs = OLD_STAMP
	recovery.flags = {"qa_distinct_recovery": true}
	if not _require(_write_fixture(previous, recovery), "could not seed the distinct recovery file"):
		state.free()
		return
	if manual and not _require(_write_fixture(legacy, {"version": EmberExploreState.LEGACY_SAVE_VERSION,
			"packId": EmberExploreState.PACK_ID, "slot": 0, "savedAtMs": OLD_STAMP}), "could not seed the legacy file"):
		state.free()
		return

	var menu := EmberExplorePauseMenu.new()
	menu.progress_state = state
	root.add_child(menu)
	menu.open_menu()
	var original_meta := state.slot_metadata(0) if manual else state.autosave_metadata()
	var label: Label = menu._slot_labels[0] if manual else menu._autosave_label
	var original_label := label.text
	var bytes := FileAccess.get_file_as_bytes(source)
	var previous_bytes := FileAccess.get_file_as_bytes(previous)
	var archive_bytes: Array[PackedByteArray] = [bytes]
	var legacy_bytes := PackedByteArray()
	if manual:
		legacy_bytes = FileAccess.get_file_as_bytes(legacy)
		archive_bytes.append(legacy_bytes)
	archive_bytes.append(previous_bytes)
	state.blocked_removal = legacy if manual else (previous if blocked == "recovery" else source)
	var result := state.delete_slot(0) if manual else state.delete_autosave()
	menu._finish_delete(result, "Успех")

	var present_bytes := FileAccess.get_file_as_bytes(source) if FileAccess.file_exists(source) else PackedByteArray()
	var current_meta := state.slot_metadata(0) if manual else state.autosave_metadata()
	var previous_exists := FileAccess.file_exists(previous)
	var previous_exact := previous_exists and FileAccess.get_file_as_bytes(previous) == previous_bytes
	var exact: bool = result.archivedPaths.size() == archive_bytes.size()
	if exact:
		for index in archive_bytes.size():
			if FileAccess.get_file_as_bytes(result.archivedPaths[index]) != archive_bytes[index]:
				exact = false
				break
	var deleted := 0 if blocked == "recovery" else 1
	print("ARCHIVE_PARTIAL_DELETE blocked=", blocked, " reported_deleted=", result.deleted,
		" primary_exact=", present_bytes == bytes, " recovered_previous=", present_bytes == previous_bytes,
		" previous_exists=", previous_exists, " metadata_unchanged=", current_meta == original_meta,
		" archives_exact=", exact)
	_expect(not result.ok and result.deleted == deleted and result.reason == "remove" and exact,
		"partial deletion must keep verified archive bytes and report the actual number removed")
	_expect(present_bytes == bytes and current_meta == original_meta and label.text == original_label,
		"refreshing the menu after partial deletion must preserve the original save, metadata and label")
	_expect(previous_exact if blocked == "recovery" else not previous_exists,
		"the recovery copy must remain only if its deletion failed")
	if manual:
		_expect(FileAccess.file_exists(legacy) and FileAccess.get_file_as_bytes(legacy) == legacy_bytes,
			"failed legacy removal must preserve its original bytes")
	var feedback := "Не удалось удалить сохранение." if deleted == 0 else "Удалено 1 из %d файлов." % archive_bytes.size()
	_expect(feedback in menu._feedback.text and "копии сохранены" in menu._feedback.text,
		"the pause menu must report the deletion result and that the verified archives are retained")
	menu.close_menu()
	menu.free()
	state.free()


func _prepare_locked_archive() -> void:
	var state := _new_state("archive_locked_read")
	if _require(_save_for_archive(state), "could not create the locked archive fixture"):
		print("LOCK_SOURCE=", ProjectSettings.globalize_path(state.autosave_path()))
	state.free()


func _test_locked_archive() -> void:
	var state := _new_state("archive_locked_read")
	var source := state.autosave_path()
	var check := FileAccess.open(source, FileAccess.READ)
	if not _require(check != null, "the locked file must still open for reading"):
		state.free()
		return
	var expected_size := check.get_length()
	var actual_size := check.get_buffer(expected_size).size()
	var read_error := check.get_error()
	check.close()
	if not _require(expected_size > 0 and actual_size < expected_size and read_error != OK,
		"NTFS byte-range lock must trigger a short read after a successful open"):
		state.free()
		return
	var result := state.delete_autosave()
	var archive_size := -1
	if result.archivedPaths.size() == 1:
		archive_size = FileAccess.get_size(result.archivedPaths[0])
	print("ARCHIVE_SHORT_READ source_size=", expected_size, " read_size=", actual_size,
		" read_error=", read_error, " reported_ok=", result.ok, " deleted=", result.deleted,
		" archived_size=", archive_size, " source_exists=", FileAccess.file_exists(source))
	_expect(not result.ok and result.deleted == 0 and FileAccess.file_exists(source),
		"a short archive input read must not report success or remove the original")
	_expect(result.archivedPaths.is_empty() and DirAccess.get_files_at(source.get_base_dir().path_join("deleted_saves")).is_empty(),
		"a short archive input read must not publish an incomplete archive")
	state.free()
