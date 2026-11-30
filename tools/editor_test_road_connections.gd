@tool
extends EditorPlugin
## Enable in a disposable island editor copy with EMBER_ROAD_CONNECTIONS_QA set.

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Grade = preload("res://addons/ember_import/ember_native_grade_links.gd")
const Levels = preload("res://addons/ember_import/ember_native_level.gd")
const Roadside = preload("res://addons/ember_import/ember_native_roadside.gd")
const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const ToolDock = preload("res://addons/ember_import/ember_workshop_tool_dock.gd")
const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const FULL_HD := Vector2i(1920, 1080)

var _evidence := OS.get_environment("EMBER_ROAD_CONNECTIONS_QA")


func _ready() -> void:
	if not _evidence.is_empty() and ProjectSettings.globalize_path("res://").contains("ember-entry-"):
		_run.call_deferred()


func _run() -> void:
	var window := EditorInterface.get_base_control().get_window()
	window.mode = Window.MODE_WINDOWED
	window.size = FULL_HD
	await _frames(30)
	var importer := get_parent().get_node_or_null("EmberImportPlugin")
	if not _check(importer != null, "Missing construction editor"): return
	var deadline := Time.get_ticks_msec() + 90000
	while not importer._editor_preparation._complete:
		if not _check(Time.get_ticks_msec() < deadline, "Editor preparation did not finish"): return
		await _frames(1)
	EditorInterface.set_main_screen_editor("3D")
	importer.hide_bottom_panel()
	EditorInterface.open_scene_from_path(ISLAND)
	var scene: Node
	var stable_frames := 0
	while stable_frames < 20:
		if not _check(Time.get_ticks_msec() < deadline, "Island did not open"): return
		await _frames(1)
		scene = EditorInterface.get_edited_scene_root()
		stable_frames = stable_frames + 1 if scene != null and scene.scene_file_path == ISLAND and scene.is_inside_tree() else 0
	var tool: Node = importer._native_construction
	if tool._active and tool._scene != scene: tool.close()
	if not tool._active: tool._toggle()
	if not _check(tool._scene == scene and tool._site != null,
		"Island construction tools unavailable: %s / %s / %s" % [scene, tool._scene, tool._active]): return
	await _frames(3)
	if not _check(tool._tool_dock.get_viewport_rect().size == Vector2(FULL_HD), "Expected a Full HD editor"): return

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 34.0
	EditorInterface.get_editor_viewport_3d(0).add_child(camera)
	camera.make_current()
	var history := get_undo_redo().get_history_undo_redo(get_undo_redo().get_object_history_id(scene))
	if OS.get_environment("EMBER_ASSET_AREA_QA") == "1":
		if not _check(RenderingServer.get_current_rendering_method() == "forward_plus", "Expected Forward+"): return
		if not _check_authored_lake(tool, scene): return
		if not await _check_asset_area(tool, camera, scene, history): return
		if not await _check_roadside_workspace(tool, camera, scene, history): return
		print("ASSET_AREA PASS island Forward+ FullHD, authored lake selection, library, polygon preview, discard, undo/redo, reopen, road and plot rows")
		tool.close()
		camera.queue_free()
		var scan_deadline := Time.get_ticks_msec() + 15000
		while EditorInterface.get_resource_filesystem().is_scanning() and Time.get_ticks_msec() < scan_deadline:
			await _frames(1)
		await _frames(4)
		get_tree().quit()
		return
	if OS.get_environment("EMBER_CANAL_EDIT_QA") == "1":
		if not await _check_canal_edit(tool, camera, scene, history): return
		print("CANAL_EDIT PASS island Forward+ FullHD, axis, water width, object conflict, Esc, undo/redo, reopen")
		get_tree().quit()
		return
	if OS.get_environment("EMBER_CONSTRUCTION_ROUTE_QA") == "1":
		if not _check(RenderingServer.get_current_rendering_method() == "forward_plus", "Expected Forward+"): return
		if not _check_plot_close_handle(tool, camera, history): return
		if not await _check_construction_route(tool, camera, history): return
		if not await _check_roadside_workspace(tool, camera, scene, history): return
		print("CONSTRUCTION_ROUTE PASS island Forward+ FullHD, road settings, lot and house, bridge selection and offer, roadside drafts and save")
		get_tree().quit()
		return
	if OS.get_environment("EMBER_ROADSIDE_QA") == "1":
		if not await _check_roadside_workspace(tool, camera, scene, history): return
		print("ROADSIDE PASS island Forward+ FullHD, road lamps, polygon edge trees and hedge, hover, discard, undo/redo, reopen")
		get_tree().quit()
		return
	if OS.get_environment("EMBER_PASSAGES_QA") == "1":
		if not await _check_passages(tool, camera, scene, history): return
		print("PASSAGES PASS island Forward+ FullHD, selection, bridge preview, road restore, joint undo/redo, reopen")
		get_tree().quit()
		return
	if not await _check_joining_ends(tool, camera, history): return
	# Recreate both authored crossings against the real ground, roads and surrounding lots.
	if not await _check_connection(tool, camera, history, "road_11"): return
	var road := _region(tool, tool._selected)
	if not await _check_connection(tool, camera, history, "road_5", true): return
	history.undo()
	if not _check(EditorInterface.save_scene() == OK, "Native island save failed"): return
	var packed := ResourceLoader.load(ISLAND, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not _check(packed != null, "Saved island could not reopen"): return
	var reopened := packed.instantiate()
	var plan: Resource = Site.Plan.read(reopened.get_node("Map"))
	var index: int = plan.index_of(road.id)
	var saved: bool = index >= 0 and plan.regions[index] == road
	reopened.free()
	if not _check(saved, "Reopening changed the edited road, surface or its links"): return
	print("ROAD_CONNECTIONS PASS island Forward+ FullHD, endpoint and T snap, points, covering, undo/redo, discard, reopen")
	get_tree().quit()


func _check_canal_edit(tool: Node, camera: Camera3D, scene: Node, history: UndoRedo) -> bool:
	var canal := tool._site.props.get_node("Канал") as Path3D
	var original: Dictionary = tool._canal_guide(tool._site.read_plan(), canal)
	var points: PackedVector2Array = original.points_m
	var level := canal.to_global(canal.curve.get_point_position(0)).y
	var version := history.get_version()
	var selection := {"kind": "canal", "node": canal, "id": "@/Канал", "title": "Канал"}
	tool._edit_map_selection(selection, false)
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	if not _check(tool._active and tool._tool == "curve", "Roads did not return to drawing from the canal"): return false
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(tool._active and tool._tool == "select", "Esc closed the construction workspace"): return false
	tool._edit_map_selection(selection, false)
	_focus_roadside(tool, camera, (points[0] + points[2]) * 0.5)
	camera.size = 42.0
	var handle: Vector3 = tool._road_handle_position(points[1], canal)
	var start := camera.unproject_position(handle)
	var blocked := camera.unproject_position(handle + Vector3(0, 0, 3))
	_send_mouse(tool, camera, start, true)
	_send_mouse(tool, camera, blocked, false, true)
	await get_tree().create_timer(0.25).timeout
	var issue: Dictionary = tool._road_drag.get("dependencies", {})
	if not _check(issue.get("blocker") is StaticBody3D and str(issue.get("label", "")).contains("мост"),
		"The rejected canal move does not name a bridge: " + str(issue)): return false
	await _capture("canal-blocking-bridge")
	_send_mouse(tool, camera, blocked, true, false, false)
	if not _check(history.get_version() == version and tool._canal_feedback.get("blocker") == issue.blocker,
		"The rejected move changed history or lost the highlighted bridge"): return false
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(tool._active and tool._tool == "curve" and tool._canal_feedback.is_empty(),
		"Esc did not leave canal edit and clear the conflict"): return false
	tool._edit_map_selection(selection, false)
	start = camera.unproject_position(handle)
	var end := camera.unproject_position(handle + Vector3(0, 0, 0.5))
	_send_mouse(tool, camera, start, true)
	_send_mouse(tool, camera, end, false, true)
	await get_tree().create_timer(0.25).timeout
	var valid: Dictionary = tool._road_drag.get("dependencies", {})
	if not _check(valid.has("axis") and valid.has("water"), "Canal move did not preview: " + str(valid.get("error", ""))): return false
	await _capture("canal-axis-preview")
	_send_mouse(tool, camera, end, true, false, false)
	var moved := tool._site.props.get_node("Канал") as Path3D
	var after_move: Dictionary = tool._canal_guide(tool._site.read_plan(), moved)
	if not _check(moved != canal and after_move.points_m[1].is_equal_approx(points[1] + Vector2(0, 0.5))
			and is_equal_approx(moved.to_global(moved.curve.get_point_position(0)).y, level),
		"The applied move did not relocate the axis or changed the water level"): return false

	var handles: PackedVector3Array = tool._canal_width_handles(after_move, moved)
	if not _check(handles.size() == 2, "The selected canal point has no width handles"): return false
	var width_start := camera.unproject_position(handles[1])
	var width_end := camera.unproject_position(handles[1] + (handles[1] - handles[0]).normalized() * 0.15)
	var after_move_version := history.get_version()
	_send_mouse(tool, camera, width_start, true)
	_send_mouse(tool, camera, width_end, false, true)
	await get_tree().create_timer(0.25).timeout
	if not _check(tool._canal_feedback.has("water") and history.get_version() == after_move_version,
		"Width handle did not preview without saving: " + str(tool._canal_feedback.get("error", ""))): return false
	await _capture("canal-width-preview")
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(not is_finite(tool._road_width_preview) and history.get_version() == after_move_version,
		"Esc did not discard the pending width"): return false
	_send_mouse(tool, camera, width_start, true)
	_send_mouse(tool, camera, width_end, false, true)
	_send_mouse(tool, camera, width_end, true, false, false)
	var widened := tool._site.props.get_node("Канал") as Path3D
	var final_guide: Dictionary = tool._canal_guide(tool._site.read_plan(), widened)
	if not _check(widened != moved and final_guide.get("gap_profile_m", PackedFloat32Array()).size() == points.size(),
		"Releasing the handle did not save per-point width: " + tool._status.text): return false
	history.undo()
	if not _check(tool._site.props.get_node("Канал") == moved, "Undo did not restore the earlier width"): return false
	history.undo()
	if not _check(tool._site.props.get_node("Канал") == canal, "Undo did not restore the earlier axis"): return false
	history.redo()
	history.redo()
	if not _check(tool._site.props.get_node("Канал") == widened, "Redo did not restore the canal edit"): return false
	var packed := PackedScene.new()
	var path := "user://canal_edit_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "Canal edit would not save"): return false
	var reopened := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var persisted: Resource = Site.Plan.read(reopened.get_node("Map"))
	var index: int = persisted.index_of("road_1")
	var unchanged: bool = index >= 0 and persisted.regions[index].bank_guide == final_guide \
		and reopened.has_node("Map/Props/Канал")
	reopened.free()
	return _check(unchanged, "Reopening lost the canal geometry or its profile")


func _check_plot_close_handle(tool: Node, camera: Camera3D, history: UndoRedo) -> bool:
	var plan: Resource = tool._site.read_plan()
	var fixture := _roadside_plot_fixture(tool._site, plan.regions, "screen_loop")
	if not _check(not fixture.is_empty(), "No dry fixture for the plot closure"): return false
	var frame := Site.Math.plot_frame(fixture)
	var outline: PackedVector2Array = frame * PackedVector2Array([
		Vector2(0, 0), Vector2(8, 0), Vector2(9, 6), Vector2(0, 8)])
	var previous: int = tool._choices.get("lot_placement", 0)
	var size := camera.size
	tool._set_tool("lot")
	tool._choices.lot_placement = 2
	tool._lot_outline_draft = outline
	_focus_roadside(tool, camera, outline[0])
	camera.size = 100.0
	var pixel := camera.unproject_position(tool._lot_control_position(outline[0])) + Vector2(11, 0)
	var version := history.get_version()
	_send_mouse(tool, camera, pixel, true)
	if not _check(history.get_version() != version and tool._lot_outline_draft.is_empty(),
			"Clicking the visible first handle did not close the plot: " + tool._status.text): return false
	history.undo()
	tool._choices.lot_placement = previous
	camera.size = size
	return true


func _check_construction_route(tool: Node, camera: Camera3D, history: UndoRedo) -> bool:
	var version := history.get_version()
	var road := _region(tool, "road_4")
	var lot := _region(tool, "lot_1")
	var curve := Site.Math.road_curve(road)
	var frame := Site.Math.road_frame(curve, curve.get_baked_length() * 0.45)
	var road_point := frame.origin - frame.x * 0.5
	_focus_roadside(tool, camera, road_point)
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	_send_point(tool, camera, road_point, false)
	_send_point(tool, camera, road_point, true)
	if not _check(tool._tool == "road_points" and tool._selected == road.id, "Road click did not open its points"): return false
	await _frames(4)
	var draw := tool._cards.find_child("DrawRoad", true, false) as Button
	if not _check(_route_control_fits(draw) and _route_control_fits(tool._grade_label),
		"Road action or grade is wider than its Full HD panel"): return false
	await _capture("route-road")

	if not _press_route_button(tool._tools, "LotsTool"): return false
	var plot_frame := Site.Math.plot_frame(lot)
	var size := Vector2(lot.plot_size_m)
	var lot_point := plot_frame * (size * 0.5)
	_focus_roadside(tool, camera, lot_point)
	_send_point(tool, camera, lot_point, false)
	_send_point(tool, camera, lot_point, true)
	if not _check(tool._lot_edit.get("id") == lot.id, "Plot click did not open its boundary"): return false
	if not _press_route_button(tool._cards, "LotHouse"): return false
	if not _check(tool._mode == 1 and tool._selected == lot.id, "Plot did not open its house"): return false
	await _capture("route-house")
	tool._mode_buttons[0].pressed.emit()
	if not _check(tool._tool == "lot" and tool._lot_edit.get("id") == lot.id, "Map did not return to the same plot boundary"): return false
	await _capture("route-lot-return")
	if not _check(_roadside_menu_action(tool, "Оформить край участка"), "Missing plot landscaping action"): return false
	var binding := tool._cards.find_child("RoadsideTarget", true, false) as OptionButton
	if not _check(binding.selected == 2, "Plot shortcut should start with plot binding"): return false
	_send_point(tool, camera, plot_frame * Vector2(-0.2, size.y * 0.4), false)
	if not _check(tool._row_hover_settings.get("host") == lot.id, "Plot shortcut did not preview its edge"): return false

	if not _press_route_button(tool._tools, "GradePassagesTool"): return false
	if not _press_route_button(tool._tools, "Мост"): return false
	if not _check(tool._tool == "bridge", "Passages did not open Bridge"): return false
	if not _press_route_button(tool._tools, "Выбор"): return false
	var bridge := tool._site.props.get_node("Мост") as StaticBody3D
	var deck := bridge.get_node("Deck") as MeshInstance3D
	var at := deck.global_transform * deck.get_aabb().get_center()
	camera.look_at_from_position(at + Vector3(2, 22, 12), at)
	var deck_screen := camera.unproject_position(at)
	_send_mouse(tool, camera, deck_screen, true)
	if not _check(tool._selection_target.get("node") == bridge, "Clicking the deck did not prefer the bridge"): return false
	if not _press_route_button(tool._cards, "Другой объект"): return false
	if not _check(tool._cards.find_children("*", "Button", true, false).any(func(button: Button): return button.text == "Канал"),
		"Canal is not available under the bridge"): return false
	_send_mouse(tool, camera, deck_screen, true)
	if not _press_route_button(tool._cards, "Настроить пролёт"): return false
	if not _check(tool._tool == "bridge" and tool._bridge_rail_target == bridge, "Bridge action did not open the deck profile"): return false
	await _capture("route-bridge")
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	if not await _check_authored_bridge_offer(tool, camera, history, bridge, true): return false

	if not _press_route_button(tool._tools, "RoadsideTool"): return false
	binding = tool._cards.find_child("RoadsideTarget", true, false) as OptionButton
	if not _check(binding.selected == 0, "Plot shortcut changed general landscaping binding"): return false
	_choose_roadside_option(tool, "RoadsideKind", 1)
	_focus_roadside(tool, camera, road_point)
	_send_point(tool, camera, road_point, false)
	if not _check(tool._row_hover_settings.get("host") == road.id and tool._row_hover_layout.get("usable", 0) > 0,
		"General landscaping requires a binding change before previewing the road"): return false
	_send_point(tool, camera, road_point, true)
	var offset := tool._cards.find_child("Roadside_offset", true, false) as SpinBox
	offset.value = 1.2
	var draft: Dictionary = tool._row_settings.duplicate(true)
	var layout: Dictionary = tool._row_layout.duplicate(true)
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	if not _press_route_button(tool._tools, "RoadsideTool"): return false
	if not _check(tool._row_settings == draft and tool._row_layout == layout and history.get_version() == version,
		"Returning to landscaping lost or committed its adjusted preview"): return false
	await _capture("route-roadside-resumed")
	_press_key(tool, camera, KEY_ESCAPE)
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	if not _press_route_button(tool._tools, "RoadsideTool"): return false
	return _check(tool._row_settings.is_empty() and history.get_version() == version,
		"An explicitly discarded row reappeared or entered history")


func _press_route_button(parent: Node, identifier: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if (button.name == identifier or button.text == identifier) and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return _check(false, "Missing button: " + identifier)


func _route_control_fits(control: Control) -> bool:
	if control == null or not control.is_visible_in_tree(): return false
	var ancestor := control.get_parent()
	while ancestor != null and not ancestor is ScrollContainer: ancestor = ancestor.get_parent()
	if ancestor == null: return false
	var scroll := ancestor as ScrollContainer
	return control.get_global_rect().end.x <= scroll.get_global_rect().end.x + 1.0


func _check_roadside_workspace(tool: Node, camera: Camera3D, scene: Node, history: UndoRedo) -> bool:
	var props: Node3D = tool._site.props
	var road := _region(tool, "road_4")
	var curve := Site.Math.road_curve(road)
	var frame := Site.Math.road_frame(curve, curve.get_baked_length() * 0.45)
	var road_point := frame.origin - frame.x * 0.5
	_focus_roadside(tool, camera, road_point)
	tool._set_tool("select")
	var group := tool._tools.find_child("RoadsideTool", true, false) as Button
	if not _check(group != null and group.text == "Оформление", "Missing map landscaping tools"): return false
	group.pressed.emit()
	_choose_roadside_option(tool, "RoadsideKind", 1)
	_choose_roadside_option(tool, "RoadsideTarget", 1)
	await _frames(4)
	var version := history.get_version()
	_send_point(tool, camera, road_point, false)
	var lamps: Dictionary = tool._row_hover_layout
	if not _check(tool._row_settings.is_empty() and tool._row_hover_settings.get("host") == road.id
			and tool._row_hover_settings.get("kind") == "lamp" and int(lamps.get("usable", 0)) > 0
			and history.get_version() == version, "Hover did not show uncommitted lamps: " + str(tool._row_hover_settings)): return false
	await _capture("roadside-before-click")
	_send_point(tool, camera, road_point, true)
	if not _check(tool._row_layout == lamps and history.get_version() == version, "Pinning changed the road preview"): return false
	_press_key(tool, camera, KEY_ENTER)
	var lamp_row: Node3D = tool._row_source
	var lamp_settings: Dictionary = lamp_row.get_meta(Roadside.TAG)
	if not await _matches_roadside_row(lamp_row, lamps): return false
	history.undo()
	if not _check(Roadside.row(props, lamp_settings.id) == null, "Undo did not remove the lamp row"): return false
	history.redo()
	if not await _matches_roadside_row(lamp_row, lamps): return false

	var plan: Resource = tool._site.read_plan()
	var lot_id := "roadside_qa_plot"
	var lot := _roadside_plot_fixture(tool._site, plan.regions, lot_id)
	if not _check(not lot.is_empty(), "Could not create a dry island plot fixture"): return false
	var shape := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 9),
		Vector2(4, 9), Vector2(4, 6), Vector2(0, 6)])
	Site.Math.set_plot_outline(lot, shape)
	plan.regions.append(lot)
	var metadata: Array[Dictionary] = [{"node": tool._site.map, "key": Site.Plan.META, "value": plan}]
	var changes: Array[Dictionary] = []
	tool._commit_facade("Add polygon plot fixture", changes, metadata)
	var edge_point := Site.Math.plot_frame(lot) * Vector2(-0.2, 3.0)
	_focus_roadside(tool, camera, edge_point)
	tool._set_tool("lot")
	tool._select_lot_edit(lot)
	if not _check(_roadside_menu_action(tool, "Оформить край участка"), "Lot has no landscaping entry"): return false
	_choose_roadside_option(tool, "RoadsideKind", 2)
	await _frames(4)
	_send_point(tool, camera, edge_point, false)
	var trees: Dictionary = tool._row_hover_layout
	if not _check(tool._row_hover_settings.get("host") == lot_id and tool._row_hover_settings.get("edge") == 5
			and int(trees.get("usable", 0)) > 0, "The sixth edge could not be previewed: " + str(tool._row_hover_settings)): return false
	for slot: Dictionary in trees.slots:
		var local := Site.Math.plot_frame(lot).affine_inverse() * Vector2(slot.point)
		if not _check(is_equal_approx(local.x, -0.95), "Preview followed the wrong edge or entered the plot"): return false
	await _capture("roadside-trees-by-plot")
	_send_point(tool, camera, edge_point, true)
	if not _check(tool._row_layout == trees, "Pinning changed the tree preview"): return false
	_press_key(tool, camera, KEY_ENTER)
	var tree_row: Node3D = tool._row_source
	var tree_settings: Dictionary = tree_row.get_meta(Roadside.TAG)
	if not await _matches_roadside_row(tree_row, trees): return false
	_choose_roadside_option(tool, "RoadsideKind", 0)
	if not _press_route_button(tool._tools, "RoadsTool"): return false
	if not _press_route_button(tool._tools, "RoadsideTool"): return false
	if not _check(tool._row_source == tree_row and tool._row_settings.kind == "hedge",
		"Switching tools lost the existing row's draft"): return false
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(tool._row_settings == tree_settings and tree_row.get_meta(Roadside.TAG) == tree_settings,
		"Esc changed an existing row"): return false
	if not _check(_roadside_menu_action(tool, "Добавить ряд на этой линии"), "Row actions lost the current plot"): return false
	_choose_roadside_option(tool, "RoadsideKind", 0)
	if not _check(not tool._row_layout.runs.is_empty(), "Continuous hedge did not preview on the polygon edge"): return false
	_press_key(tool, camera, KEY_ENTER)
	var hedge_row: Node3D = tool._row_source
	var hedge_settings: Dictionary = hedge_row.get_meta(Roadside.TAG)
	if not await _matches_roadside_row(hedge_row, tool._row_layout): return false

	var packed := PackedScene.new()
	var path := "user://roadside_island_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "Could not save the rows"): return false
	var reopened := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var stored_props: Node3D = reopened.get_node("Map/Props")
	var valid := true
	for settings in [lamp_settings, tree_settings, hedge_settings]:
		var row := Roadside.row(stored_props, settings.id)
		valid = valid and row != null and row.get_meta(Roadside.TAG) == settings
	reopened.free()
	return _check(valid, "Reopening changed the saved row or its source edge")


