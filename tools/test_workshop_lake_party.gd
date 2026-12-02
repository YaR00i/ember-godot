extends SceneTree
## Read-only Lake route with real input. Any optional captures go to user://.
const MAP := "res://scenes/ember_workshop_lake.tscn"
const DeploymentGrid := preload("res://scripts/prototypes/ember_combat_grid.gd")
var state: EmberExploreState
var player: EmberPlayer
var followers: EmberPartyFollowers
var map: EmberMapLoader
var failed := false
var capture_path := ""
var capture_index := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	state = root.get_node("EmberExploreProgress") as EmberExploreState
	EmberMapTransition.enable_test_mode(state)
	# The carrier handoff fixture starts with the hoist already released.
	state.set_flag("mechanism_workshop_lake_hoist_cut", true, false)
	var pair := "--pair" in OS.get_cmdline_user_args()
	var party := ["protagonist", "mira"] if pair else ["protagonist", "mira", "orik", "sena"]
	if "--fox" in OS.get_cmdline_user_args():
		party = ["protagonist", "mira", "orik"]
	state.set_active_hero_ids(party, false)
	if change_scene_to_file(MAP) != OK:
		quit(2)
		return
	await scene_changed
	player = current_scene.get_node("Player")
	followers = player.party_followers
	map = current_scene.get_node("Map")
	await ticks(60)
	if "--fox-opening" in OS.get_cmdline_user_args():
		await test_lake_fox(true)
		quit(1 if failed else 0)
		return
	if "--patrol" in OS.get_cmdline_user_args():
		await test_lake_patrol()
		quit(1 if failed else 0)
		return
	if "--beaver" in OS.get_cmdline_user_args():
		await test_lake_beaver()
		quit(1 if failed else 0)
		return
	if "--fox" in OS.get_cmdline_user_args():
		await test_lake_fox()
		quit(1 if failed else 0)
		return
	if "--beetle" in OS.get_cmdline_user_args():
		await test_lake_beetle()
		quit(1 if failed else 0)
		return
	if "--tactics" in OS.get_cmdline_user_args():
		await test_lake_tactics()
		quit(1 if failed else 0)
		return
	if "--prepared-area" in OS.get_cmdline_user_args():
		await test_lake_tactics(true)
		quit(1 if failed else 0)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--record=") and DisplayServer.get_name() != "headless":
			capture_path = arg.trim_prefix("--record=")
			DirAccess.make_dir_recursive_absolute(capture_path)
	await test_formation()
	if not failed:
		await test_idle_spacing()
	if not failed and not pair:
		await test_switch()
	if not failed and not pair:
		await test_carrier()
	if not failed and ("--battle" in OS.get_cmdline_user_args() or "--boar-turn" in OS.get_cmdline_user_args() or "--charge" in OS.get_cmdline_user_args()):
		await test_battle_handoff()
	quit(1 if failed else 0)

func test_formation() -> void:
	var camera := player.camera_rig.view_camera()
	var flanking_samples := 0
	var side_changes := 0
	var near_screen_overlap := 0
	var samples := 0
	var route: Array[Vector2] = [Vector2(79.7, -9.5), Vector2(86.4, -9.5), Vector2(86.4, -14.7), Vector2(84.1, -15.2), Vector2(84.1, -17.5)]
	for waypoint in route:
		var reached := false
		var sides := {}
		var straight := Vector2(waypoint.x - player.global_position.x, waypoint.y - player.global_position.z).normalized()
		for step in 260:
			var diff := waypoint - Vector2(player.global_position.x, player.global_position.z)
			if diff.length() < 0.24:
				reached = true
				break
			var axis := diff.normalized().rotated(player.camera_rig.yaw)
			move_action("move_west", -axis.x)
			move_action("move_east", axis.x)
			move_action("move_north", -axis.y)
			move_action("move_south", axis.y)
			await physics_frame
			for action in ["move_west", "move_east", "move_north", "move_south"]:
				Input.action_release(action)
			if step % 6 == 0: await capture()
			if step % 12 != 0:
				continue
			var outside_trail := 0
			for actor in followers.combat_world_actors().values():
				var gap: Vector3 = actor.global_position - player.global_position
				var distance := Vector2(gap.x, gap.z).length()
				var lateral := Vector2(gap.x, gap.z).dot(straight.rotated(PI * 0.5))
				if step >= 40 and absf(lateral) > 0.45 * player.tile_size:
					outside_trail += 1
					var side := signf(lateral)
					if sides.has(actor) and side != sides[actor]:
						side_changes += 1
					sides[actor] = side
				if camera.global_basis.z.dot(gap) > 0.05 and absf(camera.global_basis.x.dot(gap)) < 0.34 and absf(camera.global_basis.y.dot(gap)) < 0.40:
					near_screen_overlap += 1
				if not check(distance < 5.5, "follower lost on walk: %s %s" % [actor.name, distance]): return
				if not check(floor_support(actor.global_position), "follower off ground: %s %s" % [actor.name, actor.global_position]): return
			if outside_trail > 0:
				flanking_samples += 1
			samples += 1
		if not check(reached, "could not reach %s from %s" % [waypoint, player.global_position]): return
	if not check(flanking_samples >= 8, "companions stayed on the leader's trail"): return
	if not check(side_changes <= 2, "companions kept crossing the route on straight stretches: %d" % side_changes): return
	if not check(near_screen_overlap <= samples / 4, "leader regularly covered: %d/%d" % [near_screen_overlap, samples]): return
	print("PASS Lake formation: %d flanking samples, %d side changes on straight stretches, %d/%d central overlaps" % [flanking_samples, side_changes, near_screen_overlap, samples])
	await ticks(25)
	if "capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://party-lake.png")

