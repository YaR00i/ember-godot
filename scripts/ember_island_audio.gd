extends Node3D
## Map-owned environmental audio. Gameplay contacts dispatch through the shared bank.

signal cue_played(cue: StringName, indoor: bool)
signal world_point_picked(point: Vector3)

const Runtime := preload("res://scripts/audio/ember_audio_runtime.gd")
const Contacts := preload("res://scripts/audio/ember_foot_contacts.gd")
const WALKABLE := 1
const MAX_LOOPS := 4

@export var soundscape: Resource

@onready var room: Area3D = $WoodRoom
@onready var route_start: Marker3D = $RouteStart
@onready var terrain: Node3D = get_parent().get_node_or_null("Map/Terrain3D")
@onready var water: Node = get_parent().get_node_or_null("ConnectedWater")

var runtime: Node3D
var show_audio_map := false
var measure_tick := false
var tick_us := 0
var pick_world := false
var _pick_index := -1
var _player: EmberPlayer
var _party: Node3D
var _camera: Camera3D
var _contacts := Contacts.new()
var _zones: Array[Area3D] = []
var _placements: Array[Dictionary] = []
var _map_rows: Array = []
var _loops: Dictionary = {}
var _plants: Dictionary = {}
var _cloth: Dictionary = {}
var _room_mix := 0.0
var _scan := 0.0
var _redraw := 0.0
var _debug := MeshInstance3D.new()
var _foot_label: Label
var _lines := ImmediateMesh.new()
var _line_material := StandardMaterial3D.new()
var _door: Node
var _door_open := -1.0


func _initialize(target: EmberPlayer) -> void:
	_player = target
	_party = get_parent().get_node_or_null("PartyFollowers")
	runtime = Runtime.install(get_parent())
	runtime.map_id = str(get_parent().get("map_id"))
	if soundscape != null: runtime.bank.attach_map(runtime.map_id, soundscape.placements)
	runtime.played.connect(_emitted)
	_zones.append(room)
	_contacts.terrain = terrain
	_contacts.water = water
	_contacts.audio = runtime
	_player.shared_ground_contacts = true
	_camera = _player.camera_rig.view_camera()
	_door = get_parent().get_node_or_null("Map/Props/ДомПоКонтуру/ContourWall0/НаружнаяДверь")
	if "--island-audio-route" in OS.get_cmdline_user_args():
		_player.global_transform = route_start.global_transform
		_player.face_direction(-route_start.global_basis.z)
		_player.camera_rig.reset_follow_height()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.vertex_color_use_as_albedo = true
	_debug.mesh = _lines
	_debug.material_override = _line_material
	_debug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_debug)
	_debug.top_level = true
	_debug.hide()
	var overlay := CanvasLayer.new()
	overlay.layer = 2
	add_child(overlay)
	_foot_label = Label.new()
	_foot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_label.position = Vector2(18, 83)
	_foot_label.add_theme_constant_override("outline_size", 5)
	_foot_label.text = "Контакты шагов"
	_foot_label.hide()
	overlay.add_child(_foot_label)
	_sync_map()


func _physics_process(dt: float) -> void:
	var started := Time.get_ticks_usec() if measure_tick else 0
	if not is_instance_valid(_player):
		var target := get_parent().get_node_or_null("Player") as EmberPlayer
		if target == null: return
		_initialize(target)
	_camera = _player.camera_rig.view_camera()
	runtime.track(_player, _camera)
	var indoor := _inside()
	_room_mix = move_toward(_room_mix, 1.0 if indoor else 0.0, dt * 1.45)
	var motion := _contacts.sample(_player, _player._hoshi_visual, _player.controlled_hero_id, true, dt)
	_movement(_player, _player.controlled_hero_id, motion, dt, true)
	if is_instance_valid(_party):
		for child in _party.get_children():
			if child is Node3D and child.has_meta("hero_id") and child.visible and child.global_position.distance_to(_player.global_position) < 14.0:
				var hero := str(child.get_meta("hero_id"))
				var follow := _contacts.sample(child, child.get_node_or_null("HeroVisual"), hero, false, dt)
				_movement(child, hero, follow, dt, false)
	_update_door()
	_scan -= dt
	if _scan <= 0.0:
		_scan = 0.15
		if _map_rows != runtime.bank.payload.maps.get(runtime.map_id, []): _sync_map()
		_update_loops()
	_redraw -= dt
	if show_audio_map and _redraw <= 0.0:
		_redraw = 0.20
		_draw_map()
	elif not show_audio_map and _debug.visible:
		_debug.hide()
	_foot_label.visible = show_audio_map
	if measure_tick: tick_us = Time.get_ticks_usec() - started


