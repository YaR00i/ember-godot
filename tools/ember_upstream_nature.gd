extends SceneTree
## Runs the normal island with its original save path isolated by the launcher.

const ISLAND := "res://scenes/ember_village_island/ember_village_island.tscn"
const ExistingPlanar := preload("res://world_look/ember_nature_mirror.gd")
const Watercourse := preload("res://addons/ember_import/ember_native_watercourse.gd")
const LookControls := preload("res://tools/ember_nature_look_controls.gd")
const CanopyLight := preload("res://tools/ember_nature_canopy.gd")
const WaterFloat := preload("res://tools/ember_nature_float.gd")
const FLOAT_LOG := "res://prefabs/voxels/vox_fan_log.tscn"
const FLOAT_BARREL := "res://prefabs/voxels/vox_vil_barrel.tscn"
const SSR := preload("res://world_look/upstream/godot_ssr_water/material.tres")
const MALIDO := preload("res://world_look/upstream/malido_grass/material.tres")
const ISLAND_SSR := preload("res://world_look/upstream/godot_ssr_water/island_water.gdshader")
const ISLAND_MALIDO := preload("res://world_look/upstream/malido_grass/island_grass.gdshader")
const STOCK_ISLAND_GRASS := preload("res://world_look/meadow/island_grass.gdshader")
const RIVER_BEND := Vector2(144.0, 141.2)
const SUN_VIEWS := {
	"lake": [Vector2(79.0, 71.0), 9.0, "Озеро"],
	"river": [Vector2(79.0, 98.0), 4.65, "Река"],
	"canal": [Vector2(125.1, 131.8), 6.0, "Канал"],
	"sea": [Vector2(190.0, 186.0), 12.0, "Море"],
}
const VIEWS := {
	"lake": [Vector3(89, 11.6, 82), Vector3(78, 8.82, 68), 49.0],
	"lake-party": [Vector3(89.5, 11.6, 82.4), Vector3(81, 8.8, 74), 49.0],
	"lake-edge": [Vector3(84, 11.3, 83), Vector3(71, 8.9, 77), 53.0],
	"river": [Vector3(120, 6, 123), Vector3(124, 2.8, 134), 50.0],
	"river-detail": [Vector3(161.9, 4.9, 148.5), Vector3(158.5, 1.6, 152.8), 52.0],
	"river-join": [Vector3(138.8, 6.35, 136.6), Vector3(142, 1.95, 140.4), 52.0],
	"canal-detail": [Vector3(124.5, 5.9, 126.4), Vector3(125.1, 2.15, 131.8), 52.0],
	"bridge": [Vector3(148, 8.5, 144), Vector3(141, 3.2, 148), 54.0],
	"coast": [Vector3(198, 12, 154), Vector3(192, 2, 176), 47.0],
	"coast-waves": [Vector3(200, 8.2, 159), Vector3(190, 0.1, 186), 54.0],
	"mouth": [Vector3(196, 16, 173), Vector3(183, 0.75, 162), 48.0],
	"grass-near": [Vector3(170.5, 3.8, 95), Vector3(163, 2.85, 88), 44.0],
	"meadow": [Vector3(174, 5.8, 102), Vector3(162, 3.4, 86), 47.0],
	"grass-high": [Vector3(174, 25, 100), Vector3(165, 2.8, 91), 47.0],
	"grass-tiles": [Vector3(166, 68, 96), Vector3(164, 3.0, 94), 49.0],
	"coast-ortho": [Vector3(198, 35, 155), Vector3(188, 0, 164), 47.0],
}
var _options: Dictionary = {}
var _terrain: Terrain3D
var _water: Node
var _runoff: Node
var _island: Node
var _game_camera: Camera3D
var _guide: Camera3D
var _probe_grass: MultiMeshInstance3D
var _view_index := -1
var _grass_materials: Array[ShaderMaterial] = []
var _grass_asset_ids := PackedInt32Array()
var _river_review_button: Button
var _wave_review_button: Button
var _sun_review_button: Button
var _caustic_review_button: Button
var _dry_review_button: Button
var _sun_controls: HBoxContainer
var _look_controls: LookControls
var _canopy_light: CanopyLight
var _floating_props: Array[WaterFloat] = []
var _float_button: Button
var _push_float_button: Button


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		_options[pair[0]] = pair[1] if pair.size() == 2 else true
	if _options.has("out"):
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = int(_options.get("fps", 0))
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		printerr("UPSTREAM_FAIL island requires Forward+")
		quit(3)
		return
	var look := str(_options.get("look", "final"))
	_startup_phase("before_island_load")
	var scene := load(ISLAND) as PackedScene
	_startup_phase("island_resource_loaded")
	_island = scene.instantiate()
	_terrain = _island.get_node("Map/Terrain3D") as Terrain3D
	if look == "final":
		# Terrain3D only ever instantiates the chosen meshes in this trial.
		_install_integrated_grass()
	_startup_phase("island_instantiated")
	if change_scene_to_node(_island) != OK:
		printerr("UPSTREAM_FAIL cannot open the island")
		quit(3)
		return
	await scene_changed
	_startup_phase("scene_attached")
	_water = _island.get_node("ConnectedWater")
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		_runoff = _water.get("runoff")
		if is_instance_valid(_runoff) and _runoff.initialized:
			break
		await process_frame
	if not is_instance_valid(_runoff) or not _runoff.initialized:
		printerr("UPSTREAM_FAIL runoff unavailable")
		quit(3)
		return
	_startup_phase("water_ready")
	var player := _island.get("_player") as Node3D
	var followers: Node = _island.get("_party_followers")
	while Time.get_ticks_msec() < deadline and (player.find_children("*", "Skeleton3D", true, false).is_empty()
		or followers.find_children("*", "Skeleton3D", true, false).is_empty()):
		await process_frame
	var player_skeletons := player.find_children("*", "Skeleton3D", true, false).size()
	var follower_skeletons := followers.find_children("*", "Skeleton3D", true, false).size()
	if player_skeletons == 0 or follower_skeletons == 0:
		printerr("UPSTREAM_FAIL the full party models could not load")
		quit(3)
		return
	print("UPSTREAM_MODELS leader rigs=", player_skeletons, " follower rigs=", follower_skeletons)
	_startup_phase("party_ready")
	_game_camera = root.get_camera_3d()
	_guide = Camera3D.new()
	_guide.near = _game_camera.near
	_guide.far = _game_camera.far
	_island.add_child(_guide)
	if look == "original":
		_install_original_lake()
		_install_original_meadow()
	elif look in ["water-data", "water-caustics", "final"]:
		_install_integrated_water(look != "water-data")
	for asset_id in _grass_asset_ids:
		var asset := _terrain.assets.get_mesh_asset(asset_id)
		print("UPSTREAM_GRASS placements=", asset.get_instance_count(), " asset=", asset.id,
			" LOD=", asset.last_lod, " shadow=", asset.cast_shadows)
	print("UPSTREAM_READY ", look, " resolution=", root.size, " cap=", Engine.max_fps,
		" runoff=", _runoff.initialized, " game_camera=", _game_camera.name,
		" player=", _island.get("_player"))
	_startup_phase("preview_ready")
	if _options.has("out"):
		if _options.has("coast-color-review"):
			var passed := await _record_coast_color_review()
			quit(0 if passed else 5)
			return
		if _options.has("canal-flow-review"):
			var passed := await _record_canal_flow_review()
			quit(0 if passed else 5)
			return
		if _options.has("river-rework-review"):
			var passed := await _record_river_rework_review()
			quit(0 if passed else 5)
			return
		if _options.has("water-surface-review"):
			var passed := await _record_water_surface_review()
			quit(0 if passed else 5)
			return
		if _options.has("sun-glint-review"):
			var passed := await _record_sun_glint_review()
			quit(0 if passed else 5)
			return
		if _options.has("river-zigzag-review"):
			await _record_river_zigzag_review()
			quit()
			return
		if _options.has("river-wave-review"):
			await _record_river_wave_review()
			quit()
			return
		if _options.has("optics-review"):
			await _record_optics_review()
			quit()
			return
		if _options.has("sea-wave-review"):
			await _review_sea_wave_boundary()
			quit()
			return
		if _options.has("contact-ablation"):
			_water.set_physics_process(false)
			var disconnected := await _verify_contacts(false)
			_water.set_physics_process(true)
			if not disconnected:
				quit(5)
				return
		if _options.has("contacts") and not await _verify_contacts():
			quit(5)
			return
		await _record(look)
		if _options.has("motion"):
			await _record_motion()
		if _options.has("ablate"):
			await _run_visual_ablations()
		if _options.has("compare-reflections"):
			await _compare_bridge_reflections()
		if _options.has("diagnose-coast"):
			await _record_coast_diagnostics()
		quit()
	elif _options.has("view") and VIEWS.has(_options["view"]):
		_set_view(_options["view"])
		_view_index = VIEWS.keys().find(_options["view"])
		root.window_input.connect(_review_input)
	else:
		root.window_input.connect(_review_input)
		print("Ctrl+F11: island views and return to the game camera.")
	if not _options.has("out") and _options.has("water-review-controls"):
		_install_water_review_controls()
	if not _options.has("out") and _options.has("startup-trace"):
		await RenderingServer.frame_post_draw
		_startup_phase("first_frame_with_preview")


func _startup_phase(phase: String) -> void:
	if not _options.has("startup-trace"): return
	print("NATURE_STARTUP phase=", phase, " engine_ms=", Time.get_ticks_msec(),
		" unix=", Time.get_unix_time_from_system(), " fps_cap=", Engine.max_fps,
		" mesh_pipes=", int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		" surface_pipes=", int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)),
		" draw_pipes=", int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)))


func _install_original_lake() -> void:
	var source := _water.get_node(_water.runoff_source) as MeshInstance3D
	var surface := (source.mesh as PlaneMesh).duplicate() as PlaneMesh
	surface.subdivide_width = ceili(surface.size.x * 2.0)
	surface.subdivide_depth = ceili(surface.size.y * 2.0)
	for piece: MeshInstance3D in _runoff.get("_parts"):
		piece.hide()
		source.show()
	source.mesh = surface
	source.material_override = SSR


func _install_original_meadow() -> void:
	# The original mesh remains local to this fidelity check. No demo level or placements enter Ember.
	var mesh := load("res://.godot/upstream-reference/demo_grass_mesh.res") as Mesh
	var patch_center := Vector2(165.0, 90.0)
	var positions: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 13
	for x in range(-19, 20):
		for z in range(-19, 20):
			var xz := patch_center + Vector2(x, z) * 0.26 + Vector2(
				random.randf_range(-0.09, 0.09), random.randf_range(-0.09, 0.09))
			var ground := Vector3(xz.x, 0.0, xz.y)
			ground.y = _terrain.data.get_height(ground)
			if is_finite(ground.y):
				positions.append(Transform3D(Basis(Vector3.UP, random.randf_range(0.0, TAU)), ground))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = positions.size()
	for index in positions.size():
		multimesh.set_instance_transform(index, positions[index])
	_probe_grass = MultiMeshInstance3D.new()
	_probe_grass.multimesh = multimesh
	_probe_grass.material_override = MALIDO
	_probe_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_island.add_child(_probe_grass)
	process_frame.connect(_update_probe_player)


