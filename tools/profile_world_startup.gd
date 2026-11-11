extends SceneTree
## Existing startup probe on an authored scene, in a marked physical QA copy.
const Fixture=preload("res://tools/fixtures/ember_exploration_test_fixture.gd")
const Probe=preload("res://scripts/ember_startup_diagnostics.gd")
var frame_trace:Array=[]
var trace_enabled:=false
var render_budget_ms:=0.0
var render_gate_passed:=true
var trace_phase:=""
func trace_frame(label:String)->void:
	if not trace_enabled or not Probe.active:return
	if not Probe.stages.is_empty():trace_phase=str(Probe.stages[-1].get("label",trace_phase))
	frame_trace.append({"signal":label,"at_us":Time.get_ticks_usec(),"phase":trace_phase,"draw_pipelines":int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))})
func _initialize()->void:
	trace_enabled="frame-trace" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("render-budget-ms="):
			render_budget_ms=maxf(0.0,arg.trim_prefix("render-budget-ms=").to_float());trace_enabled=true
	if trace_enabled:
		process_frame.connect(trace_frame.bind("process"))
		physics_frame.connect(trace_frame.bind("physics"))
		RenderingServer.frame_pre_draw.connect(trace_frame.bind("pre_draw"))
		RenderingServer.frame_post_draw.connect(trace_frame.bind("post_draw"))
	run.call_deferred()
