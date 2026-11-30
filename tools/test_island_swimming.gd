extends SceneTree
## Runs on the authored Island in Forward+ with an isolated OS user-data directory.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const SHORE := Vector3(63.0, 0.0, 163.0)
const DEEP_X := 53.0
const MOVE_ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]

var player: EmberPlayer
var water: Node
var contact: EmberWaterContact3D
var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var directory := "user://ember-tests/island-swimming-%d" % OS.get_process_id()
	if Fixture.prepare(self, directory).error != OK or RenderingServer.get_rendering_device() == null:
		push_error("Island swimming requires Forward+ and a writable test profile.")
		quit(2)
		return
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(2)
		return
	await scene_changed
	player = current_scene.get_node("Player") as EmberPlayer
	water = current_scene.get_node("ConnectedWater")
	contact = player.get_node("WaterContact") as EmberWaterContact3D
	var terrain := current_scene.get_node("Map/Terrain3D") as Terrain3D
	var deadline := Time.get_ticks_msec() + 20000
	while not is_instance_valid(water.runoff) and Time.get_ticks_msec() < deadline:
		await process_frame
	if not is_instance_valid(water.runoff):
		push_error("Island runoff failed to initialize.")
		quit(2)
		return
	var visual := player._hoshi_visual
	var expect_model := "--with-local-model" in OS.get_cmdline_user_args()
	check(is_instance_valid(visual) == expect_model, "unexpected character model for this profile")
	if expect_model and is_instance_valid(visual):
		check(visual.can_swim_in_trial(), "local Mira has no swim clip")
	check(player.get_node("Viz").visible != expect_model, "neutral capsule visibility")

	# Start on the dry bank of the actual Island coastline.
	place_at_bed(SHORE, terrain)
	await ticks(24)
	check(player.is_on_floor() and not contact.swimming_surface_sample().get("wet", false), "dry Terrain3D bank at %s, contact %s" % [player.global_position, contact.swimming_surface_sample()])
	var waded := false
	var swam := false
	var stroke := false
	for frame in 420:
		steer(Vector3(DEEP_X - 0.5, 0.0, SHORE.z))
		await physics_frame
		var sample := contact.swimming_surface_sample()
		waded = waded or (sample.get("wet", false) and player.is_on_floor() and not player._trial_swimming)
		swam = swam or player._trial_swimming
		stroke = stroke or (is_instance_valid(visual) and visual.motion.current_animation == &"swim_stowed")
		if player.global_position.x <= DEEP_X:
			break
	release_movement()
	check(waded, "water contact starts in the shallows before swimming")
	check(swam and player.global_position.x <= DEEP_X, "normal movement enters water and advances while swimming")
	await ticks(100)
	var point := player.global_position
	var sample := contact.swimming_surface_sample()
	var level: float = water.battle_surface_at(point)
	var bed := terrain.data.get_height(point)
	check(sample.get("wet", false) and absf(sample.get("position", Vector3.ZERO).y - level) < 0.05, "WaterContact follows the actual runoff surface")
	check(is_finite(level) and level - bed > 1.4 and absf(level - point.y - 0.8) < 0.12 and not player.is_on_floor(),
		"buoyancy stabilizes above the real Terrain3D bed")
	if expect_model:
		check(stroke and is_instance_valid(visual) and visual.motion.current_animation == &"swim_idle_stowed",
			"local Mira plays the existing stroke and idle clips")

	for frame in 420:
		steer(SHORE + Vector3(0.1, 0.0, 0.0))
		await physics_frame
		if player.global_position.x >= SHORE.x:
			break
	release_movement()
	await ticks(18)
	check(player.global_position.x >= SHORE.x - 0.05 and player.is_on_floor() and not player._trial_swimming and not contact.swimming_surface_sample().get("wet", false), "swims back onto dry Terrain3D ground")
	if expect_model and is_instance_valid(visual):
		check(not str(visual.motion.current_animation).begins_with("swim"), "returns to land animation")
	var shore := player.global_position
	var upper_lake := Vector3(72.0, 0.0, 66.0)
	place_at_bed(upper_lake, terrain)
	await ticks(150)
	var lake_sample := contact.swimming_surface_sample()
	var lake_level: float = water.battle_surface_at(upper_lake)
	check(lake_sample.get("wet", false) and lake_level > 8.0
		and absf(lake_sample.get("position", Vector3.ZERO).y - lake_level) < 0.05,
		"WaterContact sees the authored upper lake as a separate water level")
	check(player._trial_swimming and not player.is_on_floor() and absf(lake_level - player.global_position.y - 0.8) < 0.12,
		"buoyancy works in the upper lake")
	print("ISLAND_SWIMMING ", "PASS" if failures.is_empty() else "FAIL", " local_model=", expect_model,
		" waded=", waded, " swam=", swam, " stroke=", stroke, " sea=", level, " lake=", lake_level, " shore=", shore)
	quit(0 if failures.is_empty() else 1)


func place_at_bed(point: Vector3, terrain: Terrain3D) -> void:
	point.y = terrain.data.get_height(point) + 0.05
	player.global_position = point
	player.velocity = Vector3.ZERO
	current_scene.get_node("Map").bind_authored_terrain_actor(player, player.get_viewport().get_camera_3d())


func steer(target: Vector3) -> void:
	release_movement()
	var yaw := player.camera_rig.movement_yaw()
	var offset := target - player.global_position
	var axis := Vector3(offset.x, 0.0, offset.z).normalized().rotated(Vector3.UP, -yaw)
	Input.action_press(MOVE_ACTIONS[0 if axis.x < 0.0 else 1], absf(axis.x))
	Input.action_press(MOVE_ACTIONS[2 if axis.z < 0.0 else 3], absf(axis.z))


func release_movement() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