func _check_authored_lake(tool: Node, scene: Node) -> bool:
	var connected := scene.get_node("ConnectedWater")
	var lake: MeshInstance3D = connected.get_node(connected.runoff_source)
	var was_visible := lake.visible
	lake.hide()
	var site: Site = tool._site
	var center := site.coords(lake.to_global(lake.get_aabb().get_center()))
	var path := site.props.get_path_to(lake)
	var found := false
	for offset in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(-2, -2)]:
		var point: Vector2 = center + offset
		var shape := Watercourse.lake_at(site, point, true)
		if shape.get("path") != path: continue
		var at := site.global_surface(point)
		var hit := Watercourse.pick_surface(site, at + Vector3.UP * 20.0, Vector3.DOWN, at, 60.0, [], true)
		found = not hit.is_empty() and is_equal_approx(hit.position.y, shape.level)
		if found: break
	lake.visible = was_visible
	return _check(found, "River tool could not pick the island's hidden authored upper lake")


func _check_asset_area(tool: Node, camera: Camera3D, scene: Node, history: UndoRedo) -> bool:
	var plan: Resource = tool._site.read_plan()
	var lot := _roadside_plot_fixture(tool._site, plan.regions, "asset_area_qa")
	if not _check(not lot.is_empty(), "Could not find a dry island area"): return false
	var frame := Site.Math.plot_frame(lot)
	var outline := frame * PackedVector2Array([Vector2(1, 1), Vector2(9, 1), Vector2(9, 8),
		Vector2(5, 6), Vector2(1, 8)])
	_focus_roadside(tool, camera, frame * Vector2(5, 4))
	tool._set_tool("roadside")
	_choose_roadside_option(tool, "RoadsideKind", 0)
	_choose_roadside_option(tool, "RoadsideTarget", 4)
	await _frames(3)
	if not _press_route_button(tool._cards, "PickRoadsideAsset"): return false
	await _frames(2)
	var picker := tool._variant_cards.find_child("EmberVisualLibraryPicker", true, false) as EmberVisualLibraryPicker
	if not _check(picker != null and picker._entries.any(func(entry: Dictionary): return entry.id == "vox_vil_lamp"),
		"The shared library is unavailable from the area tool"): return false
	if not _check(_route_control_fits(picker), "The picker extends outside the right dock: %s" % picker.get_global_rect()): return false
	picker.value_chosen.emit("vox_vil_lamp")
	var version := history.get_version()
	_send_point(tool, camera, outline[0], true)
	_send_point(tool, camera, outline[1], true)
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(tool._row_settings.is_empty() and history.get_version() == version, "Discard left an area draft behind"): return false
	for point in outline: _send_point(tool, camera, point, true)
	var spacing := tool._cards.find_child("Roadside_spacing", true, false) as SpinBox
	if not _check(spacing != null, "Asset area spacing is missing"): return false
	spacing.value = 2.0
	await _frames(3)
	var layout: Dictionary = tool._row_layout
	if not _check(layout.get("usable", 0) > 2 and history.get_version() == version,
		"Area preview did not show placements: " + str(layout.get("error", ""))): return false
	await _capture("asset-area-preview")
	var first: Vector2 = tool._row_settings.path_m[0]
	var start: Vector2 = camera.unproject_position(tool._lot_control_position(first))
	_send_mouse(tool, camera, start, true)
	var group: Node3D = tool._row_source
	if not _check(group != null and group.get_meta(Roadside.TAG).closed and tool._row_layout == layout,
		"The closing handle did not apply the preview"): return false
	var settings: Dictionary = group.get_meta(Roadside.TAG)
	if not await _matches_roadside_row(group, layout): return false
	history.undo()
	if not _check(Roadside.row(tool._site.props, settings.id) == null, "Undo did not remove the area"): return false
	history.redo()
	if not await _matches_roadside_row(group, layout): return false
	var packed := PackedScene.new()
	var path := "user://asset_area_island_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "Could not save the asset area"): return false
	var reopened := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var restored := Roadside.row(reopened.get_node("Map/Props"), settings.id)
	var valid: bool = restored != null and restored.get_meta(Roadside.TAG) == settings
	reopened.free()
	return _check(valid, "Reopening changed the saved asset identity or outline")


