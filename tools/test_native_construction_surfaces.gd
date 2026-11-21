extends SceneTree

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Controller = preload("res://addons/ember_import/ember_native_construction.gd")
const Grade = preload("res://addons/ember_import/ember_native_grade_links.gd")
const Levels = preload("res://addons/ember_import/ember_native_level.gd")
const Water = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Canal = preload("res://addons/ember_import/ember_native_canal.gd")
const RoadFinish = preload("res://scripts/ember_native_road_finish.gd")
const CanalPaving = preload("res://scripts/ember_canal_paving.gd")

var errors: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map := EmberMapLoader.new()
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = 0.5
	terrain.free_editor_textures = false
	map.authored_terrain3d = terrain
	map.add_child(terrain)
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	root.add_child(map)
	current_scene = map
	var camera := Camera3D.new()
	map.add_child(camera)
	camera.look_at_from_position(Vector3(34, 25, 40), Vector3(20, 5, 14))
	camera.make_current()
	terrain.set_camera(camera)
	var heights := Image.create_empty(256, 256, false, Image.FORMAT_RF)
	heights.fill(Color(6.0, 0.0, 0.0))
	for x in range(29, 43):
		for z in range(4, 68):
			heights.set_pixel(x, z, Color(4.0, 0.0, 0.0))
	var images: Array[Image] = [heights, null, null]
	terrain.data.import_images(images, Vector3.ZERO)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(7, 31)
	water.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = Water.WaterShader
	material.set_shader_parameter("terrain_clipmap", false)
	water.material_override = material
	water.position = Vector3(17.75, 5.0, 17.5)
	props.add_child(water)

	var marker := MeshInstance3D.new()
	marker.mesh = BoxMesh.new()
	marker.position = Vector3(37.1, 9, 12.3)
	props.add_child(marker)
	var deck := Node3D.new()
	props.add_child(deck)
	deck.set_meta(Levels.TAG, {"id": "deck", "height": 8.0, "quay": {}, "rect": Rect2(32, 10, 3, 4),
		"points": PackedVector2Array([Vector2(32, 10), Vector2(35, 10), Vector2(35, 14), Vector2(32, 14)])})
	for frame in 12:
		await process_frame
	await physics_frame

	var site := Site.new(map)
	var wet := site.crossing_sample(Vector2(18, 12))
	check(wet.get("submerged", false) and is_equal_approx(wet.get("water_y", 0.0), 5.0), "river above sea is wet %s" % wet)
	check(not site.crossing_sample(Vector2(12, 12)).get("submerged", true), "dry bank stays dry")
	var points := PackedVector2Array([Vector2(11, 12), Vector2(24, 12)])
	var draft := {"points_m": points, "parameters": {"width_m": 3.0}}
	check(not site.road_grade(draft).get("water", PackedVector2Array()).is_empty(), "road preview marks local water")
	var blocked := site.make_road("across", points, 0, {}, PackedFloat32Array(), {}, false, {}, PackedFloat32Array(), {}, {}, false)
	check(str(blocked.get("error", "")).contains("Выберите мост"), "ordinary road rejects crossing")
	if blocked.has("node"): blocked.node.free()

	var road := site.make_road("bank_road", PackedVector2Array([Vector2(11, 5), Vector2(11, 22)]), 0)
	check(road.has("node"), "dry road generation %s" % road.get("error", ""))
	if road.has("node"):
		props.add_child(road.node)
		var anchored := Grade.bridge_anchor([road.region], Vector2(11, 12), "bank_road")
		var free := Grade.bridge_anchor([road.region], Vector2(24, 12))
		for reverse in [false, true]:
			var first := free if reverse else anchored
			var last := anchored if reverse else free
			var bridge := Grade.bridge_draft(site, [road.region], first, last, 0.24)
			check(bridge.has("stations") and not bridge.has("error"), "mixed bridge order %s: %s" % [reverse, bridge.get("error", "")])
			if bridge.has("error") or not bridge.has("stations"): continue
			var node := site.make_connected_bridge(bridge, 0, 0.24)
			node.set_meta(Grade.BRIDGE_LINKS, bridge.links)
			props.add_child(node)
			for child in node.get_children(): child.owner = node
			var packed := PackedScene.new()
			check(packed.pack(node) == OK, "pack bridge")
			var path := "user://native-construction-test-bridge.tscn"
			check(ResourceSaver.save(packed, path) == OK, "save bridge")
			var restored := (ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
			check(restored.get_meta(Grade.BRIDGE_LINKS) == bridge.links, "reopened bridge links")
			check(restored.get_child_count() == node.get_child_count(), "reopened bridge geometry and collision")
			restored.free()
			node.free()

	var editor := Controller.new()
	editor._site = site
	editor._tool = "traversal"
	var hit := editor._construction_hit(Vector3(37.1, 20, 12.3), Vector3.DOWN, 20)
	check(hit.get("target") == marker and Vector3(hit.get("position", Vector3.ZERO)).is_equal_approx(Vector3(37.1, 9.5, 12.3)),
		"traversal chooses the visible surface of a raised mesh %s" % hit)
	editor._tool = "level"
	var raw := Vector3(33.24, 20, 12.24)
	var platform_hit := editor._construction_hit(raw, Vector3.DOWN, 20)
	check(platform_hit.get("kind") == "Настил", "platform sees deck above terrain %s" % platform_hit)
	var point := editor._construction_coords(platform_hit.get("position", Vector3.INF), terrain.vertex_spacing)
	check(point == Vector2(33, 12), "site grid snaps only horizontal coordinates")
	check(is_equal_approx(editor._level_pointer_height(platform_hit, point).y, 8.0 + Levels.QUAY_LIFT), "first platform point preserves deck height")
	editor.free()
	_check_preset_contour(site)
	_check_legacy_house_features(site)
	_check_room_house_contour(site)
	_check_shared_facade_slide()
	_check_sloped_gate()
	_check_facade_balcony_door(site)
	await _check_contour_storeys(site)
	_check_independent_room_deck()
	_check_room_placement_surfaces()
	_check_room_templates()
	_check_auto_furnishing()
	await _check_pitched_roofs(site)
	await _check_roof_dimensions(site)
	await _check_shared_ridge(site)
	await _check_round_part(site)
	await _check_open_contour_rounding(site)
	await _check_closed_contour_rounding(site)
	_check_quay_contacts(site)
	_check_point_profiles(site, map)
	_check_canal_paving(site)
	_check_authored_route_geometry()
	if errors.is_empty(): print("NATIVE CONSTRUCTION SURFACES PASS")
	quit(0 if errors.is_empty() else 1)


func _check_point_profiles(site: Site, map: EmberMapLoader) -> void:
	var points := PackedVector2Array([Vector2(55, 22), Vector2(75, 22), Vector2(95, 22)])
	var widths := PackedFloat32Array([3, 7, 3])
	var lifts := PackedFloat32Array([0, 2, 0])
	var result := site.make_road("profile_road", points, 0, {}, PackedFloat32Array(), {}, false, {},
		lifts, {}, {}, true, 3.0, widths)
	check(result.has("node"), "variable width and raised road: %s" % result.get("error", ""))
	if result.has("node"):
		var road: Dictionary = result.region
		var geometry := result.node as MeshInstance3D
		var curve := Site.Math.road_curve(road)
		var profile := Site.Math.road_attachment_profile(road, [])
		check(is_equal_approx(Site.Math.road_half_width(road, profile, curve.get_baked_length() * 0.5), 3.5),
			"road edge matches selected width")
		check(geometry.mesh.get_aabb().size.z > 6.9 and geometry.mesh.get_aabb().size.y > 1.9,
			"mesh widens and rises")
		check(geometry.has_node("RoadMasonry"), "road lift builds a stone support")
		var plan := site.read_plan()
		plan.regions.append(road)
		plan.upgrade_local_layers()
		check(plan.validation_errors(site.extent).is_empty(), "variable road schema validation %s" % str(plan.validation_errors(site.extent)))
		check(ResourceSaver.save(plan, "user://point-road-profile.tres") == OK, "save point widths")
		var restored := ResourceLoader.load("user://point-road-profile.tres", "", ResourceLoader.CACHE_MODE_IGNORE)
		check(restored.regions[0].road_widths_m == widths and restored.regions[0].road_lift_m == lifts,
			"restored road per-point widths and lifts")
		geometry.free()

	var banks := PackedVector2Array([Vector2(55, 40), Vector2(75, 40), Vector2(95, 40)])
	var gaps := PackedFloat32Array([7.0, 14.0, 7.0])
	var layout := Site.Math.parallel_roads(banks, 3.0, 7.0, site.extent, 3.0, gaps)
	check(not layout.has("error"), "variable canal roads %s" % layout.get("error", ""))
	if not layout.has("error"):
		var plan := site.read_plan()
		var ids := PackedStringArray(["left_bank", "right_bank"])
		for index in 2:
			var ready: Dictionary = layout.roads[index]
			var road := site.make_road(ids[index], ready.points_m, 0, {}, ready.corner_radii_m)
			check(road.has("node"), "variable canal bank %s" % road.get("error", ""))
			if road.has("node"):
				plan.regions.append(road.region)
				road.node.free()
		if plan.regions.size() == 2:
			plan.regions[0].bank_guide = {"points_m": banks, "gap_m": 7.0, "gap_profile_m": gaps,
				"corner_radii_m": layout.center.corner_radii_m, "road_ids": ids}
			plan.upgrade_local_layers()
			check(plan.validation_errors(site.extent).is_empty(), "variable canal schema validation %s" % str(plan.validation_errors(site.extent)))
			check(ResourceSaver.save(plan, "user://point-canal-profile.tres") == OK, "save canal point widths")
			var saved := ResourceLoader.load("user://point-canal-profile.tres", "", ResourceLoader.CACHE_MODE_IGNORE)
			check(saved.regions[0].bank_guide.gap_profile_m == gaps, "restored canal point widths")
			var canal := Canal.stage(site, plan, layout, 7.0, ids)
			check(canal.has("node"), "variable canal water and masonry %s" % canal.get("error", ""))
			if canal.has("node"):
				var rim: PackedVector2Array = canal.node.get_meta(Water.FOOTPRINT)
				var bounds := Levels.bounds(rim)
				check(bounds.size.y > 7.8, "canal is wider at the center point")
				var cut: Dictionary = canal.patch
				Water.apply(site.terrain, cut, true)
				var cell := Vector2i(cut.cells[0])
				var at := Vector2(cell) * site.terrain.vertex_spacing
				site.terrain.data.set_height(Vector3(at.x, 0.0, at.y), cut.after[0] + 0.08)
				var canal_nodes: Array[Node3D] = [canal.node]
				check(Water._restore_cuts(site.terrain, canal_nodes).has("error"), "strict restoration protects newer terrain edits")
				var restored := Water._restore_cuts(site.terrain, canal_nodes, true)
				check(restored.has("heights") and not restored.heights.has(cell)
					and restored.heights.size() == cut.cells.size() - 1, "canal rebuild preserves newer terrain and restores the remaining cut")
				Water.apply(site.terrain, cut, false)
				canal.node.free()

	var river_settings := {"width_m": 3.0, "depth_m": 0.65, "shore_m": 1.1, "source_m": 5.3, "end_m": 5.0,
		"point_widths": {1: 6.0}, "point_levels": {1: 5.12}}
	var river := Water.profile(site, PackedVector2Array([Vector2(55, 60), Vector2(71, 60), Vector2(87, 60)]), river_settings, {})
	check(river.has("axis") and not river.has("error"), "river point profile %s" % river.get("error", ""))
	if river.has("axis") and not river.has("error"):
		check(is_equal_approx(Water.width_at(river, 16.0), 6.0)
			and absf(Water.level_at(river, 16.0) - 5.12) < 0.02, "river width and height use the same point")
	var platform := Levels.stage(site, "raised_platform", Rect2(104, 46, 6, 6), 7.5, null)
	check(platform.has("node") and is_equal_approx(float(platform.get("heights", {}).get(Vector2i(213, 96), 0.0)), 7.5),
		"raising a platform updates Terrain3D base")
	if platform.has("node"): platform.node.free()

	var anchors := EmberObjectInspectorActions.traversal_control_points(Vector3(55, 10, 25), Vector3(75, 12, 25))
	check(anchors.size() == 7 and anchors[0] == Vector3(55, 10, 25) and anchors[-1] == Vector3(75, 12, 25),
		"route inserts controls between its exact 3D endpoints")
	var path := Path3D.new()
	map.add_child(path)
	path.curve = EmberObjectInspectorActions.traversal_curve(anchors, anchors[0])
	var original := path.curve
	var updated: Curve3D = path.curve.duplicate()
	updated.set_point_position(2, updated.get_point_position(2) + Vector3(0, 3, 1))
	var actions := EmberObjectInspectorActions.new()
	var undo := UndoRedo.new()
	actions._undo_redo = undo
	check(actions.replace_traversal_curve(map, path, updated) and path.curve == updated, "3D traversal point applies")
	check(undo.undo() and path.curve == original, "traversal undo")
	check(undo.redo() and path.curve == updated, "traversal redo")
	check(ResourceSaver.save(path.curve, "user://point-traversal-curve.tres") == OK, "save edited 3D route")
	var saved_curve := ResourceLoader.load("user://point-traversal-curve.tres", "Curve3D", ResourceLoader.CACHE_MODE_IGNORE) as Curve3D
	check(saved_curve != null and saved_curve.point_count == anchors.size()
		and saved_curve.get_point_position(2).is_equal_approx(updated.get_point_position(2)), "restored edited 3D route")
	path.free()


func _check_canal_paving(site: Site) -> void:
	check(CanalPaving.needs_scale_joint(deg_to_rad(16.0), 8.5, 8.0), "wide sharp-radius bend below the normal angle threshold")
	check(not CanalPaving.needs_scale_joint(deg_to_rad(16.0), 40.0, 6.0), "large radius keeps the gentle bend continuous")
	check(not CanalPaving.needs_scale_joint(deg_to_rad(2.0), 7.0, 6.5), "tiny bend does not add a joint")
	var points := PackedVector2Array([Vector2(44, 54), Vector2(55, 53.8), Vector2(67, 54), Vector2(89, 59.5), Vector2(108, 81)])
	var layout := Site.Math.parallel_roads(points, 3.0, 7.0, site.extent)
	check(not layout.has("error"), "a canal fits gentle, wide and sharp bends: %s" % layout.get("error", ""))
	if layout.has("error"): return
	var plan := site.read_plan()
	var ids := PackedStringArray(["test_canal_left", "test_canal_right"])
	var roads: Array[MeshInstance3D] = []
	for i in 2:
		var bank: Dictionary = layout.roads[i]
		var road := site.make_road(ids[i], bank.points_m, 0, {}, bank.corner_radii_m)
		check(road.has("node"), "build canal street %d" % i)
		if not road.has("node"):
			for built in roads: built.free()
			return
		plan.regions.append(road.region)
		roads.append(road.node)
	plan.regions[0].bank_guide = {"points_m": points, "corner_radii_m": layout.center.corner_radii_m, "gap_m": 7.0, "road_ids": ids}
	var staged := Canal.stage(site, plan, layout, 7.0, ids)
	check(staged.has("node"), "build canal with both types of bends %s" % staged.get("error", ""))
	if not staged.has("node"):
		for road in roads: road.free()
		return
	site.map.set_meta(Site.Plan.META, plan)
	for road in roads: site.props.add_child(road)
	var canal: Path3D = staged.node
	site.props.add_child(canal)
	RoadFinish.rebuild(site.props, plan.regions)
	var bank := canal.get_node("Берега")
	var promenade := bank.get_node("КаменнаяКладка/Променад") as MeshInstance3D
	var profile: Dictionary = bank._bank_paving_profile()
	check(profile.seams.size() == 2 and profile.sections.size() == 3
		and profile.sections.front().curved and not profile.sections.back().curved,
		"broad or sharp bends split and tiny bends keep a continuous texture")
	check(promenade.has_node("ШвыПоворотов"), "cobbled joints span both pavement types")
	var promenade_mesh := promenade.mesh
	for i in 2:
		var road := roads[i]
		var source := RoadFinish._strip(road, road.transform)
		check(not source.is_empty() and road.mesh != source.get("source"), "mapped bank keeps the editable road grid")
		if source.is_empty(): continue
		var column: int = source.stride - 1 if bank.outer_street_side(source) == 0 else 0
		var shared := 0
		for fraction in [0.23, 0.33, 0.39, 0.47, 0.68, 0.76]:
			var row := roundi((source.rows - 1) * fraction)
			var at: Vector3 = road.to_global(source.vertices[row * source.stride + column])
			var center: Vector3 = road.to_global(source.centers[row])
			var inward := Vector3(center.x - at.x, 0, center.z - at.z).normalized() * 0.003
			var street_uv := _uv_at(road, at + inward)
			var promenade_uv := _uv_at(promenade, at - inward)
			if not street_uv.is_finite() or not promenade_uv.is_finite(): continue
			shared += 1
			check(street_uv.distance_to(promenade_uv) < 0.012, "street and promenade UV agree on bank %d at %.2f" % [i, fraction])
		check(shared >= 4, "UV checks cover both bends on bank %d" % i)
		var region: Dictionary = plan.regions[i]
		var centerline := Site.Math.road_curve(region)
		for fraction in [0.16, 0.35, 0.50, 0.86]:
			var frame := Site.Math.road_frame(centerline, centerline.get_baked_length() * fraction)
			var along := Vector3(frame.y.x, 0.0, frame.y.y)
			var at := Vector3(frame.origin.x, 0.0, frame.origin.y)
			var delta := _uv_at(road, at + along * 0.15) - _uv_at(road, at - along * 0.15)
			check(delta.is_finite() and absf(delta.x) < 0.035 and delta.y > 0.16,
				"texture follows local road direction on bank %d at %.2f (%s)" % [i, fraction, delta])
	var road_mesh := roads[0].mesh
	RoadFinish.rebuild(site.props, plan.regions)
	check(road_mesh == roads[0].mesh and promenade_mesh == promenade.mesh, "unchanged canal caches finished UV meshes")
	_check_saved_canal_paving(canal, roads, plan)
	canal.free()
	for road in roads: road.free()
	site.map.remove_meta(Site.Plan.META)


func _check_saved_canal_paving(canal: Path3D, roads: Array[MeshInstance3D], plan: Resource) -> void:
	var map := Node3D.new()
	map.set_meta(Site.Plan.META, plan)
	var props := Node3D.new()
	map.add_child(props)
	for road in roads: props.add_child(road.duplicate())
	props.add_child(canal.duplicate())
	_own_contact_fixture(map, map)
	var packed := PackedScene.new()
	var path := "user://native-construction-canal-paving.tscn"
	check(packed.pack(map) == OK and ResourceSaver.save(packed, path) == OK, "save canal and supporting road grids")
	map.free()
	var stored := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	check(stored != null, "reopen saved canal")
	if stored == null: return
	var reopened := stored.instantiate()
	root.add_child(reopened)
	var pieces := reopened.get_child(0)
	var road := pieces.get_child(0) as MeshInstance3D
	var mesh := road.mesh
	var promenade := pieces.get_child(2).get_node("Берега/КаменнаяКладка/Променад") as MeshInstance3D
	var paving := promenade.mesh
	RoadFinish.rebuild(pieces, reopened.get_meta(Site.Plan.META).regions)
	check(road.mesh == mesh and promenade.mesh == paving and not RoadFinish._strip(road, road.transform).is_empty(),
		"reopened canal keeps finished UVs and the editable street grid")
	reopened.free()


func _uv_at(surface: MeshInstance3D, world: Vector3) -> Vector2:
	return RoadFinish._paving_uv_at(surface.mesh.surface_get_arrays(0), RoadFinish._xz(surface.to_local(world)))


func _check_authored_route_geometry() -> void:
	var scene := Node3D.new()
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.hydrate_legacy_regions = false
	scene.add_child(map)
	map.owner = scene
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	props.owner = scene
	root.add_child(scene)
	var history := UndoRedo.new()
	var actions := EmberObjectInspectorActions.new()
	actions.configure(history)
	var anchors := PackedVector3Array([Vector3(37.1, 9.5, 12.3), Vector3(47.1, 9.5, 12.3), Vector3(57.1, 9.5, 12.3)])
	var cable: Node3D
	for kind in ["route_cable", "route_vine", "route_pipe", "route_ice"]:
		var route := actions.place_traversal_path(scene, kind, anchors)
		if route == null:
			check(false, "%s created from exact anchors" % kind)
			continue
		var path := route.get_node("RoutePath") as Path3D
		check(path.to_global(path.curve.get_point_position(0)).is_equal_approx(anchors[0])
			and path.to_global(path.curve.get_point_position(2)).is_equal_approx(anchors[2]), "%s exact endpoints" % kind)
		var reference_y: float
		match kind:
			"route_cable", "route_vine":
				reference_y = (route.get_node("RouteLine") as MeshInstance3D).mesh.get_aabb().get_center().y
			"route_pipe":
				reference_y = (route.get_node("PipeShell") as MeshInstance3D).mesh.get_aabb().position.y
			"route_ice":
				reference_y = route._ice_visual.mesh.get_aabb().get_center().y
		check(absf(route.to_global(Vector3(0, reference_y, 0)).y - anchors[0].y) < 0.01,
			"%s geometry at anchor height (offset %.2f m)" % [kind, reference_y])
		if kind == "route_cable": cable = route
	if cable != null:
		var cable_path := cable.get_node("RoutePath") as Path3D
		var next := cable_path.curve.duplicate() as Curve3D
		next.set_point_position(1, next.get_point_position(1) + Vector3.UP * 3.0)
		check(actions.replace_traversal_curve(scene, cable_path, next), "edited cable point accepted")
		check(history.undo() and is_zero_approx(cable_path.curve.get_point_position(1).y) and history.redo(),
			"cable point undo and redo")
		var file := "user://native-route-exact-points.tscn"
		var packed := PackedScene.new()
		var path_to_cable := scene.get_path_to(cable)
		check(packed.pack(scene) == OK and ResourceSaver.save(packed, file) == OK, "save scene with authored routes")
		var loaded := ResourceLoader.load(file, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		var reopened := loaded.instantiate() if loaded != null else null
		if reopened != null:
			root.add_child(reopened)
			var route := reopened.get_node_or_null(path_to_cable) as Node3D
			var controls := route.get_node("RoutePath") as Path3D
			var along: Vector3 = route.route_point(0.5)
			var grip: Vector3 = route._cable_point(0.5)
			var mesh := (route.get_node("RouteLine") as MeshInstance3D).mesh
			check(controls.to_global(controls.curve.get_point_position(1)).is_equal_approx(anchors[1] + Vector3.UP * 3.0)
				and along.is_equal_approx(grip) and absf(route.to_global(mesh.get_aabb().end).y - (along.y + 0.6)) < 0.03,
				"edited points, cable hands and mesh share the saved elevated line")
			reopened.free()
		else:
			check(false, "reopen scene with authored routes")
	var legacy := (load("res://prefabs/items/chapter1_zipline.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(legacy)
	var old_grip: Vector3 = legacy._cable_point(0.5) - legacy.route_point(0.5)
	check(old_grip.is_equal_approx(Vector3.UP * 25.0), "legacy prefab keeps its overhead cable")
	legacy.free()
	history.clear_history()
	history.free()
	scene.free()


func _check_facade_balcony_door(site: Site) -> void:
	var house := Node3D.new()
	site.props.add_child(house)
	house.set_meta(Site.Rooms.SHELL_META, PackedVector2Array([Vector2.ZERO, Vector2(5, 0), Vector2(5, 5)]))
	var plane := func(at: Vector2) -> Vector3: return Vector3(at.x, 3.0, at.y)
	var wall := Site.Plot.make_wall(Vector2.ZERO, Vector2(5, 0), Site.Plot.WALL_SOLID, plane, 1.0, 3.0, false, [])
	house.add_child(wall)
	wall.set_meta(Site.Plot.LEVEL_META, 1)
	wall.set_meta(Site.Plot.META, "door_regression")
	var editor := Controller.new()
	editor._status = Label.new()
	var options := Site.Plot.opening_defaults(Site.Plot.WALL_DOOR)
	options.center = 2.5
	check(not editor._door_landing_error(wall, options, 1.0).is_empty(), "upper opening needs a landing")
	var balcony := Node3D.new()
	balcony.set_meta(Site.BALCONY, {"host": wall.name, "station": 0.5, "width": 3.5})
	house.add_child(balcony)
	check(editor._door_landing_error(wall, options, 1.0).is_empty(), "upper opening can use its balcony")
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	check(editor._stage_opening(wall, options, null, {}, Site.Plot.WALL_DOOR, changes, metadata)
		and changes.any(func(change: Dictionary): return change.added.has_node("SwingLeaf/DoorPanelShape")),
		"house with rooms stages a balcony door and animated collision")
	editor._discard_openings(changes)
	editor._status.free()
	editor.free()
	house.free()


func _check_contour_storeys(site: Site) -> void:
	var lot := {"id": "contour_storeys", "kind": "construction", "bounds": Rect2i(56, 76, 22, 22)}
	var frame := Transform2D(0.0, Vector2(59, 79))
	var corners := PackedVector2Array([Vector2(0, 0), Vector2(14, 0), Vector2(14, 12), Vector2(0, 12)])
	var upper := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(10, 4),
		Vector2(10, 0), Vector2(14, 0), Vector2(14, 12), Vector2(10, 12), Vector2(10, 8),
		Vector2(4, 8), Vector2(4, 12), Vector2(0, 12)])
	var hook := PackedVector2Array([Vector2.ZERO, Vector2(14, 0), Vector2(14, 4), Vector2(6, 4), Vector2(6, 12), Vector2(0, 12)])
	var before := site.make_house(lot, {}, {Site.CONTOUR: {"frame": frame, "points": hook}})
	check(before.has("node") and before.node.has_node("ContourWall5") and not before.node.has_node("PlotFloor2"),
		"single-storey hook remains valid %s" % before.get("error", ""))
	if before.has("node"):
		var single: Node3D = before.node
		var base := single.get_node("PlotFloor") as Node3D
		var single_cover := single.get_node("PlotRoof/Surface") as MeshInstance3D
		var top := base.position.y + Site.Plot.storey_height({}, 0) + Site.CONTOUR_ROOF_THICKNESS
		check(is_equal_approx(single_cover.get_aabb().end.y, top)
			and single.get_node("PlotRoof").get_child_count() == 2, "old hook keeps its automatic roof and exact elevation")
		single.free()
	var styles := {"stone_apron": false, Site.CONTOUR: {"frame": frame, "points": corners,
		Site.UPPER_CONTOUR: {"points": upper}}}
	var unsupported := styles.duplicate(true)
	unsupported[Site.CONTOUR].points = hook
	var refused := site.make_house(lot, {}, unsupported)
	check(refused.has("error") and str(refused.error).contains("опираться"), "upper contour cannot overhang a recess downstairs")
	if refused.has("node"): refused.node.free()
	var deck_styles := {Site.CONTOUR: {"frame": frame, "points": hook, Site.UPPER_FLOOR: corners}}
	check(Site.upper_floor_error(lot, deck_styles, corners).contains("опору"),
		"an upper floor across a recess requires a post")
	var anchor := Vector2(12.5, 11)
	deck_styles[Site.CONTOUR_ROOF] = {"canopy_supports": PackedVector2Array([anchor])}
	check(Site.upper_floor_error(lot, deck_styles, corners).is_empty() and
		is_equal_approx(Site.contour_support_top(deck_styles, anchor, 6.0),
			6.0 + Site.Plot.storey_height(deck_styles, 0) - Site.Plot.FLOOR_TOP_M),
		"the post can support the independent floor and meets its underside")
	var wrong_cover := styles.merged({Site.CONTOUR_ROOF: {"points": hook}}, true)
	var rejected := site.make_house(lot, {}, wrong_cover)
	check(rejected.has("error") and str(rejected.error).contains("верхних стен"), "custom outline must protect the top walls")
	if rejected.has("node"): rejected.node.free()
	var roof_outline := Geometry2D.offset_polygon(upper, 0.5, Geometry2D.JOIN_MITER)[0]
	styles[Site.CONTOUR_ROOF] = {"points": roof_outline, "guardrail": true}
	var ready := site.make_house(lot, {}, styles)
	check(ready.has("node"), "upper H follows its own outline %s" % ready.get("error", ""))
	if not ready.has("node"): return
	var house: Node3D = ready.node
	site.props.add_child(house)
	var wall := house.get_node("ContourWallUpper2") as Node3D
	var ground_wall := house.get_node("ContourWall0") as Node3D
	var deck := house.get_node("PlotFloor2") as StaticBody3D
	check(deck != null and deck.has_node("SurfaceShape") and deck.get_child_count() == 4,
		"one floor collision and two guardrails protect the two recesses")
	check(is_equal_approx(wall.position.y - ground_wall.position.y, Site.Plot.storey_height(styles, 0))
		and house.has_node("PlotRoof/SurfaceShape"), "upper walls rest on the intervening floor")
	var roof := house.get_node("PlotRoof") as StaticBody3D
	var cover := roof.get_node("Surface") as MeshInstance3D
	var roof_y := Site.contour_roof_base(styles, ground_wall.position.y) + Site.CONTOUR_ROOF_THICKNESS
	check(is_equal_approx(cover.get_aabb().end.y, roof_y)
		and absf(cover.get_aabb().position.x - 58.5) < 0.01
		and roof.find_children("RailingShape", "CollisionShape3D", true, false).size() == roof_outline.size(),
		"separate roof outline uses the right height, its own overhang and physical guardrail")
	var move := site.house_move_preview(lot, house, Vector2(67, 85))
	var moved_frame: Transform2D = move.draft[Site.CONTOUR].frame
	check(move.fits and move.changed and move.outline == moved_frame * roof_outline,
		"house move previews the authored roof outline with the same offset")
	await physics_frame
	await physics_frame
	var space := roof.get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(61, roof_y + 2.0, 81),
		Vector3(61, roof_y - 1.0, 81)))
	check(floor_hit.get("collider") == roof and absf(Vector3(floor_hit.get("position", Vector3.INF)).y - roof_y) < 0.001,
		"character collision can stand on the roof plane")
	var edge_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(60, roof_y + 0.4, 81),
		Vector3(58, roof_y + 0.4, 81)))
	check(is_instance_valid(edge_hit.get("collider")) and roof.is_ancestor_of(edge_hit.collider),
		"perimeter collision prevents stepping off this edge")
	var controller := Controller.new()
	controller._status = Label.new()
	var options := Site.Plot.opening_defaults(Site.Plot.WALL_DOOR)
	var door_center := wall.to_local(Vector3(67.25, wall.global_position.y, 83)).x
	options.center = door_center
	check(controller._door_landing_error(wall, options, 1.0).is_empty(), "door can open onto a recess terrace")
	options.center = 2.0
	check(not controller._door_landing_error(house.get_node("ContourWallUpper0"), options, 1.0).is_empty(),
		"door cannot open over an outer edge")
	options.center = door_center
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	var staged := controller._stage_opening(wall, options, null, {}, Site.Plot.WALL_DOOR, changes, metadata)
	check(staged, "door stages through the existing facade tool")
	if staged:
		for change in changes:
			if change.removed != null: change.removed.free()
			if change.added != null: wall.add_child(change.added)
		for change in metadata: wall.set_meta(change.key, change.value)
	controller._status.free()
	controller.free()
	var split := site.edit_contour(lot, {}, house, 2, Vector2(6, 4), 1)
	check(split.has("node"), "split upper wall by grid point %s" % split.get("error", ""))
	if split.has("node"):
		var changed: Node3D = split.node
		var doors := changed.find_children("НаружнаяДверь", "", true, false)
		var door_at := Vector3.INF
		if doors.size() == 1: door_at = doors[0].get_parent().transform * doors[0].position
		check(doors.size() == 1 and doors[0].has_node("SwingLeaf/DoorPanelShape") and
			door_at.is_equal_approx(wall.transform * Vector3(door_center, 0.0, 0.0)),
			"split keeps one animated door at its original world position")
		check(changed.has_node("ContourWallUpper12") and Site.Plot.wall_end(changed.get_node("ContourWall0")) == 14.0,
			"split only updates the selected storey")
		for child in changed.find_children("*", "", true, false): child.owner = changed
		var packed := PackedScene.new()
		var path := "user://native-construction-test-storeys.tscn"
		check(packed.pack(changed) == OK and ResourceSaver.save(packed, path) == OK, "save contour storeys")
		var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		if saved != null:
			var reopened := saved.instantiate()
			check(reopened.has_node("PlotFloor2/SurfaceShape") and reopened.has_node("ContourWallUpper12")
				and reopened.find_children("НаружнаяДверь", "", true, false).size() == 1
				and reopened.get_meta(Site.STYLES) == changed.get_meta(Site.STYLES), "storeys, door and collider survive reopening")
			check(reopened.get_node("PlotRoof").find_children("RailingShape", "", true, false).size() == roof_outline.size(),
				"custom roof and guardrail survive wall split and save")
			reopened.free()
		else:
			check(false, "reopen contour storeys")
		changed.free()
	house.free()


