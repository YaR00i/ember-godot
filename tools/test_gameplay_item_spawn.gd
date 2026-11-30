extends SceneTree
## Spawn the actual player against the stock and an edited Studio resource.
const Studio = preload("res://addons/animation_workshop/catalog.gd")
const Import = preload("res://addons/animation_workshop/character_import.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const Regrip = preload("res://addons/animation_workshop/regrip.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Review = preload("res://addons/animation_workshop/review_set.gd")
const Assignments = preload("res://scripts/ember_actor_animations.gd")
const DAGGER_ITEM := "qa_studio_dagger"
const CASES := {"protagonist": "sword", "mira": "staff"}
var failures: Array[String] = []
var completed := 0

# Observe damage dispatch without spawning a destructible or damaging party members.
class ProbePlayer extends EmberPlayer:
	var hits := 0

	func _resolve_world_strike(_direction: Vector3) -> bool:
		hits += 1
		return true

func press_primary(player: EmberPlayer) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	player._next_world_strike_ms = 0
	player._unhandled_input(press)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var state := root.get_node("EmberExploreProgress") as EmberExploreState
	var level := Node3D.new()
	root.add_child(level)
	current_scene = level
	state.persistence_enabled = false
	check(state.reset_new_game(), "canonical start recipe")
	state._item_definitions_cache = state._items().duplicate(true)
	state._item_definitions_cache[DAGGER_ITEM] = {"id": DAGGER_ITEM, "kind": "weapon_jrpg", "nameRu": "Test dagger", "atk": 2}
	state.inventory[DAGGER_ITEM] = 1
	var path := Assignments.EQUIPMENT_LIBRARY
	var original := load(path) as AnimationLibrary
	var tmp := "user://item-spawn-%d.res" % OS.get_process_id()
	for hero: String in CASES:
		await check_player(hero, CASES[hero], original, false)
	var edited := original.duplicate(true) as AnimationLibrary
	var profile := Profile.read(edited).duplicate(true)
	var studio := Studio.new()
	profile.items.dagger.equipment_item = DAGGER_ITEM
	if not profile.has("loadout"): profile.loadout = {}
	for id: String in ["sword", "staff", "dagger"]:
		var draw := Action.settings(edited.get_animation(id + "_draw"))
		var socket: Dictionary = profile.holsters[draw.holster].duplicate(true)
		var frame: Transform3D = socket.frame
		socket.frame = Transform3D(frame.basis.rotated(Vector3.UP, deg_to_rad(4)), frame.origin + Vector3(0.012, 0.004, 0.006))
		socket.authored = true
		var name := id + "_test_mount"
		profile.holsters[name] = socket
		studio._replace_item_socket(edited, profile, id, "holster", draw.holster, name)
		profile.loadout[id] = {"visible": false, "grip": draw.grip, "holster": name}
	studio.free()
	edited.set_meta(Profile.META, profile)
	if ResourceSaver.save(edited, tmp) == OK:
		var saved := ResourceLoader.load(tmp, "AnimationLibrary", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
		# The player's normal setup loads this path. Override only this test process.
		saved.take_over_path(path)
		for hero: String in CASES:
			await check_player(hero, CASES[hero], saved, true)
		original.take_over_path(path)
		DirAccess.remove_absolute(tmp)
	else:
		failures.append("Could not save fitted Studio library")
	check(completed == 4, "Expected all four player configurations to complete")
	for message in failures: push_error(message)
	print("GAMEPLAY_ITEM_SPAWN ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)

func check_player(hero: String, item: String, source: AnimationLibrary, edited: bool) -> void:
	var player := ProbePlayer.new()
	player.tile_size = 1.0
	player.progress_state = root.get_node("EmberExploreProgress")
	root.add_child(player)
	player.set_physics_process(false)
	player.controlled_hero_id = hero
	player._refresh_active_visual()
	var visual = player._hoshi_visual
	var rt = visual.animation_runtime if visual != null else null
	var label := "%s/%s %s" % [hero, item, "fitted" if edited else "stock"]
	var state := player.progress_state as EmberExploreState
	var game_id := str(Profile.read(source).items[item].get("equipment_item", ""))
	var slot_value: Variant = state.party_member_view(hero).equipment.get("weapon")
	check(not game_id.is_empty() and slot_value == game_id, "%s inventory=%s studio=%s" % [label, slot_value, game_id])
	var data := Action.settings(source.get_animation(item + "_draw"))
	if rt == null or not rt.mounts.has(item):
		failures.append(label + " missing at spawn")
		player.free()
		return
	var mount: Dictionary = rt.mounts[item]
	var prop: Node3D = mount.node
	check(prop.is_visible_in_tree() and rt.active_id.is_empty(), label + " expected visible holstered item")
	check(mount.grip == data.grip and mount.holster == data.holster, label + " wrong Studio binding on spawn")
	visual.set_process(false)
	if not rt.profile.holsters.has(data.holster) or not rt.profile.grips.has(data.grip):
		failures.append(label + " lost Studio socket")
		player.free()
		return
	var driver: Skeleton3D = visual.skeleton
	if edited:
		var authored := Profile.read(source)
		var model := (load(authored.scene) as PackedScene).instantiate()
		var expected := Import.adapt_binding(authored.holsters[data.holster], Review.skeleton_in(model), driver)
		model.free()
		var fitted: Transform3D = rt.profile.holsters[data.holster].frame
		var expected_frame: Transform3D = expected.frame
		check(fitted.is_equal_approx(expected_frame), label + " lost edited position or rotation during adaptation")
	driver.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	visual.motion.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	visual.motion.play(visual._select_motion())
	var rig := driver
	if visual.avatar.has_meta("act_preview_visual"):
		var published: Node3D = visual.avatar.get_meta("act_preview_visual")
		if published.get_meta("ember_replace_parts", []).is_empty(): rig = Review.skeleton_in(published)
	var transfers := {}
	rt.marker_reached.connect(func(marker: StringName, _clip: StringName):
		if marker in [&"grip", &"release"]:
			transfers[marker] = Vector2(rt.handoff_error_mm, rt.handoff_angle_deg))
	var samples := {"stowed": 0, "held": 0}
	var errors := {"stowed": Vector2.ZERO, "held": Vector2.ZERO}
	var measure := func():
		var held: bool = rt.active_id == item
		var key := "held" if held else "stowed"
		var binding: Dictionary = rt.profile.grips[data.grip] if held else rt.profile.holsters[data.holster]
		var anchor: Transform3D = rt.profile.items[item].primary if held else rt.profile.items[item].get("stow", rt.profile.items[item].primary)
		samples[key] += 1
		var grip_offset := Transform3D.IDENTITY
		var row: Array = rt._prop_pose(item)
		if held and not row.is_empty() and row[1] == "main":
			grip_offset = Regrip.offset(row)
		errors[key] = errors[key].max(socket_gap(rig, prop, binding, anchor, grip_offset))
	driver.skeleton_updated.connect(measure)
	var adjacent := {}
	var held_last: bool = false
	var previous: Transform3D = visual.avatar.global_transform.affine_inverse() * prop.global_transform
	for phase in ["spawn", "draw", "stow"]:
		var frames := 3
		if phase != "spawn":
			var clip_name := StringName(item + "_" + phase)
			var err := ""
			if phase == "draw":
				press_primary(player)
				if rt.actions.is_empty() or rt.actions.back().id != clip_name:
					err = "LMB did not start " + clip_name
				check(player.hits == 0, label + " draw attempted to deal damage")
			else:
				err = player.play_assigned_animation(clip_name)
			check(err.is_empty(), label + " cannot play " + str(clip_name) + ": " + err)
			if not err.is_empty(): break
			frames = ceili(rt.library.get_animation(clip_name).length * 60.0) + 3
		for _i in frames:
			visual.motion.advance(1.0 / 60.0)
			driver.advance(1.0 / 60.0)
			await process_frame
			var held_now: bool = rt.active_id == item
			var current: Transform3D = visual.avatar.global_transform.affine_inverse() * prop.global_transform
			if held_now != held_last:
				adjacent[phase] = transform_gap(previous, current)
			previous = current
			held_last = held_now
		if phase == "draw":
			check(rt.active_id == item and prop.is_visible_in_tree(), label + " item missing from hand after draw")
		if phase == "draw" and item == "sword" and not rt.library.has_animation(&"sword_strike"):
			# Exercise the unassigned fallback independently of the hero's published combo.
			var configured: Dictionary = rt.primary_slots
			rt.primary_slots = {}
			press_primary(player)
			check(player.hits == 0 and rt.actions.is_empty(), label + " primary without strike clip attempted an attack")
			rt.primary_slots = configured
	for marker in [&"grip", &"release"]:
		var jump: Vector2 = transfers.get(marker, Vector2(INF, INF))
		check(jump.x < 5.0 and jump.y < 5.0, "%s %s jump %s mm/deg" % [label, marker, jump])
	# A small physical step between 60 Hz samples is expected while docking a moving prop.
	for phase in ["draw", "stow"]:
		var step: Vector2 = adjacent.get(phase, Vector2(INF, INF))
		check(step.x < 20.0 and step.y < 5.0, "%s %s adjacent frames %s mm/deg" % [label, phase, step])
	for key in errors:
		var error: Vector2 = errors[key]
		check(samples[key] > 0 and error.x < 1.0 and error.y < 1.0, "%s %s error %s mm/deg" % [label, key, error])
	check(rt.active_id.is_empty(), label + " still in hand after stow")
	print("SPAWN ", label, " sockets ", errors, " handoffs ", transfers, " adjacent ", adjacent)
	driver.skeleton_updated.disconnect(measure)
	if edited:
		check(state.equip_item_for_member(hero, DAGGER_ITEM).ok, label + " could not equip dagger from inventory")
		if rt.mounts.has("dagger"):
			var dagger_mount: Dictionary = rt.mounts.dagger
			var socket_id: String = Action.settings(source.get_animation("dagger_draw")).holster
			check(dagger_mount.holster == socket_id and dagger_mount.node.is_visible_in_tree() and not prop.is_visible_in_tree(), label + " expected only fitted dagger after equip")
			driver.advance(0.0)
			await process_frame
			var dagger: Dictionary = rt.profile.items.dagger
			var dagger_gap := socket_gap(rig, dagger_mount.node, rt.profile.holsters[socket_id], dagger.get("stow", dagger.primary))
			check(dagger_gap.x < 1.0 and dagger_gap.y < 1.0, label + " equipped dagger missed fitted holster " + str(dagger_gap))
		else:
			failures.append(label + " equipped item missing")
		check(state.unequip_slot_for_member(hero, "weapon").ok, label + " failed to unequip dagger")
		check(not prop.is_visible_in_tree() and rt.active_id.is_empty(), label + " unequip restored a phantom starting weapon")
		check(not player.uses_trial_staff(), label + " empty hand still allows staff magic")
		press_primary(player)
		check(rt.actions.is_empty(), label + " unequipped weapon still draws on LMB")
		check(state.equip_item_for_member(hero, game_id).ok, label + " could not re-equip starting item")
		check(prop.is_visible_in_tree() and rt.equipped_visual == item, label + " re-equip failed to restore correct visual")
		if rt.mounts.has("dagger"):
			check(not rt.mounts.dagger.node.is_visible_in_tree(), label + " unequipped dagger remained visible")
		var other_hero := "protagonist" if hero == "mira" else "mira"
		var other_item := str(CASES[other_hero])
		var other_game_id := str(Profile.read(source).items[other_item].get("equipment_item", ""))
		check(state.unequip_slot_for_member(other_hero, "weapon").ok, label + " could not lend the other party weapon")
		check(state.equip_item_for_member(hero, other_game_id).ok, label + " failed cross-hero equip")
		check(player.uses_trial_staff() == (other_item == "staff"), label + " staff capability follows wrong hero")
		press_primary(player)
		var other_draw := StringName(other_item + "_draw")
		check(not rt.actions.is_empty() and rt.actions.back().id == other_draw, label + " primary failed after weapon swap")
		for _sample in ceili(rt.library.get_animation(other_draw).length * 60) + 2:
			visual.motion.advance(1.0 / 60.0)
			driver.advance(1.0 / 60.0)
			await process_frame
		check(rt.active_id == other_item, label + " swapped weapon did not reach hand")
		if other_item == "staff":
			press_primary(player)
			check(not rt.actions.is_empty() and rt.actions.back().id == &"staff_cast", label + " equipped staff cannot cast")
			for _sample in ceili(rt.library.get_animation(&"staff_cast").length * 60) + 2:
				visual.motion.advance(1.0 / 60.0)
				driver.advance(1.0 / 60.0)
				await process_frame
			check(visual._spell_released and not player._staff_shot_pending, label + " equipped staff did not release projectile")
		check(state.equip_item_for_member(hero, game_id).ok, label + " failed to restore own weapon")
		check(state.equip_item_for_member(other_hero, other_game_id).ok, label + " failed to return lent weapon")
		check(rt.active_id.is_empty() and prop.is_visible_in_tree(), label + " stale weapon after swapping while held")
	completed += 1
	player.free()
	await process_frame

func socket_gap(rig: Skeleton3D, prop: Node3D, binding: Dictionary, anchor: Transform3D, grip_offset := Transform3D.IDENTITY) -> Vector2:
	var expected := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(binding.bone)) * (binding.frame as Transform3D) * grip_offset
	var observed := prop.global_transform * anchor
	return transform_gap(expected, observed)

func transform_gap(expected: Transform3D, observed: Transform3D) -> Vector2:
	var distance_mm := expected.origin.distance_to(observed.origin) * 1000.0
	var expected_rotation := expected.basis.orthonormalized().get_rotation_quaternion()
	var observed_rotation := observed.basis.orthonormalized().get_rotation_quaternion()
	return Vector2(distance_mm, rad_to_deg(expected_rotation.angle_to(observed_rotation)))
