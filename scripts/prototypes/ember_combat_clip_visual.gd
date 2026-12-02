@tool
extends Node3D
## Optional presentation for combat models with the idle, walk and attack clips.

const ActorFacing = preload("res://scripts/ember_actor_facing.gd")

@onready var _player := $Model/AnimationPlayer as AnimationPlayer


func _ready() -> void:
	if Engine.is_editor_hint() and not has_meta("combat_authoring_replay"):
		return
	for clip in [&"idle", &"walk"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.get_animation(&"attack").loop_mode = Animation.LOOP_NONE
	_player.animation_finished.connect(_on_animation_finished)
	play_combat_clip(&"idle")


func play_combat_clip(clip: StringName, world_speed := 0.0) -> void:
	var speed := 1.0
	match clip:
		&"walk": speed = clampf(world_speed / 2.4, 0.65, 2.5)
		&"attack": speed = 2.7
	_player.play(clip, 0.05, speed)


func face_combat_direction(direction: Vector3) -> void:
	rotation.y = ActorFacing.local_yaw(self, direction)


func combat_forward() -> Vector3:
	return ActorFacing.world_forward(self)


func _on_animation_finished(clip: StringName) -> void:
	if clip == &"attack":
		play_combat_clip(&"idle")
