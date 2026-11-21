@tool
extends Node
## Shared session observer. Renderer-only overrides leave Node/Resource owners
## intact, including their authored-replacement checks and asynchronous publication.
const Colours=preload("res://scripts/ember_diagnostic_lod_mesh.gd")
const Terrain3DAdapter=preload("res://scripts/ember_terrain3d_diagnostic_adapter.gd")
const Events=preload("res://scripts/ember_world_diagnostic_events.gd")
const DiagnosticShader=preload("res://shaders/ember_diagnostic_lod.gdshader")
const UNKNOWN=Color("7b8794")
const ERROR=Color("e5484d")
const PRIORITY=[Color.WHITE,Color("51c9ed"),Color("487bd1"),Color("7b8794")]
var mode:=3: # 3 native colours, 4 load/queues, 5 cost/errors
	set(value):
		if mode==value:return
		var restore: bool = mode>=3 and value<3
		mode=value
		_left=0.0
		if restore:_restore_normal_presentation()
var world:Node
var map:Node
var records:Dictionary={}
var native_providers:Dictionary={}
var transitions:Dictionary={}
var errors:Dictionary={}
var cache:Dictionary={}
var diagnostic_bytes=0
var max_diagnostic_bytes=128*1024*1024
var required_wait_ms=1000
var far_triangle_budget=4096
var far_screen_height=80.
var _scan:Array=[]
var _ids:Array=[]
var _cursor=0
var _left=0.
var _task=-1
var _job
var _source:WeakRef
var _log:FileAccess
var log_path=""
var _write_queue:Array[String]=[]
var _box_visual:MeshInstance3D
var _boxes:ImmediateMesh
var _last_rows:Array=[]
var _selected:Dictionary={}
var _mesh_builds=0
var _unsupported=0
var _event_count=0
var _frame_cost_us=0
var _closing=false
var _started_us := 0
var _started_unix_ms := 0
var _sequence := 0
var _trace_sources: Dictionary = {}
var _materials:Dictionary={}
var _camera:Camera3D
var _frustum:Array[Plane]=[]
var _queue_states:Dictionary={}
var _presenter_samples:Dictionary={}
var camera_override:Camera3D
var viewport_override:Viewport
var _environment:Environment
var _environment_camera:WeakRef

func _target_viewport()->Viewport:return viewport_override if is_instance_valid(viewport_override) else get_viewport()

func start(subject:Node,log_override:String="")->void:
	map=subject;world=subject.get_parent() if subject!=null else get_tree().current_scene
	_environment=Environment.new();_environment.background_mode=Environment.BG_COLOR
	_environment.background_color=Color("18212b");_environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	_scan=[world];Events.subscribe(self)
	get_tree().node_added.connect(_node_added)
	log_path=log_override if not log_override.is_empty() else "user://ember-diagnostics/world-%d-%d-%d.jsonl"%[Time.get_unix_time_from_system(),OS.get_process_id(),Time.get_ticks_msec()]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(log_path.get_base_dir()))
	_log=FileAccess.open(log_path,FileAccess.WRITE)
	_started_us = Time.get_ticks_usec()
	_started_unix_ms = int(Time.get_unix_time_from_system() * 1000.0)
	_queue_log({"event":"session","schema":2,"geometry":"native-index-colours","map":(str(map.get_path()) as Variant) if is_instance_valid(map) else null,"scene":(world.scene_file_path as Variant) if is_instance_valid(world) else null,"required_wait_ms":required_wait_ms,"far_triangle_budget":far_triangle_budget,"far_screen_height":far_screen_height,"palette":Colours.PALETTE.map(func(c):return c.to_html(false)),"engine":Engine.get_version_info()})
	_boxes=ImmediateMesh.new();_box_visual=MeshInstance3D.new();_box_visual.mesh=_boxes
	_box_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.vertex_color_use_as_albedo=true;material.no_depth_test=true
	_box_visual.material_override=material;add_child(_box_visual)

func _native_provider(node:Node)->void:
	if native_providers.has(node.get_instance_id()) or not Terrain3DAdapter.supports(node):return
	var adapter=Terrain3DAdapter.new();adapter.start(node);native_providers[node.get_instance_id()]=adapter

func _node_added(node:Node)->void:
	if is_instance_valid(world) and world.is_ancestor_of(node):_native_provider(node)
	if node is GeometryInstance3D and is_instance_valid(world) and world.is_ancestor_of(node) and not is_ancestor_of(node):_track(node)

func _track(node:GeometryInstance3D)->void:
	var id=node.get_instance_id()
	if records.has(id):return
	if not node is MeshInstance3D and not node is MultiMeshInstance3D:return
	records[id]={"node":weakref(node),"source":null,"derived":null,"material":null,"applied":false,"status":"unobserved","diagnostic":true}
	var ancestor:Node=node
	while is_instance_valid(ancestor) and ancestor!=world:
		if ancestor.has_method("presentation_diagnostic_state"):
			records[id].provider=weakref(ancestor);break
		ancestor=ancestor.get_parent()
	_ids.append(id)

