extends SceneTree
## Exact Resource handoff, including unsaved embedded libraries; no author writes.
const Catalog = preload("res://addons/animation_workshop/catalog.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
var errors: Array[String] = []

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value: errors.append(message); push_error(message)
func frames(count := 4) -> void:
	for i in count: await process_frame
func title(c, value: String) -> void:
	c.title_edit.text = value; c.title_edit.text_changed.emit(value)

func run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("ember-tests/ui-authoring-selected-"):
		printerr("REFUSED selected-source test requires isolated user://"); quit(2); return
	root.size = Vector2i(1280, 750)
	var c := Catalog.new(); root.add_child(c)
	c._load_library("res://content/animation_workshop/hoshi.tres")
	if not c.has_method("open_library_resource"):
		check(false, "catalog cannot accept the selected AnimationLibrary Resource")
		c.queue_free(); await frames(); quit(1); return
	var file := load("res://content/animation_workshop/mana.tres") as AnimationLibrary
	var source_hash := FileAccess.get_sha256(file.resource_path)
	var source := file.duplicate(true) as AnimationLibrary
	var profile := Profile.read(source).duplicate(true)
	profile.id = "qa_selected_memory"; source.set_meta(Profile.META, profile)
	check(source.resource_path.is_empty(), "fixture is not an unsaved embedded source")
	var clip := String(source.get_animation_list()[0])
	for key in source.get_animation_list():
		if not Action.settings(source.get_animation(key)).is_empty(): clip = key; break
	var source_settings := Action.settings(source.get_animation(clip)).duplicate(true)
	var previous = c.library
	title(c, "Pending source switch")
	c.open_library_resource(source, "SelectedPlayer / embedded", clip)
	check(c.library == previous and c.form_dirty and c._navigation.visible, "Resource handoff bypasses the pending-field guard")
	var prepared = c._prepared_source.get("avatar")
	var prepared_id: int = prepared.get_instance_id() if is_instance_valid(prepared) else 0
	c._cancel_navigation()
	check(c.library == previous and c.title_edit.text == "Pending source switch", "Stay loses the previous form")
	check(prepared_id == 0 or not is_instance_id_valid(prepared_id), "cancel retains the prepared model")
	c.open_library_resource(source, "SelectedPlayer / embedded", clip)
	c._discard_and_continue(); await frames()
	check(Profile.read(c.library).id == profile.id and c.picked == clip, "selected source or selected clip was replaced by catalog index zero")
	check(c.library != source and c.library_file.is_empty(), "selected Resource is edited directly")
	check(not c._save_button.disabled and c._reload_library_button.text == "Вернуть источник…", "unmodified selected snapshot cannot save or restore its source")
	check(c.paths.find("") >= 0 and c.libraries.selected == c.paths.find(""), "embedded source displays another library in its selector")
	c.refresh_libraries()
	check(c.libraries.get_item_text(c.libraries.selected).contains("выбранный источник"), "refresh loses embedded-source identity")
	title(c, "Private source title")
	check(c.apply_fields(), "embedded source fields cannot apply")
	check(Action.settings(source.get_animation(clip)) == source_settings, "applying fields mutates the player source")
	c.undo_changes(); c.redo_changes()
	check(Action.settings(c.library.get_animation(clip)).get("title") == "Private source title", "private source Undo/Redo loses fields")
	c.reload_library()
	var restore: ConfirmationDialog
	for child in c.get_children():
		if child is ConfirmationDialog and child.visible and child != c._navigation: restore = child
	check(restore != null, "source restore has no discard confirmation")
	if restore != null: restore.confirmed.emit()
	await frames()
	check(Action.settings(c.library.get_animation(clip)) == source_settings and not c.has_unsaved_changes(), "Restore source does not recover the original snapshot")
	title(c, "Private source title"); check(c.apply_fields(), "reapply after source restore")
	check(c.save_library(), "selected source cannot save to its personal library")
	var saved := ResourceLoader.load(c.library_file, "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	check(saved != null and Action.settings(saved.get_animation(clip)).get("title") == "Private source title", "selected-source Save/Reopen mismatch")
	check(c.library_file.begins_with(Profile.USER_DIR) and c.paths.find("") == -1, "Save retains a dead embedded-source choice")
	var current = c.library
	var path: String = c.library_file
	title(c, "Keep this pending field")
	check(not c.open_library_resource(AnimationLibrary.new(), "No profile"), "unprofiled source is silently opened")
	check(c.library == current and c.library_file == path and c.form_dirty, "unsupported source changes the current document")
	var bad := source.duplicate(true) as AnimationLibrary
	var invalid := Profile.read(bad).duplicate(true); invalid.scene = "res://missing-selected-model.tscn"; bad.set_meta(Profile.META, invalid)
	check(not c.open_library_resource(bad, "Missing model"), "missing-model source is accepted")
	check(c.library == current and c.form_dirty, "missing model discards the form")
	invalid.scene = "res://content/animation_workshop/hoshi.tres"; bad.set_meta(Profile.META, invalid)
	check(not c.open_library_resource(bad, "Resource instead of model"), "non-scene model is accepted")
	invalid = Profile.read(source).duplicate(true)
	var bone: String = invalid.rig.rest.keys()[0]
	var rest: Transform3D = invalid.rig.rest[bone]; rest.origin.x += 0.1; invalid.rig.rest[bone] = rest
	bad.set_meta(Profile.META, invalid)
	check(not c.open_library_resource(bad, "Wrong rest pose") and c.library == current and c.form_dirty, "incompatible rig replaces the current work")
	var empty := AnimationLibrary.new(); empty.set_meta(Profile.META, profile)
	check(not c.open_library_resource(empty, "Empty library"), "empty source is accepted")
	c.discard_fields()
	check(c.open_library_resource(file, "File-backed Mana", clip), "file-backed selected Resource is rejected")
	await frames()
	check(Profile.read(c.library).id == "mana" and c.picked == clip, "file-backed handoff opens the wrong profile/clip")
	c._choose_library(c.paths.find("res://content/animation_workshop/hoshi.tres"))
	check(Profile.read(c.library).id == "hoshi" and c.paths.find("") == -1, "leaving a selected source leaves a dead selector entry")
	check(Action.settings(source.get_animation(clip)) == source_settings and FileAccess.get_sha256(file.resource_path) == source_hash, "source library changed during the authoring cycle")
	title(c, "Close with a pending source")
	c.open_library_resource(source, "Close pending model", clip)
	var closing = c._prepared_source.get("avatar")
	var closing_id: int = closing.get_instance_id() if is_instance_valid(closing) else 0
	c.queue_free(); await frames()
	check(closing_id == 0 or not is_instance_id_valid(closing_id), "closing catalog retains the prepared model")
	print("ANIMATION_SELECTED_SOURCE ", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)
