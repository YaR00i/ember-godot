extends SceneTree
## Run in the disposable project after editor_test_map_passage.gd has saved both pairs.

const Passage = preload("res://addons/ember_import/ember_map_passage.gd")
var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ProjectSettings.globalize_path("res://").contains("ember-map-links-"):
		printerr("Use the disposable map links project.")
		quit(2)
		return
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	progress.persistence_enabled = false
	progress.restore_enabled = false
	progress.reset_new_game()
	change_scene_to_file(EmberMapTransition.scene_path("ember_village_island"))
	await scene_changed
	for id in ["map_link_qa_existing", "map_link_qa_new"]:
		if not await _walk_through(id): break
		if not await _walk_through("ember_village_island"): break
	if errors.is_empty(): print("MAP_PASSAGE_RUNTIME PASS: both saved routes, real triggers, arrivals, facing and return")
	for error in errors: printerr(error)
	quit(0 if errors.is_empty() else 1)


func _walk_through(target_id: String) -> bool:
	for frame in 12: await physics_frame
	var scene := current_scene
	var map := scene.get_node("Map") as EmberMapLoader
	var player := scene.get_node_or_null("Player") as EmberPlayer
	if player == null: return _fail("player missing in " + map.map_id)
	var exit := _exit(map, target_id)
	if exit == null: return _fail("missing exit from " + map.map_id + " to " + target_id)
	var destination := exit.target_region_id
	var outward := exit.global_basis.z.normalized()
	var gate := exit.global_position
	player.global_position = map.safe_spawn_world(gate - outward * 1.2) + Vector3.UP * 0.1
	player.velocity = Vector3.ZERO
	for frame in 18:
		await physics_frame
		if current_scene != scene: break
		player.move_and_collide(outward * 0.14)
	var deadline := Time.get_ticks_msec() + 10000
	while current_scene == scene and Time.get_ticks_msec() < deadline: await process_frame
	while current_scene == null and Time.get_ticks_msec() < deadline: await process_frame
	if current_scene == null or current_scene == scene: return _fail("walking into exit did not change scene to " + target_id)
	var arrived := current_scene
	if arrived.get("map_id") != target_id: return _fail("arrived on wrong map")
	var destination_map := arrived.get_node("Map") as EmberMapLoader
	var region := destination_map.find_region(destination)
	var arrived_player := arrived.get_node_or_null("Player") as EmberPlayer
	if region == null or arrived_player == null: return _fail("arrival point or player missing")
	var player_xz := Vector2(arrived_player.position.x, arrived_player.position.z)
	var arrival_xz := Vector2(region.global_position.x, region.global_position.z)
	if player_xz.distance_to(arrival_xz) > 0.75: return _fail("player did not use named arrival point")
	if arrived_player.interaction_forward().dot(-region.global_basis.z.normalized()) < 0.95:
		return _fail("player did not face inward on arrival")
	for frame in 12: await physics_frame
	if current_scene != arrived: return _fail("arrival immediately activated the return trigger")
	return true


func _exit(map: EmberMapLoader, target_id: String) -> EmberRegion:
	for group in map.get_node("Regions").get_children():
		var exit := group.get_node_or_null(Passage.EXIT) as EmberRegion
		if exit != null and exit.target_map_id == target_id: return exit
	return null


func _fail(message: String) -> bool:
	errors.append("MAP_PASSAGE_RUNTIME FAIL: " + message)
	return false
