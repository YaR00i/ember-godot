extends SceneTree
## Read-only game launch of the real maps edited by the native editor QA.
## Runs in a marked physical copy; all game progress stays in an isolated sandbox.
const Fixture=preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const MaterialBridge=preload("res://scripts/ember_terrain3d_material_bridge.gd")
const Patch=preload("res://scripts/ember_grass_patch.gd")
const SurfaceGrid=preload("res://scripts/prototypes/ember_combat_surface_grid.gd")
const Anomaly=preload("res://scripts/ember_world_anomaly_3d.gd")
var errors:Array[String]=[]
var output:="user://ember-tests/native-surface-game-%d"%OS.get_process_id()
func _initialize()->void:run.call_deferred()
func frames(count:int)->void:
	for i in count:await process_frame
func check(ok:bool,label:String)->void:
	if not ok:errors.append(label);printerr("NATIVE_SURFACE_GAME_FAIL ",label)
func summary(values:Array[float])->Dictionary:
	values.sort()
	return {"median_ms":values[values.size()/2],"p95_ms":values[int(values.size()*0.95)],"maximum_ms":values[-1]}
func open_ground(map:EmberMapLoader,projection:Node3D,terrain:Node3D,extent:Vector2,prefer_slope:=false)->Vector3:
	# Keep evidence outside buildings and above water, on the actual native floor.
	var best:=Vector3.INF;var score:=-1.0
	for z in range(2,9):
		for x in range(2,9):
			var cell:=Vector2i(extent*Vector2(x,z)/10.0)
			var point:=projection.to_global(Vector3(cell.x,0,cell.y))
			var height:float=terrain.data.get_surface_height(point)
			if not is_finite(height):continue
			var index:int=map.compact_terrain.column_index(cell.x,cell.y)
			if map.compact_terrain.column_value("water_levels",index)>map.compact_terrain.column_value("heights",index):continue
			point.y=height
			var ray:=PhysicsRayQueryParameters3D.create(point+Vector3(0,5000,0),point+Vector3(0,0.25,0),1)
			if not map.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
			if not prefer_slope:return point
			var difference:=0.0
			for offset:Vector3 in [Vector3(16,0,0),Vector3(0,0,16)]:
				var other:float=terrain.data.get_surface_height(point+offset)
				if is_finite(other):difference=maxf(difference,absf(other-height))
			if difference>score:best=point;score=difference
	return best
func route(camera:Camera3D,projection:Node3D,extent:Vector2,label:String)->Dictionary:
	var gpu:Array[float]=[];var wall:Array[float]=[];var sync:Array[float]=[]
	for i in 240:
		var f:=float(maxi(0,i-60))/179.0
		var target:=projection.to_global(Vector3(extent.x*lerpf(0.2,0.8,f),90,extent.y*0.4))
		camera.global_position=target+Vector3(0,160,220);camera.look_at(target)
		var start:=Time.get_ticks_usec();await process_frame
		if i>=60:
			wall.append((Time.get_ticks_usec()-start)/1000.0)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			sync.append(float(projection.get_parent()._native_terrain_bridge.material_sync_us)/1000.0)
	return {"label":label,"gpu":summary(gpu),"wall":summary(wall),"material_sync":summary(sync)}