func run()->void:
	if not FileAccess.file_exists("res://.city-engine-review"):quit(2);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("inspect="):
			var target:=arg.trim_prefix("inspect=")
			print("STARTUP_DEPENDENCIES ",JSON.stringify({"path":target,"dependencies":ResourceLoader.get_dependencies(target)}))
			quit();return
	if not Probe.enabled() or DisplayServer.get_name()=="headless":quit(2);return
	var path:="res://scenes/landscape_compact.tscn"
	var output:="user://ember-tests/startup-phases-%d"%OS.get_process_id()
	var repeats:=1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("scene="):path=arg.trim_prefix("scene=")
		elif arg.begins_with("output="):output=arg.trim_prefix("output=")
		elif arg.begins_with("repeat="):repeats=clampi(arg.trim_prefix("repeat=").to_int(),1,3)
	DirAccess.make_dir_recursive_absolute(output)
	var isolated:=Fixture.prepare(self,output.path_join("state"))
	if isolated.error!=OK:quit(2);return
	var held_dependencies:Array[Resource]=[]
	for run_index in repeats:
		frame_trace.clear();trace_phase=""
		var begin:=Time.get_ticks_usec()
		var resources:Array=[]
		if "dependencies" in OS.get_cmdline_user_args() and run_index==0:
			for entry:String in ResourceLoader.get_dependencies(path):
				var resource_path:String=entry.split("::")[-1]
				var resource_begin:=Time.get_ticks_usec()
				var resource:Resource=load(resource_path);held_dependencies.append(resource)
				var row:Dictionary={"path":resource_path,"ms":(Time.get_ticks_usec()-resource_begin)/1000.0,"type":resource.get_class() if resource!=null else "missing"}
				resources.append(row);print("STARTUP_RESOURCE ",JSON.stringify(row))
		var packed:PackedScene=load(path)
		var loaded:=Time.get_ticks_usec()
		var scene:Node=packed.instantiate();scene.sandbox_storage_root=output.path_join("state")
		var instantiated:=Time.get_ticks_usec()
		root.add_child(scene);current_scene=scene
		var attached:=Time.get_ticks_usec()
		var deadline:=Time.get_ticks_msec()+240000
		while not scene._startup_complete and Time.get_ticks_msec()<deadline:await process_frame
		var ready_us:=Time.get_ticks_usec()
		var objects_at_ready: Dictionary = scene.get_node("Map").object_detail_profile()
		var timings:Dictionary={"scene":path,"run":run_index+1,"load_ms":(loaded-begin)/1000.0,"instantiate_ms":(instantiated-loaded)/1000.0,"attach_ready_ms":(attached-instantiated)/1000.0,"after_attach_ms":(ready_us-attached)/1000.0,"usable_ms":(ready_us-begin)/1000.0,"passed":scene._startup_complete,"engine":Engine.get_version_info(),"resources":resources,"viewport":str(root.size),"max_fps":Engine.max_fps}
		FileAccess.open(output.path_join("result-%d.json"%(run_index+1)),FileAccess.WRITE).store_string(JSON.stringify(timings,"\t"))
		print("STARTUP_PHASES ",JSON.stringify(timings))
		print("STARTUP_OBJECT_READY ",JSON.stringify(objects_at_ready))
		if not scene._startup_complete:scene.get_node("StartupDiagnostics").finish("startup_timeout",1);return
		# Complete frame window after reveal; don't lose the last synchronous span
		# by freeing the scene as soon as its ready flag changes.
		var draw_begin:=Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		Probe.span("first_revealed_draw",draw_begin)
		await create_timer(3.0).timeout
		if "object-contract" in OS.get_cmdline_user_args():
			var contract := object_contract(scene.get_node("Map"))
			FileAccess.open(output.path_join("objects-%d.json"%(run_index+1)),FileAccess.WRITE).store_string(JSON.stringify(contract,"\t"))
			print("STARTUP_OBJECT_CONTRACT ",JSON.stringify(contract))
		if trace_enabled:
			FileAccess.open(output.path_join("frame-trace-%d.json"%(run_index+1)),FileAccess.WRITE).store_string(JSON.stringify(frame_trace,"\t"))
			var worst_render_us:=0
			var pre_us:=0
			for entry:Dictionary in frame_trace:
				if entry.signal=="pre_draw":pre_us=int(entry.at_us)
				elif entry.signal=="post_draw" and pre_us>0:worst_render_us=maxi(worst_render_us,int(entry.at_us)-pre_us)
			var passed:=render_budget_ms<=0.0 or worst_render_us/1000.0<render_budget_ms
			render_gate_passed=render_gate_passed and passed
			var gate:={"max_render_ms":worst_render_us/1000.0,"budget_ms":render_budget_ms,"enforced":render_budget_ms>0.0,"passed":passed,"trace":output,"taa":root.use_taa,"msaa":root.msaa_3d}
			FileAccess.open(output.path_join("render-gate-%d.json"%(run_index+1)),FileAccess.WRITE).store_string(JSON.stringify(gate,"\t"))
			print("FIRST_DRAW_GATE ",JSON.stringify(gate))
		scene.get_node("StartupDiagnostics").finish("complete",0,false)
		scene.free()
		for frame in 8:await process_frame
		await physics_frame
	quit(0 if render_gate_passed else 1)

func object_contract(map: Node) -> Array:
	var result := []
	for reference: WeakRef in map._object_details.values():
		var prop := reference.get_ref() as EmberVoxelProp
		if not is_instance_valid(prop): continue
		var visual := prop.get_node("Mesh") as MeshInstance3D
		var channels := []
		for surface in visual.mesh.get_surface_count(): channels.append(var_to_bytes(visual.mesh.surface_get_arrays(surface)).hex_encode().sha256_text())
		var faces: Texture2D = visual.mesh.get_meta("solid_layer_faces") if visual.mesh.has_meta("solid_layer_faces") else null
		var collider := prop.authoring_collision_shape()
		result.append({"path":str(map.get_path_to(prop)),"model":prop.model_id,"resident":prop._distance_resident,
			"ready":prop._distance_ready,"channels":channels,"faces":faces.get_image().get_data().hex_encode().sha256_text() if faces!=null else "",
			"collider":var_to_bytes(collider.get_faces()).hex_encode().sha256_text() if collider is ConcavePolygonShape3D else ""})
	result.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.path<b.path)
	return result
