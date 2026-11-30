extends SceneTree
## Worker for the construction editor. Inputs are the saved map and its Terrain3D regions.

const Water := preload("res://world_look/ember_connected_water.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var source := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--map="): source = argument.trim_prefix("--map=")
	var state := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
	if state != null:
		state.persistence_enabled = false
		state.restore_enabled = false
	if "bake-runoff" in OS.get_cmdline_user_args():
		await bake_runoff(source)
		return
	if source.is_empty() or change_scene_to_file(source) != OK:
		return fail("Не удалось открыть сохранённую карту.")
	await scene_changed
	await process_frame
	var water := current_scene.get_node_or_null("ConnectedWater")
	if water == null or water.prepared_water_path.is_empty() or water.get("flow").texture == null:
		return fail("Карта не настроена для запекания воды.")
	if water.water_bake_error != OK:
		return fail("Не удалось сохранить воду: " + error_string(water.water_bake_error))
	print("WATER_BAKE_PASS ", water.prepared_water_path)
	quit()

func bake_runoff(source: String) -> void:
	if source.is_empty() or RenderingServer.get_rendering_device() == null:
		return fail("Для запекания стока нужны сохранённая карта и Forward+.")
	var packed := load(source) as PackedScene
	if packed == null: return fail("Не удалось открыть сохранённую карту.")
	var scene := packed.instantiate()
	var water := scene.get_node_or_null("ConnectedWater") as Water
	if water == null or water.runoff_prepared_path.is_empty():
		scene.free()
		return fail("Карта не настроена для запекания стока.")
	var path := water.runoff_prepared_path
	water.water_mode = Water.WaterMode.GRID
	water.runoff_prepared_path = ""
	water.runoff_flow_on_start = true
	root.add_child(scene)
	current_scene = scene
	var deadline := Time.get_ticks_msec() + 10000
	while not is_instance_valid(water.runoff) and Time.get_ticks_msec() < deadline:
		await process_frame
	var solver := water.runoff
	if not is_instance_valid(solver): return fail("Сток не запустился.")
	solver.warmup_speed = 24
	solver.set_draw_enabled(false)
	deadline = Time.get_ticks_msec() + 180000
	while solver.simulated_seconds < 400.0 and Time.get_ticks_msec() < deadline:
		await process_frame
	solver.active = false
	if solver.simulated_seconds < 400.0:
		return fail("Расчёт стока не успел завершиться.")
	var result: Error = await solver.save_seed(path)
	if result != OK: return fail("Не удалось сохранить сток: " + error_string(result))
	print("WATER_BAKE_PASS ", path)
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