func _roadside_plot_fixture(site: Site, regions: Array, id: String) -> Dictionary:
	for first in [Vector2(120, 148), Vector2(128, 150), Vector2(152, 145), Vector2(126, 91),
			Vector2(178, 105), Vector2(122, 172), Vector2(138, 104), Vector2(188, 76)]:
		var result := site.make_lot_from_corners(id, regions, first, first + Vector2(10, 9), 0)
		if result.has("region"): return result.region
	return {}


func _choose_roadside_option(tool: Node, control: String, index: int) -> void:
	var field := tool._cards.find_child(control, true, false) as OptionButton
	field.select(index)
	field.item_selected.emit(index)


func _roadside_menu_action(tool: Node, title: String) -> bool:
	var popup: PopupMenu = tool._tool_dock.actions.get_popup()
	for index in popup.item_count:
		if popup.get_item_text(index) == title:
			popup.id_pressed.emit(popup.get_item_id(index))
			return true
	return false


func _focus_roadside(tool: Node, camera: Camera3D, point: Vector2) -> void:
	var at: Vector3 = tool._site.global_surface(point)
	camera.size = 23.0
	camera.look_at_from_position(at + Vector3(2, 22, 12), at)


func _matches_roadside_row(row: Node3D, layout: Dictionary) -> bool:
	var points := PackedVector3Array()
	if row.get_meta(Roadside.TAG).kind == "hedge":
		for run: PackedVector2Array in layout.runs:
			for slot: Dictionary in layout.slots:
				if slot.point == run[0]:
					points.append(slot.floor)
					break
	else:
		for slot: Dictionary in layout.slots:
			if slot.reason.is_empty(): points.append(slot.floor)
	for attempt in 120:
		var children := row.get_children(true)
		if children.size() == points.size():
			var matches := true
			for index in points.size():
				matches = matches and (children[index] as Node3D).position.is_equal_approx(points[index])
			if matches: return true
		await _frames(1)
	return _check(false, "Placed objects did not match the preview positions")


