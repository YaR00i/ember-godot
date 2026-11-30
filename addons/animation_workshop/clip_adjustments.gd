@tool
extends RefCounted

const Profile = preload("profile.gd")
const Action = preload("action.gd")
const ArmSpacing = preload("arm_spacing.gd")
const ClipReverse = preload("clip_reverse.gd")
const RootMotion = preload("clip_root_motion.gd")
const REFLECT := Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK)
const EPS := 0.00001


static func build(source: Animation, skeleton: Skeleton3D, path: NodePath, options: Dictionary) -> Dictionary:
	var start := source.length * float(options.start) / 100.0
	var end := source.length * float(options.end) / 100.0
	var tempo := float(options.tempo) / 100.0
	if end - start + EPS < minf(source.length, maxf(source.step, 1.0 / 120.0)) or tempo <= 0.0:
		return {"error": "Конец должен быть после начала минимум на один кадр."}
	var cropped := start > EPS or end < source.length - EPS
	var retimed := cropped or not is_equal_approx(tempo, 1.0)
	var result := source.duplicate() as Animation
	var arms := float(options.arms)
	if not is_zero_approx(arms):
		result = ArmSpacing.bake(source, skeleton, path, arms)
		if result == null: return {"error": "Для развода рук нужны дорожки поворота обоих плеч."}
	var reverse := bool(options.get("reverse", false))
	var action := Action.settings(source)
	if options.mirror and (not String(action.get("weapon", "")).is_empty() or String(action.get("next_stance", "")) not in ["", "@base"]):
		return {"error": "Зеркало требует отдельной настройки предмета или следующей стойки."}
	if retimed:
		var error := _retime(result, start, end, tempo, cropped)
		if not error.is_empty(): return {"error": error}
	if options.mirror:
		var error := _mirror(result, skeleton, path)
		if not error.is_empty(): return {"error": error}
	if not is_equal_approx(float(options.stride), 100.0):
		var error := _change_stride(result, skeleton, path, float(options.stride) / 100.0)
		if not error.is_empty(): return {"error": error}
	if options.in_place and not RootMotion.remove_planar_drift(result, skeleton, path):
		return {"error": "В клипе нет дорожки перемещения таза или корня."}
	if reverse:
		var error := ClipReverse.apply(result, source, start, end, tempo)
		if not error.is_empty(): return {"error": error}
	if not action.is_empty():
		var grip_keys: Array = action.get("regrip_keys",[])
		if not grip_keys.is_empty() and (retimed or reverse):
			var timed := Action.settings(result).duplicate(true)
			timed.regrip_keys = preload("regrip.gd").retime(grip_keys,start,end,tempo,reverse)
			result.set_meta(Action.META,timed)
		result = _update_action(result, tempo, options.mirror)
		var error := Action.validate(result, skeleton)
		if not error.is_empty(): return {"error": error}
	return {"clip": result, "start": end if reverse else start, "tempo": -tempo if reverse else tempo, "error": ""}


static func _update_action(clip: Animation, tempo: float, mirror: bool) -> Animation:
	var result := Action.upgrade(clip) if Action.settings(clip).get("version") == 1 and mirror else clip
	var data := Action.settings(result).duplicate()
	var enter := float(data.get("fade_in", 0.0)) / tempo
	var leave := float(data.get("fade_out", 0.0)) / tempo
	var fraction := minf(1.0, clip.length / maxf(EPS, enter + leave))
	data.fade_in = enter * fraction
	data.fade_out = leave * fraction
	if mirror:
		var bones := PackedStringArray()
		for bone in data.bones: bones.append(_mirrored_name(bone))
		data.bones = bones
		var hands := PackedStringArray()
		for hand in data.get("hands", []): hands.append(_mirrored_name(hand))
		data.hands = hands
		data.slot = _mirrored_name(data.slot)
	result.set_meta(Action.META, data)
	return result


