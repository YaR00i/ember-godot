extends "res://tools/test_terrain3d_surface_reopen.gd"
## Real-map repro: a sphere must not replace the ground's pigment with purple tiles.
func changed_dry_pixels(before:Image,after:Image,excluded:Rect2i)->int:
	var count:=0
	for y in range(120,before.get_height()-80,6):
		for x in range(40,before.get_width()-40,6):
			if excluded.has_point(Vector2i(x,y)):continue
			var a:=before.get_pixel(x,y);var b:=after.get_pixel(x,y)
			if a.g>a.r*1.03 and a.g>a.b*1.15 and b.b>b.g*1.2 and b.g<a.g*0.8:count+=1
	return count
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):quit(2);return
	output="user://ember-tests/native-water-real-%d"%OS.get_process_id();DirAccess.make_dir_recursive_absolute(output)
	var isolated:Dictionary=Fixture.prepare(self,output.path_join("state"))
	if isolated.error!=OK:quit(2);return
	var scene:Node=load("res://scenes/landscape_compact.tscn").instantiate();scene.sandbox_storage_root=output.path_join("state")
	root.add_child(scene);current_scene=scene
	var until:=Time.get_ticks_msec()+180000
	while not scene._startup_complete and Time.get_ticks_msec()<until:await process_frame
	check(scene._startup_complete,"real map startup")
	var map:EmberMapLoader=scene.get_node("Map");var bridge:Node=map._native_terrain_bridge;var projection:Node3D=bridge.projection
	scene._player.camera_rig.set_process(false)
	var camera:=Camera3D.new();scene.add_child(camera);camera.far=30000;camera.current=true;bridge.terrain.set_camera(camera)
	var extent:=Vector2(map.compact_terrain.width,map.compact_terrain.depth)
	var point:=open_ground(map,projection,bridge.terrain,extent,true)
	camera.global_position=point+Vector3(0,130,180);camera.look_at(point)
	map.world_look=1;until=Time.get_ticks_msec()+120000
	while not bridge.presentation.ready and Time.get_ticks_msec()<until:await process_frame
	check(bridge.presentation.ready,"real derived surface ready");await frames(10)
	map.world_look=2;await frames(20);map.world_look=0;await frames(25)
	var before:=root.get_texture().get_image();before.save_png(output.path_join("before.png"))
	var sphere:Node3D=map.get_node("WorldAnomaly");sphere.position=map.to_local(point);sphere.radius_m=6.0;sphere.feather_m=0.45;sphere.enabled=true
	until=Time.get_ticks_msec()+60000
	while not sphere._prepared and Time.get_ticks_msec()<until:await process_frame
	check(sphere._prepared,"tiny sphere prepared");await frames(20)
	var rect:=Rect2i()
	for look_id in [1,2]:
		sphere.inner_look=look_id;await frames(12)
		var after:=root.get_texture().get_image();after.save_png(output.path_join("sphere-%d.png"%look_id))
		var changed:=changed_dry_pixels(before,after,rect)
		print("WATER_REAL_ORACLE look=",look_id," purple_dry_samples=",changed," excluded=",rect)
		check(changed<16,"sphere preserves dry ground pigment "+str(look_id))
	sphere.enabled=false;await frames(8);scene.free();await frames(4)
	print("WATER_REAL ","PASS" if errors.is_empty() else "FAIL"," ",output)
	quit(0 if errors.is_empty() else 1)