func _update_probe_player() -> void:
	var player := _island.get("_player") as Node3D
	if is_instance_valid(player):
		_probe_grass.set_instance_shader_parameter(&"player_position", player.global_position)


func _install_integrated_water(with_caustics: bool) -> void:
	var material := SSR.duplicate() as ShaderMaterial
	material.shader = ISLAND_SSR
	# The demo draws at -128. On the island that can place the surface before
	# the seabed at the boundary between the runoff and the sea extension.
	material.render_priority = int(_options.get("water-priority", 1)) if _options.has("out") else 1
	for parameter in ["surface_normals_a", "surface_normals_b"]:
		var normal_map := material.get_shader_parameter(parameter) as NoiseTexture2D
		var filtered := normal_map.duplicate() as NoiseTexture2D
		filtered.generate_mipmaps = true
		material.set_shader_parameter(parameter, filtered)
	material.set_shader_parameter("color_shallow", Color(0.032, 0.31, 0.39))
	material.set_shader_parameter("color_deep", Color(0.12, 0.37, 0.49))
	material.set_shader_parameter("transparency", 0.51)
	material.set_shader_parameter("roughness", 0.37)
	_set_native_sun_mode(material, _options.has("sun-glints"))
	material.set_shader_parameter("ember_lake_refraction", _options.has("lake-style"))
	var lake := _water.get_node_or_null(_water.get("runoff_source")) as MeshInstance3D
	if lake != null and lake.mesh != null:
		var footprint := lake.global_transform * lake.mesh.get_aabb()
		material.set_shader_parameter("ember_lake_bounds",
			Vector4(footprint.position.x, footprint.position.z, footprint.end.x, footprint.end.z))
		material.set_shader_parameter("ember_lake_level", _runoff.source_level)
	material.set_shader_parameter("ssr_resolution", 0.6)
	material.set_shader_parameter("ssr_max_travel", 17.0)
	material.set_shader_parameter("ssr_max_diff", 0.50)
	material.set_shader_parameter("ssr_mix_strength", 0.46)
	material.set_shader_parameter("ssr_screen_border_fadeout", 0.28)
	material.set_shader_parameter("refraction_intensity", 0.16)
	material.set_shader_parameter("surface_texture_roughness", 0.12)
	material.set_shader_parameter("border_color", Color(0.82, 0.93, 0.94))
	if _options.has("lake-style") or _options.has("river-unified-flow") or _options.has("flow-caustics") \
			or _options.has("river-demo-optics") or _options.has("river-wave-filter") or _options.has("river-stable-flow") \
			or _options.has("optics-review") or _options.has("river-wave-review") or _options.has("river-zigzag-review"):
		var river_mask := _river_optics_mask()
		if river_mask != null:
			material.set_shader_parameter("ember_river_optics_mask", river_mask)
			material.set_shader_parameter("ember_river_demo_optics", _options.has("river-demo-optics"))
			material.set_shader_parameter("ember_river_wave_filter", _options.has("river-wave-filter"))
			material.set_shader_parameter("ember_river_stable_flow", _options.has("river-stable-flow"))
			material.set_shader_parameter("ember_river_continuous_flow", _options.has("river-unified-flow"))
			material.set_shader_parameter("ember_caustic_flow", _options.has("flow-caustics"))
	var map: EmberMapLoader = _water.map
	material.set_shader_parameter("water_light_unit", maxf(map.imported_tile_size, 0.01))
	map.bind_water_sky(material)
	_runoff.use_upstream_surface(material, with_caustics)
	if _options.has("water-review-controls"):
		map.volumetric_fog_density_m = 0.0035
		map.volumetric_fog_range_m = 95.0
		map.volumetric_anisotropy = 0.48
		map.sky_sunbeam_strength = 0.85
		map.world_sun_node().light_volumetric_fog_energy = 2.0
		map.apply_authored_atmosphere()
		_canopy_light = CanopyLight.new()
		_island.add_child(_canopy_light)
		_canopy_light.setup(map)
	for piece: MeshInstance3D in _runoff.get("_parts"):
		assert(piece.material_override == material)
	print("UPSTREAM_WATER visual parts=", _runoff.get("_parts").size(),
		" caustics=", with_caustics, " source height=", _runoff.source_level,
		" sea height=", _runoff.sea_level)


