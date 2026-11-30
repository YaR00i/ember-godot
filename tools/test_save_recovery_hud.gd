extends SceneTree
## Run with tools/run_save_recovery_safety_tests.ps1 in a disposable copy.

const NOTICE := "Не удалось восстановить сохранения. Запись отключена до успешной загрузки"
const CORRUPT_SAVE := "{}"
const OTHER_MAP := "ember_workshop_lake"
const WARNING_PATH := "CanvasLayer/SaveRecoveryWarning"

var progress: EmberExploreState
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sandbox := OS.get_environment("EMBER_SAVE_SAFETY_DIR").replace("\\", "/").trim_suffix("/")
	var actual := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	if sandbox.is_empty() or not actual.to_lower().begins_with(sandbox.path_join("appdata").to_lower() + "/"):
		_setup_error("refusing to use non-test saves")
		return
	progress = root.get_node("EmberExploreProgress") as EmberExploreState
	if "seed" in OS.get_cmdline_user_args():
		if FileAccess.file_exists(progress.autosave_path()) or not _write_fixture(progress.autosave_path(), CORRUPT_SAVE):
			_setup_error("could not seed a fresh profile")
		else:
			quit()
		return

	if not progress.persistence_enabled or progress.save_block_reason().is_empty():
		_setup_error("startup did not enter the emergency write block")
		return
	var start := str(ProjectSettings.get_setting("application/run/main_scene"))
	var island := EmberMapTransition.DEFAULT_MAP_ID
	if start != EmberMapTransition.scene_path(island) or change_scene_to_file(start) != OK:
		_setup_error("could not open the ordinary Island start scene")
		return
	await scene_changed
	_check_warning("Island startup", true)
	await process_frame
	_check_warning("Island after the first frame", true)
	var panel := current_scene.get_node_or_null(WARNING_PATH) as PanelContainer
	if panel != null:
		_expect(root.get_visible_rect().encloses(panel.get_global_rect()), "Island warning outside the viewport")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var screenshot := "user://save-recovery-hud.png"
		_expect(root.get_texture().get_image().save_png(screenshot) == OK, "could not capture the rendered HUD")
		print("HUD screenshot: ", ProjectSettings.globalize_path(screenshot))

	if not await _travel(OTHER_MAP, "lake arrival", true):
		return
	if not await _travel(island, "Island return", true):
		return

	if EmberMapTransition.visit_test_location(self, progress, OTHER_MAP) != OK:
		_setup_error("could not open the intentional test session")
		return
	await scene_changed
	_expect(not progress.persistence_enabled and not progress.save_block_reason().is_empty(),
		"test mode must disable persistence independently of the active recovery block")
	_check_warning("intentional test session", false)

	progress.remove_meta(EmberMapTransition.LOCATION_TEST_MODE)
	progress.persistence_enabled = true
	progress.restore_enabled = true
	if not await _travel(island, "Island before loading a valid save", true):
		return
	_expect(FileAccess.get_file_as_bytes(progress.autosave_path()) == CORRUPT_SAVE.to_utf8_buffer(),
		"the damaged autosave must survive the blocked session and its transitions")
	if not _write_fixture(progress.save_path(1), JSON.stringify(progress.capture_save("manual", 1))):
		_setup_error("could not create a valid manual fixture")
		return
	_expect(progress.load_slot(1) and progress.save_block_reason().is_empty(), "valid load must clear the block")
	_check_warning("valid load in the same scene", false)
	if not await _travel(OTHER_MAP, "new scene after valid load", false):
		return
	for message in errors:
		printerr("FAIL: " + message)
	print("SAVE_RECOVERY_HUD_RESULT failures=", errors.size(), " renderer=", RenderingServer.get_current_rendering_method())
	quit(0 if errors.is_empty() else 1)


func _travel(map_id: String, checkpoint: String, visible: bool) -> bool:
	if EmberMapTransition.change_scene(self, map_id, "") != OK:
		_setup_error("could not travel to " + map_id)
		return false
	await scene_changed
	_expect(current_scene.scene_file_path == EmberMapTransition.scene_path(map_id), checkpoint + ": wrong scene")
	_check_warning(checkpoint, visible)
	return true


func _check_warning(checkpoint: String, expected: bool) -> void:
	var panel := current_scene.get_node_or_null(WARNING_PATH) as PanelContainer
	print("HUD checkpoint: ", checkpoint, " visible=", panel != null and panel.is_visible_in_tree())
	_expect(panel != null, checkpoint + ": save warning missing from the gameplay HUD")
	if panel == null:
		return
	var label := panel.get_node_or_null("Message") as Label
	_expect(panel.is_visible_in_tree() == expected, checkpoint + ": unexpected visibility")
	_expect(label != null and label.text == NOTICE, checkpoint + ": wrong warning text")
	_expect(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and label != null
		and label.mouse_filter == Control.MOUSE_FILTER_IGNORE and not paused,
		checkpoint + ": warning must leave game input available")


func _write_fixture(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(contents)
	file.close()
	return stored


func _expect(condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)


func _setup_error(message: String) -> void:
	printerr("SETUP ERROR: " + message)
	quit(2)
