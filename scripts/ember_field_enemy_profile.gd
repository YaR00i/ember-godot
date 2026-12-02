@tool
class_name EmberFieldEnemyProfile
extends Resource
## Shared appearance and exploration behavior. The combat unit owns the
## identity and battle stats. A placed actor owns its route and current state.

@export_group("Внешность")
@export var visual_scene: PackedScene
## Use the unit's authored combat color to show the existing marker when
## the unit has no character model.
@export var use_combat_marker := false
@export_range(0.01, 20.0, 0.01) var model_scale := 1.0
@export_range(-180.0, 180.0, 1.0, "suffix:°") var model_yaw_degrees := 0.0
@export var idle_animation: StringName
@export var walk_animation: StringName
@export var run_animation: StringName
@export var attack_animation: StringName

@export_group("Патруль и преследование")
@export_range(0.0, 12.0, 0.05, "suffix:m/s") var patrol_speed := 1.25
@export_range(0.1, 16.0, 0.05, "suffix:m/s") var pursuit_speed := 4.1
@export_range(0.1, 80.0, 0.1, "suffix:m") var pursuit_radius := 8.0
@export var return_to_route := true

@export_group("Обнаружение и атака")
@export var aggressive := true
@export_range(0.1, 80.0, 0.1, "suffix:m") var sight_distance := 5.5
@export_range(1.0, 360.0, 1.0, "suffix:°") var sight_angle_degrees := 151.0
@export_range(0.1, 10.0, 0.05, "suffix:m") var maximum_height_difference := 1.5
@export_range(0.0, 20.0, 0.1, "suffix:s") var lose_sight_seconds := 0.8
@export_range(0.0, 20.0, 0.1, "suffix:s") var search_seconds := 0.0
@export_range(0.1, 10.0, 0.05, "suffix:m") var attack_distance := 1.0
@export_range(0.0, 3.0, 0.05, "suffix:s") var attack_windup_seconds := 0.0

@export_group("Размеры и физика")
@export_range(0.1, 5.0, 0.01, "suffix:m") var body_radius := 0.32
@export_range(0.2, 10.0, 0.01, "suffix:m") var body_height := 0.75
@export_range(0.1, 10.0, 0.01, "suffix:m") var eye_height := 0.5
@export_range(0.01, 2.0, 0.01, "suffix:m") var maximum_step_height := 0.24


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if (visual_scene != null) == use_combat_marker:
		errors.append("Выберите сцену внешности или включите боевой маркер.")
	if use_combat_marker and (
		not idle_animation.is_empty() or not walk_animation.is_empty()
		or not run_animation.is_empty() or not attack_animation.is_empty()
	):
		errors.append("У боевого маркера нет клипов. Уберите назначения или выберите сцену с анимациями.")
	if model_scale <= 0.0:
		errors.append("Масштаб модели должен быть больше нуля.")
	if patrol_speed < 0.0 or pursuit_speed <= 0.0:
		errors.append("Скорость патруля не может быть отрицательной, скорость погони должна быть положительной.")
	if body_radius <= 0.0 or body_height < 2.0 * body_radius:
		errors.append("Высота коллайдера должна быть не меньше его диаметра.")
	if eye_height <= 0.0 or maximum_step_height <= 0.0:
		errors.append("Высота глаз и допустимый шаг должны быть больше нуля.")
	if aggressive and (
		sight_distance <= 0.0 or sight_angle_degrees <= 0.0 or sight_angle_degrees > 360.0
		or maximum_height_difference <= 0.0 or attack_distance <= 0.0 or pursuit_radius <= 0.0
	):
		errors.append("Проверьте дальность обнаружения и атаки, угол обзора и предел погони.")
	if lose_sight_seconds < 0.0 or search_seconds < 0.0 or attack_windup_seconds < 0.0:
		errors.append("Задержки потери цели, поиска и атаки не могут быть отрицательными.")
	return errors
