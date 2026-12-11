extends "res://tools/ember_upstream_nature.gd"
## Jolt checks on the real island and runtime water material.

var _motion_frame := 0

func _record(_look: String) -> void:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var manifest := FileAccess.open(folder.path_join("flotation.csv"), FileAccess.WRITE)
	manifest.store_line("site,phase,prop,type,com_y,surface_y,relative_density,displaced,up,angular,sample_age")
	var passed := true
	for site: String in ["lake", "river"]:
		var moving := site == "river"
		var target := Vector2(153.0, 149.0) if moving else Vector2(79, 74)
		var point := _wet_test_point(target, moving)
		if not point.is_finite():
			printerr("NATURE_FLOAT_FAIL no suitable sample for ", site)
			passed = false
			continue
		var water: Vector4 = _runoff.sample_flotation(point)
		var center := Vector3(point.x, water.x, point.y)
		var heading := Vector3(water.y, 0, water.z).normalized() if moving else Vector3.RIGHT
		if heading.is_zero_approx(): heading = Vector3.RIGHT
		_spawn_float("log", load(FLOAT_LOG), center - heading * 0.9 + Vector3.UP * 0.18, 1.36, false)
		_spawn_float("barrel", load(FLOAT_BARREL), center + heading * 0.55 + Vector3.UP * 0.18, 0.95, true)
		var log_body := _floating_props[0]
		var spawn_pos := log_body.global_position
		var barrel := _floating_props[1]
		log_body.rotation.z = deg_to_rad(20.0)
		barrel.rotation.z = deg_to_rad(32.0)
		var hits := [0]
		log_body.contact_monitor = true
		log_body.max_contacts_reported = 8
		log_body.body_entered.connect(func(body: Node):
			if body == barrel: hits[0] += 1)
		_float_view(center, heading)
		await create_timer(2.0).timeout
		var rest := _check_floats(manifest, site, "rest", true)
		var origin := log_body.global_position
		var drift := (origin - spawn_pos).dot(heading)
		var barrel_origin := barrel.global_position
		log_body.apply_central_impulse(heading * log_body.mass * (0.82 if moving else 1.7))
		barrel.apply_central_impulse(heading * barrel.mass * (-0.35 if moving else -1.2))
		barrel.apply_torque_impulse(Vector3.RIGHT * barrel.mass * 0.025)
		await _record_float_motion(folder, 0.55)
		await _debug_snapshot(folder, site + "-impact")
		await _record_float_motion(folder, 1.7)
		var recovered := _check_floats(manifest, site, "after-impact", true)
		var travel := origin.distance_to(log_body.global_position)
		var downstream := (log_body.global_position - center).dot(heading)
		print("NATURE_FLOAT ", site, " rest=", rest, " recovered=", recovered, " collisions=", hits[0],
			" moved=", travel, " downstream=", downstream, " passive drift=", drift, " barrel travel=", barrel_origin.distance_to(barrel.global_position))
		passed = passed and rest and recovered and travel > 0.08 and (hits[0] > 0 if not moving else drift > 0.035)
		_float_view((log_body.global_position + barrel.global_position) * 0.5, heading)
		await _debug_snapshot(folder, site + "-recovered")
		for body in _floating_props: body.queue_free()
		_floating_props.clear()
		await process_frame
	manifest.close()
	print("NATURE_FLOAT_", "PASS" if passed else "FAIL")
	if not passed:
		quit(5)
		await process_frame


func _record_float_motion(folder: String, seconds: float) -> void:
	if not _options.has("float-video"):
		await create_timer(seconds).timeout
		return
	var videos := folder.path_join("frames")
	DirAccess.make_dir_recursive_absolute(videos)
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_jpg(videos.path_join("frame-%05d.jpg" % _motion_frame), 0.92)
		_motion_frame += 1


func _wet_test_point(center: Vector2, moving: bool) -> Vector2:
	var chosen := Vector2.INF
	var best := INF
	for z in range(-10, 11):
		for x in range(-10, 11):
			var point := center + Vector2(x, z) * 0.5
			var w: Vector4 = _runoff.sample_flotation(point)
			if not is_finite(w.x) or w.w < 0.32: continue
			var speed := Vector2(w.y, w.z).length()
			if (moving and speed < 0.065) or (not moving and speed > 0.13): continue
			var score := point.distance_squared_to(center) - (speed * 4.0 if moving else 0.0)
			if score >= best: continue
			best = score
			chosen = point
	return chosen


func _float_view(center: Vector3, heading: Vector3) -> void:
	var across := heading.cross(Vector3.UP)
	_guide.position = center + across * 4.2 + Vector3.UP * 2.4 - heading * 1.2
	_guide.look_at(center)
	_guide.fov = 52.0
	_guide.make_current()
	_terrain.set_camera(_guide)


func _check_floats(file: FileAccess, site: String, phase: String, require_upright: bool) -> bool:
	var passed := true
	for body in _floating_props:
		var p := body.global_position
		var water: Vector4 = _runoff.sample_flotation(Vector2(p.x, p.z))
		var upright := body.global_basis.y.dot(Vector3.UP)
		file.store_csv_line(PackedStringArray([site, phase, body.name, str(body.get_child(1).shape.get_class()),
			str(p.y), str(water.x), str(body.relative_density), str(body.submerged_fraction), str(upright),
			str(body.angular_velocity.length()), str(body.sample_age)]))
		passed = passed and is_finite(water.x) and body.submerged_fraction > 0.18 and body.submerged_fraction < 0.82
		passed = passed and absf(water.x - p.y) < body.hull.y * 0.50 and body.sample_age < 0.5
		if body.name == &"barrel" and require_upright: passed = passed and upright > 0.85
	return passed
