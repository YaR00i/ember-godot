extends Node3D
## Sound sources and the walking mix for the island's coastal house route.

signal cue_played(cue: StringName, indoor: bool)

const SAMPLES := "res://assets/audio/island/"
const FOLEY_BUS := &"IslandFoley"
const ROOM_LAYER := 1 << 18
const WALKABLE := 1

@onready var room: Area3D = $WoodRoom
@onready var brush: Area3D = $Brush
@onready var route_start: Marker3D = $RouteStart
@onready var shore: AudioStreamPlayer3D = $Shore
@onready var canopy: AudioStreamPlayer3D = $Canopy
@onready var terrain: Terrain3D = $"../Map/Terrain3D"

var _player: EmberPlayer
var _listener := AudioListener3D.new()
var _step := AudioStreamPlayer3D.new()
var _cloth := AudioStreamPlayer3D.new()
var _leaves := AudioStreamPlayer3D.new()
var _surface_streams: Dictionary[StringName, AudioStreamRandomizer] = {}
var _previous := Vector3.INF
var _distance := 0.0
var _steps := 0
var _brush_time := 0.0
var _room_mix := 0.0
var _shore_outside_db := 0.0
var _canopy_outside_db := 0.0


func _ready() -> void:
	add_child(_listener)
	_listener.make_current()
	_shore_outside_db = shore.volume_db
	_canopy_outside_db = canopy.volume_db
	for track: AudioStreamPlayer3D in [shore, canopy]:
		var stream := _sample("shore_loop" if track == shore else "canopy_loop")
		stream.loop = true
		track.stream = stream
		track.play()
	for surface: StringName in [&"sand", &"grass", &"stone", &"wood"]:
		_surface_streams[surface] = _variants("step_" + str(surface), 4, 1.10)
	_setup_foley(_step, -8.0, true)
	_setup_foley(_cloth, -19.0, true)
	_setup_foley(_leaves, -11.0, false)
	_cloth.stream = _variants("cloth", 3, 1.12)
	_leaves.stream = _variants("leaves", 4, 1.09)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_player):
		_player = get_parent().get_node_or_null("Player") as EmberPlayer
		if _player == null: return
		if "--island-audio-route" in OS.get_cmdline_user_args():
			_player.global_transform = route_start.global_transform
			_player.face_direction(-route_start.global_basis.z)
			_player.camera_rig.reset_follow_height()
		_previous = _player.global_position
	var at := _player.global_position
	var indoor := room.overlaps_body(_player)
	_room_mix = move_toward(_room_mix, 1.0 if indoor else 0.0, dt * 1.45)
	shore.volume_db = _shore_outside_db - _room_mix * 16.0
	canopy.volume_db = _canopy_outside_db - _room_mix * 13.0
	_cloth.global_position = at + Vector3.UP * 0.94
	var camera := _player.camera_rig.view_camera()
	if camera != null: _listener.global_basis = camera.global_basis.orthonormalized()
	_listener.global_position = at + Vector3.UP * 1.28
	var distance := (at - _previous).slide(Vector3.UP).length()
	_previous = at
	_brush_time = maxf(0.0, _brush_time - dt)
	if not _player.is_on_floor() or distance > 0.60:
		_distance = 0.0
		return
	if distance < dt * 0.34: return
	if brush.overlaps_body(_player) and _brush_time <= 0.0:
		_play(_leaves, &"leaves", at + Vector3.UP * 0.64, indoor)
		_brush_time = 0.75
	_distance += distance
	var stride := lerpf(0.65, 1.18, smoothstep(0.65, 4.0, distance / dt))
	if _distance < stride: return
	_distance -= stride
	_steps += 1
	var surface := _surface(at, indoor)
	if _step.stream != _surface_streams[surface]: _step.stream = _surface_streams[surface]
	_play(_step, surface, at + Vector3.UP * 0.17, indoor)
	if _steps % 3 == 1:
		_play(_cloth, &"cloth", at + Vector3.UP * 0.94, indoor)


func _surface(at: Vector3, indoor: bool) -> StringName:
	if indoor: return &"wood"
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.22, at - Vector3.UP * 0.60, WALKABLE, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var collider := hit.collider as Node
		if collider != terrain:
			if collider != null and collider.is_in_group(&"island_wood_surface"): return &"wood"
			if collider != null: return &"stone"
	var layers := terrain.data.get_texture_id(at)
	match int(layers.x if layers.z < 0.5 else layers.y):
		1, 3, 7, 9: return &"sand"
		2: return &"stone"
	return &"grass"


func _setup_foley(emitter: AudioStreamPlayer3D, gain: float, acoustics: bool) -> void:
	emitter.bus = FOLEY_BUS
	emitter.area_mask = ROOM_LAYER if acoustics else 0
	emitter.volume_db = gain
	emitter.unit_size = 3.0
	emitter.max_distance = 16.0
	emitter.attenuation_filter_db = -7.0
	emitter.panning_strength = 0.6
	add_child(emitter)


func _play(emitter: AudioStreamPlayer3D, cue: StringName, point: Vector3, indoor: bool) -> void:
	emitter.global_position = point
	emitter.play()
	cue_played.emit(cue, indoor)


func _variants(prefix: String, count: int, variation: float) -> AudioStreamRandomizer:
	var stream := AudioStreamRandomizer.new()
	stream.random_pitch = variation
	stream.random_volume_offset_db = 1.2
	for i in count:
		stream.add_stream(i, _sample("%s_%d" % [prefix, i + 1]), 1.0)
	return stream


func _sample(name: String) -> AudioStreamOggVorbis:
	var path := SAMPLES + name + ".ogg"
	if ResourceLoader.exists(path): return load(path) as AudioStreamOggVorbis
	return AudioStreamOggVorbis.load_from_file(path)
