extends SceneTree

const MAP := "res://scenes/ember_workshop_lake.tscn"
const GATE := "Map/Props/LakeSluice"
const ROPE_CUT := "mechanism_workshop_lake_hoist_cut"
var state: EmberExploreState
var player: EmberPlayer
var gate: Node3D
var camera_yaw := 0.0
var failed := false
var saved_rope_tip := Vector3.INF

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	state = root.get_node("EmberExploreProgress") as EmberExploreState
	EmberMapTransition.enable_test_mode(state)
	state.storage_root = "user://test_workshop_lake_sluice/%d" % OS.get_process_id()
	state.set_active_hero_ids(["protagonist", "mira", "orik", "sena"], false)
	state.set_exploration_leader("mira")
	if "--gate-camera" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["protagonist", "mira"], false)
		if await open_map(): await test_gate_camera()
		quit(1 if failed else 0)
		return
	if "--fruit-tree" in OS.get_cmdline_user_args():
		if await open_map(): await test_lake_fruit_tree()
		quit(1 if failed else 0)
		return
	if "--treasure" in OS.get_cmdline_user_args():
		if await open_map(): await test_treasure()
		quit(1 if failed else 0)
		return
	if "--templates" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["mira"], false)
		state.set_exploration_leader("mira")
		if await open_map(): await test_lake_templates()
		quit(1 if failed else 0)
		return
	if "--magic-node" in OS.get_cmdline_user_args() or "--groups" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["mira"], false)
		state.set_exploration_leader("mira")
		if await open_map(): await test_lake_magic_node()
		quit(1 if failed else 0)
		return
	if "--uneven-wall" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["protagonist"], false)
		state.set_exploration_leader("protagonist")
		if await open_map(): await test_uneven_wall_breach()
		quit(1 if failed else 0)
		return
	if "--solid-wall" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["protagonist"], false)
		state.set_exploration_leader("protagonist")
		if await open_map(): await test_solid_wall_breach()
		quit(1 if failed else 0)
		return
	if "--wall" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["protagonist"], false)
		state.set_exploration_leader("protagonist")
		if await open_map(): await test_breakable_wall()
		quit(1 if failed else 0)
		return
	if "--stone-anchor" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["protagonist"], false)
		state.set_exploration_leader("protagonist")
		if await open_map(): await test_stone_anchor()
		quit(1 if failed else 0)
		return
	if "--lift" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["mira"], false)
		if await open_map(): await test_lake_lift()
		quit(1 if failed else 0)
		return
	if "--double-doors" in OS.get_cmdline_user_args():
		state.set_active_hero_ids(["mira"], false)
		if await open_map(): await test_double_doors()
		quit(1 if failed else 0)
		return
	if "--bridge" in OS.get_cmdline_user_args():
		if await open_map(): await test_lake_bridge()
		quit(1 if failed else 0)
		return
	if await open_map():
		await test_party()
	if not failed and await open_map():
		await test_solo()
	if not failed:
		await test_shot_target()
	if not failed:
		await test_gadget_logic()
	if not failed:
		await test_key_socket()
	if not failed and await open_map():
		await test_lake_bridge()
	quit(1 if failed else 0)

