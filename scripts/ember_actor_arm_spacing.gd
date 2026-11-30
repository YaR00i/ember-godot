@tool
extends SkeletonModifier3D
## Apply outfit clearance to the free arms before authored action layers and hand IK.
const Spacing = preload("res://addons/animation_workshop/arm_spacing.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const NODE_NAME := &"ActorArmSpacing"

var _motion: AnimationPlayer
var _bones := PackedInt32Array()
var _offsets: Array[Quaternion] = []
var _protected := PackedByteArray()
var _clip: Animation


static func configure(rig: Skeleton3D, motion: AnimationPlayer, degrees: float) -> void:
	var modifier = rig.get_node_or_null(NodePath(NODE_NAME))
	if modifier == null:
		if is_zero_approx(degrees): return
		modifier = new()
		modifier.name = NODE_NAME
		rig.add_child(modifier)
		rig.move_child(modifier, 0)
	modifier.set_spacing(rig, motion, degrees)


func set_spacing(rig: Skeleton3D, motion: AnimationPlayer, degrees: float) -> void:
	_motion = motion
	_clip = null
	_bones.clear()
	_offsets.clear()
	for role in ["leftUpperArm", "rightUpperArm"]:
		var bone := rig.find_bone(Spacing.Profile.ROLES[role])
		if bone >= 0:
			_bones.append(bone)
			_offsets.append(Spacing.offset(rig, bone, degrees))
	_protected.resize(_bones.size())
	_protected.fill(0)
	active = not is_zero_approx(degrees) and not _bones.is_empty()


func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	if rig == null or not is_instance_valid(_motion): return
	var id := _motion.assigned_animation
	var clip := _motion.get_animation(id) if not id.is_empty() and _motion.has_animation(id) else null
	if clip != _clip:
		_clip = clip
		var data := Action.settings(clip)
		var mask: PackedStringArray = data.get("bones", PackedStringArray())
		for i in _bones.size():
			_protected[i] = int(rig.get_bone_name(_bones[i]) in mask or data.get("support_contact", "off") != "off")
	for i in _bones.size():
		if _protected[i] == 0:
			rig.set_bone_pose_rotation(_bones[i], (_offsets[i] * rig.get_bone_pose_rotation(_bones[i])).normalized())

