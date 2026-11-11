extends SceneTree
## Run from a real exported PCK, in a fresh private user profile.
const Preparation=preload("res://scripts/ember_detail_preparation.gd")
const Patch=preload("res://scripts/ember_grass_patch.gd")
var errors:Array[String]=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,message:String)->void:
	if not ok:errors.append(message);printerr("SAVED_MAP_EXPORT_FAIL ",message)
func run()->void:
	if not OS.get_user_data_dir().contains("EmberPreparedExport-"):
		printerr("SAVED_MAP_EXPORT_FAIL requires private EmberPreparedExport profile");quit(1);return
	check(not DirAccess.dir_exists_absolute(Preparation.ROOT),"empty writable scatter cache")
	var source:=str(ProjectSettings.get_setting("application/run/main_scene",""))
	var scene:Node=(load(source) as PackedScene).instantiate();root.add_child(scene)
	var map:EmberMapLoader=scene.get_node("Map")
	var projection:Node3D=map._visual_surface_projection
	var context=Preparation.for_projection(projection)
	check(context.disk.packaged_directory.is_empty(),"PCK metadata cannot select an editor-only data directory")
	var count:=0
	for patch:Node in map.find_children("*","Node3D",true,false):
		if not patch is Patch or patch.detail_kind not in [0,1,2,3]:continue
		projection.set_runtime_start_anchor(patch.global_position)
		for look in (range(1) if patch.painted_only else range(3)):
			if not patch.painted_only:patch.set_world_look(look)
			var deadline:=Time.get_ticks_msec()+30000
			while (patch._dirty or patch._rebuilding or patch.prepared_placement_key.is_empty()) and Time.get_ticks_msec()<deadline:await process_frame
			check(not patch._dirty and not patch._rebuilding,"published "+str(patch.name))
			check(patch.detail_generations==0 and patch.detail_disk_hits>0,"exported placements read without generation "+str(patch.name))
		count+=1
	check(count==4,"all fixture patches exported")
	check(not DirAccess.dir_exists_absolute(Preparation.ROOT),"shipped records never copied into writable cache")
	scene.queue_free();await process_frame
	if errors.is_empty():print("SAVED_MAP_EXPORT PASS real-export/PCK/empty-local/grass/flowers/legacy-three-looks/no-copy")
	quit(0 if errors.is_empty() else 1)
