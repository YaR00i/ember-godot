extends SceneTree
## The ordinary island with reversible material comparisons in a disposable profile.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const Mirror := preload("res://world_look/ember_nature_mirror.gd")
const VIEWS := {
	"meadow": [Vector3(174, 5.8, 102), Vector3(162, 3.4, 86), 47.0],
	"grass-near": [Vector3(170.5, 3.8, 95), Vector3(163, 2.85, 88), 44.0],
	"grass-high": [Vector3(174, 25, 100), Vector3(165, 2.8, 91), 47.0],
	"lake": [Vector3(89, 11.6, 82), Vector3(78, 8.82, 68), 49.0],
	"river": [Vector3(120, 6.0, 123), Vector3(124, 2.8, 134), 50.0],
	"coast": [Vector3(198, 12, 154), Vector3(192, 2, 176), 47.0],
	"mouth": [Vector3(196, 16, 173), Vector3(183, 0.75, 162), 48.0],
	"shore-low": [Vector3(188, 1.35, 175), Vector3(189.5, 0.2, 167), 51.0],
	"contact": [Vector3(82.5, 11.7, 81.5), Vector3(80, 8.6, 74), 42.0],
}

var _options: Dictionary
var _terrain: Terrain3D
var _water: Node
var _runoff: Node
var _mirror: Node
var _meadow: Terrain3DMeshAsset
var _original_scene: PackedScene
var _original_material: ShaderMaterial
var _new_tuft: PackedScene
var _cards: PackedScene
var _card_material: ShaderMaterial
var _guide: Camera3D
var _game_camera: Camera3D
var _view_index := -1
var _case := "baseline"
var _contact_start := Vector3.ZERO
var _contact_peak := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_args()
	var measuring := _options.has("out")
	if measuring:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = int(_options.get("fps", 0))
	root.size = Vector2i(2560, 1440)
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		printerr("NATURE_FAIL Forward+ required")
		quit(3)
		return
	if change_scene_to_file(ISLAND) != OK:
		quit(3)
		return
	await scene_changed
	var island := current_scene
	var map := island.get_node("Map")
	_terrain = map.get("authored_terrain3d")
	_water = island.get_node("ConnectedWater")
	for attempt in 420:
		_runoff = _water.get("runoff")
		if is_instance_valid(_runoff) and _runoff.initialized:
			break
		await process_frame
	if not is_instance_valid(_runoff) or not _runoff.initialized:
		printerr("NATURE_FAIL island water did not initialise")
		quit(3)
		return
	_meadow = _terrain.assets.get_mesh_asset(4)
	_original_scene = _meadow.scene_file
	_original_material = _meadow.material_override
	_game_camera = root.get_camera_3d()
	_guide = Camera3D.new()
	island.add_child(_guide)
	_mirror = Mirror.new()
	island.add_child(_mirror)
	var party: Array[Node] = [island.get("_player"), island.get("_party_followers")]
	_mirror.setup(_water, map.get_node("Props"), party)
	print("NATURE_READY ", _meadow.get_instance_count(), " meadow placements; source ", _runoff.source_level,
		"; sea ", _runoff.sea_level, "; bounds ", _runoff.bounds)
	if _options.has("check-switch"):
		_check_switch()
	elif measuring:
		await _measure()
	else:
		_select_case("final")
		root.window_input.connect(_input_for_review)
		print("Ctrl+F10 changes the look. Ctrl+F11 cycles review views and the game camera.")


