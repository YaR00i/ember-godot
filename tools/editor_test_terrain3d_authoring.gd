@tool
extends EditorPlugin
## Real upstream plugin, shared Godot history and native Save. Marked QA only.
var errors:Array[String]=[]
var prepared:Dictionary={}
func _enter_tree()->void:run.call_deferred()
func frames(count:int)->void:
	for i in count:await get_tree().process_frame
func check(ok:bool,label:String)->void:
	if not ok:errors.append(label);printerr("NATIVE_EDITOR_FAIL ",label)
func save_native_scene()->int:return EditorInterface.save_scene()
func paint(native:EditorPlugin,tool:String,point:Vector3)->void:
	native.ui._on_tool_changed(ClassDB.class_get_integer_constant("Terrain3DEditor",tool),0)
	native.ui._on_setting_changed()
	native.editor.start_operation(point);native.editor.operate(point,0.0);native.editor.stop_operation()
func pick(native:EditorPlugin,tool:String,point:Vector3)->void:
	native.ui.picking=ClassDB.class_get_integer_constant("Terrain3DEditor",tool)
	native.ui.picking_callback=Callable(native.ui.tool_settings,"_on_picked")
	native.ui.pick(point)
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):return
	await frames(30)
	var importer:=get_parent().get_node_or_null("EmberImportPlugin")
	var native:EditorPlugin
	for child:Node in get_parent().get_children():
		if child is EditorPlugin and child.get_script()!=null and child.get_script().resource_path=="res://addons/terrain_3d/src/editor_plugin.gd":native=child
	check(importer!=null and native!=null,"both real plugins loaded")
	if importer==null or native==null:get_tree().quit(1);return
	importer._saved_map_preparation.finished.connect(func(source:String,report:Dictionary):prepared[source]=report)
	var path:=str(ProjectSettings.get_setting("ember/native_qa_scene","res://build/terrain-native-authoring-fixture/map.tscn"))
	var until:=Time.get_ticks_msec()+180000
	while (EditorInterface.get_edited_scene_root()==null or EditorInterface.get_resource_filesystem().is_scanning() or (is_instance_valid(importer._editor_preparation) and importer._editor_preparation.visible)) and Time.get_ticks_msec()<until:await frames(1)
	EditorInterface.open_scene_from_path.call_deferred(path)
	while (EditorInterface.get_edited_scene_root()==null or EditorInterface.get_edited_scene_root().scene_file_path!=path) and Time.get_ticks_msec()<until:await frames(1)
	var scene:=EditorInterface.get_edited_scene_root()
	if scene==null:check(false,"scene open");get_tree().quit(1);return
	var map:EmberMapLoader=scene.get_node("Map")
	while is_instance_valid(importer._editor_preparation) and importer._editor_preparation.visible and Time.get_ticks_msec()<until:await frames(1)
	var world:Node=importer._world_editor
	world.scene_changed(scene)
	world._toggle(true)
	await world._open_native_terrain()
	until=Time.get_ticks_msec()+240000
	while map.native_terrain_node()==null and Time.get_ticks_msec()<until:await frames(1)
	var terrain:=map.native_terrain_node()
	check(terrain!=null,"native map ready: "+map.native_terrain_error)
	if terrain==null:get_tree().quit(1);return
	await frames(8)
	if not is_instance_valid(map) or not map.is_inside_tree() or not terrain.is_inside_tree():
		check(false,"scene remains active after native selection");get_tree().quit(1);return
	check(native.terrain==terrain and native.ui.visible,"upstream UI selected by existing world button")
	if native.terrain!=terrain:get_tree().quit(1);return
	check(not world.active,"old ground gestures relinquish input")
	native.ui.tool_settings.settings["size"].value=2.0
	native.ui._on_setting_changed()
	var size_m:float=native.ui.tool_settings.settings["size"].value
	check(absf(size_m-2.0)<0.01 and absf(float(native.ui.brush_data.get("size"))-map.imported_tile_size*size_m)<0.001,"native brush uses metres in host coordinates")
	var picked:Color=terrain.call("adapt_editor_picked_value",ClassDB.class_get_integer_constant("Terrain3DEditor","HEIGHT"),Color(map.imported_tile_size*3.0,0,0))
	check(absf(picked.r-3.0)<0.001,"height picker returns metres")
	var projection:Node3D=map._visual_surface_projection
	var view:=EditorInterface.get_editor_viewport_3d(0)
	var camera:=view.get_camera_3d()
	var p:=projection.to_global(Vector3(map.compact_terrain.width*0.4,0,map.compact_terrain.depth*0.4))
	var before:float=terrain.data.get_surface_height(p);p.y=before
	native.ui._on_tool_changed(ClassDB.class_get_integer_constant("Terrain3DEditor","SCULPT"),0)
	var brush:=Image.create_empty(32,32,false,Image.FORMAT_RF);brush.fill(Color.WHITE)
	native.editor.set_brush_data({"brush":[brush,ImageTexture.create_from_image(brush)],"size":16.0,"strength":100.0,"mouse_pressure":1.0,"auto_regions":false,"modifier_alt":false,"modifier_ctrl":false})
	native.editor.start_operation(p);native.editor.operate(p,0.0);native.editor.stop_operation()
	var raised:float=terrain.data.get_surface_height(p)
	check(raised>before,"upstream sculpt modifies the map")
	var history= native.get_undo_redo().get_history_undo_redo(native.get_undo_redo().get_object_history_id(terrain))
	history.undo();check(absf(terrain.data.get_surface_height(p)-before)<0.001,"editor history undo")
	history.redo();check(absf(terrain.data.get_surface_height(p)-raised)<0.001,"editor history redo")
	for tool:String in ["COLOR","ROUGHNESS"]:
		check(terrain.call("supports_editor_tool",ClassDB.class_get_integer_constant("Terrain3DEditor",tool)),tool+" supported by host")
		for button:Node in native.ui.toolbar.get_children():
			if button is BaseButton and button.get_meta("Tool",-1)==ClassDB.class_get_integer_constant("Terrain3DEditor",tool):check(not button.disabled,tool+" native toolbar enabled")
	var tile:=Vector2i(floori(map.compact_terrain.width*0.4/64.0),floori(map.compact_terrain.depth*0.4/64.0))
	var key_before:String=projection.surface_height_signature(tile)
	var color_before:Color=terrain.data.get_color(p)
	native.ui.tool_settings.selected_brush_imgs=[brush,ImageTexture.create_from_image(brush)]
	native.ui.tool_settings.set_setting("texture_filter",false)
	native.ui.tool_settings.set_setting("invert",false)
	native.ui.tool_settings.settings["strength"].value=100.0
	native.ui.tool_settings.settings["color"].color=Color(0.32,0.5,0.7)
	paint(native,"COLOR",p)
	var tint:Color=terrain.data.get_color(p)
	print("NATIVE_EDITOR_SURFACE tint=",tint," brush_size=",native.ui.brush_data.get("size")," active_tool=",native.editor.get_tool()," operation=",native.editor.get_operation())
	check(absf(tint.r-0.32)<0.01,"native UI color reaches region")
	history.undo();check(terrain.data.get_color(p).is_equal_approx(color_before),"native UI color Undo")
	history.redo()
	pick(native,"COLOR",p)
	check(absf(native.ui.tool_settings.settings["color"].color.r-tint.r)<0.01,"native color picker")
	native.ui.tool_settings.settings["roughness"].value=-60.0
	paint(native,"ROUGHNESS",p)
	print("NATIVE_EDITOR_SURFACE alpha=",terrain.data.get_roughness(p)," ui=",native.ui.tool_settings.settings["roughness"].value)
	check(absf(terrain.data.get_roughness(p)-0.2)<0.01,"native UI wetness reaches region")
	pick(native,"ROUGHNESS",p)
	check(absf(native.ui.tool_settings.settings["roughness"].value+60.0)<1.1,"native wetness picker")
	check(projection.surface_height_signature(tile)==key_before,"color/wetness preserve placement content key")
	await frames(4)
	check(await save_native_scene()==OK,"ordinary native Save")
	check(map.save_native_terrain(),"shared map save hook")
	await frames(8)
	var output:="user://ember-tests/native-editor-%d.png"%OS.get_process_id()
	# Capture a useful view without changing the author's stored editor camera.
	var capture_camera:=Camera3D.new();view.add_child(capture_camera)
	capture_camera.global_position=p+Vector3(0,160,220);capture_camera.look_at(p);capture_camera.make_current()
	terrain.set_camera(capture_camera)
	await frames(8)
	get_viewport().get_texture().get_image().save_png(output)
	capture_camera.free();camera.make_current();terrain.set_camera(camera)
	print("NATIVE_EDITOR_CAPTURE ",ProjectSettings.globalize_path(output))
	until=Time.get_ticks_msec()+180000
	while (EditorInterface.get_resource_filesystem().is_scanning() or importer._saved_map_preparation._pid>0) and Time.get_ticks_msec()<until:await frames(1)
	check(prepared.has(path) and prepared[path].get("error", "missing report")=="","ordinary Save prepares native grass package: "+str(prepared.get(path,{})))
	native._edit(null);native._make_visible(false)
	var platform:=EditorExportPlatformWindows.new()
	native.export_plugin._begin_customize_resources(platform,PackedStringArray(["Windows"]))
	check(not native.export_plugin._get_customization_configuration_hash()==0,"export hook works without a selected terrain")
	if errors.is_empty():print("NATIVE_EDITOR PASS upstream-ui/shared-history/native-save/color+wetness+pickers/real-map")
	# Native plugin owns the SDK editor; leave its normal teardown in charge.
	await frames(10);get_tree().quit(0 if errors.is_empty() else 1)
