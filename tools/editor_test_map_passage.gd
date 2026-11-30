@tool
extends EditorPlugin
## Enable as a fixture plugin only in a disposable ember-map-links-* project.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const EXISTING := "res://scenes/map_link_qa_existing.tscn"
const NEW := "res://scenes/map_link_qa_new.tscn"
const Passage := preload("res://addons/ember_import/ember_map_passage.gd")
var errors: Array[String] = []


func _ready() -> void:
	if ProjectSettings.globalize_path("res://").contains("ember-map-links-"):
		_run.call_deferred()


func _run() -> void:
	await _frames(20)
	var importer := get_parent().get_node_or_null("EmberImportPlugin")
	if importer == null:
		_check(false, "Ember editor plugin missing")
		_finish()
		return
	var preparation_deadline := Time.get_ticks_msec() + 60000
	while importer._editor_preparation != null and not importer._editor_preparation._complete:
		if Time.get_ticks_msec() >= preparation_deadline:
			_check(false, "editor preparation did not finish")
			_finish()
			return
		await _frames(1)
	var construction: Node = importer._native_construction
	EditorInterface.open_scene_from_path(ISLAND)
	var island := await _wait_scene(ISLAND)
	if island == null:
		_finish()
		return
	construction._toggle()
	construction._set_tool("new_map")
	_press(construction._cards, "Открыть форму создания")
	var form: Node = importer._compact_map_panel
	if form != null:
		form._id_field.text = "ember_village_island"
		form._preview_button.pressed.emit()
		_check(form.get_create_button().disabled, "creation accepted the ID of a nested scene")
	_create_map(importer, EXISTING)
	if await _wait_scene(EXISTING) == null:
		_finish()
		return
	var existing_map := Passage.map_for(EditorInterface.get_edited_scene_root())
	_check(existing_map != null, "standalone creation did not produce a Terrain3D map")
	if existing_map != null:
		var start := existing_map.get_node_or_null("Regions/Spawn") as EmberRegion
		_check(start != null and start.position.is_equal_approx(Vector3(12, 0.7, 12)),
			"24 m preview differs from native dimensions; spawn = " + str(start.position if start != null else null))
		var terrain := existing_map.authored_terrain3d as Terrain3D
		_check(not terrain.data.get_control_hole(Vector3(22, 0, 12)), "native map lost its playable edge")
		_check(terrain.data.get_control_hole(Vector3(30, 0, 12)), "native map extends past requested width")
	print("MAP_PASSAGE: standalone Terrain3D scene opened from construction")
	EditorInterface.open_scene_from_path(ISLAND)
	island = await _wait_scene(ISLAND)
	if island == null:
		_finish()
		return
	construction._toggle()
	construction._set_tool("map_passage")
	var start_point := Passage.map_for(island).spawn_world()
	_mark_end(construction, start_point + Vector3(5, 0, 0), start_point + Vector3(8, 0, 0))
	var existing_menu := construction._cards.get_child(0) as MenuButton
	if existing_menu == null:
		_check(false, "existing map picker missing")
		_finish()
		return
	existing_menu.about_to_popup.emit()
	var menu := existing_menu.get_popup()
	for index in menu.item_count:
		if menu.get_item_metadata(index) == EXISTING:
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	var existing := await _wait_scene(EXISTING)
	if existing == null:
		_finish()
		return
	_check(construction._active and construction._tool == "map_passage", "placement did not resume on destination")
	_mark_end(construction, Vector3(9, 0.5, 6), Vector3(9, 0.5, 9))
	_press(construction._cards, "Отменить переход")
	_check(_exit(existing, "ember_village_island") == null and _exit(island, "map_link_qa_existing") == null, "cancel wrote an endpoint")
	EditorInterface.open_scene_from_path(ISLAND)
	island = await _wait_scene(ISLAND)
	construction._toggle()
	construction._set_tool("map_passage")
	_mark_end(construction, start_point + Vector3(5, 0, 0), start_point + Vector3(8, 0, 0))
	construction._open_map_link_target(EXISTING, false)
	existing = await _wait_scene(EXISTING)
	_mark_end(construction, Vector3(9, 0.5, 6), Vector3(9, 0.5, 9))
	_press(construction._cards, "Создать оба перехода · Enter")
	_check_pair(island, existing, "map_link_qa_existing")
	print("MAP_PASSAGE: paired existing destination")
	_undo_redo(importer, existing, "ember_village_island")
	EditorInterface.open_scene_from_path(ISLAND)
	island = await _wait_scene(ISLAND)
	_undo_redo(importer, island, "map_link_qa_existing")
	construction._toggle()
	construction._set_tool("map_passage")
	_mark_end(construction, start_point + Vector3(-5, 0, 0), start_point + Vector3(-8, 0, 0))
	_press(construction._cards, "Создать новую Terrain3D-карту")
	_create_map(importer, NEW)
	var created := await _wait_scene(NEW)
	if created == null:
		_finish()
		return
	_check(construction._active and construction._tool == "map_passage", "placement did not resume after creating a new map")
	_mark_end(construction, Vector3(7, 0.5, 15), Vector3(10, 0.5, 15))
	_press(construction._cards, "Создать оба перехода · Enter")
	_check_pair(island, created, "map_link_qa_new")
	print("MAP_PASSAGE: paired newly created destination")
	EditorInterface.save_all_scenes()
	await _frames(8)
	var reopened_island := _read_scene(ISLAND)
	var reopened_existing := _read_scene(EXISTING)
	var reopened_created := _read_scene(NEW)
	_check_pair(reopened_island, reopened_existing, "map_link_qa_existing")
	_check_pair(reopened_island, reopened_created, "map_link_qa_new")
	reopened_island.free()
	reopened_existing.free()
	reopened_created.free()
	_finish()