func _check_passages(tool: Node, camera: Camera3D, scene: Node, history: UndoRedo) -> bool:
	tool._set_tool("select")
	var group := tool._tools.find_child("GradePassagesTool", true, false) as Button
	if not _check(group != null and group.text == "Рельеф и проходы", "Missing the unified grade group"): return false
	group.pressed.emit()
	var labels: Array = tool._tools.find_children("*", "Button", true, false).map(func(button: Button): return button.text)
	for title in ["Площадка", "Подпорная стена", "Лестница", "Мост"]:
		if not _check(title in labels, "Missing grade tool: " + title): return false
	var props: Node3D = tool._site.props
	var wall := _island_test_wall(tool._site)
	if not _check(wall != null, "Could not start a retaining wall on the island slope"): return false
	var changes: Array[Dictionary] = [{"parent": props, "added": wall}]
	tool._commit_facade("Add the retaining wall fixture", changes)
	var fixtures := {"level": props.get_node("Площадка"), "stairs": props.get_node("ЛестницаМеждуУровнями"),
		"bridge": props.get_node("Мост"), "retaining_wall": wall}
	for kind: String in fixtures:
		if not _open_passage(tool, kind, fixtures[kind]): return false
	if not _check(tool._cards.get_children().any(func(node: Node):
			return node is Button and node.text == "Продолжить улицей"), "Selected retaining wall has no street action"): return false
	history.undo()
	if not await _check_authored_bridge_offer(tool, camera, history, fixtures.bridge): return false

	var banks := _prepare_bridge_approach_fixture(tool._site)
	var first := banks[0]
	var last := banks[1]
	var direction := first.direction_to(last)
	var head := first - 7.0 * direction
	var free_end := first - 4.0 * direction
	tool._bridge_rise = 0.0
	tool._set_tool("road")
	tool._build_road(PackedVector2Array([head, free_end]))
	var source: String = tool._selected
	if not _check(not _region(tool, source).is_empty(), "Could not make the existing approach fixture: " + tool._status.text): return false
	var focus: Vector3 = tool._site.global_surface(first.lerp(last, 0.35))
	camera.look_at_from_position(focus + Vector3(2, 25, 11), focus)
	await _frames(6)
	tool._set_tool("curve")
	_send_point(tool, camera, free_end, true)
	_send_point(tool, camera, first, true)
	_send_point(tool, camera, first.lerp(last, 0.5), false)
	if not _check(tool._try_bridge_button.is_visible_in_tree() and tool._path_existing == source,
		"Road approaching wet terrain did not offer a bridge: " + str([banks, tool._grade, tool._path_existing, tool._path_points])): return false
	var before_version := history.get_version()
	var points: PackedVector2Array = tool._path_points.duplicate()
	_send_point(tool, camera, first.lerp(last, 0.5), true)
	if not _check(tool._path_points == points and tool._try_bridge_button.is_visible_in_tree(),
		"Clicking the water lost the dry bridge entry"): return false
	await _capture("road-offers-bridge")
	_send_point(tool, camera, free_end, false)
	if not _check(tool._try_bridge_button.is_visible_in_tree(), "The bridge action disappeared on the way to the controls"): return false
	tool._try_bridge_button.pressed.emit()
	if not _check(tool._tool == "bridge" and not tool._bridge_offer.get("locked", false)
			and tool._bridge_start.link.get("road") == source and history.get_version() == before_version,
		"The wet end should keep the road staged and ask for a dry exit: " + tool._status.text): return false
	_press_key(tool, camera, KEY_ESCAPE)
	if not _check(tool._tool == "curve" and tool._path_existing == source and tool._path_points == points
			and history.get_version() == before_version, "Esc did not restore the same road draft"): return false
	tool._try_bridge_button.pressed.emit()
	_send_point(tool, camera, last, true)
	if not _check(tool._bridge_offer.get("locked", false) and tool._bridge_preview.has("stations")
			and history.get_version() == before_version, "Click on the far bank did not confirm the preview: " + tool._status.text): return false
	await _capture("bridge-with-approach")
	var links: Array = tool._bridge_preview.links.duplicate(true)
	var before_road := _region(tool, source)
	_press_key(tool, camera, KEY_ENTER)
	var built := _bridge_with_links(props, links)
	var built_road := _region(tool, source)
	if not _check(built != null and built_road.points_m == points and history.get_version() > before_version,
		"Commit did not insert a linked bridge and the dry extension: " + tool._status.text): return false
	history.undo()
	if not _check(history.get_version() == before_version and _region(tool, source) == before_road
			and _bridge_with_links(props, links) == null, "Undo did not restore road and bridge together"): return false
	history.redo()
	if not _check(_region(tool, source) == built_road and _bridge_with_links(props, links) == built,
		"Redo did not restore the linked crossing"): return false
	var packed := PackedScene.new()
	var path := "user://passages_island_%d.tscn" % OS.get_process_id()
	if not _check(packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK, "The island crossing did not save"): return false
	var reopened := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var restored := reopened.get_node_or_null(scene.get_path_to(built))
	var plan: Resource = Site.Plan.read(reopened.get_node("Map"))
	var valid: bool = restored != null and restored.get_meta(Grade.BRIDGE_LINKS) == links \
		and plan.regions[plan.index_of(source)] == built_road and plan.validation_errors().is_empty()
	reopened.free()
	return _check(valid, "Save/reopen lost bridge links, approach or valid plan")


