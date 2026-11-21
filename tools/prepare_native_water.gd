extends SceneTree
## Worker for the construction editor. Inputs are the saved map and its Terrain3D regions.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var source := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--map="): source = argument.trim_prefix("--map=")
	if source.is_empty() or change_scene_to_file(source) != OK:
		return fail("Не удалось открыть сохранённую карту.")
	var state := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
	if state != null:
		state.persistence_enabled = false
		state.restore_enabled = false
	await scene_changed
	await process_frame
	var water := current_scene.get_node_or_null("ConnectedWater")
	if water == null or water.prepared_water_path.is_empty() or water.get("flow").texture == null:
		return fail("Карта не настроена для запекания воды.")
	if water.water_bake_error != OK:
		return fail("Не удалось сохранить воду: " + error_string(water.water_bake_error))
	print("WATER_BAKE_PASS ", water.prepared_water_path)
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