func _scan_step()->void:
	var until=Time.get_ticks_usec()+1000
	while not _scan.is_empty() and Time.get_ticks_usec()<until:
		var node=_scan.pop_back()
		if not is_instance_valid(node) or node==self:continue
		_native_provider(node)
		if node is GeometryInstance3D:_track(node)
		_scan.append_array(node.get_children(true))

func _process(dt:float)->void:
	var began=Time.get_ticks_usec()
	_camera=camera_override if is_instance_valid(camera_override) else _target_viewport().get_camera_3d()
	_box_visual.visible = mode >= 3
	if mode < 3: _restore_camera()
	elif _camera!=null:
		if _environment_camera!=null and _environment_camera.get_ref()!=_camera:_restore_camera()
		_environment_camera=weakref(_camera)
		RenderingServer.camera_set_environment(_camera.get_camera_rid(),_environment.get_rid())
	_frustum.assign(_camera.get_frustum() if _camera!=null else [])
	_scan_step();_finish_job()
	var until=began+2500;var remaining=mini(512,_ids.size())
	while remaining>0 and Time.get_ticks_usec()<until:
		if _cursor>=_ids.size():_cursor=0
		var id=_ids[_cursor];_cursor+=1;remaining-=1
		if not records.has(id):continue
		var node=records[id].node.get_ref()
		if not is_instance_valid(node):
			records.erase(id);_ids.remove_at(_cursor-1);_cursor-=1;continue
		_trace_geometry(node, records[id])
		if mode >= 3: _update(node,records[id])
		elif records[id].applied: _restore(node, records[id])
	_left-=dt
	if _left<=0:
		_left=0.25
		for key in native_providers.keys():
			var adapter=native_providers[key]
			var value: Dictionary = adapter.observe() if mode < 3 else adapter.poll(mode,_target_viewport().mesh_lod_threshold>0.)
			if value.get("reason","")=="released":adapter.close();native_providers.erase(key);continue
			var stamp=JSON.stringify(value)
			if adapter.previous!=stamp:adapter.previous=stamp;_queue_log({"event":"backend-state","id":value.get("id", key),"state":value})
		if _camera != null:
			var camera_row := {"event":"view", "position":_vector(_camera.global_position), "forward":_vector(-_camera.global_basis.z),
				"fov":_camera.fov, "viewport":str(_target_viewport().size), "index_lod_threshold":_target_viewport().mesh_lod_threshold, "mode":mode}
			var projection = map.get("_visual_surface_projection") if is_instance_valid(map) else null
			if is_instance_valid(projection) and projection._detail_observer_valid:
				camera_row.stream_anchor = _vector(projection.detail_world_anchor())
			_queue_log(camera_row)
		_queue_snapshot();_validate_pending();_flush_log()
		if mode >= 3: _refresh_boxes();_pick()
	_frame_cost_us=Time.get_ticks_usec()-began

func _visible(node:GeometryInstance3D)->bool:
	if not node.is_inside_tree() or not node.is_visible_in_tree():return false
	var camera=_camera
	if camera==null or (camera.cull_mask & node.layers)==0:return false
	var bounds=node.global_transform*node.get_aabb()
	for plane:Plane in _frustum:
		if plane.is_point_over(bounds.get_support(-plane.normal)):return false
	return true

func _mesh(node:GeometryInstance3D)->Mesh:
	if node is MeshInstance3D:return node.mesh
	return node.multimesh.mesh if node.multimesh!=null else null

func _trace_geometry(node: GeometryInstance3D, record: Dictionary) -> void:
	if not node.is_inside_tree():
		if record.has("trace_node"):
			_queue_log({"event":"geometry-state","id":record.trace_node,"candidate":false,
				"rendered_index_lod":null,"reason":"NODE_DETACHED","confidence":"scene-state"})
			record.erase("trace_node");record.erase("trace_state")
		return
	var source := _mesh(node)
	var key := source.get_instance_id() if source != null else 0
	var admitted := source != null and source.get_surface_count() > 0
	var candidate := admitted and _visible(node)
	var shown := node.is_visible_in_tree()
	var current := [key, candidate, shown, node.layers]
	if record.get("trace_state", []) == current: return
	record.trace_state = current
	if not candidate and not record.get("trace_reported", false): return
	record.trace_reported = true
	record.trace_node = str(node.get_path())
	var bounds := node.global_transform * node.get_aabb()
	var levels: Variant = null
	if admitted:
		if not _trace_sources.has(key):
			var count := 0
			if source is ArrayMesh:
				for surface: Dictionary in source.get("_surfaces"):
					count = maxi(count, surface.get("lods", []).size() / 2)
			_trace_sources[key] = count
		levels = _trace_sources[key]
	var reason := "IN_VIEW_BOUNDS" if candidate else "MESH_ABSENT" if not admitted else "OUTSIDE_VIEW_OR_MASK" if shown else "NODE_HIDDEN"
	_queue_log({"event":"geometry-state", "id":str(node.get_path()), "render_node":str(node.get_path()),
		"mesh_id":key, "resource":source.resource_path if admitted else "", "bounds":bounds,
		"candidate":candidate, "published_mesh":admitted, "available_index_lods":levels,
		"rendered_index_lod":null, "reason":reason, "confidence":"scene-state-no-occlusion-readback"})

