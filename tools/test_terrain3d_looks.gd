extends "res://tools/test_terrain3d_authoring.gd"
const Anomaly=preload("res://scripts/ember_world_anomaly_3d.gd")
func wait_looks(map:EmberMapLoader)->void:
	var until:=Time.get_ticks_msec()+90000
	while not map._native_terrain_bridge.presentation.ready and Time.get_ticks_msec()<until:await process_frame
	check(map._native_terrain_bridge.presentation.ready,"derived presentations ready")
	await frames(5)
func verify_detailed_vertices(bridge:Node)->void:
	var checked:=0
	for variants:Dictionary in bridge.presentation.meshes.values():
		var mesh:ArrayMesh=variants[0]
		if mesh.get_surface_count()==0:continue
		var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0,vertices.size(),97):
			var point:Vector3=bridge.projection.to_global(vertices[i])
			var height:float=bridge.terrain.data.get_surface_height(point)
			if not is_finite(height):continue
			check(absf(height-point.y)<0.001,"detailed derivative keeps native vertex height");checked+=1
	check(checked>10,"native derivative geometry was sampled")
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):quit(2);return
	DirAccess.make_dir_recursive_absolute(output);Prep.cache_root=output.path_join("scatter")
	var world:=Node3D.new();world.name="NativeLooks";root.add_child(world)
	var environment:=WorldEnvironment.new();root.add_child(environment);environment.environment=Environment.new()
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_energy=1.0
	var sun:=DirectionalLight3D.new();root.add_child(sun);sun.rotation_degrees=Vector3(-55,-25,0)
	var map:=fixture();world.add_child(map);map.owner=world;map.get_node("TestGrass").owner=world
	var camera:=Camera3D.new();root.add_child(camera);camera.cull_mask=1;camera.current=true
	await settle(map)
	check(await map.convert_to_native_terrain(output.path_join("native"),world),"native conversion")
	if map.native_terrain_node()==null:world.free();quit(1);return
	var bridge:Node=map._native_terrain_bridge;var terrain:Node3D=bridge.terrain;var projection:Node3D=map._visual_surface_projection
	var original:=map.compact_terrain.duplicate(true)
	check(bridge.mesh_material==null and not bridge.presentation.ready,"detailed view does no derivative preparation")
	var point:=projection.to_global(Vector3(40,24,45));camera.global_position=point+Vector3(0,90,95);camera.look_at(point);terrain.set_camera(camera)
	for look in [1,2,0]:
		map.world_look=look
		if look>0:await wait_looks(map)
		if look==1:verify_detailed_vertices(bridge)
		await frames(5)
		check(bridge._mesh_display==(look>0),"one presentation active for look "+str(look))
		check(bridge.presentation.root.visible==(look>0),"derived root visibility "+str(look))
		query(map,bridge)
		var pick_origin:=point+Vector3(0,40,40);var pick_direction:Vector3=(point-pick_origin).normalized()
		terrain.get_intersection(pick_origin,pick_direction,true);await frames(5)
		check(terrain.get_intersection(pick_origin,pick_direction,true).distance_to(point)<1.0,"native GPU picker survives selected derivative")
		root.get_texture().get_image().save_png(output.path_join("look-%d.png"%look))
		var pigment:=ground_color(root.get_texture().get_image(),camera,point)
		check(pigment.g>pigment.r*1.05 and pigment.g>pigment.b*1.05,"native grass pigment survives look "+str(look))
	var key:String=projection.surface_height_signature(Vector2i.ZERO)
	var history:=History.new();world.add_child(history);terrain.set_plugin(history)
	var editor=ClassDB.instantiate("Terrain3DEditor");editor.set_terrain(terrain);terrain.set_editor(editor)
	var brush:=Image.create_empty(32,32,false,Image.FORMAT_RF);brush.fill(Color.WHITE)
	var settings:Dictionary={"brush":[brush,ImageTexture.create_from_image(brush)],"size":16.0,"strength":100.0,"mouse_pressure":1.0,"auto_regions":false,"height":27.4}
	stroke(editor,"HEIGHT",point,settings)
	check(not bridge.presentation.ready and projection.surface_height_signature(Vector2i.ZERO)!=key,"detailed edit invalidates all derivatives")
	map.world_look=2;await wait_looks(map)
	var local:=projection.to_local(point);var doc:EmberTerrainPilotResource=bridge.presentation.document
	var index:int=doc.column_index(int(local.x),int(local.z))
	var edited_point:=point;edited_point.y=terrain.data.get_surface_height(point)
	check(doc.origin_y+doc.heights[index]==roundi(projection.to_local(edited_point).y),"voxel height derives from edited detailed height")
	history.history.undo();map.world_look=0;await frames(4)
	map.world_look=1;await wait_looks(map)
	check(projection.surface_height_signature(Vector2i.ZERO)==key,"undo restores authoritative detailed content")
	settings.height=-2.4;stroke(editor,"HEIGHT",point,settings)
	map.world_look=2;await wait_looks(map)
	verify_detailed_vertices(bridge)
	doc=bridge.presentation.document
	edited_point.y=terrain.data.get_surface_height(point)
	check(doc.origin_y<0 and doc.origin_y+doc.heights[index]==roundi(projection.to_local(edited_point).y),"negative native height remains solid in voxel derivative")
	history.history.undo();map.world_look=0;await frames(4)
	map.world_look=1;await wait_looks(map)
	map.world_look=0;await frames(4)
	history.history.clear_history();history.history.free();terrain.set_editor(null);terrain.set_plugin(null);editor.free();history.free()
	var sphere:=Anomaly.new();sphere.name="WorldAnomaly";sphere.position=projection.to_local(point);sphere.radius_m=1.0;map.add_child(sphere);sphere.owner=world
	var until:=Time.get_ticks_msec()+120000
	while not sphere._prepared and Time.get_ticks_msec()<until:await process_frame
	check(sphere._prepared,"native sphere prepared")
	for look in [1,2]:
		sphere.inner_look=look;await frames(8)
		check(bridge._mesh_display and bridge.presentation.root.visible,"sphere uses derived endpoints "+str(look))
		root.get_texture().get_image().save_png(output.path_join("sphere-%d.png"%look))
		sphere.position.x+=8;await frames(4)
	var preparations:int=sphere.preparations
	sphere.position.z+=8;await frames(5)
	check(sphere.preparations==preparations,"moving sphere never regenerates endpoints")
	sphere.enabled=false;await frames(6)
	check(not bridge._mesh_display and not bridge.presentation.root.visible,"sphere release restores detailed native renderer")
	check(map.compact_terrain.same_terrain_data(original),"all looks leave import snapshot unchanged")
	check(projection.surface_height_signature(Vector2i.ZERO)==key,"sphere preserves detailed floor/grass key")
	map.world_look=2;await frames(5);check(map.save_native_terrain(),"save native with derivative selected")
	var packed:=PackedScene.new();check(packed.pack(world)==OK,"pack selected derivative")
	check(ResourceSaver.save(packed,output.path_join("map.tscn"))==OK,"save selected derivative")
	var saved:=FileAccess.get_file_as_string(output.path_join("map.tscn"))
	check(not saved.contains("DerivedNativeLooks") and not saved.contains("native_surface_presentation"),"derived meshes/materials are not authored data")
	world.free();await frames(3)
	world=load(output.path_join("map.tscn")).instantiate();root.add_child(world);map=world.get_node("Map")
	until=Time.get_ticks_msec()+90000
	while (map._native_terrain_bridge==null or not map._native_terrain_bridge.presentation.ready) and Time.get_ticks_msec()<until:await process_frame
	check(map.world_look==2 and map._native_terrain_bridge._mesh_display,"saved selection reopens from native source")
	map._native_terrain_bridge.presentation.invalidate();map._native_terrain_bridge.ensure_looks();await frames(2)
	world.free();camera.free();environment.free();sun.free();await frames(4)
	if errors.is_empty():print("NATIVE_LOOKS PASS detail-owner/low/voxel/physical-floor/edit/undo/sphere/move/restore/save/reopen ",output)
	quit(0 if errors.is_empty() else 1)