func verify_looks(map:EmberMapLoader,camera:Camera3D,point:Vector3)->Dictionary:
	var bridge:Node=map._native_terrain_bridge
	var result:Dictionary={"route":[]}
	var signatures:Array[String]=[]
	for key:Vector2i in [Vector2i.ZERO,Vector2i(2,2)]:signatures.append(bridge.provider.signature(key))
	var start:=Time.get_ticks_msec();map.world_look=1
	var until:=start+240000
	while not bridge.presentation.ready and Time.get_ticks_msec()<until:await process_frame
	check(bridge.presentation.ready,"real native derived looks ready")
	if not bridge.presentation.ready:return result
	result.preparation_ms=Time.get_ticks_msec()-start;result.tiles=bridge.presentation.tiles.size();result.hits=bridge.presentation.hits;result.builds=bridge.presentation.builds
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var extent:=Vector2(map.compact_terrain.width,map.compact_terrain.depth)
	for look in [1,2,0]:
		map.world_look=look;await frames(20)
		camera.global_position=point+Vector3(0,130,180);camera.look_at(point);await frames(15)
		check(bridge._mesh_display==(look>0),"real active renderer "+str(look))
		root.get_texture().get_image().save_png(output.path_join("look-%d.png"%look))
		result.route.append(await route(camera,bridge.projection,extent,"look "+str(look)))
	var sphere:Node3D=map.get_node_or_null("WorldAnomaly")
	var owned:=sphere==null
	if owned:sphere=Anomaly.new();sphere.enabled=false;map.add_child(sphere)
	# Let camera-driven admission publish resident plants before measuring
	# endpoint reuse. A newly admitted source legitimately needs its own carrier.
	camera.global_position=point+Vector3(0,130,180);camera.look_at(point);await frames(20)
	until=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<until:
		var pending:=false
		for patch:Node in get_nodes_in_group(&"ember_grass_patches"):
			if map.is_ancestor_of(patch) and patch.detail_preparation_pending():pending=true;break
		if not pending:break
		await process_frame
	sphere.position=map.to_local(point);sphere.radius_m=6.0;sphere.enabled=true
	until=Time.get_ticks_msec()+240000;start=Time.get_ticks_msec()
	while not sphere._prepared and Time.get_ticks_msec()<until:
		await process_frame
		if sphere.preparations>5:break
		if Time.get_ticks_msec()-start>15000 and Engine.get_process_frames()%240==0:print("NATIVE_SPHERE_WAIT ",sphere.preparations," pending=",sphere.native_pending_source)
	check(sphere._prepared,"real native sphere prepared");result.sphere_preparation_ms=Time.get_ticks_msec()-start
	await frames(20)
	until=Time.get_ticks_msec()+30000
	while not sphere._prepared and Time.get_ticks_msec()<until:await process_frame
	if sphere._prepared:
		var preparation_count:int=sphere.preparations
		var held_sources:Array=sphere._held_props.values().duplicate()
		result.held_prop_sources=held_sources.size()
		for look in [1,2]:
			sphere.inner_look=look;camera.global_position=point+Vector3(0,130,180);camera.look_at(point);await frames(20)
			check(bridge._mesh_display,"real native sphere owns presentation")
			print("NATIVE_SPHERE_STATE ",sphere.preparations," ",sphere._prepared," pending=",sphere.native_pending_source," stale=",sphere.native_stale_source)
			root.get_texture().get_image().save_png(output.path_join("sphere-%d.png"%look))
			sphere.position.x+=16;await frames(5)
		await frames(20)
		check(sphere._prepared and sphere.preparations==preparation_count,"movement inside native preparation margin reuses endpoints")
		var gpu:Array[float]=[];var wall:Array[float]=[];var sync:Array[float]=[]
		for i in 160:
			camera.global_position=point+Vector3(sin(float(i)/160.0*TAU)*40.0,130,180);camera.look_at(point)
			var tick:=Time.get_ticks_usec();await process_frame
			if i>=40:
				wall.append((Time.get_ticks_usec()-tick)/1000.0)
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				sync.append(float(bridge.material_sync_us)/1000.0)
		result.route.append({"label":"sphere orbit","gpu":summary(gpu),"wall":summary(wall),"material_sync":summary(sync)})
		sphere.enabled=false;await frames(5)
		check(not bridge._mesh_display,"real sphere returns native clipmap")
		for reference:WeakRef in held_sources:
			var prop:Node=reference.get_ref()
			if is_instance_valid(prop):check(not prop.detail_source_held(),"sphere releases prop source to ordinary LOD")
	for i in 2:check(bridge.provider.signature([Vector2i.ZERO,Vector2i(2,2)][i])==signatures[i],"real native heights/controls unchanged")
	sphere.enabled=false
	var drain:=Time.get_ticks_msec()+5000
	while sphere._preparing and Time.get_ticks_msec()<drain:await process_frame
	if owned:sphere.free()
	print("NATIVE_REAL_LOOKS ",JSON.stringify(result));return result
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review") or DisplayServer.get_name()=="headless":quit(2);return
	var path:="res://scenes/landscape_compact.tscn";var measure:=false;var prepared:=false;var consumers:=false;var looks:=false;var fields:=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("map="):path=arg.trim_prefix("map=")
		elif arg.begins_with("output="):output=arg.trim_prefix("output=")
		elif arg=="measure":measure=true
		elif arg=="prepared":prepared=true
		elif arg=="consumers":consumers=true
		elif arg=="looks":looks=true
		elif arg=="fields":fields=true
	DirAccess.make_dir_recursive_absolute(output)
	var isolated:Dictionary=Fixture.prepare(self,output.path_join("state"))
	if isolated.error!=OK:quit(2);return
	var startup_started:=Time.get_ticks_msec()
	var scene:Node=load(path).instantiate();scene.sandbox_storage_root=output.path_join("state")
	root.add_child(scene);current_scene=scene
	var until:=Time.get_ticks_msec()+180000
	while not scene._startup_complete and Time.get_ticks_msec()<until:await process_frame
	check(scene._startup_complete,"real game scene startup")
	var startup_ready_ms:=Time.get_ticks_msec()-startup_started
	var map:EmberMapLoader=scene.get_node("Map")
	while map.native_terrain_node()==null and Time.get_ticks_msec()<until:await process_frame
	var terrain:=map.native_terrain_node()
	check(terrain!=null,"saved native owner loads in game")
	if terrain==null:scene.free();quit(1);return
	await frames(3)
	check(terrain.get_clipmap_target()!=terrain,"temporary startup LOD target released")
	check(terrain.get_camera()==root.get_camera_3d(),"native terrain follows the game's camera")
	var projection:Node3D=map._visual_surface_projection
	var extent:=Vector2(map.compact_terrain.width,map.compact_terrain.depth)
	var point:=projection.to_global(Vector3(extent.x*0.4,0,extent.y*0.4));point.y=terrain.data.get_surface_height(point)
	var color:Color=terrain.data.get_color(point);var wetness:float=terrain.data.get_roughness(point)
	check(absf(color.r-0.32)<0.01 and absf(color.b-0.7)<0.01,"editor native tint survives game startup")
	check(absf(wetness-0.2)<0.01,"editor native wetness survives game startup")
	scene._player.camera_rig.set_process(false)
	var camera:=Camera3D.new();scene.add_child(camera);camera.far=30000;camera.current=true
	camera.global_position=point+Vector3(0,160,220);camera.look_at(point);terrain.set_camera(camera)
	await frames(20)
	root.get_texture().get_image().save_png(output.path_join("game.png"))
	var result:Dictionary={"scene":path,"engine":Engine.get_version_info(),"color":str(color),"color_map_alpha":wetness,"viewport":str(root.size),"render_scale":root.scaling_3d_scale,"route":[]}
	result.startup_ready_ms=startup_ready_ms
	result.native_input_cache_hits=map._native_terrain_bridge.provider.water_input_hits
	result.legacy_ground=preload("res://tools/test_terrain3d_map_bridge.gd").legacy_ground_stats(projection)
	if "no-legacy" in OS.get_cmdline_user_args():
		check(result.legacy_ground.ground_meshes==0 and result.legacy_ground.collision_shapes==0,"real native map has no hidden legacy ground")
		check(result.legacy_ground.profile.get("ground_vertices",0)==0 and result.legacy_ground.profile.get("editor_prepare_jobs",0)==0,"saved native startup never prepares legacy ground")
	var cache_hits:=0;var generations:=0
	for node:Node in map.find_children("*","Node3D",true,false):
		if node is Patch:
			cache_hits+=node.detail_disk_hits;generations+=node.detail_generations
	result.cache={"hits":cache_hits,"runtime_generations":generations}
	for node:Node in map.find_children("*","Node3D",true,false):
		if node is Patch and node.detail_generations>0:print("NATIVE_PATCH_GENERATED ",node.get_path()," ",node.detail_generations)
	if prepared:check(cache_hits>0 and generations==0,"prepared native plants load without runtime scatter")
	if looks:
		var board:=open_ground(map,projection,terrain,extent,true)
		check(board.is_finite(),"open real terrain for look comparison")
		result.looks=await verify_looks(map,camera,board if board.is_finite() else point)
	if fields:
		var start:=Time.get_ticks_msec();var input:EmberTerrainPilotResource
		while input==null and Time.get_ticks_msec()-start<120000:
			input=map._native_terrain_bridge.provider.water_snapshot();await process_frame
		check(input!=null,"real native water input ready")
		var count:=0;var maximum:=0.0
		if input!=null:
			for z in range(12,input.depth,48):
				for x in range(12,input.width,48):
					var p:=projection.to_global(Vector3(x+0.5,0,z+0.5))
					var height:float=terrain.data.get_surface_height(p)
					var index:=input.column_index(x,z)
					check(input.water_floor_present(index)==is_finite(height),"real water hole mask")
					if not is_finite(height):continue
					p.y=height;maximum=maxf(maximum,absf(input.origin_y+input.water_floor_value(index)-projection.to_local(p).y));count+=1
		check(count>100 and maximum<0.001,"real native water input retains exact floats")
		var verified:=0
		for node:Node in scene.find_children("*","Node",true,false):
			if node.get_script()==null or node.get_script().resource_path!="res://scripts/prototypes/ember_compact_planar_reflection_study.gd":continue
			var deadline:=Time.get_ticks_msec()+90000
			while (not node._prepared or node._field_revision!=projection.column_revision()) and Time.get_ticks_msec()<deadline:await process_frame
			check(node._prepared and node._field_revision==projection.column_revision(),"real native water commits current revision")
			for entry:Dictionary in node._water_regions.regions.values():
				var image:Image=entry.height.get_image()
				for z in range(16,entry.core.size.y,48):
					for x in range(16,entry.core.size.x,48):
						var cell:Vector2i=entry.core.position+Vector2i(x,z)
						var p:=projection.to_global(Vector3(cell.x+0.5,0,cell.y+0.5))
						var height:float=terrain.data.get_surface_height(p)
						if not is_finite(height):continue
						p.y=height
						check(absf(image.get_pixelv(cell-entry.window.position).r-projection.to_local(p).y)<0.001,"real RF field matches detailed terrain")
						verified+=1
		result.water_fields={"sampled":count,"maximum_error_cells":maximum,"RF_samples":verified,"preparation_ms":Time.get_ticks_msec()-start,"native_cells":map._native_terrain_bridge.provider.water_sampled_cells,"max_slice_us":map._native_terrain_bridge.provider.water_max_slice_us}
		print("NATIVE_REAL_WATER_FIELDS ",JSON.stringify(result.water_fields))
	if consumers:
		var board:=open_ground(map,projection,terrain,extent)
		check(board.is_finite(),"open native ground for readable combat evidence")
		var board_local:=projection.to_local(board) if board.is_finite() else projection.to_local(point)
		if board.is_finite():
			camera.global_position=board+Vector3(0,140,180);camera.look_at(board)
			await frames(15)
			root.get_texture().get_image().save_png(output.path_join("native-grid-before.png"))
		var grid:=SurfaceGrid.new();grid.surface_root=map;grid.arena_transform=projection.global_transform
		grid.grid_origin=Vector2(board_local.x,board_local.z)-Vector2(64,64);grid.grid_size=Vector2(128,128);grid.cell_size=16
		scene.add_child(grid)
		for x in 8:
			for z in 8:grid.set_cell(Vector2i(x,z),Color(0.08,0.4,1.0,0.5))
		grid.commit_cells();await frames(12)
		check(map._native_terrain_bridge._overlay_material!=null,"real battle owner binds native material pass")
		root.get_texture().get_image().save_png(output.path_join("native-grid.png"))
		grid.free();await frames(4)
		check(map._native_terrain_bridge._overlay_material==null,"real battle owner releases native material pass")
		var floor_controllers:=0;var local_basins:=0
		for node:Node in scene.find_children("*","Node",true,false):
			if node.get_script()==null:continue
			var script_path:String=node.get_script().resource_path
			if script_path=="res://scripts/ember_local_water_surface.gd":
				local_basins+=1
				var center:Vector3=node.to_global(node._bounds.get_center())
				check(node.water_surface_sample(center).get("wet",false),"local basin remains an active water owner")
				check(absf(float(node._material.get_shader_parameter("water_level_world"))-center.y)<0.001,"local basin keeps its own waterline")
			if script_path!="res://scripts/prototypes/ember_compact_planar_reflection_study.gd":continue
			floor_controllers+=1
			check(node._prepared and node._floor_viewport!=null,"real water controller prepared")
			if node._floor_viewport!=null:
				# The ordinary editor probe may be on dry land or under a building.
				# Aim at an actual submerged native column before judging floor capture.
				var wet_point:=Vector3.INF
				for z in range(1,48):
					for x in range(1,48):
						var candidate:=projection.to_global(Vector3(extent.x*x/48.0,0,extent.y*z/48.0))
						var height:float=terrain.data.get_surface_height(candidate)
						if is_finite(height) and height<float(node._water_height)-0.1:
							candidate.y=height;wet_point=candidate;break
					if wet_point.is_finite():break
				check(wet_point.is_finite(),"real map has submerged native floor sample")
				if wet_point.is_finite():
					camera.global_position=wet_point+Vector3(0,70,90);camera.look_at(wet_point)
					await frames(60)
				var image:Image=node._floor_viewport.get_texture().get_image()
				var samples:=0
				for x in 16:
					for z in 16:
						if image.get_pixel(x*image.get_width()/16,z*image.get_height()/16).a>0.5:samples+=1
				result.floor_capture_samples=samples
				result.floor_capture_used_rect=str(image.get_used_rect())
				result.floor_capture_probe=str(wet_point)
				result.floor_capture_level=node._water_height
				result.floor_capture_triangles=node._floor_viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
				image.save_png(output.path_join("native-floor-pass.png"))
				check(image.get_used_rect().has_area(),"real underwater viewport contains native floor")
		result.water_owners={"floor_controllers":floor_controllers,"local_basins":local_basins}
		check(floor_controllers+local_basins>0,"real water owner was actually checked")
	if measure:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		var original:Shader=terrain.material.shader_override
		var baseline:=Shader.new();baseline.code=original.code.replace(MaterialBridge.SURFACE_PAINT,"")
		for i in 3:
			terrain.material.shader_override=original if i==1 else baseline
			result.route.append(await route(camera,projection,extent,"native paint" if i==1 else "without paint channel"))
		terrain.material.shader_override=original
		check(terrain.get_clipmap_target_position().distance_to(camera.global_position)<0.01,"LOD follows the moving camera after startup")
	# Include the actual board/water/route movement, not just the first camera.
	cache_hits=0;generations=0
	for node:Node in map.find_children("*","Node3D",true,false):
		if node is Patch:
			cache_hits+=node.detail_disk_hits;generations+=node.detail_generations
			if node.detail_generations>0:print("NATIVE_PATCH_GENERATED_END ",node.get_path()," ",node.detail_generations)
	result.cache={"hits":cache_hits,"runtime_generations":generations}
	if prepared:check(cache_hits>0 and generations==0,"prepared native plants stay generation-free through the checked movement")
	scene.free();await frames(4)
	result.errors=errors;result.passed=errors.is_empty()
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("NATIVE_SURFACE_GAME ",JSON.stringify(result))
	quit(0 if errors.is_empty() else 1)