func _river_optics_mask() -> ImageTexture:
	# All inland watercourses share one field. The old river-only footprint
	# remains available for the reference material and its optics.
	var courses: Array[Dictionary] = []
	var canal: Array[PackedVector2Array] = []
	var props := _island.get_node("Map/Props")
	var step: float = _runoff.cell
	var last_bake := Time.get_ticks_msec()
	for path: Path3D in props.find_children("*", "Path3D", true, false):
		var polygon: PackedVector2Array = path.get_meta(Watercourse.FOOTPRINT, PackedVector2Array())
		var is_canal := path.has_meta(Watercourse.LEGACY)
		if polygon.size() < 3 or path.curve == null: continue
		if not is_canal and str(path.get_meta(Watercourse.TAG, "")).is_empty(): continue
		if is_canal:
			canal.append_array(Geometry2D.offset_polygon(polygon, step * 2.0))
		var axis := _river_flow_axis(path)
		if axis.get_baked_length() > step:
			courses.append({"axis": axis, "outline": polygon, "canal": is_canal})
	if courses.is_empty():
		printerr("NATURE_OPTICS authored watercourses unavailable")
		return null
	var size: Vector2i = _runoff.dimensions
	var grid: Rect2 = _runoff.bounds
	# R is the legacy river mask. G and BA hold the weighted station and
	# direction of the same flow, with the vector length fading at joins.
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBAH)
	mask.fill(Color(0.0, 0.0, 0.0, 0.0))
	for course in courses:
		var polygon: PackedVector2Array = course.outline
		var axis: Curve2D = course.axis
		var is_canal: bool = course.canal
		var end := axis.get_baked_length()
		var padded := Geometry2D.offset_polygon(polygon, step * 3.0)
		var rect := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon: rect = rect.expand(point)
		rect = rect.grow(step * 3.0)
		var first := Vector2i(((rect.position - grid.position) / step).floor()).max(Vector2i.ZERO)
		var last := Vector2i(((rect.end - grid.position) / step).ceil()).min(size - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var point := grid.position + Vector2(x, y) * step
				var inside := Geometry2D.is_point_in_polygon(point, polygon)
				if not inside and not _river_contains_any(point, padded): continue
				if not is_canal and _river_contains_any(point, canal): continue
				var previous := mask.get_pixel(x, y)
				var station := axis.get_closest_offset(point)
				var weight := smoothstep(0.0, step * 4.0, minf(station, end - station))
				var sample := previous
				if weight > Vector2(previous.b, previous.a).length():
					var heading := axis.sample_baked(maxf(0.0, station - 1.0)).direction_to(
						axis.sample_baked(minf(end, station + 1.0)))
					sample = Color(previous.r, station * weight, heading.x * weight, heading.y * weight)
				if inside and not is_canal: sample.r = 1.0
				mask.set_pixel(x, y, sample)
	print("NATURE_OPTICS courses=", courses.size(), " canal_outlines=", canal.size(),
		" field_mib=", float(mask.get_data_size()) / 1048576.0, " bake_ms=", Time.get_ticks_msec() - last_bake)
	return ImageTexture.create_from_image(mask)


func _river_contains_any(point: Vector2, polygons: Array[PackedVector2Array]) -> bool:
	for polygon in polygons:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


func _river_flow_axis(path: Path3D) -> Curve2D:
	var axis := Curve2D.new()
	axis.bake_interval = 0.25
	for local in path.curve.get_baked_points():
		var world := path.to_global(local)
		var flat := Vector2(world.x, world.z)
		if axis.point_count > 0 and flat.distance_squared_to(axis.get_point_position(axis.point_count - 1)) < 0.000001:
			continue
		axis.add_point(flat)
	return axis


func _install_integrated_grass() -> void:
	var meadow_shader := _terrain.get("grass_color_shader") as Shader
	var blades := _island_meadow_mesh()
	_terrain.set("grass_color_shader", ISLAND_MALIDO)
	for asset: Terrain3DMeshAsset in _terrain.assets.get_mesh_list():
		var palette := asset.material_override as ShaderMaterial
		if palette == null or palette.shader not in [meadow_shader, STOCK_ISLAND_GRASS]: continue
		var meadow_color: Color = palette.get_shader_parameter("grass_tint")
		var height: float = palette.get_shader_parameter("tuft_height")
		var spread: Vector2 = palette.get_shader_parameter("tuft_spread")
		var material := MALIDO.duplicate() as ShaderMaterial
		material.shader = ISLAND_MALIDO
		material.set_shader_parameter("top_color", meadow_color.lerp(Color(0.64, 0.73, 0.34), 0.25))
		material.set_shader_parameter("bottom_color", meadow_color.darkened(0.23))
		material.set_shader_parameter("blade_height_scale", height / 0.31)
		material.set_shader_parameter("blade_width_scale", clampf(spread.length() * 0.59, 0.78, 1.38))
		asset.scene_file = blades
		asset.material_override = material
		asset.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
		# Terrain3D culls a whole cell. Distant reduction happens per authored
		# placement in Malido, finishing before any cell reaches its cull range.
		asset.last_lod = 0
		asset.lod0_range = 138.0
		asset.fade_margin = 0.0
		_grass_materials.append(material)
		_grass_asset_ids.append(asset.id)
	process_frame.connect(_update_integrated_player)


func _update_integrated_player() -> void:
	var player := _island.get("_player") as Node3D
	if is_instance_valid(player):
		for material in _grass_materials:
			material.set_shader_parameter("player_position", player.global_position)

func _island_meadow_mesh() -> PackedScene:
	# Five separate tapered blades share a small footprint. The two faces
	# meet at the widest point and the point root cannot show a square edge.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 5:
		var azimuth: float = [0.20, 1.57, 2.83, 4.12, 5.37][blade]
		var heading := Vector3.RIGHT.rotated(Vector3.UP, azimuth)
		var width_axis := Vector3.UP.cross(heading)
		var root: Vector3 = heading * [0.018, 0.049, 0.040, 0.032, 0.055][blade] + Vector3.DOWN * 0.038
		var height: float = [0.42, 0.35, 0.39, 0.31, 0.34][blade]
		var half_width: float = [0.042, 0.034, 0.041, 0.034, 0.038][blade]
		var center := root + Vector3.UP * (height * 0.45) + heading * height * 0.18
		var tip := root + Vector3.UP * height + heading * height * 0.63
		var left := center - width_axis * half_width
		var right := center + width_axis * half_width
		var vertices := [root, left, right, left, tip, right]
		var uvs := [Vector2(0.5, 1), Vector2(0, 0.55), Vector2(1, 0.55),
			Vector2(0, 0.55), Vector2(0.5, 0), Vector2(1, 0.55)]
		for index in vertices.size():
			surface.set_normal(Vector3.UP)
			surface.set_uv(uvs[index])
			surface.add_vertex(vertices[index])
	var instance := MeshInstance3D.new()
	instance.name = "LOD0"
	instance.mesh = surface.commit()
	var packed := PackedScene.new()
	packed.pack(instance)
	instance.free()
	return packed


func _set_view(view: String, pan := 0.0) -> void:
	if view.begins_with("game-"):
		_game_camera.make_current()
		_terrain.set_camera(_game_camera)
		return
	var pose: Array = VIEWS[view]
	var target: Vector3 = pose[1]
	var offset: Vector3 = pose[0] - target
	_guide.position = target + offset.rotated(Vector3.UP, pan)
	_guide.look_at(target)
	_guide.fov = pose[2]
	_guide.projection = Camera3D.PROJECTION_ORTHOGONAL if view in ["grass-high", "grass-tiles", "coast-ortho"] else Camera3D.PROJECTION_PERSPECTIVE
	_guide.size = 79.0 if view == "grass-tiles" else (42.0 if view == "coast-ortho" else 34.0)
	_guide.make_current()
	_terrain.set_camera(_guide)


func _review_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.ctrl_pressed:
		return
	var code: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if code == KEY_F10 and _options.has("river-demo-optics"):
		_toggle_river_review()
		root.set_input_as_handled()
		return
	if code == KEY_F9 and _options.has("water-review-controls"):
		_toggle_sun_review()
		root.set_input_as_handled()
		return
	if code == KEY_F8 and _options.has("water-review-controls"):
		_toggle_river_wave_filter()
		root.set_input_as_handled()
		return
	if code != KEY_F11: return
	_view_index += 1
	if _view_index == VIEWS.size():
		_game_camera.make_current()
		_terrain.set_camera(_game_camera)
		_view_index = -1
	else:
		_set_view(VIEWS.keys()[_view_index])
	root.set_input_as_handled()


func _install_water_review_controls() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	if material == null: return
	var layer := CanvasLayer.new()
	layer.layer = 15
	_island.add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -24.0
	panel.offset_top = 18.0
	var content := VBoxContainer.new()
	panel.add_child(content)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	content.add_child(row)
	_river_review_button = Button.new()
	_river_review_button.tooltip_text = "Ctrl+F10 · разница видна только на реках"
	_river_review_button.disabled = material.get_shader_parameter("ember_river_optics_mask") == null
	_river_review_button.pressed.connect(_toggle_river_review)
	row.add_child(_river_review_button)
	_wave_review_button = Button.new()
	_wave_review_button.tooltip_text = "Ctrl+F8 · сравнить полосы на волне в реке"
	_wave_review_button.disabled = _river_review_button.disabled
	_wave_review_button.pressed.connect(_toggle_river_wave_filter)
	row.add_child(_wave_review_button)
	_sun_review_button = Button.new()
	_sun_review_button.tooltip_text = "Ctrl+F9 · сравнить чёткие и мягкие солнечные блики на всей воде"
	_sun_review_button.pressed.connect(_toggle_sun_review)
	row.add_child(_sun_review_button)
	if _options.has("flow-caustics"):
		_caustic_review_button = Button.new()
		_caustic_review_button.tooltip_text = "Сравнить движение светового рисунка на дне реки и канала"
		_caustic_review_button.pressed.connect(_toggle_caustic_review)
		row.add_child(_caustic_review_button)
	for view: String in SUN_VIEWS:
		var button := Button.new()
		button.text = SUN_VIEWS[view][2]
		if view == "river" and _options.has("river-unified-flow"):
			button.pressed.connect(_river_rework_view.bind(RIVER_BEND, 0.0))
		else:
			button.pressed.connect(_set_sun_view.bind(view))
		row.add_child(button)
	var back := Button.new()
	back.text = "Игровая камера"
	back.pressed.connect(_restore_review_camera)
	row.add_child(back)
	_dry_review_button = Button.new()
	_dry_review_button.text = "На сушу"
	_dry_review_button.pressed.connect(_return_review_party_to_land)
	row.add_child(_dry_review_button)
	_sun_controls = HBoxContainer.new()
	_sun_controls.add_theme_constant_override("separation", 14)
	content.add_child(_sun_controls)
	_add_glint_slider(material, &"ember_glint_coverage", "Размер бликов", 0.20,
		"Меньшее пятно солнечного блика даёт более чёткий край")
	_add_glint_slider(material, &"ember_glint_crest_bias", "К гребням", 1.0,
		"При высоком значении блики чаще остаются на поднятых частях волн")
	var look_button := Button.new()
	look_button.name = "NatureLook"
	look_button.text = "Вода и свет"
	look_button.toggle_mode = true
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	content.add_child(actions)
	actions.add_child(look_button)
	var canopy_button := Button.new()
	canopy_button.name = "CanopyView"
	canopy_button.text = "Под дубом"
	canopy_button.pressed.connect(_view_canopy)
	actions.add_child(canopy_button)
	_float_button = Button.new()
	_float_button.name = "FloatProps"
	_float_button.text = "Пустить поплавки"
	_float_button.pressed.connect(_toggle_floating_props)
	actions.add_child(_float_button)
	_push_float_button = Button.new()
	_push_float_button.name = "PushFloatProps"
	_push_float_button.text = "Подтолкнуть"
	_push_float_button.disabled = true
	_push_float_button.pressed.connect(_push_floating_props)
	actions.add_child(_push_float_button)
	_look_controls = LookControls.new()
	layer.add_child(_look_controls)
	_look_controls.water_applied.connect(func() -> void:
		for key: String in ["ember_glint_coverage", "ember_glint_crest_bias"]:
			var slider := _sun_controls.get_node(key) as HSlider
			slider.value = material.get_shader_parameter(key))
	_look_controls.setup(_water.map, material)
	look_button.toggled.connect(func(open: bool) -> void: _look_controls.visible = open)
	_update_water_review_labels(material)


func _add_glint_slider(material: ShaderMaterial, parameter: StringName, caption: String,
	default_value: float, description: String) -> void:
	var label := Label.new()
	_sun_controls.add_child(label)
	var slider := HSlider.new()
	slider.name = parameter
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = default_value
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = description
	slider.custom_minimum_size.x = 102
	material.set_shader_parameter(parameter, slider.value)
	label.text = "%s %d%%" % [caption, roundi(slider.value * 100.0)]
	slider.value_changed.connect(func(value: float) -> void:
		material.set_shader_parameter(parameter, value)
		label.text = "%s %d%%" % [caption, roundi(value * 100.0)]
		if is_instance_valid(_look_controls):
			_look_controls.refresh_water_fields())
	_sun_controls.add_child(slider)


func _view_canopy() -> void:
	var tree := _island.get_node("Map/Props/Island_Oak_08") as Node3D
	var sun: DirectionalLight3D = _water.map.world_sun_node()
	var direction := sun.global_basis.z
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	var sideways := Vector3.UP.cross(forward)
	var eye := tree.global_position - forward * 6.4 + sideways * 4.7
	eye.y = maxf(tree.global_position.y, _terrain.data.get_surface_height(eye)) + 1.65
	_guide.position = eye
	_guide.look_at(tree.global_position + Vector3.UP * 2.45)
	_guide.fov = 53.0
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.make_current()
	_terrain.set_camera(_guide)


func _toggle_floating_props() -> void:
	if not _floating_props.is_empty():
		for body in _floating_props: body.queue_free()
		_floating_props.clear()
		_float_button.text = "Пустить поплавки"
		_push_float_button.disabled = true
		return

	var first := Vector3.INF
	var second := Vector3.INF
	for center: Vector2 in [Vector2(158.5, 151.7), Vector2(125.1, 131.8), Vector2(142.0, 142.0), Vector2(77.0, 76.0)]:
		first = _float_spawn_point(center)
		if not first.is_finite(): continue
		second = _float_spawn_point(Vector2(first.x, first.z) + Vector2(1.0, 1.6), first)
		if second.is_finite(): break
	if not first.is_finite() or not second.is_finite():
		_float_button.text = "Уровень воды пока низкий · повторить"
		return
	_spawn_float("Бревно", load(FLOAT_LOG), first, 1.36, 5.0)
	_spawn_float("Бочка", load(FLOAT_BARREL), second, 0.95, 7.0)
	_float_button.text = "Убрать поплавки"
	_push_float_button.disabled = false
	var center := (first + second) * 0.5
	var eye := center + Vector3(3.2, 2.8, -3.4)
	eye.y = maxf(eye.y, _terrain.data.get_surface_height(eye) + 1.1)
	_guide.position = eye
	_guide.look_at(center)
	_guide.fov = 49.0
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.make_current()
	_terrain.set_camera(_guide)


func _float_spawn_point(center: Vector2, excluded := Vector3.INF) -> Vector3:
	var closest := Vector3.INF
	var best := INF
	for x in range(-5, 6):
		for z in range(-5, 6):
			var flat := center + Vector2(x, z) * 0.35
			if excluded.is_finite() and flat.distance_to(Vector2(excluded.x, excluded.z)) < 1.55: continue
			var sample: Vector4 = _runoff.sample_at(flat)
			if sample.x < 0.31: continue
			var point := Vector3(flat.x, 0.0, flat.y)
			var surface: float = _runoff.surface_at(point)
			if not is_finite(surface): continue
			var score := flat.distance_squared_to(center) - minf(Vector2(sample.y, sample.z).length(), 0.6)
			if score >= best: continue
			best = score
			closest = Vector3(point.x, surface + 0.40, point.z)
	return closest


func _spawn_float(label: String, mesh_scene: PackedScene, position: Vector3,
		size_scale: float, body_mass: float) -> void:
	var body := WaterFloat.new()
	body.name = label
	body.setup(_runoff, mesh_scene, size_scale, body_mass)
	body.position = position
	_island.add_child(body)
	_floating_props.append(body)


func _push_floating_props() -> void:
	for body in _floating_props:
		var point := Vector2(body.global_position.x, body.global_position.z)
		var water: Vector4 = _runoff.sample_at(point)
		var downstream := Vector3(water.y, 0.0, water.z)
		downstream = downstream.normalized() if downstream.length_squared() > 0.01 else Vector3(0.45, 0.0, 0.89)
		body.apply_impulse(downstream * body.mass * 1.2, Vector3(0.0, body.hull.y * 0.30, 0.0))


func _restore_review_camera() -> void:
	_view_index = -1
	_game_camera.make_current()
	_terrain.set_camera(_game_camera)


func _return_review_party_to_land() -> void:
	var player := _island.get("_player") as CharacterBody3D
	var progress: EmberExploreState = _island.call("_progress")
	if not is_instance_valid(player) or progress == null or progress.combat_party_locked: return
	_island.call("_recover_fallen_character", player)
	player.reset_physics_interpolation()
	_restore_review_camera()


func _toggle_river_review() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	if material == null or material.get_shader_parameter("ember_river_optics_mask") == null: return
	var enabled: bool = material.get_shader_parameter("ember_river_demo_optics")
	material.set_shader_parameter("ember_river_demo_optics", not enabled)
	print("NATURE_OPTICS demo-style river=", not enabled)
	_update_water_review_labels(material)


func _toggle_sun_review() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	if material == null: return
	var enabled: bool = material.get_shader_parameter("ember_drawn_sun_glints") == true
	_set_native_sun_mode(material, not enabled)
	print("NATURE_OPTICS drawn sun glints=", not enabled)
	_update_water_review_labels(material)


func _set_native_sun_mode(material: ShaderMaterial, clear: bool) -> void:
	material.set_shader_parameter("ember_drawn_sun_glints", clear)


func _toggle_caustic_review() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	if material == null: return
	var enabled: bool = material.get_shader_parameter("ember_caustic_flow") == true
	material.set_shader_parameter("ember_caustic_flow", not enabled)
	_update_water_review_labels(material)


func _toggle_river_wave_filter() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	if material == null or material.get_shader_parameter("ember_river_optics_mask") == null: return
	if _options.has("river-unified-flow"):
		var enabled: bool = material.get_shader_parameter("ember_river_continuous_flow") == true
		material.set_shader_parameter("ember_river_continuous_flow", not enabled)
		_update_water_review_labels(material)
		return
	var enabled: bool = material.get_shader_parameter("ember_river_wave_filter")
	material.set_shader_parameter("ember_river_wave_filter", not enabled)
	print("NATURE_OPTICS river wave filter=", not enabled)
	_update_water_review_labels(material)


func _update_water_review_labels(material: ShaderMaterial) -> void:
	if _river_review_button != null:
		_river_review_button.text = "Река · оптика демо" if material.get_shader_parameter("ember_river_demo_optics") else "Река · прежняя оптика"
	if _sun_review_button != null:
		var clear: bool = material.get_shader_parameter("ember_drawn_sun_glints") == true
		_sun_review_button.text = "Солнце · чёткие" if clear else "Солнце · мягкие"
		_sun_controls.visible = clear
	if _caustic_review_button != null:
		var moving: bool = material.get_shader_parameter("ember_caustic_flow") == true
		_caustic_review_button.text = "Каустика · по потоку" if moving else "Каустика · прежняя"
	if _wave_review_button != null:
		if _options.has("river-unified-flow"):
			var continuous_flow: bool = material.get_shader_parameter("ember_river_continuous_flow") == true
			_wave_review_button.text = "Течение · общее" if continuous_flow else "Течение · прежнее"
			_wave_review_button.tooltip_text = "Ctrl+F8 · сравнить течение на том же ракурсе"
		else:
			_wave_review_button.text = "Река · плавные волны" if material.get_shader_parameter("ember_river_wave_filter") else "Река · прежние волны"


func _place_party(position: Vector3) -> void:
	var player := _island.get("_player") as CharacterBody3D
	player.global_position = position
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	var followers: Node = _island.get("_party_followers")
	followers.reset_to_leader()


func _stage_party(view: String) -> void:
	var point := Vector3.INF
	match view:
		"lake-party", "game-lake":
			point = Vector3(85.1, 0.0, 79.0)
		"bridge":
			_place_party(Vector3(143.25, 3.42, 146.97))
		"river-detail":
			point = Vector3(160.1, 0.0, 151.1)
		"river-join":
			point = Vector3(140.1, 0.0, 139.8)
		"canal-detail":
			point = Vector3(125.2, 0.0, 126.6)
		"grass-near", "meadow", "game-meadow":
			point = Vector3(165.4, 0.0, 92.4)
	if point.is_finite():
		point.y = _terrain.data.get_surface_height(point) + 0.06
		_place_party(point)
	if view.begins_with("game-"):
		var player := _island.get("_player") as EmberPlayer
		var state := player.camera_rig.exploration_view_snapshot()
		state.view = EmberFollowCamera.View.REAR
		state.rearYaw = 0.56
		player.camera_rig.restore_exploration_view(state)


func _verify_contacts(expect_contact := true) -> bool:
	var player := _island.get("_player") as CharacterBody3D
	_runoff.sample_now()
	await create_timer(0.7).timeout
	var shallows := Vector3.INF
	var best_score := INF
	for x in range(72, 88):
		for z in range(72, 83):
			var point := Vector3(x, 0.0, z)
			var ground := _terrain.data.get_surface_height(point)
			var depth: float = _runoff.surface_at(point) - ground
			var next_depth: Vector4 = _runoff.sample_at(Vector2(x, z - 1))
			if depth > 0.18 and depth < 0.7 and next_depth.x > 0.16 and next_depth.x < 0.95:
				var score := absf(depth - 0.46) + absf(x - 80.0) * 0.03
				if score < best_score:
					best_score = score
					shallows = Vector3(x, ground + 0.05, z)
	if not shallows.is_finite():
		printerr("UPSTREAM_FAIL no contact shallows")
		return false

	_place_party(shallows)
	await create_timer(0.35).timeout
	print("UPSTREAM_CONTACT_START player=", player.get_path(), " water_processing=", _water.is_physics_processing(),
		" scene=", _water.map.get_parent().get_path(), " wet=", _runoff.surface_at(player.global_position),
		" position=", player.global_position, " registrants=", get_nodes_in_group(&"ember_water_contacts").size())
	var beginning: float = _runoff.simulated_seconds
	var player_pressure := 0.0
	Input.action_press("move_north")
	for frame in 36:
		await physics_frame
		var pressure: Vector3 = _runoff.get("_contact")
		player_pressure = maxf(player_pressure, pressure.z)
	Input.action_release("move_north")
	var travel := player.global_position.distance_to(shallows)

	var parent := _island.get_node("Map/Props")
	var prop := Node3D.new()
	prop.name = "UpstreamContactFixture"
	parent.add_child(prop)
	prop.global_position = Vector3(shallows.x, _runoff.surface_at(shallows) - 0.10, shallows.z)
	var contact := EmberWaterContact3D.new()
	prop.add_child(contact)
	await create_timer(0.35).timeout
	_place_party(Vector3(177.5, 3.10, 101))
	var object_pressure := 0.0
	var maximum_speed := 0.0
	var motion := create_tween()
	motion.tween_property(prop, "position:z", prop.position.z - 0.7, 0.42)
	for frame in 34:
		await physics_frame
		maximum_speed = maxf(maximum_speed, contact.surface_motion_speed())
		var pressure: Vector3 = _runoff.get("_contact")
		object_pressure = maxf(object_pressure, pressure.z)
	print("UPSTREAM_CONTACT_OBJECT speed=", maximum_speed, " wet=", _runoff.surface_at(prop.global_position),
		" position=", prop.global_position, " visible=", prop.is_visible_in_tree())
	prop.queue_free()
	var advanced: float = _runoff.simulated_seconds - beginning
	var contact_measured := player_pressure > 0.0 and object_pressure > 0.0
	var no_contact_measured := player_pressure == 0.0 and object_pressure == 0.0
	var passed := (contact_measured if expect_contact else no_contact_measured) and travel > 0.1 and advanced > 0.1
	print("UPSTREAM_CONTACT ", "PASS" if passed else "FAIL", " enabled=", expect_contact, " travel=", travel,
		" player_pressure=", player_pressure, " object_pressure=", object_pressure, " advanced=", advanced,
		" diagnostics=", _runoff.diagnostics())
	return passed


func _record_motion() -> void:
	var home := str(_options["out"]).path_join("motion")
	var views := str(_options["motion"]).split(",", false)
	for view in views:
		var folder := home.path_join(view)
		DirAccess.make_dir_recursive_absolute(folder)
		_stage_party(view)
		for frame in 36:
			var pan := lerpf(-0.2, 0.24, float(frame) / 35.0) if view == "bridge" else 0.0
			_set_view(view, pan)
			await create_timer(1.0 / 15.0).timeout
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			image.save_png(folder.path_join("%03d.png" % frame))


func _debug_snapshot(folder: String, key: String) -> void:
	for frame in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(key + ".png"))


