@tool
extends RefCounted

## Resolve stance contact poses on the actor's rig. The game library retains the authored tracks.
const Action = preload("action.gd")
const Pose = preload("clip_pose.gd")
const BLEND_SECONDS := 0.15


static func held_slot(library: AnimationLibrary, action: Dictionary) -> StringName:
	var item: String = action.get("weapon", "")
	if item.is_empty() or action.get("role") != "action": return &""
	var next := StringName(action.get("next_stance", ""))
	if not next.is_empty() and library.has_animation(next):
		var dest := Action.settings(library.get_animation(next))
		if dest.get("role") == "stance" and dest.get("weapon") == item: return next
	for id in library.get_animation_list():
		var data := Action.settings(library.get_animation(id))
		if data.get("weapon") == item and data.get("slot") == "held" and not data.get("authored_slot", false): return id
	return &""


static func resolve(source: Animation, held: Animation, idle: Animation, transitioning := false) -> Animation:
	var data := Action.settings(source)
	if data.get("role") != "action" or str(data.get("weapon", "")).is_empty(): return source
	var start := held
	var end := held
	match data.get("slot"):
		"equip": start = idle
		"unequip": end = idle
		"cast", "strike": pass
		_: return source
	var result := source
	var points: Dictionary = source.get_meta(&"workshop_pose_waypoints", {})
	for track in source.get_track_count():
		var path := source.track_get_path(track)
		var type := source.track_get_type(track)
		if type not in Pose.TYPES or path.get_subname_count() != 1 or not source.track_is_enabled(track) or not source.track_get_key_count(track): continue
		var bone := String(path.get_subname(0))
		if bone not in data.get("bones", []): continue
		var kind: String = Pose.KINDS[Pose.TYPES.find(type)]
		for beginning in [true, false]:
			if beginning and transitioning: continue
			var base := start if beginning else end
			if base == null: continue
			var other := base.find_track(path, type)
			if other < 0 or not base.track_is_enabled(other) or not base.track_get_key_count(other): continue
			var at := 0.0 if beginning else source.length
			var target: Variant = Pose._sample(base, other, 0.0)
			var original: Variant = Pose._sample(source, track, at)
			if is_same_pose(original, target, type): continue
			var span := minf(BLEND_SECONDS, source.length * 0.5)
			# A contact or an author waypoint inside the transition owns its exact frame.
			for marker in source.get_marker_names():
				span = minf(span, absf(source.get_marker_time(marker) - at))
			for t: float in points.get(bone, {}).get(kind, []):
				if not is_equal_approx(t, at): span = minf(span, absf(t-at))
			if span < 0.00001: continue
			if result == source: result = source.duplicate() as Animation
			_apply_edge(result, source, track, original, target, at, span if beginning else -span)
	return result


## A channel outside the action mask belongs to the base except where the author posed it.
## Preserve the sampled curve and replace its neutral endpoints with the current base.
static func waypoint_spans(clip: Animation) -> Dictionary:
	var spans := {}
	var mask: Variant = Action.settings(clip).get("bones", [])
	var points: Dictionary = clip.get_meta(&"workshop_pose_waypoints", {})
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		var type := clip.track_get_type(track)
		if path.get_subname_count() != 1 or type not in Pose.TYPES or not clip.track_is_enabled(track) or not clip.track_get_key_count(track): continue
		var bone := String(path.get_subname(0))
		if bone in mask: continue
		var times: Array = points.get(bone, {}).get(Pose.KINDS[Pose.TYPES.find(type)], [])
		if not times.is_empty():
			spans[track] = Vector2(times.min(), times.max())
	return spans


static func waypoint_sample(clip: Animation, track: int, at: float, span: Vector2, base: Variant) -> Variant:
	var value: Variant = Pose._sample(clip, track, at)
	if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
		# A partial action moves the actor's current pelvis by the displacement
		# authored in the clip. Its reference height belongs to the source rig.
		var opening: Vector3 = Pose._sample(clip, track, 0.)
		var ending: Vector3 = Pose._sample(clip, track, clip.length)
		var reference := opening
		if is_zero_approx(span.x) and span.y < clip.length:
			reference = ending
		elif at > span.y and span.y < clip.length:
			reference = opening.lerp(ending, smoothstep(span.y, clip.length, at))
		return Vector3(base) + Vector3(value) - reference
	if at >= span.x and at <= span.y: return value
	var before := at < span.x
	var edge := 0.0 if before else clip.length
	var weight := 1.0 - smoothstep(0, absf((span.x if before else span.y) - edge), absf(at - edge))
	var neutral: Variant = Pose._sample(clip, track, edge)
	if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
		var correction: Quaternion = base * neutral.inverse()
		return (Quaternion.IDENTITY.slerp(correction.normalized(), weight) * value).normalized()
	return value + (base - neutral) * weight