func _check_pair(island: Node, target: Node, target_id: String) -> void:
	var exit := _exit(island, target_id)
	var back := _exit(target, "ember_village_island")
	if not _check(exit != null and back != null, "missing paired exit for " + target_id): return
	var from := back.get_parent().get_node(Passage.ARRIVAL) as EmberRegion
	var to := exit.get_parent().get_node(Passage.ARRIVAL) as EmberRegion
	_check(exit.target_region_id == from.region_id and back.target_region_id == to.region_id, "wrong arrival IDs")
	_check(exit.get_node_or_null("Shape") != null and back.get_node_or_null("Shape") != null, "trigger lost collision shape")


func _undo_redo(importer: EditorPlugin, scene: Node, target_id: String) -> void:
	var manager := importer.get_undo_redo()
	var history := manager.get_history_undo_redo(manager.get_object_history_id(scene))
	_check(history.undo() and _exit(scene, target_id) == null, "undo did not remove endpoint in " + scene.scene_file_path)
	_check(history.redo() and _exit(scene, target_id) != null, "redo did not restore endpoint in " + scene.scene_file_path)


func _exit(scene: Node, target_id: String) -> EmberRegion:
	if scene == null: return null
	for passage in scene.get_node("Map/Regions").get_children():
		var exit := passage.get_node_or_null(Passage.EXIT) as EmberRegion
		if exit != null and exit.target_map_id == target_id: return exit
	return null


func _mark_end(construction: Node, gate: Vector3, arrival: Vector3) -> void:
	var map: EmberMapLoader = construction._site.map
	construction._pick_map_link_point(map.safe_spawn_world(gate))
	construction._pick_map_link_point(map.safe_spawn_world(arrival))


func _create_map(importer: Node, path: String) -> void:
	var panel: Node = importer._compact_map_panel
	if not _check(is_instance_valid(panel), "creation form missing"): return
	panel._id_field.text = path.get_file().get_basename()
	panel._preview_button.pressed.emit()
	_check(not panel.get_create_button().disabled and not FileAccess.file_exists(path), "preview failed or wrote a scene")
	panel.get_create_button().pressed.emit()


func _press(parent: Node, label: String) -> void:
	for node in parent.get_children():
		if node is Button and node.text == label:
			node.pressed.emit()
			return
	_check(false, "missing button: " + label)


func _read_scene(path: String) -> Node:
	return (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()


func _wait_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		var root := EditorInterface.get_edited_scene_root()
		if root != null and root.scene_file_path == path:
			await _frames(5)
			return root
		await _frames(1)
	_check(false, "scene did not open: " + path)
	return null


func _frames(count: int) -> void:
	for frame in count: await get_tree().process_frame


func _check(value: bool, message: String) -> bool:
	if not value:
		errors.append(message)
		printerr("MAP_PASSAGE FAIL: ", message)
	return value


func _finish() -> void:
	if errors.is_empty(): print("MAP_PASSAGE PASS: island, new and existing maps, discard, both histories, save/reopen")
	get_tree().quit(0 if errors.is_empty() else 1)