func _check_switch() -> void:
	root.window_input.connect(_input_for_review)
	var count := _meadow.get_instance_count()
	_select_case("final")
	_review_key(KEY_F10)
	assert(_case == "baseline" and _meadow.scene_file == _original_scene)
	_review_key(KEY_F10)
	assert(_case == "final" and _meadow.scene_file == _cards and _meadow.get_instance_count() == count)
	assert(_meadow.cast_shadows == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for view in VIEWS:
		_review_key(KEY_F11)
		assert(root.get_camera_3d() == _guide)
	_review_key(KEY_F11)
	assert(root.get_camera_3d() == _game_camera)
	print("NATURE_SWITCH_PASS ", count, " placements, original look restored, camera round trip")
	quit()


func _review_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.ctrl_pressed = true
	root.window_input.emit(event)


func _parse_args() -> Dictionary:
	var parsed := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var fields := arg.substr(2).split("=", true, 1)
			parsed[fields[0]] = fields[1] if fields.size() > 1 else true
	return parsed


func _input_for_review(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.ctrl_pressed:
		return
	if current_scene == null or not is_instance_valid(_terrain) or not is_instance_valid(_mirror):
		return
	match event.physical_keycode:
		KEY_F10:
			_select_case("baseline" if _case == "final" else "final")
		KEY_F11:
			_view_index += 1
			if _view_index >= VIEWS.size():
				_view_index = -1
				_guide.clear_current()
				if is_instance_valid(_game_camera):
					_game_camera.make_current()
					_terrain.set_camera(_game_camera)
				_mirror.test_level = NAN
			else:
				_set_view(VIEWS.keys()[_view_index])
		_:
			return
	root.set_input_as_handled()


func _select_case(id: String) -> void:
	_case = id
	RenderingServer.global_shader_parameter_set(&"ember_nature_preview", id != "baseline")
	_mirror.enabled = id == "final"
	if id in ["cards", "final", "no-mirror"]:
		_prepare_cards()
		if _meadow.scene_file != _cards:
			_meadow.scene_file = _cards
			_meadow.material_override = _card_material
	else:
		if _new_tuft == null:
			_new_tuft = _make_tuft()
		var scene := _original_scene if id in ["baseline", "shader-only"] else _new_tuft
		if _meadow.scene_file != scene:
			_meadow.scene_file = scene
		if _meadow.material_override != _original_material:
			_meadow.material_override = _original_material
	print("NATURE_CASE ", id, " meadow=", _meadow.get_instance_count(), " mirror=", _mirror.enabled)


func _set_view(view: String, pan := 0.0) -> void:
	var pose: Array = VIEWS[view]
	_guide.position = pose[0] + Vector3(pan * 1.15, pan * 0.31, pan * 0.67)
	_guide.look_at(pose[1] + Vector3(pan * 0.37, 0.0, pan * 0.48))
	_guide.fov = pose[2]
	if not _guide.current:
		_guide.make_current()
		_terrain.set_camera(_guide)
	match view:
		"lake", "contact":
			_mirror.test_level = _runoff.source_level
		"coast", "mouth", "shore-low":
			_mirror.test_level = _runoff.sea_level
		_:
			_mirror.test_level = NAN


func _measure() -> void:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var view := str(_options.get("view", "meadow"))
	if _options.has("views"):
		for selected_view in str(_options["views"]).split(",", false):
			var destination := folder.path_join(selected_view)
			DirAccess.make_dir_recursive_absolute(destination)
			await _measure_view(destination, selected_view)
	else:
		await _measure_view(folder, view)
	quit()


func _measure_view(folder: String, view: String) -> void:
	_set_view(view)
	if view == "contact":
		_contact_start = _find_shallows()
		if not _contact_start.is_finite():
			printerr("NATURE_FAIL no accessible contact staging point")
			return
	if _options.has("sample"):
		await create_timer(2.0).timeout
		var samples := PackedStringArray()
		for x in range(56, 205, 4):
			for z in range(49, 184, 4):
				var y: float = _runoff.surface_at(Vector3(x, 0.0, z))
				if is_finite(y): samples.append("%d,%.3f,%d" % [x, y, z])
		var result := FileAccess.open(folder.path_join("water-points.csv"), FileAccess.WRITE)
		result.store_string("x,y,z\n" + "\n".join(samples))
	var variants := str(_options.get("cases", "baseline,mesh,cards,final")).split(",", false)
	if view in ["lake", "river", "coast", "mouth", "shore-low"] and Engine.max_fps == 0 \
			and not _options.has("clip") and "final" in variants:
		variants.insert(variants.find("final"), "no-mirror")
	var seen := {}
	for id in variants:
		_select_case(id)
		var count := int(seen.get(id, 0)) + 1
		seen[id] = count
		var label := id if count == 1 else "%s-%d" % [id, count]
		await create_timer(float(_options.get("warmup", 2.0))).timeout
		await _record_frames(folder, label)
		if _options.has("shots"):
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image.get_size() != Vector2i(2560, 1440):
				printerr("NATURE_FAIL capture resolution ", image.get_size())
				quit(4)
				return
			image.save_png(folder.path_join(label + ".png"))
			if _options.has("mirror-shot") and id == "final" and _mirror.frames_rendered > 0:
				_mirror.get_node("NatureReflection").get_texture().get_image().save_png(folder.path_join("mirror.png"))
		if _options.has("clip"):
			await _record_clip(folder.path_join(label), view)
	if _options.has("matched-stills"):
		await _record_matched_water(folder)
	_set_view(view)
	print("NATURE_DONE ", view, " mirror_updates=", _mirror.frames_rendered)


func _record_matched_water(folder: String) -> void:
	var was_running := _runoff.is_processing()
	_runoff.set_process(false)
	RenderingServer.global_shader_parameter_set(&"ember_nature_wind_clock", Vector2(3.2, 12.0))
	for id in ["baseline", "final"]:
		_select_case(id)
		await create_timer(0.65).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join("matched-" + id + ".png"))
	RenderingServer.global_shader_parameter_set(&"ember_nature_wind_clock", Vector2(3.2, -1.0))
	_runoff.set_process(was_running)


func _record_frames(folder: String, id: String) -> void:
	var view := root.get_viewport_rid()
	var mirror_rid: RID = _mirror.get_node("NatureReflection").get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	RenderingServer.viewport_set_measure_render_time(mirror_rid, true)
	var screen := DisplayServer.window_get_current_screen()
	print("NATURE_WINDOW ", id, " resolution=", root.size, " texture=", root.get_texture().get_size(),
		" render_scale=", root.scaling_3d_scale, " refresh=", DisplayServer.screen_get_refresh_rate(screen),
		" cap=", Engine.max_fps, " start=", Time.get_unix_time_from_system())
	var samples: Array[PackedFloat64Array] = []
	var before := Time.get_ticks_usec()
	var deadline := before + int(float(_options.get("seconds", 5.0)) * 1000000.0)
	var last_updates: int = _mirror.frames_rendered
	while Time.get_ticks_usec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		var updates: int = _mirror.frames_rendered
		samples.append(PackedFloat64Array([now - before,
			RenderingServer.viewport_get_measured_render_time_gpu(view) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(view) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_gpu(mirror_rid) * 1000.0,
			updates - last_updates,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]))
		before = now
		last_updates = updates
	var file := FileAccess.open(folder.path_join(id + ".csv"), FileAccess.WRITE)
	file.store_line("wall_us,gpu_us,cpu_view_us,mirror_gpu_us,mirror_updates,draws,primitives")
	for values in samples:
		var row := PackedStringArray()
		for value in values:
			row.append("%.3f" % value)
		file.store_line(",".join(row))
	print("NATURE_END ", id, " samples=", samples.size(), " end=", Time.get_unix_time_from_system())


func _record_clip(folder: String, view: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var saved_cap := Engine.max_fps
	Engine.max_fps = 60
	var player := current_scene.get("_player") as CharacterBody3D
	if view == "contact":
		player.global_position = _contact_start
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		_contact_peak = 0.0
		await create_timer(0.35).timeout
		Input.action_press("move_north")
	for frame in int(_options.get("frames", 48)):
		var phase := float(frame) / 24.0
		if view == "contact":
			_guide.position = player.global_position + Vector3(2.6, 2.85, 4.65)
			_guide.look_at(player.global_position + Vector3(0, 0.6, -0.75))
			var contact: Vector3 = _runoff.get("_contact")
			_contact_peak = maxf(_contact_peak, contact.z)
		else:
			_set_view(view, phase - 1.0)
		RenderingServer.global_shader_parameter_set(&"ember_nature_wind_clock", Vector2(3.2, phase + 12.0))
		await create_timer(1.0 / 24.0).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		image.save_png(folder.path_join("%04d.png" % frame))
	if view == "contact":
		Input.action_release("move_north")
		print("NATURE_CONTACT ", _case, " moved=", player.global_position.distance_to(_contact_start),
			" peak_impulse=", _contact_peak)
	RenderingServer.global_shader_parameter_set(&"ember_nature_wind_clock", Vector2(3.2, -1.0))
	Engine.max_fps = saved_cap
	_set_view(view)


func _find_shallows() -> Vector3:
	var best := Vector3.INF
	var score := INF
	for x in range(72, 88):
		for z in range(72, 83):
			var position := Vector3(float(x), 0.0, float(z))
			var ground: float = _terrain.data.get_surface_height(position)
			var water: float = _runoff.surface_at(position)
			if not is_finite(ground) or not is_finite(water) or water - ground < 0.17 or water - ground > 0.74:
				continue
			var next_depth: Vector4 = _runoff.sample_at(Vector2(position.x, position.z - 1.0))
			if next_depth.x < 0.16 or next_depth.x > 0.95:
				continue
			var candidate := absf(water - ground - 0.46) + absf(position.x - 80.0) * 0.03
			if candidate < score:
				score = candidate
				best = Vector3(position.x, ground + 0.07, position.z)
	return best


func _prepare_cards() -> void:
	if _cards != null:
		return
	var source := _original_scene.instantiate() as MeshInstance3D
	var bounds := source.mesh.get_aabb()
	source.free()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_width := maxf(bounds.size.x, bounds.size.z) * 0.5
	for angle in [0.0, PI * 0.5]:
		var axis := Vector3(cos(angle), 0.0, sin(angle)) * half_width
		for point in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			surface.set_uv(point)
			surface.set_normal(Vector3.UP)
			surface.add_vertex(axis * (point.x * 2.0 - 1.0) + Vector3.UP * point.y * bounds.end.y)
	_cards = _mesh_scene(surface.commit())
	_card_material = _original_material.duplicate()
	var shader := Shader.new()
	var source_code := _original_material.shader.code
	shader.code = source_code.insert(source_code.find("\n") + 1, "#define EMBER_GRASS_CARD_COMPARISON\n")
	_card_material.shader = shader
	_card_material.set_shader_parameter("ember_grass_card", _card_mask())
	_card_material.set_shader_parameter("meadow_tuft_transition", Vector2.ZERO)
	_bind_card_ground_colors()


func _mesh_scene(geometry: Mesh) -> PackedScene:
	var mesh := MeshInstance3D.new()
	mesh.mesh = geometry
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scene := PackedScene.new()
	scene.pack(mesh)
	mesh.free()
	return scene


func _make_tuft() -> PackedScene:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 1110
	for blade in 9:
		var heading := TAU * float(blade) / 9.0 + random.randf_range(-0.45, 0.45)
		var direction := Vector3(cos(heading), 0.0, sin(heading))
		var origin := direction * random.randf_range(0.022, 0.101)
		var side := Vector3(-direction.z, 0.0, direction.x)
		var width := random.randf_range(0.015, 0.025)
		var height := random.randf_range(0.150, 0.245)
		var curl := direction * random.randf_range(0.028, 0.090)
		if blade > 0 and blade % 2 == 0:
			curl += side * 0.039
		_emit_blade(surface, origin, side * width, curl, height, false)
	for blade in 5:
		var heading := TAU * (float(blade) / 5.0 + 0.14)
		var direction := Vector3(cos(heading), 0.0, sin(heading))
		var side := Vector3(-direction.z, 0.0, direction.x)
		_emit_blade(surface, direction * 0.063, side * 0.031, direction * 0.10,
			random.randf_range(0.140, 0.220), true)
	surface.index()
	return _mesh_scene(surface.commit())


func _emit_blade(surface: SurfaceTool, origin: Vector3, width: Vector3, curl: Vector3,
		height: float, distant: bool) -> void:
	var triangle_uvs: Array[Vector2] = []
	if distant:
		triangle_uvs.assign([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
	else:
		triangle_uvs.assign([Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.34), Vector2(0, 0), Vector2(1, 0.34), Vector2(0, 0.34),
			Vector2(0, 0.34), Vector2(1, 0.34), Vector2(1, 0.70), Vector2(0, 0.34), Vector2(1, 0.70), Vector2(0, 0.70),
			Vector2(0, 0.70), Vector2(1, 0.70), Vector2(0.5, 1)])
	for uv in triangle_uvs:
		var envelope := smoothstep(-0.14, 0.27, uv.y) * (1.0 - pow(uv.y, 3.2))
		var grow := Vector3.UP * (height * uv.y) + curl * uv.y * uv.y
		surface.set_normal(Vector3.UP)
		surface.set_uv(uv)
		surface.set_uv2(Vector2(float(distant), 0.0))
		surface.add_vertex(origin + grow + width * (uv.x * 2.0 - 1.0) * envelope)


func _bind_card_ground_colors() -> void:
	var rid := _card_material.get_rid()
	RenderingServer.material_set_param(rid, &"_terrain_colors_bound", true)
	RenderingServer.material_set_param(rid, &"_terrain_colors", _terrain.data.get_color_maps_rid())
	RenderingServer.material_set_param(rid, &"_terrain_region_map", _terrain.data.get_region_map())
	RenderingServer.material_set_param(rid, &"_terrain_region_size", float(_terrain.region_size))
	RenderingServer.material_set_param(rid, &"_terrain_vertex_spacing", _terrain.vertex_spacing)


func _card_mask() -> ImageTexture:
	var mask := Image.create_empty(128, 128, false, Image.FORMAT_L8)
	const BLADES := [Vector4(0.23, 0.56, -0.15, 0.034), Vector4(0.31, 0.72, -0.12, 0.040),
		Vector4(0.41, 0.87, -0.16, 0.032), Vector4(0.48, 0.97, 0.064, 0.043),
		Vector4(0.53, 0.74, 0.18, 0.045), Vector4(0.61, 0.82, 0.16, 0.033),
		Vector4(0.70, 0.52, 0.16, 0.040), Vector4(0.36, 0.42, -0.05, 0.044)]
	for y in 128:
		for x in 128:
			var uv := Vector2(float(x) + 0.5, 127.5 - float(y)) / 128.0
			var coverage := 0.0
			for blade: Vector4 in BLADES:
				var t := minf(uv.y / blade.y, 1.0)
				var center := blade.x + blade.z * t * t
				var width := blade.w * (1.0 - t * t)
				var edge := maxf(absf(uv.x - center) - width, uv.y - blade.y)
				coverage = maxf(coverage, 1.0 - smoothstep(-0.006, 0.006, edge))
			mask.set_pixel(x, y, Color(coverage, coverage, coverage))
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)
