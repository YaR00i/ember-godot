extends SceneTree
## Actual main map and native character visual. Arguments: ACT output directory, optional PNG directory.

const Fixture = preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Visual = preload("res://scripts/ember_hoshi_visual.gd")
const Models = preload("res://content/animation_workshop/models/ember_vroid.tres")
const CharacterShader = preload("res://shaders/ember_act_character.gdshader")
var _errors: Array[String] = []
var _shots := ""
var _camera: Camera3D
var _sun: DirectionalLight3D


func _initialize() -> void:
	Fixture.prepare(self, "user://ember-tests/act-hair-" + str(OS.get_process_id()))
	run.call_deferred()


func require(ok: bool, label: String) -> bool:
	if not ok:
		_errors.append(label)
		printerr("ACT_WORLD_HAIR_FAIL ", label)
	return ok


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Provide the ACT export directory.")
		quit(2)
		return
	_shots = args[1] if args.size() > 1 else ""
	if not _shots.is_empty():
		DirAccess.make_dir_recursive_absolute(_shots)
	var world := (load("res://scenes/landscape_compact.tscn") as PackedScene).instantiate()
	world.sandbox_storage_root = "user://ember-tests/act-hair-" + str(OS.get_process_id())
	world.get_node("Map/WorldAnomaly").enabled = false
	root.add_child(world)
	current_scene = world
	var deadline := Time.get_ticks_msec() + 90000
	while not world._startup_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	if not require(world._startup_complete, "normal main map boot"):
		quit(1)
		return
	var map_player := world._player as Node3D
	var original := map_player.get("_hoshi_visual") as Node3D
	if not require(original != null and original.avatar.has_node("ActHairHighlights"), "normal main player receives the shader"):
		quit(1)
		return
	map_player.hide()
	world.get_node("CanvasLayer").hide()
	_sun = world.get_node("Map/Look/Sun")
	_camera = Camera3D.new()
	_camera.fov = 32
	_camera.far = 4000
	world.add_child(_camera)
	_camera.make_current()
	var actor := CharacterBody3D.new()
	world.add_child(actor)
	actor.global_position = map_player.global_position
	for entry in [
		["mira", "Мира · авторский костюм", "Kai_v1_Hair"],
		["kai", "Кай · авторский облик", "Hoshi_Hair"],
		["hoshi", "Хоши · оригинал", "Mira_v1_Hair"],
	]:
		if not await check_actor(actor, entry, args[0], map_player.tile_size):
			break
	print("ACT_WORLD_HAIR ", JSON.stringify({"pass": _errors.is_empty(), "errors": _errors}))
	quit(0 if _errors.is_empty() else 1)


