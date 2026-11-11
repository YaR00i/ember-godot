extends SceneTree
## Native integration on existing authored maps, disposable project/storage only.
const Fixture=preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
var failures:Array=[]
var results:Array=[]
var output=""
func _initialize()->void:run.call_deferred()
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review") or DisplayServer.get_name()=="headless":quit(2);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("output="):output=arg.trim_prefix("output=")
	if output.is_empty():output="user://ember-tests/diagnostic-maps"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.size=Vector2i(2560,1440);root.scaling_3d_scale=1.;Engine.max_fps=0;OS.low_processor_usage_mode=false
	DisplayServer.window_set_size(root.size);DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for path in ["res://scenes/landscape_compact.tscn","res://scenes/mira_palace_test.tscn"]:
		var id=path.get_file().get_basename();var storage="user://ember-tests/diagnostic-map-"+id+str(OS.get_process_id())
		var before=FileAccess.get_sha256(path)
		var isolated=Fixture.prepare(self,storage)
		if isolated.error!=OK:failures.append(id+" storage");continue
		var scene=load(path).instantiate();scene.sandbox_storage_root=storage
		root.add_child(scene);current_scene=scene
		var deadline=Time.get_ticks_msec()+300000
		while not scene._startup_complete and Time.get_ticks_msec()<deadline:await process_frame
		if not scene._startup_complete:failures.append(id+" startup");scene.queue_free();await process_frame;continue
		var overlay=scene.get_node("CanvasLayer/LightingBenchmark")
		var rig=scene._player.camera_rig;rig.fov=70.;rig.follow_distance=340.
		for i in 60:await process_frame
		overlay.set_geometry_view(3);overlay.visible=true
		var view=overlay._diagnostic_view
		deadline=Time.get_ticks_msec()+150000
		var progress:Dictionary={};var poll=0
		while Time.get_ticks_msec()<deadline:
			await process_frame
			if Time.get_ticks_msec()<poll:continue
			poll=Time.get_ticks_msec()+1000;progress=view.progress()
			print("DIAGNOSTIC_MAP_PROGRESS ",id," ",JSON.stringify(progress))
			if progress.scan_remaining==0 and not progress.worker and progress.pending==0:break
		for i in 5:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(id+"-lod.png"))
		var characters=[]
		for sample in view._presenter_samples.values():characters.append(sample)
		var row={"map":path,"progress":progress,"characters":characters,"log":ProjectSettings.globalize_path(view.log_path)}
		overlay.set_geometry_view(4)
		# A real camera/focus move creates current preparation demand.
		var previous=rig.target
		var target=Node3D.new();scene.add_child(target);target.global_position=previous.global_position+Vector3(96,0,0)
		rig.target=target
		row.queue_rows=[]
		for i in 45:
			await process_frame
			view._queue_snapshot()
			if view._last_rows.size()>row.queue_rows.size():row.queue_rows=view._last_rows.duplicate(true)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(id+"-queues.png"))
		rig.target=previous;target.queue_free();overlay.set_geometry_view(0)
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(id+"-restored.png"))
		row.source_unchanged=FileAccess.get_sha256(path)==before
		if not row.source_unchanged:failures.append(id+" source changed")
		if progress.get("ready",0)==0:failures.append(id+" no real geometry coloured")
		if progress.get("pending",0)>0:failures.append(id+" diagnostic preparation incomplete")
		results.append(row)
		scene.queue_free();await process_frame;await physics_frame
	var result={"pass":failures.is_empty(),"errors":failures,"maps":results}
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result))
	print("DIAGNOSTIC_MAPS ",JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
