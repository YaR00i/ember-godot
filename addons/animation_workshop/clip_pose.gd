@tool
extends RefCounted
## Transfer shared skeletal channels and the held contact of a matching item.
const Action = preload("action.gd")
const Regrip = preload("regrip.gd")
const ITEM_POSE := &"workshop_copied_item_pose"
const TYPES := [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]
const KINDS := ["position", "rotation", "scale"]
enum Placement { STANCE, START, END }

static func _sample(clip: Animation, track: int, seconds: float) -> Variant:
	match clip.track_get_type(track):
		Animation.TYPE_POSITION_3D: return clip.position_track_interpolate(track, seconds)
		Animation.TYPE_ROTATION_3D: return clip.rotation_track_interpolate(track, seconds)
		_: return clip.scale_track_interpolate(track, seconds)

static func capture(clip: Animation, seconds: float) -> Animation:
	var pose := Animation.new()
	var data := Action.settings(clip)
	var mask: Variant = data.get("bones", [])
	var held: bool = data.get("slot", "") in ["held", "guard", "cast", "strike", "unequip"]
	for marker in clip.get_marker_names():
		if marker in [&"grip", &"release"] and clip.get_marker_time(marker) <= seconds:
			held = marker == &"grip"
	if held and not str(data.get("weapon", "")).is_empty():
		var sampled := Regrip.sample(data.get("regrip_keys", []), seconds).duplicate()
		if sampled.is_empty() or sampled[1] != "free":
			pose.set_meta(ITEM_POSE, {"weapon":data.weapon, "grip":data.get("grip","right"), "row":sampled})

	for i in clip.get_track_count():
		var type := clip.track_get_type(i)
		var path := clip.track_get_path(i)
		if type not in TYPES or path.get_subname_count() != 1 or not clip.track_is_enabled(i) or clip.track_get_key_count(i) == 0: continue
		if not mask.is_empty() and String(path.get_subname(0)) not in mask: continue
		var track := pose.add_track(type)
		pose.track_set_path(track, path)
		pose.track_insert_key(track, 0, _sample(clip, i, seconds))
	return pose

static func apply(original: Animation, pose: Animation, placement: Placement, grips: Dictionary = {}) -> Animation:
	var edited := original.duplicate() as Animation
	var changed := {}
	var mask: Variant = Action.settings(original).get("bones", [])
	var points: Dictionary = original.get_meta(&"workshop_pose_waypoints", {}).duplicate(true)
	var at := original.length if placement == Placement.END else 0.0
	for i in pose.get_track_count():
		var path := pose.track_get_path(i)
		var type := pose.track_get_type(i)
		var target := original.find_track(path, type)
		var bone := String(path.get_subname(0))
		if not mask.is_empty() and bone not in mask: continue
		var key_count := 0
		if target < 0:
			# A new masked action can be built from its first and last poses.
			if mask.is_empty(): continue
			target = edited.add_track(type)
			edited.track_set_path(target, path)
		else:
			if not original.track_is_enabled(target): continue
			key_count = original.track_get_key_count(target)
		var kind: String = KINDS[TYPES.find(type)]
		var value: Variant = pose.track_get_key_value(i, 0)
		var times: Array = points.get(bone, {}).get(kind, []).duplicate()
		if placement == Placement.STANCE:
			for k in range(edited.track_get_key_count(target)-1, -1, -1):
				edited.track_remove_key(target, k)
			edited.track_insert_key(target, 0, value)
			edited.track_insert_key(target, original.length, value)
			times = [0.0, original.length]
		elif key_count > 2:
			var span := minf(.15, original.length * .5)
			var nearest := INF
			for time: float in times:
				if not is_equal_approx(time, at): nearest = minf(nearest, absf(time-at))
			if is_finite(nearest): span = nearest
			var guard := at + span if placement == Placement.START else at - span
			var inner := 1 if placement == Placement.START else key_count - 2
			if absf(original.track_get_key_time(target, inner)-at) < span:
				edited.track_insert_key(target, guard, _sample(original, target, guard))
			for k in key_count:
				var t := original.track_get_key_time(target, k)
				if absf(t-at) >= span: continue
				var old: Variant = original.track_get_key_value(target,k)
				var weight := 1.0 - smoothstep(0.0,span,absf(t-at))
				var mixed: Variant = old.slerp(value,weight) if type == Animation.TYPE_ROTATION_3D else old.lerp(value,weight)
				edited.track_insert_key(target,t,mixed)
		if placement != Placement.STANCE:
			edited.track_insert_key(target, at, value)
			if not times.has(at): times.append(at)
			times.sort()
		if not points.has(bone): points[bone] = {}
		points[bone][kind] = times
		if not changed.has(bone): changed[bone] = []
		changed[bone].append(kind)
	var settings := Action.settings(original)
	var item: Dictionary = pose.get_meta(ITEM_POSE, {})
	var item_changed := false
	if placement == Placement.STANCE and settings.get("slot") == "held" and not item.is_empty() and item.weapon == settings.get("weapon"):
		var current_grip: String = settings.get("grip","right")
		if current_grip == item.grip or grips.has(item.grip):
			var updated := settings.duplicate(true)
			if current_grip != item.grip: updated.grip = item.grip
			var row: Array = item.row.duplicate()
			if not row.is_empty():
				row[0] = 0.
				updated.regrip_keys = [row]
			elif not updated.get("regrip_keys", []).is_empty():
				updated.regrip_keys = [[0., "base", 0., 0., 0., 0., 0., 0., 1.]]
			if updated != settings:
				item_changed = true
				edited.set_meta(Action.META, updated)
	if changed.is_empty() and not item_changed: return null
	edited.set_meta(&"workshop_pose_waypoints", points)
	if edited.has_meta(&"workshop_pose_curves"):
		var payload: Dictionary = edited.get_meta(&"workshop_pose_curves").duplicate(true)
		var channels: Dictionary = payload.get("channels", {})
		for path in channels.keys():
			var pair: Array = channels[path]
			if pair[1] in changed.get(pair[0], []): channels.erase(path)
		payload.curves = payload.get("curves", []).filter(func(entry): return channels.has(entry[0]))
		if payload.curves.is_empty(): edited.remove_meta(&"workshop_pose_curves")
		else: edited.set_meta(&"workshop_pose_curves", payload)
	return edited
