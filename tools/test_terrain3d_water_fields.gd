extends "res://tools/test_terrain3d_authoring.gd"
## The real water owner must read current native floats, not import columns.
const WaterSnapshot=preload("res://scripts/prototypes/ember_water_terrain_snapshot.gd")
const Regions=preload("res://scripts/prototypes/ember_compact_water_regions.gd")
func regional_input()->EmberTerrainPilotResource:
	var source:=Terrain.new();source.width=1152;source.depth=96;source.height_limit=64
	for channel in Terrain.Sections.CHANNELS:
		var values:Variant=PackedInt32Array() if channel in ["heights","water_levels"] else PackedByteArray()
		values.resize(source.width*source.depth)
		for z in source.depth:
			for x in source.width:
				values[x+z*source.width]=4 if channel=="heights" and z<48 else 9 if channel=="heights" else 8 if channel=="water_levels" and z<48 else 2 if channel=="water_materials" and z<48 else 0
		source.set(channel,values)
	var result:=WaterSnapshot.from_document(source.sectioned_copy())
	for key:Vector2i in result.sections:
		var part:=WaterSnapshot.from_document(result.sections[key])
		part.floor_values.resize(part.width*part.depth);part.floor_present.resize(part.floor_values.size());part.floor_present.fill(1)
		for i in part.floor_values.size():part.floor_values[i]=part.heights[i]+0.25
		result.sections[key]=part
	return result

func prepare_fields(fields:RefCounted,input:EmberTerrainPilotResource,revision:int)->void:
	fields.request(input,revision)
	var until:=Time.get_ticks_msec()+60000
	while not fields.prepare() and Time.get_ticks_msec()<until:await process_frame
	while not fields.gpu_ready() and Time.get_ticks_msec()<until:await process_frame
	check(fields.gpu_ready(),"regional snapshots prepared");fields.commit()

func verify_regions()->void:
	var input:=regional_input();var fields:=Regions.new();fields.cache_directory=output.path_join("regional-cache")
	await prepare_fields(fields,input,1)
	var distant:RefCounted=fields.regions[Vector2i(2,0)].sea
	var first_key:String=fields.regions[Vector2i.ZERO].disk_key
	var changed:=input.working_copy();changed.sections[Vector2i.ZERO]=input.sections[Vector2i.ZERO].working_copy()
	changed.sections[Vector2i.ZERO].floor_values[20+20*384]+=0.125
	check(input.sections[Vector2i.ZERO].floor_values[20+20*384]==4.25,"snapshot edits do not change baseline")
	await prepare_fields(fields,changed,2)
	check(fields.stats.reused_regions==1 and fields.regions[Vector2i(2,0)].sea==distant,"unaffected native region retains exact wave history")
	check(fields.regions[Vector2i.ZERO].disk_key!=first_key,"fractional-only change invalidates water content key")
	await prepare_fields(fields,input,3)
	check(fields.regions[Vector2i.ZERO].disk_key==first_key and fields.stats.disk_hits==2,"Undo restores native disk entries")
	print("NATIVE_WATER_REGIONAL ",JSON.stringify(fields.stats));fields.close()

func ready_water(water:Node,map:EmberMapLoader)->void:
	var deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if water._prepared and water._field_revision==map._visual_surface_projection.column_revision():return
	check(false,"water commits current terrain revision")

