@tool
extends EditorPlugin
## Enable as a fixture plugin in a disposable ember-entry-* editor copy.

const Creation = preload("res://addons/ember_import/ember_compact_map_creation.gd")
const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const ToolDock = preload("res://addons/ember_import/ember_workshop_tool_dock.gd")
const Plot = Site.Plot
const Rooms = Site.Rooms
const FULL_HD := Vector2i(1920, 1080)

var _evidence := OS.get_environment("EMBER_CONSTRUCTION_WORKSPACE_QA")


func _ready() -> void:
	if not _evidence.is_empty() and ProjectSettings.globalize_path("res://").contains("ember-entry-"):
		_run.call_deferred()


func _run() -> void:
	await _frames(30)
	var importer := get_parent().get_node_or_null("EmberImportPlugin")
	if not _check(importer != null, "Missing Ember editor plugin"): return
	var ready_deadline := Time.get_ticks_msec() + 75000
	while not importer._editor_preparation._complete:
		if not _check(Time.get_ticks_msec() < ready_deadline, "Editor preparation did not finish"): return
		await _frames(1)
	var creation := Creation.new()
	creation.scene_directory = "res://qa_generation/scenes"
	creation.terrain_directory = "res://qa_generation/terrains"
	var directory := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(creation.scene_directory))
	if not _check(directory == OK, "Could not create the disposable construction fixture directory"): return
	if not _check(creation.prepare_sections("workspace_%d" % OS.get_process_id(), 2, 3, 48), creation.error): return
	var path := await creation.commit_native()
	if not _check(not path.is_empty(), creation.error): return
	var tool: Node = importer._native_construction
	_resize(FULL_HD)
	importer.hide_bottom_panel()
	EditorInterface.set_main_screen_editor("3D")
	EditorInterface.get_resource_filesystem().update_file(path)
	EditorInterface.open_scene_from_path(path)
	var scene: Node
	var stable_frames := 0
	for attempt in 240:
		await _frames(1)
		scene = EditorInterface.get_edited_scene_root()
		if scene != null and scene.is_inside_tree() and scene.scene_file_path == path:
			stable_frames += 1
			if stable_frames >= 18: break
		else:
			stable_frames = 0
	if not _check(scene != null and scene.scene_file_path == path, "Fixture scene did not open"): return
	tool._toggle()
	var dock: ToolDock = tool._tool_dock
	await _frames(3)
	if not _check(dock.is_visible_in_tree() and tool._bottom.is_visible_in_tree(), "Workspace did not open"): return
	if not _check(dock.get_viewport_rect().size == Vector2(FULL_HD), "Editor is not rendering at 1920×1080"): return
	if not _check(scene.is_inside_tree() and tool._scene == scene, "Fixture is no longer the active edited scene: %s / %s" % [scene, tool._scene]): return
	var spawn := scene.get_node("Map/Regions/Spawn") as Node3D
	var center: Vector2 = tool._site.coords(spawn.global_position)
	var camera := Camera3D.new()
	EditorInterface.get_editor_viewport_3d(0).add_child(camera)
	camera.look_at_from_position(spawn.global_position + Vector3(16, 18, 23), spawn.global_position)
	camera.make_current()
	if not _check_lot_excavation(tool, center): return
	if not await _check_free_lot(tool, scene, camera, center): return
	if not await _check_lot_editing(tool, scene, camera, center): return
	if OS.get_environment("EMBER_CONSTRUCTION_LOTS_ONLY") == "1":
		print("CONSTRUCTION_LOTS PASS FullHD, two corners, boundary, entrance, fence, house, undo/redo, discard, reopen")
		get_tree().quit()
		return
	tool._set_tool("road")
	tool._build_road(PackedVector2Array([center - Vector2(19, 0), center + Vector2(19, 0)]))
	var road_id: String = tool._selected
	if not _check(not tool._selected_road().is_empty(), "Road creation failed. " + tool._status.text): return
	tool._set_tool("road_points")
	tool._select_road_path_point(0)
	await _frames(3)
	if not _check(not road_id.is_empty() and dock.variants.get_child_count() > 0 and tool._cards.find_child("PathPointWidth", true, false) != null,
		"Road surface and point width must be available in separate sections. " + tool._status.text): return
	dock._tabs.current_tab = ToolDock.VARIANTS
	await _frames(2)
	await _capture("road-variants")

	tool._set_tool("lot")
	tool._choose(1)
	tool._click(center + Vector2(0, 8))
	var lot_id: String = tool._selected
	if not _check(lot_id != road_id and not lot_id.is_empty(), "Lot creation failed. " + tool._status.text): return
	tool._set_mode(1)
	tool._set_tool("house")
	var house_width := tool._cards.find_child("NewHouseWidthM", true, false) as SpinBox
	if not _check(house_width != null, "New body does not open with size fields"): return
	house_width.value = 6.0
	var house_depth := tool._cards.find_child("NewHouseDepthM", true, false) as SpinBox
	house_depth.value = 4.5
	var plan: Resource = tool._site.read_plan()
	var lot: Dictionary = plan.regions[plan.index_of(lot_id)]
	var plot_center: Vector2 = Site.Math.plot_frame(lot) * Site.Math.plot_rect(lot).get_center()
	tool._hover_new_house(plot_center)
	if not _check(tool._new_house_outline.get("fits", false), "Body footprint preview is missing"): return
	var footprint: PackedVector2Array = tool._new_house_outline.outline
	house_depth.value = Site.HOUSE_MAX_SIZE
	if not _check(not tool._new_house_outline.fits, "An oversized body is shown as fitting"): return
	house_depth.value = 4.5
	house_width.value = 6.5
	if not _check(tool._new_house_outline.fits and tool._new_house_outline.outline != footprint,
		"Changing width did not update the footprint"): return
	await _capture("exterior-body")
	tool._click(plot_center)
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(house != null, "House creation failed. " + tool._status.text): return
	await _frames(3)
	if not _check(dock.actions.visible and dock.actions.get_popup().item_count >= 2 and dock._tabs.current_tab == ToolDock.PARAMETERS,
		"Selected house should expose command menu and shape parameters"): return
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	if not await _check_corner(tool, camera, history, lot_id): return
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var wall: Node3D
	for child in house.get_children():
		if child is Node3D and Plot.placed_opening_kind(child) == Plot.WALL_SOLID and Plot.wall_end(child) >= 2.5:
			wall = child
			break
	if not _check(wall != null, "No solid facade wall for fixture"): return
	var wall_path := scene.get_path_to(wall)
	var hit := {"wall": wall, "side": 1.0, "local": Vector3(Plot.wall_end(wall) * 0.5, 1.5, 0.0), "opening": false}
	var look := wall.to_global(hit.local)
	var offset := wall.global_basis * Vector3(5, 5, 9)
	camera.look_at_from_position(look + offset, look)
	tool._set_tool("door")
	var doors := await _wait_for_previews(tool, "facade-detail:door:", 2)
	if not _check(doors.size() == 2 and doors[0].get_image().get_data() != doors[1].get_image().get_data(),
		"Door choices did not show distinct rendered materials"): return
	var library: Array = tool._library_parts.get("door", [])
	for entry: Dictionary in library:
		var key := "asset:" + str(entry.previewPath)
		var deadline := Time.get_ticks_msec() + 12000
		while tool._card_waiting.has(key) and Time.get_ticks_msec() < deadline:
			await _frames(1)
		if not _check(tool._card_images.has(key), "Missing door preview from Assets: " + str(entry.title)): return
	await _capture("door-variants")
	tool._set_tool("window")
	var windows := await _wait_for_previews(tool, "facade-detail:window:", 3)
	if not _check(dock._tabs.current_tab == ToolDock.VARIANTS, "A window without a target should show variants"): return
	if not _check(windows.size() == 3, "Window gallery did not render all three built-in shapes"): return
	var arch: Button
	for child in dock.variants.get_children():
		if child is Button and child.text == "Арочное":
			arch = child
			break
	if not _check(arch != null and arch.icon == windows[1] and arch.size.y >= ToolDock.PREVIEW_HEIGHT,
		"Arched window does not show its preview in the gallery"): return
	arch.button_pressed = true
	arch.pressed.emit()
	await _frames(2)
	if not _check(arch.button_pressed and tool._opening_card == 1,
		"The arched card did not select the opening variant"): return
	await _capture("window-variants")
	tool._select_facade(hit)
	await _frames(3)
	var width := tool._window_controls.find_child("width", true, false) as SpinBox
	var sections := tool._window_controls.find_child("ParameterSections", true, false) as HFlowContainer
	if not _check(width != null and width.is_visible_in_tree() and dock.caption.text.begins_with("Новое окно")
		and tool._facade_apply.is_visible_in_tree() and sections != null and sections.get_child_count() == 3,
		"Selected wall did not open the dimensions and three sections: %s / %s / %s" % [dock.caption.text, dock._tabs.current_tab, tool._status.text]): return
	for button: Button in sections.get_children():
		if not _check(sections.get_global_rect().encloses(button.get_global_rect()), "A section button is clipped"): return
	var desired_width := width.value + 0.125
	width.value = desired_width
	dock._tabs.current_tab = ToolDock.VARIANTS
	dock._tabs.current_tab = ToolDock.PARAMETERS
	if not _check(is_equal_approx(width.value, desired_width), "Changing tabs lost the draft"): return
	await _capture("window-parameters")
	_resize(Vector2i(1280, 750))
	await _frames(4)
	var editor := EditorInterface.get_base_control()
	var action_bounds: Rect2 = tool._facade_apply.get_global_rect()
	var viewport_size := EditorInterface.get_editor_viewport_3d(0).size
	if not _check(editor.get_viewport_rect().encloses(action_bounds) and viewport_size.x >= 320
		and editor.get_viewport_rect().encloses(dock.content.get_global_rect()) and width.is_visible_in_tree(),
		"Narrow editor clipped the settings or confirmation: %s / %s" % [dock.content.get_global_rect(), viewport_size]): return
	tool._compact_toggle.button_pressed = false
	if not _check(tool._left_navigation.is_visible_in_tree(), "The compact switch did not return to tools"): return
	tool._compact_toggle.button_pressed = true
	await _frames(2)
	if not _check(width.is_visible_in_tree() and is_equal_approx(width.value, desired_width), "The compact switch lost the draft"): return
	await _capture("window-parameters-narrow")
	_resize(FULL_HD)
	await _frames(4)
	if not _check(dock.is_visible_in_tree() and width.is_visible_in_tree(), "Expanding did not restore the right dock"): return
	tool._facade_apply.pressed.emit()
	await _frames(2)
	var installed := scene.get_node_or_null(wall_path) as Node3D
	if not _check(installed != null and Plot.placed_opening_kind(installed) == Plot.WALL_WINDOW
		and int(Plot.placed_opening_options(installed, 1.0).top_shape) == Plot.TOP_ARCH,
		"Confirmation did not install the window. " + tool._status.text): return
	history.undo()
	if not _check(Plot.placed_opening_kind(scene.get_node(wall_path)) == Plot.WALL_SOLID, "Undo did not restore the wall"): return
	history.redo()
	installed = scene.get_node(wall_path)
	if not _check(is_equal_approx(float(Plot.placed_opening_options(installed, 1.0).width), desired_width), "Redo lost the authored width"): return
	var saved := PackedScene.new()
	var saved_path := "user://construction_workspace_%d.tscn" % OS.get_process_id()
	if not _check(saved.pack(scene) == OK and ResourceSaver.save(saved, saved_path) == OK, "Fixture did not save"): return
	var reopened: Node = ResourceLoader.load(saved_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var saved_opening := Plot.placed_opening_options(reopened.get_node(wall_path), 1.0)
	reopened.free()
	if not _check(is_equal_approx(float(saved_opening.width), desired_width), "Reopening lost the authored width"): return
	hit.wall = installed
	hit.opening = true
	tool._select_facade(hit)
	await _frames(2)
	if not _check(dock.caption.text.begins_with("Выбранное окно"), "Existing window not identified"): return
	tool._cancel_facade_placement()
	await _frames(2)
	if not _check(not tool._facade_apply.is_visible_in_tree(), "Discard left a confirmation for a cleared draft"): return
	if not await _check_roof(tool, dock, history, lot_id, camera): return
	if not await _check_opening_pair(tool, scene, camera, history, wall_path): return
	if not await _check_upper_floor_workspace(tool, scene, camera, history, lot_id): return
	if not await _check_interior(tool, scene, camera, center + Vector2(0, -8)): return
	if not await _check_floor_first_house(tool, scene, camera, history, center + Vector2(11, 8)): return
	if not await _check_third_storey(tool, scene, camera, history): return
	if not await _check_double_height_hall(tool, scene, camera, history): return
	tool.close()
	if not _check(not dock.is_inside_tree() and not tool._bottom.is_visible_in_tree(), "Closing construction left its controls visible"): return
	tool._toggle()
	await _frames(3)
	if not _check(dock.is_visible_in_tree(), "Construction dock did not reopen"): return
	tool.close()
	print("CONSTRUCTION_WORKSPACE PASS ", Image.load_from_file(_evidence.path_join("window-parameters.png")).get_size(),
		" / ", Image.load_from_file(_evidence.path_join("window-parameters-narrow.png")).get_size())
	get_tree().quit()


func _check_corner(tool: Node, camera: Camera3D, history: UndoRedo, lot_id: String) -> bool:
	var edit := tool._cards.find_child("EditHouseContour", true, false) as Button
	if not _check(edit != null and edit.is_visible_in_tree(), "No contour action in the body parameters"): return false
	edit.pressed.emit()
	tool._choose(1)
	var layout: Dictionary = tool._contour_layout()
	var points: PackedVector2Array = layout.points
	var vertex := 0
	var away := points[1].direction_to(points[vertex])
	var target := (points[vertex] + away * 0.25).snapped(Vector2.ONE * 0.25)
	var corner: Vector3 = tool._contour_world(layout, points[vertex])
	camera.look_at_from_position(corner + Vector3(5, 10, 8), corner)
	await _frames(3)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = camera.unproject_position(corner)
	press.pressed = true
	tool.forward_input(camera, press)
	if not _check(tool._contour_vertex == vertex, "Contour corner did not pick in the scene"): return false
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	tool.forward_input(camera, cancel)
	if not _check(tool._contour_vertex == -1 and tool._contour_layout().points == points, "Cancel changed the contour"): return false
	tool.forward_input(camera, press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = camera.unproject_position(tool._contour_world(layout, target))
	tool.forward_input(camera, release)
	if not _check(tool._contour_layout().points.has(target) and tool._contour_layout().points != points,
		"Releasing the contour corner did not change the body. " + tool._status.text): return false
	await _capture("exterior-contour")
	history.undo()
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	return _check(house.get_meta(Site.STYLES)[Site.CONTOUR].points == points, "Undo did not restore the original corner")


func _check_roof(tool: Node, dock: ToolDock, history: UndoRedo, lot_id: String, camera: Camera3D) -> bool:
	if not _check(_press_menu(tool, "Крыша") and _press_menu(tool, "Форма и размеры"), "Roof shape is missing from its menu"): return false
	await _frames(3)
	var flat := dock.variants.find_child("ContourRoofShape0", true, false) as Button
	var gable := dock.variants.find_child("ContourRoofShape1", true, false) as Button
	if not _check(flat != null and gable != null and dock._tabs.current_tab == ToolDock.VARIANTS,
		"Roof shape gallery did not open"): return false
	var deadline := Time.get_ticks_msec() + 12000
	while (flat.icon == null or gable.icon == null) and Time.get_ticks_msec() < deadline: await _frames(1)
	if not _check(flat.icon != null and gable.icon != null and flat.icon != gable.icon, "Roof thumbnails are missing"): return false
	var choice := flat if not flat.button_pressed else gable
	var form := Plot.ContourRoof.FLAT if choice == flat else Plot.ContourRoof.GABLE
	choice.pressed.emit()
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(int(house.get_meta(Site.STYLES)[Site.CONTOUR_ROOF].form) == form, "Roof choice did not change the roof"): return false
	var styles: Dictionary = house.get_meta(Site.STYLES)
	var contour: Dictionary = styles[Site.CONTOUR]
	var center: Vector2 = contour.frame * Site.rectangular_contour_bounds(contour.points).get_center() + tool._site.origin
	var floor_node := house.get_node("PlotFloor") as Node3D
	var focus := Vector3(center.x, floor_node.global_position.y + Plot.storey_height(styles, 0) * 0.7, center.y)
	camera.look_at_from_position(focus + Vector3(5, 6, 8), focus)
	await _capture("exterior-roof")
	history.undo()
	history.redo()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(int(house.get_meta(Site.STYLES)[Site.CONTOUR_ROOF].form) == form, "Redo did not restore the roof form"): return false
	dock._tabs.current_tab = ToolDock.PARAMETERS
	await _frames(2)
	var edit := tool._cards.find_child("EditRoofOutline", true, false) as Button
	if not _check(edit != null and edit.is_visible_in_tree(), "Roof outline action is missing"): return false
	edit.pressed.emit()
	return _check(tool._contour_layout().storey == 2 and tool._cards.find_child("ContourOperation", true, false) != null,
		"Roof outline has no point operations")


func _check_opening_pair(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo, original_path: NodePath) -> bool:
	var wall := scene.get_node(original_path) as Node3D
	var existing := Plot.placed_opening_options(wall, 1.0)
	var original := wall.global_transform
	var span := Plot.wall_end(wall)
	var cut := floorf((float(existing.center) - Plot.opening_horizontal_margin(existing) - 0.1) / 0.25) * 0.25
	var face := Plot.wall_depth(wall) * 0.5
	var focus := original * Vector3(span * 0.5, 1.25, face)
	camera.look_at_from_position(focus + original.basis * Vector3(1, 3, 8), focus)
	if not _check(_press_menu(tool, "Окна и двери") and _press_menu(tool, "Окна"), "Window tool missing from its menu"): return false
	var default_window := tool._variant_cards.get_children().filter(
		func(card: Node) -> bool: return card is Button and card.text == "Прямоугольное").front() as Button
	if not _check(default_window != null and default_window.button_pressed,
		"The gallery does not show the shape of the new window"): return false
	var actions: PopupMenu = tool._tool_dock.actions.get_popup()
	if not _check(actions.item_count == 1 and actions.get_item_text(0) == "Разделить стену для проёмов", "Wall split command unavailable"): return false
	actions.id_pressed.emit(actions.get_item_id(0))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = camera.unproject_position(original * Vector3(cut, 1.25, face))
	tool.forward_input(camera, click)
	if not _check(not tool._splitting_wall, "Facade split did not commit. " + tool._status.text): return false
	history.undo()
	if not _check(is_equal_approx(Plot.wall_end(scene.get_node(original_path)), span), "Undo did not restore the unsplit wall"): return false
	history.redo()
	click.position = camera.unproject_position(original * Vector3(cut * 0.5, 1.4, face))
	tool.forward_input(camera, click)
	var selected: Node3D = tool._facade_selection.get("wall")
	if not _check(selected != null and Plot.placed_opening_kind(selected) == Plot.WALL_SOLID
		and is_zero_approx((original.affine_inverse() * selected.global_position).z),
		"Click did not select a free section of the original wall. " + tool._status.text): return false
	var added_path := scene.get_path_to(selected)
	tool._facade_apply.pressed.emit()
	if not _check(Plot.placed_opening_kind(scene.get_node(added_path)) == Plot.WALL_WINDOW,
		"Second window did not install. " + tool._status.text): return false
	history.undo()
	if not _check(Plot.placed_opening_kind(scene.get_node(added_path)) == Plot.WALL_SOLID, "Undo did not remove the second window"): return false
	history.redo()
	var glass_y := float(existing.bottom) + float(existing.height) * 0.4
	click.position = camera.unproject_position(original * Vector3(existing.center, glass_y, 0.0))
	tool.forward_input(camera, click)
	var kept: Node3D = tool._facade_selection.get("wall")
	if not _check(kept != null and scene.get_path_to(kept) != added_path
		and Plot.placed_opening_kind(kept) == Plot.WALL_WINDOW
		and int(Plot.placed_opening_options(kept, 1.0).top_shape) == Plot.TOP_ARCH,
		"The split did not keep the first window. " + tool._status.text): return false
	var kept_path := scene.get_path_to(kept)
	tool._set_tool("window")
	await _capture("exterior-two-windows")
	var saved := PackedScene.new()
	var path := "user://construction_opening_pair_%d.tscn" % OS.get_process_id()
	if not _check(saved.pack(scene) == OK and ResourceSaver.save(saved, path) == OK, "Two-window facade did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var valid := Plot.placed_opening_kind(reopened.get_node(added_path)) == Plot.WALL_WINDOW \
		and Plot.placed_opening_kind(reopened.get_node(kept_path)) == Plot.WALL_WINDOW
	reopened.free()
	return _check(valid, "Reopen did not restore both windows")


func _check_upper_floor_workspace(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo, lot_id: String) -> bool:
	tool._set_tool("contour")
	tool._set_tool("house_levels")
	var create := tool._cards.find_child("CreateLinkedUpperFloor", true, false) as Button
	if not _check(create != null, "Linked floor creation is unavailable"): return false
	create.pressed.emit()
	var layout: Dictionary = tool._contour_layout()
	var bounds := Site.rectangular_contour_bounds(layout.points)
	if not _check(Site.has_upper_floor(layout.saved) and bounds.has_area()
			and not layout.saved[Site.CONTOUR].has(Site.UPPER_FLOOR), "Creating a linked floor froze its outline"): return false
	var source := tool._cards.find_child("UpperFloorSource", true, false) as OptionButton
	source.item_selected.emit(1)
	if not _check(tool._contour_layout().saved[Site.CONTOUR].has(Site.UPPER_FLOOR), "Own floor contour was not recorded"): return false
	history.undo()
	if not _check(not tool._contour_layout().saved[Site.CONTOUR].has(Site.UPPER_FLOOR), "Undo did not restore the linked floor"): return false
	var upper := Site.Math.rectangle_points(Rect2(bounds.position + Vector2(1.5, 0), bounds.size - Vector2(1.5, 0)))
	var part := tool._cards.find_child("UpperStoreyPart", true, false) as OptionButton
	part.item_selected.emit(1)
	tool._apply_contour(tool._contour_layout(), upper)
	if not _check(tool._contour_layout().editing, "Upper walls were not installed. " + tool._status.text): return false
	tool._set_upper_floor_mode(true)
	var view := tool._cards.find_child("UpperFloorView", true, false) as OptionButton
	view.item_selected.emit(1)
	layout = tool._contour_layout()
	var house: Node3D = layout.piece
	var deck := house.get_node("PlotFloor2") as StaticBody3D
	var wood: Dictionary = Site.upper_floor_materials().front()
	var stone: Dictionary = Site.upper_floor_materials().back()
	var accent: Dictionary = Site.upper_floor_materials()[2]
	var focus: Vector3 = tool._contour_world(layout, bounds.get_center())
	camera.look_at_from_position(focus + Vector3(3, 10, 6), focus)
	await _frames(3)
	_floor_click(tool, camera, layout, bounds.get_center())
	if not _check(tool._upper_floor_cover_zone == "interior" and _press_floor_material(tool, wood.title),
		"Interior floor selection or material failed"): return false
	_floor_click(tool, camera, layout, Vector2(bounds.position.x + 0.5, bounds.get_center().y))
	if not _check(tool._upper_floor_cover_zone == "terrace" and _press_floor_material(tool, stone.title),
		"Terrace selection or material failed"): return false
	var finish: Dictionary = house.get_meta(Site.STYLES)[Site.CONTOUR][Site.UPPER_FLOOR_FINISH]
	if not _check(finish.interior == wood.texture and finish.terrace == stone.texture and deck == house.get_node("PlotFloor2"),
		"Painting changed the slab owner or lost one of the coatings"): return false
	var actions: PopupMenu = tool._tool_dock.actions.get_popup()
	if not _check(actions.item_count > 0 and actions.get_item_text(0) == "Обвести участок",
		"Area drawing is unavailable next to the gallery"): return false
	actions.id_pressed.emit(actions.get_item_id(0))
	var anchor := (bounds.get_center() - Vector2(0.5, 0.5)).snapped(Vector2.ONE * 0.25)
	var patch := Site.Math.rectangle_points(Rect2(anchor, Vector2(1.0, 1.0)))
	_floor_click(tool, camera, layout, patch[0])
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	tool.forward_input(camera, key)
	if not _check(not tool._upper_floor_patch_drawing and not finish.has("points"), "Discard left a floor patch draft"): return false
	actions.id_pressed.emit(actions.get_item_id(0))
	for point in patch: _floor_click(tool, camera, layout, point)
	key.keycode = KEY_ENTER
	tool.forward_input(camera, key)
	if not _check(tool._upper_floor_cover_zone == "custom" and _press_floor_material(tool, accent.title),
		"Custom floor area did not accept a coating. " + tool._status.text): return false
	history.undo()
	finish = house.get_meta(Site.STYLES)[Site.CONTOUR][Site.UPPER_FLOOR_FINISH]
	if not _check(not finish.has("custom") and finish.points == patch, "Undo removed the patch instead of its material"): return false
	history.redo()
	finish = house.get_meta(Site.STYLES)[Site.CONTOUR][Site.UPPER_FLOOR_FINISH]
	var surface := deck.get_node("Surface") as MeshInstance3D
	if not _check(finish.custom == accent.texture and surface.mesh.get_surface_count() == 4,
		"Three coats and the slab sides must have distinct surfaces"): return false
	tool._set_contour_storey(0)
	var lower: Dictionary = tool._contour_layout()
	var widened: PackedVector2Array = lower.points.duplicate()
	for i in widened.size():
		if is_equal_approx(widened[i].x, bounds.position.x): widened[i].x -= 0.25
	tool._apply_contour(lower, widened)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var revised: Dictionary = house.get_meta(Site.STYLES)
	if not _check(Site.upper_floor_outline(revised) == widened and revised[Site.CONTOUR][Site.UPPER_FLOOR_FINISH] == finish,
		"The linked deck or its coatings did not survive a lower wall edit. " + tool._status.text): return false
	tool._set_contour_storey(1)
	view = tool._cards.find_child("UpperFloorView", true, false)
	view.item_selected.emit(1)
	await _frames(2)
	await _capture("exterior-floor-coverings")
	var saved := PackedScene.new()
	var path := "user://construction_floor_%d.tscn" % OS.get_process_id()
	if not _check(saved.pack(scene) == OK and ResourceSaver.save(saved, path) == OK, "Floor scene did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored: Node3D = reopened.get_node(scene.get_path_to(house))
	var stored_styles: Dictionary = stored.get_meta(Site.STYLES)
	var stored_floor := stored.get_node("PlotFloor2/Surface") as MeshInstance3D
	var coat_y := (stored.get_node("PlotFloor") as Node3D).position.y + Plot.storey_height(stored_styles, 0)
	var collision := stored.get_node("PlotFloor2/SurfaceShape") as CollisionShape3D
	var shape := collision.shape as ConcavePolygonShape3D
	var high := -INF
	for point in shape.get_faces(): high = maxf(high, point.y)
	var faces := stored_floor.mesh.get_faces()
	var top_area := 0.0
	for i in range(0, faces.size(), 3):
		if is_equal_approx(faces[i].y, high) and is_equal_approx(faces[i + 1].y, high) and is_equal_approx(faces[i + 2].y, high):
			top_area += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() * 0.5
	var footprint_area := Site.rectangular_contour_bounds(widened).get_area()
	var valid: bool = stored_styles[Site.CONTOUR][Site.UPPER_FLOOR_FINISH] == finish \
		and Site.upper_floor_outline(stored_styles) == widened and stored_floor.mesh.get_surface_count() == 4 \
		and is_equal_approx(high, coat_y + Site.FLOOR_FINISH_THICKNESS) \
		and is_equal_approx(stored_floor.get_aabb().end.y, high) and (stored.get_node("PlotRoof") as Node3D).visible \
		and absf(top_area - footprint_area) < 0.003
	reopened.free()
	return _check(valid, "Reopen lost the floor finish, shape, or original roof visibility")


func _check_free_lot(tool: Node, scene: Node, camera: Camera3D, center: Vector2) -> bool:
	tool._set_tool("select")
	var lots := tool._tools.find_child("LotsTool", true, false) as Button
	if not _check(lots != null, "Missing unified Lots tool"): return false
	lots.pressed.emit()
	var placement := tool._cards.find_child("LotPlacement", true, false) as OptionButton
	placement.item_selected.emit(1)
	var first := center.snapped(Vector2.ONE) + Vector2(-8, 4)
	var last := first + Vector2(7, 5)
	var plan: Resource = tool._site.read_plan()
	_lot_mouse(tool, camera, first, true)
	_lot_mouse(tool, camera, first, false)
	if not _check(tool._site.read_plan().regions == plan.regions,
		"Free grid placement created a preset on the first corner click"): return false
	_lot_motion(tool, camera, last)
	if not _check(tool._lot_corner == first and tool._pointer == last and tool._lot_corner_error.is_empty(),
		"The free lot preview does not follow the two corners. " + tool._status.text): return false
	await _capture("lot-by-corners")
	_lot_mouse(tool, camera, last, true)
	_lot_mouse(tool, camera, last, false)
	var saved: Resource = tool._site.read_plan()
	if not _check(saved.regions.size() == plan.regions.size() + 1
			and saved.regions.back().get("bounds") == Rect2i(Vector2i(first), Vector2i(7, 5)),
		"Two corners did not set the free lot size. " + tool._status.text): return false
	var pack := PackedScene.new()
	var path := "user://construction_lot_corners_%d.tscn" % OS.get_process_id()
	if not _check(pack.pack(scene) == OK and ResourceSaver.save(pack, path) == OK, "Free lot scene did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var region: Dictionary = Site.Plan.read(reopened.get_node("Map")).regions.back()
	reopened.free()
	if not _check(region == saved.regions.back(), "Free lot geometry changed after reopening"): return false
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	history.undo()
	if not _check(tool._site.read_plan().regions == plan.regions, "Undo did not remove the free lot"): return false
	history.redo()
	if not _check(tool._site.read_plan().regions == saved.regions, "Redo did not restore the free lot"): return false
	var outside := first + Vector2(-2, 1)
	var overlap := last + Vector2(-2, 1)
	_lot_mouse(tool, camera, outside, true)
	_lot_motion(tool, camera, overlap)
	if not _check(not tool._lot_corner_error.is_empty(), "Overlapping free lot is shown as valid"): return false
	_lot_mouse(tool, camera, overlap, false)
	if not _check(tool._site.read_plan().regions == saved.regions, "An overlapping free lot was committed"): return false
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	tool.forward_input(camera, cancel)
	if not _check(not tool._lot_corner.is_finite() and tool._site.read_plan().regions == saved.regions,
		"Esc did not discard the free lot draft"): return false
	var turn := tool._cards.find_child("LotTurn", true, false) as OptionButton
	turn.item_selected.emit(1)
	var drag_start := center.snapped(Vector2.ONE) + Vector2(10, 13)
	var drag_end := drag_start - Vector2(6, 8)
	_lot_mouse(tool, camera, drag_start, true)
	_lot_motion(tool, camera, drag_end)
	if not _check(tool._site.read_plan().regions == saved.regions, "Dragging committed a lot before release"): return false
	_lot_mouse(tool, camera, drag_end, false)
	var dragged: Dictionary = tool._site.read_plan().regions.back()
	if not _check(dragged.get("bounds") == Rect2i(Vector2i(drag_end), Vector2i(6, 8))
			and dragged.get("plot_size_m") == Vector2i(8, 6),
		"Dragging the rotated lot did not keep the selected bounds. " + tool._status.text): return false
	history.undo()
	history.undo()
	placement = tool._cards.find_child("LotPlacement", true, false) as OptionButton
	placement.item_selected.emit(0)
	tool._set_tool("select")
	return true


func _check_lot_editing(tool: Node, scene: Node, camera: Camera3D, center: Vector2) -> bool:
	tool._set_tool("lot")
	var placement := tool._cards.find_child("LotPlacement", true, false) as OptionButton
	placement.item_selected.emit(1)
	var turn := tool._cards.find_child("LotTurn", true, false) as OptionButton
	turn.item_selected.emit(0)
	var start := center.snapped(Vector2.ONE) + Vector2(-10, 3)
	var finish := start + Vector2(9, 8)
	_lot_mouse(tool, camera, start, true)
	_lot_mouse(tool, camera, finish, false)
	var id: String = tool._selected
	var plan: Resource = tool._site.read_plan()
	var index: int = plan.index_of(id)
	if not _check(index >= 0, "Missing free lot for editing"): return false
	var original: Dictionary = plan.regions[index]
	_lot_mouse(tool, camera, start + Vector2(4, 4), true)
	if not _check(tool._lot_edit.get("id", "") == id, "Clicking the lot did not select it for editing"): return false
	_lot_edit_mode(tool, 1)
	_lot_mouse(tool, camera, start + Vector2(4, 8), true)
	if not _check(tool._lot_edit.get("plot_outline_m", PackedVector2Array()).size() == 5,
		"Clicking an edge did not add a vertex. " + tool._status.text): return false
	_lot_edit_mode(tool, 0)
	_lot_mouse(tool, camera, start + Vector2(4, 8), true, 0.12)
	if not _check(tool._lot_edit_drag.get("handle", -1) == 3,
		"Clicking the added vertex did not select it. Handles %s, clicked %s, drag %s" % [
			tool._lot_handles(), start + Vector2(4, 8), tool._lot_edit_drag]): return false
	_lot_motion(tool, camera, start + Vector2(4, 6))
	_lot_mouse(tool, camera, start + Vector2(4, 6), false, 0.12)
	var outline: PackedVector2Array = tool._lot_edit.plot_outline_m
	if not _check(outline[3].is_equal_approx(Vector2(4, 6)) and tool._site.read_plan().regions[index] == original,
		"Dragging a vertex did not create an uncommitted concave outline. Points %s, unchanged %s. %s" % [
			outline, tool._site.read_plan().regions[index] == original, tool._status.text]): return false
	_lot_edit_mode(tool, 4)
	_lot_mouse(tool, camera, start + Vector2(9, 4), true)
	if not _check(tool._lot_edit.get("entrance_edge", -1) == 1, "A free gate did not follow the selected side"): return false
	_lot_edit_mode(tool, 3)
	var pivot := start + Vector2(4.5, 4)
	var arm := Vector2(tool._lot_handles()[0]) - pivot
	_lot_mouse(tool, camera, pivot + arm, true, 0.12)
	_lot_mouse(tool, camera, pivot + arm.rotated(deg_to_rad(27.0)), false, 0.12)
	var frame := Site.Math.plot_frame(tool._lot_edit)
	if not _check(is_equal_approx(rad_to_deg(frame.get_rotation()), 27.0)
			and tool._lot_edit.plot_outline_m == outline and (frame * Vector2(4.5, 4)).is_equal_approx(pivot),
		"Dragging the rotation handle did not keep 27 degrees, its shape or its pivot. Frame %s, outline %s. %s" % [
			frame, tool._lot_edit.plot_outline_m, tool._status.text]): return false
	_lot_edit_mode(tool, 2)
	var delta := frame.basis_xform(Vector2(1, 1))
	_lot_mouse(tool, camera, pivot, true, 0.12)
	_lot_mouse(tool, camera, pivot + delta, false, 0.12)
	var draft: Dictionary = tool._lot_edit.duplicate(true)
	if not _check((Site.Math.plot_frame(draft) * Vector2(4.5, 4)).is_equal_approx(pivot + delta)
			and tool._lot_edit_error.is_empty(), "Moving the plot did not snap to its rotated grid. " + tool._status.text): return false
	await _capture("lot-edited-local-grid")
	_lot_mouse(tool, camera, pivot + delta, true, 0.12)
	_lot_motion(tool, camera, pivot + delta * 2.0)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	tool.forward_input(camera, cancel)
	if not _check(tool._lot_edit == draft and tool._site.read_plan().regions[index] == original,
		"Esc did not discard the in-progress drag"): return false
	var fence_tab := tool._cards.find_child("LotFence", true, false) as Button
	fence_tab.pressed.emit()
	if not _check(tool._tool == "lot" and tool._lot_edit == draft and tool._site.read_plan().regions[index] == original,
		"Opening the fence panel discarded or applied a pending boundary edit"): return false
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	tool.forward_input(camera, enter)
	plan = tool._site.read_plan()
	var saved: Dictionary = plan.regions[plan.index_of(id)]
	if not _check(saved == draft, "Applying the plot did not store its contour, pose and gate. " + tool._status.text): return false
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	history.undo()
	if not _check(tool._site.read_plan().regions[index] == original, "Undo lost the original rectangle"): return false
	history.redo()
	if not _check(tool._site.read_plan().regions[index] == saved, "Redo lost the free shape"): return false
	var fence: Dictionary = tool._site.make_lot_fence(saved, {})
	if not _check(fence.has("node"), "The shaped fence could not rebuild with the relocated gate. " + str(fence)): return false
	fence.node.free()
	var floor_button := tool._cards.find_child("LotHouse", true, false) as Button
	if not _check(floor_button != null and floor_button.text == "Разметить пол", "Missing floor shortcut on empty lot"): return false
	floor_button.pressed.emit()
	var layout: Dictionary = tool._contour_layout()
	if not _check(layout.grid == Site.Math.plot_frame(saved), "The floor did not receive the lot's rotated grid"): return false
	var clipped := Site.Math.rectangle_points(Rect2(2, 2, 5, 5))
	tool._apply_contour(layout, clipped)
	if not _check(tool._site.find_piece(Site.HOUSE, id) == null, "The floor filled the notch outside the free plot"): return false
	var floor := Site.Math.rectangle_points(Rect2(2, 1, 5, 4))
	tool._choose(1)
	for at in floor: _floor_click(tool, camera, layout, at)
	tool.forward_input(camera, enter)
	var house: Node3D = tool._site.find_piece(Site.HOUSE, id)
	if not _check(house != null and house.get_meta(Site.STYLES)[Site.CONTOUR].frame == saved.plot_frame,
		"The authored floor lost its angle on commit. " + tool._status.text): return false
	var pack := PackedScene.new()
	var path := "user://construction_lot_edit_%d.tscn" % OS.get_process_id()
	if not _check(pack.pack(scene) == OK and ResourceSaver.save(pack, path) == OK, "The edited lot did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var roundtrip: Resource = Site.Plan.read(reopened.get_node("Map"))
	var stored: Dictionary = roundtrip.regions[roundtrip.index_of(id)]
	var stored_house := reopened.get_node(scene.get_path_to(house)) as Node3D
	var reloaded: bool = stored.bounds == saved.bounds and stored.plot_outline_m == saved.plot_outline_m \
		and stored.plot_size_m == saved.plot_size_m and stored.entrance_edge == saved.entrance_edge \
		and is_equal_approx(stored.entrance_fraction, saved.entrance_fraction) \
		and stored.plot_frame.is_equal_approx(saved.plot_frame) and roundtrip.validation_errors().is_empty() \
		and stored_house.get_meta(Site.STYLES)[Site.CONTOUR].frame.is_equal_approx(stored.plot_frame)
	reopened.free()
	if not _check(reloaded, "Reopening changed the free lot"): return false
	if not await _check_occupied_lot_movement(tool, scene, camera, history, saved): return false
	history.undo()
	history.undo()
	history.undo()
	tool._set_mode(0)
	tool._set_tool("lot")
	placement = tool._cards.find_child("LotPlacement", true, false) as OptionButton
	placement.item_selected.emit(0)
	tool._set_tool("select")
	return true


func _check_occupied_lot_movement(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo, lot: Dictionary) -> bool:
	var id: String = lot.id
	var frame := Site.Math.plot_frame(lot)
	var raise_walls := tool._cards.find_child("RaiseHouseWalls", true, false) as Button
	raise_walls.pressed.emit()
	var house: Node3D = tool._site.find_piece(Site.HOUSE, id)
	var outline := Rooms.outline(Rooms.read(house)[0])
	_knife_click(tool, camera, outline[0])
	_knife_click(tool, camera, outline[2])
	if not _check(Rooms.read(house).size() == 2, "Built lot is missing its split rooms. " + tool._status.text): return false
	tool._set_tool("door")
	for wall in house.get_children():
		if not wall.has_node("Wall") or Plot.wall_end(wall) < 3.0: continue
		var opening := Plot.opening_defaults(Plot.WALL_DOOR)
		opening.center = Plot.wall_end(wall) * 0.5
		if not str(tool._entrance_direction_error(house, tool._site.door_frame(house, wall, opening))).is_empty(): continue
		tool._select_facade({"wall": wall, "side": 1.0, "local": Vector3(opening.center, 1.0, 0.0), "opening": false})
		tool._confirm_facade_placement()
		if tool._site.entrance_wall(house) != null: break
	var door: Node3D = tool._site.entrance_wall(house)
	if not _check(door != null and house.has_node("Подход"), "Built lot is missing its door or approach. " + tool._status.text): return false
	tool._set_tool("roof")
	var add_roof := tool._cards.find_child("AddHouseRoof", true, false) as Button
	add_roof.pressed.emit()
	house = tool._site.find_piece(Site.HOUSE, id)
	door = tool._site.entrance_wall(house)
	tool._set_mode(0)
	tool._set_tool("lot")
	tool._click(frame * Vector2(4, 4))
	var fence_tab := tool._cards.find_child("LotFence", true, false) as Button
	fence_tab.pressed.emit()
	var gate_style := tool._cards.find_child("LotGateStyle", true, false) as OptionButton
	gate_style.select(1)
	gate_style.item_selected.emit(1)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	tool.forward_input(camera, cancel)
	if not _check(tool._tool == "lot" and tool._selected == id and tool._site.find_piece(Site.LOT_FENCE, id) == null,
		"Esc applied the fence draft or lost the selected lot"): return false
	fence_tab = tool._cards.find_child("LotFence", true, false) as Button
	fence_tab.pressed.emit()
	gate_style = tool._cards.find_child("LotGateStyle", true, false) as OptionButton
	if not _check(gate_style.selected == 0, "Opening the fence reused the discarded style"): return false
	gate_style.select(1)
	gate_style.item_selected.emit(1)
	await _capture("lot-fence-context")
	var apply_fence := tool._cards.find_child("ApplyLotFence", true, false) as Button
	apply_fence.pressed.emit()
	var fence: Node3D = tool._site.find_piece(Site.LOT_FENCE, id)
	if not _check(fence != null and fence.has_node("Gate") and fence.get_meta(Site.LOT_GATE_STYLE) == 1,
		"Built lot is missing its fence or selected gate. " + tool._status.text): return false
	history.undo()
	if not _check(tool._site.find_piece(Site.LOT_FENCE, id) == null, "Undo did not remove the lot fence"): return false
	history.redo()
	if not _check(tool._site.find_piece(Site.LOT_FENCE, id) == fence, "Redo did not restore the lot fence"): return false
	var open_house := tool._cards.find_child("LotHouse", true, false) as Button
	if not _check(open_house != null and open_house.text == "Открыть дом", "Missing shortcut to the built house"): return false
	open_house.pressed.emit()
	if not _check(tool._mode == 1 and tool._selected == id and tool._site.find_piece(Site.HOUSE, id) == house,
		"Lot shortcut did not open its house"): return false
	tool._set_mode(0)
	var yard: Dictionary = tool._site.make_open_contour(lot, {"frame": frame, "points": PackedVector2Array([Vector2(1, 1), Vector2(1, 3)]),
		"level": tool._site.construction_global_surface(frame * Vector2(1, 1)).y, "lot_id": id, "timber": true})
	if not _check(yard.has("node"), "Built lot is missing its freestanding fence. " + str(yard)): return false
	var yard_wall: Node3D = yard.node
	yard_wall.name = "QAОтдельнаяОграда"
	var changes: Array[Dictionary] = [{"parent": tool._site.props, "added": yard_wall}]
	tool._commit_facade("Поставить отдельную ограду", changes)
	var before_house := house.global_transform
	var before_wall := yard_wall.global_transform
	var before_door := door.transform
	var before_rooms := Rooms.read(house)
	var before_gate := _gate_center(fence)
	var before_route: PackedVector2Array = house.get_node("Подход").get_meta("walk_points_m")
	tool._set_tool("lot")
	_lot_mouse(tool, camera, frame * Vector2(4, 4), true)
	_lot_edit_mode(tool, 2)
	var pivot: Vector2 = tool._lot_handles()[0]
	_lot_mouse(tool, camera, pivot, true, 0.12)
	_lot_mouse(tool, camera, pivot + frame.basis_xform(Vector2(3, 1)), false, 0.12)
	_lot_edit_mode(tool, 3)
	var angle := tool._cards.find_child("LotAngle", true, false) as SpinBox
	angle.value = 57.0
	var draft: Dictionary = tool._lot_edit.duplicate(true)
	var motion := Site.Math.plot_frame(draft) * frame.affine_inverse()
	if not _check(tool._lot_edit_error.is_empty() and tool._lot_edit_motion.is_equal_approx(motion)
			and house.global_transform == before_house and yard_wall.global_transform == before_wall,
		"The occupied lot preview did not keep the saved assembly intact. " + tool._status.text): return false
	await _capture("occupied-lot-preview")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	tool.forward_input(camera, enter)
	var after: Dictionary = tool._site.read_plan().regions[tool._site.read_plan().index_of(id)]
	var moved_fence: Node3D = tool._site.find_piece(Site.LOT_FENCE, id)
	var gate := _gate_center(moved_fence)
	var door_plan: Vector2 = tool._site.coords(door.global_position)
	var expected_door: Vector3 = before_house * before_door.origin
	var layout_kept: bool = Rooms.read(house) == before_rooms and door.transform == before_door
	var door_moved := door_plan.is_equal_approx(motion * Vector2(tool._site.coords(expected_door)))
	var gate_moved: bool = moved_fence.get_meta(Site.LOT_GATE_STYLE, 0) == 1 and gate.is_finite() and before_gate.is_finite() \
		and Vector2(tool._site.coords(gate)).distance_to(motion * Vector2(tool._site.coords(before_gate))) < 0.002
	var wall_frame: Transform2D = yard_wall.get_meta(Site.OPEN_CONTOUR).frame
	if not _check(after == draft and tool._site.find_piece(Site.HOUSE, id) == house and layout_kept
			and door_moved and gate_moved and wall_frame.is_equal_approx(motion * frame) and yard_wall.global_transform != before_wall,
		"Occupied lot commit did not move every part. Lot %s, interior %s, door %s, gate %s (%s -> %s), wall %s. %s" % [
			after == draft, layout_kept, door_moved, gate_moved, before_gate, gate, wall_frame, tool._status.text]): return false
	var route: PackedVector2Array = house.get_node("Подход").get_meta("walk_points_m")
	if not _check(route.size() == before_route.size() and route[0].is_equal_approx(motion * before_route[0])
			and route[-1].is_equal_approx(motion * before_route[-1]),
		"The approach geometry moved but its saved route did not"): return false
	await _capture("occupied-lot-moved")
	history.undo()
	if not _check(house.global_transform == before_house and yard_wall.global_transform == before_wall
			and tool._site.find_piece(Site.LOT_FENCE, id) == fence,
		"Undo did not restore the occupied lot as one operation"): return false
	history.redo()
	if not _check(house.global_transform != before_house and door.transform == before_door
			and tool._site.find_piece(Site.LOT_FENCE, id) == moved_fence,
		"Redo did not restore the rotated occupied lot"): return false
	var packed := PackedScene.new()
	var path := "user://construction_occupied_lot_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "The occupied lot could not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored := reopened.get_node(scene.get_path_to(house)) as Node3D
	var restored_plan: Resource = Site.Plan.read(reopened.get_node("Map"))
	var restored_lot: Dictionary = restored_plan.regions[restored_plan.index_of(id)]
	var valid: bool = stored.transform.is_equal_approx(house.transform) and Rooms.read(stored).size() == before_rooms.size() \
		and restored_lot.plot_frame.is_equal_approx(after.plot_frame) \
		and stored.get_meta(Site.STYLES)[Site.CONTOUR].frame.is_equal_approx(restored_lot.plot_frame)
	reopened.free()
	if not _check(valid, "Reopening changed the local layout of the occupied lot"): return false
	for action in 7: history.undo()
	return true


func _check_lot_excavation(tool: Node, center: Vector2) -> bool:
	var terrain: Terrain3D = tool._site.terrain
	var ground: Vector3 = tool._site.construction_global_surface(center + Vector2(10, 12))
	var source := Transform3D(Basis.IDENTITY, ground)
	var target := Transform3D(Basis(Vector3.UP, deg_to_rad(31.0)), ground + Vector3(5, 0, 2))
	var outlines: Array[PackedVector2Array] = [Site.Math.rectangle_points(Rect2(-1.5, -1.25, 3, 2.5))]
	var before := Site.BasementGround.stage_new(terrain, source, outlines)
	if not _check(not before.has("error"), "Basement fixture does not have dry grid cells. " + str(before)): return false
	Site.BasementGround.apply(terrain, before, true)
	var motion := Site.BasementGround.relocate(terrain, source, target, outlines, before.next)
	var valid: bool = not motion.has("error") and not motion.close.is_empty() and not motion.open.is_empty()
	if valid:
		var old_cell := Site.BasementGround.point(motion.close.keys()[0], terrain.vertex_spacing)
		var new_cell := Site.BasementGround.point(motion.open.keys()[0], terrain.vertex_spacing)
		valid = terrain.data.get_control_hole(old_cell) and not terrain.data.get_control_hole(new_cell)
		Site.BasementGround.apply(terrain, motion, true)
		valid = valid and not terrain.data.get_control_hole(old_cell) and terrain.data.get_control_hole(new_cell)
		Site.BasementGround.apply(terrain, motion, false)
		valid = valid and terrain.data.get_control_hole(old_cell) and not terrain.data.get_control_hole(new_cell)
	Site.BasementGround.apply(terrain, before, false)
	return _check(valid, "Moving the rotated cellar did not exchange and restore the two terrain cuts")


func _gate_center(fence: Node3D) -> Vector3:
	var gate := fence.get_node("Gate")
	var posts := gate.find_children("*", "MeshInstance3D", true, false).filter(func(piece: Node):
		var parent := piece.get_parent()
		return parent == gate or str(parent.name).begins_with("GatePier"))
	if posts.size() != 2: return Vector3.INF
	var first := posts[0] as MeshInstance3D
	var last := posts[1] as MeshInstance3D
	return (first.to_global(first.get_aabb().get_center()) + last.to_global(last.get_aabb().get_center())) * 0.5


func _lot_edit_mode(tool: Node, mode: int) -> void:
	if mode == 4:
		var entrance := tool._cards.find_child("LotEntrance", true, false) as Button
		entrance.pressed.emit()
		return
	var action := tool._cards.find_child("LotEditMode", true, false) as OptionButton
	if action == null:
		var boundary := tool._cards.find_child("LotBoundary", true, false) as Button
		boundary.pressed.emit()
		action = tool._cards.find_child("LotEditMode", true, false) as OptionButton
	action.item_selected.emit(mode)


func _lot_mouse(tool: Node, camera: Camera3D, point: Vector2, pressed: bool, height := 0.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = camera.unproject_position(tool._site.construction_global_surface(point) + Vector3.UP * height)
	tool.forward_input(camera, event)


func _lot_motion(tool: Node, camera: Camera3D, point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = camera.unproject_position(tool._site.construction_global_surface(point))
	tool.forward_input(camera, event)


func _floor_click(tool: Node, camera: Camera3D, layout: Dictionary, point: Vector2, pressed := true) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = camera.unproject_position(tool._contour_world(layout, point))
	tool.forward_input(camera, click)


func _knife_click(tool: Node, camera: Camera3D, point: Vector2, pressed := true, height := 0.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = camera.unproject_position(tool._room_wall_world(point, height))
	tool.forward_input(camera, event)


func _knife_motion(tool: Node, camera: Camera3D, point: Vector2, height := 0.0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = camera.unproject_position(tool._room_wall_world(point, height))
	tool.forward_input(camera, event)


func _press_floor_material(tool: Node, label: String) -> bool:
	for card in tool._variant_cards.get_children():
		if card is Button and card.text == label:
			card.pressed.emit()
			return true
	return false


func _check_floor_first_house(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo, lot_point: Vector2) -> bool:
	tool._set_mode(0)
	tool._set_tool("lot")
	tool._choose(1)
	tool._click(lot_point)
	var lot_id: String = tool._selected
	tool._set_mode(1)
	if not _check(_press_menu(tool, "Пол и этажи") and _press_menu(tool, "Разметить пол"),
		"The house menu does not open the first-floor plan"): return false
	tool._choose(1)
	var layout: Dictionary = tool._contour_layout()
	var bounds := Site.Math.plot_rect(layout.lot).grow(-1.0)
	var points := Site.Math.rectangle_points(bounds)
	var focus: Vector3 = tool._contour_world(layout, bounds.get_center())
	camera.look_at_from_position(focus + Vector3(4, 13, 10), focus)
	await _frames(2)
	var enter := InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_ENTER
	_floor_click(tool, camera, layout, points[0])
	_floor_click(tool, camera, layout, points[1])
	tool.forward_input(camera, enter)
	if not _check(tool._site.find_piece(Site.HOUSE, lot_id) == null, "An open floor outline was committed"): return false
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	tool.forward_input(camera, cancel)
	if not _check(tool._contour_draft.is_empty() and tool._selected == lot_id,
		"Cancelling the floor draft lost the selected lot or left the draft on screen"): return false
	for at in points: _floor_click(tool, camera, layout, at)
	tool.forward_input(camera, enter)
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(house != null and house.has_node("PlotFloor/SurfaceShape") and not house.has_node("ContourWall0")
			and Rooms.read(house).size() == 1 and not house.has_node(NodePath(Rooms.NAME + "/Стены")),
		"Confirming the first floor did not create a standalone slab. " + tool._status.text): return false
	await _capture("house-first-floor")
	var knife := tool._cards.find_child("OpenFloorKnife", true, false) as Button
	knife.pressed.emit()
	var outline := Rooms.outline(Rooms.read(house)[0])
	var first := outline[0]
	var last := outline[2]
	_knife_click(tool, camera, first)
	_knife_motion(tool, camera, last)
	if not _check(tool._room_split_preview.has("rooms") and Rooms.read(house).size() == 1,
		"The knife did not preview the diagonal floor cut. " + tool._status.text): return false
	await _capture("house-floor-knife")
	tool.forward_input(camera, cancel)
	if not _check(not tool._room_first.is_finite() and Rooms.read(house).size() == 1,
		"Esc committed the floor cut or kept its draft"): return false
	_knife_click(tool, camera, first)
	tool._house_view.button_pressed = false
	tool._house_view.button_pressed = true
	if not _check(tool._tool == "room_split" and tool._room_first == first and tool._house_level == 0,
		"The view toggle lost the house level or pending cut"): return false
	_knife_click(tool, camera, last)
	if not _check(Rooms.read(house).size() == 2 and not house.has_node(NodePath(Rooms.NAME + "/Стены")),
		"The floor cut added walls or did not divide the slab. " + tool._status.text): return false
	var before := Rooms.read(house)
	if not _check(_press_menu(tool, "Стены и комнаты") and _press_menu(tool, "Сдвинуть границу"),
		"The floor boundary tool is missing"): return false
	var border: Dictionary = Rooms.shared_walls(before, 0)[0]
	var midpoint: Vector2 = (border.a + border.b) * 0.5
	var shifted := midpoint + Vector2(border.a).direction_to(border.b).orthogonal() * 0.5
	_knife_click(tool, camera, midpoint, true, 0.045)
	_knife_motion(tool, camera, shifted, 0.045)
	if not _check(tool._room_wall_drag.get("preview", {}).has("rooms") and Rooms.read(house) == before,
		"A diagonal floor boundary could not move within its perimeter. " + tool._status.text): return false
	_knife_click(tool, camera, shifted, false, 0.045)
	var moved := Rooms.read(house)
	if not _check(moved != before, "Releasing the floor boundary did not commit"): return false
	history.undo()
	if not _check(Rooms.read(house) == before, "Undo did not restore the floor division"): return false
	history.redo()
	if not _check(Rooms.read(house) == moved, "Redo did not restore the moved floor division"): return false
	tool._set_tool("house_floor")
	layout = tool._contour_layout()
	var edge_center := points[0].lerp(points[1], 0.5)
	var edge_shift := points[0].direction_to(points[1]).orthogonal() * 0.25
	_floor_click(tool, camera, layout, edge_center)
	_floor_click(tool, camera, layout, edge_center + edge_shift, false)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(tool._contour_layout().points[0] != points[0] and Rooms.read(house).size() == 2
			and not house.has_node(NodePath(Rooms.NAME + "/Стены")),
		"Moving the outer floor edge did not reshape both areas. " + tool._status.text): return false
	history.undo()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var height := tool._cards.find_child("GroundWallHeight", true, false) as SpinBox
	height.value = 3.125
	await _frames(2)
	var raise_ground := tool._cards.find_child("RaiseHouseWalls", true, false) as Button
	raise_ground.pressed.emit()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var ground_wall := house.get_node_or_null("ContourWall0") as Node3D
	if not _check(house.has_meta(Rooms.SHELL_META) and not house.has_node("PlotRoof")
			and ground_wall != null and is_equal_approx(Plot.wall_height(ground_wall), 3.125)
			and house.find_children("Потолок*", "MeshInstance3D", true, false).is_empty()
			and Rooms.read(house).size() == 2 and Rooms.outline(Rooms.read(house)[0]) == Rooms.outline(moved[0])
			and house.has_node(NodePath(Rooms.NAME + "/Стены/Перегородка")),
		"Raising walls did not open the planned shell. Rooms %s, roof %s, wall height %s, ceiling count %s. %s" % [
			house.has_meta(Rooms.SHELL_META), house.has_node("PlotRoof"),
			Plot.wall_height(ground_wall) if ground_wall != null else -1.0,
			house.find_children("Потолок*", "MeshInstance3D", true, false).size(), tool._status.text]): return false
	tool._set_tool("house_floor")
	layout = tool._contour_layout()
	if not _check(is_equal_approx(layout.level, house.global_position.y + 0.035), "The post-build floor guide left the slab"): return false
	var operation := tool._cards.find_child("ContourOperation", true, false) as OptionButton
	operation.item_selected.emit(1)
	var center_cut := points[0].lerp(points[1], 0.5)
	_floor_click(tool, camera, layout, center_cut)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(tool._contour_layout().points.size() == 5 and Rooms.read(house).size() == 2,
		"The exterior section did not split with the room plan intact. " + tool._status.text): return false
	operation = tool._cards.find_child("ContourOperation", true, false) as OptionButton
	operation.item_selected.emit(2)
	layout = tool._contour_layout()
	var cut_points: PackedVector2Array = layout.points
	var wall_center := cut_points[0].lerp(cut_points[1], 0.5)
	var wall_shift := cut_points[0].direction_to(cut_points[1]).orthogonal() * 0.25
	_floor_click(tool, camera, layout, wall_center)
	_floor_click(tool, camera, layout, wall_center + wall_shift, false)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(tool._contour_layout().points[0] != cut_points[0] and tool._contour_layout().points[2] == cut_points[2]
			and Rooms.read(house).size() == 2,
		"Moving a facade section moved the whole wall or lost the plan. " + tool._status.text): return false
	history.undo()
	history.undo()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	tool._set_tool("room_split")
	await _capture("house-partition")
	if not _check(_press_menu(tool, "Окна и двери") and _press_menu(tool, "Двери"),
		"The front door is unavailable in the unified menu"): return false
	for candidate in house.get_children():
		if not candidate.has_node("Wall") or Plot.wall_end(candidate) < 3.0: continue
		var draft := Plot.opening_defaults(Plot.WALL_DOOR)
		draft.center = 1.25
		if not str(tool._entrance_direction_error(house, tool._site.door_frame(house, candidate, draft))).is_empty(): continue
		tool._select_facade({"wall": candidate, "side": 1.0, "local": Vector3(1.25, 1.0, 0.0), "opening": false})
		tool._confirm_facade_placement()
		if tool._site.entrance_wall(house) != null: break
	if not _check(tool._site.entrance_wall(house) != null and house.has_meta(Rooms.SHELL_ENTRY_META),
		"Adding a first door did not connect the rooms to the exterior. " + tool._status.text): return false
	if not _check(_press_menu(tool, "Пол и этажи") and _press_menu(tool, "Следующий этаж"),
		"The upper floor is unavailable in the unified menu"): return false
	var create := tool._cards.find_child("CreateLinkedUpperFloor", true, false) as Button
	create.pressed.emit()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var saved: Dictionary = house.get_meta(Site.STYLES)
	if not _check(Site.upper_floor_outline(saved) == points and Rooms.read(house).size() == 2
			and house.has_node(NodePath(Rooms.NAME + "/ПерекрытиеВторогоЭтажа/Настил/SurfaceShape")),
		"The second floor lost the lower rooms or did not follow the lower outline. " + tool._status.text): return false
	if not _check(_press_menu(tool, "Крыша") and _press_menu(tool, "Форма и размеры"),
		"The pending upper floor cannot reach the roof tool"): return false
	var continue_walls := tool._cards.find_child("ContinueUpperWalls", true, false) as Button
	if not _check(continue_walls != null and not house.has_node("PlotRoof"),
		"The roof tool did not send the builder to the unfinished upper walls"): return false
	continue_walls.pressed.emit()
	var upstairs := Site.Math.rectangle_points(Rect2(bounds.position + Vector2(1.25, 0), bounds.size - Vector2(1.25, 0)))
	tool._apply_contour(tool._contour_layout(), upstairs)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(Rooms.read(house).size() == 3 and house.has_node("ContourWallUpper0"),
		"Upper walls did not create a room. " + tool._status.text): return false
	tool._set_upper_floor_mode(true, true)
	var material: Dictionary = Site.upper_floor_materials().back()
	tool._select_upper_floor_cover_zone("terrace")
	if not _check(_press_floor_material(tool, material.title), "Terrace coating unavailable in the shared house"): return false
	if not _check(_press_menu(tool, "Крыша") and _press_menu(tool, "Форма и размеры"),
		"The roof is unavailable in the unified menu"): return false
	var roof := tool._cards.find_child("AddHouseRoof", true, false) as Button
	if not _check(roof != null, "The existing roofless house lacks its roof command"): return false
	roof.pressed.emit()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(house.has_node("PlotRoof") and Rooms.read(house).size() == 3 and tool._house_level == 1,
		"Adding the roof lost the layout or selected floor. " + tool._status.text): return false
	history.undo()
	if not _check(not tool._site.find_piece(Site.HOUSE, lot_id).has_node("PlotRoof"), "Undo did not remove just the roof"): return false
	history.redo()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	tool._house_view.button_pressed = false
	var entrance: Transform3D = tool._site.entrance_frame(house)
	var target := focus + Vector3.UP * 2.0
	camera.look_at_from_position(target + entrance.basis.z * 9.0 + entrance.basis.x * 4.5 + Vector3.UP * 7.0, target)
	await _frames(4)
	await _capture("house-finished")
	var packed := PackedScene.new()
	var path := "user://construction_floor_first_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "The unified house did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored := reopened.get_node(scene.get_path_to(house)) as Node3D
	var terrace := stored.get_node(NodePath(Rooms.NAME + "/ПерекрытиеВторогоЭтажа/Настил/Surface")) as MeshInstance3D
	var valid := stored.has_node("PlotRoof") and Rooms.read(stored).size() == 3 and stored.has_meta(Rooms.SHELL_ENTRY_META) \
		and range(terrace.mesh.get_surface_count()).any(func(i: int):
			var skin := terrace.mesh.surface_get_material(i) as StandardMaterial3D
			return skin.albedo_texture != null and skin.albedo_texture.resource_path == material.texture)
	reopened.free()
	return _check(valid, "Reopening lost a room, the entry, the roof, or the terrace finish")


func _check_third_storey(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo) -> bool:
	var lot_id: String = tool._selected
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	var before: Dictionary = house.get_meta(Site.STYLES).duplicate(true)
	var lower_rooms := Rooms.read(house)
	if not _check(_press_menu(tool, "Пол и этажи") and _press_menu(tool, "Следующий этаж"),
		"The third-floor action is missing from the house workspace"): return false
	var add := tool._cards.find_child("CreateThirdStorey", true, false) as Button
	if not _check(add != null, "The third floor is unavailable above closed second-floor walls"): return false
	add.pressed.emit()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var layout: Dictionary = tool._contour_layout()
	var second := Site.contour_storey(before[Site.CONTOUR], 1)
	if not _check(layout.storey == 2 and not layout.floor_mode and layout.points == second.points
			and tool._room_floor_levels == [0, 1, 2] and house.has_node("ContourWall3_0"),
		"The third floor did not open with a copy of the second-floor walls. " + tool._status.text): return false
	history.undo()
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(house.get_meta(Site.STYLES) == before and Rooms.read(house) == lower_rooms
			and tool._room_floor_levels == [0, 1], "Undo did not restore the original two-storey house"): return false
	history.redo()
	var picker: OptionButton = tool._room_floor
	picker.select(2)
	picker.item_selected.emit(2)
	var layer := tool._cards.find_child("UpperStoreyPart", true, false) as OptionButton
	layer.select(1)
	layer.item_selected.emit(1)
	tool._choose(1)
	layout = tool._contour_layout()
	var original: PackedVector2Array = layout.points.duplicate()
	var inset := original.duplicate()
	var bounds := Rooms.bounds(original)
	var focus: Vector3 = tool._contour_world(layout, bounds.get_center())
	camera.look_at_from_position(focus + Vector3(3, 15, 10), focus - Vector3.UP)
	await _frames(3)
	for i in original.size():
		if is_equal_approx(original[i].x, bounds.position.x): inset[i].x += 1.0
	var corner := 0
	while original[corner] == inset[corner]: corner += 1
	_floor_click(tool, camera, layout, original[corner])
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	tool.forward_input(camera, cancel)
	_floor_click(tool, camera, layout, inset[corner], false)
	if not _check(tool._contour_layout().points == original, "Cancelling a third-floor drag changed the house"): return false
	for i in original.size():
		if original[i] == inset[i]: continue
		layout = tool._contour_layout()
		_floor_click(tool, camera, layout, original[i])
		_floor_click(tool, camera, layout, inset[i], false)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var inset_styles: Dictionary = house.get_meta(Site.STYLES).duplicate(true)
	var edited_rooms := Rooms.read(house)
	var walls := Site.contour_storey(inset_styles[Site.CONTOUR], 2)
	if not _check(walls.points == inset and Rooms.outline(edited_rooms.back()) == inset
			and Site.upper_floor_outline(inset_styles, 2) == original
			and edited_rooms.slice(0, lower_rooms.size()) == lower_rooms
			and Site.contour_storey(inset_styles[Site.CONTOUR], 1) == second,
		"The setback was not independent of the second floor or the deck. " + tool._status.text): return false
	history.undo()
	if not _check(tool._contour_layout().points != inset, "Undo did not revert the third-floor corner"): return false
	history.redo()
	if not _check(tool._contour_layout().points == inset, "Redo did not restore the third-floor corner"): return false

	# Keep a terrace while reducing the third-floor deck independently of its walls.
	layer = tool._cards.find_child("UpperStoreyPart", true, false) as OptionButton
	layer.select(0)
	layer.item_selected.emit(0)
	tool._choose(1)
	layout = tool._contour_layout()
	var deck := original.duplicate()
	deck[corner].x += 0.25
	_floor_click(tool, camera, layout, original[corner])
	_floor_click(tool, camera, layout, deck[corner], false)
	house = tool._site.find_piece(Site.HOUSE, lot_id)
	var final_styles: Dictionary = house.get_meta(Site.STYLES)
	if not _check(Site.upper_floor_outline(final_styles, 2) == deck
			and Site.contour_storey(final_styles[Site.CONTOUR], 2).points == inset,
		"Editing the third-floor deck changed its walls or kept the old deck. " + tool._status.text): return false
	var supported := final_styles.duplicate(true)
	var outside := original.duplicate()
	outside[corner].x -= 0.5
	if not _check(not Site.upper_floor_error(layout.lot, supported, outside, 2).is_empty(),
		"The third floor accepted an unsupported deck"): return false
	var top_deck := house.get_node(NodePath(Rooms.NAME + "/ПерекрытиеТретьегоЭтажа/Настил/Surface"))
	tool._house_view.button_pressed = true
	picker.select(1)
	picker.item_selected.emit(1)
	if not _check(top_deck in tool._room_hidden_meshes, "The second-storey cutaway shows the third-floor slab"): return false
	picker.select(2)
	picker.item_selected.emit(2)
	if not _check(top_deck not in tool._room_hidden_meshes, "The third-storey cutaway hides its own slab"): return false
	tool._house_view.button_pressed = false
	var camera_at: Vector3 = tool._contour_world(layout, bounds.get_center() + Vector2(-12.0, -8.0))
	camera.look_at_from_position(camera_at + Vector3.UP * 8.0, focus - Vector3.UP * 2.0)
	await _frames(3)
	await _capture("house-third-storey")

	var path := "user://construction_third_storey_%d.tscn" % OS.get_process_id()
	var packed := PackedScene.new()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK,
		"The third-floor house did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored := reopened.get_node(scene.get_path_to(house)) as Node3D
	var upper_wall := stored.get_node_or_null("ContourWall3_0") as Node3D
	var roof := stored.get_node_or_null("PlotRoof/Surface") as MeshInstance3D
	var floor_path := NodePath(Rooms.NAME + "/ПерекрытиеТретьегоЭтажа/Настил/SurfaceShape")
	var stored_styles: Dictionary = stored.get_meta(Site.STYLES)
	var stored_rooms := Rooms.read(stored)
	var matching_rooms := stored_rooms.size() == edited_rooms.size()
	for i in mini(stored_rooms.size(), edited_rooms.size()):
		var stored_outline := Rooms.outline(stored_rooms[i])
		var edited_outline := Rooms.outline(edited_rooms[i])
		matching_rooms = matching_rooms and stored_rooms[i].level == edited_rooms[i].level \
			and stored_outline.size() == edited_outline.size()
		for j in mini(stored_outline.size(), edited_outline.size()):
			matching_rooms = matching_rooms and stored_outline[j].is_equal_approx(edited_outline[j])
	var saved_contours: bool = stored_styles == final_styles
	var saved_floors: bool = stored.get_meta(Rooms.SHELL_FLOORS_META) == 3 and stored.has_meta(Rooms.SHELL_ENTRY_META)
	var saved_slab := stored.has_node(floor_path)
	var wall_height := upper_wall != null and is_equal_approx(upper_wall.position.y, Plot.storey_elevation(final_styles, 2))
	var expected_roof_y := Site.contour_roof_base(final_styles, stored.position.y) + Site.CONTOUR_ROOF_THICKNESS
	var stored_roof_y: float = stored.position.y + (roof.get_parent().position.y + roof.get_aabb().end.y if roof != null else NAN)
	reopened.free()
	return _check(saved_contours and matching_rooms and saved_floors and saved_slab and wall_height
		and is_equal_approx(stored_roof_y, expected_roof_y),
		"Reopen expected saved contours, rooms, floors/entry, slab, and walls: %s %s %s %s %s. Roof %s expected %s" % [
			saved_contours, matching_rooms, saved_floors, saved_slab, wall_height, stored_roof_y, expected_roof_y])


func _check_double_height_hall(tool: Node, scene: Node, camera: Camera3D, history: UndoRedo) -> bool:
	var house: Node3D = tool._site.find_piece(Site.HOUSE, tool._selected)
	tool._set_tool("room_split")
	var rooms := Rooms.read(house).filter(func(room: Dictionary): return room.level != 0)
	rooms.push_front({"level": 0, "points": house.get_meta(Rooms.SHELL_META), "items": [], "floor": 0, "ceiling": 0})
	if not _check(tool._commit_rooms("Prepare a single hall for the fixture", rooms), tool._status.text): return false
	if not _check(_press_menu(tool, "Пол и этажи") and _press_menu(tool, "Двусветный зал") and tool._room_level == 1,
		"The house menu does not open the hall tool on the second floor"): return false
	tool._choose(1)
	var opening := PackedVector2Array([Vector2(3.5, 2.25), Vector2(6.75, 2.25), Vector2(6.75, 5.5),
		Vector2(5.25, 5.5), Vector2(4.25, 4.25), Vector2(3.5, 4.25)])
	var focus: Vector3 = tool._room_wall_world(Vector2(5, 4), 0.0)
	camera.look_at_from_position(focus + Vector3(-4, 12, -5), focus)
	await _frames(2)
	for i in 2: _knife_click(tool, camera, opening[i])
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	tool.forward_input(camera, cancel)
	if not _check(tool._room_draft.is_empty() and tool._saved_floor_opening().is_empty(),
		"Esc did not discard the opening draft"): return false
	var too_close := Transform2D(0, Vector2(-0.75, 0)) * opening
	tool._apply_floor_opening(too_close)
	if not _check(tool._saved_floor_opening().is_empty() and tool._status.text.contains("1 м"),
		"A narrow gallery was accepted or had no explanation"): return false
	for point in opening: _knife_click(tool, camera, point)
	if not _check(tool._saved_floor_opening().is_empty() and tool._room_draft == opening,
		"The floor changed before confirming or the contour input lost a point"): return false
	_knife_click(tool, camera, opening[0])
	if not _check(tool._saved_floor_opening() == opening and tool._room_draft.is_empty(),
		"The contour did not cut the floor. " + tool._status.text): return false
	var gallery_path := NodePath(Rooms.NAME + "/ПерекрытиеВторогоЭтажа")
	var hall_path := NodePath(Rooms.NAME + "/Комната1")
	var gallery := house.get_node(gallery_path) as Node3D
	var hall := house.get_node(hall_path) as Node3D
	var rails := gallery.find_children("RailingShape*", "CollisionShape3D", true, false)
	if not _check(rails.size() == opening.size() and hall.has_meta(Rooms.BasementView.HALL_ROOM_META),
		"Each edge needs a physical railing and the room below must own its ceiling opening"): return false
	history.undo()
	if not _check(tool._saved_floor_opening().is_empty() and not house.get_node(gallery_path).has_meta(Rooms.BasementView.GALLERY_DECK_META),
		"Undo did not restore the uncut deck"): return false
	history.redo()
	if not _check(tool._saved_floor_opening() == opening, "Redo did not restore the gallery"): return false
	var fill := tool._cards.find_child("FillFloorOpening", true, false) as Button
	if not _check(fill != null, "A finished opening has no fill action"): return false
	fill.pressed.emit()
	if not _check(tool._saved_floor_opening().is_empty() and house.get_node(gallery_path).find_children("RailingShape*", "CollisionShape3D", true, false).is_empty(),
		"Filling the opening left railings behind"): return false
	history.undo()
	tool._house_view.button_pressed = true
	var picker: OptionButton = tool._room_floor
	picker.select(0)
	picker.item_selected.emit(0)
	gallery = house.get_node(gallery_path)
	hall = house.get_node(hall_path)
	var visible_rails := gallery.find_children("Railing*", "MeshInstance3D", true, false)
	var ceiling := hall.get_node_or_null("Потолок") as MeshInstance3D
	if not _check(tool._room_level == 0 and not visible_rails.is_empty()
			and visible_rails[0] not in tool._room_hidden_meshes and ceiling != null and ceiling not in tool._room_hidden_meshes,
		"The downstairs view hides the gallery or the remaining ceiling"): return false
	# Illuminate the interior for the screenshots without baking any fixture lights into the scene.
	var light := OmniLight3D.new()
	light.omni_range = 9.0
	light.light_energy = 1.9
	camera.add_child(light)
	tool._house_view.button_pressed = false
	camera.look_at_from_position(house.to_global(Vector3(7.2, 1.45, 5.8)), house.to_global(Vector3(4.5, 3.9, 3.5)))
	await _frames(3)
	await _capture("hall-from-first-storey")
	picker.select(1)
	picker.item_selected.emit(1)
	if not _check(tool._room_level == 1 and visible_rails[0] not in tool._room_hidden_meshes,
		"The gallery is hidden on the second floor"): return false
	camera.look_at_from_position(house.to_global(Vector3(7.45, 5.5, 6.1)), house.to_global(Vector3(4.8, 1.7, 3.7)))
	await _frames(3)
	await _capture("gallery-from-second-storey")
	light.free()
	var packed := PackedScene.new()
	var path := "user://construction_hall_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "The hall did not save"): return false
	var reopened: Node = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var stored := reopened.get_node(scene.get_path_to(house)) as Node3D
	var styles: Dictionary = stored.get_meta(Site.STYLES)
	var stored_gallery := stored.get_node(gallery_path)
	var valid: bool = styles[Site.CONTOUR][Site.FLOOR_OPENING] == opening \
		and stored_gallery.find_children("RailingShape*", "CollisionShape3D", true, false).size() == opening.size() \
		and stored.get_node(hall_path).has_meta(Rooms.BasementView.HALL_ROOM_META) and stored.has_node("ContourWall3_0")
	reopened.free()
	return _check(valid, "Reopening lost the opening, its guardrails, or the third floor")


func _check_interior(tool: Node, scene: Node, camera: Camera3D, lot_point: Vector2) -> bool:
	tool._set_mode(0)
	tool._set_tool("lot")
	tool._choose(1)
	tool._click(lot_point)
	var lot_id: String = tool._selected
	tool._set_mode(1)
	tool._build_house(lot_id, {"house": 1, "width_m": 7.0, "floors": 2})
	var house: Node3D = tool._site.find_piece(Site.HOUSE, lot_id)
	if not _check(house != null, "Interior fixture house missing. " + tool._status.text): return false
	tool._create_shared_interior(house)
	await _frames(4)
	house = tool._room_props
	if not _check(house != null and tool._room_context.is_visible_in_tree() and tool._room_context_name.text == str(house.name),
		"Selected house is missing from the interior header. " + tool._status.text): return false
	var floor_picker: OptionButton = tool._room_floor
	if not _check(floor_picker.item_count == 2 and tool._cards.find_child("RoomLevel", true, false) == null,
		"Floor picker is not connected to the two-storey interior header"): return false
	floor_picker.select(1)
	floor_picker.item_selected.emit(1)
	var rooms := Rooms.read(house)
	var upper := rooms.find_custom(func(room: Dictionary): return int(room.level) == 1)
	if not _check(upper >= 0 and _press_menu(tool, "Стены и комнаты") and _press_menu(tool, "Нож · пол и комнаты"),
		"Upper-floor partition tool not reachable from the layout menu"): return false
	var bounds := Rooms.bounds(Rooms.outline(rooms[upper]))
	var cut := snappedf(bounds.get_center().x, 0.25)
	var first := Vector2(cut, bounds.position.y)
	var last := Vector2(cut, bounds.end.y)
	tool._room_click(first)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	tool.forward_input(camera, cancel)
	if not _check(not tool._room_first.is_finite() and Rooms.read(house).size() == rooms.size(), "Cancel left a partition draft"): return false
	tool._room_click(first)
	tool._room_click(last)
	var split := Rooms.read(house)
	if not _check(split.size() == rooms.size() + 1 and not Rooms.shared_walls(split).is_empty(),
		"Upper floor did not get a partition with a passage. " + tool._status.text): return false
	var spot := Rooms.bounds(Rooms.outline(split[upper])).get_center()
	var focus := house.to_global(Vector3(bounds.get_center().x, tool._room_floor_y(), bounds.get_center().y))
	camera.look_at_from_position(focus + Vector3(5, 10, 6), focus)
	await _capture("interior-layout")
	if not _check(_press_menu(tool, "Отделка") and _press_menu(tool, "Пол"), "Floor covering not reachable from Finishes"): return false
	tool._room_click(spot)
	tool._choose(1)
	if not _check(int(Rooms.read(house)[upper].floor) == 1, "Floor covering did not apply upstairs. " + tool._status.text): return false
	if not _check(_press_menu(tool, "Обстановка") and _press_menu(tool, "Светильники"), "Lights not reachable from Furnishings"): return false
	tool._room_item_click(camera, Vector2.ZERO, spot)
	var furnished := Rooms.read(house)
	if not _check(furnished[upper].items.size() == 1 and furnished[upper].items[0].tool == "pendant",
		"Ceiling light did not apply upstairs. " + tool._status.text): return false
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	history.undo()
	if not _check(Rooms.read(house)[upper].items.is_empty(), "Undo did not remove the ceiling light"): return false
	history.redo()
	if not _check(Rooms.read(house)[upper].items.size() == 1 and floor_picker.selected == 1 and tool._room_level == 1,
		"Redo or tool switching lost the light or selected floor"): return false
	var dock: ToolDock = tool._tool_dock
	var actions := dock.actions.get_popup()
	if not _check(dock.actions.visible and actions.item_count == 4 and actions.get_item_text(2) == "Повернуть на 90°",
		"Item commands are missing from the object menu"): return false
	actions.id_pressed.emit(actions.get_item_id(2))
	if not _check(int(Rooms.read(house)[upper].items[0].get("turn", 0)) == 1, "Object menu did not rotate the light"): return false
	var pack := PackedScene.new()
	var path := "user://construction_interior_%d.tscn" % OS.get_process_id()
	if not _check(pack.pack(scene) == OK and ResourceSaver.save(pack, path) == OK, "Interior fixture did not save"): return false
	var loaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var reopened := loaded.instantiate()
	var saved := Rooms.read(reopened.get_node(scene.get_path_to(house)))
	reopened.free()
	if not _check(saved.size() == 3 and saved[upper].floor == 1 and saved[upper].items.size() == 1, "Interior edits did not reopen"): return false
	dock._tabs.current_tab = ToolDock.PARAMETERS
	await _frames(3)
	await _capture("interior-lighting")
	_resize(Vector2i(1280, 750))
	await _frames(4)
	if not _check(floor_picker.is_visible_in_tree() and floor_picker.selected == 1 and dock.content.is_visible_in_tree(),
		"Compact settings hid the selected floor"): return false
	var scroll := dock.parameters.get_parent() as ScrollContainer
	if not _check(not scroll.get_h_scroll_bar().visible, "Lighting settings overflow the compact panel horizontally"): return false
	await _capture("interior-compact")
	_resize(FULL_HD)
	await _frames(4)
	return true


func _press_menu(tool: Node, caption: String) -> bool:
	for button: Button in tool._tools.find_children("*", "Button", true, false):
		if button.text != caption or not button.is_visible_in_tree(): continue
		button.pressed.emit()
		return true
	return false


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("CONSTRUCTION_WORKSPACE FAIL ", message)
		get_tree().quit(1)
	return ok


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var root := EditorInterface.get_base_control().get_viewport()
	root.get_texture().get_image().save_png(_evidence.path_join(label + ".png"))


func _resize(size: Vector2i) -> void:
	var window := EditorInterface.get_base_control().get_window()
	window.mode = Window.MODE_WINDOWED
	window.size = size


func _wait_for_previews(tool: Node, prefix: String, count: int) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	var deadline := Time.get_ticks_msec() + 12000
	for index in count:
		var key := prefix + str(index)
		while not tool._card_images.has(key):
			if Time.get_ticks_msec() >= deadline: return textures
			await _frames(1)
		textures.append(tool._card_images[key])
	return textures


func _frames(count: int) -> void:
	for frame in count: await get_tree().process_frame
