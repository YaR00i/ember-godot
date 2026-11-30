extends RefCounted
## Invoke run(host), then run_reopen(host), in the same marked disposable editor project.
const SCENE := "res://qa_audit/scenes/mechanism_lifecycle.tscn"
const OTHER := "res://qa_audit/scenes/lifecycle_other.tscn"
var errors: Array[String] = []

func check(value: bool, message: String) -> void:
	if not value: errors.append(message); printerr("BOUNDS_DRAFT_FAIL ", message)

func frames(host: Node, count := 20) -> void:
	for i in count: await host.get_tree().process_frame

func prepare(host: EditorPlugin) -> Node:
	var project := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if not FileAccess.file_exists("res://.mechanism-editor-test-sandbox") or OS.get_environment("EMBER_MECHANISM_EDITOR_TEST_ROOT").replace("\\", "/").trim_suffix("/") != project or DirAccess.dir_exists_absolute("res://.git") or FileAccess.file_exists("res://.git"):
		printerr("BOUNDS_DRAFT_FAIL requires marked physical QA copy and matching environment"); return null
	var plugin := host.get_parent().get_node_or_null("EmberImportPlugin")
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and (EditorInterface.get_edited_scene_root() == null or EditorInterface.get_resource_filesystem().is_scanning() or (plugin != null and is_instance_valid(plugin._editor_preparation) and plugin._editor_preparation.visible)):
		await frames(host, 1)
	if plugin == null or EditorInterface.get_edited_scene_root() == null or EditorInterface.get_edited_scene_root().scene_file_path != SCENE:
		printerr("BOUNDS_DRAFT_FAIL missing native plugin or synthetic scene"); return null
	return plugin

func panel_for(host: EditorPlugin, zone: EmberInteract) -> EmberObjectInspectorPanel:
	EditorInterface.edit_node(zone); await frames(host)
	var panel := EditorInterface.get_inspector().find_child("EmberObjectInspectorPanel", true, false) as EmberObjectInspectorPanel
	if panel == null: check(false, "zone has no Inspector panel"); return null
	if panel.find_child("StandaloneBoundsEditor", true, false) == null:
		panel.find_child("EditStandaloneBoundsButton", true, false).pressed.emit(); await frames(host, 4)
	return panel

func type_number(panel: EmberObjectInspectorPanel, axis: String, text: String) -> void:
	var number := panel.find_child("Bounds_" + axis, true, false) as SpinBox
	number.get_line_edit().text = text; number.get_line_edit().text_changed.emit(text)

func text_for(panel: EmberObjectInspectorPanel, axis: String) -> String:
	return (panel.find_child("Bounds_" + axis, true, false) as SpinBox).get_line_edit().text

func close_editor(host: EditorPlugin, expect_prompt: bool) -> void:
	var editor: Node = host.get_parent()
	while editor != null and editor.get_class() != "EditorNode": editor = editor.get_parent()
	if not errors.is_empty(): host.get_tree().quit(1); return
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	if not expect_prompt: return
	await frames(host, 12)
	for dialog in host.get_tree().root.find_children("*", "ConfirmationDialog", true, false):
		if dialog.visible and dialog.get_label().text.contains("Размер зон:"):
			print("BOUNDS_DRAFT_NATIVE_CLOSE_PROMPT"); dialog.get_ok_button().pressed.emit(); return
	check(false, "native close has no pending bounds warning"); host.get_tree().quit(1)

