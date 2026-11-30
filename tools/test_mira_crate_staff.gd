extends SceneTree

var errors: Array[String] = []

var max_slip := 0.0
var max_aim := 0.0
var max_wrist := 0.0
var max_step := 0.0
var previous := Quaternion.IDENTITY
var samples := 0
var low := INF
var high := -INF

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var state := root.get_node("EmberExploreProgress") as EmberExploreState
	state.persistence_enabled = false
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	ground_shape.shape = BoxShape3D.new()
	ground_shape.shape.size = Vector3(200,2,200)
	ground_shape.position.y = -1.0
	ground.add_child(ground_shape)
	world.add_child(ground)
	var player := EmberPlayer.new()
	player.progress_state = state
	world.add_child(player)
	player.set_physics_process(false)
	player.controlled_hero_id = "mira"
	player._refresh_active_visual()
	var visual = player._hoshi_visual
	if visual == null or visual.animation_runtime == null or not player.uses_crate_magic():
		push_error("Gameplay Mira cannot lift a crate with the shared item runtime")
		quit(1)
		return
	var rt = visual.animation_runtime
	var carry := rt.Action.settings(rt.library.get_animation(&"staff_draw")) as Dictionary
	if rt.mounts.staff.holster != carry.holster or rt.mounts.staff.grip != carry.grip:
		push_error("Gameplay staff was spawned at a different mount than its draw clip")
		quit(1)
		return
	var transfers := {}
	rt.marker_reached.connect(func(marker: StringName, _clip: StringName):
		if marker in [&"grip", &"release"]:
			transfers[marker] = Vector2(rt.handoff_error_mm, rt.handoff_angle_deg))
	var kit := load("res://prefabs/items/physical_crates.tscn").instantiate() as Node3D
	var crate = kit.get_node("SmallCrate")
	kit.remove_child(crate)
	kit.free()
	world.add_child(crate)
	crate.breakable = false
	crate.global_position = player.global_position + player.interaction_forward() * player.tile_size
	crate.take(player)
	var sk: Skeleton3D = visual.skeleton
	var visible_rig := sk
	if visual.avatar.has_meta("act_preview_visual"):
		var published: Node3D = visual.avatar.get_meta("act_preview_visual")
		if published.get_meta("ember_replace_parts",visual._act_parts).is_empty():
			visible_rig = published.find_children("*","Skeleton3D",true,false)[0]
	var visible_hand := visible_rig.find_bone(rt.profile.rig.roles.rightHand)
	var phases := [false,false,false]
	var measure := func():
		if not crate.is_carried() or rt.active_id != "staff" or crate.crate_action != "lift": return
		var phase: float = crate.crate_action_phase
		if phase <= 0.0: return
		var node: Node3D = rt.mounts.staff.node
		var palm: Transform3D = visible_rig.global_transform * visible_rig.get_bone_global_pose(visible_hand) * rt.profile.grips[rt.mounts.staff.grip].frame
		var actual: Transform3D = node.global_transform * rt.profile.items.staff.primary
		var gem := node.find_child("Gem",true,false) as Node3D
		var butt := node.find_child("Butt",true,false) as Node3D
		var box: Vector3 = crate.crate_box().global_position
		var shaft := butt.global_position.direction_to(gem.global_position)
		max_slip = maxf(max_slip, 1000.0 * actual.origin.distance_to(palm.origin) / player.tile_size)
		max_aim = maxf(max_aim, rad_to_deg(shaft.angle_to(actual.origin.direction_to(box))))
		var wrist := visible_rig.get_bone_pose_rotation(visible_hand)
		var rest := visible_rig.get_bone_rest(visible_hand).basis.get_rotation_quaternion()
		max_wrist = maxf(max_wrist, rad_to_deg(wrist.angle_to(rest)))
		if samples > 0: max_step = maxf(max_step,rad_to_deg(wrist.angle_to(previous)))
		previous = wrist
		low = minf(low,box.y)
		high = maxf(high,box.y)
		phases[mini(2,int(phase*3))] = true
		samples += 1
	sk.skeleton_updated.connect(measure)
	for frame in 240: await process_frame
	sk.skeleton_updated.disconnect(measure)
	print("MIRA CRATE samples=%d phases=%s rise=%.3f m aim=%.3f deg slip=%.5f mm wrist=%.2f deg step=%.2f deg" % [samples,phases,(high-low)/player.tile_size,max_aim,max_slip,max_wrist,max_step])
	if samples < 12 or false in phases or high-low < player.tile_size*0.5 or max_aim > 4.0 or max_slip > 0.5 or max_wrist > 65.0 or max_step > 12.0:
		errors.append("lift trajectory, aim or grip outside tolerance")
	var placement: String = crate.take(player)
	if not placement.is_empty(): errors.append(placement)
	for frame in 90: await process_frame
	if crate.is_carried() or rt.aim_target.is_finite() or rt.aim_weight > 0.0:
		errors.append("placing the crate did not release the aiming arm")
	var shots := []
	visual.spell_released.connect(func(origin: Vector3,direction: Vector3): shots.append([origin,direction]))
	if not player.world_strike(): errors.append("field cast failed after placement")
	for frame in 90: await process_frame
	if shots.size() != 1: errors.append("field cast must emit exactly one projectile")
	if not visual.review_staff_transition(false): errors.append("staff could not be stowed")
	for frame in 100: await process_frame
	if not rt.active_id.is_empty(): errors.append("stow did not release the palm")
	for marker in [&"grip", &"release"]:
		var delta: Vector2 = transfers.get(marker, Vector2(INF, INF))
		print("Staff ", marker, " jump mm/deg ", delta)
		if delta.x > 5.0 or delta.y > 5.0:
			errors.append("Staff moved between authored hand and back mounts at " + str(marker))
	for error in errors: push_error(error)
	quit(0 if errors.is_empty() else 1)
