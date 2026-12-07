extends "res://tools/test_ember_nature_acceptance.gd"
## Walks the ordinary island through the authored shoreline, shrubs and entrance.

const ACTIONS := [&"move_west", &"move_east", &"move_north", &"move_south"]

var player: EmberPlayer
var audio: Node3D
var cues: Array[Dictionary] = []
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
	check(cues.is_empty(), "standing still leaves only the island ambience")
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
	print("AUDIO_WET_LEVEL indoor_peak=", indoor_peak, " outdoor_peak_before_entry=", outdoor_peak)
	var cue_count := cues.size()
	await _hold(0.65)
	check(cue_count == cues.size(), "footsteps and cloth stop when the hero rests in the room")
	for target: Vector2 in [Vector2(178.88, 88.15), Vector2(178.87, 86.55), Vector2(178.05, 86.28), Vector2(178.05, 84.13)]:
		if not await _walk(target): break
	await _hold(1.25)
	check(float(audio._room_mix) < 0.15, "outdoor ambience returns when leaving through the door")
	if recording != null:
		frame_times.close()
		recording.set_recording_active(false)
		recording.get_recording().save_to_wav(frames.path_join("fishing-sound.wav"))
	quit(1 if failed else 0)


func _walk(target: Vector2) -> bool:
	var deadline := Time.get_ticks_msec() + 8500
	while Time.get_ticks_msec() < deadline:
		var at := player.global_position
		var to := target - Vector2(at.x, at.z)
		if to.length() < 0.26:
			_steer(Vector2.ZERO)
			return true
		var yaw := player.camera_rig.movement_yaw()
		var local := to.normalized().rotated(yaw) * clampf(to.length(), 0.46, 0.85)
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


func _heard(cue: StringName, indoor: bool) -> bool:
	return cues.any(func(item: Dictionary) -> bool: return item.cue == cue and item.indoor == indoor)
