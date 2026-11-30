extends SceneTree
const Fixture = preload("res://tools/fixtures/ember_mixed_editor_test_fixture.gd")
const Actions = preload("res://addons/ember_import/ember_object_inspector_actions.gd")
var errors: Array[String] = []
var requests := 0

func _init() -> void:
	if not Fixture.prepare(self): quit.call_deferred(2); return
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value: errors.append(message)

func run() -> void:
	print("BOUNDS_FORM_USER_DIR ", ProjectSettings.globalize_path("user://"))
	var scene := Node3D.new(); root.add_child(scene)
	var history := UndoRedo.new(); var actions := Actions.new(); actions.configure(history)
	var zone := actions.create_standalone_trigger(scene, Vector3.ZERO)
	var original := EmberSceneAuthoring.standalone_box_size(zone)
	var panel := EmberObjectInspectorPanel.new(); panel.setup(zone, EmberObjectInspectorModel.snapshot(zone))
	var form := panel._make_standalone_bounds_editor()
	var host := PanelContainer.new(); host.position = Vector2(20, 20); host.size = Vector2(260, 620); root.add_child(host); host.add_child(form)
	panel.standalone_bounds_save_requested.connect(func(target, size): requests += 1; actions.save_standalone_bounds(target, size, scene))
	await process_frame; await process_frame
	check(form.get_combined_minimum_size().x <= 260, "bounds form forces Inspector wider than 260px")
	var x := form.find_child("Bounds_x", true, false) as SpinBox
	var y := form.find_child("Bounds_y", true, false) as SpinBox
	var z := form.find_child("Bounds_z", true, false) as SpinBox
	x.get_line_edit().text = "48"; x.get_line_edit().text_changed.emit("48")
	y.value = 10; z.value = 32
	panel._save_standalone_bounds(form)
	var applied := Vector3(48, 10, 32)
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(applied), "Apply misses numeric input before Enter")
	history.undo()
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(original), "Undo does not restore whole size")
	history.redo()
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(applied), "Redo does not restore whole size")
	x.get_line_edit().text = "broken +"; x.get_line_edit().text_changed.emit("broken +")
	x.apply() # Native focus loss may normalize visible text.
	var previous_requests := requests
	panel._save_standalone_bounds(form)
	await process_frame; await process_frame
	check(requests == previous_requests, "invalid input emits Apply")
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(applied), "invalid input changes shape")
	check(x.get_line_edit().text == "broken +", "invalid input disappears")
	x.get_line_edit().grab_focus()
	await process_frame; await process_frame
	check(x.get_line_edit().text == "broken +", "entering edit mode replaces invalid input")
	var state: Dictionary = bytes_to_var(var_to_bytes(panel.bounds_form_state()))
	var replacement := EmberObjectInspectorPanel.new()
	replacement.setup(zone, EmberObjectInspectorModel.snapshot(zone)); replacement.restore_bounds_form(state)
	root.add_child(replacement)
	await process_frame; await process_frame
	var restored_input := replacement.find_child("Bounds_x", true, false) as SpinBox
	check(restored_input != null and restored_input.get_line_edit().text == "broken +", "new panel or native ready loses serialized raw input")
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(applied), "restoring UI state mutates zone")
	replacement.free()
	panel._reset_standalone_bounds(form)
	check(not x.has_meta("pending_bounds_input") and x.value == 48, "reset does not restore scene value")
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(applied), "reset changes scene")
	x.value = 72
	(zone.get_node("Shape") as CollisionShape3D).shape.size = Vector3(48, 17, 32)
	panel._save_standalone_bounds(form)
	check(EmberSceneAuthoring.standalone_box_size(zone).x == 72, "explicit SpinBox value is overridden by old text")
	check(EmberSceneAuthoring.standalone_box_size(zone).y == 17, "Apply clobbers unchanged axis updated outside panel")
	var packed := PackedScene.new(); packed.pack(scene)
	var path := "user://ember-tests/bounds-form-%d.tscn" % OS.get_process_id()
	check(ResourceSaver.save(packed, path) == OK, "fixture save failed")
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var restored := reopened.get_node(scene.get_path_to(zone)) as EmberInteract
	check(EmberSceneAuthoring.standalone_box_size(restored).is_equal_approx(Vector3(72, 17, 32)), "save/reopen loses applied size")
	reopened.free(); DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Fixture.verify_sources(errors)
	host.free(); panel.free(); history.clear_history(); scene.free(); history.free()
	await process_frame
	if not errors.is_empty(): printerr("FAIL standalone bounds form: ", "; ".join(errors)); quit(1); return
	print("PASS standalone bounds form: narrow/input/validation/Undo/Redo/save/reopen"); quit()
