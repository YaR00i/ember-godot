extends "res://tools/test_ember_nature_acceptance.gd"
## Runs the island's normal input and save owners in an isolated profile.

const Session := preload("res://scripts/ember_fishing_session.gd")
const Water := preload("res://scripts/ember_fishing_water.gd")
const Rules := preload("res://scripts/ember_fishing_rules.gd")
const Binding := preload("res://scripts/ember_fishing_input.gd")

var session: Session
var player: EmberPlayer
var progress: EmberExploreState
var options := PackedStringArray()
var _capture := false
var _frame_number := 0
var _next_frame := 0
var _record_phase := ""
var _caught := 0
var _audio: AudioEffectRecord
var _frame_times: FileAccess
var _record_at := 0
var _alternate_banks: Dictionary = {}
var _landing_cues: Array[Dictionary] = []


func _run() -> void:
	var profile := OS.get_environment("APPDATA").replace("\\", "/").get_file()
	if not profile.begins_with("acceptance-fishing"):
		printerr("FISHING requires a disposable APPDATA profile")
		quit(2)
		return
	options = OS.get_cmdline_user_args()
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	if options.has("--benchmark"):
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(2560, 1440)
	else:
		Engine.max_fps = 30
	for arg in options:
		if arg.begins_with("--frames="):
			frames = arg.trim_prefix("--frames=")
			DirAccess.make_dir_recursive_absolute(frames)
	create_timer(180.0).timeout.connect(func(): quit(3))
	change_scene_to_file(ISLAND)
	await scene_changed
	var map := current_scene.get_node("Map") as EmberMapLoader
	terrain = map.authored_terrain3d
	player = current_scene.get_node("Player") as EmberPlayer
	session = current_scene.get_node_or_null("FishingSession") as Session
	progress = player.progress_state
	if session != null:
		session._visual.cue_started.connect(func(id: String) -> void:
			if id in ["lift", "catch"]:
				_landing_cues.append({"id": id, "phase": session.phase, "at": Time.get_ticks_msec()}))
	if not check(session != null, "island provides a fishing session"): quit(1)
	if session == null: return
	water = current_scene.get_node("ConnectedWater")
	for i in 550:
		runoff = water.runoff
		if is_instance_valid(runoff) and runoff.initialized: break
		await process_frame
	if not check(is_instance_valid(runoff) and runoff.initialized, "ordinary island water initialized"):
		quit(1)
		return
	await create_timer(0.65).timeout
	var sites := {}
	if options.has("--cold"):
		check(progress.inventory.get("chapter1_raw_fish", 0) >= 5 and progress.inventory.get("chapter1_perch", 0) >= 5,
			"ten catches survived a fresh game process")
		check(progress.flags.has("fishing_record_chapter1_raw_fish"), "record survived a fresh game process")
		quit(1 if failed else 0)
		return
	var lake_only := options.has("--smoke")
	var requested := ["lake"] if lake_only else ["lake", "river", "sea"]
	for kind: String in requested:
		var site := _find_bank(kind)
		if check(not site.is_empty(), "found a solid cast position on " + kind):
			sites[kind] = site
	if failed:
		quit(1)
		return
	var lake: Dictionary = sites.lake
	var sea_options := ["--film", "--benchmark", "--float-wave", "--view-check", "--fish-pull", "--fish-breach"]
	await _move_to(sites.sea if sea_options.any(func(flag: String) -> bool: return options.has(flag)) else lake)
	if options.has("--fish-pull"):
		await _fish_pull()
		quit(1 if failed else 0)
		return
	if options.has("--fish-breach"):
		await _fish_breach()
		quit(1 if failed else 0)
		return
	if options.has("--float-wave"):
		await _float_wave_test()
		_outlet_wave_test()
		quit(1 if failed else 0)
		return
	if options.has("--routes"):
		await _routes(sites)
		quit(1 if failed else 0)
		return
	if options.has("--benchmark"):
		await _benchmark()
		quit(1 if failed else 0)
		return
	if options.has("--smoke") or options.has("--film") or options.has("--view-check"):
		await _single_round("" if options.has("--film") else "chapter1_raw_fish")
		quit(1 if failed else 0)
		return
	var hero := player.controlled_hero_id
	for kind: String in requested:
		await _move_to(sites[kind])
		session.tuning.wait_min = 0.75
		session.tuning.wait_max = 0.75
		await key(KEY_B)
		check(session.phase == "ready", "B starts %s fishing for %s" % [kind, player.controlled_hero_id])
		check(session._site.get("habitat") == kind, "cast uses the authored %s region" % kind)
		await key(KEY_F)
		check(await _until("wait", 2.5), "cast enters wait on " + kind)
		if session.phase == "wait":
			var first := session.fish_position
			await create_timer(0.48).timeout
			check(first.distance_to(session.fish_position) > 0.04, "fish swims under " + kind)
			check(is_instance_valid(session.bobber) and session.bobber.global_position.is_finite(), "floating body on " + kind)
		await key(KEY_ESCAPE)
		check(session.phase == "ready", "Esc cancels and allows recast")
		await key(KEY_B)
		check(not session.is_active() and not player.fishing_active, "B restores field controls")
		await key(KEY_TAB)
	check(player.controlled_hero_id != hero, "both protagonists swapped through Tab")
	await _move_to(lake)
	await _exercise_failures()
	await _exercise_interruption()
	session.tuning.wait_min = 0.28
	session.tuning.wait_max = 0.28
	session.tuning.fatigue_rate = 0.35
	for i in 10:
		if i == 5:
			session.stop()
			await key(KEY_TAB)
			await _move_to(lake)
		var species := "chapter1_raw_fish" if i % 2 == 0 else "chapter1_perch"
		await _single_round(species)
		if failed: break
	check(_caught == 10, "ten catches in one runtime")
	var expected := progress.inventory.duplicate()
	check(progress.save_slot(0), "catch inventory saved to a scratch slot")
	check(progress.load_slot(0) and expected == progress.inventory, "saved inventory reloads")
	check(float(progress.flags.get("fishing_record_chapter1_raw_fish", 0.0)) > 0.0
		and float(progress.flags.get("fishing_record_chapter1_raw_fish_length_m", 0.0)) > 0.0,
		"catch weight and length records reload with the bag")
	print("FISHING_", "FAIL" if failed else "PASS", " catches=", _caught)
	quit(1 if failed else 0)