func _check_independent_room_deck() -> void:
	var ground := PackedVector2Array([Vector2(4, 4), Vector2(14, 4), Vector2(14, 9),
		Vector2(8.5, 9), Vector2(8.5, 15), Vector2(4, 15)])
	var upper := Site.Math.rectangle_points(Rect2(5, 5, 9, 10))
	var deck := Site.Math.rectangle_points(Rect2(4, 4, 10, 11))
	var layout := {"walls": upper, "deck": deck}
	var rooms := [
		{"level": 0, "points": ground, "floor": 0, "ceiling": 0, "items": []},
		{"level": 1, "points": Site.Math.rectangle_points(Rect2(5, 5, 4, 10)), "floor": 0, "ceiling": 0, "items": []},
		{"level": 1, "points": Site.Math.rectangle_points(Rect2(9, 5, 5, 10)), "floor": 0, "ceiling": 0, "items": []}]
	var stair := {"a": Vector2(7, 7.75), "b": Vector2(7, 13), "width": 1.5}
	var storeys := PackedFloat32Array([3, 3])
	var built := Site.Rooms.build(rooms, stair, {}, ground, storeys, layout)
	check(built != null, "a stair can land in rooms with different outlines")
	if built == null: return
	var slab := built.get_node_or_null("ПерекрытиеВторогоЭтажа")
	var profile := Site.Rooms.stair_profiles(rooms, stair, {}, storeys)
	var hole: Rect2 = profile[0].hole
	check(slab != null and slab.get_child_count() == 4 and built.has_node("МежэтажнаяЛестница")
		and built.get_node("Стены").get_child_count() == 1,
		"upper facade is reused, and just the stair opening is cut through the shared deck")
	check(Site.Rooms.parts_around_hole(deck, hole).all(func(part: PackedVector2Array):
		return not Geometry2D.is_point_in_polygon(hole.get_center(), part)),
		"none of the deck pieces includes the stair opening")
	built.free()