func test_idle_spacing() -> void:
	# Use a wide patch on the same Terrain3D shore, with room for a lead stop
	# and staggered short walks while the player stays put.
	var start := Vector3(87.0, 8.0, 19.0) if followers.combat_world_actors().size() > 1 else Vector3(87.0, 8.0, 16.5)
	player.global_position = map.surface_floor_sample(start).position
	player.velocity = Vector3.ZERO
	followers.reset_to_leader()
	await ticks(8)
	var heading := Vector2.RIGHT
	for step in 48:
		var axis := heading.rotated(player.camera_rig.yaw)
		move_action("move_west", -axis.x)
		move_action("move_east", axis.x)
		move_action("move_north", -axis.y)
		move_action("move_south", axis.y)
		await physics_frame
	for action in ["move_west", "move_east", "move_north", "move_south"]:
		Input.action_release(action)
	await ticks(180)

	var actors := followers.combat_world_actors()
	var rested := {}
	var ahead := 0
	for id in actors:
		var at: Vector3 = actors[id].global_position
		rested[id] = at
		var gap := at - player.global_position
		if Vector2(gap.x, gap.z).dot(heading) > player.tile_size * 0.22:
			ahead += 1
		if not check(floor_support(at), "idle follower off ground: " + str(id)): return
	if not check(ahead == 1, "expected one companion ahead on the clear shore: %d; player %s, party %s" % [ahead, player.global_position, rested]): return
	for id in actors:
		for other in actors:
			if other != id and not check(horizontal_gap(rested[other], rested[id]) >= player.tile_size * 0.48, "resting companions overlap"): return

	var first_move := {}
	for step in 390:
		await physics_frame
		for id in actors:
			if not first_move.has(id) and horizontal_gap(rested[id], actors[id].global_position) > player.tile_size * 0.22:
				first_move[id] = step
	if actors.size() > 1 and not check(first_move.size() > 0 and first_move.size() < actors.size(), "idle walk must be optional and leave some companions still: " + str(first_move)): return
	var yaw := player.camera_rig.yaw
	var settled := {}
	for id in actors:
		settled[id] = actors[id].global_position
	# A quick orbit must not make parked companions continuously change places.
	for turn in [PI, -PI * 0.5, 0.0]:
		player.camera_rig.yaw = yaw + turn
		await ticks(20)
		for id in actors:
			if not check(horizontal_gap(settled[id], actors[id].global_position) < 0.3 * player.tile_size, "camera alone shuffled resting companions"): return
	player.camera_rig.yaw = yaw
	print("PASS Lake idle formation: %d ahead, %d/%d took a short walk before settling" % [ahead, first_move.size(), actors.size()])

	# Restore the route fixture for the close/far Tab test.
	player.global_position = map.surface_floor_sample(Vector3(84.1, 8.0, -17.5)).position
	followers.reset_to_leader()
	await ticks(24)

func horizontal_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func capture() -> void:
	if capture_path.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(capture_path.path_join("%05d.png" % capture_index))
	capture_index += 1

func test_switch() -> void:
	var camera := player.camera_rig.view_camera()
	var old := player.global_position
	var before := camera.global_position
	var next := followers.combat_world_actors().get("orik") as Node3D
	var at := next.global_position
	if not check(old.distance_to(at) > 0.5, "invalid nearby switch fixture"): return
	send_tab()
	if not check(player.controlled_hero_id == "orik" and player.global_position.is_equal_approx(at), "Tab did not transfer to Orik's position"): return
	if not check(followers.combat_world_actors()["mira"].global_position.is_equal_approx(old), "Mira moved during the handoff"): return
	await process_frame
	if not check(camera.global_position.distance_to(before) < 0.15, "near camera jumped on first frame"): return
	await ticks(10)
	var midway := camera.global_position
	for i in 6:
		await ticks(6)
		await capture()
	var settled := camera.global_position
	if not check(midway.distance_to(before) > 0.05 and midway.distance_to(settled) > 0.06, "near camera had no intermediate position"): return
	var distant := followers.combat_world_actors().get("sena") as Node3D
	distant.global_position = map.surface_floor_sample(Vector3(74.5, 8.0, -8.5)).position
	var distant_at := distant.global_position
	var from := player.global_position
	if not check(from.distance_to(distant_at) > 8.0, "invalid far switch fixture"): return
	var camera_before_cut := camera.global_position
	send_tab()
	if not check(player.controlled_hero_id == "sena" and player.global_position.is_equal_approx(distant_at), "far Tab moved the hero instead of transferring control"): return
	if not check(followers.combat_world_actors()["orik"].global_position.is_equal_approx(from), "far Tab moved Orik away from his position"): return
	await process_frame
	await process_frame
	if not check(camera.global_position.distance_to(camera_before_cut) > 7.0, "distant camera did not cut to Sena"): return
	# Measure actual per-tick displacement, so ordinary walking after the cut is allowed.
	var outgoing: Node3D = followers.combat_world_actors()["orik"]
	if not check(outgoing.global_position.distance_to(from) < 2.0, "outgoing hero jumped on the camera cut"): return
	var previous := outgoing.global_position
	for i in 22:
		await physics_frame
		var distance := outgoing.global_position.distance_to(previous)
		if not check(distance < 0.35, "far handoff jumped outgoing hero by %.2f m in one tick" % distance): return
		previous = outgoing.global_position
	if not failed:
		print("PASS Lake handoff: near camera blend, distant camera cut, independent hero positions")

func floor_support(at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.35, at - Vector3.UP * 0.45, 1)
	return not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func test_carrier() -> void:
	var crate := current_scene.get_node("Map/Props/LakeSluice/Crate")
	var pickup := crate.get_node("Pickup")
	var ready := false
	for offset in [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]:
		var foot: Vector3 = map.surface_floor_sample(crate.global_position + offset * 0.45 + Vector3.UP * 2.0).position
		player.global_position = foot + Vector3.UP * 0.08
		followers.reset_to_leader()
		await ticks(8)
		if player._nearest() == pickup:
			ready = true
			break
	if not check(ready, "crate out of reach: crate %s, player %s, nearest %s" % [
		crate.global_position, player.global_position, player._nearest()]): return
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(70)
	var pickup_id: String = crate.pickup_id
	if not check(crate.is_carried() and state.world_items[pickup_id].carrierHeroId == "sena", "Sena did not pick up crate"): return
	send_tab()
	if not check(player.controlled_hero_id == "protagonist" and crate.is_carried()
		and state.world_items[pickup_id].carrierHeroId == "sena"
		and followers.combat_world_actors()["sena"].has_meta("ember_carried_item")
		and not player.has_meta("ember_carried_item"), "switch changed which hero was carrying the crate"): return
	var carrier := followers.combat_world_actors()["sena"] as Node3D
	if not check(absf(crate.global_position.y - carrier.global_position.y) < 2.6, "follower crate jumped above the frame"): return
	state.set_exploration_leader("sena")
	if check(crate.is_carried() and player.has_meta("ember_carried_item"), "returning control did not restore Sena's crate"):
		print("PASS Lake handoff: physical cargo follows the carrier identity")

