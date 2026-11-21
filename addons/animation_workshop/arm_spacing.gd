@tool
extends RefCounted
## Bake an outfit adjustment relative to the arm's parent.
const Profile = preload("profile.gd")


static func offset(skeleton: Skeleton3D, bone: int, angle: float) -> Quaternion:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rest := skeleton.get_bone_global_rest(parent) if parent >= 0 else Transform3D.IDENTITY
	var chest := skeleton.find_bone(Profile.ROLES.chest)
	var center := skeleton.get_bone_global_rest(chest).origin if chest >= 0 else Vector3.ZERO
	var outwards := (skeleton.get_bone_global_rest(bone).origin - center).slide(Vector3.UP).normalized()
	var axis := parent_rest.basis.orthonormalized().inverse() * Vector3.DOWN.cross(outwards)
	return Quaternion(axis.normalized(), deg_to_rad(angle)) if axis.length_squared() > 0.00001 else Quaternion.IDENTITY


static func bake(source: Animation, skeleton: Skeleton3D, path: NodePath, angle: float) -> Animation:
	var result := source.duplicate() as Animation
	for role in ["leftUpperArm", "rightUpperArm"]:
		var name: StringName = Profile.ROLES[role]
		var bone := skeleton.find_bone(name)
		if bone < 0: return null
		var target := NodePath("%s:%s" % [path, name])
		var track := result.find_track(target, Animation.TYPE_ROTATION_3D)
		if track < 0 or not result.track_is_enabled(track) or result.track_is_compressed(track):
			return null
		var delta := offset(skeleton, bone, angle)
		for key in result.track_get_key_count(track):
			var value: Quaternion = result.track_get_key_value(track, key)
			result.track_set_key_value(track, key, (delta * value).normalized())
	return result