func _unsupported_shader(node:GeometryInstance3D)->bool:
	var material=node.material_override
	if material is ShaderMaterial and material.shader!=null:
		var path=material.shader.resource_path
		# A Terrain3D/custom procedural GPU vertex path needs its own provider.
		# Never flatten it and pretend the resulting mesh is the original terrain.
		if path.to_lower().contains("terrain_3d") or path.to_lower().contains("terrain3d"):return true
	return false

func _update(node:GeometryInstance3D,record:Dictionary)->void:
	if not _visible(node):
		if record.applied:_restore(node,record)
		return
	var source=_mesh(node)
	if source==null or source.get_surface_count()==0:
		if record.applied:_restore(node,record)
		return
	var key=source.get_instance_id()
	if _unsupported_shader(node):record.status="unknown vertex provider";_unsupported+=1;return
	if not cache.has(key):
		_unknown(node,record,"preparing diagnostic")
		if _task>=0:return
		var job=Colours.snapshot(source)
		if not job.error.is_empty():cache[key]={"mesh":null,"reason":job.error,"levels":0};_unknown(node,record,job.error);return
		var levels=0
		for surface:Dictionary in job.surfaces:levels=maxi(levels,surface.levels.size()-1)
		var triangles=0
		for surface:Dictionary in job.surfaces:triangles+=surface.levels[0].indices.size()/3
		cache[key]={"mesh":null,"reason":"preparing diagnostic","levels":levels,"source":weakref(source),"triangles":triangles}
		var changed=_mesh_changed.bind(key)
		if not source.changed.is_connected(changed):source.changed.connect(changed)
		_job=job;_source=weakref(source)
		_task=WorkerThreadPool.add_task(job.run,false,"Diagnostic native LOD colours")
		return
	var prepared:Dictionary=cache[key]
	if prepared.mesh==null:_unknown(node,record,prepared.reason);return
	prepared.last_used_us=Time.get_ticks_usec();record.source_mesh_key=key
	var carrier:Resource=prepared.mesh
	if node is MultiMeshInstance3D:
		if record.source==null or record.source.get_ref()!=node.multimesh:
			var local_duplicate=node.multimesh.duplicate() as MultiMesh
			local_duplicate.mesh=prepared.mesh
			# Mesh vertex colours carry LOD; author instance colours are not a tier.
			if local_duplicate.use_colors:
				var count=local_duplicate.instance_count
				for i in count:local_duplicate.set_instance_color(i,Color.WHITE)
			record.source=weakref(node.multimesh);record.derived=local_duplicate
		carrier=record.derived
	else:record.source=weakref(source);record.derived=prepared.mesh
	var problem=_asset_problem(node,source,prepared)
	var colour=ERROR if not problem.is_empty() else _load_colour(node) if mode==4 else Color("94a3b8")
	var actual=node.material_override
	var faded=actual is ShaderMaterial and actual.get_shader_parameter("world_detail_fade_enabled")==true
	var material:ShaderMaterial
	if faded:
		if record.material==null or not record.get("private_material",false):record.material=ShaderMaterial.new();record.material.shader=DiagnosticShader
		record.private_material=true;material=record.material
	else:
		var material_key=str(mode)+":"+colour.to_html()
		if not _materials.has(material_key):
			var shared=ShaderMaterial.new();shared.shader=DiagnosticShader;_materials[material_key]=shared
		material=_materials[material_key];record.material=material;record.private_material=false
	for param in ["world_detail_fade_enabled","world_detail_anchor","world_detail_fade_range"]:
		if actual is ShaderMaterial:
			var value=actual.get_shader_parameter(param)
			if value!=null:_parameter(material,param,value)
	record.status=problem if not problem.is_empty() else "native GPU colours"
	record.bounds=node.global_transform*node.get_aabb();record.levels=prepared.levels
	record.base_triangles=prepared.triangles
	record.instances=(node.multimesh.visible_instance_count if node.multimesh.visible_instance_count>=0 else node.multimesh.instance_count) if node is MultiMeshInstance3D else 1
	if record.has("provider") and record.provider.get_ref()!=null:
		record.presenter=_presenter_state(record.provider.get_ref())
	if record.get("reported_source",-1)!=key:
		record.reported_source=key
		_queue_log({"event":"geometry","id":str(node.get_path()),"base_triangles":prepared.triangles,"available_index_lods":prepared.levels,"instances":record.instances,"rendered_index_lod":null,"confidence":"native-index-colour-encoding","reason":problem,"bounds":record.bounds})
	_parameter(material,"diagnostic_shape_shading",true)
	_parameter(material,"solid_colour",mode!=3)
	_parameter(material,"diagnostic_colour",colour)
	_zones(material)
	RenderingServer.instance_set_base(node.get_instance(),carrier.get_rid())
	RenderingServer.instance_geometry_set_material_override(node.get_instance(),material.get_rid())
	record.applied=true

