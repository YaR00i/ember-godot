extends Area3D
## A generated scene binding. The circuit component owns its momentary signal.
const PROJECTILE_LAYER := 32
var component: Node


func staff_aim_point() -> Vector3:
	return $Shape.global_position


func receive_staff_projectile() -> bool:
	return is_instance_valid(component) and component.receive_projectile()
