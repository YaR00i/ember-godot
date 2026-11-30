extends SceneTree
## Native 1440p Landscape comparison. All extra snow is disposable RAM data.
## Eight contact streams stress the stamp path; they are NOT eight animated actors.
const Patch := preload("res://scripts/ember_grass_patch.gd")
const Surface := preload("res://scripts/ember_surface_cover.gd")
const Detail := preload("res://scripts/ember_detail_scatter.gd")
var failures := 0

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if DisplayServer.get_name()=="headless": quit(2);return
	EmberMapTransition.enable_test_mode(root.get_node("EmberExploreProgress"))
	var started:=Time.get_ticks_usec()
	var scene:Node3D=(load("res://scenes/landscape_compact.tscn") as PackedScene).instantiate()
	root.add_child(scene);current_scene=scene
	var camera:=Camera3D.new();scene.add_child(camera);camera.make_current()
	camera.look_at_from_position(Vector3(208,100,300),Vector3(160,8,176))
	var deadline:=Time.get_ticks_msec()+120000
	while not scene.is_world_preparation_complete() and Time.get_ticks_msec()<deadline:await process_frame
	if not scene.is_world_preparation_complete():push_error("Landscape preparation timed out");quit(2);return
	print("SNOW_STRESS world_start_ms=",(Time.get_ticks_usec()-started)/1000.0)
	for layer in scene.find_children("*","CanvasLayer",true,false):layer.hide()
	camera.make_current();DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	print("SNOW_STRESS resolution=",root.size," gpu=",RenderingServer.get_video_adapter_name())
	for fov in [40,70]:
		camera.fov=fov
		await measure("baseline_wide_fov%d"%fov,{},0)
	var map:=scene.get_node("Map") as EmberMapLoader
	var props:=map.get_node("Props")
	var masks:Dictionary={}
	for y in Detail.CELLS:
		for x in Detail.CELLS:masks[Vector2i(x,y)]=200
	var patches:Array[Node3D]=[]
	started=Time.get_ticks_usec()
	for z in 6:
		for x in 6:
			var address:=Vector2i(x,z)
			var patch:=get_first_node_in_group(Detail.ground_cover_group(map.get_instance_id(),Surface.SNOW,address)) as Node3D
			if patch==null:
				patch=Patch.new();patch.detail_kind=Surface.SNOW;patch.painted_only=true
				patch.position=Vector3(x*64,0,z*64);patch.density_cells=masks;props.add_child(patch)
			else:patch.density_cells=masks
			patches.append(patch)
	deadline=Time.get_ticks_msec()+30000
	var preparation_wall:Array[float]=[]
	while Time.get_ticks_msec()<deadline:
		# Wet cells can legitimately yield no film; distant patches prepare only
		# on approach. Neither must hold the readiness barrier indefinitely.
		if patches.all(func(p:Node3D):return not p._rebuilding and (not p._dirty or p.global_position.distance_to(camera.global_position)>320)):break
		var begin:=Time.get_ticks_usec();await process_frame;preparation_wall.append((Time.get_ticks_usec()-begin)/1000.0)
	print("SNOW_STRESS snow_prepare_ms=",(Time.get_ticks_usec()-started)/1000.0," frame_ms=",quantiles(preparation_wall))
	var runtime:=map.get_node("SnowRuntime");runtime.automatic_contacts=false
	print("SNOW_STRESS generated=",runtime._records.size()," requested=",patches.size())
	if runtime._records.size()<12:push_error("Too few real snow fields for the load");quit(2);return
	for patch in patches:
		var point:Vector3=patch.global_position+Vector3(32,0,32)
		var hit:Dictionary=map._visual_surface_projection.floor_surface_sample(point)
		if hit.get("solid",false):runtime.apply_contact(hit.position,Vector3.FORWARD)
	deadline=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline and runtime._records.values().any(func(r:Dictionary):return r.building):await process_frame
	for near in [false,true]:
		camera.look_at_from_position(Vector3(178,40,212) if near else Vector3(208,100,300),Vector3(160,5,176))
		for fov in [40,70]:
			camera.fov=fov
			await measure("snow_%s_fov%d"%["near" if near else "wide",fov],runtime,8)
	var allocated:int=runtime.gpu_allocations
	for frame in 60:await process_frame
	if runtime.gpu_allocations!=allocated:failures+=1;push_error("Stationary cache reallocates")
	var before:Dictionary=runtime.stats();runtime.release_render_cache()
	print("SNOW_STRESS release=",runtime.stats())
	runtime._residency()
	for frame in 60:await process_frame
	print("SNOW_STRESS return=",runtime.stats()," before=",before)
	if runtime.stats().gpu_patches>32:failures+=1
	DirAccess.make_dir_recursive_absolute("user://snow_stress")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://snow_stress/landscape_dense.png")
	print("SNOW_STRESS failures=",failures)
	quit(1 if failures else 0)

func measure(label:String,runtime:Variant,streams:int) -> void:
	for frame in 90:await process_frame
	var wall:Array[float]=[];var gpu:Array[float]=[];var render_cpu:Array[float]=[]
	var stamp_cpu:Array[float]=[]
	for frame in 210:
		var begin:=Time.get_ticks_usec()
		if streams>0 and frame%6==0:
			var stamp_started:=Time.get_ticks_usec()
			for i in streams:
				var position:=Vector3(112+i*12,0,144+sin(frame*0.025+i)*22)
				var hit:Dictionary=runtime.map._visual_surface_projection.floor_surface_sample(position)
				if hit.get("solid",false):runtime.apply_contact(hit.position,Vector3.FORWARD,i%2)
			stamp_cpu.append((Time.get_ticks_usec()-stamp_started)/1000.0)
		await process_frame
		wall.append((Time.get_ticks_usec()-begin)/1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
	print("SNOW_STRESS ",label," wall=",quantiles(wall)," GPU=",quantiles(gpu)," renderCPU=",quantiles(render_cpu)," stampCPU=",quantiles(stamp_cpu)," memory=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," stats=",runtime.stats() if streams else {})

func quantiles(values:Array[float])->Vector3:
	if values.is_empty():return Vector3.ZERO
	values.sort();return Vector3(values[int((values.size()-1)*0.95)],values[int((values.size()-1)*0.99)],values[-1])