func _unknown(node:GeometryInstance3D,record:Dictionary,reason:String)->void:
	var key="unknown"
	var actual=node.material_override
	var faded=actual is ShaderMaterial and actual.get_shader_parameter("world_detail_fade_enabled")==true
	var material:ShaderMaterial
	if faded:
		if record.material==null or not record.get("private_material",false):record.material=ShaderMaterial.new();record.material.shader=DiagnosticShader
		record.private_material=true;material=record.material
		for param in ["world_detail_fade_enabled","world_detail_anchor","world_detail_fade_range"]:_parameter(material,param,actual.get_shader_parameter(param))
	else:
		if not _materials.has(key):
			var shared=ShaderMaterial.new();shared.shader=DiagnosticShader;_materials[key]=shared
		material=_materials[key];record.material=material;record.private_material=false
	_parameter(material,"diagnostic_shape_shading",true);_parameter(material,"solid_colour",true);_parameter(material,"diagnostic_colour",UNKNOWN);_zones(material)
	RenderingServer.instance_geometry_set_material_override(node.get_instance(),material.get_rid())
	record.applied=true;record.status=reason

func _parameter(material:ShaderMaterial,key:String,value:Variant)->void:
	if material.get_shader_parameter(key)!=value:material.set_shader_parameter(key,value)

func _zones(material:ShaderMaterial)->void:
	var projection=map.get("_visual_surface_projection") if is_instance_valid(map) else null
	var enabled=mode==4 and is_instance_valid(projection)
	_parameter(material,"diagnostic_zones",enabled)
	if not enabled:return
	var policy=projection.detail_policy;var unit=policy.cells_per_m
	_parameter(material,"diagnostic_anchor",projection.detail_world_anchor())
	_parameter(material,"diagnostic_radii",Vector4(policy.ground_near_m,policy.detail_fade_end_m,policy.detail_prepare_m,policy.object_prepare_m)*unit)

func _asset_problem(node:GeometryInstance3D,source:Mesh,prepared:Dictionary)->String:
	if prepared.levels>0 or (source is ArrayMesh and source.get_blend_shape_count()>0):return ""
	var camera=_camera
	if camera==null:return ""
	var bounds=node.global_transform*node.get_aabb()
	var distance=camera.global_position.distance_to(bounds.get_center())
	var pixels=bounds.size.length()/maxf(distance,0.1)*_target_viewport().size.y/(2.*tan(deg_to_rad(camera.fov)*0.5))
	if pixels>far_screen_height:return ""
	var triangles=prepared.triangles
	return "MISSING_FAR_LOD" if triangles>far_triangle_budget else ""

func _finish_job()->void:
	if _task<0 or not WorkerThreadPool.is_task_completed(_task):return
	WorkerThreadPool.wait_for_task_completion(_task);_task=-1
	var source=_source.get_ref()
	if source!=null and cache.has(source.get_instance_id()):
		var entry:Dictionary=cache[source.get_instance_id()]
		_evict_unused(_job.bytes)
		if _job.bytes+diagnostic_bytes>max_diagnostic_bytes:_job.error="diagnostic memory limit"
		if _job.error.is_empty():
			entry.mesh=Colours.publish(_job);entry.bytes=_job.bytes;entry.last_used_us=Time.get_ticks_usec();diagnostic_bytes+=_job.bytes;_mesh_builds+=1
		entry.reason=_job.error if not _job.error.is_empty() else "ready"
	_job=null;_source=null

func _evict_unused(needed:int)->void:
	if diagnostic_bytes+needed<=max_diagnostic_bytes:return
	var used:Dictionary={}
	for record:Dictionary in records.values():
		if record.applied:used[record.get("source_mesh_key",-1)]=true
	for id in cache.keys():
		var entry:Dictionary=cache[id]
		if entry.get("mesh")!=null and not used.has(id) and Time.get_ticks_usec()-int(entry.get("last_used_us",0))>2000000:
			_mesh_changed(id)
			if diagnostic_bytes+needed<=max_diagnostic_bytes:return

func _mesh_changed(key:int)->void:
	if not cache.has(key):return
	var entry:Dictionary=cache[key]
	var source=entry.get("source").get_ref() if entry.get("source")!=null else null
	var changed=_mesh_changed.bind(key)
	if source!=null and source.changed.is_connected(changed):source.changed.disconnect(changed)
	diagnostic_bytes-=int(entry.get("bytes",0));cache.erase(key)
	for record:Dictionary in records.values():
		if record.get("source_mesh_key",-1)==key:
			var node=record.node.get_ref()
			if node!=null and record.applied:_restore(node,record)

