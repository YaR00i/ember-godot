extends "res://tools/test_ember_nature_acceptance.gd"
## Walks the ordinary island through the authored shoreline, shrubs and entrance.

const ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]

var player: EmberPlayer
var audio: Node3D
var cues: Array[Dictionary] = []
var events: Array[Dictionary] = []
var metrics_at := 0
var process_ms: Array[float] = []
var audio_us: Array[int] = []
var memory_start := 0
var recording: AudioEffectRecord
var frame_times: FileAccess
var record_at := 0
var next_frame := 0
var room_bus := -1
var indoor_peak := -100.0
var outdoor_peak := -100.0


func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().begins_with("acceptance-"):
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	Engine.max_fps = 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			frames = arg.trim_prefix("--frames=")
			DirAccess.make_dir_recursive_absolute(frames)
	create_timer(95.0).timeout.connect(func(): quit(3))
	change_scene_to_file(ISLAND)
	await scene_changed
	terrain = current_scene.get_node("Map/Terrain3D")
	water = current_scene.get_node("ConnectedWater")
	player = current_scene.get_node("Player") as EmberPlayer
	audio = current_scene.get_node("IslandAudio") as Node3D
	for i in 550:
		runoff = water.runoff
		if is_instance_valid(runoff) and runoff.initialized: break
		await process_frame
	room_bus = AudioServer.get_bus_index(&"IslandWoodRoom")
	if not check(room_bus >= 0 and audio != null, "island registers the wood reverb bus"):
		quit(1)
		return
	check(AudioServer.get_bus_effect(room_bus, 0) is AudioEffectReverb, "room uses the native Godot reverb")
	check(player.global_position.distance_to(audio.route_start.global_position) < 1.0, "listening route starts on the ordinary shore")
	audio.cue_played.connect(func(cue: StringName, indoor: bool):
		cues.append({"cue": cue, "indoor": indoor, "at": player.global_position})
		print("AUDIO_CUE ", cue, " indoor=", indoor, " at=", player.global_position))
	audio.runtime.played.connect(func(record: Dictionary):
		events.append(record.merged({"player_at": player.global_position, "indoor": audio.room.overlaps_body(player)})))
	if "--footstep-cadence" in OS.get_cmdline_user_args():
		await _footstep_cadence_cases()
		quit(1 if failed else 0)
		return
	if "--bridge-ambience" in OS.get_cmdline_user_args():
		await _bridge_ambience_case()
		quit(1 if failed else 0)
		return
	audio.measure_tick = true
	audio.runtime.measure_tick = true
	memory_start = OS.get_static_memory_usage()
	metrics_at = Time.get_ticks_usec()
	if not frames.is_empty():
		frame_times = FileAccess.open(frames.path_join("times.csv"), FileAccess.WRITE)
		frame_times.store_line("frame,milliseconds")
		recording = AudioEffectRecord.new()
		recording.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(0, recording)
		recording.set_recording_active(true)
		record_at = Time.get_ticks_msec()
	var rig := player.camera_rig as EmberFollowCamera
	if recording != null and rig.has_method(&"exploration_view_snapshot") and rig.has_method(&"restore_exploration_view"):
		var view: Dictionary = rig.call(&"exploration_view_snapshot")
		view.view = EmberFollowCamera.View.ISO
		view.yaw = 0.85
		view.presetZoom[EmberFollowCamera.View.ISO] = 0.46
		rig.call(&"restore_exploration_view", view)
	await _hold(1.7)
	check(not events.any(func(item: Dictionary): return item.get("actor") == player.controlled_hero_id and item.event.begins_with("step.")),
		"a standing leader does not produce footsteps while followers settle")
	for target: Vector2 in [Vector2(195, 97.15), Vector2(192, 97.15), Vector2(178.04, 97.30),
			Vector2(178.04, 94.25), Vector2(181.3, 93.3), Vector2(181.3, 84.2), Vector2(178.04, 84.22)]:
		if not await _walk(target): break
	var door := current_scene.get_node("Map/Props/ДомПоКонтуру/ContourWall0/НаружнаяДверь") as EmberInteract
	player.face_direction(Vector3.BACK)
	await key(KEY_F)
	await _hold(1.65)
	check(absf(door.swing_leaf().rotation.y) > 0.3, "the route opens the actual house door")
	if await _walk(Vector2(178.04, 86.38)):
		await _walk(Vector2(178.03, 88.15))
	await _hold(1.25)
	check(float(audio._room_mix) > 0.86, "shore and canopy fade at the room threshold")
	check(_heard(&"sand", false) and _heard(&"grass", false), "sand and grass have distinct walking sounds")
	check(_heard(&"leaves", false) and _heard(&"cloth", false), "passing foliage and walking play separate close sounds")
	check(_heard(&"wood", true), "the room floor sounds like wood")
	check(indoor_peak > -65.0 and outdoor_peak < -70.0, "the native wet bus carries indoor footsteps only")
	_verify_contacts()
	print("AUDIO_WET_LEVEL indoor_peak=", indoor_peak, " outdoor_peak_before_entry=", outdoor_peak)
	var rest_start := events.size()
	await _hold(0.65)
	check(not events.slice(rest_start).any(func(item: Dictionary):
		return item.get("actor") == player.controlled_hero_id and (item.event.begins_with("step.") or item.event == "motion.cloth")),
		"the resting leader is quiet while the companion may finish moving")
	for target: Vector2 in [Vector2(178.88, 88.15), Vector2(178.87, 86.55), Vector2(178.05, 86.28), Vector2(178.05, 84.13)]:
		if not await _walk(target): break
	await _hold(1.25)
	check(float(audio._room_mix) < 0.15, "outdoor ambience returns when leaving through the door")
	if not process_ms.is_empty():
		process_ms.sort()
		audio_us.sort()
		print("AUDIO_SCRIPT_TICK p50_us=", audio_us[audio_us.size() / 2], " p95_us=", audio_us[int(audio_us.size() * 0.95)])
		print("AUDIO_PROCESS under_load p50_ms=", process_ms[process_ms.size() / 2],
			" p95_ms=", process_ms[int(process_ms.size() * 0.95)], " native_bytes_start=", memory_start,
			" native_bytes_end=", OS.get_static_memory_usage(), " voices=", audio.runtime.voices.size())
	if recording != null:
		_dump_events()
		frame_times.close()
		recording.set_recording_active(false)
		recording.get_recording().save_to_wav(frames.path_join("fishing-sound.wav"))
		recording = null
	if "--movement-cases" in OS.get_cmdline_user_args(): await _movement_cases()
	quit(1 if failed else 0)