func _sample_review_click(control: Control, horizontal := 0.5) -> void:
	var pointer := InputEventMouseMotion.new()
	var bounds := control.get_global_rect()
	pointer.position = bounds.position + bounds.size * Vector2(horizontal, 0.5)
	root.push_input(pointer, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.position = pointer.position
		root.push_input(event, true)
		await process_frame


func _set_sun_view(view: String) -> bool:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var sun: Vector3 = material.get_shader_parameter("runoff_sun_direction")
	var point: Vector2 = SUN_VIEWS[view][0]
	var center := Vector3(point.x, 0.0, point.y)
	match view:
		"lake": center.y = _runoff.source_level
		"sea": center.y = _runoff.sea_level
		_: center.y = _runoff.surface_at(center)
	if not is_finite(center.y):
		push_warning("NATURE_SUN wet center unavailable: " + view)
		return false
	var distance: float = SUN_VIEWS[view][1]
	var camera := center + Vector3(-sun.x, sun.y, -sun.z) * distance
	camera.y = maxf(camera.y, _terrain.data.get_surface_height(camera) + 1.2)
	_guide.position = camera
	_guide.look_at(center)
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.fov = 57.0
	_guide.make_current()
	_terrain.set_camera(_guide)
	print("NATURE_SUN camera=", camera, " center=", center, " sun=", sun,
		" color=", material.get_shader_parameter("runoff_sun"))
	return true


func _record_sun_glint_review() -> bool:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var reference := ISLAND_SSR
	if _options.has("sun-reference"):
		var reference_code := FileAccess.get_file_as_string(str(_options["sun-reference"]))
		if reference_code.is_empty():
			push_error("NATURE_SUN reference shader is missing")
			return false
		reference = Shader.new()
		reference.code = reference_code
	_runoff.active = false
	_water.set_physics_process(false)
	_install_water_review_controls()
	var panel := _sun_controls.get_parent().get_parent() as Control
	_set_native_sun_mode(material, false)
	_update_water_review_labels(material)
	await process_frame
	await _sample_review_click(_sun_review_button)
	var click_on: bool = material.get_shader_parameter("ember_drawn_sun_glints") and _sun_controls.visible
	var sliders_pass := true
	for control in _sun_controls.get_children():
		if control is not HSlider: continue
		var before: float = material.get_shader_parameter(control.name)
		await _sample_review_click(control, 0.62)
		var after: float = material.get_shader_parameter(control.name)
		sliders_pass = sliders_pass and absf(0.62 - after) < 0.12 and absf(after - before) > 0.05
		print("NATURE_SUN slider ", control.name, " ", before, " → ", after)
		control.value = before
	await _sample_review_click(_sun_review_button)
	var click_off: bool = not material.get_shader_parameter("ember_drawn_sun_glints") and not _sun_controls.visible
	await _sample_review_click(_sun_review_button)
	await _debug_snapshot(folder, "controls")
	panel.hide()

	var variants := {"before": reference, "toon": ISLAND_SSR}
	var view_rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view_rid, true)
	var capture_cap := Engine.max_fps
	var csv := FileAccess.open(folder.path_join("frames.csv"), FileAccess.WRITE)
	csv.store_line("view,mode,round,wall_us,gpu_us")
	for view: String in SUN_VIEWS:
		if not _set_sun_view(view): return false
		await create_timer(0.45).timeout
		for i in 10:
			material.set_shader_parameter("ember_river_probe_time", 445.0 + i * 0.15)
			for mode: String in variants:
				material.shader = variants[mode]
				material.set_shader_parameter("ember_drawn_sun_glints", material.shader != ISLAND_SSR)
				await _debug_snapshot(folder, "%s-%02d-%s" % [view, i, mode])
		material.set_shader_parameter("ember_river_probe_time", -1.0)
		Engine.max_fps = 0
		for lap in 2:
			var order := variants.keys()
			if lap == 1: order.reverse()
			for mode: String in order:
				material.shader = variants[mode]
				material.set_shader_parameter("ember_drawn_sun_glints", material.shader != ISLAND_SSR)
				await create_timer(0.4).timeout
				var previous := Time.get_ticks_usec()
				for frame in 125:
					await process_frame
					var now := Time.get_ticks_usec()
					var gpu := RenderingServer.viewport_get_measured_render_time_gpu(view_rid)
					csv.store_csv_line(PackedStringArray([view, mode, str(lap), str(now - previous), str(gpu * 1000.0)]))
					previous = now
		Engine.max_fps = capture_cap
		print("NATURE_SUN view=", view, " size=", root.size)
	csv.close()
	print("NATURE_SUN checks on=", click_on, " off=", click_off, " sliders=", sliders_pass)
	return click_on and click_off and sliders_pass