func _movement(subject: Node3D, hero: String, motion: Dictionary, dt: float, leader: bool) -> void:
	var speed := float(motion.get("speed", 0.0))
	var acceleration := absf(float(motion.get("acceleration", 0.0)))
	var turn := float(motion.get("turn", 0.0))
	var energy := clampf(speed * 0.14 + acceleration * 0.022 + turn * 0.38, 0.0, 1.0)
	var state: Dictionary = _cloth.get(subject.get_instance_id(), {"amount": 0.0, "energy": 0.0, "gear": 0.0})
	state.energy = lerpf(float(state.energy), energy, 1.0 - exp(-dt * 10.0))
	state.gear = maxf(0.0, float(state.gear) - dt)
	if speed > 0.32:
		state.amount += dt * float(state.energy)
	else:
		state.amount = maxf(0.0, float(state.amount) - dt * 1.1)
	var profile: Dictionary = runtime.bank.profile(hero)
	var strength := clampf(float(state.energy) + turn * 0.22, 0.08, 1.0)
	var position := subject.global_position + Vector3.UP * 0.92
	var gain := float(profile.gain) + (0.0 if leader else float(profile.companion_gain))
	if float(state.amount) >= 0.36 and speed > 0.32:
		state.amount = 0.0
		runtime.emit_event(str(profile.cloth), {"position": position, "actor": hero, "emitter": hero, "force": strength, "speed": speed, "gain": gain})
	if state.gear <= 0 and (speed > 2.8 and acceleration > 7.0 or turn > 0.38 and speed > 1.8):
		state.gear = 0.65
		runtime.emit_event(str(profile.equipment), {"position": position, "actor": hero, "emitter": hero, "force": strength, "gain": gain})
	_cloth[subject.get_instance_id()] = state
	_vegetation(subject, hero, motion, dt, gain)


func _vegetation(subject: Node3D, hero: String, motion: Dictionary, dt: float, gain: float) -> void:
	var speed := float(motion.get("speed", 0.0))
	var direction: Vector3 = motion.get("direction", Vector3.ZERO)
	for plant in _placements:
		if plant.kind != "plant": continue
		var point := _point(plant)
		var center := subject.global_position + Vector3.UP * 0.52
		var offset := center - point
		var radius := float(plant.radius)
		if absf(offset.y) > radius + 0.45: continue
		var horizontal := offset.slide(Vector3.UP)
		var distance := horizontal.length()
		var key := "%s/%s" % [subject.get_instance_id(), plant.index]
		if distance > radius + 0.20:
			_plants.erase(key)
			continue
		var inward := -direction.dot(horizontal.normalized()) if distance > 0.02 else 0.0
		var penetration := 1.0 - clampf(distance / maxf(radius, 0.10), 0.0, 1.0)
		var target := clampf((speed / 3.6) * (0.30 + penetration * 0.75 + maxf(inward, 0.0) * 0.20) * float(plant.density), 0.0, 1.0)
		var sample: Dictionary = _plants.get(key, {"energy": 0.0, "travel": 0.0, "struck": false})
		var before := float(sample.energy)
		sample.energy = move_toward(before, target, dt * (5.0 if target > before else 2.8))
		var at := point + horizontal.limit_length(radius * 0.82) * 0.61 + Vector3.UP * clampf(offset.y * 0.42, -0.22, 0.28)
		var event := ""
		if before < 0.12 and float(sample.energy) >= 0.12:
			event = str(plant.event)
			sample.travel = 0.0
		elif target > 0.69 and inward > 0.16 and not sample.struck:
			event = str(runtime.bank.payload.bindings.brush_hit)
			sample.struck = true
		elif speed > 0.30 and sample.energy > 0.17:
			sample.travel += dt * speed * float(sample.energy)
			if float(sample.travel) > 0.58:
				event = str(runtime.bank.payload.bindings.brush_move)
				sample.travel = 0.0
		if target < 0.08 and float(sample.energy) < 0.10:
			sample.struck = false
			sample.travel = 0.0
		_plants[key] = sample
		if not event.is_empty():
			runtime.emit_event(event, {"position": at, "actor": hero, "emitter": key,
				"force": maxf(float(sample.energy), 0.18), "speed": speed, "gain": gain + float(plant.gain), "plant": plant.index})