func _open_passage(tool: Node, kind: String, owner: Node3D) -> bool:
	var meshes := owner.find_children("*", "MeshInstance3D", true, false)
	var item := {}
	if kind == "level" and meshes.is_empty():
		var level: Dictionary = owner.get_meta(Levels.TAG)
		var at: Vector3 = tool._site.global_surface(level.rect.get_center())
		var hits: Array[Dictionary] = tool._map_selection_hits(at + Vector3.UP * 30.0, Vector3.DOWN, 60.0)
		for hit in hits:
			if hit.node == owner:
				item = hit
				break
	elif not meshes.is_empty():
		item = tool._selection_owner(meshes.front(), Site.Plan.read(tool._site.map))
	if not _check(item.get("kind") == kind and item.get("node") == owner, "Selection did not identify " + kind): return false
	tool._set_tool("select")
	tool._choose_selection(item)
	var action := tool._cards.get_child(0) as Button
	action.pressed.emit()
	return _check(tool._tool == kind, "Selection did not open " + kind)


func _bridge_with_links(props: Node, links: Array) -> Node3D:
	for node in props.get_children():
		if node.get_meta(Grade.BRIDGE_LINKS, []) == links: return node
	return null


func _island_test_wall(site: Site) -> Node3D:
	for x in range(96, 115):
		for z in range(103, 112):
			var start := Vector2(x, z)
			var built := site.make_terrace_piece("retaining_wall", start, start + Vector2(2, 0), 0)
			if built.has("node"): return built.node
	return null


