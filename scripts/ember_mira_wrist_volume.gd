@tool
extends SkeletonModifier3D
## The existing skin helpers distribute the wrist rotation across nine intervals.

var _wrists: Array[Dictionary] = []


static func use_on(rig: Skeleton3D) -> void:
	if rig == null:
		return
	var volume := rig.get_node_or_null("MiraWristVolume") as SkeletonModifier3D
	if volume == null:
		return
	var implementation := load("res://scripts/ember_mira_wrist_volume.gd") as Script
	if volume.get_script() != implementation:
		volume.set_script(implementation)


func _ready() -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	_wrists.clear()
	for side in ["L", "R"]:
		var hand := rig.find_bone("J_Bip_%s_Hand" % side)
		if hand < 0 or rig.get_bone_parent(hand) < 0:
			continue
		var helpers := PackedInt32Array()
		for step in range(1, 9):
			helpers.append(rig.find_bone("MiraWrist_%s_%d" % [side, step]))
		if not helpers.has(-1):
			_wrists.append({"hand": hand, "forearm": rig.get_bone_parent(hand), "helpers": helpers})
	_move_last.call_deferred()


func _move_last() -> void:
	if is_inside_tree():
		get_parent().move_child(self, -1)


func _process_modification_with_delta(_delta: float) -> void:
	var rig := get_skeleton()
	if rig == null:
		return
	for wrist in _wrists:
		var pose := rig.get_bone_global_pose(wrist.hand)
		var neutral := rig.get_bone_global_pose(wrist.forearm) * rig.get_bone_rest(wrist.hand)
		var start := neutral.basis.orthonormalized().get_rotation_quaternion()
		var end := pose.basis.orthonormalized().get_rotation_quaternion()
		var helpers: PackedInt32Array = wrist.helpers
		for index in helpers.size():
			# A helper follows the shortest arc for this pose, independently of the previous clip.
			var rotation := start.slerp(end, float(index + 1) / float(helpers.size() + 1))
			rig.set_bone_global_pose(helpers[index], Transform3D(Basis(rotation), pose.origin))
