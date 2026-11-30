@tool
extends StaticBody3D
## Generated treads are the visible and foot-placement geometry.
## The body walks on a continuous incline ending at the upper tread.

var _treads: Array[CollisionShape3D] = []


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for child in get_children():
		var tread := child as CollisionShape3D
		if tread != null and tread.shape is BoxShape3D and str(tread.name).begins_with("Проступь"):
			_treads.append(tread)
	if _treads.is_empty():
		return
	_treads.sort_custom(func(a: CollisionShape3D, b: CollisionShape3D): return a.position.z < b.position.z)
	var first := _treads[0]
	var last := _treads[-1]
	var start_z: float = first.position.z - first.shape.size.z * 0.5
	var end_z: float = last.position.z + last.shape.size.z * 0.5
	var top: float = last.position.y + last.shape.size.y * 0.5
	if top <= 0.0 or top >= last.position.z - start_z:
		return

	var half_width: float = first.shape.size.x * 0.5
	var points := PackedVector3Array()
	for x in [first.position.x - half_width, first.position.x + half_width]:
		for yz in [Vector2(-0.14, start_z), Vector2(0, start_z), Vector2(top, last.position.z),
				Vector2(top, end_z), Vector2(-0.14, end_z)]:
			points.append(Vector3(x, yz.x, yz.y))
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = points
	var support := CollisionShape3D.new()
	support.name = "ОпораХодьбы"
	support.shape = ramp
	add_child(support)
	for tread in _treads:
		tread.disabled = true


func tread_surface_at(world_point: Vector3) -> Vector3:
	var point := to_local(world_point)
	for tread in _treads:
		var half: Vector3 = tread.shape.size * 0.5
		var offset := point - tread.position
		if absf(offset.x) <= half.x and absf(offset.z) <= half.z:
			point.y = tread.position.y + half.y
			return to_global(point)
	return Vector3.INF
