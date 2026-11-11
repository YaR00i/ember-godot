extends "res://tools/test_prepare_grass_positions.gd"
## Real worker/save/load lifecycle, independent of the running author editor.
const SavedPreparation = preload("res://addons/ember_import/ember_saved_map_preparation.gd")
var coordinator: Node
var completed: Array[Dictionary] = []

func _initialize() -> void:
	directory = "res://build/terrain-prepared-fixtures/map-%d" % Time.get_ticks_usec()
	run.call_deferred()

func save_fixture(height:int,second_cell:bool,rock_x:float,patch_count:=3)->void:
	super.save_fixture(height,second_cell,rock_x,patch_count)
	var path:=directory.path_join("map.tscn")
	var scene:Node=(ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate()
	var map:EmberMapLoader=scene.get_node("Map")
	var legacy:=Patch.new();legacy.name="LegacyGrass";legacy.position=Vector3(128,0,32)
	legacy.size_blocks=Vector2(2,2);legacy.tufts_per_block=4
	map.get_node("Props").add_child(legacy);legacy.owner=scene
	var packed:=PackedScene.new();check(packed.pack(scene)==OK and ResourceSaver.save(packed,path)==OK,"save legacy parameters")
	scene.free()

func wait_finished() -> Dictionary:
	var deadline := Time.get_ticks_msec()+180000
	while completed.is_empty() and Time.get_ticks_msec()<deadline: await process_frame
	check(not completed.is_empty(),"background preparation completes")
	return completed.pop_front() if not completed.is_empty() else {"error":"Timeout"}

func check_development_play(source_path:="") -> void:
	if source_path.is_empty():source_path=directory.path_join("map.tscn")
	Preparation.cache_root=Preparation.ROOT
	var scene:Node=(ResourceLoader.load(source_path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate()
	root.add_child(scene)
	var map:EmberMapLoader
	for node in scene.find_children("*","Node3D",true,false):
		if node is EmberMapLoader:map=node;break
	var context=Preparation.for_projection(map._visual_surface_projection)
	check(context.disk.packaged_directory==ProjectSettings.globalize_path(Bundle.map_root(scene.scene_file_path)).path_join("details"),"ordinary Play binds this saved map package automatically")
	# No cached local records from other tests can hide a missing packaged read.
	context.disk.directory=directory.path_join("empty-runtime")
	context.disk.packaged_for_directory=context.disk.directory
	var patches:Array=[map.get_node("Props/Grass0"),map.get_node("Props/Grass1"),map.get_node("Props/Grass2"),map.get_node("Props/LegacyGrass")]
	check(await settle(map,patches),"prepared saved map settles")
	for patch:Patch in patches:
		check(patch.detail_disk_hits==1 and patch.detail_generations==0,"Play uses saved grass/flower roots without scatter")
	var legacy:Patch=patches[3]
	for look in [1,2]:
		legacy.set_world_look(look)
		check(await settle(map,patches),"legacy look settles")
		check(legacy.detail_generations==0 and legacy.detail_disk_hits==look+1,"legacy parameters use prepared data in every look")
	var flowers:Patch=patches[2]
	var flower_key:=flowers.prepared_placement_key
	flowers.cover_pattern=flowers.cover_pattern.duplicate(true)
	flowers.cover_pattern.flower_shape=1;flowers.cover_pattern.emit_changed()
	check(await settle(map,patches) and flowers.prepared_placement_key!=flower_key and (flowers.detail_generations>0 or flowers.detail_disk_hits>1),"flower shape invalidates in-memory and disk placement keys")
	flowers.cover_pattern.flower_shape=0;flowers.cover_pattern.emit_changed()
	check(await settle(map,patches) and flowers.prepared_placement_key==flower_key,"undo flower shape restores prepared roots")
	scene.queue_free();await process_frame

func run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	save_fixture(24,false,-100)
	var source:=directory.path_join("map.tscn")
	var source_sha:=FileAccess.get_sha256(source)
	coordinator=SavedPreparation.new();root.add_child(coordinator)
	coordinator.finished.connect(func(_source:String,report:Dictionary):completed.append(report))
	coordinator.request(source);coordinator.request(source)
	check(coordinator._pending.size()==1,"save bursts coalesce")
	var first:=await wait_finished()
	check(first.get("error", "Missing report")=="","worker publishes validated success")
	if not first.get("error", "Missing report").is_empty(): printerr(first);coordinator.free();quit(1);return
	check(first.patches==4,"painted grass/flower and legacy parameters prepared")
	check(FileAccess.get_sha256(source)==source_sha,"baker leaves authored scene byte-identical")
	var initial:=Bundle.inspect(Bundle.map_root(source))
	check(initial.error=="","per-map bundle validates")
	await check_development_play()
	save_fixture(40,false,-100);coordinator.request(source)
	var deadline:=Time.get_ticks_msec()+10000
	while coordinator._pid<0 and Time.get_ticks_msec()<deadline:await process_frame
	check(coordinator._pid>0,"worker started asynchronously")
	# Another native save while the first worker runs must not lose the new edit.
	save_fixture(24,true,-100);coordinator.request(source)
	var second:=await wait_finished()
	check(second.get("error", "Missing report")=="","latest save eventually prepared")
	var latest:=Bundle.inspect(Bundle.map_root(source))
	check(latest.error=="" and latest.manifest.source_sha256==FileAccess.get_sha256(source),"manifest belongs to latest saved scene")
	var a:="Props/Grass0";var b:="Props/Grass1";var c:="Props/Grass2"
	check(latest.manifest.patches[a]!=initial.manifest.patches[a] and latest.manifest.patches[b]==initial.manifest.patches[b] and latest.manifest.patches[c]==initial.manifest.patches[c],"only edited patch keys change across overlapping saves")
	await check_development_play()
	coordinator.request(source)
	var repeat:=await wait_finished()
	check(repeat.get("runtime_generations",-1)==0 and repeat.get("reused",-1)==6,"unchanged save reuses all prepared placements")
	var broken_file:=str(latest.files[0].source)
	var broken:=FileAccess.open(broken_file,FileAccess.WRITE);broken.store_string("damaged derived record");broken.close()
	check(Bundle.inspect(Bundle.map_root(source)).error!="","damaged record is rejected")
	coordinator.request(source)
	var repaired:=await wait_finished()
	check(repaired.get("error","Missing report")=="" and Bundle.inspect(Bundle.map_root(source)).error=="","owned damaged record is repaired by ordinary preparation")
	var inherited:=directory.path_join("inherited.tscn")
	var inherited_file:=FileAccess.open(inherited,FileAccess.WRITE)
	inherited_file.store_string('[gd_scene load_steps=2 format=3]\n[ext_resource type="PackedScene" path="'+source+'" id="1"]\n[node name="Variant" instance=ExtResource("1")]\nposition=Vector3(256,0,-128)\n');inherited_file.close()
	coordinator.request(inherited)
	var inherited_report:=await wait_finished()
	check(inherited_report.get("error","Missing report")=="" and inherited_report.get("patches",0)==4,"inherited transformed map enters the same queue")
	await check_development_play(inherited)
	var composition:=directory.path_join("composition.tscn")
	var composition_file:=FileAccess.open(composition,FileAccess.WRITE)
	composition_file.store_string('[gd_scene load_steps=2 format=3]\n[ext_resource type="PackedScene" path="'+inherited+'" id="1"]\n[node name="Composition" type="Node3D"]\nposition=Vector3(-128,0,64)\n[node name="Level" parent="." instance=ExtResource("1")]\n');composition_file.close()
	coordinator.request(composition)
	var composition_report:=await wait_finished()
	check(composition_report.get("error","Missing report")=="" and composition_report.get("patches",0)==4,"composed map uses its saved world frame")
	await check_development_play(composition)
	var binary:=directory.path_join("map.scn")
	var binary_scene:=ResourceLoader.load(source,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	check(ResourceSaver.save(binary_scene,binary)==OK,"native binary scene saved")
	coordinator.request(binary)
	var binary_report:=await wait_finished()
	check(binary_report.get("error","Missing report")=="" and binary_report.get("patches",0)==4,"native binary map uses the same preparation path")
	await check_development_play(binary)
	# Removing the plugin cancels its own worker without touching old packages.
	coordinator.request(source)
	deadline=Time.get_ticks_msec()+10000
	while coordinator._pid<0 and Time.get_ticks_msec()<deadline:await process_frame
	var owned_pid:int=coordinator._pid
	coordinator.free()
	await process_frame
	check(owned_pid>0 and not OS.is_process_running(owned_pid),"closing coordinator stops only its owned worker")
	check(Bundle.inspect(Bundle.map_root(source)).error=="","interrupted build retains last valid package")
	if failures.is_empty():print("SAVED_MAP_PREPARATION PASS async/coalesce/latest-save/grass/flowers/legacy-three-looks/inherited/composed/binary/no-local-cache/incremental/repair/cancel")
	quit(0 if failures.is_empty() else 1)