func observe(host:Node,consumer:String,stage:String,data:Dictionary)->void:
	if _closing or not is_instance_valid(world) or not (host==world or world.is_ancestor_of(host)):return
	var id=_owner_id(host,str(data.get("local_id","")))
	var previous:Dictionary=transitions.get(id,{})
	var previous_stage: String = previous.get("stage","")
	var new_request: bool = stage=="queued" and (previous_stage in ["","published","released","cancelled"] or data.get("representation")!=previous.get("requested_representation"))
	var generation=int(data.get("generation",int(previous.get("generation",0))+int(new_request)))
	var row=data.duplicate();row.merge({"event":"owner-state","id":id,"consumer":consumer,"stage":stage,"generation":generation,"time_us":Time.get_ticks_usec(),"frame":Engine.get_process_frames(),"rendered_index_lod":null,"confidence":"owner-event"},true)
	for field in ["bounds","requested_representation","render_node","request_reason"]:
		if not row.has(field) and previous.has(field): row[field] = previous[field]
	if stage=="queued" or not row.has("request_reason"):
		row.request_reason = data.get("request_reason",data.get("reason","OWNER_STATE_OBSERVED"))
	if not row.has("reason"): row.reason = row.request_reason
	if not row.has("requested_representation") and stage=="queued": row.requested_representation=row.get("representation",null)
	if generation<int(previous.get("generation",0)):
		if stage=="published" and not data.get("retained_fallback",false):row.reason="STALE_PUBLISH";errors[id]=row
		else:row.event="retained-or-cancelled"
		_queue_log(row);return
	if previous.get("stage","")==stage and previous.get("generation",0)==generation and previous.get("reason","")==row.reason and previous.get("representation","")==row.get("representation",""):return
	if previous.get("generation",0)==generation and not previous.is_empty():row.request_us=previous.get("request_us",previous.time_us)
	else:row.request_us=row.time_us
	row.age_ms = (int(row.time_us) - int(row.request_us)) / 1000.0
	if stage in ["published","released","cancelled"]:errors.erase(id)
	transitions[id]=row;_event_count+=1;_queue_log(row)

func _validate_pending()->void:
	for id in transitions:
		var row:Dictionary=transitions[id]
		if row.get("required",false) and row.stage not in ["published","released","cancelled"] and (Time.get_ticks_usec()-int(row.request_us))/1000.>float(row.get("deadline_ms",required_wait_ms)):
			if not errors.has(id):
				var problem=row.duplicate();problem.event="deadline";problem.reason="DEADLINE_MISSED"
				problem.time_us=Time.get_ticks_usec();problem.frame=Engine.get_process_frames()
				problem.age_ms=(int(problem.time_us)-int(problem.request_us))/1000.0
				errors[id]=problem;_queue_log(problem)

func _load_colour(node:Node)->Color:
	var parent=node.get_parent()
	if parent!=null:
		var id=str(parent.get_path())+":"
		var row:Dictionary=transitions.get(id,{})
		if row.get("stage","") in ["queued","calculating","uploading"]:return PRIORITY[mini(2,int(row.get("priority",1)))]
	return PRIORITY[3]

func _presenter_state(provider:Node)->Dictionary:
	var state:Dictionary=provider.presentation_diagnostic_state()
	var id=provider.get_instance_id();var now=Time.get_ticks_usec()
	var previous:Dictionary=_presenter_samples.get(id,{"time_us":now,"count":int(state.get("pose_evaluations",0)),"hz":null})
	var elapsed=(now-int(previous.time_us))/1000000.
	if elapsed>=1.:
		previous={"time_us":now,"count":int(state.get("pose_evaluations",0)),"hz":(int(state.get("pose_evaluations",0))-int(previous.count))/elapsed}
		_queue_log({"event":"character-sample","id":str(provider.get_path()),"time_us":now,"actual_pose_hz":previous.hz,"state":state})
	_presenter_samples[id]=previous;state.actual_pose_hz=previous.hz
	return state

