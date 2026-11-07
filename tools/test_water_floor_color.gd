extends SceneTree
## Refraction must preserve the captured floor's colour instead of whitening it.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.size = Vector2i(256, 256)
	var capture := SubViewport.new()
	capture.size = Vector2i(256, 256)
	capture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(capture)
	var floor_color := ColorRect.new()
	floor_color.size = Vector2(256, 256)
	capture.add_child(floor_color)
	var arrays := PlaneMesh.new().get_mesh_arrays()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	uv.fill(Vector2.ZERO)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/ember_compact_sky_reflection_study.gdshader")
	var parameters := {
		"floor_refraction": capture.get_texture(), "floor_camera_available": 1.0,
		"water_density": 0.0, "water_transparency": 1.0, "wave_height_voxels": 0.0,
		"sky_reflection_strength": 0.0, "water_glint_strength": 0.0,
		"planar_reflection_mix": 0.0, "river_crest_whiteness": 0.0, "preview_time": 0.0,
	}
	for key: String in parameters: material.set_shader_parameter(key, parameters[key])
	var water := MeshInstance3D.new()
	water.mesh = mesh
	water.material_override = material
	root.add_child(water)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.8
	camera.look_at_from_position(Vector3(0, 3, 0), Vector3.ZERO, Vector3.FORWARD)
	camera.make_current()
	var passed := true
	for color: Color in [Color(0.36, 0.22, 0.11), Color(0.11, 0.17, 0.19)]:
		floor_color.color = color
		for frame in 8: await process_frame
		await RenderingServer.frame_post_draw
		var actual := root.get_texture().get_image().get_pixel(128, 128)
		var expected := capture.get_texture().get_image().get_pixel(128, 128)
		var error := Vector3(actual.r - expected.r, actual.g - expected.g, actual.b - expected.b).length()
		if error > 0.025:
			printerr("WATER_FLOOR_COLOR FAIL expected=", expected, " actual=", actual, " error=", error)
			passed = false
	print("WATER_FLOOR_COLOR ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