static func _retime(clip: Animation, start: float, end: float, tempo: float, cropped: bool) -> String:
	# Sample crop edges from the unedited clip. Keep original keys and easing in the interior.
	var source := clip.duplicate() as Animation
	for track in source.get_track_count():
		var type := source.track_get_type(track)
		var count := source.track_get_key_count(track)
		if count == 0: continue
		if source.track_is_compressed(track) or type in [Animation.TYPE_AUDIO, Animation.TYPE_ANIMATION]:
			return "Обрезка и темп требуют редактируемых дорожек без вложенного аудио и анимаций."
		_wipe_track(clip, track)
		if type == Animation.TYPE_BEZIER and cropped:
			var samples := maxi(1, ceili((end - start) * 60.0))
			for i in samples + 1:
				var t := lerpf(start, end, float(i) / samples)
				clip.bezier_track_insert_key(track, (t - start) / tempo, source.bezier_track_interpolate(track, t))
			continue
		for key in count:
			var t := source.track_get_key_time(track, key)
			if cropped and (t < start - EPS or t > end + EPS): continue
			var new_time := clampf(t - start, 0.0, end - start) / tempo if cropped else t / tempo
			if type == Animation.TYPE_BEZIER:
				var before := source.bezier_track_get_key_in_handle(track, key)
				var after := source.bezier_track_get_key_out_handle(track, key)
				clip.bezier_track_insert_key(track, new_time, source.bezier_track_get_key_value(track, key),
					Vector2(before.x / tempo, before.y), Vector2(after.x / tempo, after.y))
			else:
				clip.track_insert_key(track, new_time, source.track_get_key_value(track, key), source.track_get_key_transition(track, key))
		if not cropped or type == Animation.TYPE_METHOD: continue
		var discrete := type == Animation.TYPE_VALUE and source.value_track_get_update_mode(track) == Animation.UPDATE_DISCRETE
		if source.track_find_key(track, start, Animation.FIND_MODE_EXACT) < 0:
			if discrete:
				var previous := source.track_find_key(track, start)
				if previous >= 0 and source.track_get_key_time(track, previous) <= start:
					clip.track_insert_key(track, 0.0, source.track_get_key_value(track, previous))
			else:
				clip.track_insert_key(track, 0.0, _sample_value(source, track, start))
		if not discrete and source.track_find_key(track, end, Animation.FIND_MODE_EXACT) < 0:
			clip.track_insert_key(track, (end - start) / tempo, _sample_value(source, track, end))
	for marker in source.get_marker_names():
		clip.remove_marker(marker)
		var time := source.get_marker_time(marker)
		if time >= start - EPS and time <= end + EPS:
			clip.add_marker(marker, clampf(time - start, 0.0, end - start) / tempo)
			clip.set_marker_color(marker, source.get_marker_color(marker))
	clip.length = (end - start) / tempo
	clip.step = source.step / tempo
	if cropped: clip.loop_mode = Animation.LOOP_NONE
	return ""


static func _sample_value(source: Animation, track: int, time: float) -> Variant:
	match source.track_get_type(track):
		Animation.TYPE_POSITION_3D: return source.position_track_interpolate(track, time)
		Animation.TYPE_ROTATION_3D: return source.rotation_track_interpolate(track, time)
		Animation.TYPE_SCALE_3D: return source.scale_track_interpolate(track, time)
		Animation.TYPE_BLEND_SHAPE: return source.blend_shape_track_interpolate(track, time)
		_: return source.value_track_interpolate(track, time)


static func _wipe_track(clip: Animation, track: int) -> void:
	for key in range(clip.track_get_key_count(track) - 1, -1, -1):
		clip.track_remove_key(track, key)


static func _mirrored_name(name: String) -> String:
	if "_L_" in name: return name.replace("_L_", "_R_")
	if "_R_" in name: return name.replace("_R_", "_L_")
	if name.begins_with("left_"): return "right_" + name.trim_prefix("left_")
	if name.begins_with("right_"): return "left_" + name.trim_prefix("right_")
	return name


