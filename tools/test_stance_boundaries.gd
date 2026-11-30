extends SceneTree

const Stances = preload("res://addons/animation_workshop/stance_boundaries.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const SOURCE = "res://content/animation_workshop/hoshi.tres"


func matches(a: Animation, b: Animation, t: float, u: float) -> bool:
	var count := 0
	for track in a.get_track_count():
		var type := a.track_get_type(track)
		if type != Animation.TYPE_ROTATION_3D: continue
		var other := b.find_track(a.track_get_path(track), type)
		if other < 0: continue
		count += 1
		if not Stances.is_same_pose(a.rotation_track_interpolate(track,t), b.rotation_track_interpolate(other,u), type):
			return false
	return count > 0


func partial_overlay() -> bool:
	var rig := Skeleton3D.new()
	var action := Animation.new()
	var base := Animation.new()
	var path := NodePath("Skeleton:Forearm")
	rig.add_bone("Forearm")
	var active := action.add_track(Animation.TYPE_ROTATION_3D)
	action.track_set_path(active,path)
	var bend := Quaternion(Vector3.RIGHT,0.8)
	action.track_insert_key(active,0,Quaternion.IDENTITY)
	action.track_insert_key(active,0.5,bend)
	action.track_insert_key(active,1,Quaternion.IDENTITY)
	var position := action.add_track(Animation.TYPE_POSITION_3D)
	action.track_set_path(position,path)
	action.track_insert_key(position,0,Vector3.ONE)
	action.set_meta(Action.META,{"bones":PackedStringArray(["OtherArm"])})
	action.set_meta(&"workshop_pose_waypoints",{"Forearm":{"rotation":[0.5]}})
	var idle := Quaternion(Vector3.BACK,0.45)
	var reference := base.add_track(Animation.TYPE_ROTATION_3D)
	base.track_set_path(reference,path)
	base.track_insert_key(reference,0,idle)
	var preview := Stances.preview(action,base,rig)
	rig.free()
	var tr := preview.find_track(path,Animation.TYPE_ROTATION_3D)
	var ok := tr >= 0 and preview.find_track(path,Animation.TYPE_POSITION_3D) < 0
	for at: float in [0.,0.25,0.5,0.75,1.]:
		var live: Quaternion = Stances.waypoint_sample(action,active,at,Vector2(.5,.5),idle)
		ok = ok and live.angle_to(preview.rotation_track_interpolate(tr,at)) < .001
		if at == 0.5: ok = ok and live.angle_to(bend) < .001
		if at == 0.0 or at == 1.0: ok = ok and live.angle_to(idle) < .001
	return ok and action.find_track(path,Animation.TYPE_POSITION_3D) >= 0


func partial_position() -> bool:
	var clip := Animation.new()
	var tr := clip.add_track(Animation.TYPE_POSITION_3D)
	var neutral := Vector3(.02,.68,-.03)
	var base := Vector3(0,.78,0)
	clip.track_insert_key(tr, 0., neutral)
	clip.track_insert_key(tr, .6, neutral)
	clip.track_insert_key(tr, 1., neutral)
	for t: float in [0., .3, .6, .8, 1.]:
		if not base.is_equal_approx(Stances.waypoint_sample(clip,tr,t,Vector2(.58,.6),base)): return false
	var offset := Vector3(.01,-.025,0)
	clip.track_insert_key(tr,.6,neutral+offset)
	return (base+offset).is_equal_approx(Stances.waypoint_sample(clip,tr,.6,Vector2(.58,.6),base))


func _initialize() -> void:
	if not partial_position():
		printerr("Partial pelvis motion must preserve the actor base and authored displacement")
		quit(7)
		return
	if not partial_overlay():
		printerr("Partial clip overrides the base outside its authored channel")
		quit(6)
		return
	var library := load(SOURCE) as AnimationLibrary
	var held := library.get_animation(&"staff_held").duplicate() as Animation
	var idle := held.duplicate() as Animation
	for track in held.get_track_count():
		if held.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
		var delta := Quaternion(Vector3.RIGHT, 0.27)
		held.track_set_key_value(track, 0, delta * held.track_get_key_value(track, 0))
		idle.track_set_key_value(track, 0, delta.inverse() * idle.track_get_key_value(track, 0))
	for id in [&"staff_draw", &"staff_cast", &"staff_stow"]:
		var raw := library.get_animation(id)
		if Stances.held_slot(library, Action.settings(raw)) != &"staff_held":
			printerr("Missing held stance for ", id)
			quit(1)
			return
		var result := Stances.resolve(raw, held, idle)
		var begin := idle if id == &"staff_draw" else held
		var end := idle if id == &"staff_stow" else held
		if not matches(result, begin, 0, 0) or not matches(result, end, result.length, 0):
			printerr("Stance seam differs for ", id)
			quit(2)
			return
		for mark in raw.get_marker_names():
			var t := raw.get_marker_time(mark)
			if not matches(result, raw, t, t) or not is_equal_approx(result.get_marker_time(mark), t):
				printerr("Marker changed ", mark, " in ", id)
				quit(3)
				return
		if not matches(result, raw, raw.length * 0.5, raw.length * 0.5):
			printerr("Action interior changed for ", id)
			quit(4)
			return
		if Stances.resolve(result, held, idle) != result:
			printerr("Reopening applies a second correction to ", id)
			quit(5)
			return
		print(id, " both stance seams and authored interior passed")
	quit()

