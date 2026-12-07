extends RefCounted
## Matched Forward+ captures on the real island. Only capture runs use these modes.

const UpstreamLook := preload("res://world_look/ember_upstream_water_look.gd")
const RENDER_MODE := "render_mode depth_draw_always, specular_disabled;"
const WAVE_PHASE := 24.0
const SAMPLE_STEP := 4
const PIXEL_THRESHOLD := 0.035

# Values shared with island_water.gdshader.
enum { LIVE, STATIC_MESH, FLAT_WAVE_NORMAL, CONSTANT, DEPTH_VISIBILITY, SCREEN_DEPTH }

const CASES := {
	"no-displacement": {&"ember_water_diagnostic": STATIC_MESH},
	"no-wave-normal": {&"ember_water_diagnostic": FLAT_WAVE_NORMAL},
	"no-texture-normal": {&"ember_river_wave_probe": 2},
	"no-ssr": {&"ember_river_wave_probe": 5},
	"no-reflections": {&"ssr_mix_strength": 0.0, &"water_sky_reflection": 0.0},
	"no-refraction": {&"refraction_intensity": 0.0},
	"no-glint": {&"water_glint_strength": 0.0},
	"no-foam": {&"water_foam_strength": 0.0},
	"no-shadows": {},
	"no-fog": {},
	"no-lighting": {},
	"depth-visibility": {&"ember_water_diagnostic": DEPTH_VISIBILITY},
	"screen-depth": {&"ember_water_diagnostic": SCREEN_DEPTH},
}

var _material: ShaderMaterial
var _source: Shader
var _comparison: Dictionary
var _parts: Array
var _priority: int


func capture(review, output_name: String, views: Array) -> bool:
	var tree: SceneTree = review
	var viewport := tree.root
	var runoff: Node = review._runoff
	_material = runoff.get("_upstream_material")
	if _material == null:
		return _fail("select --look=final or an integrated water variant")
	_source = _material.shader
	_priority = _material.render_priority
	var original := _parameters()
	_parts = _geometry(runoff)
	if _parts.is_empty() or not original.has(&"ember_water_diagnostic"):
		return _fail("water parts or diagnostic uniforms are missing")
	var shaders := {
		"flat": _shader_with_mode("unshaded, fog_disabled"),
		"no-shadows": _shader_with_mode("shadows_disabled"),
		"no-fog": _shader_with_mode("fog_disabled"),
		"no-lighting": _shader_with_mode("unshaded"),
	}
	if shaders.values().has(null): return false
	for key in ["depth-visibility", "screen-depth"]:
		shaders[key] = shaders["flat"]

	var folder := str(review._options["out"]).path_join(output_name)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return _fail("cannot create capture directory " + folder)

	var paused_before := tree.paused
	var scale_before := Engine.time_scale
	var taa_before := viewport.use_taa
	var environment := viewport.world_3d.environment
	var temporal_before := environment != null and environment.volumetric_fog_temporal_reprojection_enabled
	var runoff_before: bool = runoff.get("active")
	var sim_time: float = runoff.get("simulated_seconds")
	var camera_before := viewport.get_camera_3d()
	var guide: Camera3D = review._guide
	var guide_before := [guide.global_transform, guide.projection, guide.fov, guide.size]
	# Freeze actors, cloud updates, the day cycle and fixed-step water. TIME is
	# scaled separately from SceneTree.pause. Avoid temporal history between passes.
	runoff.set("active", false)
	tree.paused = true
	Engine.time_scale = 0.0
	viewport.use_taa = false
	if environment != null: environment.volumetric_fog_temporal_reprojection_enabled = false

	_comparison = original.duplicate()
	_comparison[&"ember_river_probe_time"] = WAVE_PHASE
	var signals := {}
	var sea_wave_pixels := 0
	var fresh_wave_pixels := 0
	var passed := true
	for view in views + ["sun-sea"]:
		if view == "sun-sea":
			if not review._set_sun_view("sea"):
				passed = _fail("glint control camera is unavailable")
				break
		else:
			review._set_view(view)
		var evidence := await _capture_view(tree, runoff, folder, view, shaders)
		if evidence.is_empty():
			passed = false
			break
		for effect in evidence:
			signals[effect] = maxi(signals.get(effect, 0), evidence[effect])
		if view in ["coast", "coast-waves", "sun-sea"]:
			sea_wave_pixels = maxi(sea_wave_pixels, evidence["no-wave-normal"])
		else:
			fresh_wave_pixels = maxi(fresh_wave_pixels, evidence["no-wave-normal"])

	_apply(_source, original)
	var restored := _parameters() == original and _geometry(runoff) == _parts and _material.render_priority == _priority
	restored = restored and is_equal_approx(float(runoff.get("simulated_seconds")), sim_time)
	guide.global_transform = guide_before[0]
	guide.projection = guide_before[1]
	guide.fov = guide_before[2]
	guide.size = guide_before[3]
	if is_instance_valid(camera_before):
		camera_before.make_current()
		review._terrain.set_camera(camera_before)
	if environment != null: environment.volumetric_fog_temporal_reprojection_enabled = temporal_before
	viewport.use_taa = taa_before
	Engine.time_scale = scale_before
	runoff.set("active", runoff_before)
	tree.paused = paused_before

	if not restored: passed = _fail("could not restore material, geometry or solver state")
	for effect in CASES:
		var count: int = signals.get(effect, 0)
		if count < 10: passed = _fail("%s lacks water-pixel evidence (max=%d)" % [effect, count])
	if sea_wave_pixels < 10 or fresh_wave_pixels < 10:
		passed = _fail("wave-normal control requires evidence in both sea and inland water")
	print("NATURE_DIAG ", "PASS" if passed else "FAIL", " folder=", folder, " phase=", WAVE_PHASE,
		" solver_time=", sim_time, " priority=", _priority, " normals sea/fresh=", [sea_wave_pixels, fresh_wave_pixels],
		" restored=", restored, " max_changed_water_samples=", signals)
	return passed


