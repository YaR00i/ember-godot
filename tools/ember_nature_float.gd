extends RigidBody3D
## A small physical prop supported at four points by the existing water solver.

var runoff: Node3D
var hull := Vector3.ONE
var _lift_points := PackedVector3Array()
var _gravity := 9.8


func setup(solver: Node3D, scene: PackedScene, size_scale: float, body_mass: float) -> void:
	runoff = solver
	mass = body_mass
	can_sleep = false
	continuous_cd = true
	angular_damp = 0.65
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	var prop := scene.instantiate()
	var original := prop.get_node("Mesh") as MeshInstance3D
	var mesh := original.mesh
	var bounds := mesh.get_aabb()
	hull = bounds.size * size_scale

	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.scale = Vector3.ONE * size_scale
	visual.position = -bounds.get_center() * size_scale
	for surface in mesh.get_surface_count():
		visual.set_surface_override_material(surface, original.get_surface_override_material(surface))
	add_child(visual)
	prop.free()

	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = hull * 0.93
	collider.shape = shape
	add_child(collider)
	var contact := EmberWaterContact3D.new()
	contact.radius_blocks = maxf(hull.x, hull.z) * 0.47
	contact.feet_offset_blocks = -hull.y * 0.33
	contact.max_submerge_blocks = hull.y * 1.1
	contact.set_surface_integrated(true)
	add_child(contact)

	for lateral in [-0.32, 0.32]:
		for longitudinal in [-0.32, 0.32]:
			_lift_points.append(Vector3(hull.x * lateral, -hull.y * 0.38, hull.z * longitudinal))


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(runoff): return
	for local in _lift_points:
		var arm := global_basis * local
		var point := global_position + arm
		var water_y: float = runoff.surface_at(point)
		if not is_finite(water_y) or point.y >= water_y: continue
		var immersion := clampf((water_y - point.y) / (hull.y * 0.28), 0.0, 2.2)
		var velocity := linear_velocity + angular_velocity.cross(arm)
		var lift := maxf(0.0, _gravity * immersion - velocity.y * 7.0)
		var water: Vector4 = runoff.sample_at(Vector2(point.x, point.z))
		var drag := Vector3(water.y - velocity.x, 0.0, water.z - velocity.z)
		apply_force((Vector3.UP * lift + drag * 3.2 * minf(immersion, 1.0)) * mass * 0.25, arm)