func test_gate_camera() -> void:
	var map := current_scene.get_node("Map") as EmberMapLoader
	if not check(is_instance_valid(map.authored_terrain3d), "camera fixture is not the Terrain3D lake"): return
	for attempt in 2:
		var rig := player.camera_rig
		var camera := rig.view_camera()
		var lift_shot := gate.get_node("GateCamera") as Area3D
		var passage_shot := gate.get_node("PassageCamera") as Area3D
		var door := gate.get_node("Door")
		var body := gate.get_node("Gate") as Node3D
		var lever := gate.get_node("OutsideLever/MechanismLeverInput")
		if not check(gate.diagnostics.is_empty() and door.openness < 0.01, "gate circuit did not start closed"): return
		var saved_door: Dictionary = gate.snapshot().nodes.filter(func(row): return row.id == "door")[0]
		check(saved_door.get("ease_door_motion", false), "mechanism snapshot lost the movement curve")
		await place_player(Vector2(83.55, -17.70))
		if not check(player._nearest() == lever, "outside lever was not the F target"): return
		var start := camera.global_transform
		var start_fov := camera.fov
		var closed_y := body.position.y
		await press_interact()
		for frame in 100:
			if rig.current_camera_zone() == lift_shot: break
			await ticks(1)
		if not check(rig.current_camera_zone() == lift_shot and door.openness < 1.0, "lever did not focus the moving gate"): return
		await ticks(8)
		var lift_pose: Transform3D = lift_shot.shot_camera().global_transform
		check(not camera.global_transform.is_equal_approx(start) and not camera.global_transform.is_equal_approx(lift_pose),
			"lift camera did not blend through an intermediate pose")
		check(body.position.y - closed_y < door.open_offset.y * door.openness, "gate lift did not ease in")
		await ticks(23)
		check(camera.global_transform.is_equal_approx(lift_pose) and door.openness > 0.1 and door.openness < 0.98,
			"first shot did not settle during the lift")
		check((-camera.global_basis.z).dot((body.global_position - camera.global_position).normalized()) > 0.95,
			"gate is outside the shot")
		if attempt == 0: await capture_frame("lake-gate-camera")
		for frame in 100:
			if rig.current_camera_zone() != lift_shot: break
			await ticks(1)
		if not check(rig.current_camera_zone() == passage_shot and door.openness >= 1.0 and gate.values.get("door", false),
			"second shot did not follow the physical fully-open signal"): return
		var passage_pose: Transform3D = passage_shot.shot_camera().global_transform
		await ticks(12)
		check(not camera.global_transform.is_equal_approx(lift_pose) and not camera.global_transform.is_equal_approx(passage_pose),
			"shot-to-shot change cut instead of blending")
		await ticks(34)
		check(rig.current_camera_zone() == passage_shot and camera.global_transform.is_equal_approx(passage_pose),
			"open passage was not held after the blend")
		if attempt == 0: await capture_frame("lake-open-passage")
		for frame in 110:
			if rig.current_camera_zone() != passage_shot: break
			await ticks(1)
		if not check(rig.current_camera_zone() == null and gate.values.get("passage_elapsed", false),
			"camera did not release after the configured hold"): return
		await ticks(15)
		check(not camera.global_transform.is_equal_approx(passage_pose) and not camera.global_transform.is_equal_approx(start)
			and is_equal_approx(rig._camera_blend_duration, passage_shot.return_seconds), "return did not use its own smooth duration")
		await ticks(40)
		check(rig.current_camera_view() == EmberFollowCamera.View.AUTO and camera.global_position.distance_to(start.origin) < 0.1
			and absf(camera.fov - start_fov) < 0.01 and door.openness >= 1.0,
			"camera return: view %s, offset %.3f, lens %.3f vs %.3f, door %.3f" % [
				rig.current_camera_view(), camera.global_position.distance_to(start.origin), camera.fov, start_fov, door.openness])
		if attempt == 0:
			state.reset_new_game()
			state.set_active_hero_ids(["protagonist", "mira"], false)
			state.set_exploration_leader("mira")
			var reopened := ResourceLoader.load(MAP, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
			if not await open_map(reopened): return
	if not failed:
		print("PASS Lake gate camera: eased lift, two blended shots, timed hold, return to Mira, saved scene reopened")

func test_party() -> void:
	var outside := gate.get_node("OutsideLever/MechanismLeverInput")
	var inside := gate.get_node("InsideLever/MechanismLeverInput")
	var anchor := outside.get_parent()
	var door = gate.get_node("Door")
	var completion: String = gate.latch_flag_key("secured")
	var followers: EmberPartyFollowers = player.party_followers
	if not check(gate.diagnostics.is_empty() and door.openness < 0.01, "closed circuit: " + str(gate.diagnostics)): return
	if not await walk_to(Vector2(79.7, -9.5)): return
	if not await walk_to(Vector2(86.4, -9.5)): return
	if not await walk_to(Vector2(86.4, -15.0)): return
	if not await walk_to(Vector2(84.1, -15.2)): return
	if not await walk_to(Vector2(84.1, -17.5)): return
	if not await walk_to(Vector2(84.0, -18.3)): return
	await walk_to(Vector2(84.0, -20.4), false)
	if not check(player.global_position.z > -19.35 and door.openness < 0.01 and not door.blocked, "approach opened the closed gate"): return
	if not await walk_to(Vector2(83.55, -17.70)): return
	if not check(player._nearest() == outside, "outside lever focus: " + str(player._nearest())): return
	await press_interact()
	await ticks(100)
	if not check(followers.holding_at(anchor) and door.openness > 0.99, "Kai never held the outside lever: " + str(player._nearest_prompt())): return
	await press_interact()
	await ticks(65)
	if not check(not followers.assigned_to(anchor) and door.openness < 0.01, "recall left the door open"): return
	await press_interact()
	await ticks(100)
	if not check(door.openness > 0.99, "reassigning Kai did not reopen"): return
	if not await walk_to(Vector2(84.0, -20.9)): return
	if not await walk_to(Vector2(84.5, -21.2)): return
	if not check(player._nearest() == inside, "inside lever focus: " + str(player._nearest())): return
	await press_interact()
	await ticks(60)
	if not check(bool(state.flags.get(completion, false)) and door.openness > 0.99 and not followers.assigned_to(anchor), "latch did not secure gate or release Kai"): return
	await capture()
	state.persistence_enabled = true
	if not check(state.save_slot(1), "could not save lake state"): return
	var fresh := EmberExploreState.new()
	fresh.storage_root = state.storage_root
	var cold_ok := fresh.load_slot(1) and bool(fresh.flags.get(completion, false))
	fresh.free()
	if not check(cold_ok and state.load_slot(1), "cold load lost the latch"): return
	if not await open_map(): return
	door = gate.get_node("Door")
	if not check(door.openness > 0.99, "latched gate closed after reopen"): return
	await place_player(Vector2(84.0, -21.5))
	if not await walk_to(Vector2(84.0, -17.8)): return
	print("PASS Lake sluice: entrance route, physical barrier, F hold/recall, cross, latch, save and return after reopen")
	state.persistence_enabled = false
	state.flags.erase(completion)
	state.flags.erase("mechanism_workshop_lake_sluice_inside")
	state.set_active_hero_ids(["mira"], false)

func test_solo() -> void:
	var crate := gate.get_node("Crate")
	var plate := gate.get_node("LoadPlate") as Area3D
	var door = gate.get_node("Door")
	if not check(state.active_hero_ids == ["mira"] and door.openness < 0.01, "solo fixture must start closed"): return
	var hanging_at: Vector3 = crate.global_position
	if not check(crate.freeze and not crate.can_pick_up(), "the rope did not hold the crate"): return
	state.persistence_enabled = true
	if not check(state.save_slot(2) and state.load_slot(2), "could not reload before cutting"): return
	if not await open_map(): return
	crate = gate.get_node("Crate")
	plate = gate.get_node("LoadPlate")
	door = gate.get_node("Door")
	await ticks(100)
	if not check(crate.freeze and not crate.can_pick_up() and crate.global_position.is_equal_approx(hanging_at), "uncut suspension did not restore"): return
	if not await cut_hoist(): return
	state.set_active_hero_ids(["mira"], false)
	if not check(not crate.can_pick_up(), "falling crate was immediately interactable"): return
	await ticks(190)
	if not check(crate.can_pick_up() and crate.global_position.y < hanging_at.y - 0.5, "crate did not land and become interactable"): return
	await capture("crate-landed")
	if not await test_tow(): return
	if not await test_wrapped_retreat(): return
	# Continue the separate plate route from the saved post-cut state.
	if not check(state.load_slot(3), "could not reload the cut rope before the plate route"): return
	if not await open_map(): return
	crate = gate.get_node("Crate")
	plate = gate.get_node("LoadPlate")
	door = gate.get_node("Door")
	await ticks(100)
	var restored_rope := gate.get_node("Rope")
	if not check(restored_rope.is_available() and restored_rope._loose_tip.distance_to(saved_rope_tip) < 0.12,
		"free end was not restored: saved %s, actual %s, crate %s, available %s" % [
			saved_rope_tip, restored_rope._loose_tip, crate.global_position, restored_rope.is_available()]): return
	var crate_at: Vector3 = crate.global_position
	await place_player(Vector2(crate_at.x - 0.35, crate_at.z - 0.23))
	if not check(player._nearest() == crate.get_node("Pickup"), "crate focus: %s; player %s; crate %s; available %s" % [
		player._nearest(), player.global_position, crate.global_position, crate.can_pick_up()]): return
	await press_interact()
	await ticks(95)
	if not check(crate.is_carried(), "F did not pick up crate"): return
	if not check(restored_rope._detached_hook.is_finite(), "picking up crate did not untie the rope"): return
	var plate_at := Vector2(plate.global_position.x, plate.global_position.z)
	var body_size: Vector3 = crate.crate_box().shape.size
	var depth := body_size.z * 0.5 + player.tile_size * 0.31 if player.uses_crate_animation() else player.tile_size * 1.5
	if not await walk_to(plate_at + Vector2(0.0, depth + 0.7)): return
	if not await walk_to(plate_at + Vector2(0.0, depth), true, 0.06): return
	await press_interact()
	await ticks(180)
	if not check(not crate.is_carried() and door.openness > 0.99, "placed crate did not open gate: crate=%s plate=%s prompt=%s" % [crate.global_position, plate.global_position, player._nearest_prompt()]): return
	var placed_at: Vector3 = crate.global_position
	if not check(state.save_slot(2) and state.load_slot(2), "could not reload the solved spillway"): return
	if not await open_map(): return
	crate = gate.get_node("Crate")
	door = gate.get_node("Door")
	await ticks(65)
	if not check(state.flags.get(ROPE_CUT, false) and gate.get_node("Rope").collision_layer == 0
		and crate.global_position.distance_to(placed_at) < 0.18 and door.openness > 0.99, "reload lost the cut, crate position or open gate"): return
	await place_player(Vector2(84.0, -17.9))
	if not await walk_to(Vector2(84.0, -17.9)): return
	if not await walk_to(Vector2(84.0, -21.4)): return
	print("PASS Lake spillway: uncut reload, sword cut, physical fall, F pickup/place, plate and solved reload")
	await capture("spillway-restored")
	if not await test_mechanism_reset(hanging_at): return
	# Reuse the solved slot for the remaining route, independently of the reset.
	state.restore_enabled = false
	if not check(state.load_slot(2), "mechanism reset overwrote the solved manual slot"): return
	state.persistence_enabled = false
	state.world_items.erase("workshop_lake_sluice_crate")
	if not await open_map(): return
	door = gate.get_node("Door")
	if not check(door.openness < 0.01, "bypass fixture must start closed"): return
	await place_player(Vector2(83.6, -17.5))
	if not await walk_to(Vector2(81.1, -17.8)): return
	if not await walk_to(Vector2(81.1, -21.1)): return
	if not await walk_to(Vector2(83.9, -21.3)): return
	if not check(door.openness < 0.01, "bypass opened the gate"): return
	if not await walk_to(Vector2(84.5, -21.2)): return
	var inside := gate.get_node("InsideLever/MechanismLeverInput")
	if not check(player._nearest() == inside, "latch unreachable from bypass"): return
	await press_interact()
	await ticks(60)
	if not check(door.openness > 0.99, "solo latch did not open the gate"): return
	if not await walk_to(Vector2(84.0, -17.8)): return
	print("PASS Lake sluice: hillside bypass, solo latch and return")

func test_mechanism_reset(hanging_at: Vector3) -> bool:
	const CRATE_ID := "workshop_lake_sluice_crate"
	const OTHER_FLAG := "workshop_lake_shore_walk_stone"
	state.remove_meta(EmberMapTransition.LOCATION_TEST_MODE)
	state.restore_enabled = true
	state.set_flag(OTHER_FLAG, true, false)
	var latch: String = gate.latch_flag_key("secured")
	state.set_flag(latch, true, false)
	var manual_checksum := FileAccess.get_sha256(state.save_path(2))
	var menu := current_scene.get_node("CanvasLayer/ExplorePauseUI") as EmberExplorePauseMenu
	menu.open_menu()
	var button := menu.find_child("ExploreResetMechanisms", true, false) as Button
	if not check(button != null and button.is_visible_in_tree() and paused, "reset missing from regular pause menu"): return false
	await capture_frame("reset-mechanisms-menu")
	button.pressed.emit()
	if not check(current_scene == null, "reset did not reload the lake"): return false
	await scene_changed
	gate = current_scene.get_node(GATE)
	player = current_scene.get_node("Player") as EmberPlayer
	await ticks(60)
	var rope := gate.get_node("Rope")
	var crate := gate.get_node("Crate")
	if not check(not paused and current_scene.scene_file_path == MAP and gate.openness < 0.01,
		"reset did not resume at the closed spillway"): return false
	if not check(rope.collision_layer == 4 and crate.freeze and not crate.can_pick_up()
		and crate.global_position.is_equal_approx(hanging_at), "reset did not restore the hanging crate and cuttable rope"): return false
	if not check(FileAccess.get_sha256(state.save_path(2)) == manual_checksum, "reset modified the manual save"): return false
	if not check(state.load_autosave() and state.flags.get(OTHER_FLAG, false)
		and not state.flags.has(ROPE_CUT) and not state.flags.has(ROPE_CUT + "_end")
		and not state.flags.has(ROPE_CUT + "_untied") and not state.flags.has(latch)
		and not state.world_items[CRATE_ID].has("carrierHeroId"), "autosave did not preserve the scoped reset"): return false
	if not await open_map(): return false
	crate = gate.get_node("Crate")
	if not check(gate.openness < 0.01 and crate.freeze and not crate.can_pick_up()
		and crate.global_position.is_equal_approx(hanging_at), "fresh autosave reload lost the reset"): return false
	print("PASS Lake mechanism reset: normal pause menu, closed gate, uncut rope and hanging crate, autosave reload and untouched manual slot")
	return true

func cut_hoist() -> bool:
	state.set_active_hero_ids(["mira", "protagonist"], false)
	if not check(state.set_exploration_leader("protagonist"), "could not choose Kai for the sword hit"): return false
	await place_player(Vector2(87.21, -15.00))
	if not await walk_to(Vector2(87.21, -15.45), true, 0.08): return false
	await capture("rope-before-cut")
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	attack.pressed = true
	root.push_input(attack)
	for frame in 60:
		if state.flags.get(ROPE_CUT, false):
			var rope := gate.get_node("Rope")
			if not check(rope._release_path.size() >= 4, "cut erased the rope instead of releasing it over the beam"): return false
			var initial: Vector3 = rope._release_path[0]
			var first_guide: Vector3 = rope._release_path[1]
			var last_guide: Vector3 = rope._release_path[2]
			await ticks(12)
			if not check(rope._release_slide > 0.1 and not rope._release_path.is_empty(), "cut end did not travel over the guide"): return false
			await capture_frame("rope-sliding-over-beam")
			await ticks(36)
			var length_to_exit := initial.distance_to(first_guide) + first_guide.distance_to(last_guide)
			if not check(rope._release_slide > length_to_exit, "cut end never passed the far side of the beam"): return false
			print("PASS Lake beam release: falling crate drew the cut end past both guide points")
			return true
		await physics_frame
	return check(false, "melee did not cut rope at %s from %s facing %s" % [
		gate.get_node("Rope/BodyShape").global_position, player.global_position, player.interaction_forward()])

func test_tow() -> bool:
	var rope := gate.get_node("Rope")
	var crate := gate.get_node("Crate")
	if not check(gate.get_node_or_null("TowRope") == null and rope.is_available(), "the same cut rope must expose one free end"): return false
	var tip: Vector3 = rope._loose_tip
	saved_rope_tip = tip
	var hook: Vector3 = rope._hook()
	var away := Vector2(0.2, 1.0).normalized()
	var at := Vector2(tip.x, tip.z)
	var limit: float = rope._usable_length()
	if not check(absf(limit + rope._stub_length - 5.0) < 0.005 and absf(rope._drawn_length - limit) < 0.03, "cut rope did not conserve five metres"): return false
	var slack: PackedVector3Array = rope._slack_points
	if not check(slack.size() >= 16, "ground slack has no simulated segments"): return false
	var ground_contacts := 0
	var max_segment := 0.0
	for i in range(1, slack.size() - 1):
		var height: float = slack[i].y - rope._ground_point(slack[i]).y
		if absf(height) < 0.05: ground_contacts += 1
		max_segment = maxf(max_segment, slack[i].distance_to(slack[i - 1]))
	if not check(ground_contacts >= 6 and max_segment < 0.22, "ground contact/segment stretch regression: %s, %s" % [ground_contacts, max_segment]): return false
	print("PASS Lake slack: ", slack.size(), " simulated points; ", ground_contacts, " near ground; longest link ", max_segment, " m")
	if not check(state.save_slot(3), "could not save loose end"): return false
	await place_player(at + away * 0.24)
	if not check(player._nearest() == rope._handle, "tow handle out of reach: " + str(player._nearest())): return false
	await press_interact()
	if not check(rope.held_by(player), "F did not grab tow rope"): return false
	var before: Vector3 = crate.global_position
	if not await walk_to(at + away * 1.15): return false
	if not check(crate.global_position.distance_to(before) < 0.12, "slack rope moved the load"): return false
	await capture("one-rope-slack")
	crate.freeze = true
	await walk_to(at + away * 8.0, false)
	var fixed_length: float = rope._path_length(rope._rope_path(rope._start_point(), rope._hook()))
	if not check(absf(fixed_length - limit) < 0.08, "frozen load exceeded rope length: %s vs %s" % [fixed_length, limit]): return false
	crate.freeze = false
	crate.sleeping = false
	var pull_target := Vector2(player.global_position.x, player.global_position.z) + away * 0.95
	await walk_to(pull_target, false)
	if not check(crate.global_position.distance_to(before) > 0.35, "taut rope did not move the physical crate: %s" % crate.global_position): return false
	await capture("one-rope-taut")
	await press_interact()
	if not check(not rope.held_by(player), "F did not release tow rope"): return false
	print("PASS Lake one rope: retained cut end, five metres total, slack payout, fixed-load limit and physical pull")
	return true

func test_wrapped_retreat() -> bool:
	var rope := gate.get_node("Rope")
	var crate := gate.get_node("Crate") as RigidBody3D
	# Keep the load stationary to isolate payout while the same stone still
	# blocks the straight hand-to-hook line.
	crate.freeze = true
	crate.global_transform = Transform3D(Basis.IDENTITY, Vector3(91.25, 4.05, -15.15))
	await place_player(Vector2(87.2, -15.15))
	crate.global_transform = Transform3D(Basis.IDENTITY, Vector3(91.25, 4.05, -15.15))
	rope.grab(player)
	if not check(rope.held_by(player), "could not set up the held rope by the stone"): return false
	await walk_to(Vector2(86.2, -15.15), false)
	await ticks(10)
	if not check(not rope._contact_path.contacts.is_empty() and rope._slack_points.is_empty(),
		"rope never went taut around the stone"): return false
	var bend: Vector3 = rope._contact_path.contacts[-1]
	await capture("wrapped-taut")
	if not await walk_to(Vector2(88.20, -15.15), true, 0.08): return false
	await ticks(90)
	if not check(not rope._contact_path.contacts.is_empty(), "retreat left the obstructed side of the stone"): return false
	var lowest := INF
	var highest := -INF
	for point: Vector3 in rope._last_rendered:
		if absf(point.x - bend.x) <= 0.18:
			lowest = minf(lowest, point.y)
			highest = maxf(highest, point.y)
	if not check(highest < bend.y - 0.20 and is_finite(lowest),
		"slack rope stayed at the stone's taut bend height: %s vs %s" % [highest, bend.y]): return false
	var points: PackedVector3Array = rope._last_rendered
	var length_error := absf(rope._path_length(points) - rope._usable_length())
	if not check(length_error < 0.05, "wrapped slack changed the length by %.3f m" % length_error): return false
	var rock := current_scene.get_node("Map/Props/TowStones/WestStone") as StaticBody3D
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	var space := player.get_world_3d().direct_space_state
	for i in range(1, points.size()):
		query.from = points[i - 1]
		query.to = points[i]
		var hit := space.intersect_ray(query)
		if not check(hit.get("collider") != rock, "slack passed through stone, link %d %s -> %s at %s normal %s" % [i, query.from, query.to, hit.get("position"), hit.get("normal")]): return false
	await capture("wrapped-slack")
	await walk_to(Vector2(86.2, -15.15), false)
	await ticks(10)
	var length: float = rope._path_length(rope._rope_path(rope._start_point(), rope._hook()))
	if not check(not rope._contact_path.contacts.is_empty() and absf(length - rope._usable_length()) < 0.08
		and rope._slack_points.is_empty(), "taking up slack failed to restore the wrapped length limit"): return false
	await press_interact()
	if not check(not rope.held_by(player), "could not release the wrapped rope"): return false
	print("PASS Lake wrapped rope: slack dropped %.2f m at the stone, then became taut again" % (bend.y - highest))
	return true

func test_shot_target() -> void:
	state.set_active_hero_ids(["mira"], false)
	state.set_exploration_leader("mira")
	var props := current_scene.get_node("Map/Props")
	var circuit := props.get_node("LakeSignal")
	var receiver := props.get_node("SignalTarget/MechanismRole_hit/ShotZone") as Area3D
	var lamp := props.get_node("SignalLamp") as MeshInstance3D
	var aim: Vector3 = receiver.staff_aim_point()
	await place_player(Vector2(85.7, -15.5))
	player._interaction_forward = Vector3.FORWARD
	if not check(player.uses_trial_staff() and player._visible_staff_target() == receiver and circuit.diagnostics.is_empty(),
		"the player could not aim at the lake target"): return
	if not check(not player._resolve_world_strike(player.global_position.direction_to(aim)) and not circuit.values.get("lamp", false),
		"a melee strike triggered the projectile-only target"): return

	var origin := player.global_position + Vector3.UP * 0.9
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.8, 1.6, 0.25)
	blocker.add_child(shape)
	props.add_child(blocker)
	blocker.global_position = origin.lerp(aim, 0.50)
	await ticks(5)
	if not check(player._visible_staff_target() != receiver, "staff aimed at a target through a wall"): return
	await fire_test_bolt(origin, origin.direction_to(aim))
	if not check(not circuit.values.get("lamp", false), "a projectile passed through the wall"): return
	blocker.queue_free()
	await ticks(5)
	await fire_test_bolt(origin, origin.direction_to(aim + Vector3.RIGHT * 1.5))
	if not check(not circuit.values.get("lamp", false), "a missed projectile turned on the lamp"): return

	var shot := InputEventMouseButton.new()
	shot.button_index = MOUSE_BUTTON_LEFT
	shot.pressed = true
	root.push_input(shot)
	for i in 150:
		if circuit.values.get("lamp", false): break
		await physics_frame
	if not check(circuit.values.get("hit", false) and circuit.values.get("lamp", false)
		and lamp.material_override.emission_enabled, "Mira's normal cast did not light the signal lamp"): return
	await capture_frame("lake-signal-hit")
	await ticks(35)
	if not check(not circuit.values.get("hit", false) and circuit.values.get("lamp", false),
		"the target pulse or hold timer failed"): return
	await ticks(210)
	if not check(not circuit.values.get("lamp", false) and not lamp.material_override.emission_enabled,
		"the signal lamp did not switch off"): return
	print("PASS Lake signal target: Mira cast, blocked shot, miss, pulse, timed lamp")

