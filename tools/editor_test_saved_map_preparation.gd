@tool
extends EditorPlugin
## Enable only in a physical .city-engine-review copy; invokes native Save.
const Bundle=preload("res://scripts/prototypes/ember_terrain_prepared_bundle.gd")
var errors:Array[String]=[]
var reports:Dictionary={}
func _enter_tree()->void:run.call_deferred()
func check(ok:bool,message:String)->void:
	if not ok:errors.append(message);printerr("SAVED_MAP_EDITOR_FAIL ",message)
func frames(count:int)->void:
	for i in count:await get_tree().process_frame
func native_save()->int:
	# Native Save opens a progress task and must run outside deferred/message flush.
	return EditorInterface.save_scene()
func save_world(world:Node)->bool:
	return world.save_all()
func settle_ground()->void:
	var deadline:=Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<deadline:
		var scene:=EditorInterface.get_edited_scene_root()
		var map:Node=scene.get_node_or_null("Map") if scene!=null else null
		var projection:Node=map._visual_surface_projection if map is EmberMapLoader else null
		if projection!=null and projection.pending_tile_count()==0:return
		await frames(1)

func wait_report(source:String)->Dictionary:
	var deadline:=Time.get_ticks_msec()+180000
	while not reports.has(source) and Time.get_ticks_msec()<deadline:await frames(1)
	check(reports.has(source),"native Save launches background preparation: "+source)
	var result:Dictionary=reports.get(source,{"error":"Timeout"});reports.erase(source)
	return result
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review") and not FileAccess.file_exists("res://../.city-engine-review"):
		printerr("SAVED_MAP_EDITOR_FAIL requires marked physical QA copy");return
	await frames(20)
	var importer:=get_parent().get_node_or_null("EmberImportPlugin")
	if importer==null:check(false,"importer exists");get_tree().quit(1);return
	var startup_deadline:=Time.get_ticks_msec()+120000
	while (EditorInterface.get_edited_scene_root()==null or EditorInterface.get_resource_filesystem().is_scanning() or (is_instance_valid(importer._editor_preparation) and importer._editor_preparation.visible)) and Time.get_ticks_msec()<startup_deadline:await frames(1)
	var preparation:Node=importer._saved_map_preparation
	preparation.finished.connect(func(source:String,report:Dictionary):reports[source]=report)
	for source:String in ["res://scenes/landscape_compact.tscn","res://scenes/mira_palace_test.tscn"]:
		print("SAVED_MAP_EDITOR_OPEN ",source)
		if EditorInterface.get_edited_scene_root()==null or EditorInterface.get_edited_scene_root().scene_file_path!=source:
			EditorInterface.open_scene_from_path.call_deferred(source)
		var open_deadline:=Time.get_ticks_msec()+120000
		while (EditorInterface.get_edited_scene_root()==null or EditorInterface.get_edited_scene_root().scene_file_path!=source) and Time.get_ticks_msec()<open_deadline:await frames(1)
		var deadline:=Time.get_ticks_msec()+120000
		while is_instance_valid(importer._editor_preparation) and importer._editor_preparation.visible and Time.get_ticks_msec()<deadline:await frames(1)
		var scene:=EditorInterface.get_edited_scene_root()
		check(scene!=null and scene.scene_file_path==source,"native scene opened: "+str(scene.scene_file_path if scene!=null else "null"))
		if scene==null or scene.scene_file_path!=source:get_tree().quit(1);return
		await settle_ground()
		check(await native_save()==OK,"native Save succeeds")
		var saved_sha:=FileAccess.get_sha256(source)
		var report:=await wait_report(source)
		check(report.get("error","Missing report")=="","native saved map prepared: "+str(report))
		check(FileAccess.get_sha256(source)==saved_sha,"background work leaves saved scene byte-identical")
		check(Bundle.inspect(Bundle.map_root(source)).error=="","native saved map package validates")
		print("SAVED_MAP_EDITOR_READY ",source," ",JSON.stringify(report))
		print("SAVED_MAP_EDITOR_SAVE_WORLD ",source)
		check(await save_world(importer._world_editor),"Save World succeeds")
		var repeated:=await wait_report(source)
		check(repeated.get("error","Missing report")=="" and repeated.get("runtime_generations",-1)==0,"Save World reuses prepared positions")
		EditorInterface.reload_scene_from_path.call_deferred(source)
		await frames(20)
		await settle_ground()
		check(EditorInterface.get_edited_scene_root().scene_file_path==source,"native reopen retains map")
	if errors.is_empty():print("SAVED_MAP_EDITOR PASS main/palace/native-save/save-world/reopen/byte-identical-bake")
	await frames(5);get_tree().quit(0 if errors.is_empty() else 1)