func floor_field(water:Node,cell:Vector2i)->float:
	var entry:Dictionary=water._water_regions.regions[Vector2i.ZERO]
	return entry.height.get_image().get_pixelv(cell-entry.window.position).r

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
	var environment:=WorldEnvironment.new();environment.name="WorldEnvironment";look.add_child(environment);environment.environment=Environment.new()
	var sun:=DirectionalLight3D.new();sun.name="Sun";look.add_child(sun)
	world.add_child(map);map.owner=world;look.owner=world;environment.owner=world;sun.owner=world
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	await settle(map)
	check(await map.convert_to_native_terrain(output.path_join("native"),world),"native conversion")
	var terrain:Node3D=map.native_terrain_node();var projection:Node3D=map._visual_surface_projection
	var point:=projection.to_global(Vector3(34.5,24,34.5))
	camera.global_position=point+Vector3(0,70,65);camera.look_at(point);terrain.set_camera(camera)
	var water:Node=load("res://prefabs/items/shared_world_water.tscn").instantiate();water.name="Water";water.wave_height_voxels=0.0;water.sea_swash_height=0.0;world.add_child(water);water.owner=world
	await ready_water(water,map)
	if "no-legacy" in OS.get_cmdline_user_args():
		var stats:=legacy_ground_stats(projection);print("NATIVE_LEGACY_GROUND ",JSON.stringify(stats))
		check(stats.ground_meshes==0 and stats.collision_shapes==0,"native owner does not prepare hidden legacy ground")
	var initial_geometry:String=projection._geometry_keys.get(Vector2i.ZERO,"")
	var initial:=floor_field(water,Vector2i(34,34))
	check(absf(initial-projection.to_local(Vector3(point.x,terrain.data.get_surface_height(point),point.z)).y)<0.001,"water RF follows exact native floor")
	var history:=History.new();world.add_child(history);terrain.set_plugin(history)
	var editor=ClassDB.instantiate("Terrain3DEditor");editor.set_terrain(terrain);terrain.set_editor(editor)
	var brush:=Image.create_empty(32,32,false,Image.FORMAT_RF);brush.fill(Color.WHITE)
	var settings:Dictionary={"brush":[brush,ImageTexture.create_from_image(brush)],"size":16.0,"strength":100.0,"mouse_pressure":1.0,"auto_regions":false,"height":point.y+3.375,"modifier_alt":false,"modifier_ctrl":false}
	var original_sea:RefCounted=water._water_regions.regions[Vector2i.ZERO].sea
	settings.color=Color(0.3,0.5,0.7)
	stroke(editor,"COLOR",point,settings);await ready_water(water,map)
	check(water._water_regions.regions[Vector2i.ZERO].sea==original_sea,"paint-only edit retains native wave history")
	history.history.undo();await ready_water(water,map)
	stroke(editor,"HEIGHT",point,settings)
	await ready_water(water,map)
	var expected:=projection.to_local(Vector3(point.x,terrain.data.get_surface_height(point),point.z)).y
	var edited:=floor_field(water,Vector2i(34,34))
	print("NATIVE_WATER_FIELDS initial=",initial," edited=",edited," native=",expected," stats=",water._water_regions.stats)
	check(absf(edited-expected)<0.001 and absf(edited-initial)>0.1,"sculpt reaches fractional water RF")
	if "no-legacy" in OS.get_cmdline_user_args():check(projection._geometry_keys.get(Vector2i.ZERO,"")!=initial_geometry,"native sculpt also updates water topology cache")
	history.history.undo();await ready_water(water,map)
	check(absf(floor_field(water,Vector2i(34,34))-initial)<0.001,"water Undo restores floor")
	settings.height=projection.to_global(Vector3(34.5,33.375,34.5)).y
	stroke(editor,"HEIGHT",point,settings);await ready_water(water,map)
	check(water._water_regions.sample(Vector2i(34,34),false).get("dry_bank",false),"raised native island becomes a dry swash bank")
	print("NATIVE_WATER_DRY_QUERY query=",projection.water_surface_sample(point)," swash=",water._water_regions.sample(Vector2i(34,34),false)," detail=",water._water_regions.surface_height(Vector2(34.5,34.5),true)," native=",projection._smooth_height(Vector2(34.5,34.5)))
	check(not projection.water_surface_sample(point).get("wet",true),"native CPU water query sees raised floor")
	history.history.undo();await ready_water(water,map)
	stroke(editor,"HOLES",point,settings);await ready_water(water,map)
	check(not is_finite(terrain.data.get_surface_height(point)),"native hole authored")
	check(floor_field(water,Vector2i(34,34))<-100000,"hole has no invented RF floor")
	check(not water._water_regions.sample(Vector2i(34,34),false).get("dry_bank",false),"hole is not a dry swash bank")
	check(projection.water_surface_sample(point).get("wet",false),"authored water can remain over a native hole")
	history.history.undo();await ready_water(water,map)
	settings.height=projection.to_global(Vector3(34.5,-4.625,34.5)).y
	stroke(editor,"HEIGHT",point,settings);await ready_water(water,map)
	check(absf(floor_field(water,Vector2i(34,34))+4.625)<0.001,"negative native floor stays solid and fractional")
	var saved_key:String=water._water_regions.regions[Vector2i.ZERO].disk_key
	var saved_geometry:Dictionary=projection._geometry_keys.duplicate()
	check(map.save_native_terrain(),"save native regions")
	var packed:=PackedScene.new();check(packed.pack(world)==OK,"pack saved map")
	var path:=output.path_join("water-map.tscn");check(ResourceSaver.save(packed,path)==OK,"save map scene")
	# CPU preparation must derive exactly the runtime key from saved native data.
	var messages:=[]
	var code:=OS.execute(OS.get_executable_path(),PackedStringArray(["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tools/prepare_compact_water_cache.gd","--","--source="+path,"--cache="+output.path_join("prepared-water")]),messages,true)
	print("NATIVE_WATER_OFFLINE code=",code," ",messages)
	check(code==0,"offline native water preparation")
	check(FileAccess.file_exists(output.path_join("prepared-water").path_join(saved_key+".ewc")),"offline/native runtime cache key parity")
	messages.clear()
	code=OS.execute(OS.get_executable_path(),PackedStringArray(["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tools/prepare_terrain_geometry_cache.gd","--","--source="+path,"--cache="+output.path_join("geometry"),"--water-cache="+output.path_join("prepared-water"),"--bundle="+output.path_join("bundle")]),messages,true)
	print("NATIVE_WATER_GEOMETRY_CLI code=",code," ",messages)
	check(code==0,"common geometry preparation accepts native water input")
	if "no-legacy" in OS.get_cmdline_user_args():
		for key:String in saved_geometry.values():check(FileAccess.file_exists(output.path_join("geometry").path_join(key+".edc")),"prepared geometry matches runtime native-water key")
	history.history.clear_history();history.history.free()
	terrain.set_editor(null);terrain.set_plugin(null);editor.free()
	camera.reparent(root);world.free();await frames(4)
	world=(ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate()
	root.add_child(world);map=world.get_node("Map");water=world.get_node("Water")
	var deadline:=Time.get_ticks_msec()+30000
	while map.native_terrain_node()==null and Time.get_ticks_msec()<deadline:await process_frame
	await ready_water(water,map)
	check(absf(floor_field(water,Vector2i(34,34))+4.625)<0.001,"ordinary reopen reads saved native floor")
	check(water._water_regions.regions[Vector2i.ZERO].disk_key==saved_key,"ordinary reopen retains content key")
	var provider:RefCounted=map._native_terrain_bridge.provider
	print("NATIVE_WATER_SAMPLING cells=",provider.water_sampled_cells," input_hits=",provider.water_input_hits," max_slice_us=",provider.water_max_slice_us)
	check(provider.water_input_hits>0 and provider.water_sampled_cells==0,"ordinary reopen consumes prepared native input without resampling")
	if "no-legacy" in OS.get_cmdline_user_args():
		var stats:=legacy_ground_stats(map._visual_surface_projection)
		check(stats.ground_meshes==0 and stats.collision_shapes==0,"ordinary reopen has no legacy ground")
	# A corrupt disposable input must fall back to the native owner, never the
	# stale semantic heights. The authored files remain untouched.
	var cache_key:String=provider._water_snapshot.prepared_inputs[0]
	var cache_path:String=provider.input_cache_directory.path_join(cache_key+".edc")
	var broken:=FileAccess.open(cache_path,FileAccess.WRITE);broken.store_string("broken-test-cache");broken.close()
	world.free();await frames(4)
	world=(ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate();root.add_child(world)
	map=world.get_node("Map");water=world.get_node("Water");deadline=Time.get_ticks_msec()+30000
	while map.native_terrain_node()==null and Time.get_ticks_msec()<deadline:await process_frame
	await ready_water(water,map)
	check(map._native_terrain_bridge.provider.water_sampled_cells>0,"corrupt prepared input resamples native data")
	check(absf(floor_field(water,Vector2i(34,34))+4.625)<0.001,"corrupt prepared input preserves native floor")
	world.free();camera.free();await frames(4)
	await verify_regions()
	print("NATIVE_WATER_FIELDS ","PASS" if errors.is_empty() else "FAIL"," ",output)
	quit(0 if errors.is_empty() else 1)