func _record_water_surface_review() -> bool:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	var source := FileAccess.get_file_as_string(str(_options.get("sun-reference", "")))
	if source.is_empty():
		push_error("NATURE_WATER previous shader is missing")
		return false
	source = source.replace("render_mode depth_draw_always;", "render_mode depth_draw_always, specular_toon;")
	var previous := Shader.new()
	previous.code = source
	var fixed_anchor := Shader.new()
	if not _set_sun_view("sea"): return false
	var sea_camera := _guide.global_transform
	var coast_camera := sea_camera.origin
	fixed_anchor.code = source.replace("CAMERA_POSITION_WORLD.xz", "vec2(%f, %f)" % [coast_camera.x, coast_camera.z])
	_runoff.active = false
	_water.set_physics_process(false)
	material.set_shader_parameter("ember_glint_coverage", 0.20)
	material.set_shader_parameter("ember_glint_crest_bias", 1.0)
	print("NATURE_WATER glints=", material.get_shader_parameter("ember_glint_coverage"),
		" crests=", material.get_shader_parameter("ember_glint_crest_bias"), " size=", root.size)
	var modes := {"before": previous, "after": stock}
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var capture_cap := Engine.max_fps
	var csv := FileAccess.open(folder.path_join("frames.csv"), FileAccess.WRITE)
	csv.store_line("view,mode,round,wall_us,gpu_us")
	for view: String in ["lake", "river", "canal", "sea", "sea-sweep"]:
		if view != "sea-sweep" and not _set_sun_view(view): return false
		var count := 22 if view == "sea-sweep" else 10
		for i in count:
			if view == "sea-sweep":
				_guide.global_transform = sea_camera
				var towards := -_guide.global_basis.z
				towards.y = 0.0
				_guide.global_position += towards.normalized() * lerpf(0.0, 18.0, float(i) / float(count - 1))
			material.set_shader_parameter("ember_river_probe_time", 445.0 + i * 0.13)
			for mode: String in modes:
				material.shader = modes[mode]
				await _debug_snapshot(folder, "%s-%02d-%s" % [view, i, mode])
			if view == "sea-sweep" and i in [0, 10, 21]:
				material.shader = fixed_anchor
				await _debug_snapshot(folder, "%s-%02d-fixed-fade-anchor" % [view, i])
		if view == "sea-sweep": continue
		material.set_shader_parameter("ember_river_probe_time", -1.0)
		Engine.max_fps = 0
		for lap in 2:
			var order := modes.keys()
			if lap == 1: order.reverse()
			for mode: String in order:
				material.shader = modes[mode]
				await create_timer(0.35).timeout
				var last := Time.get_ticks_usec()
				for frame in 110:
					await process_frame
					var now := Time.get_ticks_usec()
					var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
					csv.store_csv_line(PackedStringArray([view, mode, str(lap), str(now - last), str(gpu * 1000.0)]))
					last = now
		Engine.max_fps = capture_cap
		print("NATURE_WATER complete view=", view)
	csv.close()
	material.shader = stock
	return true


func _record_canal_flow_review() -> bool:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	_water.set_physics_process(false)
	_runoff.active = false
	_runoff.set_process(false)
	_install_water_review_controls()
	if _caustic_review_button == null: return false
	await process_frame
	await _sample_review_click(_caustic_review_button)
	var old_clicked: bool = material.get_shader_parameter("ember_caustic_flow") == false
	await _sample_review_click(_caustic_review_button)
	var new_clicked: bool = material.get_shader_parameter("ember_caustic_flow") == true
	(_sun_controls.get_parent().get_parent() as Control).hide()

	var atlas_texture := material.get_shader_parameter("ember_river_optics_mask") as ImageTexture
	var atlas := atlas_texture.get_image()
	var canal_site := Vector2(125.1, 131.8)
	var check_uv: Vector2 = _runoff.section_uv(canal_site)
	var sample := atlas.get_pixelv(Vector2i(check_uv * Vector2(atlas.get_size())))
	var heading := Vector2(sample.b, sample.a)
	print("NATURE_CANAL station=", sample.g, " heading=", heading, " size=", root.size)
	var flow_present := heading.length() > 0.9 and sample.g > 0.0
	var bottom_view := Shader.new()
	bottom_view.code = stock.code.replace("water_color += ember_bottom_light(vertex_uv, bed, raw_travel, moving_focus);",
		"water_color = ember_bottom_light(vertex_uv, bed, raw_travel, moving_focus) * 3.2;") \
		.replace("ALBEDO.rgb = mix(water_color, border_color, foam);", "ALBEDO = vec3(0.0); EMISSION = water_color;")
	var views := ["canal", "canal-bed", "river", "lake", "sea"]
	for view: String in views:
		if view == "canal-bed":
			_river_rework_view(Vector2(116.9, 131.7), 0.0)
			material.shader = bottom_view
		else:
			if not _set_sun_view(view): return false
		var count := 16 if view in ["canal", "canal-bed", "river"] else 1
		for i in count:
			var age := float(i) * 0.13
			material.set_shader_parameter("ember_river_probe_time", 445.0 + age)
			material.set_shader_parameter("runoff_caustic_time", 24.0 + age)
			for enabled in [false, true]:
				material.set_shader_parameter("ember_river_continuous_flow", enabled or view == "river")
				material.set_shader_parameter("ember_caustic_flow", enabled)
				await _debug_snapshot(folder, "%s-%02d-%s" % [view, i, "after" if enabled else "before"])
		material.shader = stock
		print("NATURE_CANAL captured=", view, " phases=", count)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	_set_sun_view("canal")
	material.set_shader_parameter("ember_river_probe_time", -1.0)
	Engine.max_fps = 0
	var csv := FileAccess.open(folder.path_join("frames.csv"), FileAccess.WRITE)
	csv.store_line("mode,round,wall_us,gpu_us")
	for lap in 2:
		for enabled in ([false, true] if lap == 0 else [true, false]):
			material.set_shader_parameter("ember_river_continuous_flow", enabled)
			material.set_shader_parameter("ember_caustic_flow", enabled)
			await create_timer(0.4).timeout
			var last := Time.get_ticks_usec()
			for i in 120:
				await process_frame
				var now := Time.get_ticks_usec()
				var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
				csv.store_csv_line(PackedStringArray([str(enabled), str(lap), str(now - last), str(gpu * 1000.0)]))
				last = now
	csv.close()
	print("NATURE_CANAL controls=", old_clicked and new_clicked, " route=", flow_present)
	return old_clicked and new_clicked and flow_present


func _coast_color_view(view: String, pan := 0.0) -> void:
	var target := Vector3(196.5, 0.0, 156.0)
	var offset := Vector3(-2.7, 3.2, -2.25)
	match view:
		"waterline":
			target = Vector3(195.8, 0.0, 158.3)
			offset = Vector3(-3.45, 1.8, -2.7)
		"horizon":
			target = Vector3(208.0, 1.15, 164.5)
			offset = Vector3(-15.9, 0.55, -8.5)
	_guide.position = target + offset.rotated(Vector3.UP, pan)
	_guide.look_at(target)
	_guide.fov = 49.0
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.make_current()
	_terrain.set_camera(_guide)


func _record_coast_color_review() -> bool:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	var source := FileAccess.get_file_as_string(str(_options.get("coast-reference", "")))
	if source.is_empty():
		push_error("NATURE_COAST previous shader is missing")
		return false
	var previous := Shader.new()
	previous.code = source.replace("render_mode depth_draw_always;", "render_mode depth_draw_always, specular_toon;")
	var without_water := Shader.new()
	without_water.code = stock.code.replace("if (wet_depth <= 0.0) discard;", "if (wet_depth < 1000.0) discard;")
	var map: EmberMapLoader = _water.map
	var day_horizon: Color = material.get_shader_parameter("runoff_sky_horizon")
	var day_zenith: Color = material.get_shader_parameter("runoff_sky_zenith")
	_water.set_physics_process(false)
	_runoff.active = false
	var party := Vector3(194.1, 0.0, 157.2)
	party.y = _terrain.data.get_surface_height(party) + 0.03
	_place_party(party)
	var modes := {"before": previous, "after": stock}
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var capture_cap := Engine.max_fps
	var csv := FileAccess.open(folder.path_join("frames.csv"), FileAccess.WRITE)
	csv.store_line("light,mode,round,wall_us,gpu_us")
	var palette_ok := true
	for light_pass in 3:
		var light := 0 if light_pass == 1 else 1
		material.shader = stock
		map.apply_world_light(light)
		await create_timer(0.5).timeout
		var sky: Material = map.world_environment_node().environment.sky.sky_material
		var horizon: Color = sky.get("sky_horizon_color")
		var zenith: Color = sky.get("sky_top_color")
		var live_horizon: Color = material.get_shader_parameter("runoff_sky_horizon")
		var live_zenith: Color = material.get_shader_parameter("runoff_sky_zenith")
		palette_ok = palette_ok and live_horizon.is_equal_approx(horizon) and live_zenith.is_equal_approx(zenith)
		print("NATURE_COAST sky profile=", light, " sky=", horizon, " water=", live_horizon, " verified=", palette_ok)
		if light_pass == 2: break
		for mode: String in modes:
			material.shader = modes[mode]
			material.set_shader_parameter("runoff_sky_horizon", day_horizon if mode == "before" else horizon)
			material.set_shader_parameter("runoff_sky_zenith", day_zenith if mode == "before" else zenith)
			for view in ["close", "waterline", "horizon"]:
				var count := 16 if (view == "close" and light == 1) or (view == "horizon" and light == 0) else 1
				material.set_shader_parameter("ember_glint_coverage", 0.85 if view == "close" else 0.20)
				material.set_shader_parameter("ember_glint_crest_bias", 0.25 if view == "close" else 1.0)
				for i in count:
					var pan := lerpf(0.0, -0.22, float(i) / float(maxi(count - 1, 1)))
					_coast_color_view(view, pan)
					material.set_shader_parameter("ember_river_probe_time", 445.0 + i * 0.13)
					await _debug_snapshot(folder, "%d-%s-%02d-%s" % [light, view, i, mode])
		material.set_shader_parameter("ember_river_probe_time", -1.0)
		_coast_color_view("waterline")
		Engine.max_fps = 0
		for lap in 2:
			var order := modes.keys()
			if lap == 1: order.reverse()
			for mode: String in order:
				material.shader = modes[mode]
				material.set_shader_parameter("runoff_sky_horizon", day_horizon if mode == "before" else horizon)
				material.set_shader_parameter("runoff_sky_zenith", day_zenith if mode == "before" else zenith)
				await create_timer(0.45).timeout
				var last := Time.get_ticks_usec()
				for frame in 110:
					await process_frame
					var now := Time.get_ticks_usec()
					var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
					csv.store_csv_line(PackedStringArray([str(light), mode, str(lap), str(now - last), str(gpu * 1000.0)]))
					last = now
		Engine.max_fps = capture_cap
		print("NATURE_COAST captured light=", light)
	csv.close()
	material.shader = without_water
	_coast_color_view("close")
	await _debug_snapshot(folder, "1-close-terrain")
	material.shader = stock
	return palette_ok and root.size == Vector2i(2560, 1440)


