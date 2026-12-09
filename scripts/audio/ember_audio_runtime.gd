extends Node3D
## Unified event playback. Locations and motion facts are supplied by gameplay.

signal played(record: Dictionary)
signal settings_changed

const Bank := preload("res://scripts/audio/ember_audio_bank.gd")
const GROUP := &"ember_audio_runtime"
const ROOM_LAYER := 1 << 18
const MAX_VOICES := 22
const MUTE_DB := -70.0
const STONE := 1

var bank
var listener := AudioListener3D.new()
var actor: Node3D
var map_id := ""
var voices: Array[Dictionary] = []
var trace: Array[Dictionary] = []
var measure_tick := false
var tick_us := 0
var last_error := ""
var _cache: Dictionary = {}
var _recent: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _camera: Camera3D
var _author_preview := -1
var _mixer_defaults: Dictionary = {}
var _master_override := false

static func install(scene: Node3D) -> Node3D:
	var current := scene.get_node_or_null("AudioRuntime") as Node3D
	if current != null: return current
	var service: Node3D = load("res://scripts/audio/ember_audio_runtime.gd").new()
	service.name = "AudioRuntime"
	scene.add_child(service)
	return service


func _ready() -> void:
	add_to_group(GROUP)
	_rng.randomize()
	bank = Bank.open()
	add_child(listener)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus_name: String in Bank.BUSES:
		var bus := AudioServer.get_bus_index(bus_name)
		if bus >= 0:
			_mixer_defaults[bus_name] = {"db": AudioServer.get_bus_volume_db(bus), "mute": AudioServer.is_bus_mute(bus), "solo": AudioServer.is_bus_solo(bus)}
	bank.changed_live.connect(_apply_settings)
	_apply_settings()


func track(target: Node3D, camera: Camera3D) -> void:
	actor = target
	_camera = camera
	if not is_instance_valid(target): return
	if not listener.is_current(): listener.make_current()
	var settings: Dictionary = bank.payload.listener
	var at := target.global_position + Vector3.UP * float(settings.get("height", 1.28))
	if camera == null:
		listener.global_position = at
		return
	var mode: String = settings.get("mode", "hybrid")
	listener.global_basis = camera.global_basis.orthonormalized()
	listener.global_position = camera.global_position if mode == "camera" else at
	if mode == "hybrid":
		var toward := (camera.global_position - at) * clampf(float(settings.get("offset", 0.20)), 0.0, 1.0)
		listener.global_position = at + toward.limit_length(maxf(0.0, float(settings.get("max_offset", 1.8))))


func emit_event(id: String, data: Dictionary = {}) -> bool:
	var voice := play_event(id, data)
	return voice >= 0