func _check_room_placement_surfaces() -> void:
	var plate := {"tool": "room_surface", "variant": 0, "at": Vector2(0.3, 0.1)}
	var table := {"tool": "furnish", "variant": Site.Rooms.TABLE_VARIANT, "at": Vector2(2.0, 2.25),
		"turn": 1, "contents": [plate]}
	check(Site.Rooms.surface_item_error(table, plate, 0).is_empty()
		and not Site.Rooms.surface_item_error(table, plate).is_empty()
		and not Site.Rooms.surface_item_error(table, plate.merged({"at": Vector2(0.75, 0.34)}, true)).is_empty(),
		"surface constraints reject overlap and overhang, and allow editing the selected plate")
	var bounds := Rect2(0, 0, 5, 5)
	var room := {"points": Site.Math.rectangle_points(bounds), "items": [table]}
	check(Site.Rooms.item_error([room], 0, table, 0).is_empty()
		and not Site.Rooms.item_error([room], 0, table.merged({"variant": 1}, true), 0).is_empty(),
		"changing the table to a model without a support cannot discard its contents")
	var furniture := Site.Rooms.make_item(table)
	var child := furniture.get_node_or_null("НаПоверхности") as Node3D
	var pose := Site.Rooms.surface_transform(table, room, 0.0)
	check(child != null and (furniture.transform * child.position).is_equal_approx(pose * Vector3(0.3, 0, 0.1)),
		"runtime plate pose matches the rotated editor grid")
	furniture.free()
	var model := Node3D.new()
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.6, 0.8, 0.9)
	visual.mesh = box
	visual.position = Vector3(0, 0.4, 0)
	model.add_child(visual)
	var first := Node3D.new()
	first.name = "EmberSurfaceMin"
	first.position = Vector3(-0.65, 0.8, -0.35)
	model.add_child(first)
	var last := Node3D.new()
	last.name = "EmberSurfaceMax"
	last.position = Vector3(0.65, 0.8, 0.35)
	model.add_child(last)
	var surface := Site.SceneAssets.furniture_surface(model)
	check(is_equal_approx(float(surface.get("y", 0.0)), 0.8)
		and surface.get("bounds", Rect2()) == Rect2(-0.65, -0.35, 1.3, 0.7),
		"asset markers describe a usable table plane in mesh-local coordinates")
	last.position.y = 0.6
	check(Site.SceneAssets.furniture_surface(model).has("error"), "a tilted author support is rejected")
	model.free()