func _find_bank(kind: String) -> Dictionary:
	var box: Rect2
	match kind:
		"lake": box = Rect2(62, 60, 33, 38)
		"river": box = Rect2(138, 127, 40, 35)
		"sea": box = Rect2(188, 137, 40, 53)
	var best := {}
	var candidates: Array[Dictionary] = []
	var best_score := -INF
	for z in range(int(box.position.y), int(box.end.y), 1):
		for x in range(int(box.position.x), int(box.end.x), 1):
			var point := Vector3(x, 0.0, z)
			point.y = terrain.data.get_surface_height(point)
			if not is_finite(point.y): continue
			var ground: Vector4 = runoff.sample_flotation(Vector2(x, z))
			if is_finite(ground.x): continue
			for i in 8:
				var aim := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / 8.0)
				var cast := point + aim * 3.9
				var sample: Vector4 = runoff.sample_flotation(Vector2(cast.x, cast.z))
				if sample.w < 0.36 or not is_finite(sample.x) or absf(point.y - sample.x) > 1.65: continue
				var habitat := Water.habitat(water, water.nature_region_at(cast, sample.x))
				if habitat != kind: continue
				var score := 1.5 - absf(sample.w - 0.85) - absf(point.y - sample.x - 0.4) * 0.5
				var candidate := {"bank": point, "aim": aim, "cast": cast, "score": score, "habitat": kind}
				candidates.append(candidate)
				if score > best_score:
					best_score = score
					best = candidate
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	_alternate_banks[kind] = candidates
	print("FISHING_BANK ", kind, " ", best, " candidates=", candidates.size())
	return best


func _move_to(site: Dictionary) -> void:
	session.stop()
	terrain.set_camera(player.camera_rig.view_camera())
	var tries := 0
	var used := {}
	for next: Dictionary in _alternate_banks[site.habitat]:
		var origin: Vector3 = next.bank
		if used.has(origin): continue
		used[origin] = true
		player.global_position = origin + Vector3.UP * 0.35
		player.velocity = Vector3.ZERO
		player.face_direction(next.aim)
		player.camera_rig.reset_follow_height()
		await create_timer(0.47).timeout
		tries += 1
		if player.is_on_floor() and session.available and session._site.get("habitat") == site.habitat: break
		if tries >= 38: break
	print("FISHING_PLAYER position=", player.global_position, " floor=", player.is_on_floor(),
		" available=", session.available, " hero=", player.controlled_hero_id, " site=", session._site)
	check(player.is_on_floor() and session.available, "fishing action appears on the actual bank")


