extends SceneTree
## Runs from a PCK: source region files must be supplied by the export plugin.
var errors:Array[String]=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	if not ok:errors.append(label);printerr("NATIVE_EXPORT_FAIL ",label)
func run()->void:
	if not OS.get_user_data_dir().contains("EmberNativeExport-"):quit(2);return
	var scene:Node=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(scene)
	var map:EmberMapLoader=scene.get_node("Map")
	var until:=Time.get_ticks_msec()+30000
	while map.native_terrain_node()==null and map.native_terrain_error.is_empty() and Time.get_ticks_msec()<until:await process_frame
	check(map.native_terrain_node()!=null,"native regions load from exported data directory: "+map.native_terrain_error)
	if map.native_terrain_node()!=null:
		var projection:Node3D=map._visual_surface_projection
		var point:=projection.to_global(Vector3(34,0,34))
		var floor_hit:Dictionary=projection.floor_surface_sample(point)
		check(floor_hit.get("solid",false) and floor_hit.get("material_role","")=="sand","painted native floor is present in PCK")
		check(map.native_terrain.region_stamp()!="".sha256_text(),"export contains actual region bytes")
		check(map.native_terrain_node().data.get_surface_height(projection.to_global(Vector3(16,0,16)))<0,"negative native sculpt retained in PCK")
	scene.free();await process_frame
	if errors.is_empty():print("NATIVE_EXPORT PASS real-PCK/native-regions/sculpt/paint")
	quit(0 if errors.is_empty() else 1)