func test_gadget_logic() -> void:
	var props := current_scene.get_node("Map/Props")
	var circuit := props.get_node("LakeSignal")
	var target := props.get_node("SignalTarget/MechanismRole_hit/ShotZone")
	var count_lamp := props.get_node("SignalCountLamp") as MeshInstance3D
	var reset_lamp := props.get_node("SignalResetLamp") as MeshInstance3D
	var aim: Vector3 = target.staff_aim_point()
	await place_player(Vector2(85.7, -15.5))
	var origin := player.global_position + Vector3.UP * 0.9
	for hit in [2, 3]:
		await fire_test_bolt(origin, origin.direction_to(aim))
		if not check(circuit.counter_progress.get("counter", Vector2i.ZERO).x == hit
			and count_lamp.material_override.emission_enabled == (hit == 3), "counter did not register one pulse per shot"): return
	await place_player(Vector2(85.7, -13.7))
	if not check(circuit.values.get("presence", false) and not reset_lamp.material_override.emission_enabled,
		"presence or on-delay reacted incorrectly on entry"): return
	await place_player(Vector2(85.7, -15.5))
	await ticks(80)
	if not check(count_lamp.material_override.emission_enabled and not reset_lamp.material_override.emission_enabled,
		"a brief crossing reset the counter"): return
	await place_player(Vector2(85.7, -13.7))
	await ticks(80)
	if not check(circuit.values.get("delay", false) and not count_lamp.material_override.emission_enabled
		and reset_lamp.material_override.emission_enabled, "holding the zone did not reset the counter"): return
	await capture_frame("lake-gadgets-reset")
	await place_player(Vector2(85.7, -15.5))
	if not check(not reset_lamp.material_override.emission_enabled, "the delay stayed active after exit"): return
	await fire_test_bolt(origin, origin.direction_to(aim))
	if not check(circuit.counter_progress.get("counter", Vector2i.ZERO).x == 1, "the counter did not rearm"): return
	print("PASS Lake gadgets: real projectile pulses, presence, delayed reset and rearm")

func fire_test_bolt(origin: Vector3, direction: Vector3) -> void:
	var bolt := preload("res://scripts/ember_staff_projectile.gd").new()
	bolt.launch(player.tile_size, player.get_rid(), direction, null, player._staff_projectile_hit.bind("mira"))
	current_scene.add_child(bolt)
	bolt.global_position = origin
	await ticks(48)

