extends "res://tools/test_wall_moss.gd"

const Surface := preload("res://scripts/ember_surface_cover.gd")
const Grid := preload("res://scripts/prototypes/ember_combat_grid.gd")
const Encounter := preload("res://scripts/ember_field_encounter.gd")
const Battle := preload("res://scenes/prototypes/combat_grid_3d_world.tscn")
const SnowSave := "user://ember_snow_fixture.tscn"

func _run() -> void:
	var scene := Node3D.new()
	scene.name = "SnowFixture"
	root.add_child(scene)
	current_scene = scene
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.look_at_from_position(Vector3(36, 43, 72), Vector3(32, 8, 28))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52, -27, 0)
	scene.add_child(light)
	var map := EmberMapLoader.new()
	map.name = "Map"
	map.compact_terrain = _terrain()
	map.compact_ground_style = 1
	scene.add_child(map)
	map.owner = scene
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	props.owner = scene
	var box := MeshInstance3D.new()
	box.name = "UnpreparedStone"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(9, 4, 9)
	box.mesh = mesh
	box.position = Vector3(28, 7, 40)
	props.add_child(box)
	box.owner = scene
	var oak := (load("res://prefabs/voxels/vox_painted_oak.tscn") as PackedScene).instantiate() as EmberVoxelProp
	oak.name = "SnowOak"
	oak.scale = Vector3.ONE * 0.18
	oak.position = Vector3(40, 5, 20)
	props.add_child(oak)
	oak.owner = scene
	var history := UndoRedo.new()
	var brush := Brush.new()
	root.add_child(brush)
	brush.add_child(brush.build_panel())
	brush.activate_details(scene, map, history)
	brush.select_kind(Surface.SNOW - 1)
	_check(brush.detail_kind == Surface.SNOW, "Snow uses the shared brush")
	_check(brush.controls.density_per_m2.max_value==100.0 and brush.controls.density_per_m2.value==100.0,"Snow exposes percentage saturation")
	for percent in [15.0,55.0,100.0]:
		brush.controls.density_per_m2.value=percent
		_check(brush.density_per_m2==percent*2.0,"percentage selects the existing shared strength: "+str(percent))
	brush.controls.density_per_m2.value=25.0
	_check(brush.density_per_m2==50.0,"25 percent maps to existing stored mask strength")
	brush.radius_m = 0.35
	brush.spacing_blocks = 0.08
	var projection := map._visual_surface_projection
	var deadline := Time.get_ticks_msec() + 30000
	while projection.pending_tile_count() > 0 and Time.get_ticks_msec() < deadline: await process_frame
	await physics_frame
	await physics_frame
	_press(brush, camera, Vector3(16, 5, 40), true)
	_drag(brush, camera, Vector3(28, 9, 40))
	_drag(brush, camera, Vector3(42, 5, 40))
	_press(brush, camera, Vector3(42, 5, 40), false)
	var stroke := _snow_masks(props)
	_check(stroke.has("UnpreparedStone/SurfaceSnow") and stroke.size() >= 2, "one stroke spans ground and unprepared stone")
	for mask:Variant in stroke.values():
		if mask is PackedByteArray:_check(Array(mask).max()<=64,"weak stroke preserves its saturation on the stone")
		elif mask is Dictionary:_check(mask.values().max()<=50,"weak stroke preserves its saturation on the ground")
	history.undo()
	_check(_snow_masks(props).is_empty(), "one undo removes the mixed stroke")
	history.redo()
	_check(_snow_masks(props) == stroke, "redo restores ground and stone")
	brush.erase = true
	_stamp(brush, Vector3(18, 5, 40))
	_check(_snow_masks(props) != stroke, "eraser changes snow only")
	history.undo()
	_check(_snow_masks(props) == stroke, "undo restores erased snow")
	brush.erase = false
	var visual := oak.get_node("Mesh") as MeshInstance3D
	var bounds := visual.global_transform * visual.get_aabb()
	brush.radius_m = 0.8
	_stamp(brush, bounds.get_center())
	await process_frame
	await process_frame
	var paint := oak.get_node_or_null("SurfaceSnow")
	_check(paint != null and not paint.moss_mask.is_empty(), "Snow paints an existing tree without setup")
	if paint!=null:_check(Array(paint.moss_mask).max()<=64,"the same 25 percent brush reaches the tree")
	if paint != null:
		_check(paint._cover == null and not paint._snow_bindings.is_empty(), "tree uses original materials, not duplicated leaf cards")
		for surface in visual.mesh.get_surface_count():
			var active := visual.get_active_material(surface) as ShaderMaterial
			_check(active != null and active.get_shader_parameter("surface_snow_enabled") == true, "snow binds to tree surface")
		oak.set_world_look(1)
		_check(visual.get_active_material(1).get_shader_parameter("surface_snow_enabled") == true, "snow survives low-poly look change")
		oak.set_world_look(2)
		_check(visual.get_active_material(1).get_shader_parameter("surface_snow_enabled") == true, "snow survives voxel look change")
		oak.set_world_look(0)
		_check(visual.get_active_material(1).get_shader_parameter("surface_snow_enabled") == true, "snow returns with detailed foliage")
	var native_rock:EmberVoxelProp=(load("res://prefabs/voxels/vox_painted_rock_group.tscn") as PackedScene).instantiate()
	native_rock.name="NativeRock";native_rock.position=Vector3(48,5,52);native_rock.scale=Vector3.ONE*0.10
	props.add_child(native_rock);native_rock.owner=scene;native_rock.set_world_look(0)
	for frame in 8:await process_frame
	var rock_visual:=native_rock.get_node("Mesh") as MeshInstance3D
	_stamp(brush,(rock_visual.global_transform*rock_visual.get_aabb()).get_center())
	var rock_paint:=native_rock.get_node_or_null("SurfaceSnow")
	_check(rock_paint!=null,"same weak brush paints a native stone")
	if rock_paint!=null:
		var rock_mask:PackedByteArray=rock_paint.moss_mask.duplicate()
		for look in [0,1,2,0]:
			native_rock.set_world_look(look)
			for frame in 3:await process_frame
			_check(rock_paint._cover==null and not rock_paint._snow_bindings.is_empty(),"stone uses native snow without a coplanar overlay, look "+str(look))
			_check(rock_paint.moss_mask==rock_mask,"stone look retains authored snow")
	deadline = Time.get_ticks_msec() + 15000
	var visible_snow := false
	while Time.get_ticks_msec() < deadline:
		for patch in props.get_children():
			if "detail_kind" in patch and patch.detail_kind == Surface.SNOW and patch._folded_leaves != null:
				visible_snow = patch._folded_leaves.visible and patch._folded_leaves.mesh != null
		if visible_snow: break
		await process_frame
	_check(visible_snow, "painted ground has a visible snow layer")
	var saved := _snow_masks(props)
	# Match the editor's pre/post-save notifications. Persist masks, not bindings.
	scene.propagate_notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
	var packed := PackedScene.new()
	_check(packed.pack(scene) == OK and ResourceSaver.save(packed, SnowSave) == OK, "save snow authoring data")
	var text := FileAccess.get_file_as_string(SnowSave)
	_check(not "surface_snow_enabled = true" in text and not "ImageTexture3D" in text, "save excludes derived tree materials and GPU masks")
	scene.propagate_notification(Node.NOTIFICATION_EDITOR_POST_SAVE)
	for frame in 12: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://ember_snow_fixture.png")
	brush.deactivate()
	brush.free()
	history.free()
	scene.free()
	var reopened := (ResourceLoader.load(SnowSave, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	root.add_child(reopened)
	current_scene = reopened
	await process_frame
	await process_frame
	_check(_snow_masks(reopened.get_node("Map/Props")) == saved, "reopen preserves snow masks")
	var tree_paint := reopened.get_node_or_null("Map/Props/SnowOak/SurfaceSnow")
	_check(tree_paint != null and not tree_paint._snow_bindings.is_empty(), "reopen regenerates tree snow")
	_check(tree_paint != null and tree_paint._cover == null, "reopen leaves no provisional opaque leaf-card overlay")
	var reopened_rock:=reopened.get_node_or_null("Map/Props/NativeRock/SurfaceSnow")
	_check(reopened_rock!=null and reopened_rock._cover==null and not reopened_rock._snow_bindings.is_empty(),"reopen regenerates native stone snow without overlay")
	var state := Grid.initial_state()
	Encounter.install_painted_surfaces(state, {Vector2i(1, 1): "snow_covered", Vector2i(2, 1): "snow_covered"})
	var view := Battle.instantiate() as EmberCombatGrid3DWorld
	view.existing_world_surface = true
	view.world_surface_floor = Callable(reopened.get_node("Map"), "surface_floor_sample")
	reopened.add_child(view)
	view.configure(state, "", "", Vector2i(-1, -1), false)
	var cover := view.get_node_or_null("CombatOverlays3D/WorldSurfaceStates") as MeshInstance3D
	var snow_material: ShaderMaterial
	if cover != null:
		for surface in cover.mesh.get_surface_count():
			var material := cover.mesh.surface_get_material(surface) as ShaderMaterial
			if material.get_shader_parameter("snow"): snow_material = material
	_check(snow_material != null, "battle draws snow on the shared surface path")
	var spill := Surface.battle_texture({Vector2i.ZERO: false, Vector2i.RIGHT: false}, Rect2(-1,-1,3,2),
		Transform3D.IDENTITY, Vector3.ZERO, 1.2, Callable(), Surface.SNOW).get_image()
	_check(spill.get_pixel(7,20).a > 0.05 and spill.get_pixel(30,20).a > 0.70 and spill.get_pixel(4,4).a == 0.0,
		"snow spills past cells, merges, and keeps irregular corners")
	view.free()
	reopened.free()
	print("SNOW_COVER failures=", _failures)
	quit(1 if _failures else 0)

func _stamp(brush: Node, point: Vector3) -> void:
	var hit: Dictionary = brush._ray(point + Vector3.UP * 100, point - Vector3.UP * 100)
	if not hit.is_empty():
		brush._moss_ray = Vector3.DOWN
		brush._append(hit.position)
	brush.commit_stroke()

func _snow_masks(props: Node) -> Dictionary:
	var result := {}
	for node in props.find_children("*", "", true, false):
		if node is MeshMoss and node.cover_kind == Surface.SNOW and not node.moss_mask.is_empty():
			result[str(props.get_path_to(node))] = node.moss_mask.duplicate()
		elif "detail_kind" in node and node.detail_kind == Surface.SNOW and not node.density_cells.is_empty():
			result[str(props.get_path_to(node))] = node.density_cells.duplicate()
	return result