func _upper_river_review_camera(near_z: float, side: float, sun_azimuth := NAN) -> Vector3:
	var center := Vector3(79.0, 0.0, near_z)
	var level: float = _runoff.surface_at(center)
	if not is_finite(level):
		level = _terrain.data.get_surface_height(center) + 0.45
	center.y = level
	var camera := center + Vector3(side * 3.2, 2.4, -1.65)
	if is_finite(sun_azimuth):
		var material: ShaderMaterial = _runoff.get("_upstream_material")
		var light: Vector3 = material.get_shader_parameter("runoff_sun_direction")
		# View the same glancing sunlight that reveals the deformed ripples.
		var specular_view := Vector3(-light.x, light.y, -light.z).rotated(Vector3.UP, sun_azimuth)
		camera = center + specular_view * 4.65
		print("NATURE_ZIGZAG sun=", light, " azimuth_offset=", sun_azimuth)
	camera.y = maxf(camera.y, _terrain.data.get_surface_height(camera) + 0.8)
	_guide.position = camera
	_guide.look_at(center)
	_guide.fov = 52.0
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.make_current()
	_terrain.set_camera(_guide)
	print("NATURE_ZIGZAG view river_1 point=", center, " camera=", camera)
	return center


func _river_rework_view(site: Vector2, pan: float) -> void:
	var center := Vector3(site.x, 0.0, site.y)
	center.y = _runoff.surface_at(center)
	if not is_finite(center.y):
		center.y = _terrain.data.get_surface_height(center) + 0.3
	_guide.position = center + Vector3(2.5, 3.8, -4.7).rotated(Vector3.UP, pan)
	_guide.look_at(center)
	_guide.fov = 52.0
	_guide.projection = Camera3D.PROJECTION_PERSPECTIVE
	_guide.make_current()
	_terrain.set_camera(_guide)


func _record_river_rework_review() -> bool:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	_water.set_physics_process(false)
	_runoff.sample_now()
	_runoff.active = false
	var camera_sites := {
		"bend": RIVER_BEND,
		"upper": Vector2(79.0, 98.0),
		"lower": Vector2(158.5, 152.8),
	}
	if _options.has("river-compare"):
		return await _compare_river_flow(folder, material, camera_sites)
	var mask := Shader.new()
	mask.code = stock.code.replace("ALBEDO.rgb = mix(water_color, border_color, foam);",
		"ALBEDO.rgb = mix(vec3(0.65, 0.20, 0.12), vec3(0.08, 0.55, 0.24), river_mask);")
	for view: String in camera_sites:
		_river_rework_view(camera_sites[view], 0.0)
		material.set_shader_parameter("ember_river_probe_time", 445.0)
		for probe in [0, 1, 2, 3, 5, 6]:
			material.set_shader_parameter("ember_river_wave_probe", probe)
			await _debug_snapshot(folder, "%s-probe-%d" % [view, probe])
		material.set_shader_parameter("ember_river_wave_probe", 0)
		material.shader = mask
		await _debug_snapshot(folder, view + "-mask")
		material.shader = stock
		print("NATURE_RIVER_REWORK diagnostic=", view, " site=", camera_sites[view], " size=", root.size)
	return true


func _compare_river_flow(folder: String, material: ShaderMaterial, sites: Dictionary) -> bool:
	_install_water_review_controls()
	var panel := _sun_controls.get_parent().get_parent() as Control
	await process_frame
	await _sample_review_click(_wave_review_button)
	var clicked_old: bool = material.get_shader_parameter("ember_river_continuous_flow") == false
	await _sample_review_click(_wave_review_button)
	var clicked_new: bool = material.get_shader_parameter("ember_river_continuous_flow") == true
	panel.hide()
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var csv := FileAccess.open(folder.path_join("frames.csv"), FileAccess.WRITE)
	csv.store_line("view,mode,round,wall_us,gpu_us")
	var cap := Engine.max_fps
	var controls := ["lake", "canal", "sea"]
	for view: String in ["bend", "upper", "lower", "lake", "canal", "sea"]:
		var unaffected := view in controls
		var count := 2 if unaffected else 12
		for i in count:
			if unaffected:
				if not _set_sun_view(view): return false
			else:
				_river_rework_view(sites[view], lerpf(-0.09, 0.18, float(i) / float(count - 1)))
			material.set_shader_parameter("ember_river_probe_time", 445.0 + i * 0.13)
			for mode in [0, 1]:
				material.set_shader_parameter("ember_river_continuous_flow", mode == 1)
				await _debug_snapshot(folder, "%s-%02d-%d" % [view, i, mode])
		if unaffected: continue
		_river_rework_view(sites[view], 0.0)
		material.set_shader_parameter("ember_river_probe_time", -1.0)
		Engine.max_fps = 0
		for lap in 2:
			for mode in ([0, 1] if lap == 0 else [1, 0]):
				material.set_shader_parameter("ember_river_continuous_flow", mode == 1)
				await create_timer(0.35).timeout
				var last := Time.get_ticks_usec()
				for frame in 110:
					await process_frame
					var now := Time.get_ticks_usec()
					var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
					csv.store_csv_line(PackedStringArray([view, str(mode), str(lap), str(now - last), str(gpu * 1000.0)]))
					last = now
		Engine.max_fps = cap
		print("NATURE_RIVER_REWORK motion=", view, " poses=", count)
	csv.close()

	# Drive the existing solver from a real wet point and record the changed
	# current through the same shared material.
	var point: Vector2 = sites.bend
	var world := Vector3(point.x, 0.0, point.y)
	world.y = _runoff.surface_at(world) - 0.10
	var sim_before: float = _runoff.simulated_seconds
	var affected: bool = _runoff.disturb(world, 3.2)
	_river_rework_view(point, 0.0)
	material.set_shader_parameter("ember_river_continuous_flow", true)
	for i in 10:
		_runoff.active = true
		await process_frame
		await process_frame
		_runoff.active = false
		await _debug_snapshot(folder, "bend-contact-%02d" % i)
	var advanced: bool = _runoff.simulated_seconds > sim_before
	print("NATURE_RIVER_REWORK controls=", clicked_old and clicked_new,
		" solver_contact=", affected, " advanced=", advanced, " viewport=", root.size)
	return clicked_old and clicked_new and affected and advanced


func _record_river_zigzag_review() -> void:
	# Start near the position saved after the author's images, on river_1.
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	_water.set_physics_process(false)
	_runoff.sample_now()
	_runoff.active = false
	await create_timer(0.7).timeout
	var contact: Vector3
	var sites := [90.0, 94.0, 98.0, 102.0, 105.0]
	_place_party(Vector3(77.9, _terrain.data.get_surface_height(Vector3(77.9, 0.0, 100.2)) + 0.08, 100.2))
	for site: float in sites:
		for angle in [-0.16, 0.15]:
			contact = _upper_river_review_camera(site, -1.0, angle)
			var key := "%04.1f-%s" % [site, "sun-left" if angle < 0 else "sun-right"]
			material.set_shader_parameter("ember_river_demo_optics", true)
			material.set_shader_parameter("ember_river_wave_filter", true)
			material.set_shader_parameter("ember_river_probe_time", 445.0)
			for patch in [false, true]:
				material.set_shader_parameter("ember_river_stable_flow", patch)
				await _debug_snapshot(folder, key + ("-fixed" if patch else "-old"))
	# Reproduce the time-dependent failure and then advance a real contact
	# through the open river. Both renders use the same frozen solver step.
	for site in [90.0, 98.0, 105.0]:
		contact = _upper_river_review_camera(site, -1.0, 0.0)
		var key := "%04.1f" % site
		material.set_shader_parameter("ember_river_stable_flow", false)
		material.set_shader_parameter("ember_river_probe_time", 20.0)
		await _debug_snapshot(folder, key + "-early")
		material.set_shader_parameter("ember_river_probe_time", 445.0)
		await _debug_snapshot(folder, key + "-late")
		for effect in [1, 2, 3, 4, 6]:
			material.set_shader_parameter("ember_river_wave_probe", effect)
			await _debug_snapshot(folder, "%s-ablation-%d" % [key, effect])
		material.set_shader_parameter("ember_river_wave_probe", 0)
		var source := contact - Vector3(0.0, 0.1, 0.0)
		var started: float = _runoff.simulated_seconds
		var accepted: bool = _runoff.disturb(source, 3.2)
		print("NATURE_ZIGZAG pulse site=", site, " accepted=", accepted, " depth=",
			_runoff.sample_at(Vector2(source.x, source.z)).x)
		for frame in 14:
			_runoff.active = true
			await process_frame
			await process_frame
			_runoff.active = false
			material.set_shader_parameter("ember_river_probe_time", 445.0 + _runoff.simulated_seconds - started)
			for patch in [false, true]:
				material.set_shader_parameter("ember_river_stable_flow", patch)
				await _debug_snapshot(folder, "%s-motion-%02d-%s" % [key, frame, "fixed" if patch else "old"])
		print("NATURE_ZIGZAG river motion site=", site, " pairs=", 14,
			" wave_seconds=", _runoff.simulated_seconds - started)
	for view in ["canal-detail", "coast-waves"]:
		_set_view(view)
		material.set_shader_parameter("ember_river_probe_time", 445.0)
		for patch in [false, true]:
			material.set_shader_parameter("ember_river_stable_flow", patch)
			await _debug_snapshot(folder, view + ("-fixed" if patch else "-old"))
	print("NATURE_ZIGZAG trace complete viewport=", root.size)


