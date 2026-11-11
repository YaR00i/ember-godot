extends "res://tools/test_terrain3d_map_bridge.gd"
## Native ground + real shared water + a sphere crossing the shoreline.
## A flat dry patch keeps its pigment when the sphere uses the same native surface.
const Anomaly=preload("res://scripts/ember_world_anomaly_3d.gd")
func sample(camera:Camera3D,point:Vector3)->Color:
	await frames(8)
	return ground_color(root.get_texture().get_image(),camera,point)
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):quit(2);return
	DirAccess.make_dir_recursive_absolute(output);Prep.cache_root=output.path_join("scatter")
	var world:=Node3D.new();root.add_child(world);current_scene=world
	var map:=fixture()
	var doc:=map.compact_terrain.dense_window(Rect2i(0,0,96,96))
	for z in 96:
		for x in 96:
			doc.water_levels[x+z*96]=32 if z<48 else 0;doc.water_materials[x+z*96]=2 if z<48 else 0
	map.compact_terrain=doc.sectioned_copy()
	var look:=Node3D.new();look.name="Look";map.add_child(look)
	var environment:=WorldEnvironment.new();environment.name="WorldEnvironment";look.add_child(environment)
	environment.environment=Environment.new();environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=0.7
	var sun:=DirectionalLight3D.new();sun.name="Sun";look.add_child(sun);sun.rotation_degrees=Vector3(-55,-30,0)
	world.add_child(map)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	await settle(map)
	check(await map.convert_to_native_terrain(output.path_join("native"),world),"native conversion")
	if map.native_terrain_node()==null:world.free();quit(1);return
	var projection:Node3D=map._visual_surface_projection
	var point:=projection.to_global(Vector3(30,24,60))
	camera.global_position=point+Vector3(0,70,65);camera.look_at(point);map.native_terrain_node().set_camera(camera)
	var water:Node=load("res://prefabs/items/shared_world_water.tscn").instantiate();world.add_child(water)
	var until:=Time.get_ticks_msec()+30000
	while not water._prepared and Time.get_ticks_msec()<until:await process_frame
	check(water._prepared,"real shared water prepared")
	if "direct" in OS.get_cmdline_user_args():map._native_terrain_bridge.ensure_looks()
	else:map.world_look=2
	until=Time.get_ticks_msec()+30000
	while not map._native_terrain_bridge.presentation.ready and Time.get_ticks_msec()<until:await process_frame
	await frames(5);map.world_look=0;await frames(8)
	await frames(15)
	water._material.set_shader_parameter("preview_time",0.0)
	var baseline:=await sample(camera,point)
	root.get_texture().get_image().save_png(output.path_join("water-before.png"))
	water._floor_viewport.get_texture().get_image().save_png(output.path_join("floor-before.png"))
	var sphere:=Anomaly.new();sphere.enabled=false;sphere.position=map.to_local(projection.to_global(Vector3(30,24,48)));sphere.radius_m=2.0
	map.add_child(sphere);sphere.enabled=true
	until=Time.get_ticks_msec()+60000
	while not sphere._prepared and Time.get_ticks_msec()<until:await process_frame
	check(sphere._prepared,"shore sphere prepared")
	await frames(8)
	for look_id in [1,2]:
		sphere.inner_look=look_id
		var actual:=await sample(camera,point)
		var difference:=Vector3(actual.r-baseline.r,actual.g-baseline.g,actual.b-baseline.b).length()
		print("NATIVE_WATER_PROBE ",look_id," baseline=",baseline," actual=",actual," error=",difference)
		check(difference<0.045,"shore ground preserves pigment "+str(look_id))
		root.get_texture().get_image().save_png(output.path_join("water-sphere-%d.png"%look_id))
		water._floor_viewport.get_texture().get_image().save_png(output.path_join("floor-sphere-%d.png"%look_id))
	var preparations:int=sphere.preparations
	sphere.refresh_material_bindings()
	check((await sample(camera,point)).g>0.3,"material refresh preserves native bank textures")
	water.set_process(false)
	var original_offset:float=water.water_level_offset_voxels
	water.water_level_offset_voxels=point.y+4.0-water._base_water_height;water.refresh_water_settings()
	camera.cull_mask=projection.UNDERWATER_FLOOR_LAYER
	var submerged:=await sample(camera,point)
	water.water_level_offset_voxels=point.y-4.0-water._base_water_height;water.refresh_water_settings()
	var excluded:=await sample(camera,point)
	print("NATIVE_WATER_LINE submerged=",submerged," excluded=",excluded," level=",projection._ground_material.get_shader_parameter("caustic_water_level"))
	check(submerged.g>submerged.r*1.1 and Vector3(submerged.r-excluded.r,submerged.g-excluded.g,submerged.b-excluded.b).length()>0.1,"live waterline reaches sphere's floor material")
	check(sphere.preparations==preparations,"uniform changes reuse prepared sphere geometry")
	camera.cull_mask=1;water.water_level_offset_voxels=original_offset;water.refresh_water_settings()
	sphere.enabled=false;await frames(4)
	world.free();await frames(4)
	print("NATIVE_WATER_ANOMALY ","PASS" if errors.is_empty() else "FAIL"," ",output)
	quit(0 if errors.is_empty() else 1)