func _check_auto_furnishing() -> void:
	var planner = Controller.RoomFurnisher
	var kitchen := PackedVector2Array([
		Vector2(0, 0), Vector2(7, 0), Vector2(7, 3),
		Vector2(4, 3), Vector2(4, 6), Vector2(0, 6)])
	var plans := [
		[{"bounds": Rect2i(0, 0, 5, 4), "items": []}, {"bounds": Rect2i(5, 0, 3, 4), "items": []}],
		[{"points": kitchen, "items": []}, {"bounds": Rect2i(4, 3, 3, 3), "items": []}],
	]
	var entries: Array[Vector2] = [Vector2(1, 0.55)]
	for kind in plans.size():
		var plan: Array = plans[kind]
		var result: Dictionary = planner.propose(plan, 0, kind, entries, {})
		if result.get("items", []).size() != 2 or not plan[0].items.is_empty():
			errors.append("auto furnishing proposes two items without editing the source room")
			continue
		for wall: Dictionary in Site.Rooms.shared_walls(result.rooms):
			var options := Site.Rooms.passage_options(result.rooms, wall)
			if not Site.Rooms.passage_error(result.rooms, wall, options).is_empty():
				errors.append("auto furnishing blocks a shared doorway")
	var cramped := [{"bounds": Rect2i(0, 0, 1, 2), "items": []}]
	var rejected: Dictionary = planner.propose(cramped, 0, 0, [], {})
	if not rejected.has("error") or not cramped[0].items.is_empty():
		errors.append("auto furnishing refuses a bed without clearing the existing room")
	var catalog = Controller.FurnishCatalog
	var known := {}
	for id: String in catalog.BASIC:
		var data: Array = catalog.BASIC[id]
		known[id] = {"id": id, "title": data[1], "role": data[0],
			"item": {"tool": catalog.slot_for(data[0]), "variant": data[2], "at": Vector2.ZERO}}
	known["warehouse:abo_b002cm3j2a"] = {"id": "warehouse:abo_b002cm3j2a",
		"title": "Dining table", "role": "table", "item": {"tool": "furnish", "variant": 0}}
	var grouped: Array = catalog.specs(1, 1, false, known, catalog.CORE,
		{"table": "warehouse:abo_b002cm3j2a"}, 0)
	var separate: Array = catalog.specs(1, 1, false, known, catalog.CORE, {}, 0)
	if grouped.any(func(option: Dictionary): return option.role == "chair") \
			or separate.filter(func(option: Dictionary): return option.role == "chair").size() != 2:
		errors.append("dining sets must not get duplicate chairs")
	var stocked := [{ "bounds": Rect2i(0, 0, 8, 6), "items": [] }]
	var compact := [
		{"slot": "table", "role": "table", "id": "builtin:table", "title": "Table", "wall": false,
			"item": {"tool": "furnish", "variant": Site.Rooms.TABLE_VARIANT}},
		{"slot": "shelf", "role": "shelf", "id": "builtin:shelf", "title": "Shelf",
			"item": {"tool": "room_decor", "variant": 0}},
		{"slot": "light", "role": "light", "id": "builtin:pendant", "title": "Light",
			"item": {"tool": "pendant", "variant": 0}},
	]
	for i in 6:
		compact.append({"slot": "cup_%d" % i, "role": "cup", "id": "sample:cup", "title": "Cup", "near": "table",
			"item": {"tool": "room_surface", "variant": 0, "size": Vector3(0.14, 0.1, 0.13)}})
	var limited := planner.propose(stocked, 0, 1, [], {}, compact, 8)
	check(limited.get("total", 0) == 8 and stocked[0].items.is_empty(), "all supports count against the budget without editing the source")
	if not limited.has("rooms"): return
	var furnished: Dictionary = limited.rooms[0]
	check(furnished.items[0].contents.size() == 5 and furnished.wall_items.size() == 1
		and furnished.items[1].tool == "pendant" and Site.Rooms.wall_items_error(limited.rooms).is_empty(),
		"furnishing packs several items on a support and uses the normal wall and ceiling data")
	check(planner.propose(limited.rooms, 0, 1, [], {}, compact, 8).has("error"), "applying again at budget respects existing objects")
	_check_furnishing_groups(known)
	var loft_rooms: Array = []
	for level in 3:
		loft_rooms.append({"bounds": Rect2i(0, 0, 9, 8), "level": level, "items": []})
	var stair := {"a": Vector2(6, 1.25), "b": Vector2(6, 6.5), "width": 1.25,
		"upper": {1: {"a": Vector2(3, 1.25), "b": Vector2(3, 6.5), "width": 1.25}}}
	var profiles := Site.Rooms.stair_profiles(loft_rooms, stair, {})
	check(profiles.has(0) and profiles.has(1), "both flights use the same room and landing validator")
	var loft_plan: Array = catalog.specs(Controller.RoomFurnisher.RoomKind.STORAGE, 1, false, known, catalog.CORE, {}, 0)
	var furnished_loft := planner.propose(loft_rooms, 2, Controller.RoomFurnisher.RoomKind.STORAGE, [], profiles, loft_plan)
	check(furnished_loft.has("rooms")
		and Site.Rooms.stair_profiles(furnished_loft.rooms, stair, {}).has(1),
		"storage furniture leaves the second flight and attic landing clear")
	var shaft := Rect2(Vector2(3.79, 1.29), Vector2(0.42, 0.42))
	var floors := [{"bounds": Rect2i(0, 0, 4, 8), "level": 0, "items": []},
		{"bounds": Rect2i(0, 0, 8, 8), "level": 1, "items": []}]
	check(not Site.Rooms.flue_wall_error(Site.Rooms.flue_wall_layout(floors), 0, shaft).is_empty(),
		"a wall behind the stove does not authorize a freestanding column upstairs")
	floors[1].bounds = Rect2i(0, 0, 4, 8)
	check(Site.Rooms.flue_wall_error(Site.Rooms.flue_wall_layout(floors), 0, shaft).is_empty(),
		"aligned walls leave a supported route through both floors")
	var opening := {1: [[Vector2(4, 1), Vector2(4, 2)]]}
	check(not Site.Rooms.flue_wall_error(Site.Rooms.flue_wall_layout(floors, opening), 0, shaft).is_empty(),
		"an upper facade window cannot occupy the flue route")
	check(Site.Rooms.flue_intersects_opening(shaft, Vector2(4.3125, 1), Vector2(4.3125, 2)),
		"a facade opening includes clearance through the thickness of its masonry")


func _check_furnishing_groups(known: Dictionary) -> void:
	var planner = Controller.RoomFurnisher
	var catalog = Controller.FurnishCatalog
	var rooms := [{"bounds": Rect2i(0, 0, 5, 10), "items": []}]
	var window := {"a": Vector2(1, 0), "b": Vector2(3, 0)}
	var bedroom := catalog.specs(0, 1, false, known, catalog.CORE, {}, 0)
	var plan := planner.propose(rooms, 0, 0, [], {}, bedroom, 0, [window])
	var by_slot := _furnishing_floor_slots(plan)
	check(["bed", "storage", "bedside", "dresser", "basket"].all(func(slot: String): return by_slot.has(slot))
		and plan.windows == 1 and plan.window_target == 2, "bedroom puts down furniture first and reports missing daylight")
	check(plan.get("placements", []).any(func(part: Dictionary): return part.slot == "hooks" and part.wall),
		"bedroom has a wall-mounted rack at the bed")
	if by_slot.has("bed") and by_slot.has("storage"):
		var facing := Vector2.DOWN.rotated(-Site.Rooms.item_rotation(by_slot.bed))
		var delta: Vector2 = by_slot.storage.at - by_slot.bed.at
		check(delta.dot(facing) > Site.Rooms.item_size(by_slot.bed).z * 0.5
			and by_slot.storage.turn == by_slot.bed.turn, "chest sits across the bed's foot")
		if by_slot.has("bedside"):
			var bed_back: Vector2 = by_slot.bed.at - facing * Site.Rooms.item_size(by_slot.bed).z * 0.5
			var table_back: Vector2 = by_slot.bedside.at - facing * Site.Rooms.item_size(by_slot.bedside).z * 0.5
			check(absf((bed_back - table_back).dot(facing)) < 0.025
				and by_slot.bedside.turn == by_slot.bed.turn, "stool shares the bed's headboard wall")
	var wardrobe := {"tool": "furnish", "variant": Site.Rooms.WARDROBE_VARIANT, "at": Vector2(4.5, 2.5), "turn": 1}
	check(Site.Rooms.item_error(rooms, 0, wardrobe).is_empty(), "wardrobe fits by its actual footprint along the wall")
	wardrobe.at = Vector2(4.75, 2.5)
	check(not Site.Rooms.item_error(rooms, 0, wardrobe).is_empty(), "wardrobe footprint cannot intersect wall")
	var kitchen := PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(10, 5),
		Vector2(4.5, 5), Vector2(4.5, 11), Vector2(0, 11)])
	var kitchen_specs := catalog.specs(1, 1, false, known, catalog.CORE, {}, 0)
	var rich := catalog.specs(1, 2, false, known, catalog.CORE, {}, 0)
	check(rich.any(func(spec: Dictionary): return spec.id == "builtin:large_table")
		and rich.filter(func(spec: Dictionary): return spec.role == "chair").size() == 4
		and rich.any(func(spec: Dictionary): return spec.role == "rug"),
		"wealthy layout keeps the same roles and extends the table group")
	var roof := Site.Plot.make_polygon_slab("Roof", PackedVector2Array([Vector2(-1, -1), Vector2(11, -1),
		Vector2(11, 12), Vector2(-1, 12)]), 5.6, 5.8, StandardMaterial3D.new())
	var roof_faces := Site.Rooms.flue_roof_faces(roof)
	for mirror in [false, true]:
		var outline := PackedVector2Array()
		for point in kitchen:
			outline.append(Vector2(10 - point.x, point.y) if mirror else point)
		var recipe := planner.propose([{"points": outline, "items": []}], 0, 1, [], {}, kitchen_specs, 0, [], [], roof_faces)
		var placed := _furnishing_floor_slots(recipe)
		var dining := Rect2(0, 0, 5.5, 5) if mirror else Rect2(4.5, 0, 5.5, 5)
		var work := Rect2(5.5, 5, 4.5, 6) if mirror else Rect2(0, 5, 4.5, 6)
		check(placed.has("hearth") and ["counter", "sideboard"].all(func(slot: String): return placed.has(slot) and work.has_point(placed[slot].at))
			and ["table", "chair_a", "chair_b"].all(func(slot: String): return placed.has(slot) and dining.has_point(placed[slot].at)),
			"kitchen and dining use distinct wings even when the contour is mirrored")
		if recipe.has("rooms"):
			var chimney := Site.Rooms.flues(recipe.rooms, roof, {}, Site.Rooms.STOREY_HEIGHT, PackedFloat32Array())
			check(chimney.get("node") != null, "a placed hearth creates a shaft to the roof")
			if chimney.get("node") != null:
				var first := (chimney.node.get_node("Шахта") as MeshInstance3D).get_aabb().size.y
				roof.position.y += 0.3
				var moved := Site.Rooms.flues(recipe.rooms, roof, {}, Site.Rooms.STOREY_HEIGHT, PackedFloat32Array())
				check(moved.get("node") != null and is_equal_approx(
					(moved.node.get_node("Шахта") as MeshInstance3D).get_aabb().size.y, first + 0.3),
					"adjusting the roof also adjusts the connected shaft")
				roof.position.y -= 0.3
				if moved.get("node") != null: moved.node.free()
				chimney.node.free()
			var utensils := catalog.specs(1, 1, true, known, catalog.CORE, {}, 1)
			var decorated := planner.propose(recipe.rooms, 0, 1, [], {}, utensils)
			check(not decorated.has("error") and decorated.items.is_empty()
				and decorated.placements.all(func(part: Dictionary): return part.surface >= 0),
				"a separate utensils pass reuses the placed table without moving any floor furniture")
			if decorated.has("rooms"):
				check(planner.propose(decorated.rooms, 0, 1, [], {}, utensils).has("error"),
					"repeating the utensils pass does not duplicate its slots")
	roof.free()


func _furnishing_floor_slots(plan: Dictionary) -> Dictionary:
	var result := {}
	for placement: Dictionary in plan.get("placements", []):
		if placement.surface < 0 and not placement.get("wall", false):
			result[placement.slot] = plan.rooms[0].items[placement.index]
	return result


