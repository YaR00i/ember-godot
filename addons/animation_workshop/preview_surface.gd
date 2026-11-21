@tool
extends Node3D

const Profile = preload("profile.gd")


class FootTargets extends SkeletonModifier3D:
	var surface: Node3D
	var model: Node3D
	var height_at_body := 0.0
	var feet: Array[int] = []
	var knees: Array[int] = []
	var thighs: Array[int] = []
	var targets: Array[Marker3D] = []
	var poles: Array[Marker3D] = []

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if skeleton == null or not is_instance_valid(surface): return
		for side in feet.size():
			var foot := skeleton.to_global(skeleton.get_bone_global_pose(feet[side]).origin)
			var knee := skeleton.to_global(skeleton.get_bone_global_pose(knees[side]).origin)
			var floor: float = surface.floor_height(foot)
			targets[side].global_position = foot + Vector3.UP * (floor - height_at_body)
			var thigh := skeleton.to_global(skeleton.get_bone_global_pose(thighs[side]).origin)
			var axis := (foot - thigh).normalized()
			var bend := (knee - thigh).slide(axis)
			var hint := bend.normalized() if bend.length_squared() > 0.00001 else model.global_basis.z.normalized()
			poles[side].global_position = knee + hint * 0.35


var active := false
var pinned := false
var align_feet := false
var pitch := 0.0
var roll := 0.0
var height := 0.0
var _floor: MeshInstance3D
var _model: Node3D
var _base := Vector3.ZERO
var _targets: FootTargets
var _solvers: Array[TwoBoneIK3D] = []


func _ready() -> void:
	_floor = MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(9, 9)
	_floor.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("384152")
	_floor.material_override = material
	add_child(_floor)
	var grid := MeshInstance3D.new()
	var lines := ImmediateMesh.new()
	var grid_material := StandardMaterial3D.new()
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.albedo_color = Color("596578")
	lines.surface_begin(Mesh.PRIMITIVE_LINES, grid_material)
	for i in range(-18, 19):
		var d := i * 0.25
		lines.surface_add_vertex(Vector3(d, 0.002, -4.5))
		lines.surface_add_vertex(Vector3(d, 0.002, 4.5))
		lines.surface_add_vertex(Vector3(-4.5, 0.002, d))
		lines.surface_add_vertex(Vector3(4.5, 0.002, d))
	lines.surface_end()
	grid.mesh = lines
	_floor.add_child(grid)


func configure(enabled: bool, x_degrees: float, z_degrees: float, metres: float) -> void:
	active = enabled
	pitch = x_degrees
	roll = z_degrees
	height = metres
	_floor.rotation_degrees = Vector3(pitch, 0, roll) if active else Vector3.ZERO
	_floor.position.y = height if active else 0.0


# Read the authored floor (including shoes) relative to each ankle/toe in
# rest space, then use those offsets at the opening pose. Only correct a
# penetration, so an authored airborne pose can still start above the grid.
func ground_opening_pose(model: Node3D, skeleton: Skeleton3D) -> void:
	if not is_instance_valid(model) or not is_instance_valid(skeleton) or not model.is_ancestor_of(skeleton): return
	var avatar: Node3D = skeleton
	while avatar != model and not avatar.has_meta(&"character_floor") and not avatar.has_meta(&"hoshi_floor"):
		avatar = avatar.get_parent_node_3d()
	var parent := model.get_parent_node_3d()
	if parent == null: return
	var authored_floor: float = avatar.get_meta(&"character_floor", avatar.get_meta(&"hoshi_floor", 0.0))
	var floor_world := avatar.to_global(Vector3.UP * authored_floor).y
	var previous: Vector3 = model.get_meta(&"_preview_ground_lift", Vector3.ZERO)
	var surface_offset := model.position - _base if model == _model else Vector3.ZERO
	var offset_y := (parent.global_basis * (previous + surface_offset)).y
	var sole := floor_world
	var has_support := false
	for role in ["leftFoot", "rightFoot", "leftToes", "rightToes"]:
		var bone := skeleton.find_bone(Profile.ROLES[role])
		if bone < 0: continue
		var posed := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin).y
		var rest := skeleton.to_global(skeleton.get_bone_global_rest(bone).origin).y
		var height := floor_world + posed - rest
		sole = minf(sole, height) if has_support else height
		has_support = true
	var lift := parent.global_basis.inverse() * Vector3.UP * maxf(0.0, global_position.y + 0.004 - sole + offset_y)
	var delta := lift - previous
	model.set_meta(&"_preview_ground_lift", lift)
	model.position += delta
	if model == _model: _base += delta


func floor_height(point: Vector3) -> float:
	var normal := _floor.global_basis.y
	var origin := _floor.global_position
	return origin.y - (normal.x * (point.x - origin.x) + normal.z * (point.z - origin.z)) / normal.y


func actor_offset(model: Node3D) -> Vector3:
	return model.position - _base if model == _model else Vector3.ZERO


func update_stage(model: Node3D, skeleton: Skeleton3D, horizontal_motion: Vector3) -> void:
	if _model != model:
		clear()
		_model = model
		if is_instance_valid(_model): _base = _model.position
	if not is_instance_valid(model) or not is_instance_valid(skeleton): return
	var correction := -horizontal_motion if active and pinned else Vector3.ZERO
	var floor_on := active and align_feet
	var solve := floor_on and (not is_zero_approx(pitch) or not is_zero_approx(roll))
	var under_body := model.get_parent_node_3d().to_global(_base) + horizontal_motion + correction
	if floor_on:
		correction.y = floor_height(under_body) - global_position.y
	model.position = _base + correction
	if solve and not is_instance_valid(_targets): _install(skeleton)
	if is_instance_valid(_targets):
		_targets.active = solve
		for solver in _solvers: solver.active = solve
		_targets.height_at_body = floor_height(under_body)


func clear() -> void:
	if is_instance_valid(_model): _model.position = _base
	if is_instance_valid(_targets):
		_targets.active = false
		_targets.queue_free()
	for solver in _solvers:
		if is_instance_valid(solver):
			solver.active = false
			solver.queue_free()
	_solvers.clear()
	_targets = null
	_model = null


func _install(skeleton: Skeleton3D) -> void:
	var rig := Profile.describe_rig(skeleton)
	var mapping: Dictionary = rig.roles
	for role in ["leftUpperLeg", "leftLowerLeg", "leftFoot", "rightUpperLeg", "rightLowerLeg", "rightFoot"]:
		if not mapping.has(role): return
	_targets = FootTargets.new()
	_targets.surface = self
	_targets.model = _model
	skeleton.add_child(_targets)
	for side in ["left", "right"]:
		var target := Marker3D.new()
		var pole := Marker3D.new()
		_targets.add_child(target)
		_targets.add_child(pole)
		_targets.targets.append(target)
		_targets.poles.append(pole)
		_targets.feet.append(skeleton.find_bone(mapping[side + "Foot"]))
		_targets.knees.append(skeleton.find_bone(mapping[side + "LowerLeg"]))
		_targets.thighs.append(skeleton.find_bone(mapping[side + "UpperLeg"]))
		var solver := TwoBoneIK3D.new()
		solver.setting_count = 1
		skeleton.add_child(solver)
		solver.set_root_bone_name(0, mapping[side + "UpperLeg"])
		solver.set_middle_bone_name(0, mapping[side + "LowerLeg"])
		solver.set_end_bone_name(0, mapping[side + "Foot"])
		solver.set_extend_end_bone(0, false)
		solver.set_target_node(0, solver.get_path_to(target))
		solver.set_pole_node(0, solver.get_path_to(pole))
		_solvers.append(solver)