func run(host: EditorPlugin) -> void:
	var plugin: Node = await prepare(host)
	if plugin == null: return
	var scene := EditorInterface.get_edited_scene_root()
	plugin._object_inspector.import_bounds_forms(scene, [])
	var a: EmberInteract = plugin._interact_actions.create_standalone_trigger(scene, Vector3.ZERO)
	var b: EmberInteract = plugin._interact_actions.create_standalone_trigger(scene, Vector3(60, 0, 0))
	scene.set_meta("bounds_test_a", scene.get_path_to(a)); scene.set_meta("bounds_test_b", scene.get_path_to(b))
	EditorInterface.save_scene()
	var original := EmberSceneAuthoring.standalone_box_size(a)
	var panel: EmberObjectInspectorPanel = await panel_for(host, a)
	type_number(panel, "x", "72"); type_number(panel, "y", "broken +")
	var old_panel: WeakRef = weakref(panel)
	panel = await panel_for(host, b)
	(panel.find_child("Bounds_z", true, false) as SpinBox).value = 90
	panel = await panel_for(host, a)
	check(old_panel.get_ref() == null, "old panel remains alive")
	check(text_for(panel, "x") == "72" and text_for(panel, "y") == "broken +", "selection loses raw input")
	check(plugin._object_inspector.export_bounds_forms(scene).size() == 2, "zones share or lose drafts")
	a.notify_property_list_changed(); await frames(host)
	panel = await panel_for(host, a)
	check(text_for(panel, "y") == "broken +", "Inspector refresh loses invalid input")
	EditorInterface.save_scene()
	var saved: Node = ResourceLoader.load(SCENE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	check(EmberSceneAuthoring.standalone_box_size(saved.get_node(scene.get_path_to(a))).is_equal_approx(original), "native Save applies pending fields")
	saved.free()
	EditorInterface.open_scene_from_path(OTHER); await frames(host)
	check(not plugin._object_inspector.bounds_unsaved_status(SCENE).is_empty(), "inactive scene loses pending status")
	EditorInterface.open_scene_from_path(SCENE); await frames(host)
	panel = await panel_for(host, a)
	check(text_for(panel, "x") == "72" and text_for(panel, "y") == "broken +", "scene tab switch loses raw fields")
	plugin._interact_actions.save_standalone_bounds(a, Vector3(original.x, original.y, original.z + 5))
	await frames(host); panel = await panel_for(host, a)
	check((panel.find_child("Bounds_z", true, false) as SpinBox).value == original.z + 5 and text_for(panel, "x") == "72", "draft clobbers external axis")
	type_number(panel, "y", "10")
	panel._save_standalone_bounds(panel._bounds_form); await frames(host)
	var applied := Vector3(72, 10, original.z + 5)
	scene.set_meta("bounds_test_applied", applied)
	check(EmberSceneAuthoring.standalone_box_size(a).is_equal_approx(applied), "Apply loses rebased fields")
	check(plugin._object_inspector.export_bounds_forms(scene).size() == 1, "Apply leaves a stale draft")
	var manager := host.get_undo_redo()
	var history := manager.get_history_undo_redo(manager.get_object_history_id(scene))
	history.undo(); history.redo(); await frames(host)
	check(EmberSceneAuthoring.standalone_box_size(a).is_equal_approx(applied) and plugin._object_inspector.export_bounds_forms(scene).size() == 1, "history resurrects draft")
	panel = await panel_for(host, a); type_number(panel, "x", "77")
	var callback: Callable = plugin._object_inspector._standalone_bounds_save_callback
	plugin._object_inspector._standalone_bounds_save_callback = func(_target, _size): return false
	panel._save_standalone_bounds(panel._bounds_form)
	plugin._object_inspector._standalone_bounds_save_callback = callback
	check(text_for(panel, "x") == "77" and EmberSceneAuthoring.standalone_box_size(a).is_equal_approx(applied), "failed Apply loses draft or changes scene")
	panel._reset_standalone_bounds(panel._bounds_form)
	check(plugin._object_inspector.export_bounds_forms(scene).size() == 1, "reset erases another zone draft")
	type_number(panel, "x", "88"); type_number(panel, "y", "broken +")
	panel = await panel_for(host, b)
	(panel.find_child("Bounds_z", true, false) as SpinBox).value = 96
	EditorInterface.save_scene()
	check(plugin._get_state().standalone_bounds_forms.size() == 2, "native editor state omits bounds drafts")
	print("PASS bounds drafts: selection/refresh/two zones/rebase/Apply/history/rejected Apply/reset/native Save")
	await close_editor(host, true)

func run_reopen(host: EditorPlugin) -> void:
	var plugin: Node = await prepare(host)
	if plugin == null: return
	var scene := EditorInterface.get_edited_scene_root()
	var a := scene.get_node(NodePath(scene.get_meta("bounds_test_a"))) as EmberInteract
	var b := scene.get_node(NodePath(scene.get_meta("bounds_test_b"))) as EmberInteract
	var applied: Vector3 = scene.get_meta("bounds_test_applied")
	var panel: EmberObjectInspectorPanel = await panel_for(host, a)
	check(text_for(panel, "x") == "88" and text_for(panel, "y") == "broken +", "restart loses raw input")
	check(EmberSceneAuthoring.standalone_box_size(a).is_equal_approx(applied), "restart applies draft to scene")
	panel = await panel_for(host, b)
	check((panel.find_child("Bounds_z", true, false) as SpinBox).value == 96, "restart loses second zone")
	panel._reset_standalone_bounds(panel._bounds_form)
	panel = await panel_for(host, a); type_number(panel, "y", "10")
	panel._save_standalone_bounds(panel._bounds_form); await frames(host)
	check(EmberSceneAuthoring.standalone_box_size(a).is_equal_approx(Vector3(88, applied.y, applied.z)), "restored draft cannot Apply")
	check(plugin._object_inspector.export_bounds_forms(scene).is_empty(), "Apply/reset leaves stale drafts after restart")
	EditorInterface.save_scene()
	check(plugin._get_state().standalone_bounds_forms.is_empty(), "saved native state retains cleared drafts")
	print("PASS bounds drafts restart: raw/two zones/scene unchanged/Apply/reset/empty saved state")
	await close_editor(host, false)

func run_scene_close(host: EditorPlugin) -> void:
	var plugin: Node = await prepare(host)
	if plugin == null: return
	var scene := EditorInterface.get_edited_scene_root()
	var path: NodePath = scene.get_meta("bounds_test_a")
	var zone := scene.get_node(path) as EmberInteract
	var original := EmberSceneAuthoring.standalone_box_size(zone)
	var panel: EmberObjectInspectorPanel = await panel_for(host, zone)
	type_number(panel, "x", "99")
	var tab: TabBar
	for bar in host.get_tree().root.find_children("*", "TabBar", true, false):
		if str(bar.get_path()).contains("EditorSceneTabs"): tab = bar; break
	if tab == null: check(false, "native scene tabs unavailable"); host.get_tree().quit(1); return
	tab.tab_close_pressed.emit(tab.current_tab); await frames(host, 12)
	var confirmed := false
	for dialog in host.get_tree().root.find_children("*", "ConfirmationDialog", true, false):
		if dialog.visible and dialog.get_label().text.contains("Размер зон:"):
			dialog.get_ok_button().pressed.emit(); confirmed = true; break
	check(confirmed, "scene close has no pending bounds warning")
	await frames(host)
	EditorInterface.open_scene_from_path(SCENE); await frames(host)
	scene = EditorInterface.get_edited_scene_root(); zone = scene.get_node(path) as EmberInteract
	panel = await panel_for(host, zone)
	check(text_for(panel, "x") == "99", "scene close Save/reopen loses raw input")
	check(EmberSceneAuthoring.standalone_box_size(zone).is_equal_approx(original), "scene close applies uncommitted bounds")
	panel._reset_standalone_bounds(panel._bounds_form); EditorInterface.save_scene()
	print("PASS bounds drafts scene close: warning/Save/reopen/raw/scene unchanged/reset")
	await close_editor(host, false)
