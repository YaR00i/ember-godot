extends "res://tools/test_ember_nature_acceptance.gd"
## Runs the real F8 tools on the island. A second process checks the saved state.

const BANK := preload("res://scripts/audio/ember_audio_bank.gd")
const TEST_MAP := "ember_village_island"
var art: String
var capture: AudioEffectRecord
var capture_start := 0
var frame_times: FileAccess
var next_frame := 0


func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().begins_with("acceptance-audio"):
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	Engine.max_fps = 30
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--audio-fixtures="): art = arg.trim_prefix("--audio-fixtures=")
		if arg.begins_with("--frames="): frames = arg.trim_prefix("--frames=")
	create_timer(70.0, true).timeout.connect(func(): quit(3))
	change_scene_to_file(ISLAND)
	await scene_changed
	for index in 10: await process_frame
	var audio := current_scene.get_node("AudioRuntime") as Node3D
	var bank: Resource = audio.bank
	if "--verify-saved" in OS.get_cmdline_user_args():
		var id: String = bank.payload.bindings.get("test_workshop", "")
		var rows: Array = bank.payload.maps.get(TEST_MAP, [])
		check(not id.is_empty() and bank.event(id).variants.size() == 3, "new process loads the three imported formats")
		check(not rows.is_empty() and str(rows[-1].event) == id and is_equal_approx(float(rows[-1].radius), 8.5),
			"new process restores the live binding, placement and edited radius")
		check(is_equal_approx(float(bank.event(id).gain), -12.0), "new process restores edited gain")
		quit(1 if failed else 0)
		return
	_start_capture()
	await key(KEY_F8)
	var menu: Node = current_scene.get("_journey")
	if not check(menu.is_open() and menu.current_page == &"tools", "F8 opens the ordinary tools page"):
		quit(1)
		return
	var front := _button_by_title(menu, "Звуковая мастерская")
	if not check(front != null, "sound workshop button is visible in the ordinary tools page"):
		quit(1)
		return
	front.button_pressed = true
	await _delay(0.55)
	var workshop: Control = front.get_meta("audio_workshop")
	check(workshop.is_visible_in_tree() and workshop.get_child_count() > 0, "workshop builds in the live menu")
	var foot_id := "step.wood"
	var foot_gain := float(bank.event(foot_id).variants[0].gain)
	audio.audition(foot_id, 0)
	var foot_before := float(audio.voices[audio.get("_author_preview")].node.volume_db)
	bank.change("events", foot_id, "gain", foot_gain + 6.0, 0)
	audio.audition(foot_id, 0)
	var foot_after := float(audio.voices[audio.get("_author_preview")].node.volume_db)
	check(foot_after - foot_before > 4.5, "a single wood footstep variant changes level without restarting the game")
	audio.stop_audition()
	bank.undo()
	var new_event := _button_by_title(workshop, "Новое")
	new_event.pressed.emit()
	var id: String = workshop.selected
	var files := PackedStringArray()
	for ext: String in BANK.FORMATS: files.append(art.path_join("audition." + ext))
	workshop._receive_clips(id, -1, files)
	check(bank.event(id).variants.size() == 3, "author import decodes WAV, OGG and MP3")
	if bank.event(id).variants.size() != 3:
		quit(1)
		return
	await _delay(0.72)
	var audition := _button_by_title(workshop, "Слушать запись")
	audition.pressed.emit()
	var preview := int(audio.get("_author_preview"))
	check(preview >= 0 and audio.voices[preview].node.playing, "individual preview plays while the game menu is paused")
	await _delay(0.86)
	_button_by_title(workshop, "Сравнить по очереди").pressed.emit()
	await _delay(1.7)
	check(workshop._direction >= 2, "repeat comparison moves through recordings")
	_button_by_title(workshop, "Стоп").pressed.emit()
	var default_gain := float(bank.event(id).gain)
	bank.change("events", id, "gain", -12.0)
	_button_by_title(workshop, "Отменить").pressed.emit()
	check(is_equal_approx(float(bank.event(id).gain), default_gain), "Undo restores event gain immediately")
	_button_by_title(workshop, "Повторить").pressed.emit()
	check(is_equal_approx(float(bank.event(id).gain), -12.0), "Redo restores the author change")
	bank.change("mix", "Footsteps", "db", -4.0)
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Footsteps")), -4.0), "the live mixer controls the native Godot bus")
	check(bank.undo() and not is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Footsteps")), -4.0), "undo also restores the native mix")
	var hero_at: Vector3 = audio.actor.global_position
	bank.change("listener", "", "mode", "camera")
	var camera_at: Vector3 = audio.listener.global_position
	bank.change("listener", "", "mode", "hero")
	var head_at: Vector3 = audio.listener.global_position
	bank.change("listener", "", "mode", "hybrid")
	check(head_at.distance_to(hero_at) < 2.0 and camera_at.distance_to(head_at) > 2.0
		and audio.listener.global_position.distance_to(head_at) <= 1.81, "the three listener modes interpolate near the hero at wide camera angles")
	bank.change("bindings", "", "test_workshop", id)
	var tabs: TabContainer
	for child in workshop.get_children():
		if child is TabContainer: tabs = child
	tabs.current_tab = 2
	var add := _button_by_title(workshop, "+Источник")
	add.pressed.emit()
	var index: int = workshop.map_index
	bank.change("maps", TEST_MAP, "radius", 8.5, index)
	check(bank.placement(TEST_MAP, index).event == id and is_equal_approx(float(bank.placement(TEST_MAP, index).radius), 8.5),
		"author places a new world source and changes its audible range")
	await _delay(0.9)
	_button_by_title(workshop, "Сохранить").pressed.emit()
	var profile: Resource = BANK.open()
	check(float(profile.event(id).gain) == -12.0, "save reopens the authored data from disk")
	var archive := "user://ember_audio/workshop-test.zip"
	check(bank.export_archive(archive) == OK, "preset exports the manifest with the imported recordings")
	var clean: Resource = BANK.open("user://missing-audio-workshop.json")
	check(clean.import_archive(archive) == OK and clean.event(id).variants.size() == 3, "preset imports the portable recordings into a clean bank")
	menu.close()
	await _delay(2.45)
	var world := current_scene.get_node("IslandAudio")
	check(world.show_audio_map and world._placements.size() > index, "source is live with spatial diagnostics on the ordinary island")
	var emitted: bool = audio.trace.any(func(event: Dictionary): return event.event == id and event.has("position"))
	if not emitted: print("PLACEMENT_DIAGNOSTIC index=", index, " active=", world._loops, " at=", audio.listener.global_position, " error=", audio.last_error, " paused=", paused)
	check(emitted, "the newly placed emitter plays at its world point")
	_finish_capture()
	quit(1 if failed else 0)


func _button_by_title(parent: Node, title: String) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == title: return node
	return null


func _delay(seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if capture == null or Time.get_ticks_msec() < next_frame: continue
		var now := Time.get_ticks_msec()
		next_frame = now + 57
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(frames.path_join("frame-%05d.jpg" % frame), 0.88)
		frame_times.store_line("%d,%d" % [frame, now - capture_start])
		frame += 1


func _start_capture() -> void:
	if frames.is_empty() or DisplayServer.get_name() == "headless": return
	DirAccess.make_dir_recursive_absolute(frames)
	frame_times = FileAccess.open(frames.path_join("times.csv"), FileAccess.WRITE)
	frame_times.store_line("frame,milliseconds")
	capture = AudioEffectRecord.new()
	capture.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, capture)
	capture.set_recording_active(true)
	capture_start = Time.get_ticks_msec()


func _finish_capture() -> void:
	if capture == null: return
	frame_times.close()
	capture.set_recording_active(false)
	capture.get_recording().save_to_wav(frames.path_join("fishing-sound.wav"))