func test_key_socket() -> void:
	const KEY := "lake_sluice_key"
	var props := current_scene.get_node("Map/Props")
	var circuit := props.get_node("LakeKeyCircuit")
	var seat := props.get_node("KeySocket/Seat") as Marker3D
	var socket := seat.get_node("SocketInteraction") as EmberInteract
	var lamp := props.get_node("KeySocket/SocketLamp") as MeshInstance3D
	var flag: String = circuit.socket_flag_key("socket")
	var key := props.get_node("SluiceKeyPickup") as RigidBody3D
	var front := Vector2(seat.global_basis.z.x, seat.global_basis.z.z).normalized()
	var at := Vector2(seat.global_position.x, seat.global_position.z)
	var approach := at + front * 0.37 + front.orthogonal() * 0.20
	await place_player(approach)
	if not check(player._nearest() == socket and not circuit.values.get("socket", false), "empty socket unavailable"): return
	await press_interact()
	if not check(not state.flags.has(flag) and socket.prompt().begins_with("Нужен"), "empty backpack triggered socket"): return
	await place_player(Vector2(key.global_position.x, key.global_position.z) + Vector2(0.42, 0.0))
	if not check(player._nearest() == key.get_node("Pickup"), "key not reachable for normal pickup"): return
	player._try_interact()
	if not check(int(state.inventory.get(KEY, 0)) == 1, "physical pickup did not put the key in the backpack"): return
	await place_player(at - front * 0.40)
	if not check(player._nearest() != socket, "socket is reachable from behind the plate"): return
	await place_player(approach)
	await press_interact()
	if not check(socket.has_node("InsertedItem") and int(state.inventory.get(KEY, 0)) == 1, "insertion skipped the hand phase"): return
	await ticks(11)
	await capture_frame("lake-socket-in-hand")
	# An interruption before the item seats leaves the backpack intact.
	state.combat_party_locked = true
	await ticks(3)
	state.combat_party_locked = false
	if not check(not socket.has_node("InsertedItem") and int(state.inventory.get(KEY, 0)) == 1 and not state.flags.has(flag),
		"cancelled insertion consumed the key"): return
	await press_interact()
	await ticks(22)
	await capture_frame("lake-socket-insertion")
	await ticks(35)
	var inserted := socket.get_node_or_null("InsertedItem") as Node3D
	if not check(inserted != null and inserted.global_transform.is_equal_approx(seat.global_transform)
		and state.flags.get(flag) == KEY and int(state.inventory.get(KEY, 0)) == 0 and lamp.material_override.emission_enabled,
		"key did not seat exactly, transfer from inventory, and drive the lamp"): return
	await capture_frame("lake-socket-installed")
	await press_interact()
	if not check(socket.get_node("InsertedItem") == inserted, "repeat F duplicated the key"): return

	state.persistence_enabled = true
	state.restore_enabled = true
	if not check(state.save_slot(0) and state.load_slot(0), "could not save or reload the inserted key"): return
	if not await open_map(): return
	circuit = current_scene.get_node("Map/Props/LakeKeyCircuit")
	seat = current_scene.get_node("Map/Props/KeySocket/Seat")
	socket = seat.get_node("SocketInteraction")
	inserted = socket.get_node_or_null("InsertedItem") as Node3D
	if not check(inserted != null and inserted.global_transform.is_equal_approx(seat.global_transform)
		and circuit.values.get("socket", false) and int(state.inventory.get(KEY, 0)) == 0, "reopen lost the item or signal"): return
	var menu := current_scene.get_node("CanvasLayer/ExplorePauseUI") as EmberExplorePauseMenu
	menu.open_menu()
	var button := menu.find_child("ExploreResetMechanisms", true, false) as Button
	button.pressed.emit()
	if not check(current_scene == null, "socket reset did not reload map"): return
	await scene_changed
	await ticks(45)
	socket = current_scene.get_node("Map/Props/KeySocket/Seat/SocketInteraction")
	if not check(not socket.has_node("InsertedItem") and not state.flags.has(flag) and int(state.inventory.get(KEY, 0)) == 1
		and not current_scene.has_node("Map/Props/SluiceKeyPickup"), "reset duplicated or lost the key"): return
	print("PASS Lake key socket: missing key, physical pickup, facing, hand phase, cancellation, exact seat, signal, reopen, reset refund")

func test_lake_bridge() -> void:
	state.set_active_hero_ids(["mira"], false)
	state.set_exploration_leader("mira")
	var circuit := current_scene.get_node("Map/Props/LakeBridge")
	var deck := circuit.get_node("Deck") as AnimatableBody3D
	var stop := circuit.get_node("DeckStop") as Marker3D
	var slide := circuit.get_node("DeckSlide") as Marker3D
	var support := circuit.get_node("SupportGuide") as Node3D
	var support_stop := circuit.get_node("SupportStop") as Marker3D
	var support_start := support.global_position
	var passage := circuit.get_node("Gate") as AnimatableBody3D
	var ball := circuit.get_node("Ball") as RigidBody3D
	var start := deck.global_transform
	var closed := passage.position
	var ball_start := ball.position
	var release := circuit.get_node("ReleaseLever/MechanismLeverInput") as EmberInteract
	player.global_position = circuit.to_global(Vector3(-0.95, 0.72, 0.18))
	player.velocity = Vector3.ZERO
	player.party_followers.reset_to_leader()
	await ticks(15)
	if not check(circuit.diagnostics.is_empty() and player._nearest() == release and not circuit.values.get("gate", false),
		"bridge circuit, entrance or release lever unavailable"): return
	var contacted := {"receiver": false}
	var receiver := circuit.get_node("Receiver")
	ball.body_entered.connect(func(body):
		if body == receiver: contacted.receiver = true
	)
	await press_interact()
	if not check(circuit.values.get("release", false), "normal F did not release the ball"): return

	var hit_tick := -1
	var reached_tick := -1
	var ball_travel := 0.0
	var moving_capture := false
	var passed_turn := false
	var parallel := false
	var waited_for_support := false
	for tick in 520:
		await physics_frame
		ball_travel = maxf(ball_travel, ball.position.x - ball_start.x)
		var seated := deck.global_transform.is_equal_approx(stop.global_transform)
		var support_seated := support.global_transform.is_equal_approx(support_stop.global_transform)
		if absf(deck.global_position.x - slide.global_position.x) < 0.01 and absf(deck.global_position.y - slide.global_position.y) < 0.015:
			passed_turn = true
		if not seated and deck.global_position.x > start.origin.x + 0.25 and support.global_position.y > support_start.y + 0.01:
			parallel = true
		if seated and not support_seated: waited_for_support = true
		var contact: bool = circuit.values.get("contact", false)
		if contact and hit_tick < 0:
			hit_tick = tick
		if not seated or not support_seated:
			if not check(passage.position.is_equal_approx(closed) and not circuit.values.get("gate", false),
				"passage opened before the bridge reached the marker"): return
			if not moving_capture and hit_tick >= 0 and tick > hit_tick + 55:
				moving_capture = true
				var obstruction := PhysicsRayQueryParameters3D.create(
					circuit.to_global(Vector3(1, 1.3, 0)), circuit.to_global(Vector3(3, 1.3, 0)), 1)
				var hit := deck.get_world_3d().direct_space_state.intersect_ray(obstruction)
				if not check(hit.get("collider") == passage, "the moving bridge did not physically block passage"): return
				await capture_frame("lake-bridge-moving")
		if seated and reached_tick < 0: reached_tick = tick
		if hit_tick < 0 and not check(deck.global_transform.is_equal_approx(start),
			"bridge moved before ball contact"): return
		if circuit.component("gate").openness >= 0.999 and circuit.values.get("gate", false):
			break
	if not check(contacted.receiver and ball_travel > 5.5 and hit_tick >= 0 and reached_tick > hit_tick + 100
		and moving_capture and passed_turn and parallel and waited_for_support and circuit.values.get("ready", false)
		and circuit.component("gate").openness >= 0.999,
		"bridge state: collision %s, travel %.2f, impact %d, seated %d, moving %s, gate %.2f" % [contacted.receiver, ball_travel, hit_tick, reached_tick, moving_capture, circuit.component("gate").openness]): return

	var deck_height := deck.global_position.y + 0.1
	if not await walk_to(Vector2(98.6, -7.82)): return
	if not check(player.is_on_floor() and absf(player.global_position.y - deck_height) < 0.08,
		"the player did not cross onto the actual bridge deck"): return
	await capture_frame("lake-bridge-crossing")
	if not await walk_to(Vector2(101.2, -7.82)): return
	if not check(player.is_on_floor(), "bridge exit did not reach the far landing"): return
	if not await open_map(): return
	await ticks(230)
	circuit = current_scene.get_node("Map/Props/LakeBridge")
	if not check(circuit.values.get("ready", false) and circuit.component("gate").openness >= 0.999,
		"completed bridge did not return from saved circuit flags"): return
	if not check(current_scene._reset_mechanisms() == OK, "bridge mechanism reset failed"): return
	await scene_changed
	player = current_scene.get_node("Player") as EmberPlayer
	await ticks(80)
	circuit = current_scene.get_node("Map/Props/LakeBridge")
	if not check(not circuit.values.get("memory", false) and not circuit.values.get("gate", false)
		and circuit.get_node("Ball").position.x < -2.5 and circuit.get_node("Deck").global_transform.is_equal_approx(start),
		"reset did not return the ball, deck and passage to the start"): return
	print("PASS Lake bridge: F release, physical contact, two-stage deck, parallel support, completion join, playable crossing, reopen and reset")

func test_double_doors() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeDoubleDoors")
	var left := circuit.get_node("LeftLeaf") as AnimatableBody3D
	var right := circuit.get_node("RightLeaf") as AnimatableBody3D
	var left_start := left.position
	var right_start := right.position
	var lever := circuit.get_node("Lever/MechanismLeverInput")
	var left_corner := circuit.get_node("LeftSlide") as Marker3D
	var right_corner := circuit.get_node("RightSlide") as Marker3D
	var left_stop := circuit.get_node("LeftStop") as Marker3D
	var right_stop := circuit.get_node("RightStop") as Marker3D
	await place_player(Vector2(99.0, -0.9))
	if not check(circuit.diagnostics.is_empty() and left.position.is_equal_approx(left_start)
		and right.position.is_equal_approx(right_start), "the double-door circuit must start closed"): return
	if not check(door_barrier(circuit, -0.6) == left and door_barrier(circuit, 0.6) == right,
		"both closed leaves should physically block the doorway"): return
	await capture_frame("lake-double-doors-closed")
	if not await walk_to(Vector2(97.35, -1.02)): return
	if not check(player._nearest() == lever, "the double-door lever was not in reach"): return
	await press_interact()
	if not check(circuit.values.get("lever", false), "F did not trigger the double doors"): return
	await ticks(28)
	if not check(left.position.x < left_start.x - 0.35 and right.position.x > right_start.x + 0.35
		and is_equal_approx(left.position.y, left_start.y) and is_equal_approx(right.position.y, right_start.y),
		"the two doors must slide apart before descending"): return
	await capture_frame("lake-double-doors-slide")
	await ticks(50)
	if not check(is_equal_approx(left.position.x, left_corner.position.x) and is_equal_approx(right.position.x, right_corner.position.x)
		and left.position.y < left_corner.position.y and right.position.y < right_corner.position.y
		and left.position.y > left_stop.position.y and right.position.y > right_stop.position.y
		and not circuit.values.left and not circuit.values.right, "both leaves should descend only after sliding, with completion still off"): return
	await capture_frame("lake-double-doors-descend")
	await ticks(65)
	if not check(left.global_transform.is_equal_approx(left_stop.global_transform) and right.global_transform.is_equal_approx(right_stop.global_transform)
		and circuit.values.left and circuit.values.right and door_barrier(circuit, -0.6) == null and door_barrier(circuit, 0.6) == null,
		"both actions must finish and the passage must clear"): return
	if not await walk_to(Vector2(99.0, -0.92)): return
	if not await walk_to(Vector2(99.0, -3.75)): return
	if not check(player.is_on_floor(), "the player did not cross the open doorway"): return
	await capture_frame("lake-double-doors-crossing")
	state.persistence_enabled = true
	if not check(state.save_slot(4), "could not save the double-door lever state"): return
	var cold := EmberExploreState.new()
	cold.storage_root = state.storage_root
	var key: String = circuit.lever_flag_key("lever")
	var restored: bool = cold.load_slot(4) and cold.flags.get(key, false)
	cold.free()
	if not check(restored and state.load_slot(4), "cold load lost the double-door lever state"): return
	if not await open_map(): return
	circuit = current_scene.get_node("Map/Props/LakeDoubleDoors")
	await ticks(140)
	if not check(circuit.values.lever and circuit.values.left and circuit.values.right and door_barrier(circuit, 0.6) == null,
		"the doors did not reopen from the saved lever state"): return
	await place_player(Vector2(97.35, -1.02))
	if not check(player._nearest() == circuit.get_node("Lever/MechanismLeverInput"), "the restored lever was not in reach"): return
	await press_interact()
	await ticks(140)
	if not check(not circuit.values.lever and door_barrier(circuit, -0.6) == circuit.get_node("LeftLeaf")
		and door_barrier(circuit, 0.6) == circuit.get_node("RightLeaf"), "the lever did not close both doors again"): return
	print("PASS Lake double doors: one F lever, mirrored horizontal travel, vertical descent, collision and player crossing, save/reopen and close again")