func _bridge_ambience_case() -> void:
	await _hold(0.65)
	check(_active_water_clip("water.shore") == "res://assets/audio/island/shore_loop.ogg",
		"the coast still plays the surf recording")
	var bridge := current_scene.get_node("Map/Props/Мост3") as StaticBody3D
	var axis: PackedVector2Array = bridge.get_meta("_ember_bridge_axes")
	var middle := axis[0].lerp(axis[1], 0.5)
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3(middle.x, 20.0, middle.y),
		Vector3(middle.x, -3.0, middle.y), 1)
	var support := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not check(support.get("collider") == bridge, "the route stands on the canal footbridge"): return
	player.global_position = support.position + Vector3.UP * 0.04
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.reset_follow_height()
	await _hold(1.0)
	check(_active_water_clip("water.river") == "res://assets/audio/island/river_loop.ogg",
		"the bridge plays the continuous river recording")
	check(_active_water_clip("water.shore").is_empty(), "the coast surf fades out at the bridge")


func _active_water_clip(event: String) -> String:
	for voice: Dictionary in audio.runtime.voices:
		if voice.get("id") == event and voice.get("started", false):
			return str(voice.take.path)
	return ""


func _footstep_cadence_cases() -> void:
	check(player.controlled_hero_id == "mira", "Mira leads the footstep route")
	var bridge := current_scene.get_node("Map/Props/Мост2") as StaticBody3D
	var axis: PackedVector2Array = bridge.get_meta("_ember_bridge_axes")
	await _step_surface("wood", axis[0].lerp(axis[1], 0.22), axis[1].lerp(axis[0], 0.22))
	await _step_surface("grass", Vector2(120.0, 150.0), Vector2(120.0, 155.5))