## AnimationPlayer needs an explicit base for the same partial action played by the modifier.
static func preview(source: Animation, idle: Animation, rig: Skeleton3D) -> Animation:
	var mask: Variant = Action.settings(source).get("bones", [])
	if mask.is_empty() or idle == null: return source
	var result := source.duplicate() as Animation
	var spans := waypoint_spans(source)
	for track in range(source.get_track_count()-1, -1, -1):
		var path := source.track_get_path(track)
		var type := source.track_get_type(track)
		if path.get_subname_count() != 1 or type not in Pose.TYPES: continue
		var bone := path.get_subname(0)
		if String(bone) in mask: continue
		if not spans.has(track):
			result.remove_track(track)
			continue
		var index := rig.find_bone(bone)
		if index < 0: continue
		var rest := rig.get_bone_rest(index)
		var base: Variant = rest.origin if type == Animation.TYPE_POSITION_3D else (rest.basis.get_scale() if type == Animation.TYPE_SCALE_3D else rest.basis.get_rotation_quaternion())
		var ref := idle.find_track(path,type)
		if ref >= 0 and idle.track_is_enabled(ref) and idle.track_get_key_count(ref): base = Pose._sample(idle,ref,0)
		var times := {}
		for key in source.track_get_key_count(track): times[source.track_get_key_time(track,key)] = true
		for frame in ceili(source.length * 60.0) + 1: times[minf(source.length,frame/60.0)] = true
		for at: float in times: result.track_insert_key(track,at,waypoint_sample(source,track,at,spans[track],base))
	for track in idle.get_track_count():
		var path := idle.track_get_path(track)
		var type := idle.track_get_type(track)
		if path.get_subname_count()!=1 or type not in Pose.TYPES or not idle.track_is_enabled(track) or not idle.track_get_key_count(track): continue
		if result.find_track(path,type) >= 0: continue
		var dst := result.add_track(type)
		result.track_set_path(dst,path)
		result.track_insert_key(dst,0,Pose._sample(idle,track,0))
	return result


## The Blender document can be resumed while both stance endpoints still match its export.
static func signature(clip: Animation) -> String:
	var data := Action.settings(clip)
	if data.get("role") != "action" or str(data.get("weapon","")).is_empty() or data.get("slot") not in ["equip","unequip","cast","strike"]: return ""
	var edges := {}
	for tr in clip.get_track_count():
		var type := clip.track_get_type(tr)
		var path := clip.track_get_path(tr)
		if type not in Pose.TYPES or path.get_subname_count() != 1 or not clip.track_is_enabled(tr) or not clip.track_get_key_count(tr): continue
		if String(path.get_subname(0)) not in data.get("bones", []): continue
		edges["%s/%s" % [path, type]] = [Pose._sample(clip,tr,0.0), Pose._sample(clip,tr,clip.length)]
	return JSON.stringify(edges).sha256_text()


static func is_same_pose(a: Variant, b: Variant, type: int) -> bool:
	if type == Animation.TYPE_ROTATION_3D:
		var left: Quaternion = a.normalized()
		var right: Quaternion = b.normalized()
		return left.is_equal_approx(right) or left.is_equal_approx(-right)
	return a.is_equal_approx(b)


static func _apply_edge(result: Animation, source: Animation, track: int, original: Variant, target: Variant, at: float, offset: float) -> void:
	# Sample sparse channels too. Inserting the guard isolates the authored motion beyond it.
	var times := {}
	var steps := maxi(1, ceili(absf(offset) * 60.0))
	for step in steps + 1:
		times[at + offset * step / steps] = true
	for key in source.track_get_key_count(track):
		var time := source.track_get_key_time(track, key)
		if absf(time-at) < absf(offset): times[time] = true
	var type := source.track_get_type(track)
	for time: float in times:
		var value: Variant = Pose._sample(source, track, time)
		var weight := 1.0 - smoothstep(0.0, absf(offset), absf(time-at))
		if type == Animation.TYPE_ROTATION_3D:
			var delta: Quaternion = target.normalized() * original.normalized().inverse()
			value = (Quaternion.IDENTITY.slerp(delta, weight) * value).normalized()
		else:
			value += (target - original) * weight
		result.track_insert_key(track, time, value)