func door_barrier(circuit: Node3D, x: float) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(
		circuit.to_global(Vector3(x, 1.1, 0.65)), circuit.to_global(Vector3(x, 1.1, -0.65)), 1)
	return circuit.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func test_lake_lift() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeLift")
	var platform := circuit.get_node("Platform") as AnimatableBody3D
	var ledge := circuit.get_node("Ledge") as StaticBody3D
	var stop := circuit.get_node("UpperStop") as Marker3D
	var start := platform.global_position
	await place_player(Vector2(105.0, 4.69))
	if not await walk_to(Vector2(104.58, 2.67)): return
	if not check(circuit.diagnostics.is_empty() and player._nearest() == circuit.get_node("Lever/MechanismLeverInput"),
		"lift circuit or lever unavailable: %s" % str(circuit.diagnostics)): return
	await press_interact()
	if not check(circuit.values.lever and not circuit.values.boarding_time and platform.global_position.is_equal_approx(start),
		"the lift did not wait for boarding"): return
	if not await walk_to(Vector2(105.0, 1.30)): return
	await ticks(45)
	if not check(player.is_on_floor() and player_support(platform) and platform.global_position.is_equal_approx(start),
		"the player did not board before lift movement: %s" % str(player.global_position)): return
	await capture_frame("lake-lift-boarding")
	var initial_player_height := player.global_position.y
	var initial_offset := player.global_position - platform.global_position
	var riding_ticks := 0
	var captured := false
	for i in 385:
		await physics_frame
		var gain := platform.global_position.y - start.y
		if gain > 0.15 and gain < 2.7:
			riding_ticks += 1
			if not check(player.is_on_floor() and absf(player.global_position.y - initial_player_height - gain) < 0.085
				and Vector2(player.global_position.x - platform.global_position.x - initial_offset.x,
					player.global_position.z - platform.global_position.z - initial_offset.z).length() < 0.06,
				"the player detached or drifted: floor=%s player=%s platform=%s initial offset=%s" % [player.is_on_floor(), player.global_position, platform.global_position, initial_offset]): return
			if gain > 1.65 and not captured:
				captured = true
				await capture_frame("lake-lift-riding")
		if circuit.values.lift: break
	if not check(riding_ticks >= 120 and circuit.values.lift and platform.global_transform.is_equal_approx(stop.global_transform)
		and player_support(platform), "the lift did not carry the player to the upper stop"): return
	if not await walk_to(Vector2(105.0, -1.48)): return
	await ticks(6)
	if not check(player.is_on_floor() and player_support(ledge) and absf(player.global_position.y - (circuit.global_position.y + 2.99)) < 0.07,
		"the player did not walk off onto the ledge: %s" % str(player.global_position)): return
	await capture_frame("lake-lift-ledge")
	if not check(current_scene._reset_mechanisms() == OK, "could not reset the lake lift"): return
	await scene_changed
	await ticks(65)
	circuit = current_scene.get_node("Map/Props/LakeLift")
	platform = circuit.get_node("Platform") as AnimatableBody3D
	if not check(not circuit.values.lever and not circuit.values.lift and platform.global_position.is_equal_approx(start),
		"reset did not return the lift to the lower stop"): return
	print("PASS Lake lift: F, boarding delay, physical ride without input, upper stop, walk off onto ledge and reset")


func player_support(expected: CollisionObject3D) -> bool:
	var point := player.global_position
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.13, point - Vector3.UP * 0.16, 1, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == expected


func test_stone_anchor() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeStoneAnchor")
	var stone := circuit.get_node("Stone") as StaticBody3D
	var rope := circuit.get_node("Rope") as Area3D
	var crate := circuit.get_node("Crate") as RigidBody3D
	var suspended_at := crate.global_position
	var stone_shape := stone.get_node("BodyShape") as CollisionShape3D
	if not check(circuit.diagnostics.is_empty() and not circuit.values.broken and crate.freeze
		and not crate.can_pick_up() and not stone_shape.disabled and rope.collision_layer == 0,
		"stone anchor must start intact and hold its load: %s" % str(circuit.diagnostics)): return
	await place_player(Vector2(111.85, 3.42))
	if not await walk_to(Vector2(111.85, 0.86), true, 0.1): return
	await capture_frame("lake-stone-anchor-intact")
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	attack.pressed = true
	root.push_input(attack)
	for frame in 65:
		await physics_frame
		if circuit.values.release: break
	attack.pressed = false
	root.push_input(attack)
	if not check(stone.is_destroyed() and circuit.values.broken and circuit.values.release and rope._cut
		and is_zero_approx(rope._stub_length) and rope._release_path.size() >= 4 and not crate.can_pick_up(),
		"the sword hit did not release the anchored span through the graph: %s; player %s" % [circuit.values, player.global_position]): return
	var effects := get_nodes_in_group("ember_world_break_effects")
	if not check(effects.size() == 1 and effects[0]._parts.size() == 6, "stone did not split into six pieces"): return
	await ticks(21)
	if not check(rope._release_slide > 0.05 and stone_shape.disabled and not stone.get_node("Visual").visible,
		"release slide %.3f, shape disabled %s, crate %s frozen %s" % [rope._release_slide, stone_shape.disabled, crate.global_position, crate.freeze]): return
	await capture_frame("lake-stone-anchor-fracture")
	await ticks(155)
	if not check(crate.can_pick_up() and crate.global_position.y < suspended_at.y - 0.55 and rope._loose_tip.is_finite(),
		"the crate did not fall and land: %s -> %s" % [suspended_at, crate.global_position]): return
	state.persistence_enabled = true
	if not check(state.save_slot(5) and state.load_slot(5), "could not reload the broken anchor"): return
	if not await open_map(): return
	circuit = current_scene.get_node("Map/Props/LakeStoneAnchor")
	stone = circuit.get_node("Stone")
	crate = circuit.get_node("Crate")
	rope = circuit.get_node("Rope")
	if not check(stone.is_destroyed() and circuit.values.release and rope._cut and is_zero_approx(rope._stub_length)
		and crate.can_pick_up() and crate.global_position.y < suspended_at.y - 0.55
		and get_nodes_in_group("ember_world_break_effects").is_empty(),
		"reload did not restore the broken stone and grounded load"): return
	var at := crate.global_position
	await place_player(Vector2(at.x + 0.57, at.z + 0.10))
	if not check(player._nearest() == crate.get_node("Pickup"),
		"the dropped crate was not in reach: %s" % str(player._nearest())): return
	await press_interact()
	await ticks(100)
	if not check(crate.is_carried(), "F did not pick up the dropped crate"): return
	await capture_frame("lake-stone-anchor-pickup")
	if not check(current_scene._reset_mechanisms() == OK, "could not reset the stone anchor"): return
	await scene_changed
	await ticks(65)
	circuit = current_scene.get_node("Map/Props/LakeStoneAnchor")
	stone = circuit.get_node("Stone")
	crate = circuit.get_node("Crate")
	rope = circuit.get_node("Rope")
	if not check(not stone.is_destroyed() and not rope._cut and crate.freeze and not crate.can_pick_up()
		and crate.global_position.is_equal_approx(suspended_at), "reset did not rebuild the anchor and suspended load"): return
	print("PASS Lake stone anchor: sword hit, six fragments, graph release over ledge, crate falls, reload, F pickup and reset")


func test_breakable_wall() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeBreakableWall")
	var section := circuit.get_node("WallSection") as StaticBody3D
	var bound: Node = circuit.component("broken_wall").binding(circuit.component("broken_wall").target_path)
	var wall_shape := section.get_node("Shape") as CollisionShape3D
	if not check(bound != null and circuit.diagnostics.is_empty() and section.visible and not wall_shape.disabled
		and wall_obstruction(circuit, 0.0) == section, "wall must start intact and block the central passage"): return
	await place_player(Vector2(118.5, 2.42))
	await walk_to(Vector2(118.5, 0.3), false)
	if not check(player.global_position.z > 1.27, "player walked through the intact wall"): return
	await capture_frame("lake-breakable-wall-intact")
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	attack.pressed = true
	root.push_input(attack)
	for frame in 65:
		await physics_frame
		if circuit.values.broken_wall: break
	attack.pressed = false
	root.push_input(attack)
	await ticks(6)
	var effects := get_nodes_in_group("ember_world_break_effects")
	if not check(bound.is_destroyed() and circuit.values.broken_wall and wall_shape.disabled and not section.visible
		and effects.size() == 1 and effects[0]._parts.size() == 10,
		"normal hit did not break the selected wall section into its stones: %s" % [circuit.values]): return
	if not check(wall_obstruction(circuit, 0.0) == null and wall_obstruction(circuit, -1.92) == circuit.get_node("LeftWall")
		and wall_obstruction(circuit, 1.92) == circuit.get_node("RightWall"), "destruction did not isolate the selected section"): return
	await capture_frame("lake-breakable-wall-fragments")
	if not await walk_to(Vector2(118.5, -0.42)): return
	if not check(player.is_on_floor(), "player did not walk through the breach"): return
	await capture_frame("lake-breakable-wall-crossing")
	state.persistence_enabled = true
	state.restore_enabled = true
	if not check(state.save_slot(6) and state.load_slot(6), "could not save and load the breached wall"): return
	if not await open_map(): return
	circuit = current_scene.get_node("Map/Props/LakeBreakableWall")
	if not check(circuit.values.broken_wall and wall_obstruction(circuit, 0.0) == null
		and wall_obstruction(circuit, 1.92) == circuit.get_node("RightWall")
		and get_nodes_in_group("ember_world_break_effects").is_empty(), "load did not restore the breach without replaying the fracture"): return
	await place_player(Vector2(118.5, 2.42))
	if not await walk_to(Vector2(118.5, -0.42)): return
	if not check(current_scene._reset_mechanisms() == OK, "could not reset the wall mechanism"): return
	await scene_changed
	await ticks(65)
	circuit = current_scene.get_node("Map/Props/LakeBreakableWall")
	if not check(not circuit.values.broken_wall and wall_obstruction(circuit, 0.0) == circuit.get_node("WallSection"),
		"reset did not restore the wall and its collision"): return
	print("PASS Lake wall: normal hit, ten masonry fragments, isolated collision, player crossing, saved breach and reset")


