extends SceneTree
## Full authored-map native import/load check. Run only in a marked QA copy.
## Native materials use the ordinary look; alternate appearances remain a gate.
const Bridge=preload("res://scripts/ember_terrain3d_bridge.gd")
const Fixture=preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
var errors:Array[String]=[]
var result:Dictionary={}
var output:="user://ember-tests/native-authored-%d"%OS.get_process_id()
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	if not ok:errors.append(label);printerr("NATIVE_AUTHORED_FAIL ",label)
func frames(count:int)->void:
	for i in count:await process_frame
func stage(label:String)->void:
	print("NATIVE_AUTHORED_STAGE ",label," ",Time.get_ticks_msec())
func query(map:EmberMapLoader,bridge:Node)->void:
	var projection:Node3D=map._visual_surface_projection
	var max_error:=0.0;var solid:=0;var holes:=0
	for iz in range(1,16):
		for ix in range(1,16):
			var point:=projection.to_global(Vector3(projection.document.width*ix/16.0,0,projection.document.depth*iz/16.0))
			var height:float=bridge.terrain.data.get_surface_height(point)
			var sample:Dictionary=projection.floor_surface_sample(point)
			if not is_finite(height):
				holes+=1;check(not sample.get("solid",false),"hole query");continue
			solid+=1;check(sample.get("solid",false),"floor query")
			var ray:=PhysicsRayQueryParameters3D.create(Vector3(point.x,height+100,point.z),Vector3(point.x,height-100,point.z),1<<19)
			var hit:=map.get_world_3d().direct_space_state.intersect_ray(ray)
			check(not hit.is_empty(),"native collider present")
			if not hit.is_empty():max_error=maxf(max_error,absf(hit.position.y-height)/map.imported_tile_size)
	check(solid>0,"nonempty physical surface")
	check(max_error<0.003,"query/collision under 3mm")
	result["queries"]={"solid":solid,"holes":holes,"maximum_error_m":max_error}
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review") or DisplayServer.get_name()=="headless":quit(2);return
	var path:="res://scenes/landscape_compact.tscn"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("map="):path=arg.trim_prefix("map=")
		elif arg.begins_with("output="):output=arg.trim_prefix("output=")
	DirAccess.make_dir_recursive_absolute(output)
	result={"scene":path,"scene_sha_before":FileAccess.get_sha256(path),"engine":Engine.get_version_info()}
	var isolated=Fixture.prepare(self,output.path_join("state"))
	if isolated.error!=OK:quit(2);return
	var scene:Node=load(path).instantiate();scene.sandbox_storage_root=output.path_join("state")
	root.add_child(scene);current_scene=scene
	stage("source startup")
	var until:=Time.get_ticks_msec()+240000
	while not scene._startup_complete and Time.get_ticks_msec()<until:await process_frame
	check(scene._startup_complete,"authored scene startup")
	if not errors.is_empty():scene.free();quit(1);return
	var map:EmberMapLoader=scene.get_node("Map")
	var original:Resource=map.compact_terrain.duplicate(true)
	var projection:Node3D=map._visual_surface_projection
	result.extent=[projection.document.width,projection.document.depth];result.frame=str(projection.global_transform)
	scene._player.camera_rig.set_process(false)
	var camera:=Camera3D.new();scene.add_child(camera);camera.current=true;camera.far=30000;camera.near=1
	var size:=Vector2(projection.document.width,projection.document.depth)
	var focus:=projection.to_global(Vector3(size.x*0.5,80,size.y*0.5))
	camera.global_position=focus+Vector3(0,maxf(size.x,size.y)*0.6,size.y*0.6);camera.look_at(focus)
	await frames(12)
	root.get_texture().get_image().save_png(output.path_join("legacy.png"))
	var bridge:=Bridge.new();scene.add_child(bridge)
	bridge.import_stage_changed.connect(stage)
	stage("import full terrain")
	var start:=Time.get_ticks_msec()
	check(await bridge.import_map(projection,camera),"import: "+bridge.error)
	result.import_ms=Time.get_ticks_msec()-start
	if errors.is_empty():
		await frames(15);await physics_frame
		result.regions=bridge.terrain.data.get_region_locations().size()
		query(map,bridge)
		root.get_texture().get_image().save_png(output.path_join("native.png"))
		stage("save native regions")
		check(bridge.save_map(output.path_join("native"))!=null,"save native descriptor")
		bridge.detach();bridge.free();await frames(3)
		bridge=Bridge.new();scene.add_child(bridge)
		var data:Resource=ResourceLoader.load(output.path_join("native/map.tres"),"",ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		check(await bridge.load_map(projection,data,camera),"load: "+bridge.error)
		await frames(12);await physics_frame
		query(map,bridge)
	check(map.compact_terrain.same_terrain_data(original),"semantic source unchanged")
	check(FileAccess.get_sha256(path)==result.scene_sha_before,"scene file unchanged")
	bridge.detach();bridge.free();scene.free();await frames(3)
	result.errors=errors;result.passed=errors.is_empty()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	if errors.is_empty():print("NATIVE_AUTHORED PASS ",output," ",result.extent," regions=",result.get("regions",0)," ",result.get("queries",{}))
	quit(0 if errors.is_empty() else 1)