func _step_surface(surface: String, start: Vector2, end: Vector2) -> void:
	await physics_frame
	var space := player.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(start.x, 20.0, start.y), Vector3(start.x, -3.0, start.y), 1)
	var support := space.intersect_ray(ray)
	if not check(not support.is_empty(), "walk begins above an actual collision surface"): return
	player.global_position = support.position + Vector3.UP * 0.04
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await _hold(0.4)
	var before := events.size()
	if not await _walk(end, 0.46): return
	var steps := events.slice(before).filter(func(e: Dictionary) -> bool:
		return e.get("actor") == "mira" and e.event.begins_with("step.") and e.has("foot"))
	var last: Dictionary = {}
	var gap := 0
	var repeats := 0
	for step: Dictionary in steps:
		check(step.get("surface") == surface, "Mira's step uses the physical support material")
		if not last.is_empty():
			gap = maxi(gap, int(step.time) - int(last.time))
			repeats += int(step.foot == last.foot)
		last = step
	print("AUDIO_MIRA_CADENCE surface=", surface, " steps=", steps.size(),
		" repeats=", repeats, " longest_gap_ms=", gap)
	check(steps.size() >= 7 and gap < 1050 and repeats == 0, "Mira's slow walk has one sound per alternating foot")
	check(steps.any(func(e: Dictionary) -> bool: return e.get("source") == "gait_phase"),
		"the unmarked walk clip uses its known gait timing")


func _movement_cases() -> void:
	await key(KEY_TAB)
	check(player.controlled_hero_id == "protagonist", "Tab switches from Mira to Kai on the ordinary route")
	await _hold(0.35)
	var from := events.size()
	if await _walk(Vector2(181.3, 84.2), 0.43):
		await _walk(Vector2(181.3, 88.8), 0.49)
		await _walk(Vector2(181.3, 84.3), 0.48)
	var motion := events.slice(from)
	check(motion.any(func(e: Dictionary): return e.get("actor") == "protagonist" and e.event.begins_with("step.") and e.get("gait") == "walk"),
		"Kai's slower walk and turns produce contacts from his own rig")
	var stopped_at := events.size()
	await _hold(0.65)
	check(not events.slice(stopped_at).any(func(e: Dictionary): return e.get("actor") == "protagonist" and e.event.begins_with("step.")),
		"stopping Kai ends his footstep events")
	if await _walk(Vector2(178.04, 84.22)):
		var door := current_scene.get_node("Map/Props/ДомПоКонтуру/ContourWall0/НаружнаяДверь") as EmberInteract
		# The authored route has a one-way door. Exercise the supported reversible configuration in this disposable scene.
		door.swing_close_prompt = "Закрыть дверь"
		door.refresh_runtime_binding()
		check(player.activate_interact(door), "the ordinary interaction sends the close action to a reversible door")
		await _hold(1.25)
		check(door.swing_is_closed(), "the house door closes with its reversible setting enabled for this test")


func _walk(target: Vector2, drive := 0.85) -> bool:
	var deadline := Time.get_ticks_msec() + 8500
	while Time.get_ticks_msec() < deadline:
		var at := player.global_position
		var to := target - Vector2(at.x, at.z)
		if to.length() < 0.26:
			_steer(Vector2.ZERO)
			return true
		var yaw := player.camera_rig.movement_yaw()
		var local := to.normalized().rotated(yaw) * clampf(to.length(), minf(0.46, drive), drive)
		_steer(local)
		await _sample_frame()
	_steer(Vector2.ZERO)
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		print("AUDIO_BLOCKER ", hit.get_collider(), " ", hit.get_position(), " normal=", hit.get_normal())
	return check(false, "walked to %s from %s" % [target, player.global_position])


