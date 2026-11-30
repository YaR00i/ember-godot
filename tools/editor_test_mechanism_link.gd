@tool
extends EditorPlugin
## Enable as a fixture plugin in an isolated copy with EMBER_MECHANISM_LINK_QA=1.
## Use "graph" with qa_logic_example_base.tscn open to test the graph in place.

const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
var _errors: Array[String] = []
var _path := "res://qa_mechanism_link_%d.tscn" % OS.get_process_id()


func _ready() -> void:
	if not ProjectSettings.globalize_path("res://").contains("/Temp/ember-"): return
	match OS.get_environment("EMBER_MECHANISM_LINK_QA"):
		"1": _run.call_deferred()
		"graph": _run_loaded_graph.call_deferred()


func _run_loaded_graph() -> void:
	const FIXTURE := "res://qa_logic_example_base.tscn"
	var importer := await _ready_importer()
	if not _check(importer != null, "Ember plugin or editor preparation unavailable"):
		_finish()
		return
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or scene.scene_file_path != FIXTURE:
		var deadline := Time.get_ticks_msec() + 120000
		var file_system := EditorInterface.get_resource_filesystem()
		while file_system.is_scanning() and Time.get_ticks_msec() < deadline:
			await _frames(5)
		EditorInterface.open_scene_from_path(FIXTURE)
		while Time.get_ticks_msec() < deadline:
			await _frames(5)
			scene = EditorInterface.get_edited_scene_root()
			if scene != null and scene.scene_file_path == FIXTURE:
				break
	if not _check(scene != null and scene.scene_file_path == FIXTURE, "open the disposable graph fixture"):
		_finish()
		return
	await _frames(12)
	_path = scene.scene_file_path
	EditorInterface.set_main_screen_editor("3D")
	importer._mechanism_world_wires._toggle.button_pressed = true
	importer._mechanism_select_tool.call("Схема")
	await _check_graph_examples(importer._mechanism_workspace)
	await _check_light_chain_example(importer._mechanism_workspace)
	await _check_tray_example(importer._mechanism_workspace)
	_check_catalog_link(importer, scene)
	if _errors.is_empty(): print("MECHANISM_GRAPH PASS: library, light and ice previews, named 3D actions, expand/return, undo and save/reopen")
	get_tree().quit(0 if _errors.is_empty() else 1)


func _ready_importer() -> Node:
	await _frames(20)
	var importer := get_parent().get_node_or_null("EmberImportPlugin")
	if importer == null: return null
	var deadline := Time.get_ticks_msec() + 60000
	while importer._editor_preparation != null and not importer._editor_preparation._complete:
		if Time.get_ticks_msec() >= deadline: return null
		await _frames(1)
	return importer