func test_lake_patrol() -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	var host := current_scene.get_node("Map/Props/LakesideBoarZone/TrailBoar")
	var boar: CharacterBody3D = host.get_node("Boar")
	if not check(boar.get("_route").size() == 3, "patrol points did not load"): return
	place_for_patrol(Vector3(72, 8, 6))
	await ticks(24)
	state.set_flag("workshop_lake_sign_read", true, false)
	var origin := boar.global_position
	await ticks(45)
	if not check(boar.visible and boar.global_position.distance_to(origin) > 0.35
		and boar.get("_patrol_state") == 0 and (boar.get("_route_index") == 1 or boar.get("_route_index") == 2), "boar did not follow its route: %s → %s" % [origin, boar.global_position]): return

	var heading: Vector3 = boar.get("_facing")
	var approach := boar.global_position + heading * 3.4
	var behind_cover := StaticBody3D.new()
	var cover_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.1, 1.9, 0.28)
	cover_shape.shape = box
	behind_cover.add_child(cover_shape)
	current_scene.add_child(behind_cover)
	behind_cover.global_position = boar.global_position + heading * 1.5 + Vector3.UP * 0.9
	behind_cover.rotation.y = atan2(heading.x, heading.z)
	await ticks(3)
	place_for_patrol(approach)
	await ticks(12)
	if not check(boar.get("_patrol_state") == 0 and host.battle == null, "boar detected through a physical blocker: state %s / boar %s / hero %s" % [boar.get("_patrol_state"), boar.global_position, player.global_position]): return
	behind_cover.queue_free()
	for frame in 70:
		if boar.get("_patrol_state") == 1: break
		await physics_frame
	if not check(boar.get("_patrol_state") == 1 and host.battle == null, "boar did not notice the exposed player"): return
	var departure: Vector3 = boar.get("_pursuit_trail")[0]
	var chasing := boar.global_position
	await capture_tactics("lake-patrol-alert")
	await ticks(14)
	if not check(boar.global_position.distance_to(chasing) > 0.25, "boar did not move during pursuit"): return

	# Keep the hero inside the leash and hide behind a wall that stays between
	# both characters while the patrol looks for a detour.
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var sustained_cover := BoxShape3D.new()
	sustained_cover.size = Vector3(6.0, 1.9, 0.28)
	wall_shape.shape = sustained_cover
	wall.add_child(wall_shape)
	current_scene.add_child(wall)
	var toward_player := (player.global_position - boar.global_position).slide(Vector3.UP)
	wall.global_position = boar.global_position + toward_player * 0.65 + Vector3.UP * 0.9
	wall.rotation.y = atan2(toward_player.x, toward_player.z)
	for frame in 100:
		if boar.get("_patrol_state") == 2: break
		await physics_frame
	if not check(boar.get("_patrol_state") == 2 and host.battle == null, "boar did not give up after losing sight"): return
	place_for_patrol(Vector3(78.5, 8, 9))
	wall.queue_free()
	for frame in 230:
		if boar.get("_patrol_state") == 0: break
		await physics_frame
	if not check(boar.get("_patrol_state") == 0 and boar.global_position.distance_to(departure) < 0.3,
		"boar did not return to its patrol: %s / %s" % [boar.global_position, departure]): return
	await ticks(18)
	if not check(boar.global_position.distance_to(departure) > 0.15, "boar did not resume its route"): return
	var route: Array = boar.get("_route")
	var endpoint: Vector3 = route[2].global_position
	var visited_end := false
	for frame in 370:
		if (boar.global_position - endpoint).slide(Vector3.UP).length() < 0.19:
			visited_end = true
			break
		await physics_frame
	if not check(visited_end and boar.get("_patrol_state") == 0, "boar did not reach the last patrol marker: %s, target %s, index %s, state %s" % [boar.global_position, endpoint, boar.get("_route_index"), boar.get("_patrol_state")]): return
	await ticks(8)
	if not check(boar.get("_route_step") == -1, "boar did not turn at the end of the patrol"): return

	heading = boar.get("_facing")
	place_for_patrol(boar.global_position + heading * 2.6)
	for frame in 360:
		if host.battle != null and host.presentation_complete: break
		await physics_frame
	if not check(host.battle != null and host.presentation_complete and host.get("_initiative") == "enemy",
		"pursuit contact did not launch enemy initiative: " + host.last_error): return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	var battle_state: Dictionary = hud._state
	if not check(battle_state.encounterId == "workshop_lakeside_boar" and state.combat_party_locked
		and not followers.can_process() and battle_state.units.has("shore_boar")
		and int(battle_state.turn) > 1 and Combat.current_unit_id(battle_state) in state.active_hero_ids,
		"contact did not enter the standard combat turn flow"): return
	for id in state.active_hero_ids:
		if not check(battle_state.units.has(id), "contact lost a party member"): return
	await capture_tactics("lake-patrol-battle")
	var victory := battle_state.duplicate(true)
	victory.units.shore_boar.hp = 0
	var error := EmberCombatTransition.finish(self, "victory", state, victory)
	await ticks(35)
	if check(error == OK and host.battle == null and not state.combat_party_locked and followers.can_process(),
		"patrol fight did not release the group to exploration"):
		print("PASS Lake patrol: route, occlusion, pursuit, lost target, return, contact fight, exploration")


func place_for_patrol(point: Vector3) -> void:
	var at: Vector3 = map.surface_floor_sample(point).position
	player.global_position = at + Vector3.UP * 0.06
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	followers.reset_to_leader()


func test_battle_handoff() -> void:
	var host := current_scene.get_node("Map/Props/LakesideBoarZone/TrailBoar")
	var boar: Node3D = host.get_node("Boar")
	var start: Vector3 = map.surface_floor_sample(boar.global_position + Vector3(-2.0, 2, -2.0)).position
	player.global_position = start + Vector3.UP * 0.08
	player.reset_physics_interpolation()
	followers.reset_to_leader()
	await ticks(60)
	state.set_flag("workshop_lake_sign_read", true, false)
	var error: Error = host.engage("player", player.controlled_hero_id)
	if not check(error == OK, "lake battle entry: %s at %s with %s" % [
		host.last_error, player.global_position, followers.view_state().positions]): return
	await ticks(100)
	if not check(host.battle != null and state.combat_party_locked and not followers.can_process(), "battle did not take ownership of the party"): return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	for id in state.active_hero_ids:
		if not check(hud._state.units.has(id), "missing party hero in battle: " + id): return
	if "--charge" in OS.get_cmdline_user_args():
		if not await test_boar_charge(hud): return
	if "--boar-turn" in OS.get_cmdline_user_args():
		if not await test_boar_turn(hud): return
	# Exercise the production result boundary without replaying an accepted entire fight.
	var result: Dictionary = hud._state.duplicate(true)
	for unit in result.units.values():
		if unit.get("team") == "enemy": unit.hp = 0
	error = EmberCombatTransition.finish(self, "victory", state, result)
	if not check(error == OK, "lake battle could not return to exploration: %s" % error): return
	await ticks(30)
	if check(host.battle == null and not state.combat_party_locked and followers.can_process()
		and followers.combat_world_actors().size() == state.active_hero_ids.size() - 1, "world party did not resume after battle"):
		print("PASS Lake battle handoff: same roster, followers suspended and restored")

