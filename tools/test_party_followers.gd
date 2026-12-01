extends SceneTree
## Exploration party projection: one leader/controller, three visible companions,
## a safe trail mode and a bounded lively formation mode.

const Followers := preload("res://scripts/ember_party_followers.gd")
const HeroScale := preload("res://scripts/ember_exploration_hero_scale.gd")
const HeroVisual := preload("res://scripts/ember_hoshi_visual.gd")
const Fixture = preload("res://tools/fixtures/ember_party_test_fixture.gd")
var _setup: Dictionary


func _init() -> void:
	_setup = Fixture.prepare(self)
	if _setup.refused:
		quit.call_deferred(2)
		return
	_run_and_quit.call_deferred()


func _run_and_quit() -> void:
	var errors: Array[String] = []
	if _setup.error != OK or not _setup.progress_isolated:
		printerr("FAIL native party fixture preparation")
		quit(1)
		return
	var toggle_micros := 0
	var leader_switch_micros := 0
	var progress := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
	if progress != null:
		progress.persistence_enabled = false
		progress.restore_enabled = false
		progress.reset_new_game()
		progress.set_active_hero_ids(EmberPartyState.HERO_IDS, false)
	var sandbox: Node3D = _setup.scene.instantiate()
	root.add_child(sandbox)
	await process_frame
	await physics_frame
	var player := sandbox.get_node_or_null("Player") as EmberPlayer
	var followers := sandbox.get_node_or_null("PartyFollowers")
	var toggle := sandbox.find_child("PartyFollowModeButton", true, false) as Button
	if player == null or followers == null or toggle == null:
		errors.append("exploration scene lost leader/followers/toggle wiring")
	else:
		if player.progress_state != progress or followers.progress_state != progress:
			errors.append("leader/followers do not share the real progress owner")
		if sandbox.find_children("*", "CharacterBody3D", true, false).size() != 1:
			errors.append("party spawned more than one player physics controller")
		var player_shape := (player.get_node_or_null("Shape") as CollisionShape3D).shape as CapsuleShape3D
		if player_shape == null or not is_equal_approx(player_shape.height, HeroScale.height("protagonist", player.tile_size)):
			errors.append("leader collision is not 1.8 authored blocks high")
		elif not is_equal_approx(player_shape.radius, HeroScale.collision_radius(player.tile_size)):
			errors.append("leader lost its accepted stepping footprint")
		var initial: Dictionary = followers.view_state()
		if int(initial.get("count", 0)) != 3:
			errors.append("persistent four-person party did not project three companions")
		if str(initial.get("activeHeroId", "")) != "protagonist":
			errors.append("new exploration did not start with the protagonist as leader")
		var mira_controller := player.get_node_or_null("MiraVisual") as HeroVisual
		var mira_companion := followers.get_node_or_null("PartyFollower_mira/HeroVisual") as HeroVisual
		var kai_companion := followers.get_node_or_null("PartyFollower_protagonist/HeroVisual") as HeroVisual
		if ResourceLoader.exists(HeroVisual.AVATAR_PATH) and ResourceLoader.exists(HeroVisual.MOTION_PATH):
			if mira_controller == null or mira_companion == null or mira_controller.visible:
				errors.append("Mira's two role visuals were not prepared before the first leader switch")
			elif mira_controller.skeleton == mira_companion.skeleton or mira_controller.motion == mira_companion.motion:
				errors.append("Mira's role visuals share a live skeleton or motion player")
			if HeroVisual.kai_avatar() != null and kai_companion == null:
				errors.append("Kai's companion visual was not prepared while he led the party")
		for hero_id in ["mira", "orik", "sena"]:
			var follower := followers.get_node_or_null("PartyFollower_%s" % hero_id)
			var label := follower.get_node_or_null("Status") as Label3D if follower != null else null
			if follower == null or label == null or not label.text.contains("HP"):
				errors.append("%s has no visible exploration body/status" % hero_id)
			else:
				var body := follower.get_node_or_null("Body") as MeshInstance3D
				if body == null or not is_equal_approx((body.mesh as CapsuleMesh).height, HeroScale.height(hero_id, player.tile_size)):
					errors.append("%s follower has wrong block scale" % hero_id)
		for frame in 24:
			await physics_frame
		# Exercise spacing on open ground, away from the compact fixture edges.
		player.global_position = Vector3(32, 5, 32)
		for frame in 12:
			await physics_frame
		followers.reset_to_leader()
		var formation_targets: Array[Vector3] = []
		for i in 3:
			formation_targets.append(followers.target_for(i, formation_targets))
		if formation_targets[0].distance_to(formation_targets[1]) < player.tile_size * 0.5:
			errors.append("formation did not spread companions around %s: %s" % [player.global_position, formation_targets])
		var progress_signal_count := {"value": 0}
		var count_progress_signal := func() -> void: progress_signal_count.value += 1
		progress.progress_changed.connect(count_progress_signal)
		var toggle_started := Time.get_ticks_usec()
		for probe in 40:
			followers.toggle_mode()
		toggle_micros = Time.get_ticks_usec() - toggle_started
		progress.progress_changed.disconnect(count_progress_signal)
		if progress_signal_count.value != 0:
			errors.append("formation toggle still fans out through gameplay progress listeners")
		if toggle_micros > 100000:
			errors.append("40 presentation-only formation toggles took %d us" % toggle_micros)
		var leader_started := Time.get_ticks_usec()
		for probe in 40:
			progress.next_exploration_leader()
		leader_switch_micros = Time.get_ticks_usec() - leader_started
		if leader_switch_micros > 100000:
			errors.append("40 live leader switches took %d us" % leader_switch_micros)
		var tab_event := InputEventKey.new()
		tab_event.physical_keycode = KEY_TAB
		tab_event.pressed = true
		# This scene is mounted as a fixture rather than SceneTree.current_scene,
		# so route the same event through its world-level input owner explicitly.
		var from := player.global_position
		var to: Vector3 = followers.get_node("PartyFollower_mira").global_position
		sandbox.call("_input", tab_event)
		if player.global_position != to or followers.get_node("PartyFollower_protagonist").global_position != from:
			errors.append("Tab did not take over Mira at her position and leave Kai in place")
		if mira_controller != null and player._hoshi_visual != mira_controller:
			errors.append("Tab replaced Mira's prepared controller visual")
		if kai_companion != null and followers.get_node_or_null("PartyFollower_protagonist/HeroVisual") != kai_companion:
			errors.append("Tab replaced Kai's prepared companion visual")
		await process_frame
		var protagonist_follower := followers.get_node_or_null("PartyFollower_protagonist") as Node3D
		var mira_follower := followers.get_node_or_null("PartyFollower_mira") as Node3D
		if player.controlled_hero_id != "mira" or progress.exploration_leader_id != "mira":
			errors.append("Tab did not switch the live exploration leader to Mira")
		elif not is_equal_approx(player_shape.height, HeroScale.height("mira", player.tile_size)):
			errors.append("Mira leader collision did not become 1.5 blocks high")
		elif protagonist_follower == null or not protagonist_follower.visible or mira_follower == null or mira_follower.visible:
			errors.append("Tab did not show the outgoing leader as a follower")
		elif not str(player.call("_health_text")).begins_with("Мира"):
			errors.append("live HUD did not change to the newly controlled hero")
		var protagonist_hp := int(progress.party_member_view("protagonist").get("hp", 0))
		var mira_hp := int(progress.party_member_view("mira").get("hp", 0))
		player.apply_damage(2.0)
		if (
			int(progress.party_member_view("mira").get("hp", 0)) != mira_hp - 2
			or int(progress.party_member_view("protagonist").get("hp", 0)) != protagonist_hp
		):
			errors.append("exploration damage did not follow the currently controlled hero")
		followers.set_mode(Followers.MODE_TRAIN)
		# Keep the measured 52-unit trail inside the small native ground.
		player.global_position = Vector3(32, 6, 60)
		followers.reset_to_leader()
		for step in 104:
			player.global_position.z -= 0.5
			await physics_frame
		var train_targets := [followers.target_for(0), followers.target_for(1), followers.target_for(2)]
		var leader_xz := Vector2(player.global_position.x, player.global_position.z)
		var d0 := leader_xz.distance_to(Vector2(train_targets[0].x, train_targets[0].z))
		var d1 := leader_xz.distance_to(Vector2(train_targets[1].x, train_targets[1].z))
		var d2 := leader_xz.distance_to(Vector2(train_targets[2].x, train_targets[2].z))
		if not (d0 < d1 and d1 < d2):
			errors.append("train mode does not preserve ordered spacing on the leader trail (%.2f/%.2f/%.2f)" % [d0, d1, d2])
		if not toggle.text.contains("Паровозик"):
			errors.append("mode toggle does not visibly name the active train mode")
		followers.toggle_mode()
		if str(followers.view_state().get("mode", "")) != Followers.MODE_FORMATION:
			errors.append("party mode toggle did not return to formation")
		if player.party_followers != followers:
			errors.append("existing player does not route the party mode shortcut")
		progress.set_active_hero_ids(["mira"], false)
		if int(followers.view_state().get("count", -1)) != 0 or player.controlled_hero_id != "mira":
			errors.append("solo Mira retained phantom followers or wrong leader")
		progress.set_active_hero_ids(["mira", "orik"], false)
		if int(followers.view_state().get("count", -1)) != 1:
			errors.append("same-leader membership change failed to rebuild followers")
		if "--capture-active" in OS.get_cmdline_user_args():
			await _capture_active("world")
			var inventory_ui := sandbox.get_node("CanvasLayer/InventoryUI") as EmberInventoryUi
			inventory_ui.open()
			await _capture_active("inventory")
			inventory_ui.close()
		progress.next_exploration_leader()
		progress.set_active_hero_ids(["mira"], false)
		var solo_position := player.global_position
		if player.controlled_hero_id != "mira" or progress.next_exploration_leader() != "mira" or player.global_position != solo_position:
			errors.append("solo Tab moved player or selected absent hero")
	sandbox.free()
	Fixture.verify_sources(_setup, errors)
	if not errors.is_empty():
		printerr("FAIL party followers")
		for error in errors:
			printerr(" - ", error)
		quit(1)
		return
	print("PASS party followers")
	print("  Tab takes over the selected hero in place and updates the live HUD")
	print("  40 presentation-only mode toggles: %d us" % toggle_micros)
	print("  40 live leader switches: %d us" % leader_switch_micros)
	print("  formation lives around the safe trail; train replays ordered positions")
	quit(0)


func _capture_active(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var directory := "user://ember-tests/active-party-capture-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := directory.path_join("pair-%s.png" % label)
	var error := root.get_texture().get_image().save_png(path)
	print("CAPTURE active party: ", ProjectSettings.globalize_path(path), " error=", error)
