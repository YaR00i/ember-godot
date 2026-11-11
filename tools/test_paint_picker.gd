extends SceneTree
const Creation := preload("res://addons/ember_import/ember_compact_map_creation.gd")
const WorldEditor := preload("res://addons/ember_import/ember_world_editor.gd")
const Materials := preload("res://scripts/ember_voxel_surface_materials.gd")
const Terrain := preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var fixture_path := "user://ember-paint-picker-" + str(OS.get_process_id())
	var creation := Creation.new()
	creation.scene_directory = fixture_path.path_join("scenes")
	creation.terrain_directory = fixture_path.path_join("terrain")
	if not creation.prepare_sections("paint_picker", 1, 1, 48):
		push_error(creation.error)
		quit(2)
		return
	var path := creation.commit()
	var scene := (ResourceLoader.load(path) as PackedScene).instantiate()
	scene.set_script(null)
	root.add_child(scene)
	var map := scene.get_node("Map") as EmberMapLoader
	var history := UndoRedo.new()
	var editor := WorldEditor.new()
	scene.add_child(editor)
	editor.configure(null, history)
	editor.build_toolbar()
	editor.build_sidebar()
	editor.scene = scene
	editor.map = map
	editor._target_changed(0)
	editor._category_changed(1)
	var inspector: Control = editor.inspector_panel
	root.add_child(inspector)
	inspector.position = Vector2(20, 20)
	inspector.size = Vector2(460, 780)
	inspector.show()
	check(editor.paint_picker.visible and not editor.surface_role_choice.visible, "picker visible, map settings collapsed")
	var seen := PackedStringArray()
	var stone_item := -1
	var snow_item := -1
	var original: Terrain = editor.entry.resource.working_copy()
	var stone_id := "cartoon_stone" if not "cartoon_stone" in original.palette_material_ids else "stone_relief"
	for item in editor.paint_library.item_count:
		var material_id: Variant = editor.paint_library.get_item_metadata(item)
		if material_id != null: seen.append(str(material_id))
		if material_id == stone_id: stone_item = item
		if material_id == "snow_powder": snow_item = item
	for role in Terrain.SURFACE_ROLE_IDS:
		for id in Materials.variants_for_role(role):
			check(id in seen, "existing recipe is missing: " + id)
	check(stone_item >= 0 and editor.paint_library.get_item_text(stone_item).begins_with("Камень"), "human readable stone label")
	check(snow_item >= 0 and editor.paint_library.get_item_text(snow_item) == "Снег · рыхлый", "snow base material is visible and named")
	editor.paint_library.item_selected.emit(stone_item)
	var after: Terrain = editor.entry.resource
	check(after.palette_material_ids == original.palette_material_ids + PackedStringArray([stone_id]), "new material gets its own palette entry")
	check(after.top_materials == original.top_materials and after.validation_errors().is_empty(), "prior terrain painting preserved")
	check(editor.palette.get_selected_metadata() == original.palette.size(), "new stone is selected for painting")
	history.undo()
	check(after.palette_material_ids == original.palette_material_ids, "undo adds no palette residue")
	history.redo()
	check(after.material_id_for_palette(original.palette.size()) == stone_id, "redo restores the new material")
	editor.paint_library.item_selected.emit(snow_item)
	check(after.palette_material_ids.has("snow_powder") and after.validation_errors().is_empty(), "snow base uses the existing terrain palette")
	editor.sessions.save_scene = func() -> int: return OK
	check(editor.sessions.save_all(scene), editor.sessions.error)
	var reopened := ResourceLoader.load(creation.terrain_path(), "", ResourceLoader.CACHE_MODE_IGNORE) as Terrain
	check(reopened.palette_material_ids == after.palette_material_ids, "reopen retains the new material")
	editor.paint_palette_toggle.set_pressed_no_signal(true)
	editor._tool_changed()
	check(editor.surface_role_choice.visible, "advanced map settings can be opened")
	editor.paint_picker.current_tab = 1
	check(not editor.surface_role_choice.visible, "global changes hidden while picking covers")
	check(not editor._context_tool_available() and not editor.terrain_edit_scale.visible,
		"terrain brush cannot paint while browsing covers")
	var cover_labels: Array = editor.paint_picker.get_child(1).get_children().map(func(button: Button): return button.text)
	for label in ["Мох · слой", "Ковёр листьев", "Мокрая поверхность", "Лёд", "Огонь", "Магическая кристаллизация", "Тлеющая земля", "Тлеющий грунт", "Снег"]:
		check(label in cover_labels, "cover missing: " + label)
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://ember_paint_covers_ui.png")
		await process_frame
		editor.paint_picker.current_tab = 0
		editor.paint_palette_toggle.set_pressed_no_signal(false)
		editor._tool_changed()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://ember_paint_materials_ui.png")
		await process_frame
	var toolbar: Control = editor.toolbar
	var sidebar: Control = editor.sidebar
	editor.free()
	toolbar.free()
	sidebar.free()
	inspector.free()
	await process_frame
	history.free()
	print("PAINT PICKER failures=", failures, " materials=", seen.size())
	quit(1 if failures else 0)
func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

