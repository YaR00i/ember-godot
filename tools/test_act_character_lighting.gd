extends SceneTree
## Forward+ visual regression using the live character material setup.
## Usage: --script res://tools/test_act_character_lighting.gd -- <existing output directory>

const Visual := preload("res://scripts/ember_hoshi_visual.gd")
const Outline := preload("res://scripts/ember_character_outline.gd")
const Models := [
	"res://assets/local_characters/hoshi/mira_avatar.scn",
	"res://assets/local_characters/kai/avatar.scn",
	"res://assets/local_characters/hoshi/avatar.scn",
]
const FACE := Rect2i(298, 223, 40, 32)
const JACKET := Rect2i(379, 405, 46, 69)
const TORSO := Rect2i(285, 386, 70, 45)
var board: SubViewport
var output_dir: String
var captures_ok := true


func _initialize() -> void:
	var mcp := root.get_node_or_null("MCPRuntime")
	if mcp != null:
		mcp.process_mode = Node.PROCESS_MODE_DISABLED
	run.call_deferred()


func capture(label: String) -> Image:
	for frame in 8:
		await RenderingServer.frame_post_draw
	var frame := board.get_texture().get_image()
	if frame.save_png(output_dir.path_join(label + ".png")) != OK:
		captures_ok = false
		push_error("Cannot save " + label)
	return frame


func mean(frame: Image, region: Rect2i) -> Color:
	var sum := Color(0, 0, 0, 0)
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			sum += frame.get_pixel(x, y)
	return sum / float(region.get_area())


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Provide an existing output directory.")
		quit(2)
		return
	output_dir = args[0]
	board = SubViewport.new()
	board.size = Vector2i(640, 640)
	board.own_world_3d = true
	board.msaa_3d = Viewport.MSAA_4X
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	current_scene = board
	RenderingServer.directional_shadow_atlas_set_size(4096, false)

	var look := Node3D.new()
	look.name = "Look"
	board.add_child(look)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#26343e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b8c9ec")
	env.ambient_light_energy = 0.14
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	look.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 1.15
	sun.light_color = Color("#ffe8d6")
	sun.directional_shadow_max_distance = 4.0
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.35
	look.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ff602b")
	lamp.light_energy = 3.0
	lamp.omni_range = 1.45
	lamp.omni_attenuation = 1.65
	look.add_child(lamp)
	lamp.hide()

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.64
	camera.near = 0.025
	camera.far = 12.0
	board.add_child(camera)
	camera.make_current()

	var blocker := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.52
	blocker.mesh = box
	blocker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	board.add_child(blocker)
	blocker.hide()

	var passed := true
	for index in Models.size():
		var id: String = ["mira", "kai", "hoshi"][index]
		var actor := Node3D.new()
		board.add_child(actor)
		var visual := Visual.new()
		actor.add_child(visual)
		if not visual.setup(actor, 1.0, null, false, load(Models[index])):
			printerr("ACT_CHARACTER_LIGHTING failed avatar setup ", id)
			quit(1)
			return
		visual.set_process(false)
		visual.motion.stop()
		visual.skeleton.reset_bone_poses()
		visual.preview_character_outline(Outline.DEFAULTS)
		var controller := visual.avatar.get_node_or_null("ActHairHighlights")
		if controller == null:
			printerr("ACT_CHARACTER_LIGHTING missing hair shader ", id)
			quit(1)
			return
		var bone := visual.skeleton.find_bone(&"J_Bip_C_Head")
		var head := visual.skeleton.to_global(visual.skeleton.get_bone_global_pose(bone).origin)
		var center := head + Vector3.DOWN * 0.064
		camera.look_at_from_position(center + Vector3(0.0, 0.025, 1.8), center)
		var from_front := Vector3(0.44, 0.6, 0.78).normalized()
		var from_back := Vector3(0.44, 0.6, -0.78).normalized()
		lamp.position = head + Vector3(0.28, 0.15, 0.39)
		sun.show()
		sun.shadow_enabled = false
		sun.look_at_from_position(from_front, Vector3.ZERO)
		controller.refresh_light()
		var front := await capture(id + "-front")
		# Match the high daylight angle where the lower face became a second shadow band.
		var high := Vector3(-0.39, 0.67, 0.63).normalized()
		sun.look_at_from_position(high, Vector3.ZERO)
		controller.refresh_light()
		var high_day := await capture(id + "-high-day")
		var lower_face_change := absf(mean(front, FACE).get_luminance() - mean(high_day, FACE).get_luminance())
		print("ACT_CHARACTER_LIGHTING ", id, " lower-face=", lower_face_change)
		passed = passed and lower_face_change < 0.10 and mean(high_day, FACE).get_luminance() > 0.66
		sun.look_at_from_position(from_back, Vector3.ZERO)
		controller.refresh_light()
		var back := await capture(id + "-back")
		sun.look_at_from_position(from_front, Vector3.ZERO)
		sun.shadow_enabled = true
		controller.refresh_light()
		var day := await capture(id + "-day")
		if index == 0:
			blocker.position = center + from_front * 0.9
			blocker.show()
			var shadow := await capture(id + "-blocked")
			var shadow_loss := mean(day, FACE).get_luminance() - mean(shadow, FACE).get_luminance()
			print("ACT_CHARACTER_LIGHTING cast-shadow=", shadow_loss)
			passed = passed and shadow_loss > 0.10
			blocker.hide()
		sun.hide()
		controller.refresh_light()
		var dark := await capture(id + "-dark")
		lamp.show()
		var local := await capture(id + "-local")
		lamp.hide()
		var sun_change := mean(front, TORSO).get_luminance() - mean(back, TORSO).get_luminance()
		var face_change := mean(local, FACE) - mean(dark, FACE)
		var torso_change := mean(local, TORSO) - mean(dark, TORSO)
		print("ACT_CHARACTER_LIGHTING ", id, " sun-turn=", sun_change,
			" face=", face_change, " torso=", torso_change)
		passed = passed and sun_change > 0.12
		# Check colour in a lit patch away from the rim, including on dark cloth.
		passed = passed and face_change.g > 0.22 and face_change.r - face_change.b > 0.16
		passed = passed and torso_change.g > 0.22 and torso_change.r - torso_change.b > 0.08
		if index == 0:
			var jacket_change := mean(local, JACKET) - mean(dark, JACKET)
			print("ACT_CHARACTER_LIGHTING mira jacket=", jacket_change)
			passed = passed and jacket_change.g > 0.20 and jacket_change.r - jacket_change.b > 0.24
			lamp.light_color = Color("#39ff98")
			lamp.light_energy = 1.6
			lamp.position = head + Vector3(0.28, 0.15, 0.39)
			lamp.show()
			var green := await capture(id + "-local-green")
			var green_face := mean(green, FACE) - mean(dark, FACE)
			var green_jacket := mean(green, JACKET) - mean(dark, JACKET)
			print("ACT_CHARACTER_LIGHTING mira green face=", green_face, " jacket=", green_jacket)
			passed = passed and green_face.g - green_face.r > 0.16 and green_jacket.g - green_jacket.r > 0.16
			lamp.hide()
			lamp.light_color = Color("#ff602b")
			lamp.light_energy = 3.0
		actor.queue_free()
		await process_frame
	passed = passed and captures_ok
	print("ACT_CHARACTER_LIGHTING ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)