func test_lake_beaver() -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var host := current_scene.get_node("Map/Props/LakeBeaverDam")
	var entry := host.get_node("BattleEntry") as Area3D
	var ground: Dictionary = map.surface_floor_sample(entry.global_position + Vector3.UP * 2.0)
	player.global_position = ground.position + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	followers.reset_to_leader()
	for frame in 300:
		if host.battle != null and host.presentation_complete: break
		await physics_frame
	if not check(host.battle != null and host.presentation_complete, "beaver Area entry: " + host.last_error): return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	if not start_lake_battle(hud, "beaver"): return
	var battle: Dictionary = hud._state.duplicate(true)
	var physical: Dictionary = battle.fieldGeometry.blocked
	if not check(physical.has(Vector2i(3, 0)) and physical.has(Vector2i(3, 5))
		and Grid.is_blocked(battle, Vector2i(3, 2)) and Grid.is_blocked(battle, Vector2i(3, 4))
		and not Grid.is_blocked(battle, Vector2i(3, 1)) and not Grid.is_blocked(battle, Vector2i(3, 3)),
		"physical banks or the authored opening layout are missing"): return
	battle.units.mira.cell = Vector2i(2, 1)
	battle.units.protagonist.cell = Vector2i(1, 1)
	battle.units.lake_forest_fox.cell = Vector2i(5, 1)
	var warning := await execute_tactics_turn(hud, battle, "lake_bank_beaver")
	var prepared: Dictionary = hud._state.duplicate(true)
	var arena: Node = host.battle.get_node("Arena")
	var hint: Label = hud.find_child("CombatChargeWarning", true, false)
	var announced: Dictionary = warning.get("prepareCharge", {})
	var timeline_marker := "CombatTimelineThreat_lake_bank_beaver"
	var badge := hud.find_child(timeline_marker, true, false) as Control
	var threatened: Array = announced.get("cells", [])
	var closing: Vector2i = threatened.front() if threatened.size() == 1 else Combat.INVALID_CELL
	var opening: Vector2i = announced.get("openCell", Combat.INVALID_CELL)
	var closing_marker := "PassageBarrier_%d_%d" % [closing.x, closing.y]
	var opening_marker := "PassageBarrier_%d_%d" % [opening.x, opening.y]
	if not check(opening != Combat.INVALID_CELL and closing != Combat.INVALID_CELL
		and Grid.is_blocked(prepared, opening) and not Grid.is_blocked(prepared, closing)
		and Combat.charge_cells(prepared).has(closing)
		and hint != null and hint.visible and hint.text.contains("бирюзовый")
		and badge != null and "Перестройка запруды" in badge.tooltip_text
		and arena.find_child(opening_marker, true, false) != null
		and arena.find_child("CombatVisual", true, false) != null,
		"beaver warning, visual or original dam missing: " + str(warning.get("summary", ""))): return
	await capture_tactics("lake-beaver-warning")
	var shifted := await execute_tactics_turn(hud, prepared, "lake_bank_beaver")
	var after: Dictionary = hud._state.duplicate(true)
	if not check(shifted.get("passageSwitched", false) and Grid.is_blocked(after, closing) and not Grid.is_blocked(after, opening)
		and arena.find_child(closing_marker, true, false) != null
		and arena.find_child(opening_marker, true, false) == null
		and hud.find_child(timeline_marker, true, false) == null
		and Combat.charge_cells(after).is_empty(), "dam did not move together with walkability"): return
	var destination := opening + Vector2i.RIGHT
	after.units.protagonist.cell = opening + Vector2i.LEFT
	var route: Array = Grid.movement_path(after, "protagonist", destination)
	if not check(opening in route and closing not in route, "hero could not reroute through the open passage: " + str(route)): return
	after.units.protagonist.nextAt = -1.0
	var crossed := Grid.command_preview(after, "defend", "protagonist", destination)
	if not check(crossed.get("ok", false), "hero could not cross the open passage"): return
	hud._state = Combat.commit(after, crossed)
	hud._queue_world_animation(after, crossed, hud._state)
	hud._refresh()
	await ticks(50)
	if not check(hud._state.units.protagonist.cell == destination, "hero did not commit the bypass"): return
	await capture_tactics("lake-beaver-bypass")

	prepared.units.mira.nextAt = -1.0
	prepared.units.mira.cell = Vector2i(4, 2)
	var gust := {}
	for seed in range(1, 100):
		prepared.rngSeed = seed
		gust = Grid.command_preview(prepared, "gust", "lake_bank_beaver", Vector2i(4, 2))
		if gust.get("moves", {}).has("lake_bank_beaver"): break
	if not check(gust.get("moves", {}).has("lake_bank_beaver"), "Mira could not displace the beaver with Gust"): return
	hud._state = prepared
	hud._refresh()
	await ticks(18)
	hud._state = Combat.commit(prepared, gust)
	hud._queue_world_animation(prepared, gust, hud._state)
	hud._refresh()
	await ticks(50)
	var interrupted: Dictionary = hud._state
	if not check(Combat.charge_cells(interrupted).is_empty() and not Grid.is_blocked(interrupted, closing)
		and Grid.is_blocked(interrupted, opening) and arena.find_child(opening_marker, true, false) != null
		and hud.find_child(timeline_marker, true, false) == null,
		"Gust did not interrupt the prepared dam switch"): return
	await capture_tactics("lake-beaver-interrupted")
	# Stage one remaining enemy after exercising the dam and its interruption.
	# Resolve the last hit and exit through the production action and result UI.
	var final_turn := interrupted.duplicate(true)
	final_turn.units.lake_forest_fox.hp = 0
	final_turn.units.lake_bank_beaver.hp = 1
	final_turn.units.lake_bank_beaver.cell = Vector2i(4, 4)
	final_turn.units.protagonist.cell = Vector2i(4, 5)
	final_turn.units.protagonist.nextAt = -1.0
	var hit := {}
	for seed in range(1, 100):
		final_turn.rngSeed = seed
		hit = Grid.command_preview(final_turn, "strike", "lake_bank_beaver", Vector2i(4, 5))
		if int(hit.get("damage", {}).get("lake_bank_beaver", 0)) >= 1: break
	if not check(hit.get("ok", false) and int(hit.get("damage", {}).get("lake_bank_beaver", 0)) >= 1,
		"beaver final strike could not resolve"): return
	hud._state = final_turn
	hud._current_preview = hit
	hud._confirm_action()
	var proceed := hud.find_child("CombatResultContinue", true, false) as Button
	for frame in 240:
		if proceed != null and proceed.is_visible_in_tree() and not proceed.disabled: break
		await physics_frame
	if not check(Combat.outcome(hud.state_snapshot()) == "victory" and proceed != null
		and proceed.is_visible_in_tree() and not proceed.disabled, "beaver victory did not offer Continue"): return
	var lake := current_scene
	var party := state.active_hero_ids.duplicate()
	proceed.pressed.emit()
	for frame in 240:
		if host.battle == null and followers.can_process() and not state.combat_party_locked: break
		await physics_frame
	if check(current_scene == lake and host.battle == null and followers.can_process()
		and not state.combat_party_locked and state.active_hero_ids == party,
		"beaver encounter did not return control and the same party to the lake"):
		print("PASS Lake beaver: Area, warning, two passage changes, traversed bypass, Gust interrupt, return")