func _check_room_templates() -> void:
	var plate := {"tool": "room_surface", "variant": 0, "at": Vector2(0.3, 0.1)}
	var table := {"tool": "furnish", "variant": Site.Rooms.TABLE_VARIANT, "at": Vector2(2.0, 2.25),
		"turn": 1, "contents": [plate]}
	var origin := Vector2(9, 5)
	var source := {"points": Site.Math.rectangle_points(Rect2(origin, Vector2(5, 10))), "level": 1,
		"floor": 1, "ceiling": 0, "items": [table], "floor_origin": origin - Vector2(0.25, 0),
		"wall_items": [{"wall_at": origin + Vector2(5, 3.5), "normal": Vector2.LEFT,
			"tool": "room_decor", "variant": 0, "height": 1.4, "size": Site.Rooms.SHELF_SIZE}]}
	var recipe := Site.Rooms.pack_template(source, "Комната со столом")
	var target_origin := Vector2(4, 4)
	var target := {"points": Site.Math.rectangle_points(Rect2(target_origin, Vector2(5, 10))),
		"floor": 0, "ceiling": 0, "items": [], "height_m": 2.6}
	var plan := Site.Rooms.template_plan([target], recipe, Vector2(5, 5), 0, 0)
	check(plan.has("rooms"), "room template fits a compatible room in another house")
	if not plan.has("rooms"): return
	var placed: Dictionary = plan.rooms[0]
	check(placed.items == source.items and placed.wall_items[0].wall_at == target_origin + Vector2(5, 3.5)
		and placed.floor_origin == target_origin - Vector2(0.25, 0) and placed.height_m == 2.6,
		"portable arrangement, wall attachment and floor phase move while the receiving height stays")
	check(target.items.is_empty() and source.wall_items[0].wall_at == origin + Vector2(5, 3.5),
		"planning a room template does not mutate source or destination")
	var different := target.merged({"points": Site.Math.rectangle_points(Rect2(target_origin, Vector2(6, 10)))}, true)
	check(Site.Rooms.template_plan([different], recipe, target_origin, 0, 0).has("error")
		and Site.Rooms.template_plan([placed], recipe, target_origin, 0, 0).has("error"),
		"room template rejects an incompatible outline and an already furnished room")
	var empty := Site.Rooms.template_plan([], recipe, Vector2(18, 12), 0, -1)
	check(empty.has("rooms") and empty.outline == Site.Math.rectangle_points(Rect2(18, 12, 5, 10)),
		"room template can add its own contour to unoccupied floor")


func _check_pitched_roofs(site: Site) -> void:
	var form := Site.Plot.ContourRoof.HIPPED
	var lot := {"id": "pitched_roof", "kind": "construction", "bounds": Rect2i(56, 75, 22, 22)}
	var frame := Transform2D(0.0, Vector2(59, 79))
	var shapes := {
		"rect": [Vector2(0, 0), Vector2(14, 0), Vector2(14, 8), Vector2(0, 8)],
		"hook": [Vector2(0, 0), Vector2(14, 0), Vector2(14, 4), Vector2(6, 4), Vector2(6, 12), Vector2(0, 12)],
		"crossbar": [Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(10, 4), Vector2(10, 0),
			Vector2(14, 0), Vector2(14, 12), Vector2(10, 12), Vector2(10, 8), Vector2(4, 8), Vector2(4, 12), Vector2(0, 12)],
		"chamfer": [Vector2(1, 0), Vector2(11, 0), Vector2(14, 3), Vector2(14, 7), Vector2(10, 11), Vector2(0, 11), Vector2(0, 1)],
		"tower": [Vector2(0, 0), Vector2(5, 0), Vector2(5, 5), Vector2(0, 5)],
	}
	for label in shapes:
		var points := PackedVector2Array(shapes[label])
		var pitch := 60.0 if label == "tower" else 42.0
		var styles := {"stone_apron": false, "roof": 0, "roof_texture": 2, Site.CONTOUR: {"frame": frame, "points": points},
			Site.CONTOUR_ROOF: {"form": form, "pitch_deg": pitch, "guardrail": true}}
		if label == "crossbar":
			styles[Site.CONTOUR].points = PackedVector2Array([Vector2(0, 0), Vector2(14, 0), Vector2(14, 12), Vector2(0, 12)])
			styles[Site.CONTOUR][Site.UPPER_CONTOUR] = {"points": points}
		var result := site.make_house(lot, {}, styles)
		check(result.has("node"), "hipped roof fits %s %s" % [label, result.get("error", "")])
		if not result.has("node"): continue
		var house: Node3D = result.node
		var roof := house.get_node("PlotRoof") as StaticBody3D
		var cover := roof.get_node_or_null("Slopes") as MeshInstance3D
		check(cover != null and cover.get_aabb().size.y > 1.0 and roof.has_node("SlopesShape")
			and roof.find_children("RailingShape", "", true, false).is_empty(), "solid pitched surface above the eaves at " + label)
		var trim := roof.get_node_or_null("SlopesCovering") as MeshInstance3D
		check(trim != null and roof.has_node("SlopesCoveringShape") and not roof.has_node("SlopesTiles"),
			"tile profile uses one lightweight mesh at the edges and ridge on " + label)
		var expected_valleys := 4 if label == "crossbar" else (1 if label == "hook" else 0)
		var lining := roof.get_node_or_null("SlopesValleys") as MeshInstance3D
		var valley_faces := lining.mesh.get_faces().size() if lining != null else 0
		check(valley_faces == expected_valleys * 24,
			"only the real inside folds get troughs on %s (mesh vertices %d)" % [label, valley_faces])
		if cover != null and label == "tower":
			check(is_equal_approx(cover.get_aabb().size.y, 2.75 * tan(deg_to_rad(pitch))),
				"all four steep sides of a square converge at the intended apex")
		if label == "crossbar":
			site.props.add_child(house)
			await physics_frame
			await physics_frame
			var base := house.get_node("PlotFloor") as Node3D
			var eave := Site.contour_roof_base(styles, base.position.y) + Site.CONTOUR_ROOF_THICKNESS
			var space := roof.get_world_3d().direct_space_state
			for station: Vector3 in [Vector3(61.4, 1.85, 81), Vector3(66, 2.25, 85), Vector3(62.55, 0.7, 83.45)]:
				var start := Vector3(station.x, eave + 12.0, station.z)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 12.1))
				var expected := eave + station.y * tan(deg_to_rad(pitch))
				var tolerance := 0.13 if station.z == 85.0 else 0.01
				check(hit.get("collider") == roof and absf(Vector3(hit.get("position", Vector3.INF)).y - expected) < tolerance,
					"hipped top remains physically continuous through ridge and valley at " + str(station))
			var recess := Vector3(66, eave + 12, 81)
			check(space.intersect_ray(PhysicsRayQueryParameters3D.create(recess, recess - Vector3.UP * 12.1)).is_empty(),
				"upper roof preserves the open terrace recess")
		for child in house.find_children("*", "", true, false): child.owner = house
		var packed := PackedScene.new()
		var path := "user://native-roof-%s.tscn" % label
		check(packed.pack(house) == OK and ResourceSaver.save(packed, path) == OK, "save hipped " + label)
		if label == "crossbar":
			var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
			if saved != null:
				var reopened := saved.instantiate()
				check(reopened.has_node("PlotRoof/SlopesShape") and reopened.has_node("ContourWallUpper2")
					and reopened.has_node("PlotRoof/SlopesCoveringShape") and reopened.has_node("PlotRoof/SlopesValleys")
					and reopened.get_meta(Site.STYLES).roof_texture == 2
					and reopened.get_meta(Site.STYLES)[Site.CONTOUR_ROOF] == styles[Site.CONTOUR_ROOF],
					"hipped geometry, both floors and slope settings reopen from disk")
				reopened.free()
			else:
				check(false, "reopen hipped construction")
		house.free()
	var outline := PackedVector2Array(shapes.rect)
	var styles := {"roof_texture": 0, Site.CONTOUR: {"frame": frame, "points": outline},
		Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.GABLE, "pitch_deg": 45.0}}
	for across_x in [false, true]:
		styles[Site.CONTOUR_ROOF].across_x = across_x
		var result := site.make_contour_roof(lot, styles, 6.0)
		check(result.has("node"), "gable roof uses either grid axis")
		if not result.has("node"): continue
		var roof: Node3D = result.node
		var mesh := roof.get_node("Slopes") as MeshInstance3D
		var ends := roof.find_children("GableWall*", "StaticBody3D", false, false)
		check(ends.size() == outline.size() and ends.any(func(end: Node): return end.has_node("GableShape"))
			and is_equal_approx(mesh.get_aabb().size.y, 7.25 if across_x else 4.25),
			"wall-aligned gables close the ends and the ridge rotates to the requested axis")
		check(ends.any(func(end: Node): return end.has_node("GableTie") and end.has_node("GableBrace")),
			"contour gables use the timber tie and braces")
		var slab := (roof.get_node("Surface") as MeshInstance3D).get_aabb()
		var fascias := roof.get_node_or_null("EaveFascia") as MeshInstance3D
		check(fascias != null and is_equal_approx(fascias.get_aabb().size.x, mesh.get_aabb().size.x)
			and is_equal_approx(fascias.get_aabb().size.z, mesh.get_aabb().size.z)
			and slab.size.x < mesh.get_aabb().size.x and slab.size.z < mesh.get_aabb().size.z,
			"gable eave and rake follow the pitched cover; flat ceiling stops inside the walls")
		check(not roof.has_node("SlopesCovering") and not roof.has_node("SlopesValleys"), "smooth finish keeps the same bare geometry")
		roof.free()


func _check_preset_contour(site: Site) -> void:
	var lot := {"id": "preset_contour", "kind": "construction", "bounds": Rect2i(57, 50, 22, 22)}
	for preset in [0, 1]:
		var legacy := site.make_house(lot, {}, {"house": preset, "decor": 1, "rotation_deg": 18.0})
		check(legacy.has("node"), "build a saved preset fixture: %s" % legacy.get("error", ""))
		if not legacy.has("node"): continue
		var house := legacy.node as Node3D
		var floor := house.get_node("PlotFloor") as Node3D
		var saved_pose := floor.transform
		var attachments := {}
		if preset == 1:
			for wall: Node3D in house.find_children("*", "Node3D", false, false):
				if not wall.has_node("Wall") or wall.name == &"Annex": continue
				if int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 1 and not attachments.has(Site.BALCONY):
					var balcony := site.make_house_balcony(lot, wall, {"width": 2.5, "depth": 1.5,
						"station": 0.5, "columns": false, "rail": 0})
					if balcony.has("node"):
						balcony.node.name = "SavedBalcony"
						house.add_child(balcony.node)
						attachments[Site.BALCONY] = balcony.node.name
				if int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0 and not attachments.has(Site.YARD_WALL):
					var wing := site.make_yard_wall(lot, wall, {"fraction": 0.2, "vector": Vector2(0, 1.8),
						"height": 1.5, "depth": 0.2, "host": wall.name})
					if wing.has("node"):
						wing.node.name = "SavedYardWall"
						house.add_child(wing.node)
						attachments[Site.YARD_WALL] = wing.node.name
			check(attachments.size() == 2, "the legacy house starts with a balcony and a connected yard wall")
		var error := site.use_house_contour(house)
		check(error.is_empty(), "read the saved preset as the same editable contour: " + error)
		if not error.is_empty():
			house.free()
			continue
		var styles: Dictionary = house.get_meta(Site.STYLES)
		check(styles[Site.CONTOUR].has(Site.UPPER_CONTOUR) == (preset == 1)
			and floor.transform.is_equal_approx(saved_pose), "adopting the contour preserves the floor and storey count")
		var windows := {}
		for wall: Node3D in house.find_children("ContourWall*", "Node3D", false, false):
			if not wall.has_node("Wall") or Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_WINDOW: continue
			windows[wall.name] = Site.Plot.placed_opening_options(wall, 1.0)
		check(not windows.is_empty(), "the preset's existing windows have contour IDs")
		var built := site.make_house(lot, {}, styles, house)
		check(built.has("node"), "the ordinary contour builder can rebuild an adopted preset: %s" % built.get("error", ""))
		if built.has("node"):
			var edited := built.node as Node3D
			var keep := true
			for name in windows:
				var wall := edited.get_node_or_null(NodePath(name)) as Node3D
				keep = keep and wall != null and Site.Plot.placed_opening_kind(wall) == Site.Plot.WALL_WINDOW \
					and Site.Plot.placed_opening_options(wall, 1.0).get("flower_box", false) == windows[name].get("flower_box", false)
			check(keep and is_equal_approx(edited.get_node("PlotFloor").position.y, saved_pose.origin.y),
				"rebuilding via the contour preserves existing windows, planters and floor height")
			if not attachments.is_empty():
				for child in edited.find_children("*", "", true, false): child.owner = edited
				var packed := PackedScene.new()
				var path := "user://adopted-house-attachments.tscn"
				check(packed.pack(edited) == OK and ResourceSaver.save(packed, path) == OK,
					"save adopted house with attachments")
				var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
				if saved != null:
					var reopened := saved.instantiate()
					for key: StringName in attachments:
						var attachment := reopened.get_node_or_null(NodePath(attachments[key])) as Node3D
						check(attachment != null and attachment.has_meta(key)
							and str(attachment.get_meta(key).host).begins_with("ContourWall")
							and reopened.has_node(NodePath(attachment.get_meta(key).host)),
							"the reopened attachment keeps its wall: " + str(key))
					reopened.free()
				else:
					check(false, "reopen adopted house with attachments")
			edited.free()
		house.free()
	var recipe := Resource.new()
	recipe.set_meta(&"house_styles", {"house": 0, "decor": 1})
	var variant := site.make_house_variant(lot, {}, recipe)
	check(variant.has("node") and variant.node.get_meta(Site.STYLES).has(Site.CONTOUR),
		"a compatible saved variant is placed into the same contour editor")
	if variant.has("node"): variant.node.free()


