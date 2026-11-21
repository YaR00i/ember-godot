extends RefCounted
## Apply the approved clip in place. The actor and the existing foot targets own
## travel and contact; these samples only change the pelvis and lower-body pose.

const CLIP_LIBRARY := "res://content/animation_workshop/mixamo/mixamo_action_adventure_pack.res"
const CLIP_ID := &"run_to_stop"
const REFLECT := Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3.BACK)
const LIMBS := ["UpperLeg", "LowerLeg", "Foot", "ToeBase"]
# Start/end in seconds in the 0.9 s authored clip, followed by pose weight.
const WINDOWS := {
	"walk": Vector3(0.38, 0.81, 0.38),
	"jog": Vector3(0.14, 0.83, 0.72),
	"run": Vector3(0.05, 0.84, 0.88),
}

var source: Animation
var hips := -1
var pelvis_position_track := -1
var _left: Array[Dictionary] = []
var _right: Array[Dictionary] = []
var _pelvis_reference := Vector3.ZERO
var _entry_phase := -1.0


func prepare(skeleton: Skeleton3D, animation_root: Node, override: Animation = null, entry_phase := 0.0) -> bool:
	if override != null:
		source = override
		_entry_phase = clampf(entry_phase, 0.0, 0.85)
	else:
		var library := load(CLIP_LIBRARY) as AnimationLibrary if ResourceLoader.exists(CLIP_LIBRARY) else null
		if library == null or not library.has_animation(CLIP_ID): return false
		source = library.get_animation(CLIP_ID)
	var prefix := str(animation_root.get_path_to(skeleton)) + ":"
	var hips_path := NodePath(prefix + "J_Bip_C_Hips")
	hips = skeleton.find_bone(&"J_Bip_C_Hips")
	pelvis_position_track = source.find_track(hips_path, Animation.TYPE_POSITION_3D)
	if hips < 0 or pelvis_position_track < 0: return false
	for suffix: String in LIMBS:
		var left := _limb(skeleton, prefix, "J_Bip_L_" + suffix)
		var right := _limb(skeleton, prefix, "J_Bip_R_" + suffix)
		if left.is_empty() or right.is_empty(): return false
		_left.append(left)
		_right.append(right)
	var end := source.length * 0.94 if _entry_phase >= 0.0 else 0.84
	_pelvis_reference = source.position_track_interpolate(pelvis_position_track, end)
	return true


func apply_pose(skeleton: Skeleton3D, gait: String, phase: float, support: int, weight: float) -> void:
	var window: Vector3 = WINDOWS[gait]
	var t := lerpf(window.x, window.y, phase)
	if _entry_phase >= 0.0:
		t = lerpf(_entry_phase, 0.94, phase) * source.length
	var mirrored := support == 1
	var pelvis := skeleton.get_bone_pose_position(hips)
	var offset := source.position_track_interpolate(pelvis_position_track, t).y - _pelvis_reference.y
	pelvis.y += clampf(offset, -0.065, 0.045) * weight
	skeleton.set_bone_pose_position(hips, pelvis)
	# Pelvis rotation moves the whole torso. Keep the gameplay blend's rotation.
	for i in _left.size():
		_apply_limb(skeleton, _left[i], _right[i] if mirrored else _left[i], t, weight, mirrored)
		_apply_limb(skeleton, _right[i], _left[i] if mirrored else _right[i], t, weight, mirrored)


func _limb(skeleton: Skeleton3D, prefix: String, bone_name: String) -> Dictionary:
	var bone := skeleton.find_bone(bone_name)
	var track := source.find_track(NodePath(prefix + bone_name), Animation.TYPE_ROTATION_3D)
	if bone < 0 or track < 0: return {}
	return {"bone": bone, "track": track,
		"rest": skeleton.get_bone_rest(bone).basis.orthonormalized(),
		"rig": skeleton.get_bone_global_rest(bone).basis.orthonormalized()}


func _apply_limb(skeleton: Skeleton3D, target: Dictionary, from: Dictionary, t: float, weight: float, mirrored: bool) -> void:
	var pose := source.rotation_track_interpolate(from.track, t)
	if mirrored:
		var local_delta: Basis = from.rest.inverse() * Basis(pose)
		var mirror_into_target: Basis = target.rig.inverse() * REFLECT * from.rig
		pose = (target.rest * mirror_into_target * local_delta * mirror_into_target.inverse()).get_rotation_quaternion()
	var current := skeleton.get_bone_pose_rotation(target.bone)
	skeleton.set_bone_pose_rotation(target.bone, current.slerp(pose, weight))