func _fish_pull() -> void:
	session.tuning.wait_min = 20.0
	session.tuning.wait_max = 20.0
	session.forced_species = "chapter1_raw_fish"
	session._rng.seed = 3181
	await key(KEY_B)
	_capture = not frames.is_empty()
	if _capture:
		await create_timer(4.5).timeout
		_start_recording()
	for side: float in [-1.0, 1.0]:
		await key(KEY_F)
		if not check(await _until("wait", 4.0), "cast reaches the water for the pull check"): return
		await _capture_for(0.28)
		session.fish_position = session._wet_fish(session.touch, session.cast_point, 0.29)
		session.force_bite()
		await key(KEY_F)
		if not check(session.phase == "fight", "fresh F hooks for the pull check"): return
		var fight := session.fight
		fight._heading = side * 1.12
		fight._next_heading = fight._heading
		fight._next_turn = 1.5
		fight._next_burst = 0.0
		var camera := player.camera_rig.view_camera()
		var start := session.bobber.global_position
		var start_screen := camera.unproject_position(start)
		var fish_start := session.fish_position
		var tip_start := _shaft_on_screen(camera)
		var tension := 0.0
		var measure_until := session.age + 0.62
		while session.age < measure_until and session.phase == "fight":
			await _tick()
			tension = maxf(tension, fight.tension)
		var current := session.bobber.global_position
		var distance := (current - start).dot(camera.global_basis.x) * side
		var screen_ratio := (camera.unproject_position(current).x - start_screen.x) * side / camera.get_viewport().get_visible_rect().size.x
		var fish_distance := (session.fish_position - fish_start).dot(camera.global_basis.x) * side
		var tip := (_shaft_on_screen(camera) - tip_start) * side
		print("FISHING_PULL side=", side, " fish_m=", fish_distance, " float_m=", distance,
			" screen_ratio=", screen_ratio, " tip_px=", tip, " tension_peak=", tension, " effort=", fight.effort)
		check(is_zero_approx(fight.effort), "no player effort contributes to the measured pull")
		check(fish_distance > 0.62 and distance > 0.70 and screen_ratio > 0.066,
			"fish visibly pulls the bobber in its direction")
		check(tip > 23.0 and tension > 0.67, "fish tensions the line and pulls the rod tip with neutral controls")
		check(fight.desired * side < -0.20, "HUD asks for the opposite effort")
		if _capture:
			root.get_texture().get_image().save_png(frames.path_join("pull-left.png" if side < 0.0 else "pull-right.png"))
			await _capture_for(1.0)
		await key(KEY_ESCAPE)
		if _capture: await _capture_for(0.45)
	if _capture: _stop_recording()
	_capture = false