func _parameters() -> Dictionary:
	var values := {}
	for entry in _source.get_shader_uniform_list():
		var key := StringName(entry.name)
		values[key] = _material.get_shader_parameter(key)
	return values


func _shader_with_mode(mode: String) -> Shader:
	var code := _source.code
	if code.count(RENDER_MODE) != 1:
		_fail("expected one complete render-mode declaration for " + mode)
		return null
	var declaration := RENDER_MODE.trim_suffix(";") + ", " + mode + ";"
	var changed := code.replace(RENDER_MODE, declaration)
	if changed == code or changed.count(declaration) != 1:
		_fail("render-mode change did not apply for " + mode)
		return null
	var shader := Shader.new()
	shader.code = changed
	# Godot's spatial shader compiler builds these uniforms. An invalid
	# diagnostic source leaves this list missing or different.
	if shader.get_shader_uniform_list() != _source.get_shader_uniform_list():
		_fail("compiled uniforms differ for " + mode)
		return null
	return shader


func _apply(shader: Shader, values: Dictionary) -> void:
	_material.shader = shader
	for key in values:
		_material.set_shader_parameter(key, values[key])


func _geometry(runoff: Node) -> Array:
	var entries := []
	for piece: MeshInstance3D in runoff.get("_parts"):
		entries.append([piece, piece.mesh, piece.material_override, piece.global_transform, piece.visible])
	return entries


func _capture_view(tree: SceneTree, runoff: Node, folder: String, view: String, shaders: Dictionary) -> Dictionary:
	var camera := tree.root.get_camera_3d()
	var pose := camera.global_transform
	var projection := camera.get_camera_projection()
	var control := await _capture_case(tree, folder, view + "_base", _source, {})
	var flat := await _capture_case(tree, folder, view + "_constant", shaders["flat"], {&"ember_water_diagnostic": CONSTANT})
	if control == null or flat == null: return {}
	var samples := _flat_samples(control, flat)
	if samples.size() < 100:
		_fail("%s has no verified constant-color water region (samples=%d)" % [view, samples.size()])
		return {}
	var evidence := {}
	for effect in CASES:
		var image := await _capture_case(tree, folder, view + "_" + effect, shaders.get(effect, _source), CASES[effect])
		if image == null: return {}
		evidence[effect] = _changed_samples(control, image, samples)
		if effect in ["depth-visibility", "screen-depth"] and not _depth_ramp(image, samples):
			# Deep open water may saturate the ramp. Require a visible gradient
			# in another control view for this effect to pass the entire run.
			evidence[effect] = 0
	var repeat := await _capture_case(tree, folder, view + "_restored", _source, {})
	if repeat == null: return {}
	var drift := _changed_samples(control, repeat, samples)
	var same_camera := camera == tree.root.get_camera_3d() and camera.global_transform == pose and camera.get_camera_projection() == projection
	if drift > 3 or not same_camera or _geometry(runoff) != _parts:
		_fail("%s control changed (water samples=%d, camera=%s)" % [view, drift, same_camera])
		return {}
	print("NATURE_DIAG view=", view, " constant_samples=", samples.size(), " repeat_changed=", drift,
		" changed_water_samples=", evidence, " camera=", pose.origin)
	return evidence


