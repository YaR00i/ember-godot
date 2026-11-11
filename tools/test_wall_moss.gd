extends SceneTree

const Brush := preload("res://addons/ember_import/ember_detail_brush.gd")
const Moss := preload("res://scripts/ember_object_moss.gd")
const MeshMoss := preload("res://scripts/ember_mesh_moss_target.gd")
const ScenePath := "res://scenes/landscape_compact.tscn"
const FixturePath := "user://ember_wall_moss_fixture.tscn"
const ImportPath := "user://ember_moss_import_fixture.tscn"
const GatePath := "Map/Props/WaterfrontGate1/"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var landscape := (load(ScenePath) as PackedScene).instantiate()
	var fixture := Node3D.new()
	fixture.name = "MossFixture"
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.compact_terrain = _terrain()
	map.compact_ground_style = 1
	fixture.add_child(map)
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	map.owner = fixture
	props.owner = fixture
	var wall := landscape.get_node(GatePath + "Panel") as StaticBody3D
	var neighbor := landscape.get_node(GatePath + "Panel2") as StaticBody3D
	for panel in [wall, neighbor]:
		panel.owner = null
		for child in panel.get_children():
			child.owner = null
		panel.reparent(props, false)
		panel.owner = fixture
		for child in panel.get_children():
			child.owner = fixture
	landscape.free()
	wall.position = Vector3(30, 13.08, 32)
	wall.rotation = Vector3.ZERO
	neighbor.position = Vector3(36.94, 13.08, 32)
	neighbor.rotation = Vector3.ZERO
	var asset := _unprepared_instance()
	props.add_child(asset)
	asset.owner = fixture
	asset.position = Vector3(46, 6, 32)
	root.add_child(fixture)
	current_scene = fixture
	var camera := Camera3D.new()
	fixture.add_child(camera)
	camera.look_at_from_position(Vector3(37, 24, 57), Vector3(37, 8, 33))
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 25, 0)
	fixture.add_child(light)
	var projection := map._visual_surface_projection
	var deadline := Time.get_ticks_msec() + 30000
	while projection.pending_tile_count() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	await physics_frame
	await physics_frame
	var before := await _frame()
	await process_frame
	var history := UndoRedo.new()
	var brush := Brush.new()
	root.add_child(brush)
	_check(brush.activate_details(fixture, map, history), "activate detail brush")
	brush.detail_kind = Brush.MOSS_KIND
	brush.radius_m = 0.19
	brush.spacing_blocks = 0.05
	brush.density_per_m2 = 200.0
	var left := Vector3(31.7, 14, 33)
	var right := Vector3(35.0, 14, 33)
	_press(brush, camera, left, true)
	brush.cancel_stroke()
	_check(_masks(props).is_empty(), "cancel in-flight dab")
	_press(brush, camera, left, true)
	_drag(brush, camera, right)
	_press(brush, camera, right, false)
	var wall_masks := _masks(props)
	_check(wall_masks.size() == 2, "one stroke paints both original wall panels")
	var after := await _frame()
	await process_frame
	if before != null and after != null:
		var scale := Vector2(after.get_size()) / root.get_visible_rect().size
		for point: Vector3 in [Vector3(32.8, 14, 33), Vector3(34.0, 14, 33)]:
			var pixel := Vector2i(camera.unproject_position(point) * scale)
			_check(_green_pixels(before, pixel) == 0 and _green_pixels(after, pixel) > 30, "visible moss next to the seam")
		after.save_png("user://ember_moss_wall_seam.png")
	history.undo()
	_check(_masks(props).is_empty(), "one undo removes paint from both panels")
	history.redo()
	_check(_masks(props) == wall_masks, "one redo restores both panels")
	brush.erase = true
	_press(brush, camera, left, true)
	_drag(brush, camera, right)
	_press(brush, camera, right, false)
	_check(_masks(props) != wall_masks, "eraser changes wall coverage")
	history.undo()
	_check(_masks(props) == wall_masks, "undo eraser")
	brush.erase = false
	var ground := Vector3(46, 5, 37)
	var imported := Vector3(46, 6.4, 33.5)
	var hit := brush.pick(camera, camera.unproject_position(imported))
	_check(hit.get("target") == asset.get_node("Visual"), "mesh without physics collision is paintable")
	_press(brush, camera, ground, true)
	_drag(brush, camera, Vector3(46, 5.0, 34.5))
	_drag(brush, camera, imported)
	_press(brush, camera, imported, false)
	var combined := _masks(props)
	_check(combined.size() > 3 and combined.has("Imported/SurfaceMoss"), "one stroke spans terrain and imported visual")
	history.undo()
	_check(_masks(props) == wall_masks, "one undo clears imported and terrain paint")
	history.redo()
	_check(_masks(props) == combined, "one redo restores mixed stroke")
	var mixed_frame := await _frame()
	await process_frame
	if mixed_frame != null: mixed_frame.save_png("user://ember_moss_ground_to_mesh.png")
	var packed := PackedScene.new()
	_check(packed.pack(fixture) == OK and ResourceSaver.save(packed, FixturePath) == OK, "save owned fixture")
	_press(brush, camera, Vector3(27.5, 17, 33), true)
	_press(brush, camera, Vector3(27.5, 17, 33), false)
	_check(_masks(props) != combined, "unsaved edit differs")
	brush.deactivate()
	brush.free()
	history.free()
	fixture.free()
	var reopened := (ResourceLoader.load(FixturePath, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	root.add_child(reopened)
	await process_frame
	await process_frame
	var reopened_props := reopened.get_node("Map/Props")
	_check(_masks(reopened_props) == combined, "reopen restores all saved coverage and discards later edit")
	var reopened_mesh := reopened_props.get_node("Imported/Visual") as MeshInstance3D
	var paint := reopened_props.get_node_or_null("Imported/SurfaceMoss")
	_check(paint != null and paint.get_node_or_null(paint.visual_path) == reopened_mesh and reopened_mesh.get_child_count(true) == 2,
		"imported child resolves after fresh load and regenerates cover and tufts")
	print("General moss failures: ", _failures)
	quit(1 if _failures else 0)


func _terrain() -> EmberTerrainPilotResource:
	var terrain := EmberTerrainPilotResource.new()
	terrain.width = 64
	terrain.depth = 64
	terrain.palette = PackedColorArray([Color.TRANSPARENT, Color("6c963b")])
	terrain.palette_surface_roles = PackedStringArray(["", "grass"])
	terrain.palette_material_ids = PackedStringArray(["", "cartoon_grass"])
	var size := terrain.width * terrain.depth
	terrain.heights.resize(size)
	terrain.heights.fill(5)
	terrain.top_materials.resize(size)
	terrain.top_materials.fill(1)
	terrain.base_materials = terrain.top_materials.duplicate()
	terrain.cap_depths.resize(size)
	terrain.cap_depths.fill(1)
	terrain.water_levels.resize(size)
	terrain.water_materials.resize(size)
	return terrain


func _unprepared_instance() -> Node3D:
	var source := Node3D.new()
	source.name = "Imported"
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(3, 2, 3)
	visual.mesh = mesh
	source.add_child(visual)
	visual.owner = source
	var packed := PackedScene.new()
	packed.pack(source)
	ResourceSaver.save(packed, ImportPath)
	source.free()
	return (ResourceLoader.load(ImportPath, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()


func _masks(props: Node3D) -> Dictionary:
	var result := {}
	for node in props.find_children("*", "", true, false):
		if node is MeshMoss and not node.moss_mask.is_empty():
			result[str(props.get_path_to(node))] = node.moss_mask.duplicate()
		elif "detail_kind" in node and node.detail_kind == Moss.GROUND_KIND and not node.density_cells.is_empty():
			result[str(props.get_path_to(node))] = node.density_cells.duplicate()
	return result


func _press(brush: Node, camera: Camera3D, point: Vector3, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = camera.unproject_position(point)
	brush.forward_input(camera, event)


func _drag(brush: Node, camera: Camera3D, point: Vector3) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = camera.unproject_position(point)
	brush.forward_input(camera, event)


func _frame() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().duplicate()


func _green_pixels(frame: Image, center: Vector2i) -> int:
	var count := 0
	for y in range(-4, 5):
		for x in range(-4, 5):
			var color := frame.get_pixelv(center + Vector2i(x, y))
			if color.g > color.r:
				count += 1
	return count


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error(label)
