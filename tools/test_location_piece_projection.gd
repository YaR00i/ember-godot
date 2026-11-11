extends SceneTree
## Run with Forward+ and a graphical display.

const CASES := [
	["coastal near", preload("res://prefabs/imported/coastal_rock.tscn"), NodePath("MeshLOD0")],
	["coastal far", preload("res://prefabs/imported/coastal_rock.tscn"), NodePath("MeshLOD1")],
	["earthen ledge near", preload("res://prefabs/imported/earthen_ledge.tscn"), NodePath("MeshLOD0")],
	["earthen ledge far", preload("res://prefabs/imported/earthen_ledge.tscn"), NodePath("MeshLOD1")],
	["turf platform near", preload("res://prefabs/imported/turf_platform.tscn"), NodePath("MeshLOD0")],
	["turf platform far", preload("res://prefabs/imported/turf_platform.tscn"), NodePath("MeshLOD1")],
	["rock", preload("res://pieces/01 Rock.tscn"), NodePath("Mesh")],
	["ledge", preload("res://pieces/02 Earth Ledge.tscn"), NodePath("Mesh")],
	["platform", preload("res://pieces/03 Grassy Platform.tscn"), NodePath("Mesh")],
]
const MOVED := Vector3(1.13, 0.37, -0.81)
const ROTATION := Vector3(0.38, 0.72, 0.23)
const BACKGROUND := Color(0.06, 0.0, 0.13)
const MAX_CHANGED_RATIO := 0.02

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("This test needs a graphical Forward+ window.")
		quit(2)
		return
	create_timer(40.0).timeout.connect(func(): quit(2))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKGROUND
	var camera := Camera3D.new()
	camera.environment = environment
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var sun := DirectionalLight3D.new()
	var fixture := Node3D.new()
	viewport.add_child(fixture)
	fixture.add_child(camera)
	fixture.add_child(sun)
	camera.make_current()
	var passed := true
	for test_case: Array in CASES:
		var scene := (test_case[1] as PackedScene).instantiate() as Node3D
		fixture.add_child(scene)
		var mesh := scene.get_node(test_case[2]) as MeshInstance3D
		for node: Node in scene.get_children():
			if node is MeshInstance3D:
				node.visible = node == mesh
		var bounds := mesh.transform * mesh.get_aabb()
		var center := bounds.get_center()
		camera.size = bounds.size.length() * 1.12
		var distance := 65.0 if mesh.visibility_range_begin > 0.0 else 12.0
		camera.look_at_from_position(center + Vector3(-0.61, 0.56, 0.56).normalized() * distance, center)
		sun.rotation_degrees = Vector3(-53, -30, 0)
		var initial := await capture(viewport)
		fixture.position = MOVED
		var translated := await capture(viewport)
		fixture.rotation = ROTATION
		var rotated := await capture(viewport)
		fixture.transform = Transform3D.IDENTITY
		var translation_ratio := changed_ratio(initial, translated)
		var rotation_ratio := changed_ratio(translated, rotated)
		var asset_ok := translation_ratio >= 0.0 and translation_ratio <= MAX_CHANGED_RATIO \
			and rotation_ratio >= 0.0 and rotation_ratio <= MAX_CHANGED_RATIO
		print("PROJECTION ", test_case[0], " moved=", translation_ratio, " turned=", rotation_ratio, " pass=", asset_ok)
		passed = passed and asset_ok
		scene.free()
	quit(0 if passed else 1)

func capture(viewport: SubViewport) -> Image:
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func changed_ratio(first: Image, second: Image) -> float:
	var background := first.get_pixel(0, 0)
	var painted := 0
	var changed := 0
	for y in range(1, first.get_height() - 1):
		for x in range(1, first.get_width() - 1):
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			if a.is_equal_approx(background) or b.is_equal_approx(background):
				continue
			painted += 1
			if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.025:
				changed += 1
	return float(changed) / painted if painted > 1500 else -1.0

