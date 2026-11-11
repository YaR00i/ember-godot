extends SceneTree
## Real catalog controls, disposable libraries/user:// only. Never save built-ins.
const Catalog = preload("res://addons/animation_workshop/catalog.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)

func frames(count := 4) -> void:
	for i in count: await process_frame

func _run() -> void:
	if not ProjectSettings.globalize_path("user://").replace("\\", "/").contains("ember-tests/ui-authoring-"):
		printerr("FAIL animation authoring requires isolated user://"); quit(2); return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	var catalog = Catalog.new()
	catalog.hide()
	root.add_child(catalog)
	catalog.paths = PackedStringArray(["res://content/animation_workshop/hoshi.tres", "res://content/animation_workshop/mana.tres"])
	for id in ["Хоши", "Мана"]: catalog.libraries.add_item(id)
	catalog._choose_library(0)
	await frames()
	var picked: String = catalog.picked
	edit_title(catalog, "Пробная несохранённая правка")
	catalog._pick(1)
	check(catalog.picked == picked and catalog.title_edit.text == "Пробная несохранённая правка", "switching clip silently discards pending fields")
	# Reset only fixture state, then force the actual failed-save navigation path.
	for child in catalog.get_children():
		if child is ConfirmationDialog: child.hide()
	catalog.dirty = false
	if catalog.has_method("discard_fields"): catalog.discard_fields()
	catalog._choose_library(0)
	var profile: Dictionary = Profile.read(catalog.library).duplicate(true)
	profile.id = ""
	catalog.library.set_meta(Profile.META, profile)
	catalog.dirty = true
	var original = catalog.library
	catalog._choose_library(1)
	await frames()
	var guard: ConfirmationDialog
	for child in catalog.get_children():
		if child is ConfirmationDialog and child.visible: guard = child
	check(guard != null, "dirty library has no navigation guard")
	if guard != null:
		guard.confirmed.emit()
		check(catalog.library == original and catalog.dirty, "failed save switches library or clears dirty")
		check(guard.visible, "failed save hides the navigation guard")
		guard.hide()
	if catalog.has_method("has_unsaved_changes"):
		await authoring_cycle(catalog)
	catalog.queue_free()
	await frames()
	print("ANIMATION_AUTHORING ", "PASS" if failures.is_empty() else "FAIL", " ", failures)
	quit(0 if failures.is_empty() else 1)

func authoring_cycle(catalog) -> void:
	var source_hash := FileAccess.get_sha256("res://content/animation_workshop/hoshi.tres")
	catalog._load_library("res://content/animation_workshop/hoshi.tres")
	var profile: Dictionary = Profile.read(catalog.library).duplicate(true)
	profile.id = "qa_ui_authoring_hoshi"
	catalog.library.set_meta(Profile.META, profile)
	var first: String = catalog.picked
	var title: String = catalog.title_edit.text
	edit_title(catalog, "Правка для Undo и Save")
	check(catalog.form_dirty and catalog.has_unsaved_changes(), "typing is not tracked as unsaved")
	catalog._pick(1)
	catalog._cancel_navigation()
	check(catalog.picked == first and catalog.title_edit.text == "Правка для Undo и Save", "Stay loses fields or selection")
	catalog._pick(1)
	catalog._save_and_continue()
	check(catalog.picked != first and not catalog.form_dirty and catalog.dirty, "Apply and switch does not keep library draft")
	check(Action.settings(catalog.library.get_animation(first)).title == "Правка для Undo и Save", "applied title missing")
	catalog.undo_changes()
	check(Action.settings(catalog.library.get_animation(first)).title == title, "Undo does not restore assignment")
	catalog.redo_changes()
	check(Action.settings(catalog.library.get_animation(first)).title == "Правка для Undo и Save", "Redo loses assignment")
	catalog._select_clip(first)
	edit_title(catalog, "Сохранённая форма и маркер")
	catalog.markers.impact[0].button_pressed = true
	catalog.markers.impact[1].get_line_edit().text = "0.25"
	catalog.markers.impact[1].get_line_edit().text_changed.emit("0.25")
	check(catalog.save_library(), "Save does not apply pending form and save")
	var saved_path: String = catalog.library_file
	check(not catalog.has_unsaved_changes(), "successful Save leaves dirty state")
	catalog._load_library(saved_path)
	check(catalog.title_edit.text == "Сохранённая форма и маркер", "reopen loses pending title saved by Save")
	check(is_equal_approx(catalog.library.get_animation(first).get_marker_time("impact"), 0.25), "reopen loses marker")
	edit_title(catalog, "Правка перед возвращением сохранённого")
	catalog.reload_library()
	for child in catalog.get_children():
		if child is ConfirmationDialog and child != catalog._navigation and child.visible:
			child.canceled.emit()
	check(catalog.form_dirty and catalog.title_edit.text == "Правка перед возвращением сохранённого", "cancel reload loses pending fields")
	await frames()
	catalog.reload_library()
	for child in catalog.get_children():
		if child is ConfirmationDialog and child != catalog._navigation and child.visible:
			child.confirmed.emit()
	await frames()
	check(not catalog.has_unsaved_changes() and catalog.title_edit.text == "Сохранённая форма и маркер", "confirmed reload does not discard fields")
	edit_title(catalog, "")
	check(not catalog.save_library() and catalog.form_dirty, "invalid form is discarded by failed Save")
	catalog.discard_fields()
	check(catalog.title_edit.text == "Сохранённая форма и маркер", "Discard fields does not restore assignment")
	edit_title(catalog, "Отбросить только эти поля")
	catalog._pick(1); catalog._discard_and_continue()
	check(not catalog.form_dirty and Action.settings(catalog.library.get_animation(first)).title == "Сохранённая форма и маркер", "discard navigation alters saved assignment")
	# Refresh must retain the open draft, even when the library list is rebuilt.
	edit_title(catalog, "Черновик при обновлении списка")
	var current = catalog.library
	catalog.refresh_libraries()
	check(catalog.library == current and catalog.form_dirty, "refresh replaces live pending form")
	catalog._choose_library(catalog.paths.find("res://content/animation_workshop/mana.tres"))
	catalog._discard_and_continue()
	check(Profile.read(catalog.library).id == "mana" and not catalog.has_unsaved_changes(), "discard library navigation does not open chosen library")
	# Responsive layout reuses the same controls and preserves pending text.
	catalog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catalog.show()
	root.size = Vector2i(800, 600)
	await frames(8)
	check(catalog._compact and catalog._compact_tabs.get_tab_count() == 3, "narrow layout does not offer all three panes")
	catalog._compact_tabs.current_tab = 2
	edit_title(catalog, "Длинное назначение при переключении размеров")
	await frames()
	check(catalog._assignment_panel.get_global_rect().grow(2).encloses(catalog._apply_button.get_global_rect()), "Apply is outside compact assignment pane")
	root.size = Vector2i(1600, 900)
	await frames(8)
	check(not catalog._compact and catalog._clip_panel.visible and catalog._preview_panel.visible and catalog._assignment_panel.visible, "wide layout leaves panes hidden")
	check(catalog.title_edit.text == "Длинное назначение при переключении размеров" and catalog.form_dirty, "layout switch discards pending form")
	check(FileAccess.get_sha256("res://content/animation_workshop/hoshi.tres") == source_hash, "authoring wrote to built-in library")
	# A real write failure must retain the same library and the active guard.
	catalog.discard_fields()
	catalog._load_library("res://content/animation_workshop/hoshi.tres")
	profile = Profile.read(catalog.library).duplicate(true)
	profile.id = "qa_ui_authoring_blocked"
	catalog.library.set_meta(Profile.META, profile)
	catalog.dirty = true
	var blocked_path: String = Profile.USER_DIR.path_join("qa_ui_authoring_blocked.tres")
	DirAccess.make_dir_recursive_absolute(blocked_path)
	current = catalog.library
	catalog._choose_library(catalog.paths.find("res://content/animation_workshop/mana.tres"))
	print("EXPECTED_WRITE_FAILURE_BEGIN")
	catalog._save_and_continue()
	print("EXPECTED_WRITE_FAILURE_END")
	await frames()
	check(catalog.library == current and catalog.dirty and catalog._navigation.visible, "write failure loses library, dirty or guard")
	check(catalog._navigation.size.x <= root.size.x and catalog._navigation.size.y <= root.size.y, "write error dialog exceeds the window")
	catalog._cancel_navigation()
	DirAccess.remove_absolute(blocked_path)
	catalog._load_library("res://content/animation_workshop/hoshi.tres")
	profile = Profile.read(catalog.library).duplicate(true)
	profile.id = "qa_ui_authoring_transition"
	catalog.library.set_meta(Profile.META, profile)
	var transition_clip: String = catalog.picked
	edit_title(catalog, "Сохранить и перейти к Мане")
	catalog._choose_library(catalog.paths.find("res://content/animation_workshop/mana.tres"))
	catalog._save_and_continue()
	check(Profile.read(catalog.library).id == "mana" and not catalog.has_unsaved_changes(), "successful Save and switch does not navigate cleanly")
	var transition_path: String = Profile.USER_DIR.path_join("qa_ui_authoring_transition.tres")
	var persisted = ResourceLoader.load(transition_path, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE)
	check(persisted != null and Action.settings(persisted.get_animation(transition_clip)).title == "Сохранить и перейти к Мане", "Save and switch loses pending title on disk")
	DirAccess.remove_absolute(transition_path)
	DirAccess.remove_absolute(saved_path)

func edit_title(catalog, value: String) -> void:
	catalog.title_edit.text = value
	catalog.title_edit.text_changed.emit(value)