func _queue_snapshot()->void:
	_last_rows=[]
	if not is_instance_valid(map):return
	var projection=map.get("_visual_surface_projection")
	if not is_instance_valid(projection):return
	var rows:Array=[]
	for i in projection._pending.size():
		var key:Vector2i=projection._pending[i]
		var index=key.x+key.y*projection._pending_tile_columns
		var bounds=projection.global_transform*AABB(Vector3(key.x*64,projection.document.origin_y,key.y*64),Vector3(64,projection.document.height_limit,64))
		var stage="C" if projection._editor_surface_jobs.has(key) else "U" if projection._geometry_prepared.has(key) else "Q"
		var consumer := "water" if projection.uses_native_ground() else "ground"
		var row={"id":_owner_id(projection,"tile/"+str(key)+("/water" if consumer=="water" else "")),"consumer":consumer,"bounds":bounds,"priority":0 if projection._runtime_support.has(key) or projection._editor_hover_tiles.has(key) else 1,"rank":i,"stage":stage,"generation":projection._geometry_requests.get(key,0),"age_ms":maxf(0,(Time.get_ticks_usec()-projection._pending_since_us[index])/1000.),"required":not projection._tiles.has(key) and not projection._overviews.has(projection._overview_section(key))}
		row.reason="MISSING_REQUIRED" if row.required and row.age_ms>required_wait_ms else ""
		rows.append(row)
	var context=preload("res://scripts/ember_detail_preparation.gd").for_projection(projection)
	var covered_hosts:Dictionary={}
	for i in context._budget_waiters.size():
		var turn=context._budget_waiters[i];var host=turn.host.get_ref()
		if host==null:continue
		covered_hosts[host.get_instance_id()]=true
		var area:Rect2=host._world_area() if host.has_method("_world_area") else Rect2()
		rows.append({"id":_owner_id(host),"consumer":"cover","bounds":AABB(Vector3(area.position.x,projection.global_position.y,area.position.y),Vector3(area.size.x,16,area.size.y)),"priority":0 if turn.urgent else 1 if turn.band<6 else 2,"rank":i,"stage":"Q","reason":"WAITING_FRAME_BUDGET"})
	for job:Dictionary in context._terrain_jobs.values():
		var host=job.host.get_ref()
		if host==null or covered_hosts.has(host.get_instance_id()) or not host.has_method("_world_area"):continue
		var area:Rect2=host._world_area()
		rows.append({"id":_owner_id(host),"consumer":"cover","bounds":AABB(Vector3(area.position.x,projection.global_position.y,area.position.y),Vector3(area.size.x,16,area.size.y)),"priority":1,"rank":null,"stage":"C","reason":"TERRAIN_INPUT_WORKER"})
	if map is EmberMapLoader:
		for i in map._object_detail_order.size():
			var id:int=map._object_detail_order[i]
			if not map._object_details.has(id):continue
			var prop=map._object_details[id].get_ref()
			if prop==null:continue
			rows.append({"id":_owner_id(prop),"consumer":"static","bounds":prop.object_detail_bounds(),"priority":0 if map._object_detail_pending.get(id,false) else 2,"rank":i,"stage":"Q","reason":"WAITING_FRAME_BUDGET"})
	_last_rows=rows
	var present:Dictionary={}
	for row:Dictionary in rows:
		present[row.id]=true
		var request: Dictionary = transitions.get(row.id,{})
		row.generation = row.get("generation",request.get("generation",null))
		row.request_reason = request.get("request_reason",null)
		if request.has("request_us") and not row.has("age_ms"):
			row.age_ms = (Time.get_ticks_usec()-int(request.request_us))/1000.0
		var local_state=str(row.stage)+":"+str(row.priority)+":"+str(row.reason)+":"+str(row.generation)
		if _queue_states.get(row.id,{}).get("signature","")!=local_state:
			_queue_states[row.id]={"signature":local_state,"generation":row.generation};var event=row.duplicate();event.event="queue-state";event.time_us=Time.get_ticks_usec();_queue_log(event)
	for id in _queue_states.keys():
		if present.has(id): continue
		var previous_queue: Dictionary = _queue_states[id]
		_queue_states.erase(id)
		var latest: Dictionary = transitions.get(id,{})
		var correlated: bool = not latest.is_empty() and latest.generation==previous_queue.generation
		var outcome: String = latest.stage if correlated else "UNOBSERVED"
		_queue_log({"event":"left-queue","id":id,"generation":previous_queue.generation,"owner_stage":outcome,
			"published":((outcome == "published") as Variant) if correlated else null,"confidence":"queue-snapshot","reason":latest.get("reason") if correlated else "NO_MATCHING_OWNER_EVENT"})
	# Global counts are separate from per-object event records.
	var state={"event":"queue-counts","ground":projection._pending.size(),"cover":context._budget_waiters.size(),"workers":context._terrain_jobs.size()}
	if get_meta("queue_counts",{})!=state:set_meta("queue_counts",state);_queue_log(state)

func _refresh_boxes()->void:
	_boxes.clear_surfaces()
	var boxes:Array=[]
	if mode==4:boxes.append_array(_last_rows)
	for record:Dictionary in records.values():
		if record.get("status","")=="MISSING_FAR_LOD":boxes.append({"bounds":record.bounds,"reason":record.status,"priority":0})
	for row:Dictionary in errors.values():
		if row.get("bounds") is AABB:boxes.append(row)
	if boxes.is_empty():return
	_boxes.surface_begin(Mesh.PRIMITIVE_LINES)
	var count=0
	for row:Dictionary in boxes:
		if count>=1500:break
		var bounds:AABB=row.bounds
		var colour:Color=ERROR if not str(row.get("reason","")).is_empty() else PRIORITY[clampi(int(row.get("priority",3)),0,3)]
		_boxes.surface_set_color(colour.srgb_to_linear())
		for edge in [[0,1],[0,2],[0,4],[1,3],[1,5],[2,3],[2,6],[3,7],[4,5],[4,6],[5,7],[6,7]]:
			_boxes.surface_add_vertex(bounds.get_endpoint(edge[0]));_boxes.surface_add_vertex(bounds.get_endpoint(edge[1]))
		count+=1
	_boxes.surface_end()

func _pick()->void:
	_selected={};var camera=_camera
	if camera==null:return
	var origin=camera.project_ray_origin(_target_viewport().get_mouse_position())
	var end=origin+camera.project_ray_normal(_target_viewport().get_mouse_position())*camera.far
	var nearest=INF
	for record:Dictionary in records.values():
		var node=record.node.get_ref()
		if node==null or not node.is_visible_in_tree() or not record.applied or not record.has("bounds"):continue
		var point=record.bounds.intersects_segment(origin,end)
		if point==null:continue
		var distance=origin.distance_squared_to(point)
		if distance<nearest:nearest=distance;_selected={"path":str(node.get_path()),"levels":record.get("levels",0),"status":record.get("status","?"),"rendered_index_lod":null,"character":record.get("presenter",{}),"base_triangles":record.get("base_triangles",0),"instances":record.get("instances",1)}
	if mode==4:
		for row:Dictionary in _last_rows:
			var point=row.bounds.intersects_segment(origin,end)
			if point!=null and origin.distance_squared_to(point)<nearest:
				nearest=origin.distance_squared_to(point);_selected={"path":row.id,"queue":row,"levels":0,"status":row.get("reason",""),"character":{}}

