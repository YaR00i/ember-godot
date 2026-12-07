extends RigidBody3D
## Distributed displacement over the solver's last complete surface sample.

const FRESH_SAMPLE_SECONDS := 0.30
const WATER_DENSITY := 1000.0
const MAX_DRAG_SPEED := 4.0

var runoff: Node3D
var hull := Vector3.ONE
var relative_density := 0.5
var submerged_fraction := 0.0
var current_drag := 2.4
var follow_visible_surface := false
var sample_age := 0.0
var _volume := 0.0
var _cells := PackedVector3Array()
var _cell_extent := Vector3.ZERO


func setup(solver: Node3D, scene: PackedScene, size_scale: float, upright: bool) -> void:
	runoff = solver
	continuous_cd = true
	can_sleep = false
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
	for child in prop.get_children():
		if child == original or not child is MeshInstance3D: continue
		var extra := child.duplicate() as MeshInstance3D
		extra.position = (extra.position - bounds.get_center()) * size_scale
		extra.scale *= size_scale
		add_child(extra)
	prop.free()

	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	var along_x := hull.x >= hull.z
	if upright:
		shape.height = hull.y * 0.94
		shape.radius = minf(hull.x, hull.z) * 0.46
	else:
		shape.height = (hull.x if along_x else hull.z) * 0.94
		shape.radius = minf(hull.y, hull.z if along_x else hull.x) * 0.46
		collider.rotation = Vector3(0, 0, PI * 0.5) if along_x else Vector3(PI * 0.5, 0, 0)
	collider.shape = shape
	add_child(collider)
	_volume = PI * shape.radius * shape.radius * shape.height
	relative_density = 0.48 if upright else 0.56
	mass = WATER_DENSITY * _volume * relative_density
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.DOWN * hull.y * (0.18 if upright else 0.09)
	angular_damp = 0.30

	var counts := Vector3i(2, 3, 2) if upright else (Vector3i(4, 2, 2) if along_x else Vector3i(2, 2, 4))
	_cell_extent = hull / Vector3(counts) * 0.5
	for x in counts.x:
		for y in counts.y:
			for z in counts.z:
				var fraction := (Vector3(x, y, z) + Vector3.ONE * 0.5) / Vector3(counts)
				_cells.append((fraction - Vector3.ONE * 0.5) * hull * 0.85)

	var contact := EmberWaterContact3D.new()
	contact.radius_blocks = maxf(hull.x, hull.z) * 0.47
	contact.feet_offset_blocks = -hull.y * 0.33
	contact.max_submerge_blocks = hull.y * 1.15
	contact.set_surface_integrated(true)
	add_child(contact)


func set_density(fraction: float) -> void:
	relative_density = clampf(fraction, 0.05, 0.95)
	mass = WATER_DENSITY * _volume * relative_density


func _ready() -> void:
	if is_instance_valid(runoff): runoff.add_flotation_query()


func _exit_tree() -> void:
	if is_instance_valid(runoff): runoff.remove_flotation_query()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not is_instance_valid(runoff) or _cells.is_empty(): return
	var axes := state.transform.basis
	var radius := maxf(absf(axes.x.y) * _cell_extent.x + absf(axes.y.y) * _cell_extent.y
		+ absf(axes.z.y) * _cell_extent.z, 0.01)
	var weight := _volume * WATER_DENSITY / float(_cells.size())
	var gravity := state.total_gravity.length()
	var mass_center := axes * center_of_mass
	sample_age = maxf(0.0, runoff.simulated_seconds - runoff.flotation_sample_time)
	var current_weight := 1.0 - smoothstep(FRESH_SAMPLE_SECONDS, FRESH_SAMPLE_SECONDS * 3.0, sample_age)
	var wave := 0.0
	if follow_visible_surface:
		var center := Vector2(state.transform.origin.x, state.transform.origin.z)
		var base: Vector4 = runoff.sample_flotation(center)
		var surface: Vector4 = runoff.sample_visible_flotation(center)
		if is_finite(base.x): wave = surface.x - base.x
	var total := 0.0
	for local in _cells:
		var arm := axes * local
		var point := state.transform.origin + arm
		var water: Vector4 = runoff.sample_flotation(Vector2(point.x, point.z))
		if not is_finite(water.x): continue
		var submerged := clampf((water.x + wave - point.y + radius) / (2.0 * radius), 0.0, 1.0)
		if submerged <= 0.0: continue
		var displacement_center := arm - Vector3.UP * radius * (1.0 - submerged)
		var velocity := state.linear_velocity + state.angular_velocity.cross(displacement_center - mass_center)
		var current := Vector3(water.y, 0.0, water.z) * current_weight
		var relative := (current - velocity).limit_length(MAX_DRAG_SPEED)
		var drag := relative * Vector3(current_drag, 3.8, current_drag)
		state.apply_force((Vector3.UP * gravity + drag) * (weight * submerged), displacement_center)
		total += submerged
	submerged_fraction = total / float(_cells.size())
