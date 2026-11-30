extends SceneTree

const Fit = preload("res://addons/animation_workshop/clip_adjustments.gd")


func _initialize() -> void:
	var source := Animation.new()
	var track := source.add_track(Animation.TYPE_POSITION_3D)
	source.track_set_path(track, ^"Skeleton:Hips")
	source.position_track_insert_key(track, 0.0, Vector3.ZERO)
	source.position_track_insert_key(track, 1.0, Vector3.UP)
	source.add_marker(&"grip", 0.35)
	source.set_marker_color(&"grip", Color.CORAL)
	source.set_meta(&"workshop_pose_waypoints", {"Hips":{"position":[0.35, 0.85]}})
	var options := {"start":20.0, "end":80.0, "tempo":150.0, "stride":100.0,
		"arms":0.0, "mirror":false, "in_place":false, "reverse":true}
	var result := Fit.build(source, null, ^"Skeleton", options)
	var reversed := result.get("clip") as Animation
	if reversed == null:
		printerr(result.error)
		quit(1)
		return
	if not is_equal_approx(reversed.length, 0.4) or not is_equal_approx(reversed.get_marker_time(&"release"), 0.3) or reversed.get_marker_color(&"release") != Color.CORAL:
		printerr("Reversed crop lost the handoff marker")
		quit(2)
		return
	for frame in 25:
		var t := frame / 60.0
		var original_time: float = result.start + t * result.tempo
		if not reversed.position_track_interpolate(track, t).is_equal_approx(source.position_track_interpolate(track, original_time)):
			printerr("Preview and saved movement differ at ", t)
			quit(3)
			return
	var points: Array = reversed.get_meta(&"workshop_pose_waypoints").Hips.position
	if points.size() != 1 or not is_equal_approx(points[0], 0.3) or not source.has_marker(&"grip"):
		printerr("Reversed author keys or original clip changed")
		quit(4)
		return
	print("Clip fit reverse with crop and tempo passed")
	quit()