func wall_obstruction(circuit: Node3D, x: float, height := 1.0) -> Object:
	var ray := PhysicsRayQueryParameters3D.create(
		circuit.to_global(Vector3(x, height, 1.1)), circuit.to_global(Vector3(x, height, -1.1)), 1)
	return circuit.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func test_solid_wall_breach() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeSolidWall")
	var wall := circuit.get_node("SolidWall") as StaticBody3D
	var component: Node = circuit.component("solid_wall_breach")
	var section: Node = component.binding(component.target_path)
	if not check(section != null and circuit.diagnostics.is_empty() and wall_obstruction(circuit, 0.0) == wall
		and wall_obstruction(circuit, 2.1) == wall, "the unbroken wall must be one continuous collider"): return
	var remainder := section.get_parent().get_node("WallRemainder") as StaticBody3D
	await place_player(Vector2(126.3, 2.4))
	await walk_to(Vector2(126.3, 0.3), false)
	if not check(player.global_position.z > 1.32, "the player walked through intact wall"): return
	await capture_frame("lake-solid-wall-intact")
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	attack.pressed = true
	root.push_input(attack)
	for frame in 65:
		await physics_frame
		if circuit.values.solid_wall_breach: break
	attack.pressed = false
	root.push_input(attack)
	await ticks(7)
	var effects := get_nodes_in_group("ember_world_break_effects")
	if not check(section.is_destroyed() and circuit.values.solid_wall_breach and effects.size() == 1
		and effects[0]._parts.size() >= 3, "strike did not release fragments from the selected area"): return
	if not check(wall_obstruction(circuit, 0.0) == null and wall_obstruction(circuit, -2.1) == remainder
		and wall_obstruction(circuit, 2.1) == remainder and wall_obstruction(circuit, 0.0, 2.32) == remainder,
		"opening did not preserve both sides and the lintel"): return
	await capture_frame("lake-solid-wall-fragments")
	if not await walk_to(Vector2(126.3, -0.45)): return
	if not check(player.is_on_floor(), "the player did not make it across the breach"): return
	await ticks(75)
	await capture_frame("lake-solid-wall-crossing")
	state.persistence_enabled = true
	state.restore_enabled = true
	if not check(state.save_slot(7) and state.load_slot(7), "could not save and load the solid wall breach"): return
	if not await open_map(): return
	circuit = current_scene.get_node("Map/Props/LakeSolidWall")
	if not check(circuit.values.solid_wall_breach and wall_obstruction(circuit, 0.0) == null
		and wall_obstruction(circuit, 2.1) != null and wall_obstruction(circuit, 0.0, 2.32) != null
		and get_nodes_in_group("ember_world_break_effects").is_empty(), "load did not restore only the breach"): return
	await place_player(Vector2(126.3, 2.4))
	if not await walk_to(Vector2(126.3, -0.45)): return
	if not check(current_scene._reset_mechanisms() == OK, "could not reset the breach"): return
	await scene_changed
	await ticks(65)
	circuit = current_scene.get_node("Map/Props/LakeSolidWall")
	if not check(not circuit.values.solid_wall_breach and wall_obstruction(circuit, 0.0) == circuit.get_node("SolidWall"),
		"reset did not restore the full wall"): return
	print("PASS Lake solid wall: local breach, remaining sides and lintel, walking before/after load, reset")


func test_uneven_wall_breach() -> void:
	var path := "Map/Props/LakeUnevenWall"
	var circuit := current_scene.get_node(path)
	var wall := circuit.get_node("StoneWall") as StaticBody3D
	var partition := wall.get_node("WallPartition")
	var ids := []
	for block in circuit.components():
		if block.kind == "destroyed": ids.append(block.component_id)
	if not check(ids.size() == 2 and circuit.diagnostics.is_empty(), "expected two valid breach cards"): return
	var left_id: String = ids[0]
	var right_id: String = ids[1]
	var left_x := 133.22
	var right_x := 136.16
	var samples := [Vector2(-2.87, 1.0), Vector2(0.0, 1.0), Vector2(2.88, 1.0), Vector2(0.0, 2.46)]
	var preserved := []
	for sample in samples: preserved.append(wall_hit(circuit, sample.x, sample.y))
	if not check(preserved.all(func(hit): return hit.get("collider") == wall)
		and wall_obstruction(circuit, -1.48) == wall and wall_obstruction(circuit, 1.46) == wall,
		"both selected areas must start in the same intact wall"): return
	if not await hit_lake_breach(left_x, circuit, left_id): return
	if not check(not circuit.values[right_id] and wall_obstruction(circuit, -1.48) == null
		and wall_obstruction(circuit, 1.46) == partition.get_node(NodePath(right_id))
		and preserved_wall(circuit, samples, preserved), "the first strike changed the other area or surrounding wall"): return
	await capture_frame("lake-two-breaches-first")
	if not await walk_to(Vector2(left_x, -0.45)): return

	state.persistence_enabled = true
	state.restore_enabled = true
	if not check(state.save_slot(8) and state.load_slot(8), "could not reload the first breach"): return
	if not await open_map(): return
	circuit = current_scene.get_node(path)
	partition = circuit.get_node("StoneWall/WallPartition")
	if not check(circuit.values[left_id] and not circuit.values[right_id]
		and wall_obstruction(circuit, -1.48) == null
		and wall_obstruction(circuit, 1.46) == partition.get_node(NodePath(right_id))
		and preserved_wall(circuit, samples, preserved), "reload changed the independent first breach"): return
	if not await hit_lake_breach(right_x, circuit, right_id): return
	if not check(circuit.values[left_id] and wall_obstruction(circuit, -1.48) == null
		and wall_obstruction(circuit, 1.46) == null and preserved_wall(circuit, samples, preserved),
		"the second strike closed the earlier breach or changed the surrounding wall"): return
	if not await walk_to(Vector2(right_x, -0.45)): return
	if not check(state.save_slot(9) and state.load_slot(9), "could not reload both breaches"): return
	if not await open_map(): return
	circuit = current_scene.get_node(path)
	if not check(circuit.values[left_id] and circuit.values[right_id]
		and preserved_wall(circuit, samples, preserved)
		and get_nodes_in_group("ember_world_break_effects").is_empty(), "load did not restore both breaches and surrounding stone"): return
	for x in [left_x, right_x]:
		await place_player(Vector2(x, 2.48))
		if not await walk_to(Vector2(x, -0.45)): return
		if not check(player.is_on_floor(), "player did not walk through the loaded breach"): return
	await capture_frame("lake-two-breaches-loaded")
	if not check(current_scene._reset_mechanisms() == OK, "could not reset both breaches"): return
	await scene_changed
	await ticks(65)
	circuit = current_scene.get_node(path)
	wall = circuit.get_node("StoneWall")
	if not check(not circuit.values[left_id] and not circuit.values[right_id]
		and wall_obstruction(circuit, -1.48) == wall and wall_obstruction(circuit, 1.46) == wall,
		"reset did not restore both pieces"): return
	print("PASS Lake two breaches: independent sword hits, one-open and two-open reload, remaining wall, crossing both and reset")


func hit_lake_breach(x: float, circuit: Node3D, id: String) -> bool:
	await place_player(Vector2(x, 2.48))
	await walk_to(Vector2(x, 0.25), false)
	if not check(player.global_position.z > 1.32, "an intact section did not stop the player"): return false
	var attack := InputEventMouseButton.new()
	attack.button_index = MOUSE_BUTTON_LEFT
	attack.pressed = true
	root.push_input(attack)
	for frame in 65:
		await physics_frame
		if circuit.values.get(id, false): break
	attack.pressed = false
	root.push_input(attack)
	await ticks(8)
	return check(circuit.values.get(id, false) and not get_nodes_in_group("ember_world_break_effects").is_empty(),
		"normal sword strike did not break %s from %s" % [id, player.global_position])


func preserved_wall(circuit: Node3D, samples: Array, original: Array) -> bool:
	var remainder := circuit.get_node("StoneWall/WallPartition/Remainder")
	for i in samples.size():
		var hit := wall_hit(circuit, samples[i].x, samples[i].y)
		if hit.get("collider") != remainder or hit.position.distance_to(original[i].position) > 0.015:
			return false
	return true