func _check_authored_bridge_offer(tool: Node, camera: Camera3D, history: UndoRedo, bridge: Node3D, check_layout := false) -> bool:
	var entries: Array = bridge.get_meta(Grade.BRIDGE_LINKS)
	var a := _region(tool, entries[0].road)
	var b := _region(tool, entries[1].road)
	var first := Site.Math.road_branch_frame(a, entries[0].fraction).origin
	var last := Site.Math.road_branch_frame(b, entries[1].fraction).origin
	if check_layout:
		var entry: OptionButton
		for option: OptionButton in tool._cards.find_children("*", "OptionButton", true, false):
			if option.item_count > 1 and option.get_item_text(1) == "Примыкание и перекрёсток": entry = option
		if not _check(entry != null, "Road settings do not offer Branch"): return false
		entry.select(1)
		entry.item_selected.emit(1)
		_focus_roadside(tool, camera, (first + last) * 0.5)
		camera.size = 38.0
		_send_point(tool, camera, first, false)
		_send_point(tool, camera, first, true)
		_send_point(tool, camera, last, false)
	else:
		tool._set_tool("branch")
		tool._pointer = first
		tool._road_click(first)
		tool._pointer = last
		tool._refresh_road_grade()
	if not _check(tool._try_bridge_button.is_visible_in_tree(), "No bridge action at the authored canal"): return false
	if check_layout:
		await _frames(4)
		if not _check(_route_control_fits(tool._grade_label) and _route_control_fits(tool._join_info),
			"Branch warnings are wider than their Full HD panel"): return false
		await _capture("route-bridge-offer")
	var version := history.get_version()
	tool._try_bridge_button.pressed.emit()
	if not _check(tool._tool == "bridge" and tool._bridge_preview.has("stations") and not tool._bridge_preview.has("error"),
		"The authored canal crossing cannot preview: " + tool._status.text): return false
	_press_key(tool, camera, KEY_ESCAPE)
	return _check(tool._tool == "branch" and tool._path_points.size() == 1 and history.get_version() == version,
		"Returning from the authored crossing changed it")


