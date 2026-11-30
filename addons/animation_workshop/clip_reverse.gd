@tool
extends RefCounted

const Action = preload("action.gd")
const MARKERS := {&"grip": &"release", &"release": &"grip", &"support_on": &"support_off", &"support_off": &"support_on"}
const AUTHOR_FPS := 60.0 # Blender exchange timeline


static func apply(clip: Animation, original: Animation, start: float, end: float, tempo: float) -> String:
	var forward := clip.duplicate() as Animation
	for track in forward.get_track_count():
		var type := forward.track_get_type(track)
		if forward.track_get_key_count(track) == 0: continue
		if forward.track_is_compressed(track) or type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D, Animation.TYPE_BLEND_SHAPE, Animation.TYPE_BEZIER, Animation.TYPE_VALUE]:
			return "Обратный ход поддерживает клипы движения без событийных дорожек, аудио и вложенных клипов."
		if type == Animation.TYPE_VALUE and forward.value_track_get_update_mode(track) != Animation.UPDATE_CONTINUOUS:
			return "Для обратного хода нужны непрерывные дорожки значений."
		if forward.track_get_interpolation_type(track) == Animation.INTERPOLATION_NEAREST and forward.track_get_key_count(track) > 1:
			return "Обратный ход дорожек со ступенчатой интерполяцией пока недоступен."
		for key in range(forward.track_get_key_count(track) - 1, -1, -1):
			clip.track_remove_key(track, key)
		for key in range(forward.track_get_key_count(track) - 1, -1, -1):
			var time := clip.length - forward.track_get_key_time(track, key)
			if type == Animation.TYPE_BEZIER:
				var before := forward.bezier_track_get_key_out_handle(track, key)
				var after := forward.bezier_track_get_key_in_handle(track, key)
				clip.bezier_track_insert_key(track, time, forward.bezier_track_get_key_value(track, key),
					Vector2(-before.x, before.y), Vector2(-after.x, after.y))
			else:
				# The outgoing easing now belongs to the preceding forward segment.
				var previous := posmod(key - 1, forward.track_get_key_count(track))
				var easing := forward.track_get_key_transition(track, previous)
				if is_zero_approx(easing) and forward.track_get_key_count(track) > 1:
					return "Обратный ход дорожки со ступенчатым переходом пока недоступен."
				clip.track_insert_key(track, time, forward.track_get_key_value(track, key), 1.0 / easing if easing > 0.0 else easing)
	for marker in forward.get_marker_names():
		clip.remove_marker(marker)
	for marker in forward.get_marker_names():
		var opposite: StringName = MARKERS.get(marker, marker)
		clip.add_marker(opposite, clip.length - forward.get_marker_time(marker))
		clip.set_marker_color(opposite, forward.get_marker_color(marker))
	var action := Action.settings(clip).duplicate(true)
	if not action.is_empty():
		var fade: float = action.get("fade_in", 0.0)
		action.fade_in = action.get("fade_out", 0.0)
		action.fade_out = fade
		var contact_keys: Array = action.get("draw_keys", [])
		if not contact_keys.is_empty():
			var reversed_contacts := []
			for at in [end, start]:
				var offset := Action.contact_offset(contact_keys, at)
				reversed_contacts.append([(end - at) / tempo, offset.x, offset.y, offset.z])
			for key: Array in contact_keys:
				if key[0] > start and key[0] < end:
					reversed_contacts.append([(end - key[0]) / tempo, key[1], key[2], key[3]])
			reversed_contacts.sort_custom(func(a, b): return a[0] < b[0])
			action.draw_keys = reversed_contacts
		var weapon := str(action.get("weapon", ""))
		if not weapon.is_empty() and action.get("slot") in ["equip", "unequip"]:
			var stowing: bool = action.slot == "equip"
			if stowing: clip.set_meta(&"workshop_draw_stance", action.get("next_stance", ""))
			action.next_stance = "@base" if stowing else clip.get_meta(&"workshop_draw_stance", weapon + "_held")
			if not stowing and clip.has_meta(&"workshop_draw_stance"): clip.remove_meta(&"workshop_draw_stance")
			action.slot = "unequip" if stowing else "equip"
			var subject := str(action.get("title", weapon)).trim_prefix("Достать · ").trim_prefix("Убрать · ")
			action.title = ("Убрать · " if stowing else "Достать · ") + subject
		clip.set_meta(Action.META, action)
	_reverse_author_keys(clip, original, start, end, tempo)
	return ""


static func _reverse_author_keys(clip: Animation, original: Animation, start: float, end: float, tempo: float) -> void:
	if original.has_meta(&"workshop_pose_waypoints"):
		var points: Dictionary = original.get_meta(&"workshop_pose_waypoints").duplicate(true)
		for channels: Dictionary in points.values():
			for kind in channels:
				var times: Array = []
				for at: float in channels[kind]:
					if at >= start - 0.00001 and at <= end + 0.00001:
						times.append(clampf((end - at) / tempo, 0.0, clip.length))
				times.sort()
				channels[kind] = times
		clip.set_meta(&"workshop_pose_waypoints", points)
	if not original.has_meta(&"workshop_pose_curves"): return
	if not is_zero_approx(start) or not is_equal_approx(end, original.length):
		# A cut through a Bezier segment needs a new boundary handle. Blender imports the sampled motion.
		clip.remove_meta(&"workshop_pose_curves")
		return
	var payload: Dictionary = original.get_meta(&"workshop_pose_curves").duplicate(true)
	var last := end * AUTHOR_FPS
	for curve: Array in payload.curves:
		var keys: Array = curve[3]
		var reversed_keys := []
		for i in range(keys.size() - 1, -1, -1):
			var row: Array = keys[i]
			var segment: Array = keys[maxi(i - 1, 0)]
			var easing: String = segment[10]
			if easing == "EASE_IN": easing = "EASE_OUT"
			elif easing == "EASE_OUT": easing = "EASE_IN"
			reversed_keys.append([(last-row[0])/tempo, row[1], (last-row[4])/tempo, row[5],
				(last-row[2])/tempo, row[3], segment[6], row[8], row[7], row[9],
				easing, segment[11], segment[12], segment[13]])
		curve[3] = reversed_keys
	clip.set_meta(&"workshop_pose_curves", payload)
