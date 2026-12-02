extends RefCounted
## Convert a world-space heading without overwriting the model's imported yaw.

static func local_yaw(pivot: Node3D, world_direction: Vector3, forward_sign := 1.0) -> float:
	var direction := world_direction.slide(Vector3.UP)
	if direction.is_zero_approx():
		return pivot.rotation.y
	var parent := pivot.get_parent_node_3d()
	if parent != null and not pivot.top_level:
		direction = parent.global_basis.inverse() * direction
	return atan2(forward_sign * direction.x, forward_sign * direction.z)


static func world_forward(pivot: Node3D, forward_sign := 1.0) -> Vector3:
	return (pivot.global_basis.z * forward_sign).slide(Vector3.UP).normalized()