func _prepare_bridge_approach_fixture(site: Site) -> PackedVector2Array:
	# A second crossing with uniform dry banks isolates the unsaved road approach case.
	var center := Vector2(134, 95)
	var spacing := site.terrain.vertex_spacing
	var cells := PackedVector2Array()
	var before := PackedFloat32Array()
	var after := PackedFloat32Array()
	var first := Vector2i((center + Vector2(-15, -5)) / spacing)
	var last := Vector2i((center + Vector2(12, 5)) / spacing)
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			var cell := Vector2(x, z)
			var point := cell * spacing
			cells.append(cell)
			before.append(site.terrain.data.get_height(Vector3(point.x, 0.0, point.y)))
			after.append(4.0 if absf(point.x - center.x) < 2.5 else 6.0)
	Watercourse.apply(site.terrain, {"cells": cells, "before": before, "after": after, "spacing": spacing}, true)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.0, 9.0)
	water.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = Watercourse.WaterShader
	material.set_shader_parameter("terrain_clipmap", false)
	water.material_override = material
	water.position = Vector3(center.x, 5.0, center.y)
	site.props.add_child(water)
	water.owner = site.map.owner
	site.invalidate_crossing_surfaces()
	return PackedVector2Array([center - Vector2(5, 0), center + Vector2(5, 0)])


