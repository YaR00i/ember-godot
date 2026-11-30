@tool
class_name EmberWaterObstacle
extends Marker3D
## Place the marker at the center of the rock's cross-section at the waterline.
## The footprint and reach are in world meters, independent of the prop scale.

const GROUP := &"ember_water_obstacle"

@export_group("Обтекание")
## Полуоси контура у поверхности воды по локальным X и Z, в метрах.
@export var waterline_radii_m := Vector2(0.30, 0.24):
	set(value):
		waterline_radii_m = value.max(Vector2(0.03, 0.03))
		update_gizmos()

## На сколько метров от контура постепенно ослабевает обтекание.
@export_range(0.05, 3.0, 0.01, "suffix:м") var flow_reach_m := 0.34:
	set(value):
		flow_reach_m = maxf(0.05, value)
		update_gizmos()

## Допустимое отклонение уровня воды от маркера. При выходе из диапазона эффект гаснет.
@export_range(0.03, 2.0, 0.01, "suffix:м") var vertical_tolerance_m := 0.22

@export_group("Пена")
## Прозрачность пены у камня и в следе. Ноль оставляет только обтекание.
@export_range(0.0, 1.0, 0.01) var foam_strength := 0.42
## Длина следа ниже камня по течению.
@export_range(0.0, 5.0, 0.01, "suffix:м") var foam_length_m := 0.83


func _enter_tree() -> void:
	add_to_group(GROUP)


func waterline_axis() -> Vector2:
	var axis := global_basis.x
	var horizontal := Vector2(axis.x, axis.z)
	return horizontal.normalized() if horizontal.length_squared() > 0.000001 else Vector2.RIGHT

