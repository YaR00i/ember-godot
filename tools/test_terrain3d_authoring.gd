extends "res://tools/test_terrain3d_map_bridge.gd"
## Saved-scene workflow, not just an SDK instance. Editor UI gets its own test.
func stroke(editor:Object,tool:String,point:Vector3,settings:Dictionary,operation:String="ADD")->void:
	# Native SDK sanitizes the dictionary in place, including percentages.
	var brush:=settings.duplicate();brush.strength=100.0
	editor.set_brush_data(brush);editor.set_tool(ClassDB.class_get_integer_constant("Terrain3DEditor",tool))
	editor.set_operation(ClassDB.class_get_integer_constant("Terrain3DEditor",operation))
	editor.start_operation(point);editor.operate(point,0.0);editor.stop_operation()

func roughness_pixel(terrain:Node3D,camera:Camera3D,point:Vector3)->float:
	# Inspect the actual production fragment's final ROUGHNESS on the GPU.
	var original:Shader=terrain.material.shader_override
	var code:=original.code;var end:=code.rfind("}")
	var diagnostic:=Shader.new()
	diagnostic.code=code.left(end)+"\nALBEDO=vec3(0.0);EMISSION=vec3(ROUGHNESS);SPECULAR=0.0;\n"+code.substr(end)
	terrain.material.shader_override=diagnostic
	await frames(5)
	var value:=ground_color(root.get_texture().get_image(),camera,point).srgb_to_linear().r
	terrain.material.shader_override=original
	await frames(4)
	return value