static func _mirror(clip: Animation, skeleton: Skeleton3D, path: NodePath) -> String:
	for track in clip.get_track_count():
		if not clip.track_is_enabled(track) or clip.track_get_key_count(track) == 0: continue
		var target := clip.track_get_path(track)
		var type := clip.track_get_type(track)
		if clip.track_is_compressed(track) or target.get_subname_count() != 1 or target.get_concatenated_names() != String(path) or type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			return "Зеркало доступно для клипов со скелетными дорожками. Предметы и события требуют отдельной настройки."
		var source_name := String(target.get_subname(0))
		var opposite := _mirrored_name(source_name)
		var from := skeleton.find_bone(source_name)
		var to := skeleton.find_bone(opposite)
		if from < 0 or to < 0:
			return "Для зеркала нужна парная кость: " + opposite
		var from_local := skeleton.get_bone_rest(from)
		var to_local := skeleton.get_bone_rest(to)
		var from_global := skeleton.get_bone_global_rest(from)
		var to_global := skeleton.get_bone_global_rest(to)
		var reflection := to_global.basis.orthonormalized().inverse() * REFLECT * from_global.basis.orthonormalized()
		var from_parent := (from_global * from_local.affine_inverse()).basis
		var to_parent := (to_global * to_local.affine_inverse()).basis
		clip.track_set_path(track, NodePath("%s:%s" % [path, opposite]))
		for key in clip.track_get_key_count(track):
			match type:
				Animation.TYPE_ROTATION_3D:
					var rotation: Quaternion = clip.track_get_key_value(track, key)
					var delta := from_local.basis.orthonormalized().inverse() * Basis(rotation)
					var pose := to_local.basis.orthonormalized() * reflection * delta * reflection.inverse()
					clip.track_set_key_value(track, key, pose.get_rotation_quaternion())
				Animation.TYPE_POSITION_3D:
					var position: Vector3 = clip.track_get_key_value(track, key)
					var displacement := to_parent.inverse() * REFLECT * from_parent * (position - from_local.origin)
					clip.track_set_key_value(track, key, to_local.origin + displacement)
	var marks: Array[Dictionary] = []
	for marker in clip.get_marker_names():
		marks.append({"id": _mirrored_name(marker), "time": clip.get_marker_time(marker), "color": clip.get_marker_color(marker)})
		clip.remove_marker(marker)
	for mark in marks:
		clip.add_marker(mark.id, mark.time)
		clip.set_marker_color(mark.id, mark.color)
	return ""


static func _change_stride(clip: Animation, skeleton: Skeleton3D, path: NodePath, factor: float) -> String:
	var legs: Array[Dictionary] = []
	var leg_roles := ["UpperLeg", "LowerLeg", "Foot"]
	for side in ["left", "right"]:
		var bones := PackedInt32Array()
		var tracks := PackedInt32Array()
		for role in leg_roles:
			var name: StringName = Profile.ROLES[side + role]
			var bone := skeleton.find_bone(name)
			var track := clip.find_track(NodePath("%s:%s" % [path, name]), Animation.TYPE_ROTATION_3D)
			if bone < 0 or track < 0 or not clip.track_is_enabled(track) or clip.track_is_compressed(track):
				return "Длина шага требует дорожек бёдер, голеней и стоп."
			bones.append(bone)
			tracks.append(track)
		legs.append({"bones": bones, "tracks": tracks})
	if clip.length > 12.0:
		return "Для подгонки шага сначала выдели участок движения до 12 секунд."
	var source := clip.duplicate() as Animation
	var samples := maxi(1, ceili(clip.length * 60.0))
	var pose_tracks: Array[PackedInt32Array] = []
	for i in skeleton.get_bone_count():
		var key_path := NodePath("%s:%s" % [path, skeleton.get_bone_name(i)])
		pose_tracks.append(PackedInt32Array([
			source.find_track(key_path, Animation.TYPE_POSITION_3D),
			source.find_track(key_path, Animation.TYPE_ROTATION_3D),
			source.find_track(key_path, Animation.TYPE_SCALE_3D),
		]))
	var across: Vector3 = skeleton.get_bone_global_rest(legs[0].bones[0]).origin - skeleton.get_bone_global_rest(legs[1].bones[0]).origin
	var forward := across.cross(Vector3.UP).normalized()
	if forward.length_squared() < EPS: return "Не удалось определить направление шага по скелету."
	for leg in legs:
		for track: int in leg.tracks:
			_wipe_track(clip, track)
			clip.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
	for frame in samples + 1:
		var t := clip.length * float(frame) / samples
		var world := {}
		for leg in legs:
			for bone: int in leg.bones: _global_pose(source, skeleton, pose_tracks, bone, t, world)
			var rotations := _stride_rotations(skeleton, leg.bones, world, forward, factor)
			for part in 3:
				clip.rotation_track_insert_key(leg.tracks[part], t, rotations[part])
	RootMotion.scale_drift(clip, skeleton, path, factor)
	return ""