func check_actor(actor: Node3D, entry: Array, act_dir: String, unit: float) -> bool:
	var id: String = entry[0]
	var native_scene := load(Models.entries[entry[1]]) as PackedScene
	var visual := Visual.new()
	actor.add_child(visual)
	if not require(visual.setup(actor, unit, null, false, native_scene), id + " native avatar loads"):
		return false
	visual.set_process(false)
	visual.motion.pause()
	visual.skeleton.reset_bone_poses()
	var controller := visual.avatar.get_node_or_null("ActHairHighlights")
	if not require(controller != null and not controller._meshes.is_empty(), id + " staged style"):
		return false
	var original := controller._meshes[0] as MeshInstance3D
	var hair_material := original.get_active_material(0) as ShaderMaterial
	var outline := hair_material.next_pass as ShaderMaterial if hair_material != null else null
	var paint: Variant = hair_material.get_shader_parameter("paint_strength") if hair_material != null else null
	var face_roles := []
	for material: ShaderMaterial in visual.toon:
		if material.shader == CharacterShader:
			face_roles.append(material.get_shader_parameter("surface_role"))
	if not require(1 in face_roles and 2 in face_roles and (paint == null or float(paint) <= 0.16),
			id + " uses ACT face and body with muted painted hair"):
		return false
	var weights: Skin = original.skin
	var bone := visual.skeleton.find_bone("J_Bip_C_Head")
	var head := visual.skeleton.to_global(visual.skeleton.get_bone_global_pose(bone).origin) + Vector3.UP * unit * .052
	var camera_offset := Vector3(.10, .04, .67) * unit
	_camera.look_at_from_position(head + camera_offset, head)
	_sun.rotation = Vector3(deg_to_rad(-13.0), deg_to_rad(12.0), 0)
	controller.refresh_light()
	var low: Vector4 = original.get_instance_shader_parameter("hair_key_light")
	await capture(id + "-low")
	_sun.rotation = Vector3(deg_to_rad(-54.0), deg_to_rad(12.0), 0)
	controller.refresh_light()
	var high: Vector4 = original.get_instance_shader_parameter("hair_key_light")
	await capture(id + "-high")
	if not require(low.w == 1.0 and high.y - low.y > 0.3 and original.skin == weights, id + " follows main map sun with the original skin"):
		return false
	if not _shots.is_empty():
		_sun.rotation = Vector3(deg_to_rad(-26.0), deg_to_rad(54.0), 0)
		controller.refresh_light()
		await capture(id + "-side-light")
		_sun.rotation = Vector3(deg_to_rad(-54.0), deg_to_rad(12.0), 0)
		_camera.look_at_from_position(head + Vector3(-camera_offset.x, camera_offset.y, -camera_offset.z), head)
		_sun.rotate_y(PI)
		controller.refresh_light()
		await capture(id + "-back")
		_sun.rotate_y(-PI)
		_camera.look_at_from_position(head + camera_offset, head)
		if id == "mira" and not await check_lighting(visual, head, unit):
			return false
	var glb := act_dir.path_join(entry[2] + ".glb")
	var profile: Variant = JSON.parse_string(FileAccess.get_file_as_string(glb.get_basename() + ".hair.json"))
	if not require(profile is Dictionary, id + " alternate ACT profile"):
		return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if not require(document.append_from_file(glb, state) == OK, id + " alternate ACT geometry"):
		return false
	var replacement := document.generate_scene(state) as Node3D
	if not require(controller.apply_style(replacement, profile), id + " changes hairstyle"):
		replacement.free()
		return false
	var mesh := controller._meshes[0] as MeshInstance3D
	if not require(not original.visible and mesh != original and mesh.skin != null, id + " changes only the hair visual"):
		return false
	_sun.rotation.x = deg_to_rad(-18.0)
	controller.refresh_light()
	var swapped: Vector4 = mesh.get_instance_shader_parameter("hair_key_light")
	var material := mesh.get_active_material(0) as ShaderMaterial
	var alternate_outline := material.next_pass as ShaderMaterial if material != null else null
	await capture(id + "-alternate")
	controller.clear_style()
	var restored: Vector4 = original.get_instance_shader_parameter("hair_key_light")
	if not require(material != null and material.get_shader_parameter("lower_width") != null
			and swapped.w == 1.0 and swapped != high and restored == swapped and original.visible
			and original.skin == weights, id + " both hairstyles keep their shader and key light"):
		return false
	if outline != null and not require(alternate_outline != null
			and alternate_outline.get_shader_parameter("outline_world_width") == outline.get_shader_parameter("outline_world_width")
			and alternate_outline.get_shader_parameter("base_texture") == material.get_shader_parameter("base_texture")
			and hair_material.next_pass == outline, id + " outline follows the hairstyle texture"):
		return false
	print("ACT_WORLD_HAIR_ACTOR_PASS ", id, " ", low.y, " → ", high.y, " → ", swapped.y)
	visual.queue_free()
	await process_frame
	return true


func capture(label: String) -> void:
	if _shots.is_empty():
		return
	await image_after(label)


func image_after(label: String) -> Image:
	for step in 10:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(_shots.path_join(label + ".png"))
	return image


func luminance(image: Image) -> float:
	var accum := 0.0
	var count := 0
	for y in range(int(image.get_height() * 0.53), int(image.get_height() * 0.67), 3):
		for x in range(int(image.get_width() * 0.45), int(image.get_width() * 0.55), 3):
			accum += image.get_pixel(x, y).get_luminance()
			count += 1
	return accum / maxi(count, 1)