func _check_legacy_house_features(site: Site) -> void:
	var lot := {"id": "legacy_features", "kind": "construction", "bounds": Rect2i(54, 46, 26, 26)}
	var settings := {"house": 1, "roof": 0, "rotation_deg": 17.0, "wing_side": 1, "wing_width_m": 2.0,
		"wing_length_m": 2.0, "chimney": true, "chimney_cap": 2, "dormer": 2, "gable_window": true,
		"roof_overhang_axes": Vector2(0.35, 0.50), "roof_texture": 1}
	for side in [false, true]:
		var legacy := site.make_house(lot, {}, settings.merged({"wing_on_side": side}, true))
		check(legacy.has("node"), "build old house with wing and detailed roof: " + str(legacy.get("error", "")))
		if not legacy.has("node"): continue
		var house := legacy.node as Node3D
		var wing_wall := house.get_node("WingWall5") as Node3D
		var opening := Site.Plot.opening_defaults(Site.Plot.WALL_WINDOW)
		opening.center = Site.Plot.wall_end(wing_wall) * 0.5
		opening.width = 0.75
		var facade := Site.Plot.window_wall_finish(wing_wall)
		var window := Site.Plot.remake_opening_wall(wing_wall, opening, facade.color, facade.finish, 1.0, null, Site.Plot.WALL_WINDOW)
		check(window != null, "add a saved window to wing")
		if window != null:
			house.remove_child(wing_wall)
			wing_wall.free()
			window.name = "WingWall5"
			window.set_meta(Site.WING_PART, true)
			house.add_child(window)
			wing_wall = window
		var old_pose := wing_wall.transform
		var error := site.use_house_contour(house)
		check(error.is_empty(), "migrate covered wing and existing roof inserts: " + error)
		if error.is_empty():
			var styles: Dictionary = house.get_meta(Site.STYLES)
			var built := site.make_house(lot, {}, styles, house)
			check(built.has("node"), "rebuild attached wing and roof details through the contour: " + str(built.get("error", "")))
			if built.has("node"):
				var current: Node3D = built.node
				var roof := current.get_node("PlotRoof/Roof")
				var migrated := current.get_node("WingWall5") as Node3D
				check(current.has_node("WingRoof/Roof/Deck") and migrated.transform.origin.distance_to(old_pose.origin) < 0.001
					and Site.Plot.placed_opening_kind(migrated) == Site.Plot.WALL_WINDOW, "wing keeps its place and its window")
				check(roof.has_node("Dormer/WindowPane") and roof.has_node("ChimneyCap")
					and roof.has_node("GableFront/WindowPane")
					and not roof.find_children("*Shape*", "CollisionShape3D", true, false).is_empty(),
					"roof retains window meshes, chimney cap and collision")
				var variant := site.pack_house_variant(current, lot)
				check(variant.has("recipe"), "pack a migrated detailed wing as a reusable variant")
				var draft := Site.contour_house_dimensions(styles, Vector2(6.5, 4.75), deg_to_rad(22.0))
				var resized := site.make_house(lot, {}, styles.merged(draft, true), current)
				check(resized.has("node") and resized.node.has_node("WingRoof/Roof/Deck")
					and resized.node.has_node("PlotRoof/Roof/Dormer/WindowPane"),
					"resizing and rotating preserves the attached modules: " + str(resized.get("error", "")))
				if resized.has("node"): resized.node.free()
				current.free()
		house.free()
	var saved := site.make_house(lot, {}, {"house": 0, "roof_shape": Site.Layout.ROOF_PARAPET, "roof_rise_m": 1.25})
	check(saved.has("node"), "build saved parapet preset")
	if not saved.has("node"): return
	var house: Node3D = saved.node
	var error := site.use_house_contour(house)
	check(error.is_empty(), "migrate the saved parapet: " + error)
	if error.is_empty():
		var rebuilt := site.make_house(lot, {}, house.get_meta(Site.STYLES), house)
		check(rebuilt.has("node") and rebuilt.node.has_node("PlotRoof/Парапет/ParapetFront"),
			"the shared flat roof builds the original parapet module")
		if rebuilt.has("node"): rebuilt.node.free()
	house.free()


func _check_shared_facade_slide() -> void:
	var rooms := Site.Rooms
	var original := PackedVector2Array([Vector2.ZERO, Vector2(4, 0), Vector2(8, 0),
		Vector2(8, 4), Vector2(0, 4)])
	var move := rooms.slide_shell_wall(original, 1, -0.25)
	check(move.has("points") and move.points[0] == Vector2(0, 0.25)
		and move.points[1] == Vector2(4, 0.25) and move.points[2] == Vector2(8, 0.25),
		"two collinear facade sections shift as one wall")
	if not move.has("points"): return
	var plan := [{"level": 0, "points": Site.Math.rectangle_points(Rect2(0, 0, 4, 4)),
		"items": [{"at": Vector2(2.0, 2.0)}], "wall_items": [{"wall_at": Vector2(2.0, 0.0)}]},
		{"level": 0, "points": Site.Math.rectangle_points(Rect2(4, 0, 4, 4)), "items": []}]
	var draft := rooms.reshape_shell_rooms(plan, move, move.points)
	check(draft.has("rooms"), "both attached rooms follow the moved facade: " + str(draft.get("error", "")))
	if not draft.has("rooms"): return
	var walls := rooms.shared_walls(draft.rooms, 0)
	check(walls.size() == 1 and walls[0].a.distance_to(Vector2(4, 0.25)) < 0.001
		and walls[0].b.distance_to(Vector2(4, 4)) < 0.001, "the partition stays attached to both rooms")
	var first: Dictionary = draft.rooms[0]
	check(rooms.bounds(first.points).position + first.items[0].at == Vector2(2.0, 2.0)
		and first.wall_items[0].wall_at == Vector2(2.0, 0.25),
		"floor furniture stays put and wall mounts follow the shifted wall")
	check(rooms._on_shell({"a": Vector2(1, 0.25), "b": Vector2(7, 0.25)}, move.points),
		"the room does not create a duplicate wall over multiple facade sections")
	check(rooms.slide_shell_wall(original, 1, -6.0).has("error"), "invalid wall movement is refused")


func _check_room_house_contour(site: Site) -> void:
	var lot := {"id": "room_house_contour", "kind": "construction", "bounds": Rect2i(57, 50, 22, 22)}
	var preset := site.make_house(lot, {}, {"house": 1, "rotation_deg": 18.0})
	check(preset.has("node"), "build saved house for room migration")
	if not preset.has("node"): return
	var result := site.with_shared_interior(preset.node)
	preset.node.free()
	check(result.has("node"), "build room layout for old preset")
	if not result.has("node"): return
	var house := result.node as Node3D
	var rooms := house.get_node(NodePath(Site.Rooms.NAME)) as Node3D
	var cutaway := house.get_node("ВнутриДома") as EmberCutawayVolume
	var entry := site.entrance_frame(house)
	var error := site.use_house_contour(house)
	check(error.is_empty() and house.get_node(NodePath(Site.Rooms.NAME)) == rooms
		and site.entrance_frame(house).is_equal_approx(entry), "old embedded rooms adopt contour without moving the entrance")
	if error.is_empty():
		var roof := house.get_node("PlotRoof") as Node3D
		var styles: Dictionary = house.get_meta(Site.STYLES)
		var replacement := site.make_contour_roof(lot, styles, house.position.y)
		check(replacement.has("node"), "the same contour builder supplies a valid replacement roof")
		var hole := Rect2(1.25, 1.25, 2.0, 1.25)
		var foundation := site._moved_house_foundation(house, house.get_node("PlotFloor"), house.position.y - 0.25, hole)
		check(foundation != null and foundation.find_children("SurfaceShape", "CollisionShape3D", true, false).size() >= 2,
			"basement foundation keeps collision on each side of the stair opening")
		if foundation != null:
			var center := hole.get_center()
			check(foundation.find_children("Surface", "MeshInstance3D", true, false).all(func(mesh: MeshInstance3D):
				var bounds := Site.Rooms.node_under(mesh, foundation) * mesh.get_aabb()
				return not Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z)).has_point(center)),
				"no foundation panel covers the stair opening")
			foundation.free()
		if replacement.has("node"):
			var new_roof := replacement.node as Node3D
			var cover := Site.room_cover_paths(new_roof, cutaway, rooms)
			roof.free()
			house.add_child(new_roof)
			check(new_roof.is_ancestor_of(cutaway.get_node_or_null(cover.roof_path))
				and cover.ceiling_paths.size() == Site.Rooms.read(house).size()
				and cover.ceiling_paths.all(func(path: NodePath): return rooms.is_ancestor_of(cutaway.get_node_or_null(path))),
				"cutaway persists stable roof and room links; derived roof pieces are discovered at runtime")
	house.free()


func _check_roof_dimensions(site: Site) -> void:
	var geometry = Site.Plot.ContourRoof
	var lot := {"id": "roof_dimensions", "kind": "construction", "bounds": Rect2i(56, 75, 22, 22)}
	var frame := Transform2D(0.0, Vector2(59, 79))
	var walls := PackedVector2Array([Vector2.ZERO, Vector2(6, 0), Vector2(6, 4), Vector2(10, 4),
		Vector2(10, 0), Vector2(14, 0), Vector2(14, 12), Vector2(10, 12), Vector2(10, 7),
		Vector2(6, 7), Vector2(6, 12), Vector2(0, 12)])
	var styles := {"roof_texture": 2, "stone_apron": false, Site.CONTOUR: {"frame": frame, "points": walls},
		Site.CONTOUR_ROOF: {"form": geometry.HIPPED, "rise_m": 3.8}}
	var outline := Site.contour_roof_outline(styles)
	var first := outline.find(Vector2(6.25, -0.25))
	var last := outline.find(Vector2(9.75, -0.25))
	var expanded: PackedVector2Array = geometry.straightened_outline(outline, first, last)
	check(not expanded.is_empty() and Geometry2D.is_point_in_polygon(Vector2(8, 1), expanded)
		and not Geometry2D.is_point_in_polygon(Vector2(8, 11), expanded)
		and geometry.straightened_outline(outline, 0, 1).is_empty(), "straight eave fills only the chosen recess")
	var highest := site.make_house(lot, {}, styles)
	check(highest.has("node"), "build roof by exact rise %s" % highest.get("error", ""))
	if highest.has("node"):
		var mesh := highest.node.get_node("PlotRoof/Slopes") as MeshInstance3D
		check(is_equal_approx(mesh.get_aabb().size.y, 3.8), "highest roof point is exactly 3.8 m above the eaves")
		_save_roof_dimensions(highest.node, "roof-rise")
		highest.node.free()
	styles[Site.CONTOUR_ROOF].cut_m = 1.35
	var clipped := site.make_house(lot, {}, styles)
	check(clipped.has("node"), "hipped roof accepts horizontal cut %s" % clipped.get("error", ""))
	if clipped.has("node"):
		var house := clipped.node as Node3D
		site.props.add_child(house)
		var roof := house.get_node("PlotRoof") as StaticBody3D
		var deck := roof.get_node_or_null("TopDeck") as MeshInstance3D
		var base := house.get_node("PlotFloor") as Node3D
		var top_y := Site.contour_roof_base(styles, base.position.y) + Site.CONTOUR_ROOF_THICKNESS + 1.35
		check(deck != null and is_equal_approx(deck.get_aabb().position.y, top_y)
			and is_zero_approx(deck.get_aabb().size.y) and roof.has_node("TopDeckShape"),
			"hipped cut is a roof surface at one exact elevation")
		await physics_frame
		await physics_frame
		var space := roof.get_world_3d().direct_space_state
		for x in [62.0, 67.0, 71.0]:
			var at := Vector3(x, top_y + 1.0, 84.5)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at - Vector3.UP * 2.0))
			check(hit.get("collider") == roof and absf(Vector3(hit.get("position", Vector3.INF)).y - top_y) < 0.015,
				"covered sections of the flat top have one support height at %.1f" % x)
		_save_roof_dimensions(house, "roof-cut")
		house.free()
	if not expanded.is_empty():
		styles[Site.CONTOUR_ROOF].points = expanded
		var porch := site.make_house(lot, {}, styles)
		check(porch.has("node"), "straightened roof commits over the same walls %s" % porch.get("error", ""))
		if porch.has("node"):
			var house := porch.node as Node3D
			check(house.get_meta(Site.STYLES)[Site.CONTOUR].points == walls, "straight eave leaves the walls unchanged")
			_save_roof_dimensions(house, "roof-straight-eave")
			house.free()
	styles[Site.CONTOUR_ROOF].erase("points")
	styles[Site.CONTOUR_ROOF].form = geometry.GABLE
	var pitched := site.make_contour_roof(lot, styles, 6.0)
	check(pitched.has("node"), "gable roof accepts the same cut")
	if pitched.has("node"):
		var roof := pitched.node as Node3D
		var top := roof.get_node("TopDeck") as MeshInstance3D
		var gable_top := -INF
		for wall: Node3D in roof.find_children("GableWall*", "StaticBody3D", false, false):
			var gable := wall.get_node("Gable") as MeshInstance3D
			gable_top = maxf(gable_top, (wall.transform * gable.get_aabb()).end.y)
		check(gable_top < top.get_aabb().end.y and top.get_aabb().end.y - gable_top < 0.02,
			"gable ends meet the flat cut without leaving a hole or protruding above it")
		roof.free()


