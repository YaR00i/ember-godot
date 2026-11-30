@tool
extends SkeletonModifier3D
## Matches the Blender local XYZ limit on the shared humanoid rest skeleton.
const LIMITS = preload("res://addons/animation_workshop/humanoid_limits.json")
var shoulders := PackedInt32Array()
var rest_rotations: Array[Quaternion] = []

static func install(rig: Skeleton3D) -> void:
	if rig == null or rig.has_node("HumanoidClavicles"): return
	var left := rig.find_bone("J_Bip_L_Shoulder")
	var right := rig.find_bone("J_Bip_R_Shoulder")
	if left < 0 or right < 0: return
	var rule := new()
	rule.name = "HumanoidClavicles"
	rule.shoulders = PackedInt32Array([left, right])
	for bone in rule.shoulders:
		rule.rest_rotations.append(rig.get_bone_rest(bone).basis.get_rotation_quaternion())
	rig.add_child(rule)
	rig.move_child(rule, 0)
	preload("humanoid_arm_skin.gd").install(rig)

func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	var limit := deg_to_rad(float(LIMITS.data.clavicle_drop_degrees))
	for side in shoulders.size():
		var bone := shoulders[side]
		var rest := rest_rotations[side]
		# Blender intrinsic XYZ composes Rz * Ry * Rx.
		var angles := Basis(rest.inverse() * rig.get_bone_pose_rotation(bone)).get_euler(EULER_ORDER_ZYX)
		var z := maxf(angles.z, -limit) if side == 0 else minf(angles.z, limit)
		if is_equal_approx(angles.z, z): continue
		angles.z = z
		rig.set_bone_pose_rotation(bone, (rest * Basis.from_euler(angles, EULER_ORDER_ZYX).get_rotation_quaternion()).normalized())
