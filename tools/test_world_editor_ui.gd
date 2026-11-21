extends SceneTree
## UI-only regression: real controls, no authored map or terrain mutation.
const World = preload("res://addons/ember_import/ember_world_editor.gd")
const GenerationPanel = preload("res://addons/ember_import/ember_compact_terrain_generation_dialog.gd")
const Selection = preload("res://addons/ember_import/ember_compact_section_selection.gd")
const Terrain = preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
var errors: Array[String] = []

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value: errors.append(message); push_error(message)
func frames(count := 8) -> void:
	for i in count: await process_frame

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(800, 600)
	var history := UndoRedo.new()
	var world := World.new(); root.add_child(world); world.configure(null, history)
	var toolbar = world.build_toolbar(); root.add_child(toolbar)
	var sidebar = world.build_sidebar(); root.add_child(sidebar)
	# A compact native editor never registers the right dock on cold start.
	# Its workspace must enter the tree through the already attached sidebar.
	var inspector = world.inspector_panel
	var detached_dock := PanelContainer.new(); detached_dock.add_child(inspector)
	inspector.position = Vector2(600, 40); inspector.size = Vector2(302, 520)
	inspector.show(); sidebar.show()
	await frames()
	check(world._inspector_view.is_inside_tree(), "compact cold start leaves controls outside the scene tree")
	check(world._inspector_content.get_global_rect().end.x <= root.size.x + 1, "dock content escapes the visible window")
	check(world._workspace_tools_button.text == "Кисть" and world._workspace_terrain_button.text == "План", "workspace roles are not clear")
	check(world._sidebar_body.get_parent() == world._brush_settings and world._inspector_view.get_parent() == sidebar, "compact workspace remains in the clipped native dock")
	world._compact_navigation_toggle.button_pressed = true
	check(world._sidebar_body.visible, "compact navigation cannot be opened")
	check(not world._creation_controls.visible and not world.look_panel.visible, "rare creation/map-wide controls obscure the brush")
	check(world.tool_list.get_index() < world._creation_controls.get_index(), "creation precedes daily brush tools")
	world._creation_toggle.button_pressed = true
	check(world._creation_controls.visible and world._creation_toggle.text.ends_with("▾"), "creation disclosure does not open")
	world.object_shelf_toggle.button_pressed = false
	check(not world.favorites_box.visible and world.object_shelf_toggle.text.ends_with("▸"), "favorites chevron does not reflect collapse")
	world.object_shelf_toggle.button_pressed = true
	check(world.favorites_box.visible and world.object_shelf_toggle.text.ends_with("▾"), "favorites chevron does not reflect expansion")
	world._look_toggle.button_pressed = true
	await frames()
	check(world.look_panel.visible, "map-wide look settings are inaccessible")
	check(world.inspector_panel.theme.is_type_variation("WorkshopDisclosureButton", "Button"), "disclosure role has no shared style")
	var body := HFlowContainer.new(); var parent := VBoxContainer.new(); root.add_child(parent); parent.add_child(body)
	var fold = world._disclosure(parent, "Мир · избранное и последние", body, true)
	fold.button_pressed = false
	check(not body.visible and fold.text.ends_with("▸"), "library disclosure state is incorrect")
	var generation = GenerationPanel.new(); root.add_child(generation)
	generation.open_for(Rect2i(0, 0, 24, 24))
	check(not generation._back_button.visible, "ordinary generation exposes the new-section navigation")
	generation.open_for(Rect2i(24, 0, 24, 24), 1)
	check(generation._back_button.visible, "new-section generation lost its selection return")
	generation.reparent(world._terrain_workspace)
	world._show_workspace(true)
	await frames()
	check(generation._operation.size.x > 200, "generation grid leaves its controls at minimum width")
	check(generation._apply_button.get_parent().get_child(1).size.x > 40, "generation Cancel action is clipped")
	check(generation.get_global_rect().end.x <= sidebar.get_global_rect().end.x, "generation escapes compact workspace")
	var terrain := Terrain.new(); terrain.width = 384; terrain.depth = 384
	check(Selection.plan(null, Rect2i(0,0,1,1)).error == "Откройте компактную карту.", "missing-map message is unreadable")
	check(Selection.plan(terrain, Rect2i(0,0,5,1)).error.begins_with("Выберите до 4×4"), "selection size message is unreadable")
	check(Selection.plan(terrain, Rect2i(Terrain.Sections.MAX_AXIS,0,1,1)).error.begins_with("Выделение превышает"), "extent message is unreadable")
	check(Selection.plan(terrain, Rect2i(0,0,1,1)).error.begins_with("Здесь уже есть земля"), "occupied-area message is unreadable")
	root.size = Vector2i(2560, 1400)
	root.add_child(detached_dock)
	await frames()
	check(world._sidebar_body.get_parent() == world._sidebar_scroll and world._sidebar_body.visible and not world._compact_navigation_toggle.visible, "wide tool rail does not restore")
	detached_dock.queue_free(); toolbar.queue_free(); sidebar.queue_free(); parent.queue_free(); world.queue_free()
	await frames(); history.free()
	print("WORLD_EDITOR_UI ", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)