func _save_roof_dimensions(house: Node3D, name: String) -> void:
	for child in house.find_children("*", "", true, false): child.owner = house
	var packed := PackedScene.new()
	var path := "user://native-%s.tscn" % name
	check(packed.pack(house) == OK and ResourceSaver.save(packed, path) == OK, "save " + name)
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if saved == null:
		check(false, "reopen " + name)
		return
	var reopened := saved.instantiate()
	check(reopened.get_meta(Site.STYLES) == house.get_meta(Site.STYLES)
		and reopened.has_node("PlotRoof/TopDeckShape") == house.has_node("PlotRoof/TopDeckShape"), "reopen roof limits and geometry " + name)
	reopened.free()


func _check_shared_ridge(site: Site) -> void:
	var lot := {"id": "ridge", "kind": "construction", "bounds": Rect2i(56, 75, 22, 22)}
	var frame := Transform2D(0.0, Vector2(59, 79))
	var shapes := {
		"hook": PackedVector2Array([Vector2.ZERO, Vector2(14, 0), Vector2(14, 4), Vector2(6, 4), Vector2(6, 12), Vector2(0, 12)]),
		"crossbar": PackedVector2Array([Vector2.ZERO, Vector2(6, 0), Vector2(6, 4), Vector2(10, 4),
			Vector2(10, 0), Vector2(14, 0), Vector2(14, 12), Vector2(10, 12), Vector2(10, 7),
			Vector2(6, 7), Vector2(6, 12), Vector2(0, 12)]),
	}
	var probes := {
		"hook": [Vector2(3, 6), Vector2(3, 2), Vector2(8, 2)],
		"crossbar": [Vector2(3, 3.5), Vector2(3, 5.5), Vector2(7, 5.5), Vector2(12, 5.5), Vector2(12, 8)],
	}
	for label in shapes:
		for shared in [false, true]:
			var styles := {"roof_texture": 2, "stone_apron": false, Site.CONTOUR: {"frame": frame, "points": shapes[label]},
				Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.HIPPED, "rise_m": 3.8, "shared_ridge": shared}}
			var result := site.make_house(lot, {}, styles)
			check(result.has("node"), "ridge assemblies on %s %s" % [label, result.get("error", "")])
			if not result.has("node"): continue
			var house: Node3D = result.node
			var roof := house.get_node("PlotRoof") as StaticBody3D
			var decoration := roof.get_node("SlopesCoveringShape") as CollisionShape3D
			# Measure the structural surface below the centimetres of decorative cap.
			decoration.disabled = true
			site.props.add_child(house)
			await physics_frame
			await physics_frame
			var floor := house.get_node("PlotFloor") as Node3D
			var eave := Site.contour_roof_base(styles, floor.position.y) + Site.CONTOUR_ROOF_THICKNESS
			var space := roof.get_world_3d().direct_space_state
			var lowest := INF
			var highest := -INF
			for at: Vector2 in probes[label]:
				var world := frame * at
				var start := Vector3(world.x, eave + 6.0, world.y)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 6.01))
				check(hit.get("collider") == roof, "ridge remains continuous on %s at %s" % [label, at])
				var support: Vector3 = hit.get("position", Vector3.INF)
				lowest = minf(lowest, support.y)
				highest = maxf(highest, support.y)
			if shared:
				check(absf(lowest - eave - 3.8) < 0.002 and absf(highest - eave - 3.8) < 0.002
					and roof.has_node("SlopesValleys") and not roof.has_node("TopDeckShape"),
					"shared %s has connected sharp ridges at the same height and keeps valleys" % label)
			else:
				check(highest - lowest > 0.25, "ordinary roof gives the narrow wing a lower crest on " + label)
			decoration.disabled = false
			_save_roof_dimensions(house, "ridge-%s-%s" % [label, "shared" if shared else "ordinary"])
			house.free()
	var diagonal := PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(10, 4), Vector2(0, 8)])
	var styles := {Site.CONTOUR: {"frame": frame, "points": diagonal},
		Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.HIPPED, "rise_m": 3.8, "shared_ridge": true}}
	var denied := site.make_contour_roof(lot, styles, 6.0)
	check(denied.has("error") and str(denied.error).contains("вдоль сетки"), "shared mode validates diagonal contours")
	if denied.has("node"): denied.node.free()


func _check_round_part(site: Site) -> void:
	var grid := Transform2D(0.0, Vector2(66, 85))
	var span := PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(8, 7), Vector2(0, 7)])
	var lot := {"id": "round_part", "kind": "construction", "bounds": Rect2i(56, 71, 30, 30)}
	var styles := {"stone_apron": false, Site.CONTOUR: {"frame": grid, "points": span},
		Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.GABLE, "rise_m": 2.4}}
	var hall := site.make_house(lot, {}, styles)
	check(hall.has("node"), "round part has an ordinary host building")
	if not hall.has("node"): return
	var house: Node3D = hall.node
	site.props.add_child(house)
	var wall := house.get_node("ContourWall0") as Node3D
	var passage := Site.Plot.opening_defaults(Site.Plot.WALL_PASSAGE).merged({"center": 4.0, "width": 1.5})
	var details := Site.ROUND_PART_DEFAULT.duplicate()
	var outcome := site.make_round_part(lot, wall, passage, details)
	check(outcome.has("node"), "round part joins the facade %s" % outcome.get("error", ""))
	if not outcome.has("node"):
		house.free()
		return
	var tower: Node3D = outcome.node
	var controller := Controller.new()
	controller._status = Label.new()
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	var staged := controller._stage_opening(wall, passage, null, {}, Site.Plot.WALL_PASSAGE, changes, metadata)
	check(staged, "tower passage uses the shared facade opening")
	controller._status.free()
	controller.free()
	if not staged:
		tower.free()
		house.free()
		return
	for change in changes:
		if change.removed != null: change.removed.free()
		if change.added != null: wall.add_child(change.added)
	for change in metadata: wall.set_meta(change.key, change.value)
	check(Site.Plot.placed_opening_kind(wall) == Site.Plot.WALL_PASSAGE, "passage survives the native opening metadata")
	var slab := house.get_node("PlotFloor/Surface") as MeshInstance3D
	var floor_level: float = (slab.transform * slab.get_aabb()).end.y + slab.get_parent().position.y
	for side: String in ["FrameLeft", "FrameRight"]:
		var post := wall.get_node("Wall/" + side) as MeshInstance3D
		var bottom := (post.transform * post.get_aabb()).position.y + wall.position.y
		check(is_equal_approx(bottom, floor_level), "passage %s rests on the floor" % side)
	house.add_child(tower)
	var shell := tower.get_node("RoundWall/Surface") as MeshInstance3D
	var cone := tower.get_node("PlotRoundRoof") as Node3D
	check(shell.mesh.get_faces().size() / 3 < 1200 and cone.position.y == details.height
		and is_equal_approx(float(cone.get_meta(Site.Plot.ROOF_META).height), details.roof_height),
		"tapered shell has one moderate mesh and a separate cone roof")
	var character := CharacterBody3D.new()
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.65
	collider.shape = capsule
	collider.position.y = 0.825
	character.add_child(collider)
	site.props.add_child(character)
	var start := tower.global_transform.translated_local(Vector3(0.0, 0.03, -1.0))
	character.global_transform = start
	await physics_frame
	await physics_frame
	check(not character.test_move(start, tower.global_basis.z * (cone.position.z + 1.0)),
		"character capsule can cross the facade and enter the circular part")
	var space := tower.get_world_3d().direct_space_state
	var radial_hits := PackedFloat32Array()
	for y: float in [0.12, float(details.height) - 0.12]:
		var from := tower.to_global(Vector3(0.0, y, cone.position.z + 4.0))
		var to := tower.to_global(Vector3(0.0, y, cone.position.z))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if hit.get("collider") == tower.get_node("RoundWall"):
			radial_hits.append(tower.to_local(hit.position).z)
	check(radial_hits.size() == 2 and radial_hits[0] > radial_hits[1] + 0.22, "the outer collision widens at the base")
	character.free()
	var preview := site.house_move_preview(lot, house, Vector2(70.75, 88.5))
	check(preview.fits and preview.changed and preview.attachments.size() == 1,
		"house move previews the round attachment inside the lot")
	var moved := styles.duplicate(true)
	var next_grid := grid
	next_grid.origin.x += 0.75
	moved[Site.CONTOUR].frame = next_grid
	var aligned := site.make_house(lot, {}, moved, house)
	check(aligned.has("node"), "house rebuild retains the linked part %s" % aligned.get("error", ""))
	if aligned.has("node"):
		var rebuilt: Node3D = aligned.node
		var next := Site.round_part(rebuilt, wall.name)
		check(next != null and rebuilt.get_node(str(wall.name)).has_node("Wall/FrameTop")
			and is_equal_approx(next.position.x, tower.position.x + 0.75), "the round part moves with its host passage")
		rebuilt.free()
	for child in house.find_children("*", "", true, false): child.owner = house
	var packed := PackedScene.new()
	var path := "user://native-round-building-part.tscn"
	check(packed.pack(house) == OK and ResourceSaver.save(packed, path) == OK, "save the compound building")
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if saved != null:
		var reopened := saved.instantiate() as Node3D
		var restored := Site.round_part(reopened, wall.name)
		check(restored != null and restored.has_node("RoundWall/Shape") and restored.has_node("PlotRoundRoof/Roof/RoundRoofShape")
			and Site.Plot.placed_opening_kind(reopened.get_node(str(wall.name))) == Site.Plot.WALL_PASSAGE,
			"tower shape, roof, and passage survive reopening together")
		reopened.free()
	else:
		check(false, "reopen compound building")
	house.free()


func _check_open_contour_rounding(site: Site) -> void:
	var lot := {"id": "rounded_wall", "kind": "construction", "bounds": Rect2i(47, 29, 24, 19)}
	var points := PackedVector2Array([Vector2(50, 35), Vector2(57, 35), Vector2(57, 42), Vector2(65, 42)])
	var data := {"lot_id": lot.id, "frame": Transform2D.IDENTITY, "points": points, "timber": false}
	var straight := site.make_open_contour(lot, data)
	check(straight.has("node") and straight.node.get_child_count() == 5, "old stone lines retain their straight spans and corner posts")
	if straight.has("node"): straight.node.free()
	data.corner_radius = 2.0
	var shaped := site.make_open_contour(lot, data)
	check(shaped.has("node"), "stone corners can be rounded %s" % shaped.get("error", ""))
	if not shaped.has("node"): return
	var wall := shaped.node as Node3D
	wall.name = "RoundedWallFixture"
	site.props.add_child(wall)
	var arcs := wall.find_children("ArcSurface", "MeshInstance3D", true, false)
	var spans := Site.open_contour_spans(data)
	check(arcs.size() == 2 and wall.get_child_count() == 5 and spans.size() == 5,
		"two tangent curves replace corner posts with compact geometry")
	for i in range(1, spans.size()):
		check(Vector2(spans[i - 1].left[-1]).is_equal_approx(spans[i].left[0])
			and Vector2(spans[i - 1].right[-1]).is_equal_approx(spans[i].right[0]), "both wall faces meet at the curved joint")
	await physics_frame
	await physics_frame
	for span in spans:
		if not span.curved: continue
		var middle: Vector2 = span.line[span.line.size() / 2]
		var top := site.construction_global_surface(middle) + Vector3.UP * 3.0
		var hit := wall.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 2.7))
		check(hit.has("collider") and wall.is_ancestor_of(hit.collider) and absf(hit.position.y - top.y + 1.9) < 0.002,
			"the rounded wall collision follows the smooth span at the same height")
	var impossible := site.make_open_contour(lot, data.merged({"corner_radius": 4.0}, true), str(wall.name))
	check(impossible.has("error"), "oversized neighbouring curves are refused")
	if impossible.has("node"): impossible.node.free()
	var station := 0.32
	var anchor := site.open_contour_anchor(data, station)
	var branch := site.make_open_contour(lot, {"lot_id": lot.id, "frame": Transform2D.IDENTITY,
		"points": PackedVector2Array([anchor, anchor + Vector2(3, -3)]), "timber": false, "host": str(wall.name), "station": station})
	check(branch.has("node"), "a branch anchors to the visible curve %s" % branch.get("error", ""))
	if branch.has("node"): branch.node.free()
	for child in wall.find_children("*", "", true, false): child.owner = wall
	var packed := PackedScene.new()
	var path := "user://native-rounded-wall.tscn"
	check(packed.pack(wall) == OK and ResourceSaver.save(packed, path) == OK, "save editable rounded wall")
	var reloaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if reloaded == null:
		check(false, "reopen saved rounded wall")
	else:
		var restored := reloaded.instantiate()
		check(restored.get_meta(Site.OPEN_CONTOUR) == data
			and restored.find_children("ArcShape", "CollisionShape3D", true, false).size() == 2, "radius, controls and curved collision reopen")
		restored.free()
	wall.free()