func _steer(input: Vector2) -> void:
	var amounts := Vector4(-input.x, input.x, -input.y, input.y)
	for i in ACTIONS.size():
		if amounts[i] > 0.03: Input.action_press(ACTIONS[i], amounts[i])
		else: Input.action_release(ACTIONS[i])


func _hold(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		await _sample_frame()


func _sample_frame() -> void:
	await process_frame
	var at := Time.get_ticks_usec()
	if metrics_at > 0:
		process_ms.append(float(at - metrics_at) / 1000.0)
		audio_us.append(int(audio.tick_us) + int(audio.runtime.tick_us))
	metrics_at = at
	var level := AudioServer.get_bus_peak_volume_left_db(room_bus, 0)
	if audio.room.overlaps_body(player):
		indoor_peak = maxf(indoor_peak, level)
	elif indoor_peak < -99.0:
		outdoor_peak = maxf(outdoor_peak, level)
	if recording == null: return
	var now := Time.get_ticks_msec()
	if now < next_frame: return
	next_frame = now + 55
	await RenderingServer.frame_post_draw
	var pic := root.get_texture().get_image()
	pic.save_jpg(frames.path_join("frame-%05d.jpg" % frame), 0.88)
	frame_times.store_line("%d,%d" % [frame, now - record_at])
	frame += 1


func _verify_contacts() -> void:
	var leader_steps := events.filter(func(e: Dictionary): return e.get("actor") == player.controlled_hero_id and e.event.begins_with("step.") and e.has("foot"))
	var last := {}
	var provenance := {}
	var independent_plants := {}
	var foot_span := 0.0
	for entry: Dictionary in events:
		if entry.has("plant"): independent_plants[entry.plant] = true
	for item: Dictionary in leader_steps:
		var key := "%s/%s" % [item.actor, item.foot]
		foot_span = maxf(foot_span, (item.position as Vector3).distance_to(item.player_at))
		check(int(item.time) - int(last.get(key, -1000)) >= 120, "same foot has no duplicate contact within 120 ms")
		last[key] = int(item.time)
		provenance[item.source] = int(provenance.get(item.source, 0)) + 1
	print("AUDIO_CONTACTS leader=", leader_steps.size(), " sources=", provenance, " plants=", independent_plants.keys(), " max_foot_offset_m=", foot_span)
	check(leader_steps.size() >= 16 and last.size() == 2 and foot_span > 0.10, "both visible feet generate individual world positions")
	check(provenance.has("marker") or provenance.has("gait_phase") or provenance.has("sole_support"),
		"an animated character uses rendered feet and the clip's contact timing")
	check(independent_plants.size() >= 2, "the route brushes both authored shrubs independently")
	var companion := events.filter(func(e: Dictionary): return e.get("actor", "") == "protagonist" and e.event.begins_with("step.") and e.has("foot"))
	print("AUDIO_COMPANION Kai_footsteps=", companion.size())
	check(companion.size() >= 4, "Kai produces steps from his own feet while Mira leads")


func _dump_events() -> void:
	var file := FileAccess.open(frames.path_join("events.jsonl"), FileAccess.WRITE)
	for entry: Dictionary in events:
		var row := entry.duplicate()
		for key: String in ["position", "normal", "player_at", "direction"]:
			if row.get(key) is Vector3:
				var point: Vector3 = row[key]
				row[key] = [point.x, point.y, point.z]
		file.store_line(JSON.stringify(row))


func _heard(cue: StringName, indoor: bool) -> bool:
	return cues.any(func(item: Dictionary) -> bool: return item.cue == cue and item.indoor == indoor)