func _update_door() -> void:
	if not is_instance_valid(_door): return
	var leaf: Node3D = _door.swing_leaf()
	if not is_instance_valid(leaf): return
	var angle := absf(leaf.rotation.y)
	if _door_open >= 0.0 and absf(_door_open - angle) > 0.02 and (_door_open < 0.10 or angle < 0.10):
		runtime.emit_event(str(runtime.bank.payload.bindings.door),
			{"position": leaf.global_position, "force": 0.46, "emitter": "coastal_door"})
	_door_open = angle


func _inside() -> bool:
	for zone in _zones:
		if is_instance_valid(zone) and zone.overlaps_body(_player): return true
	return false


func _sync_map() -> void:
	for index: int in _loops.values(): runtime.release(index)
	_loops.clear()
	for i in range(1, _zones.size()):
		_zones[i].queue_free()
	_zones.resize(1)
	_placements.clear()
	_map_rows = runtime.bank.payload.maps.get(runtime.map_id, []).duplicate(true)
	for i in mini(_map_rows.size(), 128):
		var entry: Dictionary = runtime.bank.placement(runtime.map_id, i)
		entry.index = i
		if entry.kind == "room":
			if _zones.size() < 9: _add_room(entry)
		_placements.append(entry)


func _add_room(entry: Dictionary) -> void:
	var area := Area3D.new()
	area.collision_layer = Runtime.ROOM_LAYER
	area.collision_mask = 2
	area.reverb_bus_enabled = true
	area.reverb_bus_name = &"IslandWoodRoom"
	area.reverb_bus_amount = clampf(float(entry.wet), 0.0, 1.0)
	area.priority = 1
	var shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(maxf(0.2, float(entry.radius)) * 2.0, 3.1, maxf(0.2, float(entry.radius)) * 2.0)
	shape.shape = volume
	area.add_child(shape)
	add_child(area)
	area.global_position = _point(entry)
	area.rotation.y = deg_to_rad(float(entry.yaw))
	_zones.append(area)


func _update_loops() -> void:
	var nearby: Array[Dictionary] = []
	var one_shots: Array[Dictionary] = []
	var at: Vector3 = runtime.listener.global_position
	for entry in _placements:
		if entry.kind not in ["ambience", "emitter"] or str(entry.event).is_empty(): continue
		var point := _point(entry)
		var radius := clampf(float(entry.radius), 0.4, 150.0)
		var ratio := point.distance_to(at) / radius
		if ratio >= 1.03: continue
		var candidates := nearby if entry.kind == "ambience" or runtime.bank.event(entry.event).loop else one_shots
		candidates.append({"entry": entry, "ratio": ratio})
	nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.ratio) < float(b.ratio))
	var awake := {}
	for item in nearby.slice(0, MAX_LOOPS) + one_shots:
		var entry: Dictionary = item.entry
		var id := int(entry.index)
		awake[id] = true
		var source := "map.%s" % id
		var distance := float(entry.radius)
		var loop: bool = entry.kind == "ambience" or runtime.bank.event(entry.event).loop
		var point := _point(entry)
		if not _loops.has(id):
			var heading := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(entry.yaw)))
			var slot: int = runtime.play_event(str(entry.event), {"position": point, "direction": heading,
				"emitter": source, "loop": loop, "distance": distance, "priority": -2 if loop else 0, "gain": float(entry.gain)})
			if slot >= 0: _loops[id] = slot
		elif loop and not runtime.active(int(_loops[id]), source):
			_loops.erase(id)
		if _loops.has(id) and runtime.active(int(_loops[id]), source):
			var door_bleed := lerpf(19.0, 11.0, smoothstep(0.0, 1.45, maxf(0.0, _door_open)))
			var energy := _water_gain(str(entry.event), point)
			runtime.set_voice_gain(int(_loops[id]), -_room_mix * door_bleed + energy, point)
	for id: int in _loops.keys():
		if awake.has(id): continue
		if runtime.active(int(_loops[id]), "map.%s" % id): runtime.release(int(_loops[id]), 0.45)
		_loops.erase(id)