func test_lake_fox(opening_only := false) -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	if opening_only and not await select_lake_pair(): return
	var host := current_scene.get_node("Map/Props/LakeFoxCopse")
	var entry := host.get_node("BattleEntry") as Area3D
	var ground: Dictionary = map.surface_floor_sample(entry.global_position + Vector3.UP * 2.0)
	player.global_position = ground.position + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	followers.reset_to_leader()
	for frame in 300:
		if host.battle != null and host.presentation_complete: break
		await physics_frame
	if not check(host.battle != null and host.presentation_complete, "fox Area entry: " + host.last_error): return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	if not start_lake_battle(hud, "fox"): return
	var field: Dictionary = hud._state.duplicate(true)
	if not check(field.fieldGeometry.blocked.has(Vector2i(3, 2)), "fox cover is absent from field physics"): return
	if opening_only:
		await check_fox_opening(hud)
		return
	field.units.lake_forest_fox.cell = Vector2i(5, 2)
	field.units.mira.cell = Vector2i(1, 2)
	field.units.orik.cell = Vector2i(1, 5)
	field.units.protagonist.cell = Vector2i(2, 5)
	var approach := await execute_tactics_turn(hud, field, "lake_forest_fox")
	var route: Array = approach.get("movementPath", [])
	if not check(approach.get("targetId") == "mira" and route.size() >= 2 and Vector2i(3, 2) not in route
		and route.any(func(cell: Vector2i) -> bool: return cell.y != 2),
		"fox did not go around cover toward Mira: " + str(approach.get("summary", ""))): return

	field.units.lake_forest_fox.cell = Vector2i(5, 3)
	field.units.mira.cell = Vector2i(2, 3)
	field.units.orik.cell = Vector2i(5, 5)
	field.units.protagonist.cell = Vector2i(6, 5)
	var warning := await execute_tactics_turn(hud, field, "lake_forest_fox")
	var prepared: Dictionary = hud._state.duplicate(true)
	var hint: Label = hud.find_child("CombatChargeWarning", true, false)
	var visual: Node = host.battle.get_node("Arena").find_child("CombatVisual", true, false)
	if not check(warning.get("prepareCharge", {}).get("responseUnitId") == "mira"
		and hint != null and hint.visible and hint.text.contains("Лисий выпад")
		and visual != null and visual.has_method("play_combat_clip"),
		"fox warning or imported visual missing"): return
	await capture_tactics("lake-fox-warning")
	for dodge in [false, true]:
		var response_cell := Vector2i(2, 4) if dodge else Vector2i(2, 3)
		var response_state := prepared.duplicate(true)
		response_state.units.mira.nextAt = -1.0
		var response := Grid.command_preview(response_state, "defend", "mira", response_cell)
		if not check(response.get("ok", false), "Mira could not respond to the fox warning"): return
		var answered := Combat.commit(response_state, response)
		answered.units.lake_forest_fox.nextAt = -2.0
		var seed := 1
		for candidate in range(1, 100):
			answered.rngSeed = candidate
			if dodge or Grid.enemy_command(answered).get("damage", {}).has("mira"):
				seed = candidate
				break
		var release := await execute_tactics_turn(hud, answered, "lake_forest_fox", seed)
		var hp_unchanged: bool = hud._state.units.mira.hp == answered.units.mira.hp
		if not check(release.get("releaseCharge", false) and Combat.charge_cells(hud._state).is_empty()
			and hp_unchanged == dodge and hud._state.units.mira.cell == response_cell,
			"fox did not honor the original marked line"): return
	var result: Dictionary = hud._state.duplicate(true)
	result.units.lake_forest_fox.hp = 0
	var error := EmberCombatTransition.finish(self, "victory", state, result)
	await ticks(25)
	if check(error == OK and host.battle == null and followers.can_process(), "fox encounter did not return to lake"):
		print("PASS Lake fox: Area, physical detour, isolated target, warning, hit, dodge, return")


func select_lake_pair() -> bool:
	player.pause_ui.open_menu()
	await process_frame
	for slot in [3, 4]:
		var toggle := player.pause_ui.find_child("ExplorePartySlot%dEnabled" % slot, true, false) as CheckButton
		if not check(toggle != null and toggle.is_visible_in_tree() and toggle.button_pressed and not toggle.disabled,
			"full-party slot %d was not available in the pause menu" % slot): return false
		toggle.button_pressed = false
	await capture_tactics("lake-pause-party-slots")
	player.pause_ui.close_menu()
	await ticks(2)
	return check(state.active_hero_ids == ["protagonist", "mira"] and followers.view_state().count == 1,
		"switching off optional slots did not leave Kai and a single follower")


func check_fox_opening(hud: Node) -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	const FOX := "lake_forest_fox"
	var field: Dictionary = hud.state_snapshot()
	if not check(field.units.size() == 3 and field.units.has("protagonist") and field.units.has("mira"),
		"battle did not inherit the two active slots"): return
	# Area entry grants the heroes initiative. Let their first turns pass at
	# the authored positions, through the same defend command the player uses.
	for turn in 2:
		if field.get("charges", {}).has(FOX): break
		hud._select_action("defend")
		field = hud.state_snapshot()
	var charge: Dictionary = field.get("charges", {}).get(FOX, {})
	if not check(charge.get("responseUnitId") == "mira" and field.units.mira.cell in charge.get("cells", []),
		"fox did not warn at its first opportunity: " + str(field.log)): return
	if Combat.current_unit_id(field) == "protagonist":
		hud._select_action("defend")
		field = hud.state_snapshot()
	if not check(Combat.current_unit_id(field) == "mira" and field.get("charges", {}).has(FOX),
		"Mira did not get a turn to react to the warning"): return
	var hint := hud.find_child("CombatChargeWarning", true, false) as Label
	if not check(hint != null and hint.is_visible_in_tree() and hint.text.contains("Лисий выпад"),
		"opening charge warning was not visible"): return
	await ticks(48)
	await capture_tactics("lake-fox-natural-pair-opening")
	var refuge := Vector2i(2, 4)
	var dodge := Grid.command_preview(field, "defend", "mira", refuge)
	if not check(dodge.get("ok", false) and Combat.commit(field, dodge).units.mira.cell == refuge
		and refuge not in charge.cells, "Mira cannot step out of the opening warning"): return
	var gust := Grid.approach_command_preview(field, "gust", FOX)
	if not check(gust.get("ok", false), "Gust is unavailable: " + str(gust.get("error", ""))): return
	# Verify the hit consequence independently of the live seed's miss chance.
	var gust_state := field.duplicate(true)
	for seed in range(1, 100):
		gust_state.rngSeed = seed
		gust = Grid.approach_command_preview(gust_state, "gust", FOX)
		if gust.get("moves", {}).has(FOX): break
	if not check(gust.get("moves", {}).has(FOX)
		and not Combat.commit(gust_state, gust).get("charges", {}).has(FOX),
		"Mira cannot cancel the opening charge with Gust: " + str(gust.get("summary", ""))): return
	var copy := Combat.describe_intent(field, "gust", FOX, gust.get("approachDestination", Combat.INVALID_CELL),
		{}, field.units[FOX].cell, gust)
	if not check(copy.contains("При попадании") and copy.contains("сорвёт подготовку"),
		"Gust did not explain the conditional interruption"): return
	var result := field.duplicate(true)
	result.units[FOX].hp = 0
	var error := EmberCombatTransition.finish(self, "victory", state, result)
	await ticks(25)
	if check(error == OK and followers.can_process() and followers.view_state().count == 1,
		"pair did not return to exploration"):
		print("PASS Lake fox opening: slot UI, pair in battle, natural warning, dodge and Gust previews, return")


