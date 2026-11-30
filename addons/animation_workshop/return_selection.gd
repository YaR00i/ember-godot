@tool
extends RefCounted
## Edit a copy of the destination. Every UI choice is one bone property.
const Pose = preload("clip_pose.gd")
const Action = preload("action.gd")
const POINTS := &"workshop_pose_waypoints"
const CURVES := &"workshop_pose_curves"
const ITEM := "@item"
const TIMING := "@timing"
const ITEM_FIELDS := ["grip","holster","regrip_keys","draw_keys","support_contact"]
const ITEM_MARKERS := [&"grip",&"release",&"support_on",&"support_off"]

static func channel(bone: String, kind: String) -> String:
	return bone + "/" + kind

static func key_for(clip: Animation, track: int) -> String:
	var path := clip.track_get_path(track)
	var type := clip.track_get_type(track)
	if path.get_subname_count() != 1 or type not in Pose.TYPES: return ""
	return channel(path.get_subname(0), Pose.KINDS[Pose.TYPES.find(type)])

static func different(a: Variant, b: Variant) -> bool:
	if a is Quaternion:
		return absf(a.normalized().dot(b.normalized())) < .9999995
	return a.distance_to(b) > .0001

static func curve_rows(clip: Animation) -> Dictionary:
	var result := {}
	var payload: Dictionary = clip.get_meta(CURVES,{})
	for row: Array in payload.get("curves",[]):
		var pair: Array = payload.get("channels",{}).get(row[0],[])
		if pair.size() != 2: continue
		var id := channel(pair[0],pair[1])
		if not result.has(id): result[id] = []
		result[id].append(row)
	return result

static func changes(sent: Animation, returned: Animation, rig: Skeleton3D, authored: Dictionary) -> Dictionary:
	var result := {}
	var mask: Variant = Action.settings(returned).get("bones",[])
	var sent_points: Dictionary = sent.get_meta(POINTS,{})
	var new_points: Dictionary = returned.get_meta(POINTS,{})
	var sent_curves := curve_rows(sent)
	var new_curves := curve_rows(returned)
	for tr in returned.get_track_count():
		var id := key_for(returned,tr)
		if id.is_empty() or not returned.track_get_key_count(tr): continue
		var path := returned.track_get_path(tr)
		var bone := String(path.get_subname(0))
		var type := returned.track_get_type(tr)
		var kind: String = Pose.KINDS[Pose.TYPES.find(type)]
		var old_points: Array = sent_points.get(bone,{}).get(kind,[])
		var points: Array = new_points.get(bone,{}).get(kind,[])
		if not mask.is_empty() and bone not in mask and kind not in authored.get(bone,[]) and old_points.is_empty(): continue
		var changed: bool = old_points != points or sent_curves.get(id,[]) != new_curves.get(id,[])
		var ref := sent.find_track(path,type)
		var index := rig.find_bone(bone)
		if index < 0: continue
		var rest := rig.get_bone_rest(index)
		var neutral: Variant = rest.origin if type == Animation.TYPE_POSITION_3D else (rest.basis.get_rotation_quaternion() if type == Animation.TYPE_ROTATION_3D else rest.basis.get_scale())
		if not changed:
			var times := {}
			for key in returned.track_get_key_count(tr): times[returned.track_get_key_time(tr,key)] = true
			if ref >= 0:
				for key in sent.track_get_key_count(ref): times[sent.track_get_key_time(ref,key)] = true
			for t: float in times:
				var before: Variant = Pose._sample(sent,ref,t) if ref >= 0 and sent.track_get_key_count(ref) else neutral
				if different(Pose._sample(returned,tr,t),before):
					changed = true
					break
		if changed: result[id] = true
	return result

static func marker_state(clip: Animation, item: bool) -> Dictionary:
	var result := {}
	for m in clip.get_marker_names():
		if (m in ITEM_MARKERS) == item: result[m] = clip.get_marker_time(m)
	return result

static func merge(original: Animation, incoming: Animation, selected: Dictionary) -> Animation:
	var clip := original.duplicate(true) as Animation
	var points: Dictionary = clip.get_meta(POINTS,{}).duplicate(true)
	var from_points: Dictionary = incoming.get_meta(POINTS,{})
	var data := Action.settings(clip).duplicate(true)
	var from_data := Action.settings(incoming)
	for tr in incoming.get_track_count():
		var id := key_for(incoming,tr)
		if not selected.get(id,false): continue
		var path := incoming.track_get_path(tr)
		var type := incoming.track_get_type(tr)
		var dest := clip.find_track(path,type)
		if dest >= 0: clip.remove_track(dest)
		incoming.copy_track(tr,clip)
		var bone := String(path.get_subname(0))
		var kind: String = Pose.KINDS[Pose.TYPES.find(type)]
		if points.has(bone):
			points[bone].erase(kind)
			if points[bone].is_empty(): points.erase(bone)
		if from_points.get(bone,{}).has(kind):
			if not points.has(bone): points[bone] = {}
			points[bone][kind] = from_points[bone][kind].duplicate()
		if bone in from_data.get("bones",[]) and data.has("bones") and bone not in data.bones: data.bones.append(bone)
	if not points.is_empty() or original.has_meta(POINTS): clip.set_meta(POINTS,points)
	var curves := {"channels":{}, "curves":[]}
	for source: Animation in [original,incoming]:
		var payload: Dictionary = source.get_meta(CURVES,{})
		var paths := {}
		for path in payload.get("channels",{}):
			var pair: Array = payload.channels[path]
			if selected.get(channel(pair[0],pair[1]),false) != (source == incoming): continue
			curves.channels[path] = pair.duplicate()
			paths[path] = true
		for row: Array in payload.get("curves",[]):
			if paths.has(row[0]): curves.curves.append(row.duplicate(true))
	if not curves.curves.is_empty(): clip.set_meta(CURVES,curves)
	elif clip.has_meta(CURVES): clip.remove_meta(CURVES)
	if selected.get(ITEM,false):
		for field in ITEM_FIELDS:
			if from_data.has(field): data[field] = from_data[field]
			else: data.erase(field)
	if not data.is_empty(): clip.set_meta(Action.META,data)
	if selected.get(TIMING,false): clip.length = incoming.length
	for m in original.get_marker_names():
		if selected.get(ITEM if m in ITEM_MARKERS else TIMING,false): clip.remove_marker(m)
	for m in incoming.get_marker_names():
		if selected.get(ITEM if m in ITEM_MARKERS else TIMING,false):
			clip.add_marker(m,incoming.get_marker_time(m))
			clip.set_marker_color(m,incoming.get_marker_color(m))
	return clip
