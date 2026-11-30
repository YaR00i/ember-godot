@tool
extends "res://tools/editor_test_mechanism_link.gd"
## Run as an editor fixture plugin with qa_mechanism_wire_island.tscn open in an isolated copy.

const Wire := preload("res://addons/ember_import/ember_mechanism_wire_geometry.gd")
const FIXTURE := "res://qa_mechanism_wire_island.tscn"


func _ready() -> void:
	if not ProjectSettings.globalize_path("res://").contains("/Temp/ember-"): return
	if OS.get_environment("EMBER_MECHANISM_WIRE_QA") == "1": _run_wires.call_deferred()


func _run_wires() -> void:
	var importer := await _ready_importer()
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null or scene.scene_file_path != FIXTURE:
		var deadline := Time.get_ticks_msec() + 150000
		var file_system := EditorInterface.get_resource_filesystem()
		while file_system.is_scanning() and Time.get_ticks_msec() < deadline:
			await _frames(5)
		EditorInterface.open_scene_from_path(FIXTURE)
		while Time.get_ticks_msec() < deadline:
			await _frames(5)
			scene = EditorInterface.get_edited_scene_root() as Node3D
			if scene != null and scene.scene_file_path == FIXTURE:
				break
	if not _check(importer != null and scene != null and scene.scene_file_path == FIXTURE, "open the disposable island copy"):
		_finish()
		return
	await _frames(12)
	var map := scene.get_node("Map") as EmberMapLoader
	var terrain := map.authored_terrain3d as Terrain3D
	var start := map.spawn_world()
	var base := _fixture_site(terrain, start)
	if not _check(base.is_finite(), "find a Terrain3D patch for the mechanism"):
		_finish()
		return
	var rig := Node3D.new()
	rig.name = "WireFixture"
	scene.add_child(rig)
	rig.owner = scene
	rig.global_position = base
	var wall := _prop(rig, scene, "Стена", Vector3(0, 1.32, 0), Vector3(4.4, 2.8, 0.25), Color("#394951"))
	var lever := _prop(rig, scene, "Рычаг", Vector3(-3.4, 0.85, 1.2), Vector3(0.38, 0.53, 0.32), Color("#9b602c"))
	var lamp := _prop(rig, scene, "Лампа", Vector3(3.4, 2.65, 0.78), Vector3(0.43, 0.43, 0.43), Color("#edb361"))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.world_3d = scene.get_world_3d()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera := Camera3D.new()
	camera.fov = 43.0
	viewport.add_child(camera)
	camera.global_position = base + Vector3(1.0, 5.1, 8.2)
	camera.look_at(base + Vector3(0.0, 1.0, 0.0))
	camera.current = true
	EditorInterface.set_main_screen_editor("3D")
	importer._mechanism_world_wires._toggle.button_pressed = true
	importer._mechanism_select_tool.call("Связать")
	var link_tool: Control = importer._mechanism_link_tool
	var routes: Control = importer._mechanism_wire_tool
	link_tool.choose_object(lever)
	link_tool._choose_role("lever")
	link_tool.choose_object(lamp)
	link_tool._choose_role("lamp")
	routes._sync()
	_check(routes._meshes.has("/draft_0"), "the linking draft is a world-space mesh")
	link_tool._apply_link()
	routes._sync()
	var circuit: Node3D = routes._circuit
	if not _check(circuit != null and circuit.links.size() == 1 and routes._picker.item_count == 1, "link is shared with the route tool"):
		_finish()
		return
	var link: Dictionary = circuit.links.front()
	var id := Wire.key(link)
	var circuit_path := scene.get_path_to(circuit)
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	routes._begin.pressed.emit()
	await _frames(8)
	var first_ground := base + Vector3(-2.65, 0.0, 1.4)
	var second_ground := base + Vector3(-1.48, 0.0, 1.0)
	first_ground.y = terrain.data.get_surface_height(first_ground)
	second_ground.y = terrain.data.get_surface_height(second_ground)
	var picks := [first_ground, second_ground, wall.to_global(Vector3(-1.45, -0.15, 0.125)),
		wall.to_global(Vector3(-1.45, 0.78, 0.125)), wall.to_global(Vector3(1.63, 0.78, 0.125))]
	routes._grid.button_pressed = true
	for point in picks:
		_click(importer, camera, camera.unproject_position(point))
	if not _check(routes._route.size() == picks.size(), "place five route points in the viewport"):
		_finish()
		return
	_check(circuit.get_node_or_null(routes._route[0].host) == terrain and circuit.get_node_or_null(routes._route[1].host) == terrain,
		"points are bound to the actual Terrain3D")
	var snapped_ground: Vector3 = routes._resolve(routes._route[0]).position
	_check(is_equal_approx(snappedf(snapped_ground.x, 0.25), snapped_ground.x) and is_equal_approx(snappedf(snapped_ground.z, 0.25), snapped_ground.z),
		"ground points respect the snap grid")
	_check(circuit.get_node_or_null(routes._route[4].host) == wall, "wall point has an object-local support")
	_key(importer, camera, KEY_ENTER)
	var saved: Dictionary = circuit.get_meta(Wire.METADATA, {}).duplicate(true)
	if not _check(saved.has(id) and saved[id].size() == picks.size(), "route applied to the existing link"):
		_finish()
		return
	var tube := routes._meshes[id] as MeshInstance3D
	var shape: Array = tube.get_meta(&"wire_anchors")[0]
	_check(Wire.sample(shape, routes._height).size() > picks.size() * 2, "terrain and aerial spans are sampled")
	var air := Wire.sample([{"position": Vector3(0, 4, 0)}, {"position": Vector3(4, 4, 0)}], Callable())
	_check(air[air.size() >> 1].y < 3.8, "free span has a gentle sag")
	var original_mesh := tube.mesh
	routes._sync()
	_check(tube.mesh == original_mesh, "an unchanged route does not rebuild its mesh")
	_check(history.undo() and not circuit.has_meta(Wire.METADATA), "route has its own Undo without deleting the signal")
	_check(circuit.links.size() == 1 and history.redo() and circuit.get_meta(Wire.METADATA) == saved, "Redo restores the route")

	routes.begin()
	var world_point: Dictionary = routes._resolve(routes._route[-1])
	var source_pixel := camera.unproject_position(world_point.position)
	var shifted_pixel := camera.unproject_position(world_point.position - Vector3(0.4, 0.0, 0.0))
	_mouse(importer, camera, source_pixel, true)
	var motion := InputEventMouseMotion.new()
	motion.position = shifted_pixel
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	importer._forward_3d_gui_input(camera, motion)
	_mouse(importer, camera, shifted_pixel, false)
	_check(routes._route != saved[id], "drag moves the draft point")
	_key(importer, camera, KEY_ESCAPE)
	_check(circuit.get_meta(Wire.METADATA) == saved, "Escape discards point movement")

	routes._sync()
	tube = routes._meshes[id]
	var before: Vector3 = tube.get_meta(&"wire_anchors")[0].back().position
	lamp.position += Vector3(0.0, 0.45, 0.0)
	routes._sync()
	var after: Vector3 = tube.get_meta(&"wire_anchors")[0].back().position
	_check(after.y > before.y + 0.3 and circuit.get_meta(Wire.METADATA) == saved, "endpoint follows a moved lamp")

	importer._mechanism_select_tool.call("Схема")
	var workspace: Window = importer._mechanism_workspace
	workspace._set_graph_preview(true)
	_press_source(workspace, str(circuit.component(link.from).label), true)
	routes._sync()
	_check(tube.material_override.albedo_color == routes.SIGNAL, "graph signal changes the real wire material")
	await _frames(12)
	await RenderingServer.frame_post_draw
	var screenshot := OS.get_environment("EMBER_MECHANISM_WIRE_SCREENSHOT")
	if not screenshot.is_empty():
		var image := viewport.get_texture().get_image()
		_check(image != null and image.save_png(screenshot) == OK, "capture the real 3D wire")
		camera.global_position = base + Vector3(0.4, 3.3, -7.8)
		camera.look_at(base + Vector3(0.0, 1.25, 0.0))
		await _frames(8)
		await RenderingServer.frame_post_draw
		_check(viewport.get_texture().get_image().save_png(screenshot.get_basename() + "_behind.png") == OK,
			"capture occlusion from the other side")
	_check(not tube.material_override.no_depth_test, "wire uses the scene depth buffer")
	if _check(EditorInterface.save_scene() == OK, "save wire route in the disposable island copy"):
		var reloaded := (ResourceLoader.load(FIXTURE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var restored := reloaded.get_node_or_null(circuit_path)
		_check(restored != null and restored.get_meta(Wire.METADATA, {}) == saved and restored.links.size() == 1,
			"reopen restores route data and the same link")
		_check(reloaded.find_child("EmberMechanismWirePreview", true, false) == null, "derived wire mesh is absent from the saved scene")
		reloaded.free()
	var without_link: Dictionary = circuit.snapshot()
	without_link.links.clear()
	var removed: Dictionary = importer._interact_actions.apply_mechanism_document(circuit, without_link)
	_check(removed.ok and not circuit.has_meta(Wire.METADATA), "removing a graph link also removes its route")
	_check(history.undo() and circuit.links.size() == 1 and circuit.get_meta(Wire.METADATA) == saved, "undo link deletion restores the matching route")
	viewport.queue_free()
	if _errors.is_empty(): print("MECHANISM_WIRES PASS: island terrain, wall anchors, aerial span, signal, drag/discard, Undo/Redo and save/reopen")
	get_tree().quit(0 if _errors.is_empty() else 1)


func _fixture_site(terrain: Terrain3D, start: Vector3) -> Vector3:
	for offset in [Vector3(28, 0, -18), Vector3(16, 0, 28), Vector3(-22, 0, 20), Vector3(8, 0, -7)]:
		var at: Vector3 = start + offset
		var height: float = terrain.data.get_surface_height(at)
		if not is_finite(height): continue
		var near: float = terrain.data.get_surface_height(at + Vector3(-2.5, 0, 1.5))
		if is_finite(near) and absf(near - height) < 0.5:
			return Vector3(at.x, height, at.z)
	return Vector3.INF


func _prop(root: Node3D, owner_scene: Node3D, label: String, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var box := _box(root, label, at, owner_scene)
	box.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	box.material_override = material
	return box


func _click(plugin: Node, camera: Camera3D, pixel: Vector2) -> void:
	_mouse(plugin, camera, pixel, true)
	_mouse(plugin, camera, pixel, false)


func _mouse(plugin: Node, camera: Camera3D, pixel: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pixel
	event.pressed = pressed
	plugin._forward_3d_gui_input(camera, event)


func _key(plugin: Node, camera: Camera3D, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	plugin._forward_3d_gui_input(camera, event)