func _record_river_wave_review() -> void:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var player := _island.get("_player") as CharacterBody3D
	_set_view("river-join")
	_stage_party("river-join")
	_water.set_physics_process(false)
	_runoff.active = false
	_runoff.sample_now()
	await create_timer(0.5).timeout
	var source := player.global_position
	var best := INF
	for z in range(-4, 5):
		for x in range(-4, 5):
			var point := player.global_position + Vector3(x * 0.5, 0.0, z * 0.5)
			var depth: float = _runoff.sample_at(Vector2(point.x, point.z)).x
			var score := absf(depth - 0.52) + 0.007 * (x * x + z * z)
			if score >= best: continue
			var height: float = _runoff.surface_at(point)
			if not is_finite(height): continue
			source = Vector3(point.x, height - 0.1, point.z)
			best = score
	material.set_shader_parameter("ember_river_demo_optics", true)
	material.set_shader_parameter("ember_river_probe_time", 21.5)
	await _debug_snapshot(folder, "before-contact")
	var beginning: float = _runoff.simulated_seconds
	var accepted: bool = _runoff.disturb(source, 3.2)
	if not accepted:
		push_error("NATURE_RIVER_PROBE contact could not be injected at %s" % source)
		return
	print("NATURE_RIVER_PROBE source=", source, " depth=", _runoff.sample_at(Vector2(source.x, source.z)).x,
		" pressure=", _runoff.get("_contact"))
	for sample in 16:
		_runoff.active = true
		await process_frame
		await process_frame
		_runoff.active = false
		print("NATURE_RIVER_PROBE wave_time=", float(_runoff.simulated_seconds) - beginning, " sample=", sample)
		material.set_shader_parameter("ember_river_probe_time", 21.5 + float(_runoff.simulated_seconds) - beginning)
		for mode in [false, true]:
			material.set_shader_parameter("ember_river_wave_filter", mode)
			await _debug_snapshot(folder, "%02d-%s" % [sample, "filtered" if mode else "current"])
		if sample not in [3, 9]: continue
		material.set_shader_parameter("ember_river_wave_filter", false)
		for probe in range(1, 7):
			material.set_shader_parameter("ember_river_wave_probe", probe)
			await _debug_snapshot(folder, "%02d-ablation-%d" % [sample, probe])
		material.set_shader_parameter("ember_river_wave_probe", 0)
	material.set_shader_parameter("ember_river_wave_filter", false)
	for view in ["canal-detail", "coast-waves"]:
		_set_view(view)
		_stage_party(view)
		for mode in [false, true]:
			material.set_shader_parameter("ember_river_wave_filter", mode)
			await _debug_snapshot(folder, "%s-%s" % [view, "filtered" if mode else "current"])
	print("NATURE_RIVER_PROBE trace=ready, frames=%d, viewport=%s" % [16, root.size])


func _record_optics_review() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	# Record both renders from the same world and with the same wave phase.
	var source := RegEx.create_from_string("\\bTIME\\b").sub(stock.code, "review_time", true)
	source = source.replace("shader_type spatial;", "shader_type spatial;\nuniform float review_time;")
	var timed := Shader.new()
	timed.code = source
	material.shader = timed
	var was_active: bool = _runoff.active
	_runoff.active = false
	var phases := 40
	var folder := str(_options["out"])
	for view in ["river-detail", "canal-detail"]:
		var before := folder.path_join(view).path_join("before")
		var after := folder.path_join(view).path_join("after")
		DirAccess.make_dir_recursive_absolute(before)
		DirAccess.make_dir_recursive_absolute(after)
		_set_view(view)
		_stage_party(view)
		await create_timer(0.9).timeout
		for frame in phases:
			_set_view(view, lerpf(-0.15, 0.15, frame / float(phases - 1)))
			material.set_shader_parameter("review_time", 20.0 + frame / 12.0)
			for enabled in [false, true]:
				material.set_shader_parameter("ember_river_demo_optics", enabled)
				await process_frame
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				if frame == 18:
					shot.save_png(folder.path_join("%s-%s.png" % [view, "after" if enabled else "before"]))
				shot.resize(900, 506, Image.INTERPOLATE_LANCZOS)
				shot.save_png((after if enabled else before).path_join("%02d.png" % frame))
		print("NATURE_OPTICS capture=", view, " phase_matched_pairs=", phases, " resolution=", root.size)
	var mask: ImageTexture = material.get_shader_parameter("ember_river_optics_mask")
	mask.get_image().save_png(folder.path_join("river-mask.png"))
	var overlay := Shader.new()
	overlay.code = source.replace("ALBEDO.rgb = mix(water_color, border_color, foam);",
		"ALBEDO.rgb = mix(water_color, vec3(0.96, 0.05, 0.55), river_optics * 0.8);")
	material.shader = overlay
	material.set_shader_parameter("ember_river_demo_optics", true)
	for view in ["river-detail", "canal-detail"]:
		_set_view(view)
		_stage_party(view)
		await _debug_snapshot(folder, view + "-coverage")
	material.shader = stock
	_runoff.active = was_active


func _review_sea_wave_boundary() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var was_active: bool = _runoff.active
	_runoff.active = false
	var source := RegEx.create_from_string("\\bTIME\\b").sub(stock.code, "31.6", true)
	var rendered: Array = _runoff.get("_parts")
	var extension: MeshInstance3D = rendered.back()
	var coarse_mesh := extension.mesh
	var fine_mesh := _sea_review_mesh()
	print("NATURE_SEA_REVIEW bounds=", _runoff.bounds, " grid_step=", _runoff.cell,
		" dense_edge=", _runoff.get("_wave_edge"), " coarse_vertices=",
		coarse_mesh.surface_get_array_len(0), " diagnostic_vertices=", fine_mesh.surface_get_array_len(0))
	var reference := Shader.new()
	reference.code = source
	_set_view("coast-waves")
	for key in ["baseline", "fade-farther", "no-fade", "dense", "dense-no-fade", "no-detail-normal", "zones"]:
		var code := source
		match key:
			"fade-farther":
				code = source.replace("smoothstep(23.0, 53.0, camera_distance)", "smoothstep(43.0, 73.0, camera_distance)")
			"no-fade", "dense-no-fade":
				code = source.replace("smoothstep(23.0, 53.0, camera_distance) * level.w", "0.0")
			"no-detail-normal":
				code = source.replace("surface_texture_roughness * smoothstep", "0.0 * smoothstep")
			"zones":
				code = source.replace("ALBEDO.rgb = mix(water_color, border_color, foam);", """
vec2 grid = UV * vec2(textureSize(ember_levels, 0)) - 0.5;
vec2 limit = vec2(textureSize(ember_levels, 0)) - 1.0;
vec2 outside = max(-grid, grid - limit);
float edge_m = max(outside.x, outside.y) * ember_cell;
float camera_m = length(CAMERA_POSITION_WORLD.xz - vertex_uv);
vec3 zones = mix(vec3(0.11, 0.43, 0.64), vec3(0.93, 0.51, 0.14), smoothstep(23.0, 53.0, camera_m));
ALBEDO.rgb = mix(zones, vec3(1.0, 0.14, 0.38), float(abs(edge_m) < 0.45));
""")
		var variant := Shader.new()
		variant.code = code
		material.shader = variant
		extension.mesh = fine_mesh if key.begins_with("dense") else coarse_mesh
		await _debug_snapshot(folder, key)
		print("NATURE_SEA_REVIEW capture=", key)
	material.shader = reference
	extension.mesh = coarse_mesh
	for distance in [Vector3.ZERO, Vector3(5.5, 0.0, 3.0)]:
		_set_view("coast-waves")
		_guide.position += distance
		await _debug_snapshot(folder, "camera-moved" if distance.length() > 0.0 else "camera-origin")
	material.shader = stock
	_runoff.active = was_active


