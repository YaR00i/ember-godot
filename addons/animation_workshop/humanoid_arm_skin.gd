@tool
extends SkeletonModifier3D
## Reconstruct the axial twist distribution from the final animated limb pose.
var segments: Array[Vector3i] = []
var rest_axes: Array[Vector3] = []
var twist_samples: Array[Vector3i] = []
var shoulder_caps: Array[Vector2i] = []

static func install(rig: Skeleton3D) -> void:
	if rig.has_node("HumanoidArmSkin"):
		return
	var rule := new()
	for side in ["L", "R"]:
		for pair in [["UpperArm", "LowerArm"], ["LowerArm", "Hand"]]:
			var helper := rig.find_bone("EmberSkin_%s_%s" % [side, pair[0]])
			var tip := rig.find_bone("J_Bip_%s_%s" % [side, pair[1]])
			if helper < 0 or tip < 0:
				continue
			var parent := rig.get_bone_parent(helper)
			if parent < 0:
				continue
			var pivot := rig.get_bone_global_rest(helper).origin
			var axis := rig.get_bone_global_rest(tip).origin - pivot
			rule.rest_axes.append((rig.get_bone_global_rest(parent).basis.inverse() * axis).normalized())
			rule.segments.append(Vector3i(helper, tip, parent))
			var source := rig.find_bone("J_Bip_%s_%s" % [side, pair[0]])
			var base_name := rig.get_bone_name(helper)
			if source >= 0:
				for step in [1, 2]:
					var sample := rig.find_bone("%s_%d" % [base_name, step])
					if sample >= 0:
						rule.twist_samples.append(Vector3i(sample, source, step))
			var cap := rig.find_bone("%s_Cap" % base_name)
			if cap >= 0:
				rule.shoulder_caps.append(Vector2i(cap, helper))
	if rule.segments.is_empty():
		rule.free()
		return
	rule.name = "HumanoidArmSkin"
	rig.add_child(rule)
	# Equipment and IK modifiers can be installed after the appearance.
	rig.child_order_changed.connect(rule._place_after_ik, CONNECT_DEFERRED)

func _place_after_ik() -> void:
	var rig := get_parent()
	if rig and get_index() != rig.get_child_count() - 1:
		rig.move_child(self, -1)

func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	for i in segments.size():
		var entry := segments[i]
		var tip := rig.get_bone_global_pose(entry.y).origin
		var rest := rig.get_bone_rest(entry.x)
		var direction := rig.get_bone_global_pose(entry.z).affine_inverse() * tip - rest.origin
		if direction.length_squared() > 1e-10:
			var swing := Quaternion(rest_axes[i], direction.normalized())
			rig.set_bone_pose_rotation(entry.x, (swing * rest.basis.get_rotation_quaternion()).normalized())
	for pair in shoulder_caps:
		var rest := rig.get_bone_rest(pair.x).basis.get_rotation_quaternion()
		rig.set_bone_pose_rotation(pair.x, rest.slerp(rig.get_bone_pose_rotation(pair.y), 0.45))
	for entry in twist_samples:
		var parent := rig.get_bone_parent(entry.x)
		var parent_rotation := rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		var source_rotation := rig.get_bone_global_pose(entry.y).basis.orthonormalized().get_rotation_quaternion()
		var rest := rig.get_bone_rest(entry.x).basis.get_rotation_quaternion()
		rig.set_bone_pose_rotation(entry.x, rest.slerp(parent_rotation.inverse() * source_rotation, entry.z / 3.0))