func test_lake_beetle() -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var host := current_scene.get_node("Map/Props/LakeBeetlePass")
	var entry := host.get_node("BattleEntry") as Area3D
	var ground: Dictionary = map.surface_floor_sample(entry.global_position + Vector3.UP * 2.0)
	player.global_position = ground.position + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	followers.reset_to_leader()
	for frame in 300:
		if host.battle != null and host.presentation_complete: break
		await physics_frame
	if not check(host.battle != null and host.presentation_complete, "beetle Area entry: " + host.last_error):
		return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	if not start_lake_battle(hud, "beetle"): return
	var staged: Dictionary = hud._state.duplicate(true)
	staged.units.lake_armored_beetle.nextAt = 0.0
	staged.units.mira.nextAt = 0.1
	staged.units.protagonist.nextAt = 200.0
	staged.units.lake_marksman.nextAt = 100.0
	staged.units.mira.cell = Vector2i(2, 2)
	staged.units.protagonist.cell = Vector2i(2, 3)
	# Leave the shove landing and dodge cells clear with either party size.
	if staged.units.has("orik"):
		staged.units.orik.cell = Vector2i(0, 0)
	if staged.units.has("sena"):
		staged.units.sena.cell = Vector2i(0, 5)
	var strike_cell: Vector2i = staged.units.mira.cell
	var warning := Grid.enemy_command(staged, true)
	if not check(warning.get("prepareCharge", {}).get("cells", []).has(strike_cell),
		"beetle did not warn on the passage: " + str(warning)): return
	hud._state = staged
	hud._refresh()
	await ticks(16)
	hud._advance_enemy_turns()
	hud._refresh()
	await ticks(24)
	var prepared: Dictionary = hud._state.duplicate(true)
	var hint: Label = hud.find_child("CombatChargeWarning", true, false)
	var visual: Node = host.battle.get_node("Arena").find_child("CombatVisual", true, false)
	if not check(visual != null and visual.has_method("play_combat_clip") and hint != null
		and hint.visible and hint.text.contains("Толчок рогом") and Combat.current_unit_id(prepared) == "mira",
		"beetle model or readable warning missing"): return
	await capture_tactics("lake-beetle-warning")
	var firing := await execute_tactics_turn(hud, prepared, "lake_marksman")
	var lane := Combat.charge_cells(prepared)
	if not check(firing.get("actionId") == "raider_shot"
		and not lane.has(firing.get("moves", {}).get("lake_marksman", prepared.units.lake_marksman.cell)),
		"marksman did not attack from a position off the lane: " + str(firing)): return
	for dodge in [false, true]:
		var response_cell := Vector2i(1, 3) if dodge else strike_cell
		var response := Grid.command_preview(prepared, "defend", "mira", response_cell)
		if not check(response.get("ok", false), "beetle response could not commit"): return
		var answered := Combat.commit(prepared, response)
		answered.units.lake_armored_beetle.nextAt = 0.0
		answered.units.mira.nextAt = 0.1
		var seed := 1
		for candidate in range(1, 100):
			answered.rngSeed = candidate
			var next := Grid.enemy_command(answered)
			if dodge or next.get("moves", {}).has("mira"):
				seed = candidate
				break
		var release := await execute_tactics_turn(hud, answered, "lake_armored_beetle", seed)
		if not check(release.get("releaseCharge", false) and Combat.charge_cells(hud._state).is_empty(),
			"beetle did not clear warning on release"): return
		var final: Dictionary = hud._state.units.mira
		if not check((final.cell == response_cell and final.hp == answered.units.mira.hp) if dodge
			else (final.cell == Vector2i(1, 2) and final.hp < answered.units.mira.hp),
			"beetle did not respect response %s: %s" % [dodge, release]): return
		await capture_tactics("lake-beetle-dodge" if dodge else "lake-beetle-shove")
	var result: Dictionary = hud._state.duplicate(true)
	for unit in result.units.values():
		if unit.team == "enemy": unit.hp = 0
	var error := EmberCombatTransition.finish(self, "victory", state, result)
	await ticks(25)
	if check(error == OK and host.battle == null and followers.can_process(), "beetle encounter did not return to lake"):
		print("PASS Lake beetle: area, rigged model, warning, marksman outside lane, shove, dodge, return")