func play_event(id: String, data: Dictionary = {}) -> int:
	if id.is_empty() or not bank.payload.events.has(id): return -1
	var spec: Dictionary = bank.event(id)
	var variants: Array = spec.variants
	if variants.is_empty() and not str(spec.fallback).is_empty():
		variants = bank.event(spec.fallback).variants
	if variants.is_empty(): return -1
	var point: Vector3 = data.get("position", listener.global_position)
	var radius := maxf(0.1, float(data.get("distance", spec.distance)))
	if spec.spatial and not data.get("preview", false) and point.distance_to(listener.global_position) > radius + 1.0: return -1
	var key := "%s/%s" % [id, data.get("emitter", "world")]
	var history: Dictionary = _recent.get(key, {})
	var now := Time.get_ticks_msec()
	if not data.get("preview", false) and now - int(history.get("time", -100000)) < float(spec.interval) * 1000.0: return -1
	var take_index := int(data.get("variant", -1))
	if take_index < 0: take_index = _select(variants, int(history.get("variant", -1)) if spec.no_repeat else -1)
	if take_index < 0 or take_index >= variants.size(): return -1
	var take: Dictionary = Bank.VARIANT_DEFAULT.merged(variants[take_index], true)
	var loop: bool = data.get("loop", spec.loop)
	var clip := _clip(str(take.path), loop)
	if clip == null:
		last_error = "Не удалось открыть «%s»" % take.path
		return -1
	var priority := int(spec.priority) + int(data.get("priority", 0))
	var index := _slot(id, spec.spatial, clampi(int(spec.polyphony), 1, MAX_VOICES), priority, loop)
	if index < 0: return -1
	var out: Node = voices[index].node
	var live := {"node": out, "id": id, "variant": take_index, "take": take, "point": point, "priority": priority,
		"data": data.duplicate(), "time": 0.0, "started": false, "loop": loop,
		"radius": radius, "random_gain": _rng.randf_range(-1, 1), "random_pitch": _rng.randf_range(-1, 1), "gain": 0.0}
	var start := clampf(maxf(float(spec.start), float(take.start)), 0.0, maxf(0.0, clip.get_length() - 0.001))
	var stop := minf(clip.get_length(), float(take.end)) if float(take.end) > 0 else clip.get_length()
	if float(spec.end) > 0: stop = minf(stop, float(spec.end))
	live["start"] = start
	live["length"] = maxf(0.01, stop - start)
	live["blocked"] = false
	out.stop()
	out.stream = clip
	if out is AudioStreamPlayer3D:
		out.global_position = point
		var forward: Vector3 = data.get("direction", Vector3.FORWARD)
		if not forward.is_zero_approx(): out.look_at(point + forward, Vector3.RIGHT if absf(forward.normalized().y) > 0.98 else Vector3.UP)
		if spec.occlusion and not data.get("preview", false) and get_world_3d() != null:
			var ray := PhysicsRayQueryParameters3D.create(listener.global_position, point, STONE)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			live.blocked = not hit.is_empty() and point.distance_to(hit.position) > 0.20
	voices[index] = live
	if _recent.size() >= 512 and not _recent.has(key): _recent.erase(_recent.keys()[0])
	_recent[key] = {"time": now, "variant": take_index}
	_refresh_voice(live, spec)
	if float(spec.delay) <= 0.0: _start(live, spec)
	return index


func audition(id: String, variant := -1, strength := 0.55, distance := 1.5, wet := false) -> bool:
	stop_audition()
	if id.is_empty(): return false
	var point := listener.global_position - listener.global_basis.z * distance
	_author_preview = play_event(id, {"position": point, "variant": variant, "force": strength,
		"preview": true, "preview_wet": wet, "priority": 20, "loop": false})
	return _author_preview >= 0


func stop_audition() -> void:
	if _author_preview >= 0 and _author_preview < voices.size() and voices[_author_preview].get("data", {}).get("preview", false):
		release(_author_preview, 0)
	_author_preview = -1


func active(index: int, owner := "") -> bool:
	return index >= 0 and index < voices.size() and voices[index].has("id") and (
		owner.is_empty() or str(voices[index].data.get("emitter", "")) == owner)


func set_voice_gain(index: int, offset: float, point := Vector3.INF) -> void:
	if not active(index): return
	var voice := voices[index]
	voice.gain = offset
	if point.is_finite() and voice.node is AudioStreamPlayer3D:
		voice.point = point
		voice.node.global_position = point


func release(index: int, fade := 0.14) -> void:
	if not active(index): return
	if fade <= 0:
		_stop(index)
		return
	if not voices[index].has("release"):
		voices[index].release = fade
		voices[index].release_length = fade


func _physics_process(dt: float) -> void:
	var started := Time.get_ticks_usec() if measure_tick else 0
	for index in voices.size():
		var voice := voices[index]
		if not voice.has("id"): continue
		var spec: Dictionary = bank.event(voice.id)
		voice.time += dt
		if not voice.started:
			if voice.time >= float(spec.delay): _start(voice, spec)
			continue
		var elapsed: float = voice.time * float(voice.node.pitch_scale)
		if (not voice.loop and (elapsed >= float(voice.length) or not voice.node.playing)) or (voice.loop and not voice.node.playing):
			_stop(index)
			continue
		if voice.has("release"):
			voice.release = maxf(float(voice.release) - dt, 0.0)
			if float(voice.release) <= 0.0:
				_stop(index)
				continue
		_refresh_voice(voice, spec)
	if measure_tick: tick_us = Time.get_ticks_usec() - started