func _owner_id(host: Node, local_id := "") -> String:
	return str(host.get_path()) + ":" + local_id

func _vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func _queue_log(row:Dictionary)->void:
	if _log == null: return
	var copy=row.duplicate()
	if not copy.has("time_us"):copy.time_us=Time.get_ticks_usec()
	if not copy.has("frame"):copy.frame=Engine.get_process_frames()
	_sequence += 1
	copy.sequence = _sequence
	copy.elapsed_ms = (int(copy.time_us)-_started_us)/1000.0
	copy.unix_ms = _started_unix_ms+copy.elapsed_ms
	if copy.get("bounds") is AABB:
		var bounds: AABB = copy.bounds
		copy.bounds = {"position":_vector(bounds.position), "size":_vector(bounds.size)}
		var camera := camera_override if is_instance_valid(camera_override) else _target_viewport().get_camera_3d()
		if is_instance_valid(camera):
			var unit: float = map._physics_activity_unit() if map is EmberMapLoader else 1.0
			var eye := camera.global_position
			copy.camera_distance_m = eye.distance_to(bounds.get_center())/unit
			copy.camera_nearest_m = eye.distance_to(eye.clamp(bounds.position,bounds.end))/unit
		var projection = map.get("_visual_surface_projection") if is_instance_valid(map) else null
		if is_instance_valid(projection) and projection._detail_observer_valid:
			var area := Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))
			copy.stream_distance_m = projection.detail_policy.distance_m(projection._local_detail_area(area))
	_write_queue.append(JSON.stringify(copy))

func _flush_log()->void:
	if _log==null:return
	for line in _write_queue:_log.store_line(line)
	_write_queue.clear();_log.flush()

func _restore(node:GeometryInstance3D,record:Dictionary)->void:
	var source:Resource=node.mesh if node is MeshInstance3D else node.multimesh
	if source!=null:RenderingServer.instance_set_base(node.get_instance(),source.get_rid())
	var material=node.material_override
	RenderingServer.instance_geometry_set_material_override(node.get_instance(),material.get_rid() if material!=null else RID())
	record.applied=false;record.source=null;record.derived=null;record.material=null;record.status="not rendered"

func _restore_normal_presentation() -> void:
	_restore_camera()
	for adapter in native_providers.values(): adapter.observe()
	for record: Dictionary in records.values():
		var node=record.node.get_ref()
		if is_instance_valid(node) and record.applied: _restore(node,record)
	if is_instance_valid(_box_visual):_box_visual.hide()

func _restore_camera()->void:
	var camera=_environment_camera.get_ref() if _environment_camera!=null else null
	if camera!=null:RenderingServer.camera_set_environment(camera.get_camera_rid(),camera.environment.get_rid() if camera.environment!=null else RID())
	_environment_camera=null

