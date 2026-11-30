@tool
extends RefCounted

const Profile = preload("profile.gd")


static func remove_planar_drift(clip: Animation, sk: Skeleton3D, path: NodePath) -> bool:
	var tracks := _tracks(clip, sk, path)
	for track in tracks:
		_apply(clip, track, 0.0, clip.track_get_key_value(track, 0))
	return not tracks.is_empty()


static func scale_drift(clip: Animation, sk: Skeleton3D, path: NodePath, factor: float) -> void:
	for track in _tracks(clip, sk, path):
		_apply(clip, track, factor, clip.track_get_key_value(track, 0))


static func for_slot(clip: Animation, track: int, rest: Vector3) -> void:
	_apply(clip, track, 0.0, rest)


static func _tracks(clip: Animation, sk: Skeleton3D, path: NodePath) -> PackedInt32Array:
	var result := PackedInt32Array()
	for track in clip.get_track_count():
		var target := clip.track_get_path(track)
		if clip.track_get_type(track) != Animation.TYPE_POSITION_3D or not clip.track_is_enabled(track) or clip.track_is_compressed(track) or clip.track_get_key_count(track) == 0 or target.get_subname_count() != 1 or target.get_concatenated_names() != String(path):
			continue
		var bone := sk.find_bone(target.get_subname(0))
		if bone >= 0 and (sk.get_bone_parent(bone) < 0 or sk.get_bone_name(bone) == Profile.ROLES.hips):
			result.append(track)
	return result


static func _apply(clip: Animation, track: int, factor: float, reference: Vector3) -> void:
	var last := clip.track_get_key_count(track) - 1
	var first_pose: Vector3 = clip.track_get_key_value(track, 0)
	var last_pose: Vector3 = clip.track_get_key_value(track, last)
	var first_time := clip.track_get_key_time(track, 0)
	var span := maxf(0.0001, clip.track_get_key_time(track, last) - first_time)
	for key in last + 1:
		var phase := (clip.track_get_key_time(track, key) - first_time) / span
		var value: Vector3 = clip.track_get_key_value(track, key)
		var drift := first_pose.lerp(last_pose, phase)
		var wanted := reference + (last_pose - first_pose) * (phase * factor)
		value.x += wanted.x - drift.x
		value.z += wanted.z - drift.z
		clip.track_set_key_value(track, key, value)
