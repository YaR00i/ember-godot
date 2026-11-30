extends RefCounted
## Invoke run(editor_plugin) only in a marked physical QA copy with these fixtures.
## Native runner must also reject ERROR lines in the engine log.
const SCENE := "res://qa_audit/scenes/mechanism_lifecycle.tscn"
const OTHER := "res://qa_audit/scenes/lifecycle_other.tscn"
var errors: Array[String] = []

func check(value: bool, message: String) -> void:
	if not value: errors.append(message); printerr("MECHANISM_DOCK_FAIL ", message)

func frames(host: Node, count := 12) -> void:
	for i in count: await host.get_tree().process_frame

func run(host: EditorPlugin) -> void:
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	if not FileAccess.file_exists("res://.mechanism-editor-test-sandbox") or OS.get_environment("EMBER_MECHANISM_EDITOR_TEST_ROOT").replace("\\", "/").trim_suffix("/") != project.replace("\\", "/"):
		printerr("MECHANISM_DOCK_FAIL requires marked disposable project and matching environment"); return
	await frames(host, 120)
	var plugin := host.get_parent().get_node_or_null("EmberImportPlugin")
	var scene := EditorInterface.get_edited_scene_root()
	if plugin == null or scene == null or scene.scene_file_path != SCENE or scene.find_child("LifecycleGate", true, false) == null or not FileAccess.file_exists(OTHER):
		printerr("MECHANISM_DOCK_FAIL missing native plugin or synthetic fixtures"); host.get_tree().quit(1); return
	for cycle in 3:
		var circuit := scene.find_child("LifecycleGate", true, false)
		var original: Dictionary = circuit.snapshot()
		plugin._mechanism_world_wires._toggle.button_pressed = true
		plugin._mechanism_select_tool.call("Схема")
		plugin._mechanism_inspector.focus_component(circuit, "door")
		var workspace: Window = plugin._mechanism_workspace
		var old_view: WeakRef = weakref(plugin._mechanism_inspector)
		var old_workspace: WeakRef = weakref(workspace)
		var label := "Черновик цикла %d" % cycle
		workspace._name.text = label; workspace._name.text_changed.emit(label)
		plugin._mechanism_world_wires._toggle.button_pressed = false
		await frames(host)
		check(not plugin._mechanism_dock.is_visible_in_tree(), "mode off hides mechanism dock")
		EditorInterface.get_selection().clear(); EditorInterface.get_selection().add_node(circuit)
		await frames(host)
		check(not plugin._mechanism_dock.is_visible_in_tree(), "selection reopens disabled mode")
		plugin._mechanism_world_wires._toggle.button_pressed = true
		plugin._mechanism_select_tool.call("Схема")
		plugin._mechanism_inspector.focus_component(circuit, "door")
		check(workspace._name.text == label, "mode toggle loses pending form")
		EditorInterface.save_scene()
		EditorInterface.open_scene_from_path(OTHER)
		await frames(host, 24)
		check(old_view.get_ref() == null and old_workspace.get_ref() == null, "old scene view/workspace survives tab switch")
		check(plugin._mechanism_inspector == null and not plugin._mechanism_dock.is_visible_in_tree(), "other scene shows stale properties")
		EditorInterface.open_scene_from_path(SCENE)
		await frames(host, 24)
		scene = EditorInterface.get_edited_scene_root(); circuit = scene.find_child("LifecycleGate", true, false)
		plugin._mechanism_world_wires._toggle.button_pressed = true
		plugin._mechanism_select_tool.call("Схема")
		plugin._mechanism_inspector.focus_component(circuit, "door")
		check(plugin._mechanism_workspace._name.text == label, "tab return loses draft")
		var tab: TabBar
		for bar in host.get_tree().root.find_children("*", "TabBar", true, false):
			if str(bar.get_path()).contains("EditorSceneTabs"): tab = bar; break
		if tab == null: check(false, "native scene tabs unavailable"); break
		tab.tab_close_pressed.emit(tab.current_tab)
		await frames(host)
		var confirmed := false
		for dialog in host.get_tree().root.find_children("*", "ConfirmationDialog", true, false):
			if dialog.visible and dialog.get_label().text.contains("Механизмы:"):
				dialog.get_ok_button().pressed.emit(); confirmed = true; break
		check(confirmed, "native close has no pending form warning")
		await frames(host, 24)
		EditorInterface.open_scene_from_path(SCENE)
		await frames(host, 24)
		scene = EditorInterface.get_edited_scene_root(); circuit = scene.find_child("LifecycleGate", true, false)
		plugin._mechanism_world_wires._toggle.button_pressed = true
		plugin._mechanism_select_tool.call("Схема")
		plugin._mechanism_inspector.focus_component(circuit, "door")
		check(plugin._mechanism_workspace._name.text == label, "scene close Save/reopen loses draft")
		check(circuit.snapshot() == original, "native Save implicitly applies form fields")
		check(plugin._mechanism_dock.is_visible_in_tree(), "reopened mechanism dock invisible")
		print("MECHANISM_DOCK_CYCLE ", cycle)
	plugin._mechanism_workspace.discard_all_forms(); EditorInterface.save_scene()
	await frames(host)
	if not errors.is_empty(): host.get_tree().quit(1); return
	print("PASS mechanism dock: mode/selection, tab release, draft return, native close Save/reopen x3")
	var editor: Node = host.get_parent()
	while editor != null and editor.get_class() != "EditorNode": editor = editor.get_parent()
	if editor != null: editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