func _press_key(tool: Node, camera: Camera3D, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	tool.forward_input(camera, event)


func _remove_fixture_road(tool: Node, id: String) -> void:
	var plan: Resource = tool._site.read_plan()
	plan.regions.remove_at(plan.index_of(id))
	var removed: Node3D = tool._site.find_piece(Site.ROAD, id)
	var changes: Array[Dictionary] = [
		{"parent": removed.get_parent(), "added": null, "removed": removed},
	]
	tool._commit_facade("Remove previous crossing for the island fixture", changes, [
		{"node": tool._site.map, "key": Site.Plan.META, "value": plan},
	] as Array[Dictionary])


func _check_joining_ends(tool: Node, camera: Camera3D, history: UndoRedo) -> bool:
	var original := _region(tool, "road_11")
	if not _check(original.has("road_end_join"), "Missing the flat island corridor"): return false
	_remove_fixture_road(tool, original.id)
	var points: PackedVector2Array = original.points_m
	var start := points[0]
	var end := points[-1]
	var target := start.lerp(end, 0.54)
	tool._set_tool("road")
	tool._build_road(PackedVector2Array([target, start.lerp(end, 0.84)]))
	var receiver: String = tool._selected
	if not _check(not _region(tool, receiver).is_empty(), "Could not place the facing road. " + tool._status.text): return false
	var focus: Vector3 = tool._site.global_surface(target)
	camera.look_at_from_position(focus + Vector3(0, 26, 12), focus)
	await _frames(6)
	tool._set_tool("curve")
	_send_point(tool, camera, start, true)
	_send_point(tool, camera, target, false)
	var draft: Dictionary = tool._draft_road()
	var finish: Dictionary = draft.get("road_finish_join", {})
	await get_tree().create_timer(0.25).timeout
	if not _check(finish.get("host") == receiver and finish.get("fraction") == 0.0
			and tool._surface_cursor.get("kind") == "Стык концов" and not tool._surface_cursor.has("error"),
		"Facing ends did not show a ready connection: " + str([finish, tool._surface_cursor])): return false
	await _capture("road-end-preview")
	_send_point(tool, camera, target, true)
	var joined := _region(tool, tool._selected)
	if not _check(joined.get("road_end_join") == original.road_end_join and joined.get("road_finish_join") == finish
			and joined.get("points_m") == draft.points_m, "Facing roads did not join. " + tool._status.text): return false
	for action in 3: history.undo()
	return _check(_region(tool, original.id) == original, "Could not restore the original island road")


func _check_connection(tool: Node, camera: Camera3D, history: UndoRedo, original_id: String, blocked := false) -> bool:
	var original := _region(tool, original_id)
	if not _check(original.has("road_end_join") and original.has("road_finish_join"), "Missing island road " + original_id): return false
	var source: Dictionary = original.road_end_join
	var receiver: Dictionary = original.road_finish_join
	var endpoint: bool = receiver.fraction in [0.0, 1.0]
	_remove_fixture_road(tool, original_id)
	var old_points: PackedVector2Array = original.points_m
	var start := old_points[0]
	var finish := old_points[-1]
	var middle := start.lerp(finish, 0.45)
	var focus: Vector3 = tool._site.global_surface(middle)
	camera.look_at_from_position(focus + Vector3(0, 28, 12), focus)
	await _frames(6)

	tool._set_tool("select")
	var roads := tool._tools.find_child("RoadsTool", true, false) as Button
	if not _check(roads != null, "Unified Roads button missing"): return false
	roads.pressed.emit()
	var before: int = history.get_version()
	_send_point(tool, camera, start, true)
	if not _check(tool._path_existing == source.host and tool._path_reversed == (source.end == 0),
		"Clicking a free end did not start an extension. " + tool._status.text): return false
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	tool.forward_input(camera, escape)
	if not _check(tool._path_points.is_empty() and history.get_version() == before, "Esc left a draft or changed history"): return false
	_send_point(tool, camera, start, true)
	if not endpoint: _send_point(tool, camera, middle, true)
	_send_point(tool, camera, finish, false)
	var draft: Dictionary = tool._draft_road()
	var hover: Dictionary = draft.get("road_finish_join", {})
	var title: String = tool._surface_cursor.get("kind", "")
	if not _check(hover.get("host") == receiver.host and not draft.has("join_error")
			and title == ("Стык концов" if endpoint else "Т-образный стык")
			and history.get_version() == before,
		"Wrong pre-click connection " + str([hover, title, draft.get("join_error"), tool._pointer])): return false
	await get_tree().create_timer(0.25).timeout
	if blocked:
		var reason: String = tool._surface_cursor.get("error", "")
		if not _check(reason.contains("ступень"), "Steep entrance was not explained before clicking: " + reason): return false
		await _capture("road-blocked-preview")
		_send_point(tool, camera, finish, true)
		if not _check(history.get_version() == before and tool._status.text == reason, "Blocked join changed the scene or the reason"): return false
		tool.forward_input(camera, escape)
		return true
	if not _check(tool._road_support_error.is_empty(), "Unexpected grade error for " + original_id + ": " + tool._road_support_error): return false
	await _capture("road-t-preview")
	_send_point(tool, camera, finish, true)
	var id: String = tool._selected
	var connected := _region(tool, id)
	if not _check(tool._tool == "road_points" and id != source.host and connected.get("road_end_join") == source
			and connected.get("road_finish_join") == hover and connected.points_m == draft.points_m,
		"Click did not commit " + str(draft.points_m) + ". " + tool._status.text): return false
	history.undo()
	if not _check(_region(tool, id).is_empty(), "Undo did not remove the connection"): return false
	history.redo()
	if not _check(_region(tool, id) == connected, "Redo changed the connection"): return false
	var points: PackedVector2Array = connected.points_m
	var handle: Vector3 = tool._road_handle_position(points[1], null)
	var target: Vector3 = tool._site.global_surface(points[1] + Vector2(0.6, 0))
	_send_mouse(tool, camera, camera.unproject_position(handle), true)
	_send_mouse(tool, camera, camera.unproject_position(target), false, true)
	if not _check(not tool._road_drag.is_empty() and _region(tool, id) == connected,
		"Dragging a handle applied changes before release"): return false
	_send_mouse(tool, camera, camera.unproject_position(target), true, false, false)
	var moved := _region(tool, id)
	if not _check(moved.points_m[1] != points[1] and moved.points_m[0] == points[0] and moved.points_m[-1] == points[-1],
		"Moving a point changed the links or left the point unchanged. " + tool._status.text): return false
	history.undo()
	if not _check(_region(tool, id) == connected, "Undo failed for the point move"): return false
	history.redo()
	if not _check(_region(tool, id) == moved, "Redo failed for the point move"): return false

	tool._tool_dock._tabs.current_tab = ToolDock.VARIANTS
	await _frames(3)
	var variant: int = 1 - tool._site.road_style(moved) % Site.ROAD_SURFACES.size()
	var cards: Array = tool._tool_dock.variants.get_children().filter(func(child: Node): return child is Button)
	if not _check(cards.size() == 2, "Expected two covering cards in point editing"): return false
	cards[variant].pressed.emit()
	var covered := _region(tool, id)
	if not _check(covered.parameters.surface != moved.parameters.surface and covered.points_m == moved.points_m
			and covered.road_finish_join == moved.road_finish_join
			and is_instance_valid(tool._site.find_piece(Site.ROAD, id)),
		"Covering card changed the road geometry or failed to apply"): return false
	history.undo()
	if not _check(_region(tool, id) == moved, "Undo failed for the covering"): return false
	history.redo()
	if not _check(_region(tool, id) == covered, "Redo failed for the covering"): return false
	await _capture("road-joined-and-edited")
	return true


func _region(tool: Node, id: String) -> Dictionary:
	var plan: Resource = Site.Plan.read(tool._site.map)
	var index: int = plan.index_of(id)
	return plan.regions[index] if index >= 0 else {}


func _send_point(tool: Node, camera: Camera3D, point: Vector2, click: bool) -> void:
	var world: Vector3 = tool._site.global_surface(point)
	_send_mouse(tool, camera, camera.unproject_position(world), click)


func _send_mouse(tool: Node, camera: Camera3D, at: Vector2, click: bool, dragging := false, pressed := true) -> void:
	if click:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		tool.forward_input(camera, event)
	else:
		var event := InputEventMouseMotion.new()
		event.position = at
		if dragging: event.button_mask = MOUSE_BUTTON_MASK_LEFT
		tool.forward_input(camera, event)


func _check(ok: bool, message: String) -> bool:
	if not ok:
		printerr("ROAD_CONNECTIONS FAIL ", message)
		get_tree().quit(1)
	return ok


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var viewport := EditorInterface.get_base_control().get_viewport()
	viewport.get_texture().get_image().save_png(_evidence.path_join(label + ".png"))


func _frames(count: int) -> void:
	for frame in count: await get_tree().process_frame