func test_lake_tactics(prepared_only := false) -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
	var host := current_scene.get_node("Map/Props/LakeTactics")
	var entry := host.get_node("BattleEntry") as Area3D
	var target: Vector3 = map.surface_floor_sample(entry.global_position + Vector3.UP * 2.0).position
	player.global_position = target + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	followers.reset_to_leader()
	for i in 300:
		if host.battle != null and host.presentation_complete: break
		await physics_frame
	if not check(host.battle != null and host.presentation_complete,
		"tactics trial did not enter from its scene Area: %s / player %s / entry %s" % [host.last_error, player.global_position, entry.global_position]): return
	var hud: Node = host.battle.get_node("CombatHUDLayer/CombatHUD")
	if not start_lake_battle(hud, "tactics"): return
	var snapshot: Dictionary = hud._state.duplicate(true)
	if not check(snapshot.encounterId == "lake_tactics" and snapshot.units.has("lake_marksman")
		and snapshot.units.has("lake_storm_wisp"), "encounter roster did not load"): return
	var field: Dictionary = snapshot.fieldGeometry
	if not check(field.blocked.has(Vector2i(3, 1)), "cover did not enter physical battle geometry"): return
	if prepared_only:
		await test_prepared_area_on_lake(hud, snapshot)
		return
	# Keep the two other deployed heroes clear of the controlled firing and conduction lanes.
	if snapshot.units.has("orik"):
		snapshot.units.orik.cell = Vector2i(0, 0)
	if snapshot.units.has("sena"):
		snapshot.units.sena.cell = Vector2i(0, 5)
	var state_for_shot := snapshot.duplicate(true)
	state_for_shot.units.mira.cell = Vector2i(2, 1)
	state_for_shot.units.protagonist.cell = Vector2i(1, 3)
	state_for_shot.units.lake_marksman.cell = Vector2i(5, 1)
	var shot := await execute_tactics_turn(hud, state_for_shot, "lake_marksman")
	var firing: Vector2i = shot.get("moves", {}).get("lake_marksman", Combat.INVALID_CELL)
	if not check(shot.get("actionId") == "raider_shot" and firing != Combat.INVALID_CELL
		and Terrain.has_line_of_sight(state_for_shot, firing, state_for_shot.units[shot.targetId].cell), "marksman did not find firing line: " + str(shot)): return
	await capture_tactics("lake-marksman")

	var storm := snapshot.duplicate(true)
	storm.units.mira.cell = Vector2i(4, 3)
	storm.units.protagonist.cell = Vector2i(4, 2)
	storm.units.lake_storm_wisp.cell = Vector2i(5, 3)
	storm.units.lake_storm_wisp.moveRange = 0
	storm.units.lake_marksman.cell = Vector2i(3, 3)
	var safe := await execute_tactics_turn(hud, storm, "lake_storm_wisp")
	if not check(safe.get("ok", false) and safe.get("actionId") != "spark", "wisp did not avoid ally chain: " + str(safe)): return
	await capture_tactics("lake-elemental-safe")
	storm.units.lake_marksman.cell = Vector2i(5, 1)
	var chain := await execute_tactics_turn(hud, storm, "lake_storm_wisp")
	if not check(chain.get("actionId") == "spark" and chain.get("damage", {}).has("mira")
		and chain.get("damage", {}).has("protagonist") and not chain.get("damage", {}).has("lake_marksman"),
		"wisp did not conduct through both heroes: " + str(chain)): return
	await capture_tactics("lake-elemental-chain")

	var coordination := storm.duplicate(true)
	coordination.units.lake_marksman.cell = Vector2i(3, 3)
	coordination.units.lake_marksman.moveRange = 1
	var spent := coordination.duplicate(true)
	spent.units.lake_storm_wisp.mp = 0
	var ordinary := await execute_tactics_turn(hud, spent, "lake_marksman")
	var ordinary_cell: Vector2i = ordinary.get("moves", {}).get("lake_marksman", Vector2i(3, 3))
	if not check(ordinary.get("actionId") == "raider_shot"
		and "wet" in Terrain.cell_definition(spent, ordinary_cell).get("tags", []),
		"without a usable chain the marksman did not pick its ordinary wet firing cell"): return
	var paired := await execute_tactics_turn(hud, coordination, "lake_marksman")
	var paired_cell: Vector2i = paired.get("moves", {}).get("lake_marksman", Vector2i(3, 3))
	if not check(paired.get("actionId") == "raider_shot"
		and paired.get("aiDecision", {}).get("allyChainAvailable", false)
		and "wet" not in Terrain.cell_definition(coordination, paired_cell).get("tags", []),
		"marksman did not step to dry ground while maintaining a shot: " + str(paired)): return
	await capture_tactics("lake-coordination-marksman")
	var opening := await execute_tactics_turn(hud, hud._state, "lake_storm_wisp", 2)
	if not check(opening.get("actionId") == "spark" and opening.get("damage", {}).has("mira")
		and opening.get("damage", {}).has("protagonist") and not opening.get("damage", {}).has("lake_marksman"),
		"wisp did not use the opening left by the marksman: " + str(opening)): return
	await capture_tactics("lake-coordination-chain")
	var result: Dictionary = hud._state.duplicate(true)
	for unit in result.units.values():
		if unit.team == "enemy": unit.hp = 0
	var error := EmberCombatTransition.finish(self, "victory", state, result)
	await ticks(25)
	if check(error == OK and host.battle == null and followers.can_process(), "tactics trial did not return to lake"):
		print("PASS Lake tactics: Area entry, marksman firing line, avoided ally chain, hit both wet heroes, coordinated firing positions, return")


func test_prepared_area_on_lake(hud: Node, field: Dictionary) -> void:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	const ACTION := "frost_line"
	const TARGET := "lake_marksman"
	field.units.mira.merge({"cell": Vector2i(2, 1), "nextAt": 0.0, "speed": 10}, true)
	field.units.mira.actions.append(ACTION)
	field.units.protagonist.merge({"cell": Vector2i(3, 4), "nextAt": 5.0, "speed": 8}, true)
	field.units.protagonist.actions.append("gust")
	field.units[TARGET].merge({"cell": Vector2i(3, 3), "nextAt": 500.0}, true)
	field.units.lake_storm_wisp.merge({"cell": Vector2i(6, 2), "nextAt": 500.0}, true)
	hud._state = field
	hud._refresh()
	hud._select_action(ACTION)
	var aim := Vector2i(3, 3)
	hud._on_grid_cell_hovered(aim)
	var announced: Array = hud._action_plan.get("footprint", [])
	if not check(announced.size() == 3 and aim in announced and field.units.mira.cell not in announced,
			"3D hover did not use the authored length: " + str(hud._action_plan)): return
	hud._on_grid_cell_chosen(aim, TARGET)
	var preparing: Dictionary = hud.state_snapshot()
	var cast: Dictionary = preparing.get("charges", {}).get("mira", {})
	if not check(cast.get("cells", []) == announced and Combat.current_unit_id(preparing) == "protagonist",
			"confirm did not announce the same zone and give Kai a turn"): return
	await ticks(24)
	await capture_tactics("lake-prepared-frost-line")
	var gust := {}
	for seed in range(1, 100):
		preparing.rngSeed = seed
		gust = Grid.approach_command_preview(preparing, "gust", TARGET)
		if gust.get("moves", {}).has(TARGET): break
	if not check(gust.get("moves", {}).has(TARGET) and gust.moves[TARGET] not in announced,
			"Kai could not clear the marked target with Gust"): return
	hud._state = preparing
	hud._refresh()
	hud._select_action("gust")
	hud._select_target(TARGET)
	var released: Dictionary = hud.state_snapshot()
	if check(not released.get("charges", {}).has("mira")
			and released.units[TARGET].cell == gust.moves[TARGET]
			and not released.units[TARGET].statuses.has("frozen")
			and released.units.mira.mp == preparing.units.mira.mp,
		"selected line followed the displaced marksman or charged MP again"):
		print("PASS Lake prepared line: 3D footprint, same declared zone, intervening move and automatic release")


func start_lake_battle(hud: Node, encounter: String) -> bool:
	var opening: Dictionary = hud.state_snapshot()
	var setup: Dictionary = hud.deployment_snapshot()
	var cells: Array[Vector2i] = setup.allowedCells
	var errors := DeploymentGrid.deployment_validation_errors(opening, cells, setup.placement)
	if not check(errors.is_empty(), "%s initial placement: %s" % [encounter, errors]): return false
	var manual := DeploymentGrid.deployment_enabled(opening, cells)
	if not check(setup.active == manual and not hud.entry_transition_active,
		"%s deployment state disagrees with the available slots" % encounter): return false
	if manual:
		var start := hud.find_child("CombatDeploymentReadyStart", true, false) as Button
		if not check(start != null and start.is_visible_in_tree() and not start.disabled,
			"%s did not offer Start Battle" % encounter): return false
		start.pressed.emit()
	if not check(not hud.deployment_snapshot().active, "%s battle did not start" % encounter): return false
	var started: Dictionary = hud.state_snapshot()
	for hero_id in setup.placement:
		if not check(started.units[hero_id].cell == setup.placement[hero_id],
			"%s moved %s off the validated starting cell" % [encounter, hero_id]): return false
	print("Lake deployment ", encounter, ": ", "manual-confirmed" if manual else "automatic",
		" (", setup.placement.size(), "/", cells.size(), ")")
	return true


