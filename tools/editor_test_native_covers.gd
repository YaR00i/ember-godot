@tool
extends "res://tools/editor_test_mechanism_link.gd"
## Load from a fixture plugin with a disposable copy of the island as FIXTURE.
const FIXTURE := "res://qa_native_covers_island.tscn"
const LeafCover = preload("res://scripts/ember_ground_leaf_cover.gd")
const MeshMoss = preload("res://scripts/ember_mesh_moss_target.gd")


func _ready() -> void:
	if ProjectSettings.globalize_path("res://").contains("/Temp/ember-") and OS.get_environment("EMBER_NATIVE_COVERS_QA") == "1":
		_run_covers.call_deferred()


func _run_covers() -> void:
	var importer := await _ready_importer()
	var scene := EditorInterface.get_edited_scene_root() as Node3D
	if scene == null or scene.scene_file_path != FIXTURE:
		var deadline := Time.get_ticks_msec() + 150000
		while EditorInterface.get_resource_filesystem().is_scanning() and Time.get_ticks_msec() < deadline:
			await _frames(5)
		EditorInterface.open_scene_from_path(FIXTURE)
		while Time.get_ticks_msec() < deadline:
			await _frames(5)
			scene = EditorInterface.get_edited_scene_root() as Node3D
			if scene != null and scene.scene_file_path == FIXTURE: break
	if not _check(importer != null and scene != null and scene.scene_file_path == FIXTURE, "open the disposable Terrain3D island"):
		_end()
		return
	var map := scene.get_node("Map") as EmberMapLoader
	var terrain := map.authored_terrain3d as Terrain3D
	await _frames(12)
	var ground := Vector3.INF
	var surface := map.native_cover_surface()
	for offset in [Vector3(28, 0, -18), Vector3(16, 0, 28), Vector3(-22, 0, 20), Vector3(8, 0, -7), Vector3.ZERO]:
		var candidate: Vector3 = map.spawn_world() + offset
		candidate.y = terrain.data.get_surface_height(candidate)
		if candidate.is_finite() and not surface.water_surface_sample(candidate, candidate.y).wet:
			ground = candidate
			break
	if not _check(ground.is_finite(), "find dry Terrain3D near the route"):
		_end()
		return
	var props := map.get_node("Props") as Node3D
	var rock := MeshInstance3D.new()
	rock.name = "CoverTestRock"
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 1.6, 1.0)
	rock.mesh = box
	props.add_child(rock)
	rock.owner = scene
	rock.global_position = ground + Vector3(2.6, 1.5, 0.0)
	var viewport := EditorInterface.get_editor_viewport_3d(0)
	var camera := Camera3D.new()
	camera.far = 800.0
	viewport.add_child(camera)
	camera.position = ground + Vector3(1.3, 3.2, 5.6)
	camera.look_at(ground + Vector3(1.3, 0.5, 0.0))
	camera.make_current()
	importer._select_native_terrain()
	await _frames(3)
	var toolbar: Control = importer._native_location_toolbar
	var button := toolbar.get_node("OpenNativeCoverBrush") as Button
	button.pressed.emit()
	await _frames(5)
	var brush: Node = importer._detail_brush
	if not _check(button.is_visible_in_tree() and brush.active and importer._detail_bottom.is_visible_in_tree(),
			"visible toolbar opens the cover brush in the bottom panel"):
		_end()
		return
	_check(not EditorInterface.get_selection().get_selected_nodes().has(terrain), "cover painting releases the Terrain3D tool")
	brush.choose_kind(3)
	brush.controls.radius_m.value = 1.15
	brush.controls.density_per_m2.value = 200.0
	var picked: Dictionary = brush.pick(camera, camera.unproject_position(ground))
	_click_cover(importer, camera, ground)
	var leaves := _leaf_patches(props)
	if not _check(not leaves.is_empty(), "viewport click stores a leaf mask on native ground"):
		print("NATIVE_COVERS ground=", ground, " picked=", picked, " kind=", brush.detail_kind, " status=", brush._status.text)
		_end()
		return
	var leaf: Node = leaves.front()
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	_check(history.undo() and _leaf_patches(props).is_empty(), "Undo removes the leaf stroke")
	_check(history.redo() and not _leaf_patches(props).is_empty(), "Redo restores the leaf stroke")
	brush.controls.erase.button_pressed = true
	_click_cover(importer, camera, ground)
	_check(_leaf_patches(props).is_empty(), "eraser clears the leaf mask")
	_check(history.undo() and not _leaf_patches(props).is_empty(), "Undo restores an erased stroke")
	brush.controls.erase.button_pressed = false
	brush.choose_kind(4)
	brush.controls.radius_m.value = 0.35
	var wall := rock.global_position + Vector3(0.0, 0.0, 0.5)
	_click_cover(importer, camera, wall)
	var moss := rock.find_children("*", "", false, true).filter(func(node: Node) -> bool: return node is MeshMoss)
	_check(not moss.is_empty(), "moss binds to the selected scene mesh")
	_click_cover(importer, camera, ground + Vector3(-1.6, 0.0, 0.3))
	var ground_moss := props.find_children("GroundMoss*", "", false, true)
	_check(not ground_moss.is_empty(), "the same moss brush also paints Terrain3D")
	brush.choose_kind(5)
	_click_cover(importer, camera, ground + Vector3(0.9, 0.0, 0.55))
	var wet := props.find_children("GroundCover6*", "", false, true)
	_check(not wet.is_empty(), "an existing elemental preset paints on native ground")
	var deadline := Time.get_ticks_msec() + 15000
	while (not is_instance_valid(leaf._leaf_decal) or leaf._leaf_decal.texture_albedo == null) and Time.get_ticks_msec() < deadline:
		await _frames(3)
	await _frames(15)
	_check(is_instance_valid(leaf._leaf_decal) and leaf._leaf_decal.visible and leaf._leaf_decal.texture_albedo != null,
		"Forward+ publishes the real leaf decal")
	_check(_leaf_patches(props).any(func(patch: Node) -> bool:
		return is_instance_valid(patch._folded_leaves) and patch._folded_leaves.mesh != null),
		"Forward+ publishes folded leaf geometry for a dense stroke")
	_check((terrain.render_layers & LeafCover.GROUND_LAYER) != 0, "decal receives the Terrain3D render layer")
	if not is_instance_valid(leaf._leaf_decal):
		print("NATIVE_COVERS renderer: anchor=", surface.detail_world_anchor(), " area=", leaf._world_area(),
			" resident=", leaf._detail_resident, " dirty=", leaf._dirty, " rebuilding=", leaf._rebuilding)
	var capture := OS.get_environment("EMBER_NATIVE_COVERS_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		var image := EditorInterface.get_base_control().get_viewport().get_texture().get_image()
		if image != null: image.save_png(capture)
	brush.choose_kind(3)
	var before_discard: Dictionary = leaf.density_cells.duplicate()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = camera.unproject_position(ground + Vector3(-0.45, 0.0, 0.15))
	importer._forward_3d_gui_input(camera, press)
	_check(brush._dragging, "a new stroke is in progress before Escape")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	importer._forward_3d_gui_input(camera, key)
	_check(not brush.active and not importer._detail_bottom.is_visible_in_tree(), "Escape closes the bottom tool")
	_check(leaf.density_cells == before_discard and brush._drafts.is_empty(), "Escape discards an unfinished stroke")
	button.pressed.emit()
	importer._select_native_terrain()
	_check(not brush.active and EditorInterface.get_selection().get_selected_nodes().has(terrain), "return to native terrain mode")
	var save_error := EditorInterface.save_scene()
	_check(save_error == OK, "save the disposable island")
	var saved := ResourceLoader.load(FIXTURE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var reloaded := saved.instantiate() if saved != null else null
	if _check(reloaded != null, "reload the painted scene"):
		var saved_props := reloaded.get_node("Map/Props")
		_check(not _leaf_patches(saved_props).is_empty() and not saved_props.find_children("GroundMoss*", "", false, true).is_empty(), "ground masks survive reload")
		_check(not saved_props.get_node("CoverTestRock").find_children("*", "", false, true).filter(func(node: Node) -> bool: return node is MeshMoss).is_empty(), "object covering survives reload")
		reloaded.free()
	_end()


func _click_cover(importer: Node, camera: Camera3D, point: Vector3) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = camera.unproject_position(point)
		importer._forward_3d_gui_input(camera, click)


func _leaf_patches(props: Node) -> Array[Node]:
	return props.find_children("GroundLeaves*", "", false, true).filter(func(node: Node) -> bool: return not node.density_cells.is_empty())


func _end() -> void:
	if _errors.is_empty(): print("NATIVE_COVERS PASS: toolbar, Terrain3D leaves/moss/wet, object moss, layers, erase, history, save/reload")
	get_tree().quit(0 if _errors.is_empty() else 1)
