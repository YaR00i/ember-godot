extends SceneTree

const MAP := "res://scenes/ember_workshop_quarry_construction.tscn"
# Walk the real quarry routes and check body continuity and authored foot support.
const ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]
var player: EmberPlayer
var tested := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(42.0).timeout.connect(func(): quit(9))
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	progress.persistence_enabled = false
	progress.restore_enabled = false
	if change_scene_to_file(MAP) != OK:
		quit(2)
		return
	await scene_changed
	for frame in 20:
		await physics_frame
	player = current_scene.get_node("Player") as EmberPlayer
	if player.controlled_hero_id != "mira":
		quit(3)
		return
	player.camera_rig.set_process(false)
	player.camera_rig.yaw = 0.0
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("house="):
			filter = arg.trim_prefix("house=")
	for house in current_scene.get_node("Map/Props").get_children():
		var stair := house.get_node_or_null("Подход/Лестница") as StaticBody3D
		if stair == null or (not filter.is_empty() and str(house.name) != filter):
			continue
		await check_stair(house, stair)
	quit(0 if failures == 0 and tested > 0 else 1)

func check_stair(house: Node3D, stair: StaticBody3D) -> void:
	var treads: Array[CollisionShape3D] = []
	var min_z := INF
	var max_z := -INF
	for child in stair.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D and str(child.name).begins_with("Проступь"):
			treads.append(child)
			var depth: float = child.shape.size.z
			min_z = minf(min_z, child.position.z - depth * 0.5)
			max_z = maxf(max_z, child.position.z + depth * 0.5)
	if not is_finite(min_z):
		return
	var low := stair.to_global(Vector3(0, 0, min_z - 0.50))
	var high := stair.to_global(Vector3(0, 0, max_z - 0.15))
	low.y = floor_y(low)
	high.y = floor_y(high)
	player.global_position = low + Vector3.UP * 0.08
	player.reset_physics_interpolation()
	player.velocity = Vector3.ZERO
	player._mira_ground_wish = Vector3.ZERO
	player._cancel_step()
	for frame in 23:
		await physics_frame
	var visual := player._hoshi_visual
	for tread in treads:
		var surface := stair.to_global(tread.position + Vector3.UP * tread.shape.size.y * 0.5)
		var hit: Dictionary = visual._gait_ground(surface + Vector3.UP * 0.12)
		if hit.get("collider") != stair or not (hit.position as Vector3).is_equal_approx(surface):
			push_error("STAIR FEET " + str(house.name) + " " + str(tread.name) + " at " + str(hit))
			failures += 1
	await walk(stair, high, true, min_z, max_z)
	await walk(stair, low, false, min_z, max_z)
	tested += 1

func floor_y(world: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(world + Vector3.UP * 2.0, world - Vector3.UP * 2.0, player.collision_mask, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if not hit.is_empty() else world.y

func walk(stair: StaticBody3D, destination: Vector3, up: bool, min_z: float, max_z: float) -> void:
	var goal := stair.to_local(destination).z
	var direction := stair.global_basis.z * (1.0 if up else -1.0)
	var lengths := [maxf(-direction.x, 0), maxf(direction.x, 0), maxf(-direction.z, 0), maxf(direction.z, 0)]
	var active := false
	var arrived := false
	var max_idle := 0
	var idle := 0
	var max_dy := 0.0
	var max_dz := 0.0
	var free_frames := 0
	var pace := 0.75 if OS.get_cmdline_user_args().has("walk") else 1.0
	for index in ACTIONS.size():
		if lengths[index] > 0.0:
			Input.action_press(ACTIONS[index], lengths[index] * pace)
	for frame in 230:
		var old := stair.to_local(player.global_position)
		await physics_frame
		var pos := stair.to_local(player.global_position)
		var dz := absf(pos.z - old.z)
		var dy := pos.y - old.y
		var on_stair := frame > 12 and pos.z > min_z + 0.03 and pos.z < max_z - 0.17
		if on_stair:
			active = true
			idle = idle + 1 if dz < 0.012 else 0
			max_idle = maxi(max_idle, idle)
			max_dy = maxf(max_dy, absf(dy))
			max_dz = maxf(max_dz, dz)
			if not player.is_on_floor():
				free_frames += 1
		if (pos.z >= goal - 0.045 if up else pos.z <= goal + 0.045):
			arrived = true
			break
	for action in ACTIONS:
		Input.action_release(action)
	for frame in 13:
		await physics_frame
	var on_floor := player.is_on_floor()
	var max_ok := 0.045
	var pass_route := arrived and active and on_floor and max_idle <= 2 and max_dy <= max_ok and free_frames <= 2
	pass_route = pass_route and absf(player.global_position.y - destination.y) < 0.08
	if not pass_route:
		failures += 1
	print("STAIR ", "PASS " if pass_route else "FAIL ", stair.get_parent().get_parent().name, " up " if up else " down ",
		"arrived ", arrived, " idle ", max_idle, " max_dy ", snappedf(max_dy, 0.001), " max_dz ", snappedf(max_dz, 0.001),
		" airborne ", free_frames, " grounded end ", on_floor, " y error ", snappedf(absf(player.global_position.y-destination.y), 0.001))