func _check_closed_contour_rounding(site: Site) -> void:
	var grid := Transform2D(0.0, Vector2(68, 45))
	var lot := {"id": "rounded_contour", "kind": "construction", "bounds": Rect2i(65, 42, 22, 21)}
	var points := PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(10, 8), Vector2(0, 8)])
	var base := {"points": points, "frame": grid, Site.UPPER_CONTOUR: {}}
	var styles := {Site.CONTOUR: base, "stone_apron": false}
	var initial := site.make_house(lot, {}, styles)
	check(initial.has("node"), "a straight house can receive an authored opening")
	if not initial.has("node"): return
	var straight := initial.node as Node3D
	var former := straight.get_node("ContourWall0") as Node3D
	var opening := Site.Plot.opening_defaults(Site.Plot.WALL_DOOR).merged({"center": 5.0}, true)
	var door := Site.Plot.remake_opening_wall(former, opening, Color("e1c9a2"), 0, 1.0, null, Site.Plot.WALL_DOOR)
	if door == null:
		check(false, "create test door on the straight facade")
		straight.free()
		return
	former.free()
	door.name = "ContourWall0"
	straight.add_child(door)
	var door_point := door.transform * Vector3(5.0, 0, 0)
	base.corner_radius = 2.0
	styles[Site.CONTOUR_ROOF] = {"form": Site.Plot.ContourRoof.FLAT, "guardrail": true}
	var rounded := site.make_house(lot, {}, styles, straight)
	check(rounded.has("node"), "a curved house retains its door %s" % rounded.get("error", ""))
	if not rounded.has("node"):
		straight.free()
		return
	var house := rounded.node as Node3D
	site.props.add_child(house)
	var door_wall := house.get_node("ContourWall0") as Node3D
	var center: float = Site.Plot.placed_opening_options(door_wall, 1.0).center
	check(Site.Plot.placed_opening_kind(door_wall) == Site.Plot.WALL_DOOR
		and door_point.is_equal_approx(door_wall.transform * Vector3(center, 0, 0)),
		"the door stays at the same point after shortening both ends")
	check(house.find_children("ContourCorner0_*", "Node3D", true, false).size() == 4
		and house.has_node("PlotRoof/Railing/RailingShape"), "closed walls and roof railing use a continuous curved shape")
	await physics_frame
	await physics_frame
	var ground := house.get_node("PlotFloor") as StaticBody3D
	var roof := house.get_node("PlotRoof") as StaticBody3D
	var space := house.get_world_3d().direct_space_state
	var roof_mesh := roof.get_node("Surface") as MeshInstance3D
	var roof_y := (roof_mesh.global_transform * roof_mesh.get_aabb()).end.y
	var railing := roof.get_node("Railing/Railings") as MeshInstance3D
	check(is_equal_approx((railing.global_transform * railing.get_aabb()).end.y, roof_y + 1.05),
		"rendered horizontal rails are retained alongside the posts")
	var rail_y := roof_y + 0.5
	var corner := grid.origin + site.origin
	var outside := Vector3(corner.x, rail_y, corner.y)
	var inside := outside + Vector3(1.4, 0, 1.4)
	for ray: Array in [[outside, inside], [inside, outside]]:
		var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1])
		query.hit_back_faces = false
		check(space.intersect_ray(query).get("collider") == roof.get_node_or_null("Railing"),
			"the curved railing blocks movement from either side")
	for target: StaticBody3D in [ground, roof]:
		var surface := target.get_node("Surface") as MeshInstance3D
		var height := (surface.global_transform * surface.get_aabb()).end.y
		for plan_point: Vector2 in [Vector2(0.15, 0.15), Vector2(0.8, 0.8)]:
			var world := grid * plan_point + site.origin
			var from := Vector3(world.x, height + 0.06, world.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 0.09))
			check((hit.get("collider") == target) == (plan_point.x > 0.5), "rounded slab covers the inside and leaves the corner clear")
	var rejected := site.make_house(lot, {}, styles.merged({Site.CONTOUR: base.merged({"corner_radius": 3.75}, true)}, true), house)
	check(rejected.has("error"), "an oversized curve does not consume the straight facade")
	if rejected.has("node"): rejected.node.free()
	var split := site.edit_contour(lot, {}, house, 2, Vector2(5, 8))
	check(split.has("node"), "a straight section on a curved perimeter can be divided %s" % split.get("error", ""))
	if split.has("node"): split.node.free()
	var flat_styles := styles.merged({Site.CONTOUR: base.merged({"corner_radius": 0.0}, true)}, true)
	var restored := site.make_house(lot, {}, flat_styles, house)
	check(restored.has("node") and restored.node.find_children("ContourCorner*", "Node3D", true, false).is_empty(),
		"resetting the radius removes the derived curved sections")
	if restored.has("node"): restored.node.free()
	var upper := {"points": PackedVector2Array([Vector2(2.5, 2.5), Vector2(8.5, 2.5), Vector2(8.5, 6.5), Vector2(2.5, 6.5)]),
		"corner_radius": 1.0}
	var duplex := styles.merged({Site.CONTOUR: base.merged({Site.UPPER_CONTOUR: upper}, true),
		Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.GABLE, "rise_m": 2.3}}, true)
	var story := site.make_house(lot, {}, duplex, house)
	check(story.has("node"), "rounded terrace, upper storey and gable roof build together %s" % story.get("error", ""))
	if story.has("node"):
		var taller := story.node as Node3D
		check(taller.find_children("ContourCorner1_*", "Node3D", true, false).size() == 4
			and taller.has_node("PlotFloor2/Railing/RailingShape") and taller.has_node("PlotRoof/Slopes"),
			"upper curves retain sloped roof and exposed terrace railing")
		for child in taller.find_children("*", "", true, false): child.owner = taller
		var pack := PackedScene.new()
		var path := "user://native-rounded-house.tscn"
		check(pack.pack(taller) == OK and ResourceSaver.save(pack, path) == OK, "save a rounded house")
		var reopened := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		if reopened != null:
			var saved := reopened.instantiate()
			check(saved.get_meta(Site.STYLES)[Site.CONTOUR] == duplex[Site.CONTOUR]
				and saved.has_node("ContourCorner1_0/Wall/ArcShape")
				and saved.has_node("ContourWall0/Wall/DoorPanel"), "the rounded contour, collision and door reopen")
			saved.free()
		else:
			check(false, "reopen rounded house")
		taller.free()
	house.free()
	straight.free()
	var l_shape := PackedVector2Array([Vector2.ZERO, Vector2(11, 0), Vector2(11, 5),
		Vector2(5, 5), Vector2(5, 10), Vector2(0, 10)])
	var h_shape := PackedVector2Array([Vector2.ZERO, Vector2(4, 0), Vector2(4, 3), Vector2(8, 3),
		Vector2(8, 0), Vector2(12, 0), Vector2(12, 10), Vector2(8, 10), Vector2(8, 7),
		Vector2(4, 7), Vector2(4, 10), Vector2(0, 10)])
	for outline: PackedVector2Array in [l_shape, h_shape]:
		var result := site.make_house(lot, {}, {Site.CONTOUR: {"points": outline, "frame": grid, "corner_radius": 0.75},
			"stone_apron": false, Site.CONTOUR_ROOF: {"form": Site.Plot.ContourRoof.FLAT}})
		check(result.has("node"), "rounded concave house retains both arms and inner corners %s" % result.get("error", ""))
		if not result.has("node"): continue
		var variant := result.node as Node3D
		check(variant.find_children("ContourCorner0_*", "Node3D", true, false).size() == outline.size(),
			"all concave and convex points build rounded walls")
		variant.free()


func _check_quay_contacts(site: Site) -> void:
	var bounds := Rect2(44, 5, 9, 7)
	var points := Site.Math.rectangle_points(bounds)
	var quay := {"gates": [], "rail": Site.Plot.RAIL_STONE, "paving": "rectangular_setts"}
	var stage := Levels.stage(site, "quay_contacts", bounds, 8.0, null, points, PackedInt32Array([0, 2]), quay)
	check(stage.has("node"), "stage paved platform with guardrails")
	if not stage.has("node"): return
	var level: Node3D = stage.node
	check(Levels.build_paving(site, stage).is_empty(), "build platform paving")
	check(Levels.build_walls(site, stage).is_empty(), "build railings at walking surface")
	_check_quay_seats(level)
	var rail := level.get_node_or_null("PlotRailing") as Node3D
	if rail != null: rail.position.y = 8.0 + Levels.QUAY_LIFT
	_own_contact_fixture(level, level)
	var packed := PackedScene.new()
	var path := "user://native-construction-quay-contacts.tscn"
	check(packed.pack(level) == OK and ResourceSaver.save(packed, path) == OK, "save platform with one legacy railing")
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if saved != null:
		var reopened := saved.instantiate() as Node3D
		site.props.add_child(reopened)
		Levels.refresh_saved_contacts(site.props)
		_check_quay_seats(reopened)
		reopened.free()
	else:
		check(false, "reopen paved platform")
	level.free()


func _check_quay_seats(level: Node3D) -> void:
	var paving := level.get_node("Мощение") as MeshInstance3D
	var top := (paving.transform * paving.get_aabb()).position.y
	var count := 0
	for child in level.get_children():
		var stone := child.get_node_or_null("Railing/StoneBorder") as MeshInstance3D
		if stone == null: continue
		var visible_bottom: float = (child.transform * stone.transform * stone.get_aabb()).position.y
		var guard := child.get_node("Railing/RailingShape") as CollisionShape3D
		var collision_bottom: float = child.position.y + guard.position.y - guard.shape.size.y * 0.5
		check(absf(visible_bottom - top + Levels.RAIL_SEAT_OVERLAP) < 0.001
			and absf(visible_bottom - collision_bottom) < 0.001, "paving, solid railing and collision meet")
		count += 1
	check(count == 2, "two separated railing runs preserve their openings")


func _own_contact_fixture(node: Node, scene: Node) -> void:
	for child in node.get_children():
		child.owner = scene
		_own_contact_fixture(child, scene)


func _check_sloped_gate() -> void:
	var g := Site.Plot.GAP_M * 0.5
	var layout := {
		"approach": PackedVector2Array([Vector2.ZERO, Vector2(0, 2)]),
		"runs": [
			PackedVector2Array([Vector2(4, 0), Vector2(g, 0)]),
			PackedVector2Array([Vector2(-g, 0), Vector2(-4, 0)]),
		],
	}
	var surface := func(at: Vector2) -> Vector3: return Vector3(at.x + 20, 5.0 + 0.18 * at.y, at.y + 10)
	var fence := Site.Plot.make_street_front(layout, surface, 1.0, 0, 1, true)
	check(fence != null, "free-lot fence on gentle slope")
	if fence == null: return
	var leaves := 0
	for part in fence.get_node("Gate").get_children():
		if not str(part.name).begins_with("OpenLeaf"): continue
		leaves += 1
		var toe: Vector3 = fence.position + part.position + part.basis.x * 0.67
		var terrain_height := 5.0 + 0.18 * (toe.z - 10.0)
		check(toe.y >= terrain_height - 0.001, "open gate leaf keeps clearance over the yard")
	check(leaves == 2, "both gate leaves tested")
	fence.free()


func check(valid: bool, message: String) -> void:
	if not valid:
		errors.append(message)
		printerr("NATIVE CONSTRUCTION FAIL: ", message)