func side_colour(before: Image, after: Image, left: bool, warm: bool) -> float:
	var accum := 0.0
	# Avoid the overlapping strand cards on the far side of the head: measure
	# the two visible shoulders, where the silhouette is unambiguous.
	var x_from := 0.17 if left else 0.57
	var x_to := 0.43 if left else 0.83
	for y in range(int(before.get_height() * 0.70), int(before.get_height() * 0.96), 3):
		for x in range(int(before.get_width() * x_from), int(before.get_width() * x_to), 3):
			var change := after.get_pixel(x, y) - before.get_pixel(x, y)
			var channel := change.r - change.g if warm else change.g - change.r
			accum += maxf(channel, 0.0)
	return accum


func green_coverage(before: Image, after: Image, region: Rect2) -> float:
	var from := Vector2i(region.position * Vector2(before.get_size()))
	var to := Vector2i(region.end * Vector2(before.get_size()))
	var coloured := 0
	var samples := 0
	for y in range(from.y, to.y, 2):
		for x in range(from.x, to.x, 2):
			var change := after.get_pixel(x, y) - before.get_pixel(x, y)
			coloured += int(change.g - change.r > 0.09)
			samples += 1
	return float(coloured) / maxi(samples, 1)


func trial_lamp(at: Vector3, colour: Color, layer: int, unit: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.omni_range = 0.69 * unit
	lamp.light_energy = 6.8
	lamp.omni_attenuation = 1.7
	lamp.light_color = colour
	lamp.light_cull_mask = layer
	lamp.light_indirect_energy = 0.0
	lamp.light_volumetric_fog_energy = 0.0
	lamp.light_bake_mode = Light3D.BAKE_DISABLED
	lamp.shadow_enabled = true
	lamp.shadow_caster_mask = layer
	current_scene.add_child(lamp)
	lamp.global_position = at
	lamp.hide()
	return lamp


func set_hair_parameter(controller: Node, parameter: StringName, value: float) -> void:
	for mesh: MeshInstance3D in controller._meshes:
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as ShaderMaterial
			material.set_shader_parameter(parameter, value)


func hair_brightening(lit: Image, matte: Image, left := 0.38) -> float:
	var brighter := 0
	var count := 0
	for y in range(int(lit.get_height() * 0.13), int(lit.get_height() * 0.35), 2):
		for x in range(int(lit.get_width() * left), int(lit.get_width() * 0.66), 2):
			# Ignore low-amplitude motion and tone-mapping noise between frames.
			var delta := lit.get_pixel(x, y) - matte.get_pixel(x, y)
			brighter += int(delta.get_luminance() > 0.025)
			count += 1
	return float(brighter) / maxi(count, 1)


func check_lighting(visual: Node3D, head: Vector3, unit: float) -> bool:
	var controller: Node = visual.avatar.get_node("ActHairHighlights")
	_sun.rotation = Vector3(deg_to_rad(-25.0), deg_to_rad(12.0), 0)
	var full := await image_after("mira-map-sun")
	set_hair_parameter(controller, &"strand_glint_strength", 0.0)
	var sun_matte := await image_after("mira-map-sun-matte")
	var blocker := MeshInstance3D.new()
	var bounds := BoxMesh.new()
	bounds.size = Vector3.ONE * unit * 1.05
	blocker.mesh = bounds
	blocker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	current_scene.add_child(blocker)
	blocker.global_position = head + _sun.global_basis.z * unit * 1.5
	var shadow_matte := await image_after("mira-map-shadow-matte")
	set_hair_parameter(controller, &"strand_glint_strength", 1.0)
	var blocked := await image_after("mira-map-shadow")
	var sun_skin := luminance(full)
	var shadow_skin := luminance(blocked)
	print("ACT_MAP_SHADOW ", sun_skin, " → ", shadow_skin)
	if not require(sun_skin - shadow_skin > 0.04 and shadow_skin > 0.10, "world shadow dims the camera-lit face"):
		return false

	# Render only the actor with two independently controlled world-space lamps.
	const ACTOR_LAYER := 1 << 18
	for mesh: MeshInstance3D in visual.avatar.find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= ACTOR_LAYER
	var side := _camera.global_basis.x
	var back := Vector3(_camera.global_basis.z.x, 0.0, _camera.global_basis.z.z).normalized()
	var orange := trial_lamp(head + unit * (-side * 0.36 - back * 0.07 + Vector3.UP * 0.10),
		Color("#ff6934"), ACTOR_LAYER, unit)
	var green := trial_lamp(head + unit * (side * 0.41 - back * 0.09 + Vector3.UP * 0.10),
		Color("#32ffc0"), ACTOR_LAYER, unit)
	var green_position := green.global_position
	green.global_position += back * 0.18 * unit
	green.show()
	var green_glint := await image_after("mira-shadow-green")
	set_hair_parameter(controller, &"strand_glint_strength", 0.0)
	var green_matte := await image_after("mira-shadow-green-matte")
	set_hair_parameter(controller, &"strand_glint_strength", 1.0)
	green.hide()
	green.global_position = green_position
	blocker.queue_free()
	var original_energy := _sun.light_energy
	_sun.light_energy *= 0.37
	var base := await image_after("mira-rim-base")
	orange.show()
	var warm := await image_after("mira-rim-orange")
	orange.hide()
	green.show()
	var cool := await image_after("mira-rim-green")
	orange.show()
	var mixed := await image_after("mira-rim-both")
	set_hair_parameter(controller, &"local_band_strength", 0.0)
	var no_band := await image_after("mira-rim-both-no-band")
	set_hair_parameter(controller, &"local_band_strength", 1.0)
	var camera_start := _camera.global_transform
	var orbit := Basis(Vector3.UP, deg_to_rad(29.0)) * (_camera.global_position - head)
	_camera.look_at_from_position(head + orbit, head)
	await image_after("mira-rim-orbit")
	_camera.global_transform = camera_start
	orange.queue_free()
	green.queue_free()
	_sun.light_energy = original_energy
	var dominant_warm := side_colour(base, warm, true, true)
	var spill_warm := side_colour(base, warm, false, true)
	var dominant_cool := side_colour(base, cool, false, false)
	var spill_cool := side_colour(base, cool, true, false)
	print("ACT_RIM_COLOURS ", [dominant_warm, spill_warm, dominant_cool, spill_cool])
	# Interior of the side locks and the adjacent cheek in the fixed Mira shot.
	var hair_coverage := green_coverage(base, cool, Rect2(0.611, 0.27, 0.029, 0.21))
	var cheek_coverage := green_coverage(base, cool, Rect2(0.583, 0.55, 0.024, 0.058))
	print("ACT_HAIR_LOCAL_COLOUR ", [hair_coverage, cheek_coverage])
	var hair_ok := require(hair_coverage > 0.6 and cheek_coverage < 0.22,
		"green lamp covers the side locks and leaves the cheek readable")
	var sun_glint_change := hair_brightening(full, sun_matte)
	var shadow_glint_change := hair_brightening(blocked, shadow_matte)
	# The green lamp is camera right and the left half of the fringe is in shadow.
	var green_glint_change := hair_brightening(green_glint, green_matte, 0.50)
	var local_band_change := hair_brightening(mixed, no_band)
	print("ACT_HAIR_REFLECTION ", [sun_glint_change, shadow_glint_change, green_glint_change, local_band_change])
	var reflection_ok := require(sun_glint_change > 0.07 and green_glint_change > 0.025
		and shadow_glint_change < 0.01,
		"hair reflects both sun and green light and goes matte in shadow")
	var band_ok := require(local_band_change > 0.04 and side_colour(base, no_band, false, false) > 2.0,
		"wide spot switches off independently of the local light and rim")
	var sides_ok := require(
		dominant_warm > 2.0 and dominant_warm > spill_warm * 1.4
			and dominant_cool > 2.0 and dominant_cool > spill_cool * 1.4
			and side_colour(cool, mixed, true, true) > 2.0
			and side_colour(warm, mixed, false, false) > 2.0,
		"orange and green coexist on the corresponding side of the character"
	)
	return hair_ok and reflection_ok and band_ok and sides_ok