func wall_hit(circuit: Node3D, x: float, height: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(
		circuit.to_global(Vector3(x, height, 1.1)), circuit.to_global(Vector3(x, height, -1.1)), 1)
	return circuit.get_world_3d().direct_space_state.intersect_ray(ray)


func test_lake_fruit_tree() -> void:
	const TREE := "Map/Props/LakesideAppleTree"
	var tree := current_scene.get_node(TREE) as Area3D
	var fruit := tree.get_node("HangingFruit") as Node3D
	var apple := tree.get_node("ApplePickup") as RigidBody3D
	var apple_id: String = apple.pickup_id
	var dropped_flag: String = tree.dropped_flag_id
	var inventory_before := int(state.inventory.get("apple", 0))
	var hanging_y := fruit.global_position.y
	if not check(fruit.visible and not apple.visible and apple.freeze and not state.flags.get(dropped_flag, false),
		"Terrain3D tree does not start with a hanging fruit"): return
	if not check(state.set_exploration_leader("protagonist"), "could not select Kai"): return
	await place_player(Vector2(tree.global_position.x, tree.global_position.z + 1.38))
	player._interaction_forward = Vector3.FORWARD
	var visual := tree.get_node("Tree/Mesh") as MeshInstance3D
	var mesh := visual.mesh
	var shape := (tree.get_node("Tree/Collision/Shape") as CollisionShape3D).shape
	await capture_frame("lake-tree-before")
	await hit_tree()
	var saw_fall := false
	var saw_sway := false
	for i in 180:
		await physics_frame
		if apple.visible and apple.linear_velocity.y < -0.2: saw_fall = true
		var sway: Variant = visual.get_instance_shader_parameter("tree_hit_sway")
		if sway is Vector4 and Vector2(sway.x, sway.y).length() > 0.001: saw_sway = true
		if saw_fall and apple.sleeping: break
	if not check(state.flags.get(dropped_flag, false) and not fruit.visible and saw_fall and saw_sway
		and apple.global_position.y < hanging_y - 2.4, "normal Kai strike did not animate the crown and drop the original apple: %s" % apple.global_position): return
	if not check(visual.mesh == mesh and (tree.get_node("Tree/Collision/Shape") as CollisionShape3D).shape == shape, "tree hit rebuilt mesh or physics"): return
	if not check(int(state.inventory.get("apple", 0)) == inventory_before and state.world_items[apple_id].count == 1, "apple granted before pickup"): return
	await capture_frame("lake-tree-fallen")
	state.persistence_enabled = true
	if not await cold_load_tree(1): return
	tree = current_scene.get_node(TREE)
	apple = tree.get_node_or_null("ApplePickup") as RigidBody3D
	if not check(apple != null and apple.visible and apple.global_position.y < hanging_y - 2.4
		and not tree.get_node("HangingFruit").visible, "fallen apple moved back to the branch on reload"): return
	state.set_exploration_leader("protagonist")
	await place_player(Vector2(tree.global_position.x, tree.global_position.z + 1.38))
	player._interaction_forward = Vector3.FORWARD
	var apple_instance := apple.get_instance_id()
	await hit_tree()
	if not check(apple.get_instance_id() == apple_instance and state.world_items[apple_id].count == 1
		and tree.world_hit_feedback() == "Листва покачнулась", "a second strike released another fruit"): return
	var pickup := apple.get_node("Pickup/Shape") as CollisionShape3D
	var at := pickup.global_position
	await place_player(Vector2(at.x, at.z + 0.10))
	if not check(player._nearest() == apple.get_node("Pickup"),
		"F missed apple: focus %s, player %s, pickup %s, visible %s, group %s" % [player._nearest(), player.global_position,
			pickup.global_position, apple.visible, apple.get_node("Pickup").is_in_group("ember_interact")]): return
	await press_interact()
	if not check(int(state.inventory.get("apple", 0)) == inventory_before + 1
		and state.world_items[apple_id].count == 0, "F did not collect one apple"): return
	if not await cold_load_tree(2): return
	tree = current_scene.get_node(TREE)
	state.set_exploration_leader("protagonist")
	await place_player(Vector2(tree.global_position.x, tree.global_position.z + 1.38))
	player._interaction_forward = Vector3.FORWARD
	await hit_tree()
	await ticks(55)
	if not check(not tree.get_node("HangingFruit").visible and not is_instance_valid(tree.get_node_or_null("ApplePickup"))
		and int(state.inventory.get("apple", 0)) == inventory_before + 1 and state.world_items[apple_id].count == 0,
		"strike on a reloaded tree duplicated the collected fruit"): return
	print("PASS Lake apple tree: reused crown sway and item physics, Kai strike, F pickup, both cold loads, no duplicate")


func hit_tree() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event)
	await ticks(3)
	event.pressed = false
	root.push_input(event)


func cold_load_tree(slot: int) -> bool:
	state.restore_enabled = true
	if not check(state.save_slot(slot), "tree save failed"): return false
	var loaded := EmberExploreState.new()
	loaded.storage_root = state.storage_root
	var ok := loaded.load_slot(slot)
	if ok: state.adopt_loaded_save(loaded)
	loaded.free()
	if not check(ok, "tree cold load failed"): return false
	return await open_map()


func test_treasure() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeMagicNode")
	var chest := circuit.get_node("TreasureChest") as EmberRegion
	var hinge := chest.get_node("Hinge") as Node3D
	var marker := circuit.get_node("InspectSeal") as Marker3D
	if not check(marker.can_visit(state), "unsolved seal did not advertise its interest point"): return
	var followers := player.party_followers as EmberPartyFollowers
	await place_player(Vector2(139.0, 7.4))
	if not await walk_to(Vector2(141.0, 7.4)): return
	var visitor: Node3D
	var actors := followers.combat_world_actors()
	var parked := {}
	for step in 480:
		await physics_frame
		if step == 180:
			for actor: Node3D in actors.values():
				parked[actor] = actor.global_position
		for actor: Node3D in actors.values():
			if Vector2(actor.global_position.x, actor.global_position.z).distance_to(Vector2(marker.global_position.x, marker.global_position.z)) > 0.23:
				continue
			if not check(visitor == null or visitor == actor, "a second companion visited the seal"): return
			visitor = actor
		if visitor != null:
			break
	if not check(visitor != null, "no one walked over to the seal from %s, followers %s" % [player.global_position, followers.view_state()]): return
	if not check(actors.size() == 3 and parked.size() == 3, "invalid party fixture"): return
	for actor: Node3D in actors.values():
		if actor != visitor and not check(actor.global_position.distance_to(parked[actor]) < 0.36, "a second companion left the group"): return
	await capture_frame("lake-chest-companion")
	if not await walk_to(Vector2(139.0, 9.8)): return
	await ticks(85)
	if not check(visitor.global_position.distance_to(player.global_position) < 2.55
		and visitor.global_position.distance_to(marker.global_position) > 1.4, "visitor did not catch up after the player left: %s" % visitor.global_position): return
	print("PASS Lake interest: one companion visits the seal, the other two stay, then the visitor catches up")

	await place_player(Vector2(147.45, 5.06))
	if not check(not chest.chest_is_accessible() and magic_gate_hit(circuit), "chest should start behind a closed physical gate"): return
	var coin_before := int(state.inventory.get("coin", 0))
	await press_interact()
	if not check(chest.activate() == "Сундук за решёткой", "closed chest did not give its locked response"): return
	if not check(not state.chest_is_opened(chest.map_id, chest.region_id) and absf(hinge.rotation.x) < 0.01
		and int(state.inventory.get("coin", 0)) == coin_before, "could open the locked chest through the gate"): return
	await capture_frame("lake-chest-locked")
	await place_player(Vector2(143.95, 7.67))
	await press_interact()
	await ticks(58)
	if not await fire_at_lake_seal(circuit, circuit.get_node("Seal/ShotZone")): return
	for i in 380:
		if chest.chest_is_accessible(): break
		await physics_frame
	if not check(circuit.values.plate and chest.chest_is_accessible(), "magic puzzle did not unlock the chest"): return
	if not check(not marker.can_visit(state), "solved puzzle still attracts companions"): return
	await place_player(Vector2(147.0, 5.35))
	if not await walk_to(Vector2(148.06, 5.02), true, 0.10): return
	if not check(player._nearest() == chest, "open chest interaction out of reach: player %s, chest %s, focus %s" % [player.global_position, chest.global_position, player._nearest()]): return
	await press_interact()
	await ticks(20)
	if not check(hinge.rotation.x < -0.15 and hinge.rotation.x > -1.79, "lid did not pass through its opening animation: %.2f" % hinge.rotation.x): return
	await ticks(48)
	if not check(absf(hinge.rotation.x + 1.80) < 0.03, "lid did not finish at the open pose: %.2f" % hinge.rotation.x): return
	if not check(state.chest_is_opened(chest.map_id, chest.region_id) and int(state.inventory.get("coin", 0)) == coin_before + 1,
		"opened chest did not award its loot"): return
	await capture_frame("lake-chest-open")
	await press_interact()
	if not check(int(state.inventory.get("coin", 0)) == coin_before + 1, "opened chest duplicated its loot"): return
	state.persistence_enabled = true
	if not check(state.save_slot(1), "could not save opened chest"): return
	var fresh := EmberExploreState.new()
	fresh.storage_root = state.storage_root
	var loaded := fresh.load_slot(1) and fresh.chest_is_opened(chest.map_id, chest.region_id) and int(fresh.inventory.get("coin", 0)) == coin_before + 1
	fresh.free()
	if not check(loaded and state.load_slot(1), "opened chest or loot lost in cold save"): return
	if not await open_map(): return
	chest = current_scene.get_node("Map/Props/LakeMagicNode/TreasureChest")
	hinge = chest.get_node("Hinge")
	if not check(absf(hinge.rotation.x + 1.80) < 0.03 and not chest.get_node("ChestAnimation").is_playing(), "reopen did not restore final lid pose"): return
	var restored_marker := current_scene.get_node("Map/Props/LakeMagicNode/InspectSeal") as Marker3D
	var restored_circuit := restored_marker.get_parent()
	if not check(not restored_circuit.output_active("plate") and not restored_marker.can_visit(state),
		"hint returned when the transient plate signal cleared on reload"): return
	await place_player(Vector2(139.0, 7.4))
	if not await walk_to(Vector2(141.0, 7.4)): return
	var restored_followers := player.party_followers as EmberPartyFollowers
	for tick in 340:
		await physics_frame
		if not check(restored_followers.get("_interest_visitor") == null, "a companion followed the finished chest hint again"): return
	print("PASS Lake treasure: physical puzzle, locked interaction, animated lid, one-time loot and cold reload")
	print("PASS Lake interest condition: visit before solving, suppressed on plate signal, remains disabled by opened chest after reload")