func _start(voice: Dictionary, spec: Dictionary) -> void:
	voice.started = true
	voice.time = 0.0
	voice.node.play(voice.start)
	if voice.data.get("preview", false):
		if voice.data.get("preview_wet", false): _preview_reflection(voice)
		return
	var record: Dictionary = voice.data.duplicate()
	record.merge({"event": voice.id, "variant": voice.variant, "file": voice.take.path,
		"gain": _gain(voice, spec), "time": Time.get_ticks_msec(), "position": voice.point}, true)
	trace.append(record)
	if trace.size() > 84: trace.pop_front()
	played.emit(record)


func _preview_reflection(voice: Dictionary) -> void:
	var index := _slot("preview.room", false, 1, 20, false)
	if index < 0: return
	var out: AudioStreamPlayer = voices[index].node
	out.stream = voice.node.stream
	var data: Dictionary = voice.data.duplicate()
	data.erase("preview_wet")
	var reflection := voice.duplicate()
	reflection.node = out
	reflection.data = data
	reflection.reflection = true
	reflection.id = voice.id
	voices[index] = reflection
	out.bus = &"IslandWoodRoom"
	out.volume_db = voice.node.volume_db - 5.0
	out.play(voice.start)


func _gain(voice: Dictionary, spec: Dictionary) -> float:
	var speed := clampf(float(voice.data.get("speed", 0.0)) / 5.0, 0.0, 1.0)
	var force := clampf(float(voice.data.get("force", 0.55)), 0.0, 1.0)
	return float(spec.gain) + float(voice.take.gain) + float(voice.data.get("gain", 0.0)) + float(voice.gain) \
		+ float(voice.random_gain) * float(spec.gain_random) + (force - 0.55) * float(spec.force_gain) + speed * float(spec.speed_gain)


func _refresh_voice(voice: Dictionary, spec: Dictionary) -> void:
	var out: Node = voice.node
	var bus := StringName(spec.bus)
	out.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	if voice.get("reflection", false): out.bus = &"IslandWoodRoom"
	var force := float(voice.data.get("force", 0.55))
	var speed := clampf(float(voice.data.get("speed", 0.0)) / 5.0, 0.0, 1.0)
	out.pitch_scale = clampf(float(spec.pitch) * float(voice.data.get("pitch", 1.0)) + float(voice.random_pitch) * float(spec.pitch_random)
		+ (force - 0.55) * float(spec.force_pitch) + speed * float(spec.speed_pitch), 0.25, 4.0)
	var fade := 1.0
	if float(spec.fade_in) > 0: fade = clampf(float(voice.time) / float(spec.fade_in), 0, 1)
	if not voice.loop and float(spec.fade_out) > 0:
		fade *= clampf((float(voice.length) - float(voice.time) * out.pitch_scale) / float(spec.fade_out), 0, 1)
	if voice.has("release"):
		fade *= float(voice.release) / float(voice.release_length)
	out.volume_db = maxf(MUTE_DB, _gain(voice, spec) + linear_to_db(maxf(0.0003, fade)) - (8.0 if voice.blocked else 0.0))
	if voice.get("reflection", false): out.volume_db -= 5.0
	if not out is AudioStreamPlayer3D: return
	out.unit_size = maxf(0.1, float(spec.unit_size))
	out.max_distance = maxf(0.1, float(voice.data.get("distance", spec.distance)))
	out.attenuation_model = clampi(int(spec.attenuation), 0, 3)
	out.panning_strength = clampf(float(spec.pan), 0.0, 3.0)
	out.emission_angle_enabled = float(spec.cone) <= 90.0
	if out.emission_angle_enabled: out.emission_angle_degrees = clampf(float(spec.cone), 0.0, 90.0)
	out.emission_angle_filter_attenuation_db = float(spec.cone_db)
	out.attenuation_filter_cutoff_hz = 1300.0 if voice.blocked else float(spec.lowpass)
	out.attenuation_filter_db = float(spec.filter_db)
	out.area_mask = ROOM_LAYER if spec.reverb else 0


