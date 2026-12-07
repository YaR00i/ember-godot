extends SceneTree
## Matched comparison on the ordinary island, scoped to this process.

const Fixture := preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"

var _isolation: Dictionary
var _output := ""


func _init() -> void:
	_isolation = Fixture.prepare(self, "user://ember-tests/explore-shadows-%d" % OS.get_process_id())
	_run.call_deferred()


func _run() -> void:
	if not _isolation.progress_isolated or DisplayServer.get_name() == "headless":
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			_output = arg.trim_prefix("--frames=")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(2560, 1440)
	create_timer(160.0, true).timeout.connect(func(): quit(2))
	if change_scene_to_file(ISLAND) != OK:
		quit(2)
		return
	await scene_changed
	await _settle(55)
	var world := current_scene
	var map: EmberMapLoader = world._map
	var light: DirectionalLight3D
	for node in world.find_children("*", "DirectionalLight3D", true, false):
		if node.shadow_enabled and node.visible:
			light = node
			break
	var original := root.get_camera_3d()
	if light == null or original == null:
		printerr("No active shadow light or exploration camera.")
		quit(1)
		return
	world.get_node("CanvasLayer").hide()
	world._player.set_exploration_diagnostics(false)
	world._party_followers.set_exploration_diagnostics(false)
	var camera_overlay: CanvasLayer = world._player.camera_rig.camera_test_overlay()
	if camera_overlay != null:
		camera_overlay.hide()
	world._player.process_mode = Node.PROCESS_MODE_DISABLED
	world._party_followers.process_mode = Node.PROCESS_MODE_DISABLED
	for node in get_nodes_in_group("ember_civilian_activity"):
		node.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.fov = original.fov
	camera.near = original.near
	camera.far = original.far
	camera.cull_mask = original.cull_mask
	var wide := original.global_transform
	camera.global_transform = wide
	camera.make_current()
	var close := wide
	var subject: Vector3 = world._player.global_position + Vector3.UP * 0.75 * map.imported_tile_size
	close.origin = wide.origin.lerp(subject, 0.82)
	close = close.looking_at(subject, Vector3.UP)
	var base := {
		"atlas": map.directional_shadow_size, "filter": map.directional_shadow_filter,
		"distance": light.directional_shadow_max_distance, "split1": light.directional_shadow_split_1,
		"split2": light.directional_shadow_split_2, "split3": light.directional_shadow_split_3,
		"mode": light.directional_shadow_mode, "blend": light.directional_shadow_blend_splits,
		"blur": light.shadow_blur, "bias": light.shadow_bias, "normal_bias": light.shadow_normal_bias,
		"angle": light.light_angular_distance, "light": str(light.get_path()), "fov": camera.fov,
		"near": camera.near, "far": camera.far,
	}
	print("SHADOW CONFIG ", JSON.stringify(base))
	print("SHADOW MACHINE ", RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_video_adapter_name(), " ", root.size)
	var profiles := {
		"01-current": [base.atlas, base.filter, base.distance, base.split1],
		"02-high-atlas": [8192, base.filter, base.distance, base.split1],
		"03-near-cascade": [base.atlas, base.filter, base.distance, base.split1 * 0.58],
		"04-softer-filter": [base.atlas, 4, base.distance, base.split1],
	}
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for framing in ["wide", "close"]:
		camera.global_transform = wide if framing == "wide" else close
		for id in profiles:
			var profile: Array = profiles[id]
			EmberLights.apply_shadow_atlas(profile[0], map.lamp_shadow_size, profile[1], map.lamp_shadow_filter)
			light.directional_shadow_max_distance = profile[2]
			light.directional_shadow_split_1 = profile[3]
			await _settle(35)
			await _sample(viewport, framing, id, profile)
			if not _output.is_empty():
				await RenderingServer.frame_post_draw
				var path := _output.path_join(framing + "-" + id + ".png")
				var frame := root.get_texture().get_image()
				if frame.save_png(path) != OK:
					printerr("Shadow capture failed: ", path)
					quit(1)
					return
				if framing == "close":
					frame.get_region(Rect2i(850, 495, 940, 600)).save_png(_output.path_join("detail-" + id + ".png"))
	print("SHADOW COMPARISON PASS")
	quit()


func _settle(frames: int) -> void:
	for index in frames:
		await process_frame


func _sample(viewport: RID, framing: String, id: String, profile: Array) -> void:
	const COUNT := 150
	var gpu: Array[float] = []
	var wall: Array[float] = []
	var started := Time.get_ticks_usec()
	var previous := started
	for index in COUNT:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append((now - previous) / 1000.0)
		previous = now
		var measured := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
		if measured > 0.0:
			gpu.append(measured)
	gpu.sort()
	wall.sort()
	print("SHADOW SAMPLE ", JSON.stringify({
		"framing": framing, "profile": id, "settings": profile,
		"fps": COUNT * 1000000.0 / float(previous - started),
		"wall_p95_ms": wall[int(COUNT * 0.95)], "wall_max_ms": wall[-1],
		"gpu_samples": gpu.size(), "gpu_median_ms": gpu[gpu.size() / 2] if not gpu.is_empty() else null,
		"gpu_p95_ms": gpu[int(gpu.size() * 0.95)] if not gpu.is_empty() else null,
	}))