func _fish_breach() -> void:
	session.tuning.wait_min = 20.0
	session.tuning.wait_max = 20.0
	session.forced_species = "chapter1_raw_fish"
	session._rng.seed = 3181
	await key(KEY_B)
	if not frames.is_empty(): await create_timer(5.5).timeout
	await key(KEY_F)
	if not check(await _until("wait", 4.0), "cast reaches the water for the lift check"): return
	session.fish_position = session._wet_fish(session.touch, session.cast_point, 0.29)
	session.force_bite()
	await key(KEY_F)
	if not check(session.phase == "fight", "fresh F hooks for the lift check"): return
	_capture = not frames.is_empty()
	if _capture:
		_start_recording()
		await _capture_for(0.65)
	session.fight.fatigue = 1.0
	if not check(await _until("landing", 1.2), "landing begins on the ordinary island"): return
	var from := session.fish_position
	var emergence := INF
	var lead_distance := 0.0
	var rod_at_lift := 0.0
	var tip_margin := INF
	var tightest_at := 0.0
	var view_camera := player.camera_rig.view_camera()
	var peak_y := from.y
	var seen_effect := false
	var bursts := []
	runoff.surface_burst_emitted.connect(func(at: Vector3, strength: float):
		if strength > 0.9 and session.phase == "landing": bursts.append([at, runoff._burst_contact.z]))
	var frame_saved := false
	while session.phase == "landing":
		await _tick()
		if session.phase != "landing": break
		var point := session.fish_position
		var forcing: Vector4 = runoff.sample_visible_flotation(Vector2(point.x, point.z))
		peak_y = maxf(peak_y, point.y)
		if session.age <= 0.29: rod_at_lift = maxf(rod_at_lift, session._rod_direction.y)
		if session.age >= 0.15 and session.age <= 0.37:
			var tip: Vector3 = player.camera_rig._fishing_lift_tip
			var margin := view_camera.unproject_position(tip).y
			if margin < tip_margin:
				tip_margin = margin
				tightest_at = session.age
		if is_inf(emergence):
			lead_distance = maxf(lead_distance, (point - from).slide(Vector3.UP).length())
			if is_finite(forcing.x) and point.y > forcing.x + 0.07:
				emergence = session.age
		var spray := runoff.get_node_or_null("WaterBurst") as MeshInstance3D
		seen_effect = seen_effect or (spray != null and spray.mesh.get_surface_count() > 0 and not bursts.is_empty())
		if _capture and seen_effect and not frame_saved and session.age > emergence + 0.12:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(frames.path_join("breach.png"))
			frame_saved = true
	print("FISHING_BREACH time=", emergence, " horizontal_before_exit=", lead_distance,
		" rod_up=", rod_at_lift, " top_margin_px=", tip_margin, " at=", tightest_at, " height_gain=", peak_y - from.y, " spray=", seen_effect)
	check(emergence < 0.29 and lead_distance < 0.24, "fish leaves its current water point quickly and nearly vertically")
	check(rod_at_lift > 0.87 and peak_y - from.y > 0.83, "the rod lifts sharply and the fish travels above water before the handoff")
	check(tip_margin > 5.0, "the camera keeps the lifted rod tip in frame")
	check(seen_effect, "water produces a visible breach splash")
	check(bursts.size() == 1 and (bursts[0][0] as Vector3).distance_to(Vector3(from.x, bursts[0][0].y, from.z)) < 0.08
		and float(bursts[0][1]) > 0.0, "the breach raises one physical water impulse at the fish")
	_check_landing_cues()
	check(session.phase == "result", "the jump ends with the normal catch result")
	if _capture:
		await _capture_for(1.0)
		_stop_recording()
		_capture = false