func mixer_values(bus: String) -> Dictionary:
	return _mixer_defaults.get(bus, {"db": 0.0, "mute": false, "solo": false}).merged(bank.payload.mix.get(bus, {}), true)


func _apply_settings() -> void:
	for bus_name: String in Bank.BUSES:
		var bus := AudioServer.get_bus_index(bus_name)
		if bus < 0: continue
		var mix := mixer_values(bus_name)
		if bus == 0:
			var overridden: bool = bank.payload.mix.get(bus_name, {}).has("db")
			if overridden or _master_override: AudioServer.set_bus_volume_db(bus, float(mix.db))
			else: _mixer_defaults[bus_name].db = AudioServer.get_bus_volume_db(bus)
			_master_override = overridden
		else:
			AudioServer.set_bus_volume_db(bus, float(mix.db))
		AudioServer.set_bus_mute(bus, bool(mix.mute))
		AudioServer.set_bus_solo(bus, bool(mix.solo))
	if is_instance_valid(actor): track(actor, _camera)
	settings_changed.emit()


func _clip(path: String, loop: bool) -> AudioStream:
	var key := "%s/%s" % [path, loop]
	if _cache.has(key): return _cache[key]
	var value := Bank.stream(path)
	if value == null: return null
	if value is AudioStreamWAV:
		value = value.duplicate()
		value.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		if loop: value.loop_end = int(value.get_length() * value.mix_rate)
	elif value is AudioStreamOggVorbis or value is AudioStreamMP3:
		value = value.duplicate()
		value.loop = loop
	if _cache.size() >= 64: _cache.erase(_cache.keys()[0])
	_cache[key] = value
	return value


func _select(variants: Array, previous: int) -> int:
	var total := 0.0
	for i in variants.size():
		if i != previous: total += maxf(0.0, float(variants[i].get("weight", 1.0)))
	if total <= 0.0:
		return previous if previous >= 0 and previous < variants.size() and float(variants[previous].get("weight", 1.0)) > 0.0 else -1
	var pick := _rng.randf() * total
	for i in variants.size():
		if i == previous: continue
		var weight := maxf(0.0, float(variants[i].get("weight", 1.0)))
		if weight > 0.0 and pick < weight: return i
		pick -= weight
	return -1


func _slot(id: String, positional: bool, cap: int, priority: int, loop: bool) -> int:
	var free := -1
	var lower := -1
	var matching := 0
	var oldest_match := -1
	for i in voices.size():
		var row := voices[i]
		var same_type: bool = (row.node is AudioStreamPlayer3D) == positional
		if not row.has("id"):
			if same_type: free = i
			continue
		if row.id == id:
			matching += 1
			if not row.loop and same_type and (oldest_match < 0 or float(row.time) > float(voices[oldest_match].time)): oldest_match = i
		if same_type and int(row.priority) < priority and (not row.loop or not loop) and (
				lower < 0 or int(row.priority) < int(voices[lower].priority)):
			lower = i
	if matching >= cap:
		# A repeated contact should not cut off the tail of a recent step.
		return oldest_match if oldest_match >= 0 and float(voices[oldest_match].time) > 0.22 else -1
	if free >= 0: return free
	if voices.size() >= MAX_VOICES: return lower
	var node: Node = AudioStreamPlayer3D.new() if positional else AudioStreamPlayer.new()
	add_child(node)
	voices.append({"node": node})
	return voices.size() - 1


func _stop(index: int) -> void:
	var out: Node = voices[index].node
	out.stop()
	out.stream = null
	voices[index] = {"node": out}