func execute_tactics_turn(hud: Node, battle: Dictionary, actor_id: String, seed := 1) -> Dictionary:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var ready := battle.duplicate(true)
	ready.rngSeed = seed
	for id in ready.units:
		ready.units[id].nextAt = 0.0 if id == actor_id else (0.1 if ready.units[id].team == "hero" else 100.0)
	hud._state = ready
	hud._refresh()
	await ticks(8)
	var before: Dictionary = hud._state.duplicate(true)
	var command := Grid.enemy_command(before, true)
	hud._advance_enemy_turns()
	if not check(command.get("ok", false) and hud._state == Combat.commit(before, command)
		and int(hud._state.turn) == int(before.turn) + 1, "tactics turn was not committed: %s / %s, turns %s → %s" % [actor_id, command.get("summary", command.get("error", "")), before.turn, hud._state.turn]):
		return {}
	hud._refresh()
	print("Lake tactics ", actor_id, ": ", command.get("summary", ""))
	await ticks(46)
	return command


func capture_tactics(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://" + label + ".png")


func test_boar_charge(hud: Node) -> bool:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var original: Dictionary = hud._state.duplicate(true)
	var poses := find_charge_fixture(original)
	if not check(not poses.is_empty(), "no supported charge line on real lake terrain"): return false
	for dodge in [false, true]:
		var battle := original.duplicate(true)
		battle.units.shore_boar.cell = poses.origin
		battle.units.mira.cell = poses.target
		battle.units.protagonist.cell = poses.partner
		battle.units.shore_boar.nextAt = 0.0
		battle.units.mira.nextAt = 0.1
		battle.units.protagonist.nextAt = 300.0
		battle.rngSeed = 1
		hud._state = battle
		hud._refresh()
		await ticks(16)
		hud._advance_enemy_turns()
		hud._refresh()
		await ticks(24)
		var prepared: Dictionary = hud._state.duplicate(true)
		var line := Combat.charge_cells(prepared)
		if not check(line.has(poses.target) and Combat.current_unit_id(prepared) == "mira",
			"warning did not leave Mira a response turn"): return false
		var hint: Label = hud.get_node_or_null("CombatChargeWarning")
		if hint == null: hint = hud.find_child("CombatChargeWarning", true, false)
		if not check(hint != null and hint.visible and hint.text.contains("выйди с красной полосы")
			and not hint.text.contains("бросок"),
			"visible warning was absent or leaked a roll"): return false
		if dodge:
			await capture_tactics("lake-boar-charge-warning")
		var destination: Vector2i = poses.dodge if dodge else poses.target
		var response := Grid.command_preview(prepared, "defend", "mira", destination)
		if not check(response.get("ok", false), "Mira cannot respond to the warning"): return false
		# Defend is fast; Mira can have another scheduled turn before the charge.
		# Exercise those intervening turns using the same resolver and stay on the chosen cell.
		var after_response := Combat.commit(prepared, response)
		for turn in 8:
			if Combat.current_unit_id(after_response) == "shore_boar": break
			var wait := Grid.command_preview(after_response, "defend", "mira", destination)
			if not check(wait.get("ok", false), "response turn could not advance"): return false
			after_response = Combat.commit(after_response, wait)
		if not check(Combat.current_unit_id(after_response) == "shore_boar", "charge release never reached"): return false
		for seed in range(1, 30):
			after_response.rngSeed = seed
			if dodge or Grid.enemy_command(after_response).get("damage", {}).has("mira"): break
		hud._state = after_response
		hud._refresh()
		await ticks(24)
		hud._advance_enemy_turns()
		hud._refresh()
		await ticks(55)
		var after: Dictionary = hud._state
		if not check(bool(after.units.mira.hp == original.units.mira.hp) == dodge
			and Combat.charge_cells(after).is_empty()
			and after.units.shore_boar.cell != poses.origin,
			"charge did not respect response %s: %s" % [dodge, after.log]): return false
		await capture_tactics("lake-boar-charge-dodge" if dodge else "lake-boar-charge-hit")
	print("PASS Lake charge: marked line, response turn, standing hit, sideways dodge and cleanup")
	return true


func find_charge_fixture(state_for_field: Dictionary) -> Dictionary:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var fixture := state_for_field.duplicate(true)
	fixture.units.shore_boar.nextAt = 0.0
	fixture.units.mira.nextAt = 0.1
	fixture.units.protagonist.nextAt = 300.0
	var cells: Array = fixture.fieldGeometry.offsets.keys()
	for origin: Vector2i in cells:
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var target := origin + direction * 3
			var dodge := target + Vector2i(-direction.y, direction.x)
			if target not in cells or dodge not in cells: continue
			fixture.units.shore_boar.cell = origin
			fixture.units.mira.cell = target
			for partner: Vector2i in cells:
				if partner in [origin, target, dodge]: continue
				fixture.units.protagonist.cell = partner
				var prepare := Grid.enemy_command(fixture)
				if target not in prepare.get("prepareCharge", {}).get("cells", []): continue
				var staged := Combat.commit(fixture, prepare)
				if not Grid.command_preview(staged, "defend", "mira", dodge).get("ok", false): continue
				return {"origin": origin, "target": target, "dodge": dodge, "partner": partner}
	return {}


func test_boar_turn(hud: Node) -> bool:
	const Combat = preload("res://scripts/prototypes/ember_combat_prototype.gd")
	const Grid = preload("res://scripts/prototypes/ember_combat_grid.gd")
	var battle: Dictionary = hud._state
	for id in battle.units:
		battle.units[id].nextAt = 0.0 if id == "shore_boar" else 0.1
	var before := battle.duplicate(true)
	var decision := Grid.enemy_command(before, true)
	if not check(decision.get("ok", false) and decision.get("aiProfileId") == "relentless"
		and decision.get("aiDecision", {}).get("reason") in ["action", "pursuit", "charge"], "boar could not choose a legal move"): return false
	hud._advance_enemy_turns()
	if not check(hud._state == Combat.commit(before, decision) and int(hud._state.turn) == int(before.turn) + 1,
		"world combat did not commit the selected boar turn"): return false
	hud._refresh()
	await ticks(55)
	if "capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://lake-boar-ai.png")
	print("PASS Lake boar turn: ", decision.get("aiDecision"), " / ", decision.get("summary"))
	return true

func send_tab() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_TAB
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)

func move_action(action: String, strength: float) -> void:
	if strength > 0.001:
		Input.action_press(action, strength)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func check(condition: bool, message: String) -> bool:
	if not condition:
		failed = true
		push_error(message)
	return condition