func _run() -> void:
	var importer := await _ready_importer()
	if not _check(importer != null, "Ember plugin or editor preparation unavailable"):
		_finish()
		return
	var fixture := Node3D.new()
	fixture.name = "Связи"
	_box(fixture, "Рычаг", Vector3(-4, 0, 0))
	_box(fixture, "Лампа", Vector3(0, 0, 0))
	_box(fixture, "ПерваяПлита", Vector3(-4, 0, 3))
	_box(fixture, "ВтораяПлита", Vector3(0, 0, 3))
	var body := AnimatableBody3D.new()
	body.name = "Мост"
	body.position = Vector3(4, 0, 3)
	body.sync_to_physics = false
	fixture.add_child(body)
	body.owner = fixture
	_box(body, "Настил", Vector3.ZERO, fixture)
	_box(fixture, "СчётнаяЛампа", Vector3(4, 0, 0))
	var scene := PackedScene.new()
	scene.pack(fixture)
	fixture.free()
	if not _check(ResourceSaver.save(scene, _path) == OK, "could not save fixture"):
		_finish()
		return
	EditorInterface.get_resource_filesystem().update_file(_path)
	EditorInterface.open_scene_from_path.call_deferred(_path)
	var root: Node3D
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await _frames(1)
		root = EditorInterface.get_edited_scene_root() as Node3D
		if root != null and root.scene_file_path == _path and root.is_inside_tree():
			await _frames(12)
			if EditorInterface.get_edited_scene_root() == root and root.is_inside_tree(): break
	if not _check(root != null and root.scene_file_path == _path and root.is_inside_tree(), "fixture did not open"):
		_finish()
		return
	EditorInterface.set_main_screen_editor("3D")
	importer._mechanism_world_wires._toggle.button_pressed = true
	var tool: Node = importer._mechanism_link_tool
	if not _check(is_instance_valid(tool) and tool.visible, "3D link tool did not open by default"):
		_finish()
		return
	_check(is_instance_valid(importer._mechanism_inspector._message), "inspector initialization stopped before the action bindings")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(-4, 8, 0)
	camera.look_at(Vector3(-4, 0, 0), Vector3.FORWARD)
	await _frames(5)
	if not _check(camera.is_inside_tree() and EditorInterface.get_edited_scene_root() == root, "fixture lost the active viewport"):
		_finish()
		return
	var pixel := camera.unproject_position(root.get_node("Рычаг").global_position)
	var click := InputEventMouseButton.new()
	click.position = pixel
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	tool.forward_input(camera, click)
	if not _check(tool._picked == root.get_node("Рычаг"), "3D picking did not resolve the lever"):
		_finish()
		return
	tool._choose_role("lever")
	tool.choose_object(root.get_node("Лампа"))
	tool._choose_role("lamp")
	_try(tool)
	tool._preview_signal(true, 0)
	_check(tool._preview_output() and _circuit_count(root) == 0, "preview did not light the signal or wrote to the scene")
	tool._preview_signal(false, 0)
	_check(not tool._preview_output(), "preview did not turn off")
	tool._apply_link()
	_check(_circuit_count(root) == 1, "direct link did not create one circuit")
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(root))
	_check(history.undo() and _circuit_count(root) == 0, "undo did not remove the connection")
	_check(history.redo() and _circuit_count(root) == 1, "redo did not restore the connection")
	tool.reset()
	tool.choose_object(root.get_node("ПерваяПлита"))
	tool._choose_role("plate")
	_select_condition(tool, "all")
	tool.choose_object(root.get_node("ВтораяПлита"))
	tool._choose_role("plate")
	tool.choose_object(root.get_node("Мост/Настил"))
	_check(tool._picked == root.get_node("Мост"), "picked the visual child instead of the physical bridge")
	tool._choose_role("drive")
	tool._set_destination(Vector3(6, 0, 3))
	_try(tool)
	tool._preview_signal(true, 0)
	_check(not tool._preview_output(), "ALL accepted only the first plate")
	tool._preview_signal(true, 1)
	_check(tool._preview_output(), "ALL ignored the second plate")
	tool._preview_signal(false, 0)
	_check(not tool._preview_output(), "ALL ignored a released plate")
	tool._apply_link()
	_check(_circuit_count(root) == 2, "plate link did not create its circuit")
	_check(history.undo() and root.get_node("ПерваяПлита").get_child_count() == 0 and _circuit_count(root) == 1,
		"undo did not remove generated plate geometry and circuit")
	_check(history.redo() and root.get_node("ПерваяПлита").get_child_count() == 1 and _circuit_count(root) == 2,
		"redo did not restore generated plate geometry and circuit")
	tool.reset()
	tool.choose_object(root.get_node("Рычаг"))
	_select_condition(tool, "counter")
	tool._count.value = 2
	tool.choose_object(root.get_node("СчётнаяЛампа"))
	tool._choose_role("lamp")
	_try(tool)
	tool._preview_signal(true, 0)
	tool._preview_signal(true, 0)
	_check(not tool._preview_output(), "counter counted a held input twice")
	tool._preview_signal(false, 0)
	tool._preview_signal(true, 0)
	_check(tool._preview_output(), "counter did not count the second activation")
	tool._apply_link()
	_check(_circuit_count(root) == 2, "the existing lever was duplicated")
	importer._mechanism_select_tool.call("Схема")
	_check(importer._mechanism_workspace._editor_body.visible and not tool.visible, "scheme did not open")
	camera.queue_free()
	if not _check(EditorInterface.get_edited_scene_root() == root, "active scene changed before Save"):
		_finish()
		return
	if not _check(EditorInterface.save_scene() == OK, "fixture save failed"):
		_finish()
		return
	var packed := ResourceLoader.load(_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var reopened := packed.instantiate()
	_check(_circuit_count(reopened) == 2, "reopen lost a circuit")
	for node in reopened.get_children():
		if node.get_script() == Circuit:
			var problems: Array[String] = node.document_errors(node.snapshot())
			_check(problems.is_empty(), "invalid bindings after reopen: " + str(problems))
	reopened.free()
	await _check_graph_examples(importer._mechanism_workspace)
	_finish()


func _check_graph_examples(workspace: Window) -> void:
	var examples := workspace._editor_body.find_child("MechanismExamples", true, false) as MenuButton
	if not _check(examples != null, "example menu missing"): return
	var popup := examples.get_popup()
	popup.index_pressed.emit(0)
	if not _check(workspace._preview_toggle.button_pressed, "example did not open a signal preview"): return
	var lamp := _example_row(workspace, "lamp")
	_press_source(workspace, "Рычаг", true)
	_check(workspace._preview.active(lamp), "lever example did not reach the lamp")
	var lamp_card := workspace._graph.get_node_or_null(NodePath(lamp.id)) as GraphNode
	_check(lamp_card != null and lamp_card.get_node("PreviewStatus").text == "Команда получена",
		"lamp card is missing the live reason")

	popup.index_pressed.emit(1)
	var bridge := _example_row(workspace, "drive")
	_press_source(workspace, "Плита у моста", true)
	_press_source(workspace, "Плита у моста", false)
	var hold := _example_row(workspace, "hold")
	workspace._preview.step(2.0)
	_check(workspace._preview.active(bridge) and workspace._preview.reason(hold).begins_with("Держит ещё"),
		"bridge example did not show its remaining hold")
	workspace._preview.step(3.0)
	_check(not workspace._preview.active(bridge), "bridge example did not release after its timer")

	popup.index_pressed.emit(2)
	var gate := _example_row(workspace, "door")
	_press_source(workspace, "Левая плита", true)
	_check(not workspace._preview.active(gate), "one plate opened the example gate")
	_press_source(workspace, "Правая плита", true)
	_check(workspace._preview.active(gate), "two correct plates did not open the example gate")
	_press_source(workspace, "Запретная плита", true)
	_check(not workspace._preview.active(gate) and "Запретная плита" in workspace._preview.reason(_example_row(workspace, "not")),
		"forbidden plate did not explain the block")
	_check("освободить" in workspace._preview_summary.text and "Запретная плита" in workspace._preview_summary.text,
		"summary did not trace the forbidden plate")
	workspace._toggle_graph_window()
	_check(workspace.visible and workspace._editor_body.get_parent() == workspace, "graph did not expand")
	var screenshot := OS.get_environment("EMBER_MECHANISM_SCREENSHOT")
	if not screenshot.is_empty():
		await _frames(12)
		await RenderingServer.frame_post_draw
		var screen := workspace.get_texture().get_image()
		_check(screen != null and screen.save_png(screenshot) == OK, "could not capture preview")
	workspace.collapse_graph_window()
	_check(not workspace.visible and workspace._preview_toggle.button_pressed and not workspace._preview.active(gate),
		"returning to the bottom panel lost the preview state")

	var threshold: String = workspace.add_logic("threshold")
	if not _check(not threshold.is_empty(), "could not add threshold block"): return
	workspace._input_count.value = 5
	workspace.discard_form()
	_check(int(workspace._input_count.value) == 3 and workspace.root_circuit().component(threshold).input_count == 3,
		"discard kept the threshold draft")
	workspace._input_count.value = 4
	workspace._active_required.value = 3
	workspace._apply_fields()
	var block: Node = workspace.root_circuit().component(threshold)
	_check(block.input_count == 4 and block.active_required == 3, "new fields did not apply")
	var card := workspace._graph.get_node_or_null(NodePath(threshold)) as GraphNode
	_check(card != null and card.get_input_port_count() == 4, "graph did not add the fourth input")
	workspace._undo(false)
	_check(workspace.root_circuit().component(threshold).input_count == 3, "logic fields did not undo")
	workspace._undo(true)
	_check(workspace.root_circuit().component(threshold).input_count == 4, "logic fields did not redo")
	var name := NodePath(str(workspace.root_circuit().name))
	if _check(EditorInterface.save_scene() == OK, "logic scene could not be saved"):
		var reopened := (ResourceLoader.load(_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var saved := reopened.get_node_or_null(name)
		_check(saved != null and saved.component(threshold) != null and saved.component(threshold).active_required == 3,
			"logic fields did not survive scene reload")
		reopened.free()


func _press_source(workspace: Window, caption: String, value: bool) -> void:
	for child in workspace._preview_controls.get_children():
		if child is CheckButton and child.text == caption:
			child.button_pressed = value
			return
	_check(false, "missing preview source: " + caption)


func _check_light_chain_example(workspace: Window) -> void:
	var menu := workspace._editor_body.find_child("MechanismExamples", true, false) as MenuButton
	if not _check(menu != null and menu.get_popup().item_count >= 4, "light chain example is absent"): return
	menu.get_popup().index_pressed.emit(3)
	var bridge := _example_row(workspace, "drive")
	var door := _example_row(workspace, "door")
	var receiver := _example_row(workspace, "light_receiver")
	if not _check(not receiver.is_empty(), "light chain did not open"): return
	for pair in [[bridge, "Доехал"], [door, "Открылась"], [receiver, "Принял свет"]]:
		var output := workspace._graph.get_node_or_null(NodePath("%s/Signal0/Output" % pair[0].id)) as Label
		_check(output != null and output.text == pair[1] + " →", "missing output label: " + pair[1])
	_press_source(workspace, "Рычаг прожектора", true)
	_check(not workspace._preview.active(receiver), "unarmed receiver reacted to light")
	for plate in ["Левая плита", "Средняя плита", "Правая плита"]:
		_press_source(workspace, plate, true)
	_check(workspace._preview.active(bridge) and not workspace._preview.active(door), "preview skipped bridge motion")
	workspace._preview.step(1.05)
	_check(workspace._preview.active(door) and not workspace._preview.active(receiver), "preview skipped door motion")
	workspace._preview.step(0.85)
	_check(workspace._preview.active(receiver), "preview did not combine the two branches")
	_press_source(workspace, "Приёмник · луч доходит", false)
	_check(workspace._preview.reason(receiver) == "Включён · луч перекрыт", "preview did not report a blocked beam")
	_press_source(workspace, "Приёмник · луч доходит", true)
	_check(workspace._preview.active(receiver), "preview did not recover the light path")
	_check(workspace._preview_summary.text == "Маяк · Горит", "preview summary did not reach the final action")
	var screenshot := OS.get_environment("EMBER_MECHANISM_LIGHT_SCREENSHOT")
	if not screenshot.is_empty():
		workspace._toggle_graph_window()
		await _frames(12)
		await RenderingServer.frame_post_draw
		var screen := workspace.get_texture().get_image()
		_check(screen != null and screen.save_png(screenshot) == OK, "could not capture the light chain")
		workspace.collapse_graph_window()


func _check_tray_example(workspace: Window) -> void:
	var library := workspace._editor_body.find_child("MechanismAddBlock", true, false) as MenuButton
	if not _check(library != null and library.text.ends_with("Библиотека"), "the shared library is absent"): return
	var catalog := library.get_popup()
	var captions := PackedStringArray()
	for i in catalog.item_count: captions.append(catalog.get_item_text(i))
	for caption in ["Лоток для воды · Замёрз", "Лоток для воды · Подать воду / Охладить", "Приёмник света · Принял свет"]:
		_check(caption in captions, "missing shared library entry: " + caption)
	var menu := workspace._editor_body.find_child("MechanismExamples", true, false) as MenuButton
	if not _check(menu != null and menu.get_popup().item_count >= 5, "frozen tray example is absent"): return
	menu.get_popup().index_pressed.emit(4)
	var tray := _example_row(workspace, "elemental_tray")
	var bridge := _example_row(workspace, "drive")
	if not _check(not tray.is_empty() and not bridge.is_empty(), "frozen tray example did not open"): return
	_press_source(workspace, "Рычаг холода", true)
	workspace._preview.step(1.0)
	_check(workspace._preview.reason(tray) == "Пуст · ждёт воду" and not workspace._preview.active(bridge),
		"cold alone started an action in the dry tray")
	_press_source(workspace, "Рычаг воды", true)
	workspace._preview.step(0.2)
	_check(workspace._preview.reason(tray) == "Замерзает" and not workspace._preview.active(bridge),
		"editor preview skipped the freeze")
	workspace._preview.step(0.5)
	workspace._draw_graph_preview()
	_check(workspace._preview.active(tray) and workspace._preview.active(bridge), "ice did not start the bridge in the graph")
	var screenshot := OS.get_environment("EMBER_MECHANISM_TRAY_SCREENSHOT")
	if not screenshot.is_empty():
		workspace._preview.step(0.9)
		workspace._draw_graph_preview()
		workspace._toggle_graph_window()
		await _frames(12)
		await RenderingServer.frame_post_draw
		var screen := workspace.get_texture().get_image()
		_check(screen != null and screen.save_png(screenshot) == OK, "could not capture the tray example")
		workspace.collapse_graph_window()
	_press_source(workspace, "Рычаг холода", false)
	workspace._preview.step(0.6)
	_check(workspace._preview.reason(tray) == "Наполнен · ждёт холод" and not workspace._preview.active(bridge),
		"thaw did not reset the graph")


func _check_catalog_link(importer: Node, scene: Node3D) -> void:
	const Plan := preload("res://addons/ember_import/ember_mechanism_link_plan.gd")
	var spot := SpotLight3D.new()
	var omni := OmniLight3D.new()
	_check(Plan.action_ports("light_receiver", {"kind": "lamp", "object": spot}, "") == [0, 1], "spotlight was filtered out")
	_check(Plan.action_ports("light_receiver", {"kind": "lamp", "object": omni}, "") == [0], "ordinary lamp offered a physical beam connection")
	spot.free()
	omni.free()
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.map_id = "library_fixture"
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	scene.add_child(map)
	map.owner = scene
	props.owner = scene
	importer._mechanism_select_tool.call("Разместить")
	var place := importer._mechanism_parts.find_child("PlaceElementalTray", true, false) as Button
	if not _check(place != null and place.is_visible_in_tree(), "the tray placement command is missing"): return
	place.pressed.emit()
	var tray: Node3D = importer._place_mechanism_detail(scene, Vector3.ZERO)
	if not _check(Plan.Catalog.is_tray(tray) and tray.get_parent() == props, "placement did not create a tray in Map/Props"): return
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	_check(history.undo() and tray.get_parent() == null, "undo did not remove the placed tray")
	_check(history.redo() and tray.get_parent() == props, "redo did not restore the placed tray")
	var water := _box(scene, "Вода", Vector3(0, 0, 2))
	var cold := _box(scene, "Холод", Vector3(0, 0, -2))
	importer._mechanism_select_tool.call("Связать")
	var tool: Control = importer._mechanism_link_tool
	for entry in [[water, 0], [cold, 1]]:
		tool.choose_object(entry[0])
		tool._choose_role("lever")
		tool.choose_object(tray.get_node("Основание"))
		var captions := PackedStringArray()
		for button in tool._options.get_children(): captions.append(button.text)
		_check("Подать воду" in captions and "Охладить" in captions, "3D tool did not offer both tray actions")
		tool._choose_role("elemental_tray", entry[1])
		tool._apply_link()
	var roles: Dictionary = tool._bound.get(tray, {})
	if not _check(roles.has("elemental_tray"), "3D tray did not get a library binding"): return
	var circuit: Node3D = roles.elemental_tray.circuit
	var ports := PackedInt32Array()
	for link in circuit.links:
		if link.to == roles.elemental_tray.id: ports.append(link.port)
	_check(ports == PackedInt32Array([0, 1]), "3D links did not keep the two independent inputs")
	tool.choose_object(tray.get_node("Основание"))
	_check(tool._sources.size() == 1 and tool._sources[0].kind == "elemental_tray",
		"3D tool did not expose the same tray as a named event")
	tool.reset()
	var tray_path := scene.get_path_to(tray)
	if _check(EditorInterface.save_scene() == OK, "save the authored tray and its inputs"):
		var packed := ResourceLoader.load(scene.scene_file_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		var restored := packed.instantiate()
		_check(Plan.Catalog.is_tray(restored.get_node_or_null(tray_path)), "placed tray did not survive scene reopening")
		restored.free()


func _example_row(workspace: Window, kind: String) -> Dictionary:
	for row in workspace._document.nodes:
		if row.kind == kind: return row
	_check(false, "example does not have " + kind)
	return {}


func _try(tool: Node) -> void:
	_check(not tool._preview.is_empty() and not tool._preview.has("error"), "draft is not valid: " + str(tool._preview.get("error", "")))
	if not tool._preview.has("error") and not tool._preview.is_empty(): tool._start_preview()


func _select_condition(tool: Node, id: String) -> void:
	for index in tool._condition.item_count:
		if tool._condition.get_item_metadata(index) == id:
			tool._condition.select(index)
			tool._condition.item_selected.emit(index)
			return
	_check(false, "condition missing: " + id)


func _circuit_count(root: Node) -> int:
	return root.get_children().filter(func(node): return node.get_script() == Circuit).size()


func _box(parent: Node3D, label: String, at: Vector3, root: Node3D = null) -> MeshInstance3D:
	var box := MeshInstance3D.new()
	box.name = label
	box.position = at
	box.mesh = BoxMesh.new()
	parent.add_child(box)
	box.owner = root if root != null else parent
	return box


func _frames(count: int) -> void:
	for frame in count: await get_tree().process_frame


func _check(value: bool, message: String) -> bool:
	if not value:
		_errors.append(message)
		printerr("MECHANISM_LINK FAIL: ", message)
	return value


func _finish() -> void:
	if _errors.is_empty(): print("MECHANISM_LINK PASS: 3D picking, three graph examples, logic fields, preview, undo/redo and save/reopen")
	get_tree().quit(0 if _errors.is_empty() else 1)
