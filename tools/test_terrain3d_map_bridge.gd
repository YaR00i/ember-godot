extends SceneTree
## Native full-map bridge lifecycle; marker-only, no author scenes saved.
const Terrain=preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const Bridge=preload("res://scripts/ember_terrain3d_bridge.gd")
const Patch=preload("res://scripts/ember_grass_patch.gd")
const Prep=preload("res://scripts/ember_detail_preparation.gd")
var errors:Array[String]=[]
var output:="user://ember-tests/native-map-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
static func legacy_ground_stats(projection:Node)->Dictionary:
	var meshes:Dictionary={};var shapes:=0;var vertices:=0
	for host:Node in projection._tiles.values():
		var mesh:Mesh=host.get_node("Ground").mesh
		if mesh!=null and mesh.get_surface_count()>0 and not meshes.has(mesh.get_instance_id()):
			meshes[mesh.get_instance_id()]=true
			for surface in mesh.get_surface_count():vertices+=mesh.surface_get_array_len(surface)
		if host.get_node("GroundPhysics/Shape").shape!=null:shapes+=1
	return {"ground_meshes":meshes.size(),"collision_shapes":shapes,"ground_vertices":vertices,"tiles":projection._tiles.size(),"profile":projection._profile}
func ground_color(image:Image,camera:Camera3D,world:Vector3)->Color:
	var pixel:=Vector2i(camera.unproject_position(world)*Vector2(image.get_size())/camera.get_viewport().get_visible_rect().size)
	var color:=Color(0,0,0,0)
	for z in range(-2,3):
		for x in range(-2,3):color+=image.get_pixelv((pixel+Vector2i(x,z)).clamp(Vector2i.ZERO,image.get_size()-Vector2i.ONE))
	return color/25.0
class History extends Node:
	var ui:Node
	var history:=UndoRedo.new()
	var actions:=0
	func _ready()->void:ui=Node.new();add_child(ui)
	func create_undo_action(label:String)->void:history.create_action(label);actions+=1
	func add_undo_method(method:Callable)->void:history.add_undo_method(method)
	func add_do_method(method:Callable)->void:history.add_do_method(method)
	func commit_action(execute:bool)->void:history.commit_action(execute)
func _initialize()->void:run.call_deferred()
func check(ok:bool,message:String)->void:
	if not ok:errors.append(message);printerr("NATIVE_MAP_FAIL ",message)
func frames(count:int)->void:
	for i in count:await process_frame
func fixture()->EmberMapLoader:
	var source:=Terrain.new();source.width=96;source.depth=96;source.height_limit=96
	source.palette=PackedColorArray([Color.TRANSPARENT,Color.GREEN,Color.SANDY_BROWN])
	source.palette_surface_roles=PackedStringArray(["","grass","sand"])
	source.palette_material_ids=PackedStringArray(["","cartoon_grass","cartoon_sand"])
	for channel in Terrain.Sections.CHANNELS:
		var values:Variant=PackedInt32Array() if channel in ["heights","water_levels"] else PackedByteArray()
		values.resize(96*96);values.fill(24 if channel=="heights" else 1 if channel in ["top_materials","base_materials"] else 0)
		if channel=="heights":
			for z in 96:
				for x in 96:values[x+z*96]=0 if x>=70 and x<=82 and z>=70 and z<=82 else 24+mini(12,maxi(0,x-48)/2)
		if channel=="top_materials":
			for z in 96:
				for x in range(56,96):values[x+z*96]=2
		source.set(channel,values)
	var map:=EmberMapLoader.new();map.name="Map";map.compact_terrain=source.sectioned_copy();map.compact_ground_style=1;map.world_look=0
	map.position=Vector3(-192,0,-192)
	if "frame=yaw-scale" in OS.get_cmdline_user_args():
		map.rotation.y=deg_to_rad(27);map.scale=Vector3(1.2,0.8,1.2)
	var grass:=Patch.new();grass.name="TestGrass";grass.painted_only=true;grass.density_cells={Vector2i(8,8):200}
	map.add_child(grass)
	return map