func test_lake_magic_node() -> void:
	var circuit := current_scene.get_node("Map/Props/LakeMagicNode")
	if "--groups" in OS.get_cmdline_user_args():
		var saved: Dictionary = circuit.snapshot()
		var groups: Array = saved.get("groups", [])
		if not check(groups.size() == 1 and saved.links.size() == 5, "group or original wires missing after load"): return
		var group: Dictionary = groups[0]
		if not check(group.label == "Поле притяжения" and group.members == ["field_time", "pull"]
			and group.inputs == [{"node": "field_time", "port": 0, "label": "Попадание в печать"}]
			and group.outputs == [{"node": "field_time", "port": 0, "label": "Поле активно"}], "saved group ports or labels changed"): return
	var cargo := circuit.get_node("Cargo") as RigidBody3D
	var blocker := circuit.get_node("Blocker") as AnimatableBody3D
	var plate := circuit.get_node("Plate") as Area3D
	var receiver := circuit.get_node("Seal/ShotZone") as Area3D
	var start := cargo.global_position
	if not check(circuit.diagnostics.is_empty() and not circuit.values.get("pull", false)
		and not circuit.values.get("plate", false) and magic_gate_hit(circuit), "magic node starts unsolved: %s" % str(circuit.diagnostics)): return
	var contact := {"blocker": false}
	cargo.body_entered.connect(func(body):
		if body == blocker: contact.blocker = true
	)
	await place_player(Vector2(146.14, 5.0))
	await ticks(28)
	if not check(player in plate.get_overlapping_bodies() and not circuit.values.plate and magic_gate_hit(circuit),
		"the plate opened for Mira without the cargo"): return
	if not await fire_at_lake_seal(circuit, receiver): return
	var frame_captured := false
	for tick in 390:
		await physics_frame
		if not check(cargo.position.x < -0.40 and not circuit.values.plate and magic_gate_hit(circuit),
			"the cargo passed through the obstacle or the passage opened early: %s" % cargo.position): return
		if contact.blocker and not frame_captured:
			frame_captured = true
			await capture_frame("lake-magic-node-blocked")
		if not circuit.values.pull: break
	if not check(contact.blocker and cargo.global_position.x > start.x + 1.8 and not circuit.values.pull,
		"the field did not drive the cargo into the obstacle and switch off: %s" % cargo.global_position): return

	await place_player(Vector2(143.95, 7.67))
	if not check(player._nearest() == circuit.get_node("ClearLever/MechanismLeverInput"), "obstacle release lever is out of reach"): return
	await press_interact()
	await ticks(58)
	if not check(circuit.values.obstacle and not circuit.values.plate and magic_gate_hit(circuit),
		"removing the obstacle should leave the passage closed"): return
	if not await fire_at_lake_seal(circuit, receiver): return
	var saw_cargo_enter := false
	for tick in 360:
		await physics_frame
		var loaded: bool = circuit.values.plate
		var settled: bool = cargo in plate.get_overlapping_bodies() and circuit.component("plate").sensed_weight >= 7.0
		if cargo in plate.get_overlapping_bodies(): saw_cargo_enter = true
		if not loaded and not check(magic_gate_hit(circuit), "passage opened before the plate signal"): return
		if loaded:
			if not check(settled, "plate signal came before the cargo rested inside it"): return
			break
	if not check(saw_cargo_enter and circuit.values.plate and absf(cargo.position.x - 2.64) < 0.26,
		"cargo did not come to rest on the plate: %s" % cargo.position): return
	await ticks(330)
	if not check(not circuit.values.pull and circuit.values.plate and circuit.values.gate and not magic_gate_hit(circuit),
		"the seated cargo must keep the passage open after the field expires"): return
	await capture_frame("lake-magic-node-open")
	await place_player(Vector2(147.0, 5.78))
	if not await walk_to(Vector2(148.62, 5.78)): return
	if not check(player.is_on_floor(), "Mira did not walk through the cleared gate"): return
	await capture_frame("lake-magic-node-crossing")
	print("PASS Lake magic node: real Mira shots, rigid cargo stopped by obstacle, lever, physical plate and open passage")


func fire_at_lake_seal(circuit: Node3D, receiver: Node3D) -> bool:
	await place_player(Vector2(141.01, 6.70))
	player._interaction_forward = Vector3.FORWARD
	if not check(player.uses_trial_staff() and player._visible_staff_target() == receiver,
		"Mira could not aim at the seal: %s" % str(player._visible_staff_target())): return false
	var shot := InputEventMouseButton.new()
	shot.button_index = MOUSE_BUTTON_LEFT
	shot.pressed = true
	root.push_input(shot)
	for i in 150:
		if circuit.values.get("pull", false):
			shot.pressed = false
			root.push_input(shot)
			return check(circuit.values.seal and circuit.get_node("FieldLight").visible, "the seal did not start the field")
		await physics_frame
	return check(false, "Mira's normal cast did not reach the seal")


func magic_gate_hit(circuit: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		circuit.to_global(Vector3(3.80, 1.12, 0.73)), circuit.to_global(Vector3(4.85, 1.12, 0.73)), 1)
	return circuit.get_world_3d().direct_space_state.intersect_ray(query).get("collider") == circuit.get_node("Gate")


func test_lake_templates() -> void:
	var lift := current_scene.get_node("Подъёмник")
	var magic := current_scene.get_node("Магический узел")
	var lift_objects := current_scene.get_node("Map/Props/TemplateLiftObjects") as Node3D
	var magic_objects := current_scene.get_node("Map/Props/TemplateMagicObjects") as Node3D
	var props := current_scene.get_node("Map/Props")
	if not check(lift.diagnostics.is_empty() and magic.diagnostics.is_empty()
		and lift.snapshot().links.size() == 2 and magic.snapshot().links.size() == 5,
		"saved copies did not restore as valid circuits"): return
	var lever_id := template_block_id(lift, "lever", lift_objects.get_node("Lever"))
	var delay_id := template_block_id(lift, "delay")
	var drive_id := template_block_id(lift, "drive", lift_objects.get_node("Platform"))
	if not check(not lever_id.is_empty() and not delay_id.is_empty() and not drive_id.is_empty()
		and is_equal_approx(lift.component(delay_id).hold_seconds, 2.5)
		and is_equal_approx(lift.component(drive_id).move_seconds, 3.4),
		"saved lift settings or bindings changed"): return
	var platform := lift_objects.get_node("Platform") as AnimatableBody3D
	var initial_position := platform.global_position
	await place_player(Vector2(137.0, 16.69))
	if not await walk_to(Vector2(136.58, 14.67)): return
	if not check(player._nearest() == lift_objects.get_node("Lever/MechanismLeverInput"), "rebound lift lever not reachable"): return
	await press_interact()
	if not check(lift.values[lever_id] and not lift.values[delay_id], "boarding delay was lost"): return
	if not await walk_to(Vector2(137.0, 13.30)): return
	await ticks(45)
	if not check(player_support(platform), "could not board the inserted lift"): return
	await ticks(345)
	if not check(lift.values[drive_id] and platform.global_position.y > initial_position.y + 2.8
		and player_support(platform) and not props.get_node("LakeLift").values.lever,
		"the rebound lift did not transport Mira independently"): return
	await capture_frame("lake-template-lift")
	if not await walk_to(Vector2(137.0, 10.55)): return
	if not check(player_support(lift_objects.get_node("Ledge")), "could not exit the inserted lift"): return

	var cargo := magic_objects.get_node("Cargo") as RigidBody3D
	var receiver := magic_objects.get_node("Seal/ShotZone")
	var pull := template_block_id(magic, "attract", cargo)
	var plate := template_block_id(magic, "plate", magic_objects.get_node("Plate"))
	var gate := template_block_id(magic, "door", magic_objects.get_node("Gate"))
	var blocker := template_block_id(magic, "drive", magic_objects.get_node("Blocker"))
	var hold := template_block_id(magic, "hold")
	if not check(is_equal_approx(magic.component(pull).pull_acceleration, 14.0)
		and is_equal_approx(magic.component(hold).hold_seconds, 5.0)
		and magic.component(plate).required_weight == 7.0, "saved magic node settings changed"): return
	await place_player(Vector2(147.45, 19.67))
	if not check(player._nearest() == magic_objects.get_node("ClearLever/MechanismLeverInput"), "new obstacle lever not reachable"): return
	await press_interact()
	await ticks(58)
	if not check(magic.values[blocker] and not magic.values[plate] and magic_gate_hit(magic_objects),
		"rebound obstacle lever did not leave the door closed"): return
	await place_player(Vector2(144.51, 18.70))
	player._interaction_forward = Vector3.FORWARD
	if not check(player._visible_staff_target() == receiver, "rebound seal not targetable"): return
	var shot := InputEventMouseButton.new()
	shot.button_index = MOUSE_BUTTON_LEFT
	shot.pressed = true
	root.push_input(shot)
	for i in 150:
		await physics_frame
		if magic.values[pull]: break
	shot.pressed = false
	root.push_input(shot)
	if not check(magic.values[pull], "new seal did not start attraction"): return
	for i in 360:
		await physics_frame
		if magic.values[plate]: break
		if not check(magic_gate_hit(magic_objects), "new door opened before the plate"): return
	await ticks(75)
	if not check(magic.values[gate] and cargo in magic_objects.get_node("Plate").get_overlapping_bodies()
		and not magic_gate_hit(magic_objects) and not props.get_node("LakeMagicNode").values.plate,
		"new seal, cargo and plate did not open their own passage"): return
	await capture_frame("lake-template-magic")
	print("PASS lake templates: cold scene, new bindings, intact wires/settings, independent lift and magic node")


func template_block_id(circuit: Node3D, kind: String, bound: Node = null) -> String:
	for block in circuit.components():
		if block.kind == kind and (bound == null or block.binding(block.target_path) == bound):
			return block.component_id
	return ""


func open_map(reopened: PackedScene = null) -> bool:
	var error := change_scene_to_packed(reopened) if reopened != null else change_scene_to_file(MAP)
	if not check(error == OK, "could not load lake"): return false
	await scene_changed
	player = current_scene.get_node("Player") as EmberPlayer
	gate = current_scene.get_node(GATE)
	await ticks(60)
	if not check(is_instance_valid(player) and is_instance_valid(gate), "lake player or gate missing"): return false
	camera_yaw = player.camera_rig.yaw
	player.camera_rig.yaw = 0.0
	return true

func place_player(at: Vector2) -> void:
	var map := current_scene.get_node("Map") as EmberMapLoader
	var floor_hit := map.surface_floor_sample(Vector3(at.x, 9.0, at.y))
	player.global_position = floor_hit.position + Vector3.UP * 0.08
	player.velocity = Vector3.ZERO
	player.party_followers.reset_to_leader()
	await ticks(20)

func walk_to(target: Vector2, must_reach := true, tolerance := 0.22) -> bool:
	for frame in 160:
		var diff := target - Vector2(player.global_position.x, player.global_position.z)
		if diff.length() <= tolerance:
			return true
		var input := diff.normalized()
		# Fractional input near the destination lets the test place the crate accurately.
		var strength := clampf(diff.length() * 2.0, 0.32, 1.0)
		move_action("move_west", -input.x * strength)
		move_action("move_east", input.x * strength)
		move_action("move_north", -input.y * strength)
		move_action("move_south", input.y * strength)
		await physics_frame
		for action in ["move_west", "move_east", "move_north", "move_south"]:
			Input.action_release(action)
	return not must_reach or check(false, "could not walk to %s from %s (yaw %s)" % [target, player.global_position, player.camera_rig.yaw])

func move_action(action: String, strength: float) -> void:
	if strength > 0.001:
		Input.action_press(action, strength)

func press_interact() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)

func capture(label := "team") -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	player.camera_rig.yaw = camera_yaw
	await ticks(45)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(label + ".png"))
	player.camera_rig.yaw = 0.0

func capture_frame(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0].begins_with("--") or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].path_join(label + ".png"))


func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func check(condition: bool, message: String) -> bool:
	if not condition:
		failed = true
		push_error(message)
	return condition