func summary()->String:
	var unresolved=0
	for record:Dictionary in records.values():
		if record.get("status","") not in ["native GPU colours","MISSING_FAR_LOD","not rendered","unobserved"]:unresolved+=1
	var backend=""
	for adapter in native_providers.values():backend+=" В· Terrain3D: СЂРµРіРёРѕРЅС‹ %s / С‚СЂР°РІР° %s"%[str(adapter.state.get("ready_regions","?")),str(adapter.state.get("foliage_instances","?"))]+" В· С†РІРµС‚ clipmap/asset LOD; РІРЅСѓС‚СЂРµРЅРЅРёР№ indexLOD С‚СЂР°РІС‹ РЅ/Рґ"
	var pick="РќР°РІРµРґРё РєСѓСЂСЃРѕСЂ РЅР° РѕР±СЉРµРєС‚: ID Рё РїРѕРґС‚РІРµСЂР¶РґС‘РЅРЅС‹Рµ РґР°РЅРЅС‹Рµ"
	if not _selected.is_empty():
		pick="РџРѕРґ РєСѓСЂСЃРѕСЂРѕРј: %s В· РґРѕСЃС‚СѓРїРЅРѕ LOD %d В· %s"%[str(_selected.path).get_file(),int(_selected.levels)+1,str(_selected.status)]
		if mode==5 and not _selected.has("queue"):pick+=" В· LOD0 %d tri Г— %d instances"%[_selected.base_triangles,_selected.instances]
		if _selected.has("queue"):
			var row:Dictionary=_selected.queue
			pick="РџРѕРґ РєСѓСЂСЃРѕСЂРѕРј: %s В· P%s В· %s В· РјРµСЃС‚Рѕ %s В· %s"%[str(row.id).get_file(),str(row.priority),str(row.stage),str(row.get("rank","?")),str(row.get("reason",""))]
		var state:Dictionary=_selected.character
		if not state.is_empty():
			pick+="\nРџРµСЂСЃРѕРЅР°Р¶: РєРѕСЃС‚Рё %s В· РёР·РјРµСЂРµРЅРЅР°СЏ РїРѕР·Р° %s Р“С† В· С„РёР·РёС‡РµСЃРєРёР№ callback %s (С‡РёСЃР»Рѕ РІС‹Р·РѕРІРѕРІ РЅ/Рґ)"%[str(state.get("bone_count","?")),"%.1f"%state.actual_pose_hz if state.get("actual_pose_hz")!=null else "РѕР¶РёРґР°РЅРёРµ Р·Р°РјРµСЂР°",str(state.get("physics_callback_enabled","?"))]
	var legend=["LOD0 Р·РµР»С‘РЅС‹Р№ В· 1 Р¶С‘Р»С‚С‹Р№ В· 2 РѕСЂР°РЅР¶РµРІС‹Р№ В· 3 С„РёРѕР»РµС‚РѕРІС‹Р№ В· РґР°Р»СЊС€Рµ РїР°Р»РёС‚СЂР° JSONL", "Р¦РІРµС‚ РІС‹Р±СЂР°Р» renderer В· СЃРµСЂС‹Р№ = РґРёР°РіРЅРѕСЃС‚РёРєР° РЅРµ РіРѕС‚РѕРІР°/РЅРµС‚ Р°РґР°РїС‚РµСЂР°"]
	if mode==4:legend=["РњРµС€Рё РЅРµР№С‚СЂР°Р»СЊРЅС‹Рµ; СЂР°РјРєРё: P0 Р±РµР»С‹Р№ В· P1 РіРѕР»СѓР±РѕР№ В· P2 СЃРёРЅРёР№", "Q РѕС‡РµСЂРµРґСЊ В· C СЂР°СЃС‡С‘С‚ В· U РїСѓР±Р»РёРєР°С†РёСЏ. РљРѕР»СЊС†Р° = СЂР°РґРёСѓСЃС‹ РїРѕР»РёС‚РёРєРё, РЅРµ LOD"]
	elif mode==5:legend=["РЎС‚РѕРёРјРѕСЃС‚СЊ: viewport вЂ” СЂРµР°Р»СЊРЅС‹Рµ draws/tri; РѕР±СЉРµРєС‚ вЂ” РёСЃС…РѕРґРЅС‹Рµ LOD0tri Г— instances", "РљСЂР°СЃРЅР°СЏ СЂР°РјРєР° = РїСЂРёС‡РёРЅР° РѕС€РёР±РєРё; physics calls/VRAM/С‚РѕС‡РЅС‹Р№ GPU LOD РІ CPU РЅРµРёР·РІРµСЃС‚РЅС‹"]
	return "\n".join([legend[0]+backend,legend[1],"РљСЂР°СЃРЅР°СЏ СЂР°РјРєР° = РѕС€РёР±РєР° СЃ РїСЂРёС‡РёРЅРѕР№; РЅРѕСЂРјР°Р»СЊРЅРѕРµ РѕР¶РёРґР°РЅРёРµ РЅРµ РєСЂР°СЃРЅРѕРµ", "Р“РµРѕРјРµС‚СЂРёР№ %d В· РґРёР°РіРЅРѕСЃС‚РёС‡РµСЃРєРёС… РјРµС€РµР№ %d В· РѕС‡РµСЂРµРґСЊ %d В· РЅРµРёР·РІРµСЃС‚РЅРѕ %d В· debug %.2f ms"%[records.size(),_mesh_builds,_last_rows.size(),unresolved,_frame_cost_us/1000.],pick,"Р–СѓСЂРЅР°Р»: "+log_path.get_file()+" В· РїР°РїРєР° user://ember-diagnostics","Р”РёР°РіРЅРѕСЃС‚РёС‡РµСЃРєРёРµ Р»РёРјРёС‚С‹: far Р±РµР· LOD >%d tri РїСЂРё <%d px; required wait %d ms"%[far_triangle_budget,far_screen_height,required_wait_ms]])

func progress()->Dictionary:
	var visible=0;var completed_job=0;var pending=0;var permanent_unknown=0
	for record:Dictionary in records.values():
		var node=record.node.get_ref()
		if node==null or not _visible(node) or _mesh(node)==null or _mesh(node).get_surface_count()==0:continue
		visible+=1
		if record.status in ["native GPU colours","MISSING_FAR_LOD"]:completed_job+=1
		elif record.status in ["unobserved","preparing diagnostic","not rendered"]:pending+=1
		else:permanent_unknown+=1
	return {"visible":visible,"ready":completed_job,"pending":pending,"unknown":permanent_unknown,"scan_remaining":_scan.size(),"worker":_task>=0,"diagnostic_bytes_estimate":diagnostic_bytes}

func close()->void:
	if _closing:return
	_closing=true;Events.unsubscribe(self)
	for adapter in native_providers.values():adapter.close()
	native_providers.clear()
	_restore_camera()
	if get_tree()!=null and get_tree().node_added.is_connected(_node_added):get_tree().node_added.disconnect(_node_added)
	if _task>=0:WorkerThreadPool.wait_for_task_completion(_task);_task=-1
	for record:Dictionary in records.values():
		var node=record.node.get_ref()
		if node==null or not record.applied:continue
		_restore(node,record)
	_queue_log({"event":"session-end","events":_event_count});_flush_log();_log=null
	for key in cache.keys():_mesh_changed(key)
	records.clear();_ids.clear();transitions.clear();errors.clear();cache.clear();_presenter_samples.clear();_materials.clear();_trace_sources.clear();diagnostic_bytes=0
	if is_instance_valid(_box_visual):_box_visual.queue_free()

func _exit_tree()->void:close()
