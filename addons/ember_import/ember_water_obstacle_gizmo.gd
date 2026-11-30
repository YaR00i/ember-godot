@tool
extends EditorNode3DGizmoPlugin

const Obstacle = preload("res://world_look/ember_water_obstacle.gd")


func _init() -> void:
	create_material("waterline", Color(0.24, 0.9, 1.0, 0.95), false, true)
	create_material("reach", Color(1.0, 0.73, 0.29, 0.78), false, true)


func _get_gizmo_name() -> String:
	return "Ember обтекание в воде"


func _has_gizmo(node: Node3D) -> bool:
	return node is Obstacle


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	if not gizmo.is_selected(): return
	var marker := gizmo.get_node_3d() as Obstacle
	var contour := PackedVector3Array()
	var reach := PackedVector3Array()
	var axis := marker.waterline_axis()
	var across := Vector2(-axis.y, axis.x)
	for index in 48:
		for endpoint in [index, index + 1]:
			var unit := Vector2.from_angle(TAU * endpoint / 48.0)
			var ellipse := marker.waterline_radii_m * unit
			var radial := ellipse.normalized()
			var outer := ellipse + radial * marker.flow_reach_m
			contour.append(local_point(marker, axis * ellipse.x + across * ellipse.y))
			reach.append(local_point(marker, axis * outer.x + across * outer.y))
	gizmo.add_lines(contour, get_material("waterline", gizmo))
	gizmo.add_lines(reach, get_material("reach", gizmo))


func local_point(marker: Node3D, offset: Vector2) -> Vector3:
	return marker.to_local(marker.global_position + Vector3(offset.x, 0.014, offset.y))