func _sea_review_mesh() -> ArrayMesh:
	# Same extents and UVs as the runtime extension, with closer rows in
	# the diagnostic near sea. Change the render mesh only.
	var cell: float = _runoff.cell
	var size: Vector2i = _runoff.dimensions
	var extent := Vector2(size - Vector2i.ONE)
	var along_x := PackedFloat32Array()
	var along_z := PackedFloat32Array()
	var rows := PackedFloat32Array()
	for x in size.x: along_x.append(x)
	for z in size.y: along_z.append(z)
	for meters in range(0, 97): rows.append(float(meters) / cell)
	rows.append(1024.0 / cell)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	_runoff.append_sea_patch(Vector2.ZERO, Vector2.RIGHT, Vector2.UP, along_x, rows, vertices, uvs, indices)
	_runoff.append_sea_patch(Vector2(0.0, extent.y), Vector2.RIGHT, Vector2.DOWN, along_x, rows, vertices, uvs, indices)
	_runoff.append_sea_patch(Vector2.ZERO, Vector2.DOWN, Vector2.LEFT, along_z, rows, vertices, uvs, indices)
	_runoff.append_sea_patch(Vector2(extent.x, 0.0), Vector2.DOWN, Vector2.RIGHT, along_z, rows, vertices, uvs, indices)
	for x in [-1, 1]:
		for z in [-1, 1]:
			var corner := Vector2(extent.x if x > 0 else 0, extent.y if z > 0 else 0)
			_runoff.append_sea_patch(corner, Vector2(x, 0), Vector2(0, z), rows, rows, vertices, uvs, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _run_visual_ablations() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var folder := str(_options["out"]).path_join("ablations")
	DirAccess.make_dir_recursive_absolute(folder)
	var stock := material.shader
	var old_active: bool = _runoff.active
	_runoff.active = false
	var source: String = RegEx.create_from_string("\\bTIME\\b").sub(stock.code, "24.0", true)
	var variants := {
		"base": source,
		"no-displacement": source.replace("wave_pattern(world_xz, wave_time) * wave_amplitude(level.w, level.z) * sea_mesh_fade", "0.0"),
		"no-wave-normal": source.replace("normalize(vec3(-slope.x, 1.0, -slope.y))", "vec3(0.0, 1.0, 0.0)"),
		"no-texture-normal": source.replace("if (ember_river_wave_probe == 2) ripple_weight = 0.0;", "ripple_weight = 0.0;"),
		"no-ssr": source.replace("get_ssr_color(raw_surface, surface_normal, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX)", "vec4(-1.0)"),
		"no-refraction": source.replace("refraction_intensity > 0.0 &&", "false &&"),
		"no-glint": source.replace("if (ember_river_wave_probe == 6) {", "if (true) {"),
		"no-foam": source.replace("mix(water_color, border_color, foam)", "water_color"),
	}
	var shaders := {}
	for key in variants:
		var variant := Shader.new()
		variant.code = variants[key]
		shaders[key] = variant
	for view in ["lake-edge", "bridge", "coast", "mouth"]:
		_set_view(view)
		_stage_party(view)
		await create_timer(0.15).timeout
		for effect in shaders:
			material.shader = shaders[effect]
			await _debug_snapshot(folder, "%s_%s" % [view, effect])
	var flat := Shader.new()
	flat.code = source.replace("render_mode depth_draw_always", "render_mode depth_draw_always, unshaded, fog_disabled") \
		.replace("ALBEDO.rgb = mix(water_color, border_color, foam);", "ALBEDO.rgb = vec3(0.11, 0.62, 0.48);")
	material.shader = flat
	_set_view("coast")
	await _debug_snapshot(folder, "sea_scene")
	var priority := material.render_priority
	material.render_priority = SSR.render_priority
	await _debug_snapshot(folder, "sea_upstream_priority")
	material.render_priority = priority
	_runoff.set_shore_wetness_visible(false)
	await _debug_snapshot(folder, "sea_without_wet_sand")
	_runoff.set_shore_wetness_visible(true)
	var explicit_alpha := Shader.new()
	explicit_alpha.code = flat.code.replace("NORMAL = surface_normal;", "NORMAL = surface_normal; ALPHA = 1.0;")
	material.shader = explicit_alpha
	await _debug_snapshot(folder, "sea_explicit_alpha")
	var lifted := Shader.new()
	lifted.code = flat.code.replace("VERTEX.y = height;", "VERTEX.y = height + 0.6 * level.w;")
	material.shader = lifted
	await _debug_snapshot(folder, "sea_lifted_diagnostic")
	var no_depth_write := Shader.new()
	no_depth_write.code = flat.code.replace("depth_draw_always", "depth_draw_never")
	material.shader = no_depth_write
	await _debug_snapshot(folder, "sea_no_depth_write")
	material.shader = flat
	for y in [150.0, 260.0, 320.0, 420.0, 500.0, 580.0]:
		var pixel := Vector2(1020.0, y)
		var ray := _guide.project_ray_normal(pixel)
		var ray_origin := _guide.project_ray_origin(pixel)
		var point := ray_origin + ray * (-ray_origin.y / minf(ray.y, -0.001))
		print("NATURE_SEA_RAY pixel=", pixel, " sea_point=", point, " terrain=", _terrain.data.get_height(point))
	var props := _island.get_node("Map/Props") as Node3D
	_terrain.hide()
	await _debug_snapshot(folder, "sea_without_terrain")
	_terrain.show()
	props.hide()
	await _debug_snapshot(folder, "sea_without_props")
	props.show()
	var atmospheres: Array[Node3D] = []
	for volume in _island.find_children("*", "FogVolume", true, false):
		if volume.visible:
			volume.hide()
			atmospheres.append(volume)
	await _debug_snapshot(folder, "sea_without_fog_volumes")
	for volume in atmospheres: volume.show()
	var world_environment := root.world_3d.environment
	if world_environment != null:
		var fog_was: bool = world_environment.volumetric_fog_enabled
		world_environment.volumetric_fog_enabled = false
		await _debug_snapshot(folder, "sea_without_volumetric_fog")
		world_environment.volumetric_fog_enabled = fog_was
	var surfaces: Array = _runoff.get("_parts")
	if not surfaces.is_empty():
		# The final piece is the native sea extension which adjoins the shallow-water grid.
		surfaces.back().hide()
		await _debug_snapshot(folder, "sea_without_extension")
		surfaces.back().show()
		for piece in surfaces.slice(0, -1): piece.hide()
		await _debug_snapshot(folder, "sea_extension_only")
		for piece in surfaces.slice(0, -1): piece.show()
	print("NATURE_ABLATION scene ocean_enabled=", _terrain.ocean_enabled, " fog_volumes=", atmospheres.size(),
		" near/far=", _guide.near, "/", _guide.far, " grid=", _runoff.cell, " water parts=", surfaces.size())
	_check_capture_projection(Camera3D.PROJECTION_PERSPECTIVE)
	_check_capture_projection(Camera3D.PROJECTION_ORTHOGONAL)
	material.shader = stock
	_runoff.active = old_active


func _check_capture_projection(projection_mode: Camera3D.ProjectionType) -> void:
	_guide.projection = projection_mode
	var projection := _guide.get_camera_projection()
	var inverse := projection.inverse()
	var worst := 0.0
	for distance in [2.0, 8.0, 35.0]:
		var expected := Vector3(0.2, 0.07, -distance)
		var clip := projection * Vector4(expected.x, expected.y, expected.z, 1.0)
		var ndc := clip / clip.w
		var point := inverse * Vector4(ndc.x, ndc.y, ndc.z, 1.0)
		var reconstructed := Vector3(point.x, point.y, point.z) / point.w
		worst = maxf(worst, expected.distance_to(reconstructed))
		var near_clip := projection * Vector4(0.0, 0.0, -_guide.near, 1.0)
		var far_clip := projection * Vector4(0.0, 0.0, -_guide.far, 1.0)
		var raw_reverse := inverse_lerp(far_clip.z / far_clip.w, near_clip.z / near_clip.w, ndc.z)
		var legacy := 150.0 / (0.5 + raw_reverse * 299.5)
		print("NATURE_DEPTH projection=", projection_mode, " distance=", distance, " raw=", raw_reverse,
			" legacy=", legacy, " matrix=", -reconstructed.z)
	assert(worst < 0.001)


func _compare_bridge_reflections() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var stock := material.shader
	var alternate := Shader.new()
	var source := stock.code.replace("shader_type spatial;",
		 "shader_type spatial;\n#include \"res://world_look/ember_nature_water.gdshaderinc\"")
	var replacement := (
		"vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * surface_normal); "
		+ "vec3 world_point = (INV_VIEW_MATRIX * vec4(raw_surface, 1.0)).xyz; "
		+ "vec4 reflection = ember_nature_reflection(world_point, world_normal, CAMERA_POSITION_WORLD);"
	)
	alternate.code = source.replace(
		"vec4 reflection = get_ssr_color(raw_surface, surface_normal, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);", replacement)

	var prop_root := _island.get_node("Map/Props")
	var party: Array[Node] = [_island.get("_player"), _island.get("_party_followers")]
	var mirror := ExistingPlanar.new()
	_island.add_child(mirror)
	mirror.setup(_water, prop_root, party)
	_set_reflection_view()
	mirror.test_level = _bridge_reflection_level()
	var player := _island.get("_player") as CharacterBody3D
	for id in ["ssr", "planar"]:
		var folder := str(_options["out"]).path_join("reflection-" + id)
		DirAccess.make_dir_recursive_absolute(folder)
		var frames_before: int = mirror.frames_rendered
		mirror.enabled = id == "planar"
		material.shader = alternate if id == "planar" else stock
		_set_reflection_view()
		_stage_party("bridge")
		await create_timer(0.65).timeout
		await _debug_snapshot(folder, "static")
		var start := player.global_position
		var distance := 0.0
		for frame in 24:
			if frame == 3: Input.action_press("move_north")
			if frame == 13: Input.action_release("move_north")
			_set_reflection_view(lerpf(-0.15, 0.22, float(frame) / 23.0))
			await create_timer(0.075).timeout
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			image.save_png(folder.path_join("%03d.png" % frame))
			distance = maxf(distance, start.distance_to(player.global_position))
		print("NATURE_BRIDGE ", id, " actor travel=", distance,
			" planar renders=", mirror.frames_rendered - frames_before, " plane=", mirror.test_level,
			" subjects=", mirror.get("_registered").size())
	material.shader = stock
	mirror.queue_free()


func _set_reflection_view(pan := 0.0) -> void:
	_set_view("bridge", pan)
	_guide.position += Vector3(-1.5, -0.9, -2.7)


func _bridge_reflection_level() -> float:
	# Read both the solver surface and the authored visible river profile.
	var profile: PackedFloat32Array = _runoff.get("_profile_visual")
	var grid: Vector2i = _runoff.dimensions
	var best := INF
	var level := NAN
	for fraction in [Vector2(0.66, 0.81), Vector2(0.81, 0.91), Vector2(0.90, 0.72), Vector2(0.52, 0.71)]:
		var ray_pixel: Vector2 = Vector2(root.size) * fraction
		var origin := _guide.project_ray_origin(ray_pixel)
		var ray := _guide.project_ray_normal(ray_pixel)
		for step in range(8, 120):
			var point := origin + ray * (step * 0.25)
			var cell := Vector2i(((Vector2(point.x, point.z) - _runoff.bounds.position) / _runoff.cell).round())
			if not Rect2i(Vector2i.ZERO, grid).has_point(cell): continue
			var index := (cell.y * grid.x + cell.x) * 4
			var height: float = _runoff.surface_at(point)
			if not is_finite(height) and profile[index + 3] > 0.5 and profile[index + 1] > 0.0:
				height = profile[index]
			var gap := absf(point.y - height)
			if gap >= best: continue
			best = gap
			level = height
	print("NATURE_BRIDGE candidate water plane=", level, " ray gap=", best)
	return level


func _record_coast_diagnostics() -> void:
	var material: ShaderMaterial = _runoff.get("_upstream_material")
	var folder := str(_options["out"]).path_join("coast-diagnostics")
	DirAccess.make_dir_recursive_absolute(folder)
	_set_view("coast")
	var cases := {"ssr_max_travel": 0.0, "refraction_intensity": 0.0, "wave_height_scale": 0.0,
		"max_visible_depth": 0.1, "surface_texture_roughness": 0.0}
	for parameter in cases:
		var old: Variant = material.get_shader_parameter(parameter)
		material.set_shader_parameter(parameter, cases[parameter])
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(folder.path_join(str(parameter) + ".png"))
		material.set_shader_parameter(parameter, old)
	var source := material.shader
	for mode in ["shadows_disabled", "fog_disabled", "unshaded"]:
		var diagnostic := Shader.new()
		diagnostic.code = source.code.replace("render_mode depth_draw_always;", "render_mode depth_draw_always, %s;" % mode)
		material.shader = diagnostic
		await create_timer(0.7).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(folder.path_join(mode + ".png"))
		material.shader = source
	var outputs := {"constant": "vec3(0.11, 0.62, 0.48)",
		"depth_visibility": "vec3(depth_visibility)",
		"screen_depth": "vec3(clamp((raw_surface.z - raw_bottom.z) / 22.0, 0.0, 1.0))"}
	for name in outputs:
		var diagnostic := Shader.new()
		diagnostic.code = source.code.replace("render_mode depth_draw_always;", "render_mode depth_draw_always, unshaded, fog_disabled;") \
			.replace("ALBEDO.rgb = final_color;", "ALBEDO.rgb = " + outputs[name] + ";")
		material.shader = diagnostic
		await create_timer(0.65).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(folder.path_join(name + ".png"))
		material.shader = source


func _record(look: String) -> void:
	var folder := str(_options["out"])
	DirAccess.make_dir_recursive_absolute(folder)
	var view_rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view_rid, true)
	for view in str(_options.get("views", "lake,grass-near")).split(",", false):
		_set_view(view)
		if _options.has("staged"):
			_stage_party(view)
		await create_timer(float(_options.get("warmup", 1.5))).timeout
		if not is_equal_approx(root.scaling_3d_scale, 1.0):
			printerr("UPSTREAM_FAIL expected native render scale, got ", root.scaling_3d_scale)
			quit(4)
			return
		var samples: Array[PackedFloat64Array] = []
		var start := Time.get_ticks_usec()
		var previous := start
		var duration := float(_options.get("seconds", 3.0)) * 1.0e6
		while previous - start < duration:
			await process_frame
			var now := Time.get_ticks_usec()
			samples.append(PackedFloat64Array([now - previous,
				RenderingServer.viewport_get_measured_render_time_gpu(view_rid) * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(view_rid) * 1000.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]))
			previous = now
		var base := folder.path_join("%s-%s-%d" % [look, view, Engine.max_fps])
		var file := FileAccess.open(base + ".csv", FileAccess.WRITE)
		file.store_line("wall_us,gpu_us,cpu_view_us,draws")
		for sample in samples:
			file.store_csv_line(PackedStringArray([str(sample[0]), str(sample[1]), str(sample[2]), str(sample[3])]))
		file.close()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.get_size() != Vector2i(2560, 1440):
			printerr("UPSTREAM_FAIL expected native 2560x1440, got ", image.get_size())
			quit(4)
			return
		image.save_png(base + ".png")
		print("UPSTREAM_VIEW ", view, " ", image.get_size(), " frames=", samples.size())
