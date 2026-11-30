extends SceneTree
## Lake route through the normal interaction UI and the native save slot.

const SCENE := "res://scenes/ember_workshop_lake.tscn"
const NPC_PATH := "Map/Props/LakesideCivilians"
const QUEST := "lake_water_watch"
const SAVE_ROOT := "user://ember-tests/lake-civilians"
var progress: EmberExploreState
var iva: CharacterBody3D
var milen: CharacterBody3D
var player: EmberPlayer
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	progress = root.get_node("EmberExploreProgress") as EmberExploreState
	progress.storage_root = SAVE_ROOT
	progress.legacy_storage_root = SAVE_ROOT.path_join("legacy")
	progress.persistence_enabled = true
	progress.restore_enabled = true
	var loading := "--load" in OS.get_cmdline_user_args()
	if loading and not check(progress.load_slot(1), "manual slot not found in new process"): return
	if not loading and not check(progress.reset_new_game(), "fresh game could not initialize"): return
	if not check(change_scene_to_file(SCENE) == OK, "lake scene did not load"): return
	await scene_changed
	iva = current_scene.get_node(NPC_PATH + "/Iva")
	milen = current_scene.get_node(NPC_PATH + "/Milen")
	player = current_scene.get_node("Player")
	await ticks(55)
	var map: EmberMapLoader = current_scene.get_node("Map")
	if not check(is_instance_valid(map.authored_terrain3d), "lake does not use Terrain3D"): return
	if loading:
		await verify_loaded()
	else:
		await verify_fresh()
	quit(1 if failed else 0)


func verify_fresh() -> void:
	var gear := point("GearTable")
	var post := point("OldPost")
	if not check(at_xz(iva, gear) and tag(iva).contains("снасти"), "Iva did not begin at her gear"): return
	if not check(talk_to(iva) and player.interaction_ui.view_state().body.contains("снасти"), "first Iva dialogue missing"): return
	player.interaction_ui.close()
	if not check(not progress.flags.get("lake_water_watch_met", false), "canceling Iva's dialogue advanced the quest"): return
	if not check(talk_to(iva), "Iva's dialogue did not reopen after cancellation"): return
	var before := iva.global_position
	await ticks(40)
	if not check(iva.global_position == before, "Iva moved before her initial dialogue ended"): return
	player.interaction_ui.advance()
	if not check(progress.flags.get("lake_water_watch_met", false), "normal dialogue did not advance the quest"): return
	var tracker := player.quest_tracker_ui
	if not check(tracker.get("_current_direction").contains("Старая свая"), "quest direction did not follow the new activity"): return
	for tick in 330:
		if at_xz(iva, post): break
		await physics_frame
	if not check(at_xz(iva, post) and tag(iva).contains("воду"), "Iva did not reach the post: " + str(iva.global_position)): return
	await capture("civilians-water")
	if not check(await verify_pedestrian(), "Milen did not pause and resume his route"): return
	if not check(progress.save_slot(1) and FileAccess.file_exists(progress.save_path(1)), "active stage save not written"): return
	print("PASS Lake civilians runtime: stage dialogue, activity and direction change, moving conversation, obstacle wait, saved slot 1")


func verify_loaded() -> void:
	var post := point("OldPost")
	if not check(progress.flags.get("lake_water_watch_met", false) and not progress.flags.get("lake_water_watch_checked", false),
		"saved quest state was not restored"): return
	if not check(at_xz(iva, post) and tag(iva).contains("воду"), "Iva did not start at the current activity after loading"): return
	if not check(talk_to(iva) and player.interaction_ui.view_state().body.contains("зарубки"), "loaded Iva showed the wrong dialogue"): return
	await capture("civilians-water-reloaded")
	player.interaction_ui.advance()
	var quest := EmberQuestCatalog.projection(EmberQuestCatalog.definition(QUEST), progress.flags)
	if not check(quest.status == "done" and talk_to(iva)
		and player.interaction_ui.view_state().body.contains("не спадёт"), "quest did not finish or repeat dialogue played"): return
	player.interaction_ui.advance()
	if not check(await verify_pedestrian(false), "Milen's route did not recover after loading"): return
	print("PASS Lake civilians cold load: current position and dialogue, completion, repeat lines, restored pedestrian route")


func verify_pedestrian(check_obstacle := true) -> bool:
	var moving := false
	for tick in 500:
		var at := milen.global_position
		await ticks(5)
		if milen.global_position.distance_to(at) > 0.045:
			moving = true
			break
	if not moving or not talk_to(milen) or not player.interaction_ui.view_state().body.contains("свае"):
		return false
	var paused := milen.global_position
	await ticks(75)
	if not check(milen.global_position.is_equal_approx(paused), "Milen drifted during dialogue"): return false
	await capture("civilians-pedestrian-dialogue")
	player.interaction_ui.advance()
	await ticks(22)
	if not check(milen.global_position.distance_to(paused) > 0.14, "Milen did not resume after normal dialogue"): return false
	if not talk_to(milen):
		return false
	player.interaction_ui.close()
	var canceled := milen.global_position
	await ticks(22)
	if not check(milen.global_position.distance_to(canceled) > 0.14, "Milen did not resume after closing dialogue"): return false
	if not check_obstacle:
		return true
	var west := point("WalkWest")
	var east := point("WalkEast")
	var current := milen.global_position
	# Watch the next straight leg and put a temporary body ahead of the NPC.
	await ticks(10)
	var direction := signf(milen.global_position.x - current.x)
	if direction == 0.0 or absf(milen.global_position.x - west.x) < 1.1 or absf(milen.global_position.x - east.x) < 1.1:
		for tick in 500:
			await physics_frame
			current = milen.global_position
			await ticks(5)
			direction = signf(milen.global_position.x - current.x)
			if direction != 0.0 and absf(milen.global_position.x - west.x) > 1.1 \
				and absf(milen.global_position.x - east.x) > 1.1: break
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.45, 1.5, 0.8)
	shape.shape = box
	blocker.add_child(shape)
	current_scene.add_child(blocker)
	blocker.global_position = milen.global_position + Vector3(0.85 * direction, 0.72, 0)
	await ticks(80)
	var stopped := milen.global_position
	if not check(signf(blocker.global_position.x - stopped.x) == direction, "Milen crossed a solid obstacle"): return false
	await ticks(28)
	if not check(stopped.is_equal_approx(milen.global_position), "Milen crept through a closed route"): return false
	blocker.queue_free()
	await ticks(56)
	return stopped.distance_to(milen.global_position) > 0.2


func talk_to(npc: Node3D) -> bool:
	var map: EmberMapLoader = current_scene.get_node("Map")
	var landing := map.surface_floor_sample(npc.global_position + Vector3(0.0, 1.0, -0.94))
	if not landing.get("solid", false):
		return false
	player.global_position = Vector3(landing.position) + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	var area := npc.get_node("Talk") as EmberInteract
	if player._nearest() != area:
		return false
	player._try_interact()
	return player.interaction_ui.is_interacting_with(area)


func at_xz(npc: Node3D, target: Vector3) -> bool:
	return Vector2(npc.global_position.x, npc.global_position.z).distance_to(Vector2(target.x, target.z)) < 0.11


func point(anchor: String) -> Vector3:
	return (current_scene.get_node(NPC_PATH + "/" + anchor) as Marker3D).global_position


func tag(npc: Node3D) -> String:
	return (npc.get_node("Activity") as Label3D).text


func capture(id: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://" + id + ".png")


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func check(condition: bool, message: String) -> bool:
	if not condition:
		failed = true
		push_error(message)
		quit(1)
	return condition