func _water_gain(event: String, point: Vector3) -> float:
	if not event.begins_with("water.") or not is_instance_valid(water): return 0.0
	var runoff: Node = water.get("runoff")
	if runoff == null or not runoff.initialized: return 0.0
	var sample: Vector4 = runoff.sample_flotation(Vector2(point.x, point.z))
	var flow := Vector2(sample.y, sample.z).length() if is_finite(sample.x) else 0.0
	var values: Variant = water.get("nature_water_values")
	var wave := float(values.get("wave_height", 0.10)) if values is Dictionary else 0.10
	return lerpf(-3.0, 2.0, smoothstep(0.025, 0.40, wave + flow * 0.18))


func _point(entry: Dictionary) -> Vector3:
	var value: Array = entry.position
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func _emitted(data: Dictionary) -> void:
	var id := str(data.event)
	if id.begins_with("step."):
		var surface := StringName(data.get("surface", id.get_slice(".", 1)))
		cue_played.emit(surface, _inside())
		if show_audio_map and is_instance_valid(_foot_label) and data.get("actor") == _player.controlled_hero_id:
			var title: String = {"grass": "трава", "stone": "камень", "sand": "песок", "dirt": "грунт",
				"wood": "дерево", "water": "вода"}.get(surface, str(surface))
			var foot := "левая" if data.get("foot") == "left" else "правая"
			_foot_label.text = "Шаг · %s · %s" % [foot, title]
	elif id.begins_with("plant."): cue_played.emit(&"leaves", _inside())
	elif id.begins_with("motion.cloth"): cue_played.emit(&"cloth", _inside())


func _unhandled_input(event: InputEvent) -> void:
	if not pick_world or _camera == null: return
	if event.is_action_pressed("ui_cancel"):
		pick_world = false
		return
	if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed: return
	var from := _camera.project_ray_origin(event.position)
	var to := from + _camera.project_ray_normal(event.position) * 220.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALKABLE))
	if hit.is_empty(): return
	pick_world = false
	get_viewport().set_input_as_handled()
	var point: Vector3 = hit.position + Vector3.UP * 0.6
	if _pick_index >= 0:
		runtime.bank.change("maps", runtime.map_id, "position", [point.x, point.y, point.z], _pick_index)
		_pick_index = -1
	world_point_picked.emit(point)


func save_scene_soundscape() -> Error:
	if soundscape == null or soundscape.resource_path.is_empty(): return ERR_UNAVAILABLE
	var output := soundscape.duplicate(true)
	var rows: Array[Dictionary] = []
	rows.assign(runtime.bank.payload.maps.get(runtime.map_id, []))
	var authored: Resource = load(runtime.bank.BANK_PATH)
	for row: Dictionary in rows:
		if not str(row.get("event", "")).is_empty() and not authored.payload.events.has(row.event): return ERR_UNAVAILABLE
	output.placements = rows
	var result := ResourceSaver.save(output, soundscape.resource_path)
	if result == OK: runtime.bank.baseline.maps[runtime.map_id] = rows.duplicate(true)
	return result


func prepare_pick(index: int) -> void:
	_pick_index = index
	pick_world = true
	show_audio_map = true


func _draw_map() -> void:
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for row in _placements:
		var point := _point(row)
		_ring(point, float(row.radius), Color("fed48c") if row.kind == "ambience" else Color("75e0bd"))
	for record: Dictionary in runtime.trace:
		if not record.has("foot") or Time.get_ticks_msec() - int(record.time) > 1500: continue
		_ring(record.position + Vector3.UP * 0.08, 0.14, Color("f78863"))
	_lines.surface_end()
	_debug.show()


func _ring(point: Vector3, radius: float, color: Color) -> void:
	for i in 32:
		for step in [i, i + 1]:
			var angle := TAU * float(step) / 32.0
			_lines.surface_set_color(color)
			_lines.surface_add_vertex(point + Vector3(cos(angle), 0.03, sin(angle)) * radius)