func _capture_case(tree: SceneTree, folder: String, filename: String, shader: Shader, overrides: Dictionary) -> Image:
	for key in overrides:
		if not _comparison.has(key):
			_fail("%s parameter missing: %s" % [filename, key])
			return null
	var expected := _comparison.duplicate()
	expected.merge(overrides, true)
	_apply_regional_overrides(expected, overrides)
	_apply(shader, expected)
	for frame in 5: await tree.process_frame
	await RenderingServer.frame_post_draw
	if _material.shader != shader or _parameters() != expected or _material.render_priority != _priority:
		_fail(filename + " did not retain the expected shader, parameters and priority")
		return null
	var image := tree.root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(folder.path_join(filename + ".png")) != OK:
		_fail("could not save " + filename)
		return null
	return image


func _apply_regional_overrides(expected: Dictionary, overrides: Dictionary) -> void:
	if not expected.get("ember_region_optics_enabled", false):
		return
	var values: PackedVector4Array = expected[&"ember_region_optics"]
	var keys := UpstreamLook.optical_keys()
	for key in overrides:
		var field := keys.find(str(key))
		if field < 0: continue
		for region in range(1, UpstreamLook.REGION_LIMIT):
			var index := region * keys.size() + field
			if values[index].w > 0.0:
				values[index] = Vector4(float(overrides[key]), 0.0, 0.0, 1.0)
	expected[&"ember_region_optics"] = values


func _flat_samples(control: Image, flat: Image) -> PackedVector2Array:
	# Count the exact modal paint, then use its pixels as a water-only mask.
	# Magenta is deliberately outside the island palette. Tone mapping can
	# transform its RGB, so identify it by channel order on the rendered image.
	var palette := {}
	var candidates := PackedVector2Array()
	for y in range(0, flat.get_height(), SAMPLE_STEP):
		for x in range(0, flat.get_width(), SAMPLE_STEP):
			var color := flat.get_pixel(x, y)
			if color.r - color.g < 0.16 or color.b - color.g < 0.16: continue
			if _difference(color, control.get_pixel(x, y)) < 0.1: continue
			var key := color.to_rgba32()
			palette[key] = palette.get(key, 0) + 1
			candidates.append(Vector2(x, y))
	var mode := 0
	for key in palette:
		if palette[key] > palette.get(mode, 0): mode = key
	var mask := PackedVector2Array()
	for pixel in candidates:
		if flat.get_pixelv(pixel).to_rgba32() == mode:
			mask.append(pixel)
	if mask.size() < int(candidates.size() * 0.88): return PackedVector2Array()
	return mask


func _depth_ramp(image: Image, mask: PackedVector2Array) -> bool:
	var minimum := 1.0
	var maximum := 0.0
	var grays := 0
	for pixel in mask:
		var color := image.get_pixelv(pixel)
		var spread := maxf(color.r, maxf(color.g, color.b)) - minf(color.r, minf(color.g, color.b))
		if spread > 0.04: continue
		grays += 1
		minimum = minf(minimum, color.g)
		maximum = maxf(maximum, color.g)
	return grays >= int(mask.size() * 0.98) and maximum - minimum > 0.08


func _changed_samples(before: Image, after: Image, mask: PackedVector2Array) -> int:
	var changed := 0
	for pixel in mask:
		if _difference(before.get_pixelv(pixel), after.get_pixelv(pixel)) >= PIXEL_THRESHOLD:
			changed += 1
	return changed


func _difference(first: Color, second: Color) -> float:
	return maxf(absf(first.r - second.r), maxf(absf(first.g - second.g), absf(first.b - second.b)))


func _fail(reason: String) -> bool:
	push_error("NATURE_DIAG " + reason)
	return false
