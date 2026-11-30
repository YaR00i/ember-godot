@tool
extends Node3D
## Optional presentation for combat models with the idle, walk and attack clips.

@onready var _player := $Model/AnimationPlayer as AnimationPlayer


func _ready() -> void:
	if Engine.is_editor_hint() and not has_meta("combat_authoring_replay"):
		return
	for clip in [&"idle", &"walk"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.get_animation(&"attack").loop_mode = Animation.LOOP_NONE
	_player.animation_finished.connect(_on_animation_finished)
	play_combat_clip(&"idle")


func play_combat_clip(clip: StringName) -> void:
	var speed := 1.0
	match clip:
		&"walk": speed = 2.5
		&"attack": speed = 2.7
	_player.play(clip, 0.05, speed)


func face_combat_direction(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		rotation.y = atan2(direction.x, direction.z)


func _on_animation_finished(clip: StringName) -> void:
	if clip == &"attack":
		play_combat_clip(&"idle")