static func _global_pose(clip: Animation, sk: Skeleton3D, tracks: Array[PackedInt32Array], bone: int, time: float, cache: Dictionary) -> Transform3D:
	if bone < 0: return Transform3D.IDENTITY
	if cache.has(bone): return cache[bone]
	var rest := sk.get_bone_rest(bone)
	var available := tracks[bone]
	var pos := clip.position_track_interpolate(available[0], time) if _has_keys(clip, available[0]) else rest.origin
	var rot := clip.rotation_track_interpolate(available[1], time) if _has_keys(clip, available[1]) else rest.basis.get_rotation_quaternion()
	var scale := clip.scale_track_interpolate(available[2], time) if _has_keys(clip, available[2]) else rest.basis.get_scale()
	var parent := _global_pose(clip, sk, tracks, sk.get_bone_parent(bone), time, cache)
	var pose := parent * Transform3D(Basis(rot).scaled_local(scale), pos)
	cache[bone] = pose
	return pose


static func _has_keys(clip: Animation, track: int) -> bool:
	return track >= 0 and clip.track_is_enabled(track) and clip.track_get_key_count(track) > 0


static func _stride_rotations(sk: Skeleton3D, bones: PackedInt32Array, world: Dictionary, forward: Vector3, factor: float) -> Array[Quaternion]:
	var upper: Transform3D = world[bones[0]]
	var lower: Transform3D = world[bones[1]]
	var foot: Transform3D = world[bones[2]]
	var from_upper := lower.origin - upper.origin
	var from_lower := foot.origin - lower.origin
	var original := foot.origin - upper.origin
	var upper_length := from_upper.length()
	var lower_length := from_lower.length()
	var orthogonal := original.slide(forward)
	var max_reach := upper_length + lower_length
	var forward_limit := sqrt(maxf(0.0, max_reach * max_reach - orthogonal.length_squared()))
	var distance_along := clampf(original.dot(forward) * factor, -forward_limit, forward_limit)
	var target := orthogonal + forward * distance_along
	var axis := target.normalized()
	var distance := target.length()
	var parent: Transform3D = world.get(sk.get_bone_parent(bones[0]), Transform3D.IDENTITY)
	var parent_basis := parent.basis.orthonormalized()
	var upper_basis := upper.basis.orthonormalized()
	var lower_basis := lower.basis.orthonormalized()
	var foot_basis := foot.basis.orthonormalized()
	if distance > absf(upper_length - lower_length) + EPS and upper_length > EPS and lower_length > EPS:
		var bend := from_upper.slide(axis).normalized()
		if bend.length_squared() < EPS: bend = forward.slide(axis).normalized()
		var along := (upper_length * upper_length + distance * distance - lower_length * lower_length) / (2.0 * distance)
		var knee := axis * along + bend * sqrt(maxf(0.0, upper_length * upper_length - along * along))
		upper_basis = Basis(Quaternion(from_upper.normalized(), knee.normalized())) * upper_basis
		lower_basis = Basis(Quaternion(from_lower.normalized(), (target - knee).normalized())) * lower_basis
	return [(parent_basis.inverse() * upper_basis).get_rotation_quaternion(),
		(upper_basis.inverse() * lower_basis).get_rotation_quaternion(),
		(lower_basis.inverse() * foot_basis).get_rotation_quaternion()]