func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):quit(2);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("fixture=res://build/"):output=arg.trim_prefix("fixture=")
	Prep.cache_root=output.path_join("scatter")
	DirAccess.make_dir_recursive_absolute(output)
	var world:=Node3D.new();world.name="NativeAuthoring";root.add_child(world)
	var environment:=WorldEnvironment.new();root.add_child(environment)
	environment.environment=Environment.new();environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=1.0
	var map:=fixture();world.add_child(map);map.owner=world;map.get_node("TestGrass").owner=world
	var camera:=Camera3D.new();world.add_child(camera);camera.position=Vector3(-144,100,-104);camera.look_at(Vector3(-144,24,-144));camera.current=true
	await settle(map)
	check(await map.convert_to_native_terrain(output.path_join("native"),world),"map conversion: "+map.native_terrain_error)
	if map.native_terrain_node()==null:world.free();quit(1);return
	var terrain:Node3D=map.native_terrain_node()
	check(terrain.owner==world and terrain.get_parent()==map,"real editable native node belongs to scene")
	check(terrain.assets.get_texture_list().size()==2,"native texture selectors use map palette")
	var projection:Node3D=map._visual_surface_projection
	var point:=projection.to_global(Vector3(34,24,34))
	var before:float=terrain.data.get_surface_height(point)
	var history:=History.new();world.add_child(history);terrain.set_plugin(history)
	var editor=ClassDB.instantiate("Terrain3DEditor");editor.set_terrain(terrain);terrain.set_editor(editor)
	var brush:=Image.create_empty(32,32,false,Image.FORMAT_RF);brush.fill(Color.WHITE)
	var settings:Dictionary={"brush":[brush,ImageTexture.create_from_image(brush)],"size":16.0,"strength":100.0,"mouse_pressure":1.0,"auto_regions":false,"modifier_alt":false,"modifier_ctrl":false,"asset_id":1,"texture":true}
	settings.texture_asset_ids=PackedInt32Array([1])
	editor.set_brush_data(settings);editor.set_tool(ClassDB.class_get_integer_constant("Terrain3DEditor","SCULPT"));editor.set_operation(0)
	editor.start_operation(point);editor.operate(point,0.0);editor.stop_operation()
	check(terrain.data.get_surface_height(point)>before,"native sculpt")
	history.history.undo();check(absf(terrain.data.get_surface_height(point)-before)<0.001,"native undo")
	history.history.redo()
	var raised:float=terrain.data.get_surface_height(point)
	editor.set_tool(ClassDB.class_get_integer_constant("Terrain3DEditor","TEXTURE"))
	editor.set_operation(ClassDB.class_get_integer_constant("Terrain3DEditor","REPLACE"))
	editor.start_operation(point);editor.operate(point,0.0);editor.stop_operation()
	print("AUTHORING_PAINT ids=",terrain.data.get_texture_id(point)," floor=",projection.floor_surface_sample(point))
	check(projection.floor_surface_sample(point).get("material_role","")=="sand","native paint reaches floor and detail material")
	var patch:Patch=map.get_node("TestGrass")
	await frames(4);await settle(map)
	check(patch._visual==null or patch._visual.multimesh==null or patch._visual.multimesh.instance_count==0,"native sand painting removes prepared grass")
	var painted_key:String=projection.surface_height_signature(Vector2i.ZERO)
	history.history.undo();check(projection.floor_surface_sample(point).get("material_role","")=="grass","paint undo reaches semantic consumers")
	history.history.redo();check(projection.surface_height_signature(Vector2i.ZERO)==painted_key,"paint redo retains float/control content key")
	var surface_point:=projection.to_global(Vector3(42,24,50))
	camera.global_position=surface_point+Vector3(0,60,0);camera.look_at(surface_point,Vector3.FORWARD)
	await frames(6)
	var neutral:=ground_color(root.get_texture().get_image(),camera,surface_point)
	var dry_roughness:float=await roughness_pixel(terrain,camera,surface_point)
	var control_before:int=terrain.data.get_control(surface_point)
	var neutral_map:Color=terrain.data.get_color(surface_point)
	settings.color=Color(0.25,0.45,0.65);settings.texture_filter=false
	stroke(editor,"COLOR",surface_point,settings)
	var tinted_map:Color=terrain.data.get_color(surface_point)
	check(absf(tinted_map.r-0.25)<0.01 and absf(tinted_map.b-0.65)<0.01,"native color brush stores tint")
	history.history.undo();check(terrain.data.get_color(surface_point).is_equal_approx(neutral_map),"color Undo")
	history.history.redo();await frames(5)
	var tinted:=ground_color(root.get_texture().get_image(),camera,surface_point)
	check(tinted.r<neutral.r*0.8 and tinted.g<neutral.g*0.85,"GPU material consumes native tint")
	stroke(editor,"COLOR",surface_point,settings,"SUBTRACT")
	check(terrain.data.get_color(surface_point).is_equal_approx(neutral_map),"native color eraser resets tint")
	history.history.undo()
	settings.roughness=-60.0;stroke(editor,"ROUGHNESS",surface_point,settings)
	var wet_alpha:float=terrain.data.get_roughness(surface_point)
	check(absf(wet_alpha-0.2)<0.01,"native wetness brush stores -60 percent")
	var wet_roughness:float=await roughness_pixel(terrain,camera,surface_point)
	check(dry_roughness-wet_roughness>0.45,"GPU native wetness lowers material roughness")
	history.history.undo();check(absf(terrain.data.get_roughness(surface_point)-0.5)<0.01,"wetness Undo preserves tint")
	check(terrain.data.get_color(surface_point).is_equal_approx(tinted_map),"wetness keeps color independent")
	history.history.redo()
	stroke(editor,"ROUGHNESS",surface_point,settings,"SUBTRACT")
	check(absf(terrain.data.get_roughness(surface_point)-0.5)<0.01,"native wetness eraser resets roughness")
	history.history.undo();await frames(5)
	check(terrain.data.get_control(surface_point)==control_before,"surface paint preserves material IDs/holes")
	check(projection.surface_height_signature(Vector2i.ZERO)==painted_key,"tint/wetness keep prepared grass content key")
	var saved_color:=ground_color(root.get_texture().get_image(),camera,surface_point)
	root.get_texture().get_image().save_png(output.path_join("native-surface-paint.png"))
	print("NATIVE_SURFACE_GPU neutral=",neutral," tinted=",tinted," dry_roughness=",dry_roughness," wet_roughness=",wet_roughness)
	editor.set_tool(ClassDB.class_get_integer_constant("Terrain3DEditor","HEIGHT"));editor.set_operation(0)
	settings.height=-8.0;settings.strength=100.0;editor.set_brush_data(settings)
	var low:=projection.to_global(Vector3(16,0,16));editor.start_operation(low);editor.operate(low,0.0);editor.stop_operation()
	var low_inputs:Dictionary=map._native_terrain_bridge.provider.scatter_inputs(Rect2i(16,16,1,1))
	check(low_inputs.solid[0]==1 and low_inputs.heights[0]<0,"negative native height is solid, not a hole")
	painted_key=projection.surface_height_signature(Vector2i.ZERO)
	check(map.save_native_terrain(),"Save World native data hook: "+map.native_terrain_error)
	history.history.clear_history();history.history.free();terrain.set_editor(null);terrain.set_plugin(null);editor.free();history.free()
	world.propagate_notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
	var packed:=PackedScene.new();check(packed.pack(world)==OK,"pack native map scene")
	var path:=output.path_join("map.tscn");check(ResourceSaver.save(packed,path)==OK,"native scene save")
	var text:=FileAccess.get_file_as_string(path)
	check(not text.contains("ember_role_weights") and not text.contains("png_albedo_bank"),"derived GPU banks excluded from scene")
	check(not text.contains("render_layers ="),"derived native layer mask excluded from scene")
	camera.reparent(root)
	world.free();await frames(4)
	var saved:=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	world=saved.instantiate();root.add_child(world);map=world.get_node("Map")
	var deadline:=Time.get_ticks_msec()+30000
	while map.native_terrain_node()==null and Time.get_ticks_msec()<deadline:await process_frame
	check(map.native_terrain_node()!=null,"ordinary MapLoader reopens native scene: "+map.native_terrain_error)
	if map.native_terrain_node()!=null:
		terrain=map.native_terrain_node();projection=map._visual_surface_projection
		check(absf(terrain.data.get_surface_height(point)-raised)<0.001,"saved sculpt survives ordinary load")
		check(projection.floor_surface_sample(point).get("material_role","")=="sand","saved paint survives ordinary load")
		check(projection.surface_height_signature(Vector2i.ZERO)==painted_key,"saved native placement signature stable")
		check(terrain.data.get_color(surface_point).is_equal_approx(tinted_map),"native tint survives ordinary reopen")
		check(absf(terrain.data.get_roughness(surface_point)-wet_alpha)<0.001,"native wetness survives ordinary reopen")
		await frames(6)
		var reopened:=ground_color(root.get_texture().get_image(),camera,surface_point)
		check(Vector3(reopened.r,reopened.g,reopened.b).distance_to(Vector3(saved_color.r,saved_color.g,saved_color.b))<0.05,"GPU native tint survives ordinary reopen")
		check(absf(await roughness_pixel(terrain,camera,surface_point)-wet_roughness)<0.02,"GPU native wetness survives ordinary reopen")
		query(map,map._native_terrain_bridge)
	world.free();camera.free();environment.free();await frames(3)
	if errors.is_empty():print("NATIVE_AUTHORING PASS conversion/native-tools/material+tint+wetness/GPU/undo/redo/save/ordinary-reopen/content-keys")
	quit(0 if errors.is_empty() else 1)
