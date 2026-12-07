extends SceneTree
## Native acceptance gate for the ordinary island launch, with optional frame capture.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const UPSTREAM := preload("res://world_look/ember_upstream_water_look.gd")
const PREFIX := "nature_water/"
var frames := ""
var frame := 0
var failed := false
var camera: Camera3D
var terrain: Terrain3D
var water: Node
var runoff: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().begins_with("acceptance-"):
		printerr("Acceptance needs a dedicated APPDATA directory named acceptance-…")
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			frames = arg.trim_prefix("--frames=")
	if not frames.is_empty(): DirAccess.make_dir_recursive_absolute(frames)
	create_timer(180.0, true).timeout.connect(func():
		printerr("NATURE_ACCEPTANCE_TIMEOUT")
		quit(3))
	change_scene_to_file(ISLAND)
	await scene_changed
	water = current_scene.get_node("ConnectedWater")
	for i in 900:
		if water.runoff != null and water.runoff.uses_upstream_surface(): break
		await process_frame
	if not check(water.runoff != null and water.runoff.uses_upstream_surface(), "normal island uses GodotSSRWater"):
		quit(1)
		return
	runoff = water.runoff
	terrain = current_scene.get_node("Map/Terrain3D")
	camera = Camera3D.new()
	current_scene.add_child(camera)
	camera.fov = 52.0
	set_view(Vector3(200, 8.2, 159), Vector3(190, 0.1, 186))
	if OS.get_cmdline_user_args().has("--focus-contact"):
		water.nature_region_overrides = {"lakes": {"wave_height": 0.0, "wave_speed": 0.0, "ripple_strength": 0.0}}
		await motion_trial()
		quit(1 if failed else 0)
		return
	await key(KEY_ESCAPE)
	await click(control("JourneyMaps"))
	var button := control("ExploreWorldLook")
	if not check(button != null, "Esc → Карты · инструменты проверки → Вид мира"):
		quit(1)
		return
	await record(8)
	await click(button)
	var host := control("ExploreWorldLookHost")
	if not check(host != null and not paused and not root.disable_3d, "panel runs over the live world"):
		quit(1)
		return
	var panel := control("WorldLook") as EmberWorldLookPanel
	panel._tabs.current_tab = panel._water_rows.get_index()
	await process_frame
	if OS.get_cmdline_user_args().has("--reload"):
		var restored: Dictionary = water.nature_region_overrides
		check(is_equal_approx(float(restored.get("sea", {}).get("wave_speed", -1.0)), 0.18), "cold restart restored sea")
		check(is_equal_approx(float(restored.get("lakes", {}).get("ripple_strength", -1.0)), 0.0), "cold restart restored calm lake")
		var config := ConfigFile.new()
		check(config.load(UPSTREAM.USER_PRESETS) == OK and config.has_section("water/QA calm lake")
			and config.has_section("water/QA calm copy"), "preset library restored")
		var original := ConfigFile.new()
		check(original.load("res://tools/fixtures/ember_nature_author_look.cfg") == OK
			and original.has_section("water/123"), "original 123 available")
		quit(1 if failed else 0)
		return
	await key(KEY_ESCAPE)
	check(control("WorldLook") == null and not paused, "Escape returns to ordinary controls")
	await key(KEY_F9)
	check(control("WorldLook") != null, "F9 opens the same editor")
	select_region(panel, "sea")
	open_group(panel, "Фоновые волны")
	await record(15)
	var wave := panel._sliders[PREFIX + "wave_speed"] as HSlider
	wave.value = 0.18
	check(is_equal_approx(float(water.nature_region_overrides.sea.wave_speed), 0.18), "sea wave speed changes live")
	var material: ShaderMaterial = runoff.get("_upstream_material")
	var rows: PackedVector4Array = material.get_shader_parameter("ember_region_motion")
	check(is_equal_approx(rows[4].w, 0.18) and rows[8].w > rows[4].w, "sea motion uniform changed independently")
	await record(24)
	await click(button_with_text(host, "Отменить"))
	check(not water.nature_region_overrides.has("sea"), "undo restored inheritance")
	await click(button_with_text(host, "Повторить"))
	check(is_equal_approx(float(water.nature_region_overrides.sea.wave_speed), 0.18), "redo restored override")
	set_view(Vector3(84, 11.3, 83), Vector3(71, 8.9, 77))
	select_region(panel, "lakes")
	open_group(panel, "Рябь и течение поверхности")
	for name: String in ["wave_height", "wave_speed", "ripple_strength", "ripple_speed"]:
		(panel._sliders[PREFIX + name] as HSlider).value = 0.0
	check(is_equal_approx(float(water.nature_region_overrides.sea.wave_speed), 0.18), "calming lake leaves sea alone")
	panel._nature_preset_name.text = "QA calm lake"
	await click(button_with_text(host, "Сохранить набор"))
	for i in panel._nature_picker.item_count:
		if panel._nature_picker.get_item_text(i).begins_with("QA calm lake"):
			panel._nature_picker.select(i)
	panel._nature_preset_name.text = "QA calm copy"
	await click(button_with_text(host, "Дублировать набор"))
	await record(25)
	select_region(panel, "course:Река_1")
	open_group(panel, "Рябь и течение поверхности")
	var before := float(panel._value(water, PREFIX + "ripple_speed"))
	(panel._sliders[PREFIX + "flow_speed"] as HSlider).value = 1.65
	check(is_equal_approx(float(water.nature_region_overrides["course:Река_1"].flow_speed), 1.65)
		and is_equal_approx(float(panel._value(water, PREFIX + "ripple_speed")), before), "river flow control independent of small ripples")
	await click(button_with_text(host, "Записать"))
	await key(KEY_ESCAPE)
	await motion_trial()
	await sea_trial()
	await grass_trial()
	print("NATURE_ACCEPTANCE_", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func motion_trial() -> void:
	var player := current_scene.get_node("Player") as EmberPlayer
	runoff.add_flotation_query()
	runoff.sample_now()
	await create_timer(0.35).timeout
	var route := find_shore_route()
	if not check(not route.is_empty(), "walkable lake shoreline route"):
		runoff.remove_flotation_query()
		return
	var start: Vector3 = route[0]
	var direction: Vector3 = route[1]
	var focused := start + direction * 1.25
	player.global_position = start + Vector3.UP * 0.1
	player.velocity = Vector3.ZERO
	var water_side := focused + direction * 2.5 - direction.cross(Vector3.UP) * 3.3
	set_view(water_side + Vector3.UP * 2.7, focused)
	await record(14)
	var position := player.global_position
	var wet_started := false
	var observed_pressure := 0.0
	var strongest := 0.0
	var peak_at := Vector3.ZERO
	var rest := collect_footprint(start)
	for i in 75:
		steer(player, direction)
		await record(1)
		var surface: float = runoff.surface_at(player.global_position)
		var wet: bool = surface > player.global_position.y + 0.1
		wet_started = wet_started or wet
		observed_pressure = maxf(observed_pressure, runoff.get("_contact").z)
		if wet_started and i % 4 == 0:
			runoff.sample_now()
			var motion := measure_change(rest, player.global_position)
			if motion > strongest:
				strongest = motion
				peak_at = player.global_position
		if wet and player.global_position.distance_to(position) > 2.1:
			break
	steer(player, Vector3.ZERO)
	var advanced := player.global_position.distance_to(position)
	await record(38)
	var still := measure_change(rest, peak_at)
	var exited := false
	for i in 75:
		var to_land := start - player.global_position
		to_land.y = 0.0
		steer(player, to_land.normalized())
		await record(1)
		var level: float = runoff.surface_at(player.global_position)
		var on_bank := not is_finite(level) or level < player.global_position.y + 0.035
		exited = on_bank and player.global_position.distance_to(start) < 1.1
		if exited: break
	steer(player, Vector3.ZERO)
	await record(16)
	runoff.remove_flotation_query()
	print("NATURE_CONTACT start=", start, " direction=", direction, " traveled=", advanced,
		" wet=", wet_started, " solver max relative height=", strongest, " after rest=", still,
		" returned=", player.global_position, " pressure_peak=", observed_pressure)
	check(advanced > 1.0 and wet_started, "player walked into calm water")
	check(exited, "player walked out to the bank")
	check(observed_pressure > 0.01 and strongest > 0.005, "solver surface displaced beyond the input point")


func steer(player: EmberPlayer, direction: Vector3) -> void:
	var yaw := player.camera_rig.movement_yaw() if is_instance_valid(player.camera_rig) else 0.0
	var local := direction.rotated(Vector3.UP, -yaw)
	var actions: Array[String] = ["move_west", "move_east", "move_north", "move_south"]
	var strengths: Array[float] = [-local.x, local.x, -local.z, local.z]
	for i in actions.size():
		if strengths[i] > 0.01:
			Input.action_press(actions[i], strengths[i])
		else:
			Input.action_release(actions[i])


func collect_footprint(center: Vector3) -> Dictionary:
	var cells := {}
	for x in range(-16, 17):
		for z in range(-16, 17):
			var grid := Vector2i(roundi(center.x * 2.0) + x, roundi(center.z * 2.0) + z)
			var at := Vector3(grid.x * 0.5, 0, grid.y * 0.5)
			var height: float = runoff.surface_at(at)
			if is_finite(height): cells[grid] = height
	return cells


func measure_change(original: Dictionary, near: Vector3) -> float:
	var peak := 0.0
	for grid: Vector2i in original:
		var at := Vector3(grid.x * 0.5, near.y, grid.y * 0.5)
		var distance := near.distance_to(at)
		if distance < 0.7 or distance > 2.5: continue
		var height: float = runoff.surface_at(at)
		if is_finite(height): peak = maxf(peak, absf(height - original[grid]))
	return peak


func find_shore_route() -> Array[Vector3]:
	var best: Array[Vector3] = []
	var best_score := INF
	for z in range(63, 83):
		for x in range(67, 93):
			var point := Vector3(x, 0, z)
			if is_finite(runoff.surface_at(point)): continue
			var ground := terrain.data.get_surface_height(point)
			if not is_finite(ground) or absf(ground - runoff.source_level) > 0.45: continue
			for i in 16:
				var angle := TAU * float(i) / 16.0
				var direction := Vector3(cos(angle), 0.0, sin(angle))
				var target := point + direction * 2.4
				var wet: Vector4 = runoff.sample_flotation(Vector2(target.x, target.z))
				if wet.w < 0.23 or wet.w > 0.65: continue
				var profile_score := 0.0
				var previous := ground
				var traversable := true
				for step in range(1, 13):
					var base := point + direction * float(step) * 0.2
					var height := terrain.data.get_surface_height(base)
					var grade := absf(height - previous)
					if not is_finite(height) or height < runoff.source_level - 0.80 or grade > 0.20:
						traversable = false
						break
					profile_score += grade * grade
					previous = height
				if traversable and profile_score < best_score:
					best_score = profile_score
					best = [Vector3(x, ground, z), direction]
	return best


func sea_trial() -> void:
	var extension: MeshInstance3D = runoff.get("_parts").back()
	var mesh := extension.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var down := 0
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		down += int((b - a).cross(c - a).y >= 0.0)
	check(down == 0, "all open-ocean triangles face up")
	for view: Array in [
		[Vector3(200, 8.2, 159), Vector3(190, 0.1, 186)],
		[Vector3(212, 4.8, 160), Vector3(276, 0.0, 204)],
		[Vector3(190, 21, 136), Vector3(260, 0, 215)],
	]:
		set_view(view[0], view[1])
		await record(21)


func grass_trial() -> void:
	set_view(Vector3(170.5, 3.8, 95), Vector3(163, 2.85, 88))
	var mats: Dictionary = terrain.get("_nature_grass")
	check(not mats.is_empty(), "normal game binds the Malido meadow")
	var valid := not mats.is_empty()
	for shader: ShaderMaterial in mats.values():
		var amount: Variant = shader.get_shader_parameter("meadow_pigment_variation")
		valid = valid and amount != null and float(amount) > 0.0
	terrain.set("meadow_wind_strength", 0.08)
	for shader: ShaderMaterial in mats.values():
		valid = valid and is_equal_approx(float(shader.get_shader_parameter("wind_strength")), 0.08)
	check(valid, "regional grass tint and live meadow wind reach the material")
	await record(24)


func set_view(at: Vector3, target: Vector3) -> void:
	camera.global_position = at
	camera.look_at(target)
	camera.make_current()
	terrain.set_camera(camera)


func record(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
		if frames.is_empty(): continue
		var image := root.get_texture().get_image()
		image.save_jpg(frames.path_join("frame-%05d.jpg" % frame), 0.94)
		frame += 1


func check(ok: bool, message: String) -> bool:
	print("PASS " if ok else "FAIL ", message)
	failed = failed or not ok
	return ok


func control(id: String) -> Control:
	for node: Control in current_scene.find_children(id, "Control", true, false):
		if node.is_visible_in_tree(): return node
	return null


func button_with_text(parent: Control, caption: String) -> Button:
	for node: Button in parent.find_children("*", "Button", true, false):
		if node.text == caption: return node
	return null


func select_region(panel: EmberWorldLookPanel, region: String) -> void:
	for i in panel._region_picker.item_count:
		if panel._region_picker.get_item_metadata(i) == region:
			panel._region_picker.select(i)
			panel._region_picker.item_selected.emit(i)
			return
	check(false, "region exists: " + region)


func open_group(panel: EmberWorldLookPanel, caption: String) -> void:
	var button := button_with_text(panel, caption)
	if button != null: button.button_pressed = true


func click(target: Control) -> void:
	if not check(is_instance_valid(target) and target.is_visible_in_tree(), "control is visible: " + str(target)):
		return
	var ancestor := target.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(target)
			await process_frame
		ancestor = ancestor.get_parent()
	var aim := target.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = aim
	root.push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.position = aim
	event.button_index = MOUSE_BUTTON_LEFT
	await press(event)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	await press(event)


func press(event: InputEvent) -> void:
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	await process_frame