func _single_round(species: String) -> void:
	if not session.is_active(): await key(KEY_B)
	if not check(session.phase == "ready", "gear ready"): return
	session.forced_species = species
	_landing_cues.clear()
	if options.has("--smoke") or options.has("--view-check"):
		session.tuning.wait_min = 3.0
		session.tuning.wait_max = 3.0
		session.tuning.fatigue_rate = 0.25
		session.tuning.hook_window = 1.2
	_capture = not frames.is_empty()
	if _capture:
		_start_recording()
		await _capture_for(0.7)
	await key(KEY_F)
	if not check(await _until("bite", 25.0), "real bite opens its timed prompt"):
		return
	if _capture: await _capture_for(0.52)
	await key(KEY_F)
	if not check(session.phase == "fight", "fresh F hooks the fish"): return
	if options.has("--film") or options.has("--view-check"): await _demonstrate_rod()
	if not check(await _play_fight(false, 23.0), "controlled pull lands fish"): return
	_caught += 1
	_check_landing_cues()
	if _capture:
		await _capture_for(1.6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(frames.path_join("catch-card.png"))
	await key(KEY_F)
	check(session.phase == "ready", "result confirms and permits next cast")
	if _capture:
		await _capture_for(0.65)
		_stop_recording()
	_capture = false


func _check_landing_cues() -> void:
	print("FISHING_CUES ", _landing_cues)
	if not check(_landing_cues.size() == 2, "one lift and one reward cue play"): return
	var lift := _landing_cues[0]
	var reward := _landing_cues[1]
	check(lift.id == "lift" and lift.phase == "landing" and reward.id == "catch" and reward.phase == "result"
		and reward.at - lift.at > 150, "water lift plays before the reward in the hands")


func _demonstrate_rod() -> void:
	var camera := player.camera_rig.view_camera()
	var facing := session._heading
	var chest := player.global_position + Vector3.UP * 0.95
	var float_on_screen := camera.unproject_position(session.touch)
	var chest_on_screen := camera.unproject_position(chest)
	var eye_offset := camera.global_position - player.global_position
	check(eye_offset.dot(facing) < -0.85, "fishing camera stands behind the active hero")
	check(eye_offset.y < 3.0 and eye_offset.slide(Vector3.UP).length() < 2.7, "the camera is close to shoulder height and distance")
	check(chest_on_screen.x < float_on_screen.x - 26.0, "hero is left of the visible float")
	var visible := root.get_visible_rect()
	check(visible.has_point(chest_on_screen) and visible.has_point(float_on_screen), "hero and float are both inside the frame")
	await _capture_for(0.25)
	var neutral := _shaft_on_screen(camera)
	Input.action_press(Binding.LEFT, 1.0)
	await _capture_for(0.47)
	var left := _shaft_on_screen(camera)
	var left_tip_visible := visible.has_point(_tip_on_screen(camera))
	if _capture: root.get_texture().get_image().save_png(frames.path_join("steer-left.png"))
	Input.action_release(Binding.LEFT)
	Input.action_press(Binding.RIGHT, 1.0)
	await _capture_for(0.91)
	var right := _shaft_on_screen(camera)
	if _capture: root.get_texture().get_image().save_png(frames.path_join("steer-right.png"))
	Input.action_release(Binding.RIGHT)
	print("FISHING_FRAME eye=", camera.global_position, " behind=", (camera.global_position - player.global_position).dot(facing),
		" hero=", chest_on_screen, " float=", float_on_screen, " rod neutral/left/right=", Vector3(neutral, left, right))
	check(left < neutral - 35.0 and right > neutral + 24.0, "the rendered rod follows both steering directions in screen space")
	check(left_tip_visible and visible.has_point(_tip_on_screen(camera)), "rod tip remains visible during A and D")


func _shaft_on_screen(camera: Camera3D) -> float:
	var grip := camera.unproject_position(session._grip)
	return _tip_on_screen(camera).x - grip.x


func _tip_on_screen(camera: Camera3D) -> Vector2:
	return camera.unproject_position(session._grip + session._rod_direction * float(session.tuning.rod_length))


func _exercise_failures() -> void:
	await key(KEY_B)
	session.tuning.wait_min = 0.32
	session.tuning.wait_max = 0.32
	session.tuning.hook_window = 0.45
	Input.action_press(Binding.CAST)
	await key(KEY_F)
	check(await _until("bite", 4.0), "holding F still exposes the true bite")
	await create_timer(0.62).timeout
	check(session.phase == "missed", "held input cannot hook and the bite expires")
	Input.action_release(Binding.CAST)
	check(await _until("ready", 2.1), "missed bite allows another cast")
	session.tuning.hook_window = 1.2
	session.tuning.damage_rate = 0.7
	await key(KEY_F)
	check(await _until("bite", 4.0), "bite after miss")
	await key(KEY_F)
	check(await _play_fight(true, 13.0), "continued wrong effort breaks the line")
	check(await _until("ready", 2.1), "break allows another cast")
	var grant := progress.exchange_items({}, {"fishing_worm": 4}, false)
	check(grant.ok, "ordinary inventory contains a second bait")
	await key(KEY_RIGHT)
	check(session.bait == "fishing_worm", "bait switches before casting")
	await key(KEY_LEFT)
	await key(KEY_I)
	check(not session.is_active(), "opening the bag clears fishing state")
	await key(KEY_ESCAPE)


func _exercise_interruption() -> void:
	await key(KEY_B)
	await key(KEY_F)
	check(session.phase == "cast", "cast starts before release")
	await key(KEY_ESCAPE)
	check(session.phase == "ready" and session.bobber == null, "cancel during the flight")
	await key(KEY_F)
	check(await _until("bite", 4.0), "bite can be cancelled")
	await key(KEY_ESCAPE)
	check(session.phase == "ready" and session.bobber == null, "cancel clears the bite prompt")
	await key(KEY_F)
	check(await _until("bite", 4.0), "cast after a cancelled bite")
	await key(KEY_F)
	check(session.phase == "fight", "hook before cancelling fight")
	await key(KEY_ESCAPE)
	check(session.phase == "ready" and session.bobber == null and session.fight == null, "cancel clears the fight state")
	await key(KEY_F)
	check(await _until("bite", 4.0), "cast after a cancelled fight")
	await key(KEY_F)
	if session.fight == null: return
	session.fight.fatigue = 1.0
	check(await _until("landing", 1.5), "landing started")
	var bag := progress.inventory.duplicate()
	await key(KEY_ESCAPE)
	check(session.phase == "ready" and progress.inventory == bag, "cancel landing awards nothing")
	await key(KEY_TAB)
	check(not session.is_active() and not player.fishing_active, "hero swap cancels preparation")
	await _move_to(_alternate_banks.lake[0])


func _play_fight(wrong: bool, timeout: float) -> bool:
	var start := Time.get_ticks_msec()
	while session.phase == "fight" and Time.get_ticks_msec() - start < timeout * 1000:
		var force := session.fight.desired
		var drift := force - session.fight.effort
		var input := clampf(force * 0.75 + drift * 1.9, -1.0, 1.0)
		if wrong: input = -1.0 if force > 0.0 else 1.0
		Input.action_release(Binding.LEFT)
		Input.action_release(Binding.RIGHT)
		if absf(input) > 0.025:
			Input.action_press(Binding.LEFT if input < 0.0 else Binding.RIGHT, absf(input))
		await _tick()
	Input.action_release(Binding.LEFT)
	Input.action_release(Binding.RIGHT)
	if wrong: return session.phase == "broken"
	return await _until("result", 3.2)


func _until(phase: String, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline and session.phase != phase:
		await _tick()
	return session.phase == phase


func _capture_for(seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await _tick()


func _start_recording() -> void:
	_frame_times = FileAccess.open(frames.path_join("times.csv"), FileAccess.WRITE)
	_frame_times.store_line("frame,milliseconds")
	_audio = AudioEffectRecord.new()
	_audio.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, _audio)
	_audio.set_recording_active(true)
	_record_at = Time.get_ticks_msec()


func _stop_recording() -> void:
	_frame_times.close()
	_audio.set_recording_active(false)
	var recording := _audio.get_recording()
	if recording != null: recording.save_to_wav(frames.path_join("fishing-sound.wav"))


func _tick() -> void:
	await process_frame
	if not _capture: return
	var now := Time.get_ticks_msec()
	if now < _next_frame: return
	_next_frame = now + 50
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_jpg(frames.path_join("frame-%05d.jpg" % _frame_number), 0.90)
	_frame_times.store_line("%d,%d" % [_frame_number, now - _record_at])
	if _record_phase != session.phase:
		_record_phase = session.phase
		image.save_png(frames.path_join(session.phase + ".png"))
	_frame_number += 1


func _routes(sites: Dictionary) -> void:
	var journey := current_scene.get_node("CanvasLayer/AiryJourney")
	check(journey.open_page(&"controls"), "controls page opens in ordinary game")
	check(journey._fishing_key_rows.size() == 4, "four fishing bindings appear in Settings")
	journey._fishing_key_rows[Binding.START].pressed.emit()
	await key(KEY_N)
	check(Binding.key_name(Binding.START) == "N", "start binding can be changed through Settings")
	await key(KEY_ESCAPE)
	await _move_to(sites.river)
	await key(KEY_N)
	check(session.phase == "ready", "remapped key starts fishing")
	await key(KEY_F)
	if not check(await _until("wait", 4.0), "remapped session casts into the river"): return
	await create_timer(0.65).timeout
	var at := session.bobber.global_position
	var sample: Vector4 = runoff.sample_flotation(Vector2(at.x, at.z))
	await create_timer(3.2).timeout
	var movement := session.bobber.global_position - at
	var flow := Vector3(sample.y, 0.0, sample.z)
	print("FISHING_DRIFT force=", flow, " movement=", movement)
	check(flow.length() > 0.015 and movement.dot(flow.normalized()) > 0.013, "bobber drifts downstream under Nature current")
	session.force_bite()
	var hook := InputEventJoypadButton.new()
	hook.button_index = JOY_BUTTON_A
	await press(hook)
	if check(session.phase == "fight", "gamepad A hooks"):
		var axis := InputEventJoypadMotion.new()
		axis.axis = JOY_AXIS_LEFT_X
		axis.axis_value = 0.62
		Input.parse_input_event(axis)
		await create_timer(0.52).timeout
		check(session.fight.effort > 0.25 and session.fight.effort < 0.82, "left stick applies analog effort")
		axis.axis_value = 0.0
		Input.parse_input_event(axis)
		await create_timer(0.46).timeout
		check(absf(session.fight.effort) < 0.05, "released stick returns to neutral")
	progress.combat_party_locked = true
	await physics_frame
	await physics_frame
	check(not session.is_active() and not player.fishing_active, "combat lock removes the fishing mode")
	progress.combat_party_locked = false
	var shop := current_scene.get_node("Map/Props/Причал/BaitShop/Shop") as EmberInteract
	check(shop.kind == "shop" and shop.shop_id == "island_fishing_bait", "real island shop is bound to the existing trade system")
	var bought := progress.buy(shop.shop_id, "fishing_fry")
	check(bought.ok and int(progress.inventory.get("fishing_fry", 0)) == 1, "shop purchases reach the fishing inventory")
	await key(KEY_N)
	check(session.is_active(), "fishing can reopen after combat cleanup")
	var old: WeakRef = weakref(session)
	if not check(EmberMapTransition.visit_test_location(self, progress, "ember_workshop_lake") == OK, "normal map transition starts"): return
	await scene_changed
	check(old.get_ref() == null and not current_scene.get_node("Player").fishing_active, "map changes release fishing entities and player controls")


func _float_wave_test() -> void:
	session.tuning.wait_min = 40.0
	session.tuning.wait_max = 40.0
	await key(KEY_B)
	await key(KEY_F)
	if not check(await _until("wait", 4.0), "wave test casts into the actual sea"): return
	session.bobber.axis_lock_linear_x = true
	session.bobber.axis_lock_linear_z = true
	var material: ShaderMaterial = runoff.get("_upstream_material")
	var at := session.bobber.global_position
	var xz := Vector2(at.x, at.z)
	var wave: RefCounted = runoff.get("_surface_wave")
	var sea: int = water.nature_region_labels["sea"].id
	var samples := await _rendered_wave_samples(material, xz, sea)
	if not check(samples.size() == 30, "Forward+ samples the live wave shader"): return
	var parity_error := 0.0
	for sample: Vector2 in samples:
		var physical: float = wave.displacement(xz, 1.0, 1.0, sea, xz, sample.y)
		parity_error = maxf(parity_error, absf(sample.x - physical))
	check(parity_error < 0.005, "rendered sea wave and flotation agree within five millimeters")
	samples.sort_custom(func(x: Vector2, y: Vector2): return x.x < y.x)
	var delta: float = samples.back().x - samples.front().x
	if not check(delta > 0.07, "rendered wave has distinct pinned trough and crest"): return
	var y := PackedFloat32Array()
	for sample: Vector2 in [samples.front(), samples.back()]:
		material.set_shader_parameter("ember_river_probe_time", sample.y)
		await create_timer(1.0).timeout
		var base: Vector4 = runoff.sample_flotation(xz)
		y.append(session.bobber.global_position.y - base.x)
	material.set_shader_parameter("ember_river_probe_time", -1.0)
	print("FISHING_WAVE render_signal=", delta, " parity_error_m=", parity_error, " float_y_relative_to_solver=", y, " rise=", y[1] - y[0])
	check(y[1] - y[0] > 0.045, "the physical bobber rises with the rendered crest")


func _outlet_wave_test() -> void:
	var wave: RefCounted = runoff.get("_surface_wave")
	var sea: int = water.nature_region_labels["sea"].id
	var river: int = water.nature_region_labels["course:Река_2"].id
	var material: ShaderMaterial = runoff.get("_upstream_material")
	var saved: PackedVector4Array = material.get_shader_parameter("ember_region_motion")
	var fixture := saved.duplicate()
	# A live author profile can set both regions to the same motion.
	fixture[sea * 4] = Vector4(0.65, 1.0, 0.0, 0.6)
	fixture[river * 4] = Vector4(1.0, 1.0, 0.0, 1.0)
	material.set_shader_parameter("ember_region_motion", fixture)
	var outlet := Vector2(201.25, 169.15)
	var open_sea_gap := 0.0
	var inland_gap := 0.0
	var transition_error := 0.0
	for i in 12:
		var time := 6.0 + i * 1.33
		var sea_height: float = wave.displacement(outlet, 1.0, 1.0, sea, outlet, time)
		var outlet_height: float = wave.displacement(outlet, 1.0, 1.0, river, outlet, time)
		open_sea_gap = maxf(open_sea_gap, absf(outlet_height - sea_height))
		var inland_sea_height: float = wave.displacement(outlet, 0.0, 1.0, sea, outlet, time)
		var river_height: float = wave.displacement(outlet, 0.0, 1.0, river, outlet, time)
		inland_gap = maxf(inland_gap, absf(river_height - inland_sea_height))
		var halfway := 0.765
		var mixed_height: float = wave.displacement(outlet, halfway, 1.0, river, outlet, time)
		var relative_amplitude := lerpf(0.14, 0.87, halfway)
		var expected := lerpf(river_height / 0.14, sea_height / 0.87, 0.5) * relative_amplitude
		transition_error = maxf(transition_error, absf(mixed_height - expected))
	material.set_shader_parameter("ember_region_motion", saved)
	print("FISHING_OUTLET full_sea_gap=", open_sea_gap, " inland_gap=", inland_gap,
		" transition_error=", transition_error, " meters")
	check(open_sea_gap < 0.00001, "the authored river footprint uses ocean waves in the open sea")
	check(inland_gap > 0.001, "river wave motion remains distinct away from the sea")
	check(transition_error < 0.00001, "the bobber follows the blended wave heights at the outlet")


func _rendered_wave_samples(source: ShaderMaterial, position: Vector2, region: int) -> Array[Vector2]:
	const SAMPLES := 30
	const PHASE_STEP := 0.51
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode blend_disabled;
#include "res://world_look/ember_surface_wave_pattern.gdshaderinc"
uniform bool stock;
uniform vec2 probe_world_xz;
uniform vec4 motion;
uniform float time_step;
void fragment() {
	float clock = floor(FRAGCOORD.x) * time_step;
	float pattern = stock ? ember_ocean_wave(probe_world_xz, clock, motion).x
		: wave_pattern(probe_world_xz, clock, motion) * motion.x;
	COLOR = vec4(pattern * wave_amplitude(1.0, 1.0), 0.0, 0.0, 1.0);
}
"""
	var probe := ShaderMaterial.new()
	probe.shader = shader
	for key: String in ["wave_a", "wave_b", "wave_move_direction_a", "wave_move_direction_b",
			"wave_time_scale_a", "wave_time_scale_b", "wave_noise_scale_a", "wave_noise_scale_b",
			"wave_height_scale"]:
		probe.set_shader_parameter(key, source.get_shader_parameter(key))
	var motion: PackedVector4Array = source.get_shader_parameter("ember_region_motion")
	probe.set_shader_parameter("stock", source.get_shader_parameter("ember_scatter_stock_optics"))
	probe.set_shader_parameter("probe_world_xz", position)
	probe.set_shader_parameter("motion", motion[4 * region])
	probe.set_shader_parameter("time_step", PHASE_STEP)
	var view := SubViewport.new()
	view.use_hdr_2d = true
	view.size = Vector2i(SAMPLES, 2)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	rect.material = probe
	root.add_child(view)
	view.add_child(rect)
	await process_frame
	await RenderingServer.frame_post_draw
	var field := view.get_texture().get_image()
	view.queue_free()
	var samples: Array[Vector2] = []
	if field != null:
		for i in SAMPLES:
			samples.append(Vector2(field.get_pixel(i, 0).r, i * PHASE_STEP))
	return samples


func _benchmark() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	session.tuning.wait_min = 40.0
	session.tuning.wait_max = 40.0
	await key(KEY_B)
	await key(KEY_F)
	if not check(await _until("wait", 4.0), "benchmark is actually fishing"): return
	await create_timer(2.4).timeout
	var source := player.camera_rig.view_camera()
	var fixed := Camera3D.new()
	current_scene.add_child(fixed)
	fixed.global_transform = source.global_transform
	fixed.fov = source.fov
	fixed.near = source.near
	fixed.far = source.far
	fixed.make_current()
	terrain.set_camera(fixed)
	for mode: String in ["waiting", "exploration"]:
		if mode == "exploration": session.stop()
		await create_timer(2.4).timeout
		var times := PackedFloat32Array()
		var end := Time.get_ticks_usec() + 4500000
		var last := Time.get_ticks_usec()
		while last < end:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) * 0.001)
			last = now
		times.sort()
		print("FISHING_PERF ", mode, " output=", root.get_texture().get_size(), " window=", root.size,
			" median_ms=", times[int(times.size() * 0.5)], " p95_ms=", times[int(times.size() * 0.95)],
			" p99_ms=", times[int(times.size() * 0.99)], " frames=", times.size())