func settle(map:EmberMapLoader)->void:
	var end:=Time.get_ticks_msec()+45000
	while Time.get_ticks_msec()<end:
		await process_frame
		var patch:Patch=map.get_node("TestGrass")
		if map._visual_surface_projection.pending_tile_count()==0 and not patch._dirty and not patch._rebuilding:return
	check(false,"map settles")
func query(map:EmberMapLoader,bridge:Node)->void:
	var projection:Node3D=map._visual_surface_projection
	var maximum:=0.0
	for z in range(8,88,8):
		for x in range(8,88,8):
			var point:=projection.to_global(Vector3(x,80,z))
			var hit:Dictionary=projection.floor_surface_sample(point)
			var ray:=PhysicsRayQueryParameters3D.create(point,point-Vector3(0,200,0),1<<19)
			var physical:=map.get_world_3d().direct_space_state.intersect_ray(ray)
			if projection.document.column_value("heights",projection.document.column_index(x,z))<=0:
				check(not hit.get("solid",false) and physical.is_empty(),"native hole has no floor/collider")
				continue
			check(hit.get("solid",false),"native floor present")
			check(not physical.is_empty(),"native collider supports sample")
			if not physical.is_empty():maximum=maxf(maximum,absf(physical.position.y-hit.position.y))
	check(maximum/map.imported_tile_size<0.003,"native floor/ray error under 3mm")
	for body:StaticBody3D in projection.find_children("GroundPhysics","StaticBody3D",true,false):check(body.collision_layer==0,"legacy ground collision disabled")
	print("NATIVE_MAP_QUERY max_m=",maximum/map.imported_tile_size)
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):printerr("NATIVE_MAP_FAIL requires marked copy");quit(1);return
	check(ClassDB.class_exists("Terrain3D"),"native addon registered")
	if not ClassDB.class_exists("Terrain3D"):quit(1);return
	Prep.cache_root=output.path_join("scatter")
	var world:=Node3D.new();world.name="World";root.add_child(world)
	var camera:=Camera3D.new();world.add_child(camera);camera.position=Vector3(-144,100,-104);camera.look_at(Vector3(-144,24,-144));camera.current=true
	var light:=DirectionalLight3D.new();world.add_child(light);light.rotation_degrees=Vector3(-48,-30,0)
	var environment:=WorldEnvironment.new();world.add_child(environment);environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color(0.09,0.13,0.2);environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_energy=0.55
	var map:=fixture();world.add_child(map);await settle(map)
	var projection:Node3D=map._visual_surface_projection
	camera.global_position=projection.to_global(Vector3(48,100,88));camera.look_at(projection.to_global(Vector3(48,24,48)))
	await frames(3)
	var original:=map.compact_terrain.duplicate(true)
	var material_probe:=projection.to_global(Vector3(20,24,50))
	var original_color:=ground_color(root.get_texture().get_image(),camera,material_probe)
	if DisplayServer.get_name()!="headless":root.get_texture().get_image().save_png(output.path_join("legacy-material.png"))
	var bridge:=Bridge.new();world.add_child(bridge)
	check(await bridge.import_map(projection,camera),"full-map native import: "+bridge.error)
	if not bridge.error.is_empty():world.free();quit(1);return
	await frames(8);await physics_frame
	query(map,bridge)
	var patch:Patch=map.get_node("TestGrass")
	patch._dirty=true;patch._detail_transform_cache.clear();await settle(map)
	var old_key:=patch.prepared_placement_key
	var chosen:Vector3=patch._visual.global_transform*patch._visual.multimesh.get_instance_transform(0).origin
	var before:float=bridge.terrain.data.get_surface_height(chosen)
	var history:=History.new();world.add_child(history);bridge.terrain.set_plugin(history)
	var editor=ClassDB.instantiate("Terrain3DEditor");editor.set_terrain(bridge.terrain);bridge.terrain.set_editor(editor)
	var brush:=Image.create_empty(32,32,false,Image.FORMAT_RF);brush.fill(Color.WHITE)
	editor.set_brush_data({"brush":[brush,ImageTexture.create_from_image(brush)],"size":24.0,"strength":100.0,"mouse_pressure":1.0,"auto_regions":false,"modifier_alt":false,"modifier_ctrl":false})
	editor.set_tool(1);editor.set_operation(0);editor.start_operation(chosen);editor.operate(chosen,0.0);editor.stop_operation()
	bridge.terrain.collision.update(Vector2i(2147483647,2147483647),true)
	check(bridge.provider.revision>0,"native edit invalidates source adapter automatically")
	check(bridge.terrain.data.get_surface_height(chosen)>before,"native sculpt raises source")
	check(history.actions==1,"native gesture is one Undo action")
	var deadline:=Time.get_ticks_msec()+15000
	while patch.prepared_placement_key==old_key and Time.get_ticks_msec()<deadline:await process_frame
	check(patch.prepared_placement_key!=old_key,"native float edit automatically updates prepared placement key")
	history.history.undo();bridge.terrain.collision.update(Vector2i(2147483647,2147483647),true);await frames(3)
	check(absf(bridge.terrain.data.get_surface_height(chosen)-before)<0.001,"native undo restores height")
	history.history.redo();bridge.terrain.collision.update(Vector2i(2147483647,2147483647),true);await frames(3)
	check(map.compact_terrain.same_terrain_data(original),"semantic import snapshot retained")
	var signatures:Dictionary={}
	for key:Vector2i in projection.document.tile_keys(64):signatures[key]=projection.surface_height_signature(key)
	var saved:Resource=bridge.save_map(output.path_join("native"));check(saved!=null,"native region/descriptor save")
	var edited:float=bridge.terrain.data.get_surface_height(chosen)
	# A tile arriving after handoff must inherit native ownership and restore too.
	var late:Node3D=projection._new_tile_host("LateHandoffTile")
	check(not late.get_node("Ground").visible and late.get_node("GroundPhysics").collision_layer==0,"late tile inherits native handoff")
	history.history.clear_history();history.history.free()
	bridge.terrain.set_editor(null);bridge.terrain.set_plugin(null);editor.free();history.free()
	bridge.detach();bridge.free();await frames(2)
	check(late.get_node("Ground").visible and late.get_node("GroundPhysics").collision_layer==1,"late tile restores legacy ownership")
	late.free()
	var restored:=Time.get_ticks_msec()+20000
	while projection.pending_tile_count()>0 and Time.get_ticks_msec()<restored:await process_frame
	var legacy:=legacy_ground_stats(projection)
	check(legacy.ground_meshes>0 and legacy.collision_shapes>0,"detached adapter rebuilds legacy geometry on demand")
	var loaded:Resource=ResourceLoader.load(output.path_join("native/map.tres"),"",ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	bridge=Bridge.new();world.add_child(bridge);check(await bridge.load_map(projection,loaded,camera),"saved native descriptor loads: "+bridge.error)
	await frames(8);await physics_frame
	check(absf(bridge.terrain.data.get_surface_height(chosen)-edited)<0.001,"native save/reload retains edited height")
	for key:Vector2i in signatures:check(projection.surface_height_signature(key)==signatures[key],"saved native float content key remains reusable")
	query(map,bridge)
	if DisplayServer.get_name()!="headless":root.get_texture().get_image().save_png(output.path_join("native-material.png"))
	var native_color:=ground_color(root.get_texture().get_image(),camera,material_probe)
	check(native_color.g>native_color.r*1.05 and native_color.g>native_color.b*1.05,"native palette retains grass colour")
	check(Vector3(native_color.r,native_color.g,native_color.b).distance_to(Vector3(original_color.r,original_color.g,original_color.b))<0.15,"native material stays close to source colour")
	bridge.detach();bridge.free();world.free();await frames(2)
	if errors.is_empty():print("NATIVE_MAP_BRIDGE PASS import/material/floor+ray/sculpt/cache/undo/redo/save/reload/handoff")
	quit(0 if errors.is_empty() else 1)
