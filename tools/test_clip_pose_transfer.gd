extends SceneTree
const Pose = preload("res://addons/animation_workshop/clip_pose.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
var errors: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok: errors.append(message)

func check_held_mask() -> void:
	var rig := Skeleton3D.new()
	for name in ["J_Bip_C_Hips","J_Bip_R_Shoulder","J_Bip_R_UpperArm","J_Bip_R_Hand","J_Bip_R_Index1"]:
		rig.add_bone(name)
		var bone := rig.get_bone_count() - 1
		if bone > 0: rig.set_bone_parent(bone, bone-1)
	var clip := Animation.new()
	var recorded := {}
	for idx in [0, 1, 2, 3, 4]:
		var bone := rig.get_bone_name(idx)
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("Skeleton3D:" + String(bone)))
		clip.rotation_track_insert_key(track, 0., Quaternion.IDENTITY)
		if idx != 2: recorded[bone] = ["rotation"]
	var slot := {"role":"stance","slot":"held","bones":PackedStringArray(["J_Bip_R_Index1"])}
	var expanded := preload("res://addons/animation_workshop/exchange.gd").held_arm_mask(clip,slot,rig,recorded)
	check(expanded.size()==3 and "J_Bip_R_Shoulder" in expanded and "J_Bip_R_Hand" in expanded, "Returned held stance includes explicitly posed arm bones")
	check(slot.bones.size()==1 and "J_Bip_C_Hips" not in expanded and "J_Bip_R_UpperArm" not in expanded, "Locomotion and untouched tracks stay outside the overlay")
	rig.free()

func run() -> void:
	check_held_mask()
	var library: AnimationLibrary = load("res://content/animation_workshop/hoshi.tres")
	var draw := library.get_animation(&"staff_draw")
	var held := library.get_animation(&"staff_held")
	var pose := Pose.capture(draw, draw.length)
	var stance := Pose.apply(held, pose, Pose.Placement.STANCE)
	check(stance != null and pose.get_track_count() > 3, "Sample a hand with its fingers")
	for i in pose.get_track_count():
		var track := stance.find_track(pose.track_get_path(i), Animation.TYPE_ROTATION_3D)
		var wanted: Quaternion = pose.track_get_key_value(i, 0)
		for t in [0., .15, stance.length]:
			check(wanted.angle_to(stance.rotation_track_interpolate(track,t)) < .002, "Held hand differs from draw")
	check(Action.settings(stance) == Action.settings(held), "Keep grip, mask and stance configuration")
	var sword := library.get_animation(&"sword_draw")
	var destination := library.get_animation(&"sword_held").duplicate() as Animation
	var stale_grip := Action.settings(destination).duplicate(true)
	stale_grip.regrip_keys = [[0., "main", .08, 0., 0., .6, 0., 0., 1.]]
	destination.set_meta(Action.META,stale_grip)
	var regrip := preload("res://addons/animation_workshop/regrip.gd")
	var last := regrip.sample(Action.settings(sword).get("regrip_keys", []), sword.length)
	var item_pose := Pose.capture(sword, sword.length)
	var result_stance := Pose.apply(destination,item_pose,Pose.Placement.STANCE)
	for t: float in [0., .5, destination.length]:
		var row := regrip.sample(Action.settings(result_stance).get("regrip_keys", []), t)
		check(not row.is_empty() and row.slice(1) == last.slice(1), "Keep final sword orientation and offset throughout held stance")
	var different_item := Pose.apply(held, item_pose, Pose.Placement.STANCE)
	if different_item != null:
		check(Action.settings(different_item) == Action.settings(held), "Keep unrelated weapon attachment")
	var empty := Animation.new()
	empty.set_meta(Action.META, Action.settings(draw).duplicate(true))
	var start := Pose.capture(draw, 0.)
	var new_clip := Pose.apply(empty, start, Pose.Placement.START)
	new_clip = Pose.apply(new_clip, pose, Pose.Placement.END)
	check(new_clip.get_track_count() == pose.get_track_count(), "Build a masked clip from two poses")
	for i in new_clip.get_track_count():
		check(new_clip.track_get_key_count(i) == 2, "Interpolate directly between two anchors")
		check(new_clip.rotation_track_interpolate(i,0.).angle_to(start.track_get_key_value(i,0))<.002, "Keep first anchor")
	var fixture := Animation.new()
	var path := pose.track_get_path(0)
	var track := fixture.add_track(Animation.TYPE_ROTATION_3D)
	fixture.track_set_path(track, path)
	for k in 61: fixture.track_insert_key(track,k/60.,Quaternion(Vector3.RIGHT,k*.01))
	fixture.add_marker(&"release", .5)
	fixture.set_meta(&"workshop_pose_waypoints", {String(path.get_subname(0)): {"rotation": [.1,.9]}})
	for placement in [Pose.Placement.START, Pose.Placement.END]:
		var result := Pose.apply(fixture, pose, placement)
		var at := 0. if placement == Pose.Placement.START else 1.
		var wanted: Quaternion = pose.track_get_key_value(0,0)
		check(result.rotation_track_interpolate(track,at).angle_to(wanted)<.002, "Match endpoint")
		for t in [.1,.5,.9]:
			check(result.rotation_track_interpolate(track,t).angle_to(fixture.rotation_track_interpolate(track,t))<.002, "Preserve nearby authored poses")
		check(result.has_marker(&"release") and result.get_marker_time(&"release")==.5, "Preserve gameplay marker")
		check(fixture.track_get_key_count(track)==61, "Source remains editable")
	for error in errors: push_error(error)
	if errors.is_empty(): print("PASS clip pose transfer")
	quit(0 if errors.is_empty() else 1)

func _initialize() -> void:
	run.call_deferred()
