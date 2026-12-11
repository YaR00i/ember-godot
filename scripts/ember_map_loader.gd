@tool
class_name EmberMapLoader
extends Node3D
## Native authored-map runtime. Geometry and regions belong to saved scenes.
## Geometry lives in
## the saved Look / Terrain / Props / Regions nodes and native ground source.

const SurfaceProjection := preload("res://scripts/ember_voxel_surface_projection.gd")
const TerrainResource := preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const TerrainProjection := preload("res://scripts/prototypes/ember_terrain_pilot_projection.gd")
const NativeTerrainBridge=preload("res://scripts/ember_terrain3d_bridge.gd")
const SolidLayers = preload("res://scripts/ember_solid_material_layers.gd")
const ObjectLOD = preload("res://scripts/prototypes/ember_terrain_mesh_lod.gd")
const ConstructionDraw = preload("res://scripts/ember_construction_draw.gd")
const GrassColors := preload("res://world_look/terrain3d_grass_colors.gd")
const NativeWaterPreview = preload("res://world_look/water.gdshader")
const WaterOwnership = preload("res://world_look/ember_water_surface_ownership.gd")
var _preview_water_ownership := {}
var _preview_river_outlets: Array[MeshInstance3D] = []
const WorldEvents = preload("res://scripts/ember_world_diagnostic_events.gd")
const WORLD_NPC_GROUP := &"ember_world_npcs"
const PACKED_OBJECT_INDEX := "res://ember-prepared/objects/map.json"
signal anomaly_materials_changed
signal quality_changed
signal surface_object_changed(bounds: AABB)
signal detail_scatter_changed(patch: Node) # Derived publication/release;no authored state.
signal world_light_will_change
signal world_light_changed

# Derived editor presentation only. Scene nodes, authored bindings and physical
# surfaces remain owned by the same props; no second population or save format.
var _object_details:Dictionary={}
var _object_detail_pending:Dictionary={}
var _object_detail_order:Array=[]
var _object_detail_poll:=0.0
var _object_detail_scan:Array=[]
var _object_detail_scan_cursor:=0
var _object_detail_distances:Dictionary={}
var _packed_object_index: Dictionary
var _packed_index_checked := false
var _packed_mesh_loading := ""
var _packed_mesh_host: WeakRef
var _packed_mesh_failures := {}
var _object_lod_cache:Dictionary={}
var _object_depth_task := -1
var _object_depth_job: EmberVoxelSurfaceMaterials.DepthPreparationJob
var _object_depth_sources: Array[Texture2D] = []
var _object_depth_host: WeakRef
var _object_depth_mesh_id := 0
var _object_depth_keys: Array = []
var _object_far_task := -1
var _object_far_job: SolidLayers.PreparationJob
var _object_far_source: WeakRef
var _object_far_resource: EmberVoxelModelResource
var _object_far_loading := ""
var _object_far_load_failed := {}
var _object_prepared_host: WeakRef
var _object_prepared_resident := false
var _object_prepared_source_id := 0
var _object_lod_task := -1
var _object_lod_job: ObjectLOD.ObjectJob
var _object_lod_source: WeakRef
var _object_lod_waiting:Dictionary={}
var _object_lod_attach:Array[WeakRef]=[]
var _object_detail_profile:Dictionary={"released":0,"restored":0,"lod_builds":0,"lod_levels":0,"lod_us":0,"worst_step_us":0}
var _physics_activity_source:WeakRef
var _physics_activity_stamp:Array=[]
var _physics_activity_suspended:Dictionary={}
var _physics_activity_scan:Array=[]
var _physics_activity_cursor:=0
var _physics_activity_enabled:=true
func set_physics_activity_source(source:Node)->void:
	_restore_physics_activity()
	_physics_activity_source=weakref(source) if is_instance_valid(source) else null
	process_physics_priority=-100 # Restore before ordinary actor movement.

func set_runtime_physics_activity_enabled(enabled:bool)->void:
	_physics_activity_enabled=enabled
	if not enabled:_restore_physics_activity()

func invalidate_physics_activity()->void:
	_physics_activity_stamp.clear()

func runtime_physics_anchors()->Array[Vector3]:
	var source:Node=_physics_activity_source.get_ref() if _physics_activity_source!=null else null
	var anchors:Array[Vector3]=[]
	if is_instance_valid(source):anchors=source.physics_activity_anchors(get_world_3d())
	return anchors

func prepare_physics_destination(point:Vector3)->bool:
	_restore_physics_near(point)
	if is_instance_valid(_visual_surface_projection) and _visual_surface_projection.has_method("prepare_runtime_body_support"):
		_visual_surface_projection.prepare_runtime_body_support(point)
	return physics_destination_ready(point)

func physics_destination_ready(point:Vector3)->bool:
	if not is_instance_valid(_visual_surface_projection) or compact_ground_style!=1:return true
	var radius:=imported_tile_size*0.5
	return _visual_surface_projection.detail_area_ready(Rect2(Vector2(point.x,point.z)-Vector2.ONE*radius,Vector2.ONE*radius*2.0))

func _physics_activity_unit()->float:
	var scale_size:=global_basis.get_scale().abs()
	return maxf(0.001,imported_tile_size*maxf(scale_size.x,scale_size.z))

func _physics_area_distance(prop:EmberVoxelProp,point:Vector3)->float:
	return _physics_area_point_distance(_physics_prop_area(prop),point)

func _physics_prop_area(prop:EmberVoxelProp)->Rect2:
	var bounds:=prop.object_detail_bounds()
	return Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))

func _physics_area_point_distance(area:Rect2,point:Vector3)->float:
	var focus:=Vector2(point.x,point.z)
	return focus.distance_to(focus.clamp(area.position,area.end))

func _restore_physics_activity()->void:
	for reference:WeakRef in _physics_activity_suspended.values():
		var prop:=reference.get_ref() as EmberVoxelProp
		if is_instance_valid(prop):prop.set_runtime_physics_active(true)
	_physics_activity_suspended.clear();_physics_activity_stamp.clear();_physics_activity_scan.clear();_physics_activity_cursor=0

func _restore_physics_near(point:Vector3)->void:
	if _physics_activity_suspended.is_empty():return
	var radius:=36.0*_physics_activity_unit()
	for id in _physics_activity_suspended.keys():
		var prop:=(_physics_activity_suspended[id] as WeakRef).get_ref() as EmberVoxelProp
		if not is_instance_valid(prop):_physics_activity_suspended.erase(id);continue
		if _physics_area_distance(prop,point)<=radius:
			prop.set_runtime_physics_active(true);_physics_activity_suspended.erase(id)

func _restore_physics_near_points(points:Array[Vector3])->void:
	if points.is_empty() or _physics_activity_suspended.is_empty():return
	var radius:=36.0*_physics_activity_unit()
	# One published bound per suspended prop, shared by all returning actors.
	# No cached geometry or stale positions survive this synchronous admission.
	for id in _physics_activity_suspended.keys():
		var prop:=(_physics_activity_suspended[id] as WeakRef).get_ref() as EmberVoxelProp
		if not is_instance_valid(prop):_physics_activity_suspended.erase(id);continue
		var area:=_physics_prop_area(prop)
		for point in points:
			if _physics_area_point_distance(area,point)<=radius:
				prop.set_runtime_physics_active(true);_physics_activity_suspended.erase(id)
				break

func _physics_process(_delta:float)->void:
	var source:Node=_physics_activity_source.get_ref() if _physics_activity_source!=null else null
	if Engine.is_editor_hint() or not _physics_activity_enabled or source==null or not editor_object_detail_enabled():
		if not _physics_activity_suspended.is_empty():_restore_physics_activity()
		return
	var anchors:Array[Vector3]=source.physics_activity_anchors(get_world_3d())
	if anchors.is_empty():_restore_physics_activity();return
	var unit:=_physics_activity_unit()
	var stamp:Array=[]
	for point in anchors:stamp.append(Vector2i(floori(point.x/(4.0*unit)),floori(point.z/(4.0*unit))))
	if stamp!=_physics_activity_stamp:
		# Immediate near admission handles new actors/teleports; only removal is staggered.
		var returning:Array[Vector3]=[]
		for index in anchors.size():
			if index>=_physics_activity_stamp.size() or stamp[index]!=_physics_activity_stamp[index]:returning.append(anchors[index])
		if returning.size()==1:_restore_physics_near(returning[0])
		else:_restore_physics_near_points(returning)
		_physics_activity_stamp=stamp
		_physics_activity_scan=_object_details.values();_physics_activity_cursor=0
	var remaining:=8
	while _physics_activity_cursor<_physics_activity_scan.size() and remaining>0:
		var prop:=(_physics_activity_scan[_physics_activity_cursor] as WeakRef).get_ref() as EmberVoxelProp
		_physics_activity_cursor+=1;remaining-=1
		if not is_instance_valid(prop) or not is_ancestor_of(prop):continue
		if not prop.runtime_physics_safe():
			prop.set_runtime_physics_active(true);_physics_activity_suspended.erase(prop.get_instance_id());continue
		var nearby:=false
		var area:=_physics_prop_area(prop)
		for point in anchors:
			if _physics_area_point_distance(area,point)<=48.0*unit:nearby=true;break
		if not nearby:
			prop.set_runtime_physics_active(false)
			if not prop._runtime_physics_state.is_empty():_physics_activity_suspended[prop.get_instance_id()]=weakref(prop)

func editor_object_detail_enabled()->bool:
	if compact_terrain==null or world_look!=0 or compact_ground_style!=1:return false
	return not is_instance_valid(_visual_surface_projection) or _visual_surface_projection.detail_policy.enabled

func _queue_object_look(prop:EmberVoxelProp)->bool:
	if not editor_object_detail_enabled():return false
	_object_details[prop.get_instance_id()]=weakref(prop)
	invalidate_physics_activity()
	_object_detail_poll=0.0
	if not prop.object_detail_safe():
		_object_detail_pending.erase(prop.get_instance_id());return true
	if prop.owner==null:
		# The existing preview/publication queue owns these temporary nodes.
		# Prepare only the selected world, without eager alternate-world bakes.
		prop.apply_object_detail(true);return true
	if not Engine.is_editor_hint(): _bind_packed_object(prop)
	prop._distance_ready=false
	return true

func _bind_packed_object(prop: EmberVoxelProp) -> void:
	if not _packed_index_checked:
		_packed_index_checked = true
		if owner != null and FileAccess.file_exists(PACKED_OBJECT_INDEX):
			var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(PACKED_OBJECT_INDEX))
			if index is Dictionary and index.get("scene") == owner.scene_file_path and index.get("props") is Dictionary:
				_packed_object_index = index.props
	if _packed_object_index.is_empty(): return
	var entry: Array = _packed_object_index.get(str(get_path_to(prop)), [])
	var path: String = entry[1] if entry.size() == 2 and entry[0] == prop.model_id else ""
	if path != prop.packed_detail_path:
		prop.packed_detail_path = path
		prop.packed_detail_mesh = null

func _request_packed_detail(prop: EmberVoxelProp) -> bool:
	var path := prop.packed_detail_path
	if path.is_empty() or prop.authoring_source != null or prop.packed_detail_mesh != null or _packed_mesh_failures.has(path):
		return true
	if not _packed_mesh_loading.is_empty(): return false
	var cached := ResourceLoader.get_cached_ref(path) as ArrayMesh
	if cached != null:
		prop.packed_detail_mesh = cached
		return true
	if ResourceLoader.load_threaded_request(path, "ArrayMesh") != OK:
		_packed_mesh_failures[path] = true
		return true # Older/missing data uses the original representation.
	_packed_mesh_loading = path
	_packed_mesh_host = weakref(prop)
	return false

func _finish_packed_detail(leaving := false) -> void:
	if _packed_mesh_loading.is_empty(): return
	var status := ResourceLoader.load_threaded_get_status(_packed_mesh_loading)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not leaving: return
	var mesh: ArrayMesh
	if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		mesh = ResourceLoader.load_threaded_get(_packed_mesh_loading) as ArrayMesh
	if mesh == null: _packed_mesh_failures[_packed_mesh_loading] = true
	var prop := _packed_mesh_host.get_ref() as EmberVoxelProp
	if not leaving and is_instance_valid(prop) and is_ancestor_of(prop) and prop.packed_detail_wanted and prop.packed_detail_path == _packed_mesh_loading:
		prop.packed_detail_mesh = mesh
	_packed_mesh_loading = ""
	_packed_mesh_host = null

func _invalidate_object_lod(id:int)->void:
	if _object_lod_job != null and _object_lod_source.get_ref() != null and _object_lod_source.get_ref().get_instance_id() == id: _object_lod_job.stale = true
	_object_lod_cache.erase(id)
	for reference:WeakRef in _object_details.values():
		var prop:=reference.get_ref() as EmberVoxelProp
		if is_instance_valid(prop) and prop.object_detail_base()!=null and prop.object_detail_base().get_instance_id()==id:prop._distance_ready=false
	_object_detail_poll=0.0

func _object_area(projection:Node3D,prop:EmberVoxelProp)->Rect2:
	var bounds:AABB=projection.global_transform.affine_inverse()*prop.object_detail_bounds()
	return Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))

func _poll_object_details(max_props:int=0)->void:
	var projection:=_visual_surface_projection as TerrainProjection
	if not is_instance_valid(projection) or not projection.editor_detail_active():return
	var selected:Array=[]
	var editor:=Engine.get_singleton("EditorInterface") if Engine.is_editor_hint() else null
	if editor!=null:selected=editor.get_selection().get_selected_nodes()
	if max_props<=0 or _object_detail_scan_cursor>=_object_detail_scan.size():
		_object_detail_scan=_object_details.keys()
		_object_detail_scan_cursor=0
		for id:int in _object_detail_distances.keys():
			if not _object_details.has(id):_object_detail_distances.erase(id)
	var remaining:=max_props if max_props>0 else _object_detail_scan.size()
	# Native caster/material work varies per prop. A count cap alone produces
	# bursts on populated maps; retain the cursor and yield after one millisecond.
	# Explicit full refreshes (max_props=0) keep their existing synchronous contract.
	var started:=Time.get_ticks_usec()
	var visited:=0
	while _object_detail_scan_cursor<_object_detail_scan.size() and remaining>0:
		if max_props>0 and visited>0 and Time.get_ticks_usec()-started>=1000:break
		var id:int=_object_detail_scan[_object_detail_scan_cursor]
		_object_detail_scan_cursor+=1;remaining-=1;visited+=1
		if not _object_details.has(id):continue
		var prop:=(_object_details[id] as WeakRef).get_ref() as EmberVoxelProp
		if not is_instance_valid(prop) or not is_ancestor_of(prop):
			_object_details.erase(id);_object_detail_pending.erase(id);continue
		if prop.owner == null: continue
		if not prop.object_detail_safe():
			_object_detail_pending.erase(id);continue
		var protected:=prop.authoring_source!=null or (prop.authoring_preview!=null and is_instance_valid(prop.authoring_preview.get_ref()))
		for node:Node in selected:
			if node==prop or prop.is_ancestor_of(node):protected=true;break
		var area := _object_area(projection,prop)
		_object_detail_distances[id] = projection.detail_policy.distance_m(area)
		var wanted:bool=projection.detail_policy.object_resident(area,prop._distance_resident if prop._distance_managed else false,protected)
		if not prop.packed_detail_path.is_empty():
			prop.packed_detail_wanted = wanted or float(_object_detail_distances[id]) <= projection.detail_policy.object_release_m
			if prop.packed_detail_wanted: _request_packed_detail(prop)
			else: prop.packed_detail_mesh = null
		if not prop._distance_ready or not prop._distance_managed or wanted!=prop._distance_resident:
			if WorldEvents.active and _object_detail_pending.get(id,not wanted)!=wanted: _trace_static(prop,"queued","EDITOR_PROTECTED" if protected else "INSIDE_DETAIL_RANGE" if wanted else "OUTSIDE_DETAIL_RANGE",wanted)
			_object_detail_pending[id]=wanted
		elif _object_detail_pending.erase(id) and WorldEvents.active:
			_trace_static(prop,"cancelled","DESIRED_STATE_ALREADY_PRESENT",wanted)
	_object_detail_order=_object_detail_pending.keys()
	_object_detail_order.sort_custom(func(a:int,b:int):
		if _object_detail_pending[a]!=_object_detail_pending[b]:return _object_detail_pending[a]
		return float(_object_detail_distances.get(a, INF)) < float(_object_detail_distances.get(b, INF)))

func _trace_static(prop: EmberVoxelProp, stage: String, reason: String, resident: bool) -> void:
	var visual := prop.get_node_or_null("Mesh")
	var render_node: Variant = null
	if visual != null: render_node = str(visual.get_path())
	WorldEvents.record(prop,"static",stage,{"reason":reason,"representation":"near" if resident else "far",
		"bounds":prop.object_detail_bounds(),"asset":prop.model_id,"render_node":render_node})

func _request_object_lod(prop:EmberVoxelProp)->void:
	if not prop.object_lod_allowed():return
	var source:=prop.object_detail_base()
	if source==null:return
	var id:=source.get_instance_id()
	if _object_lod_cache.has(id):prop.install_object_lod(source,_object_lod_cache[id].mesh)
	elif _object_lod_source == null or _object_lod_source.get_ref() != source:_object_lod_waiting[id]=weakref(source)

func _release_object_depth_sources() -> void:
	for source in _object_depth_sources:
		if source.changed.is_connected(_invalidate_object_depth): source.changed.disconnect(_invalidate_object_depth)
	_object_depth_sources.clear()
	_object_depth_host = null
	_object_depth_mesh_id = 0
	_object_depth_keys.clear()

func _depth_host_current() -> bool:
	var host := _object_depth_host.get_ref() as EmberVoxelProp if _object_depth_host != null else null
	if not is_instance_valid(host) or not is_ancestor_of(host) or not host.object_detail_safe(): return false
	var mesh := host.object_far_material_mesh()
	return mesh != null and mesh.get_instance_id() == _object_depth_mesh_id

func _invalidate_object_depth() -> void:
	if _object_depth_job != null: _object_depth_job.stale = true
	else:
		for key in _object_depth_keys: EmberVoxelSurfaceMaterials._bank_height_images.erase(key)
		_release_object_depth_sources()

func _finish_object_depth(wait: bool = false) -> void:
	if _object_depth_task < 0:
		if wait or not editor_object_detail_enabled() or not _depth_host_current(): _release_object_depth_sources()
		return
	if not wait and not WorkerThreadPool.is_task_completed(_object_depth_task): return
	WorkerThreadPool.wait_for_task_completion(_object_depth_task)
	_object_depth_task = -1
	var job := _object_depth_job
	_object_depth_job = null
	if not wait and not job.stale and editor_object_detail_enabled():
		EmberVoxelSurfaceMaterials.publish_depth_preparation(job)
		_object_depth_keys = job.images.keys()
		# Keep source identity stable until this host's material owns the textures.
		# Otherwise an isolated texture dies here and reloads under a new cache key.
		if _depth_host_current(): return
	_release_object_depth_sources()

func _prepare_object_depth(mesh: ArrayMesh, host: EmberVoxelProp) -> bool:
	# A single material may exceed the memo's budget. Consume its completed
	# preflight once; evicted layers use the existing synchronous fallback,
	# rather than repeatedly queueing a batch that can never fit the memo.
	if _object_depth_task < 0 and _depth_host_current() and _object_depth_host.get_ref() == host and not _object_depth_keys.is_empty(): return true
	if _object_depth_task >= 0 or _object_far_task >= 0 or _object_lod_task >= 0: return false
	var prepared := EmberVoxelSurfaceMaterials.depth_preparation(mesh.get_meta("solid_surface_roles", PackedStringArray()), mesh.get_meta("solid_surface_material_ids", PackedStringArray()))
	var job := prepared.job as EmberVoxelSurfaceMaterials.DepthPreparationJob
	if job.recipes.is_empty(): return true
	if not _object_depth_sources.is_empty(): return false
	_object_depth_job = job
	_object_depth_host = weakref(host)
	_object_depth_mesh_id = mesh.get_instance_id()
	_object_depth_sources.assign(prepared.sources)
	for source in _object_depth_sources:
		if not source.changed.is_connected(_invalidate_object_depth): source.changed.connect(_invalidate_object_depth)
	_object_depth_task = WorkerThreadPool.add_task(job.run, false, "Ember object height images")
	return false

func _invalidate_object_far(id: int) -> void:
	if _object_prepared_source_id == id:
		_object_prepared_host = null; _object_prepared_source_id = 0
	SolidLayers._forget_prepared(id)
	if _object_far_job != null and _object_far_source.get_ref() != null and _object_far_source.get_ref().get_instance_id() == id: _object_far_job.stale = true
	for reference: WeakRef in _object_details.values():
		var prop := reference.get_ref() as EmberVoxelProp
		if is_instance_valid(prop):
			var mesh := prop.object_far_preparation_mesh()
			if mesh != null and mesh.get_instance_id() == id: prop._distance_ready = false
	_object_detail_poll = 0.0

func _finish_object_far(wait: bool = false) -> void:
	if not _object_far_loading.is_empty():
		var status := ResourceLoader.load_threaded_get_status(_object_far_loading)
		if wait or status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var path := _object_far_loading
			_object_far_loading = ""
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_object_far_load_failed[path] = true
			else:
				var resource := ResourceLoader.load_threaded_get(path) as EmberVoxelModelResource
				if resource != null and not wait: EmberVoxelProp.remember_solid_source(path, resource)
	if _object_far_task < 0: return
	if not wait and not WorkerThreadPool.is_task_completed(_object_far_task): return
	WorkerThreadPool.wait_for_task_completion(_object_far_task)
	_object_far_task = -1
	var job := _object_far_job
	var source := _object_far_source.get_ref() as ArrayMesh
	if not wait and not job.stale and source != null and editor_object_detail_enabled() and not job.living.is_empty():
		var solid := preload("res://scripts/ember_voxel_solid_surface.gd")
		var model := EmberVoxelPrefab.model_of(_object_far_resource.to_definition(true))
		var living := solid.publish_living_preparation(job.living)
		if living.get_surface_count() == 0: living = source
		elif not living.has_meta("solid_surface_material_ids"): solid.apply_materials(living,model)
		# Read packed channels only after upload. The second CPU step is the
		# same face-descriptor builder used by the synchronous original.
		var faces := SolidLayers.preparation_job(living, model)
		faces.host = job.host; faces.resident = job.resident
		_object_far_job = faces
		_object_far_task = WorkerThreadPool.add_task(faces.run, false, "Ember object face descriptors")
		return
	_object_far_job = null
	_object_far_source = null
	_object_far_resource = null
	if wait or job.stale or source == null or not editor_object_detail_enabled(): return
	var target := job.publish_source.get_ref() as ArrayMesh if job.publish_source != null else source
	if target == null: return
	SolidLayers.publish_preparation(target, job)
	_object_prepared_host = job.host
	_object_prepared_resident = job.resident
	_object_prepared_source_id = source.get_instance_id()

func _prepare_object_materials(prop: EmberVoxelProp, resident: bool) -> bool:
	var material_mesh := prop.object_far_material_mesh()
	if material_mesh != null and not _prepare_object_depth(material_mesh, prop): return false
	if resident and prop.packed_detail_mesh != null and prop.authoring_source == null: return true
	var mesh := prop.object_far_preparation_mesh()
	if mesh == null: return true
	if _object_prepared_host != null and _object_prepared_host.get_ref() == prop and _object_prepared_resident == resident and _object_prepared_source_id == mesh.get_instance_id(): return true
	var path := "res://content/voxel_models/%s.tres" % prop.model_id
	var resource := prop.authoring_source
	if resource == null: resource = EmberVoxelProp._solid_sources.get(path)
	if resource == null:
		if _object_far_load_failed.has(path): return true # Preserve existing missing-source diagnostics.
		if _object_far_loading.is_empty() and _object_far_task < 0 and _object_lod_task < 0 and _object_depth_task < 0:
			if ResourceLoader.load_threaded_request(path) == OK: _object_far_loading = path
			else: _object_far_load_failed[path] = true
		return false
	if resource.solid_surface.is_empty(): return true
	var solid := preload("res://scripts/ember_voxel_solid_surface.gd")
	var pulls := solid.living_pulls(mesh.get_meta("solid_surface_material_ids", PackedStringArray())) if resident else PackedFloat32Array()
	var deformed := false
	for pull in pulls: deformed = deformed or pull > 0.0
	if not deformed and not SolidLayers.needs_preparation(mesh): return true
	# Admit a CPU snapshot only when its worker slot is available. A large
	# voxel/ownership field must not be cloned on every waiting frame.
	if _object_far_task >= 0 or _object_lod_task >= 0 or _object_depth_task >= 0: return false
	var model := EmberVoxelPrefab.model_of(resource.to_definition(true))
	var target := mesh
	if deformed:
		var cached := solid._living_cache.get(solid.living_key(model,solid.AUTHORED_BLOCK_M,pulls)) as ArrayMesh
		if cached != null: target = cached
	if (not deformed or target != mesh) and not SolidLayers.needs_preparation(target): return true
	if _object_far_task >= 0 or _object_lod_task >= 0 or _object_depth_task >= 0: return false
	var job := SolidLayers.preparation_job(target, model)
	job.near = deformed and target == mesh; job.pulls = pulls
	job.host = weakref(prop); job.resident = resident
	var invalidate := _invalidate_object_far.bind(mesh.get_instance_id())
	if not mesh.changed.is_connected(invalidate): mesh.changed.connect(invalidate)
	if not resource.changed.is_connected(invalidate): resource.changed.connect(invalidate)
	_object_far_resource = resource
	_object_far_source = weakref(mesh)
	_object_far_job = job
	_object_far_task = WorkerThreadPool.add_task(job.run, false, "Ember object face descriptors")
	return false

func _finish_object_lod(wait: bool = false) -> void:
	if _object_lod_task < 0: return
	if not wait and not WorkerThreadPool.is_task_completed(_object_lod_task): return
	WorkerThreadPool.wait_for_task_completion(_object_lod_task)
	_object_lod_task = -1
	var job := _object_lod_job
	var source := _object_lod_source.get_ref() as ArrayMesh
	_object_lod_job = null
	_object_lod_source = null
	if wait or job.stale or source == null or not editor_object_detail_enabled(): return
	var built := ObjectLOD.publish_object(job, source)
	var id := source.get_instance_id()
	while _object_lod_cache.size() >= 8: _object_lod_cache.erase(_object_lod_cache.keys()[0])
	_object_lod_cache[id] = {"source": weakref(source), "mesh": built.mesh}
	_object_detail_profile.lod_builds += 1
	_object_detail_profile.lod_levels += built.levels
	_object_detail_profile.lod_us += built.us
	for reference: WeakRef in _object_details.values():
		var prop := reference.get_ref() as EmberVoxelProp
		if is_instance_valid(prop) and prop.object_lod_allowed() and prop.object_detail_base() == source: _object_lod_attach.append(reference)

func _process(_delta:float)->void:
	var callback_started := Time.get_ticks_usec()
	# The compact detail queue only needs to run for legacy ground or while
	# retiring work from a compact document that has just been detached.
	if compact_terrain == null and _object_details.is_empty() and _object_lod_cache.is_empty() \
		and _object_depth_task < 0 and _object_far_task < 0 and _object_lod_task < 0 \
		and _object_far_loading.is_empty() and _packed_mesh_loading.is_empty():
		return
	var started := Time.get_ticks_usec()
	for key: String in ["finish_depth_us","finish_far_us","finish_lod_us","poll_us","preflight_us","apply_us","snapshot_us","attach_us"]: _object_detail_profile[key] = 0
	_object_detail_profile.profile_frame = Engine.get_process_frames()
	_process_object_details(_delta)
	var elapsed := Time.get_ticks_usec() - started
	_object_detail_profile.process_us = elapsed
	_object_detail_profile.worst_process_us = maxi(int(_object_detail_profile.get("worst_process_us",0)), elapsed)
	_object_detail_profile.total_process_us = Time.get_ticks_usec() - callback_started

func _process_object_details(_delta:float)->void:
	_finish_packed_detail()
	var phase := Time.get_ticks_usec()
	_finish_object_depth()
	_object_detail_profile.finish_depth_us = Time.get_ticks_usec() - phase
	phase = Time.get_ticks_usec()
	_finish_object_far()
	_object_detail_profile.finish_far_us = Time.get_ticks_usec() - phase
	phase = Time.get_ticks_usec()
	_finish_object_lod()
	_object_detail_profile.finish_lod_us = Time.get_ticks_usec() - phase
	# Scene meshes are already visible. Let the initial exact ground publish
	# before replacing those meshes with distance-managed detail in the editor.
	var terrain := _visual_surface_projection as TerrainProjection
	if Engine.is_editor_hint() and is_instance_valid(terrain) and terrain.editor_ground_opening():
		return
	if not editor_object_detail_enabled():
		_object_prepared_host = null; _object_prepared_source_id = 0
		if _object_lod_job != null: _object_lod_job.stale = true
		if _object_far_job != null: _object_far_job.stale = true
		if _object_depth_job != null: _object_depth_job.stale = true
		for reference:WeakRef in _object_details.values():
			var prop:=reference.get_ref() as EmberVoxelProp
			if is_instance_valid(prop) and prop._distance_managed:prop.restore_object_detail(world_look)
		_object_detail_scan.clear();_object_detail_scan_cursor=0;_object_detail_distances.clear()
		_object_detail_pending.clear();_object_detail_order.clear();_object_lod_waiting.clear();_object_lod_attach.clear();_object_lod_cache.clear();return
	_object_detail_poll-=_delta
	if _object_detail_poll<=0 or _object_detail_scan_cursor<_object_detail_scan.size():
		phase = Time.get_ticks_usec()
		# A dense world must not inspect every prop in one process tick. Keep
		# the existing residency queue; feed it in bounded batches, near first.
		_poll_object_details(128)
		if _object_detail_scan_cursor>=_object_detail_scan.size():_object_detail_poll=0.25
		_object_detail_profile.poll_us = Time.get_ticks_usec() - phase
	var started:=Time.get_ticks_usec()
	while not _object_detail_order.is_empty() and not _object_detail_pending.has(_object_detail_order[0]):_object_detail_order.pop_front()
	var near_urgent:bool=not _object_detail_order.is_empty() and _object_detail_pending[_object_detail_order[0]]
	# Consume a completed host before admitting another CPU preparation. This
	# also prevents bounded shared caches evicting a ready result in a long queue.
	if _object_prepared_host != null:
		var prepared := _object_prepared_host.get_ref() as EmberVoxelProp
		if is_instance_valid(prepared) and _object_detail_pending.get(prepared.get_instance_id(), not _object_prepared_resident) == _object_prepared_resident:
			var id := prepared.get_instance_id()
			_object_detail_order.erase(id); _object_detail_order.push_front(id)
			near_urgent = _object_prepared_resident
		else:
			_object_prepared_host = null; _object_prepared_source_id = 0
	if not near_urgent and not _object_lod_attach.is_empty():
		var count:=0
		while not _object_lod_attach.is_empty() and count<4 and Time.get_ticks_usec()-started<4000:
			var prop:=_object_lod_attach.pop_front().get_ref() as EmberVoxelProp
			if is_instance_valid(prop):_request_object_lod(prop)
			count+=1
		_object_detail_profile.attach_us = Time.get_ticks_usec() - started
		_object_detail_profile.worst_step_us=maxi(_object_detail_profile.worst_step_us,Time.get_ticks_usec()-started)
		return
	# One existing prop preparation or CPU snapshot admission per tick.
	# LOD indexing/simplification runs off-thread; prop preparation is still
	# indivisible and must not be described as a guaranteed 4ms frame budget.
	if not _object_detail_pending.is_empty() and (near_urgent or _object_lod_waiting.is_empty()):
		while not _object_detail_order.is_empty() and not _object_detail_pending.has(_object_detail_order[0]):_object_detail_order.pop_front()
		if _object_detail_order.is_empty():return
		var id:int=_object_detail_order.pop_front()
		var resident:bool=_object_detail_pending[id]
		var prop:=(_object_details[id] as WeakRef).get_ref() as EmberVoxelProp
		if is_instance_valid(prop) and prop.owner!=null and is_ancestor_of(prop) and prop.object_detail_safe():
			if resident and not _request_packed_detail(prop):
				if WorldEvents.active: _trace_static(prop,"waiting","WAITING_PACKED_MESH",resident)
				_object_detail_order.append(id)
				return # Keep the published mesh and collision while reading.
			phase = Time.get_ticks_usec()
			var materials_ready := _prepare_object_materials(prop, resident)
			_object_detail_profile.preflight_us = Time.get_ticks_usec() - phase
			if not materials_ready:
				if WorldEvents.active: _trace_static(prop,"waiting","WAITING_MATERIALS",resident)
				_object_detail_order.append(id)
				return
			_object_detail_pending.erase(id)
			phase = Time.get_ticks_usec()
			prop.apply_object_detail(resident)
			if WorldEvents.active: _trace_static(prop,"published","PRESENTATION_ASSIGNED",resident)
			if _object_prepared_host != null and _object_prepared_host.get_ref() == prop:
				_object_prepared_host = null; _object_prepared_source_id = 0
			_object_detail_profile.apply_us = Time.get_ticks_usec() - phase
			_object_detail_profile.apply_model = prop.model_id
			_object_detail_profile.apply_resident = resident
			_object_detail_profile.apply_packed = resident and prop.packed_detail_mesh != null
			if _object_depth_task < 0 and _object_depth_host != null and _object_depth_host.get_ref() == prop: _release_object_depth_sources()
			_object_detail_profile["restored" if resident else "released"]+=1
			_request_object_lod(prop)
		else: _object_detail_pending.erase(id)
	elif not _object_lod_waiting.is_empty() and _object_lod_task < 0 and _object_far_task < 0 and _object_depth_task < 0:
		var id:int=_object_lod_waiting.keys()[0]
		var source:=(_object_lod_waiting[id] as WeakRef).get_ref() as ArrayMesh
		_object_lod_waiting.erase(id)
		if source!=null:
			phase = Time.get_ticks_usec()
			var job := ObjectLOD.object_job(source,source.get_surface_count()>0 and source.surface_get_name(0)=="tree_bark")
			_object_detail_profile.snapshot_us = Time.get_ticks_usec() - phase
			if job != null:
				var invalidate := _invalidate_object_lod.bind(id)
				if not source.changed.is_connected(invalidate): source.changed.connect(invalidate)
				_object_lod_source = weakref(source)
				_object_lod_job = job
				_object_lod_task = WorkerThreadPool.add_task(job.run, false, "Ember object LOD")
	_object_detail_profile.worst_step_us=maxi(_object_detail_profile.worst_step_us,Time.get_ticks_usec()-started)

func object_detail_profile()->Dictionary:
	var result:=_object_detail_profile.duplicate()
	result.pending_near = _object_detail_pending.values().count(true)
	result.pending_far = _object_detail_pending.values().count(false)
	result.pending=_object_detail_pending.size()+_object_lod_waiting.size()+_object_lod_attach.size()+int(_object_lod_task >= 0)+int(_object_far_task >= 0)+int(_object_depth_task >= 0)+int(not _object_far_loading.is_empty());result.shared_lod_meshes=_object_lod_cache.size()
	result.near=0;result.far=0;result.living_meshes=0
	for reference:WeakRef in _object_details.values():
		var prop:=reference.get_ref() as EmberVoxelProp
		if not is_instance_valid(prop):continue
		result["near" if prop._distance_resident else "far"]+=1
		if prop._living_mesh!=null:result.living_meshes+=1
	return result

func required_object_detail_pending() -> bool:
	if not editor_object_detail_enabled(): return false
	if _object_detail_pending.values().has(true): return true
	# Classification itself is budgeted. Do not reveal a fresh map before
	# its authored props have received their first distance decision.
	for id: int in _object_details:
		var prop := (_object_details[id] as WeakRef).get_ref() as EmberVoxelProp
		if is_instance_valid(prop) and prop.owner != null and prop.object_detail_safe() and not _object_detail_distances.has(id): return true
	return false

## One scene-owned presentation; -1 preserves the authored appearance of older maps.
## Physical ground, object colliders and editable Source are shared by all three looks.
@export_enum("Сохранённый вид:-1", "Детальный мир:0", "Low poly:1", "Воксельный мир:2") var world_look := -1:
	set(value):
		world_look = clampi(value, -1, 2)
		_refresh_world_look()


func _refresh_world_look() -> void:
	if not is_inside_tree(): return
	if native_terrain!=null:
		if not is_instance_valid(_native_terrain_bridge):return
		if not _native_terrain_bridge.apply_world_look():return
	if is_instance_valid(_visual_surface_projection) and _visual_surface_projection.has_method("set_world_look"):
		_visual_surface_projection.set_world_look(world_look)
	_apply_world_look_branch(self)


func _apply_world_look_branch(parent: Node) -> void:
	for child in parent.get_children():
		if child is EmberMapLoader: continue
		if child is EmberVoxelProp:
			if not _queue_object_look(child):child.restore_object_detail(world_look)
		elif child.has_method("set_world_look"): child.set_world_look(world_look)
		else: _apply_world_look_branch(child)
		if child.has_method("apply_voxel_light_settings"): child.apply_voxel_light_settings(self)

@export_group("0 · Карта и тест")
## ID карты. Legacy reimport читает joi-conductor; native scene держит свой Resource.
@export var map_id := EmberMapTransition.DEFAULT_MAP_ID
## Deprecated serialized flag; runtime always uses authored native regions.
@export var hydrate_legacy_regions := false
## Одна общая художественная поверхность карты. Выбранный прямоугольник в 3D
## является только областью редактирования и не создаёт отдельный Resource.
@export var visual_surface: EmberVoxelModelResource:
	set(value):
		if visual_surface == value:
			return
		visual_surface = value
		_refresh_visual_surface_projection()
## Compact ground is an alternative map-owned source. A map may never render
## both this and the legacy dense Surface as its ground.
## Explicit scene budget; ordinary maps retain the conservative 32x32m default.
@export_storage var compact_smooth_study_column_limit := 0
@export var compact_terrain: TerrainResource:
	set(value):
		compact_terrain = value
		if compact_ground_style == 1 and value != null and value.width*value.depth > smooth_column_limit() and not TerrainProjection.supports_editor_residency(value,smooth_column_limit()):
			compact_ground_style = 0
			push_warning("Размер детальной земли превышает бюджет этой карты: %d колонок." % smooth_column_limit())
		_refresh_visual_surface_projection()
## Explicit migration. Regions/control maps become the height/paint owner;
## compact_terrain retains import metadata, water, palette and compatible plans.
@export_storage var native_terrain:Resource:
	set(value):
		if native_terrain==value:return
		native_terrain=value
		if is_inside_tree():_ensure_native_terrain.call_deferred()
var _native_terrain_bridge:Node
var _native_grass_colors: GrassColors.ColorBinding
var _native_terrain_loading:=false
var native_terrain_error:=""

func _ensure_native_terrain()->void:
	if not is_inside_tree() or _native_terrain_loading:return
	if native_terrain==null:return
	if is_instance_valid(_native_terrain_bridge):return
	if not is_instance_valid(_visual_surface_projection):return
	_native_terrain_loading=true
	var bridge:=NativeTerrainBridge.new();add_child(bridge)
	var existing:=get_node_or_null("Terrain3D") as Node3D
	if await bridge.load_map(_visual_surface_projection,native_terrain,null,existing):
		_native_terrain_bridge=bridge
		_apply_native_plant_defaults()
		_refresh_world_look()
		if existing==null and Engine.is_editor_hint():
			var editor:=Engine.get_singleton("EditorInterface")
			bridge.make_authoring_node(self,editor.call("get_edited_scene_root"))
		native_terrain_error=""
	else:
		native_terrain_error=bridge.error;bridge.queue_free()
		push_error("Terrain3D: "+native_terrain_error)
	_native_terrain_loading=false

# A Godot-authored Terrain3D scene already owns its native regions and material.
# The compact import bridge remains the owner for converted legacy maps.
@export var authored_terrain3d: Node3D
var _native_cover_surface: Node3D


func native_cover_surface() -> Node3D:
	if is_instance_valid(_native_cover_surface): return _native_cover_surface
	var terrain := authored_terrain3d as Terrain3D
	if terrain == null or terrain.data == null or not is_inside_tree(): return null
	var surface := preload("res://scripts/ember_native_cover_surface.gd").new()
	surface.name = "DerivedNativeCoverSurface"
	surface.terrain = terrain
	_native_cover_surface = surface
	add_child(surface, false, Node.INTERNAL_MODE_BACK)
	return surface


func native_terrain_node()->Node3D:
	return _native_terrain_bridge.terrain if is_instance_valid(_native_terrain_bridge) else authored_terrain3d


func bind_authored_terrain_actor(actor: Node3D, camera: Camera3D) -> void:
	if not is_instance_valid(authored_terrain3d):
		return
	authored_terrain3d.set_camera(camera)
	authored_terrain3d.set_collision_target(actor)
	authored_terrain3d.collision.update(Vector2i(2147483647, 2147483647), true)

func save_native_terrain()->bool:
	if native_terrain==null:return true
	if _native_terrain_loading or not is_instance_valid(_native_terrain_bridge):native_terrain_error="Дождитесь подключения Terrain3D.";return false
	var ok:bool=_native_terrain_bridge.save_current()
	if not ok:native_terrain_error=_native_terrain_bridge.error
	return ok

func convert_to_native_terrain(directory:String,scene_owner:Node,progress:Callable=Callable())->bool:
	if world_look!=0:native_terrain_error="Перед импортом выберите детальный облик карты: он является источником остальных представлений.";return false
	if native_terrain!=null:return is_instance_valid(native_terrain_node())
	if _native_terrain_loading:return false
	_native_terrain_loading=true;native_terrain_error=""
	var bridge:=NativeTerrainBridge.new();add_child(bridge)
	if progress.is_valid():bridge.import_stage_changed.connect(progress)
	var saved_path:=directory.path_join("map.tres")
	var ok:=false
	if FileAccess.file_exists(saved_path):
		ok=await bridge.load_map(_visual_surface_projection,ResourceLoader.load(saved_path))
	else:
		ok=await bridge.import_map(_visual_surface_projection)
		if ok:
			bridge.descriptor.native_controls=true
			bridge.provider.palette_ids=bridge.descriptor.palette_ids
			bridge.terrain.material.set_shader_param("ember_native_controls",true)
			bridge._bind_native_assets()
			ok=bridge.save_map(directory)!=null
	if ok:
		bridge.make_authoring_node(self,scene_owner)
		_native_terrain_bridge=bridge
		native_terrain=bridge.descriptor
	else:
		native_terrain_error=bridge.error;bridge.queue_free()
	_native_terrain_loading=false
	return ok
## Optional fine-grid smooth appearance; the source columns stay unchanged.
@export_enum("Воксельная земля", "Детальная земля") var compact_ground_style := 0:
	set(value):
		if value == 1 and compact_terrain != null and compact_terrain.width*compact_terrain.depth > smooth_column_limit() and not TerrainProjection.supports_editor_residency(compact_terrain,smooth_column_limit()):
			push_warning("Размер детальной земли превышает бюджет этой карты: %d колонок." % smooth_column_limit())
			return
		compact_ground_style = clampi(value,0,1)
		_refresh_visual_surface_projection()
## Optional derived material feathering; existing scene defaults stay unchanged.
@export var compact_smooth_material_blend := false:
	set(value):
		compact_smooth_material_blend=value
		_refresh_visual_surface_projection()
## Optional scene-owned water look. Zero mesh step preserves the shared
## greedy water geometry; a positive step only refines visual wave vertices.
@export var compact_water_visual_material: ShaderMaterial
@export_range(0, 16, 1) var compact_water_mesh_step := 0
@export var compact_water_volume_sides := false
## Scene-owned material comparison. Old maps retain their existing light.
@export var compact_style_rim_enabled := true:
	set(value):
		compact_style_rim_enabled = value
		refresh_style_rim()

@export_enum("Прежний свет", "Естественный мультяшный", "Игрушечный пластик") var compact_material_light_mode := 0:
	set(value):
		compact_material_light_mode = clampi(value, 0, 2)
		_apply_compact_material_light()
@export var compact_material_gray_preview := false:
	set(value):
		compact_material_gray_preview = value
		_apply_compact_material_light()
## Optical material depth distances in metres, independently of map unit scale.
@export_range(0.0, 64.0, 1.0) var compact_depth_fade_near_m := 6.0:
	set(value):
		compact_depth_fade_near_m = maxf(0.0,value)
		_refresh_material_depth_settings()
@export_range(1.0, 128.0, 1.0) var compact_depth_fade_far_m := 14.0:
	set(value):
		compact_depth_fade_far_m = maxf(1.0,value)
		_refresh_material_depth_settings()


func _refresh_material_depth_settings() -> void:
	if is_instance_valid(_visual_surface_projection) and _visual_surface_projection is TerrainProjection:
		_visual_surface_projection._refresh_look_materials()
	if is_inside_tree(): _bind_voxel_light_branch(self)
	anomaly_materials_changed.emit()


## One scene-owned distance policy, in physical metres rather than texture units.
func bind_material_depth_distance(material: ShaderMaterial, units_per_m: float) -> void:
	if material == null: return
	material.set_shader_parameter("material_depth_fade_near_m", compact_depth_fade_near_m * units_per_m)
	material.set_shader_parameter("material_depth_fade_far_m", maxf(compact_depth_fade_near_m + 1.0, compact_depth_fade_far_m) * units_per_m)

## Lighting grid is scene-owned; changing it only updates existing shader uniforms.
@export_range(0.015625, 0.5, 0.015625, "suffix:m") var voxel_light_cell_m := 0.0625:
	set(value):
		voxel_light_cell_m = clampf(value, 0.015625, 0.5) if is_finite(value) else 0.0625
		_refresh_voxel_light_settings()
@export_range(2, 32, 1) var voxel_light_levels := 8:
	set(value):
		voxel_light_levels = clampi(value, 2, 32)
		_refresh_voxel_light_settings()


## Scene-local derived bindings. Weak references let unloaded props release materials.
var _runtime_tree_materials: Dictionary = {}

func runtime_tree_material(source: ShaderMaterial, look: int) -> ShaderMaterial:
	var signature: Array = [source.shader, source.render_priority, source.next_pass]
	# Godot normalizes unset/default uniform values when enumerating properties
	# (duplicate() does this too). Fingerprint that canonical state from the start.
	for property in source.get_property_list():
		if str(property.name).begins_with("shader_parameter/"):
			signature.append([property.name, source.get(property.name)])
	var key: Array = [source.get_instance_id(), look]
	var entry: Dictionary = _runtime_tree_materials.get(key, {})
	if not entry.is_empty() and entry.source.get_ref() == source and entry.signature == signature:
		var existing := entry.material.get_ref() as ShaderMaterial
		if existing != null: return existing
	# Bound the registry when source/props leave. Each source/look keeps one version.
	for stale_key in _runtime_tree_materials.keys():
		var stale: Dictionary = _runtime_tree_materials[stale_key]
		if stale.source.get_ref() == null or stale.material.get_ref() == null:
			_runtime_tree_materials.erase(stale_key)
	var material := source.duplicate() as ShaderMaterial
	material.set_meta("ember_derived_tree_material", true)
	_runtime_tree_materials[key] = {"source": weakref(source), "signature": signature.duplicate(true), "material": weakref(material)}
	return material

func bind_voxel_light(material: ShaderMaterial, look: int, units_per_m: float, anomaly := false) -> void:
	if material == null: return
	material.set_shader_parameter("voxel_light_enabled", look == 2)
	material.set_shader_parameter("voxel_light_anomaly", anomaly)
	material.set_shader_parameter("voxel_light_cell", voxel_light_cell_m * units_per_m)
	material.set_shader_parameter("voxel_light_levels", float(voxel_light_levels))
	EmberVoxelSurfaceMaterials.refresh_existing_terrain_features(material)


func _refresh_voxel_light_settings() -> void:
	if not is_inside_tree(): return
	if is_instance_valid(_visual_surface_projection) and _visual_surface_projection is TerrainProjection:
		_visual_surface_projection._refresh_look_materials()
	_bind_voxel_light_branch(self)
	anomaly_materials_changed.emit()


func _bind_voxel_light_branch(parent: Node) -> void:
	for child in parent.get_children():
		if child is EmberMapLoader: continue
		if child.has_method("apply_voxel_light_settings"): child.apply_voxel_light_settings(self)
		else: _bind_voxel_light_branch(child)


## Saved map footprint lets a native Surface validate without reading the
## source. Zero means unknown during scene deserialization, never a JSON lookup.
@export var authored_size_blocks := Vector2i.ZERO
## Scene-owned origin of the shared voxel grid, in map-local world units.
## Old maps keep zero. Native ground can reserve volume below sea level.
@export var surface_origin := Vector3.ZERO:
	set(value):
		surface_origin = value
		_refresh_visual_surface_projection()
var _editor_surface_preview: EmberVoxelModelResource
var _editor_surface_origin := Vector3.ZERO
var _editor_terrain_preview: TerrainResource
var editor_warning_timing_enabled := false
var editor_warning_validation_count := 0
var editor_warning_validation_usec := 0
var editor_warning_validation_last_start_usec := 0
var editor_warning_validation_last_duration_usec := 0

func set_editor_terrain_preview(source: TerrainResource) -> void:
	if not Engine.is_editor_hint():
		return
	_editor_terrain_preview = source
	_refresh_visual_surface_projection()

func set_editor_surface_preview(source: EmberVoxelModelResource, origin := Vector3.ZERO) -> void:
	if not Engine.is_editor_hint():
		return
	_editor_surface_preview = source
	_editor_surface_origin = origin
	_refresh_visual_surface_projection()
## Optional native surface physics: world collision and route heights share visual_surface.
## Enabled explicitly per map; compact terrain retains its own native geometry.
@export var use_visual_surface_physics := false
## Число ближайших фонарей с cube-тенью. Fill остальных фонарей всегда остаётся включённым.
@export_enum("Только fill · 0:0", "Быстро · 2:2", "Баланс · 4:4", "Production · 8:8", "Расширенный · 12:12", "Stress · 16:16") var lighting_test_shadows := 4
## Включайте только для проверки кадра: локальные тени в 3D viewport дороже и обновляются при движении камеры.
@export var preview_local_shadows_in_editor := false
@export_tool_button("Применить профиль света") var apply_test_profile_action: Callable = _apply_test_profile
@export_tool_button("Применить все настройки света") var apply_look_action: Callable = apply_authored_lighting

@export_group("1 · Атмосфера")
@export_subgroup("Туман")
@export var fog_enabled := true
@export_range(0.0, 1.0, 0.01) var fog_strength := 0.28
@export var fog_depth_begin := 48.0
@export var fog_depth_end := 340.0
@export var fog_light_color := Color("aebfd0")
@export var fog_aerial := 0.5
@export var fog_sky_affect := 0.8
@export var fog_sun_scatter := 0.16
@export var fog_color_mix := 0.2

@export_subgroup("Объёмный свет и вид из дома")
@export var day_cycle_enabled := false
@export_range(0.0, 23.99, 0.01) var day_cycle_hour := 12.0
@export_range(0.5, 120.0, 0.1) var day_cycle_minutes := 6.0
@export_range(5.0, 85.0, 1.0) var day_cycle_elevation := 64.0
@export_range(-180.0, 180.0, 1.0) var day_cycle_heading := -32.0
var _world_clock: Node
@export var volumetric_fog_enabled := true
@export var canopy_light_sources: Array[NodePath] = []
@export var volumetric_fog_albedo := Color.WHITE
@export_range(0.0, 0.04, 0.0005) var volumetric_fog_density_m := 0.0015
@export_range(12.0, 240.0, 1.0) var volumetric_fog_range_m := 115.0
@export_range(0.0, 1.0, 0.01) var volumetric_sky_affect := 0.70
@export_range(-0.9, 0.9, 0.01) var volumetric_anisotropy := 0.2
@export_range(0.0, 2.0, 0.05) var sky_sunbeam_strength := 1.0
@export_range(2.0, 14.0, 0.25) var exterior_view_distance_m := 6.5
@export_range(0.0, 100.0, 1.0, "suffix:%") var exterior_blur_percent := 36.0
@export_range(0.0, 100.0, 1.0, "suffix:%") var exterior_darkness_percent := 45.0
@export_range(0.0, 100.0, 1.0, "suffix:%") var interior_door_fill_percent := 100.0
@export_range(0.0, 100.0, 1.0, "suffix:%") var interior_bounce_strength := 7.0
@export_color_no_alpha var interior_bounce_color := Color.WHITE
@export var interior_bounce_shadows := false

@export_subgroup("Небо")
@export var sky_clouds_enabled := true
@export var sky_cloud_highlight := Color(1.0, 1.13 / 1.16, 1.08 / 1.16).linear_to_srgb()
@export var sky_cloud_shade := Color(0.48, 0.58, 0.69).linear_to_srgb()
@export_range(0.0, 0.65, 0.01) var sky_cloud_shadow_strength := 0.27
@export_range(0.1, 0.95, 0.01) var sky_cloud_cover := 0.61
@export_range(0.0, 16.0, 0.25) var sky_cloud_speed_m := 3.5
@export var sky_energy := 1.2
@export var star_amount := 0.85
@export var moon_disc_size := 0.034

@export_group("2 · Луна и общая тень")
@export var moon_shadows := true
@export var moon_energy_scale := 1.25
@export var sun_intensity := 1.0
@export var fill_intensity := 1.0
@export var ambient_alpha := 0.5
@export var directional_shadow_distance := 520.0
@export_enum("2 splits:2", "4 splits:4") var directional_shadow_splits := 4
@export_enum("1024:1024", "2048:2048", "4096:4096", "8192:8192") var directional_shadow_size := 4096
@export_enum("Hard:0", "Very Low:1", "Low:2", "Medium:3", "High:4", "Ultra:5") var directional_shadow_filter := 2
@export_range(0.0, 1.0, 0.01) var moon_shadow_bias := 0.14
@export_range(0.0, 4.0, 0.05) var moon_shadow_normal_bias := 2.4
@export_range(0.0, 4.0, 0.05) var moon_shadow_blur := 1.35

@export_group("3 · Фонари")
@export var lamp_energy_scale := 1.15
@export var lamp_range_scale := 1.0
@export var lamp_use_map_range := true
@export var lamp_power := 1.0
@export var lamp_range_tiles := 7.0
@export var lamp_strength0 := 0.62
@export var lamp_falloff := 0.42
@export var lamp_color := Color(1.0, 0.69, 0.337)
@export var lamp_face_color := Color(1.0, 0.565, 0.188)
## 1 = плавный свет без колец; 0 = ступенчатый toon-свет как от луны.
@export_range(0.0, 1.0, 0.05) var lamp_softness := 1.0
## Runtime-бюджет ближайших фонарей с тенями. Для сравнения используйте профиль выше или F4 в Play.
@export_range(0, 16) var omni_shadow_count := 4
@export_enum("512:512", "1024:1024", "2048:2048", "4096:4096", "8192:8192") var lamp_shadow_size := 4096
@export_enum("Hard:0", "Very Low:1", "Low:2", "Medium:3", "High:4", "Ultra:5") var lamp_shadow_filter := 1
## Depth offset локальной тени. Поднимать только если normal bias не убрал self-shadow acne.
@export_range(0.0, 1.0, 0.01) var lamp_shadow_bias := 0.18
## Основной anti-acne для Omni. Он меньше отрывает тень от объекта, чем обычный bias.
@export_range(0.0, 4.0, 0.05) var lamp_shadow_normal_bias := 1.8
## Большой blur усиливает зернистый PCF-рисунок на однотонных voxel-поверхностях.
@export_range(0.0, 2.0, 0.05) var lamp_shadow_blur := 0.25

@export_group("4 · Камера и качество")
@export var camera_fov := 40.0
@export var camera_distance := 120.0
@export var camera_polar := 0.95
@export var camera_close_polar := 0.0
@export var camera_yaw := 0.785398
@export var camera_look_height := 6.0
@export_range(0.05, 1.0, 0.01) var camera_min_zoom := EmberFollowCamera.WHEEL_ZOOM_MIN
@export var camera_near := 1.0
@export var camera_far := 5000.0
@export_enum("Off:0", "2x:1", "4x:2", "8x:3") var msaa_3d := 2
## Добавляет fullscreen-dither против цветовых полос. На текущем voxel-стиле оставлен выключенным: узор виден сильнее banding.
@export var use_debanding := false
## Temporal accumulation removes stochastic shadow grain; independent of Sun softness.
@export var use_taa := false:
	set(value):
		use_taa = value
		apply_quality()
@export var imported_tile_size := 16.0

@export_group("5 · Интерьеры")
## Deprecated import-era flag; saved Cutaways nodes own runtime roof sections.
@export var native_cutaway_enabled := false

var _voxel_mat: ShaderMaterial
var _cutaways: Node3D
var _stats := {
	"props": 0,
	"omni": 0,
	"omni_shadow": 0,
	"missing_mesh": 0,
	"json_mesh": 0,
	"vox_mesh": 0,
	"terrain_cells": 0,
	"width": 0,
	"height": 0,
	"tile_size": 16,
}
var _omni_shadow_ids: Array = []
var _omni_shadow_candidates := 0
var _omni_shadow_active := 0
var _cutaway_sections := 0
var _cutaway_active := 0
var _visual_surface_projection: Node3D


func _apply_test_profile() -> void:
	set_lighting_test_profile(lighting_test_shadows)
	if Engine.is_editor_hint():
		# The singleton is absent from export templates; even a guarded direct
		# class reference prevents this runtime script from parsing in a build.
		Engine.get_singleton("EditorInterface").call("mark_scene_as_unsaved")


func set_lighting_test_profile(shadow_count: int) -> void:
	var allowed := [0, 2, 4, 8, 12, 16]
	var best := 0
	var best_distance := 999
	for candidate in allowed:
		var distance: int = absi(candidate - shadow_count)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	lighting_test_shadows = best
	omni_shadow_count = best
	_omni_shadow_ids.clear()
	notify_property_list_changed()
	apply_authored_lighting()


const WorldPresets = preload("res://content/world_presets/library.tres")
@export_group("Общие пресеты мира")
@export_enum("Свет карты:-1", "Утро:3", "День:1", "Вечер:0", "Ночь:2") var world_light_profile := -1
@export var sky_preset: Sky:
	set(value):
		sky_preset = value
		if is_inside_tree(): apply_world_presets()
@export var weather_preset: Environment:
	set(value):
		weather_preset = value
		if is_inside_tree(): apply_world_presets()
@export var default_npc_model: PackedScene
@export_group("")

var _light_before: Dictionary = {}
var _sky_beams: Node3D


func world_environment_node() -> WorldEnvironment:
	var world := _content_node("Look/WorldEnvironment") as WorldEnvironment
	if world == null and get_parent() != null:
		world = get_parent().get_node_or_null("Lighting/WorldEnvironment") as WorldEnvironment
	return world


func world_sun_node() -> DirectionalLight3D:
	var sun := _content_node("Look/Sun") as DirectionalLight3D
	if sun == null and get_parent() != null:
		sun = get_parent().get_node_or_null("Lighting/Sun") as DirectionalLight3D
	return sun


func supports_world_light() -> bool:
	var world := world_environment_node()
	return is_instance_valid(authored_terrain3d) and world_sun_node() != null and world != null and world.environment != null


func uses_world_light_profile() -> bool:
	return not _light_before.is_empty()


func apply_world_light(override: int = EmberLights.MAP_LIGHT) -> void:
	if not supports_world_light():
		return
	world_light_will_change.emit()
	var index := world_light_profile if override == EmberLights.MAP_LIGHT else override
	var sun := world_sun_node()
	var world := world_environment_node()
	if index < 0 or index >= EmberLights.MATERIAL_LIGHT_PRESETS.size():
		if _light_before.is_empty():
			return
		world.environment = _light_before.environment
		sun.rotation = _light_before.rotation
		sun.light_color = _light_before.color
		sun.light_energy = _light_before.energy
		_light_before.clear()
	else:
		if _light_before.is_empty():
			_light_before = {"environment": world.environment, "rotation": sun.rotation,
				"color": sun.light_color, "energy": sun.light_energy}
		var environment := (_light_before.environment as Environment).duplicate() as Environment
		var preset: Dictionary = EmberLights.MATERIAL_LIGHT_PRESETS[index]
		sun.rotation_degrees = Vector3(-preset.elevation, preset.azimuth, 0.0)
		EmberLights.apply_material_light_preset(sun, environment, index)
		environment.sky = EmberLights.world_light_sky(index)
		environment.background_mode = Environment.BG_SKY
		environment.ambient_light_sky_contribution = 0.0
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		world.environment = environment
	apply_authored_atmosphere()
	world_light_changed.emit()


func apply_world_presets() -> void:
	var world := world_environment_node()
	if world == null or world.environment == null:
		return
	var environment := world.environment
	if sky_preset != null:
		environment.sky = sky_preset
		environment.background_mode = Environment.BG_SKY
	apply_authored_atmosphere()


func apply_authored_atmosphere() -> void:
	var world := world_environment_node()
	if world == null or world.environment == null: return
	var environment := world.environment
	var unit := maxf(imported_tile_size, 0.01)
	if weather_preset != null:
		environment.fog_mode = weather_preset.fog_mode
		environment.fog_enabled = weather_preset.fog_enabled
		environment.fog_density = weather_preset.fog_density
		environment.fog_depth_begin = weather_preset.fog_depth_begin
		environment.fog_depth_end = weather_preset.fog_depth_end
		environment.fog_light_color = weather_preset.fog_light_color
	else:
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_enabled = fog_enabled
		environment.fog_density = fog_strength
		environment.fog_depth_begin = fog_depth_begin * unit
		environment.fog_depth_end = maxf(fog_depth_end, fog_depth_begin + 1.0) * unit
		environment.fog_light_color = fog_light_color
		environment.fog_aerial_perspective = fog_aerial
		environment.fog_sun_scatter = fog_sun_scatter
	environment.volumetric_fog_enabled = volumetric_fog_enabled and RenderingServer.get_current_rendering_method() == "forward_plus"
	environment.volumetric_fog_albedo = volumetric_fog_albedo
	environment.volumetric_fog_density = volumetric_fog_density_m / unit
	environment.volumetric_fog_length = volumetric_fog_range_m * unit
	environment.volumetric_fog_sky_affect = volumetric_sky_affect
	environment.volumetric_fog_anisotropy = volumetric_anisotropy
	var night := environment.sky == EmberLights.world_light_sky(EmberLights.NIGHT_LIGHT)
	environment.fog_sky_affect = minf(fog_sky_affect, 0.08) if night else fog_sky_affect
	_refresh_sky_clouds(environment, unit)


func bind_water_sky(material: ShaderMaterial) -> void:
	if is_instance_valid(_sky_beams):
		_sky_beams.bind_water_material(material)


func _refresh_sky_clouds(environment: Environment, unit: float) -> void:
	var clouds := sky_clouds_enabled and environment.background_mode == Environment.BG_SKY and environment.sky != null
	var shafts := clouds and environment.volumetric_fog_enabled and volumetric_fog_density_m > 0.0
	var strength := sky_sunbeam_strength if shafts else 0.0
	var sun := world_sun_node()
	if not is_instance_valid(_sky_beams):
		if not clouds or sun == null: return
		_sky_beams = preload("res://scripts/ember_sky_sunbeams.gd").new()
		_sky_beams.name = "EmberSkySunbeams"
		add_child(_sky_beams, false, Node.INTERNAL_MODE_BACK)
	_sky_beams.configure(sun, spawn_world(), unit, clouds, sky_cloud_cover, sky_cloud_speed_m,
		strength, volumetric_fog_density_m, sky_cloud_shadow_strength)
	_sky_beams.set_colors(sky_cloud_highlight, sky_cloud_shade, environment.volumetric_fog_albedo,
		EmberLights.WORLD_LIGHT_SKIES.find(environment.sky))


var _road_finish_pending := false
var _road_finish_full := false
var _hedge_crowns: Node3D
var _hedge_crowns_pending := false


func queue_hedge_crowns() -> void:
	if _hedge_crowns_pending or not is_inside_tree():
		return
	_hedge_crowns_pending = true
	_rebuild_hedge_crowns.call_deferred()


func _rebuild_hedge_crowns() -> void:
	_hedge_crowns_pending = false
	if not is_inside_tree():
		return
	var props := _content_node("Props") as Node3D
	if props == null:
		return
	if not is_instance_valid(_hedge_crowns):
		_hedge_crowns = load("res://scripts/ember_hedge_crowns.gd").new()
		_hedge_crowns.name = "EmberHedgeCrowns"
		add_child(_hedge_crowns, false, Node.INTERNAL_MODE_BACK)
	_hedge_crowns.rebuild(props)


func queue_native_road_finish(refresh_streets := true) -> void:
	if not is_instance_valid(authored_terrain3d): return
	_road_finish_full = _road_finish_full or refresh_streets
	if _road_finish_pending: return
	_road_finish_pending = true
	_rebuild_native_road_finish.call_deferred()


func _rebuild_native_road_finish() -> void:
	_road_finish_pending = false
	var refresh_streets := _road_finish_full
	_road_finish_full = false
	if not is_inside_tree(): return
	var plan: Resource = get_meta(&"_ember_terrain_plan") if has_meta(&"_ember_terrain_plan") else null
	var props := _content_node("Props") as Node3D
	if props == null: return
	if plan != null and refresh_streets:
		load("res://addons/ember_import/ember_native_level.gd").refresh_saved_contacts(props)
		load("res://scripts/ember_native_road_finish.gd").rebuild(props, plan.regions)
	if authored_terrain3d is Terrain3D and props.get_children().any(func(node: Node): return node.has_meta(&"_ember_roadside_row")):
		load("res://addons/ember_import/ember_native_roadside.gd").rebuild_map(self, plan.regions if plan != null else [])


func _apply_native_plant_defaults() -> void:
	var terrain := native_terrain_node() as Terrain3D
	if terrain == null or terrain.data == null:
		return
	load("res://world_look/ember_terrain3d_world_defaults.gd").apply_plants(terrain)
	if terrain is GrassColors:
		_native_grass_colors = null
	elif _native_grass_colors == null or not _native_grass_colors.matches(terrain):
		_native_grass_colors = GrassColors.ColorBinding.new(terrain)


func _connect_native_water_preview() -> void:
	var terrain := authored_terrain3d as Terrain3D
	var props := _content_node("Props")
	if terrain == null or props == null or terrain.data == null: return
	terrain.data.maps_changed.connect(_bind_native_water_preview)
	props.child_entered_tree.connect(_native_water_preview_changed)
	props.child_exiting_tree.connect(_native_water_preview_changed)
	_rebuild_native_water_ownership()


func _native_water_preview_changed(node: Node) -> void:
	if node.has_meta(&"_ember_watercourse_id"): _rebuild_native_water_ownership.call_deferred()


func _rebuild_native_water_ownership() -> void:
	if not is_inside_tree(): return
	var terrain := authored_terrain3d as Terrain3D
	var props := _content_node("Props") as Node3D
	var ocean := terrain.ocean_material as ShaderMaterial if terrain != null else null
	var plan: Resource = get_meta(&"_ember_terrain_plan") if has_meta(&"_ember_terrain_plan") else null
	_preview_river_outlets.clear()
	_preview_water_ownership.clear()
	var connected := get_parent().get_node_or_null("ConnectedWater")
	if props != null and ocean != null and ocean.shader == NativeWaterPreview and plan != null and connected != null:
		if connected.sea_wave_wrap_coast or connected.sea_wave_area.has_area():
			_preview_river_outlets = WaterOwnership.outlets(props, terrain, plan.regions)
			_preview_water_ownership = WaterOwnership.build(_preview_river_outlets, ocean.get_shader_parameter("sea_level"))
	_bind_native_water_preview()


func _bind_native_water_preview() -> void:
	var terrain := authored_terrain3d as Terrain3D
	var props := _content_node("Props")
	if terrain == null or props == null or terrain.data == null: return
	var heights := terrain.data.get_height_maps_rid()
	var regions := terrain.data.get_region_map()
	var has_bed := heights.is_valid() and regions.size() == 1024 and not terrain.data.get_region_locations().is_empty()
	var materials: Dictionary = {terrain.ocean_material: false}
	for river in props.get_children():
		if not river.has_meta(&"_ember_watercourse_id"): continue
		var water := river.get_node_or_null("Вода") as MeshInstance3D
		if water != null: materials[water.material_override] = _preview_river_outlets.has(water)
	for candidate in materials:
		var material := candidate as ShaderMaterial
		if material == null or material.shader != NativeWaterPreview: continue
		WaterOwnership.bind(material, _preview_water_ownership, materials[candidate])
		var rid := material.get_rid()
		# Borrow the native height texture. It stays with Terrain3D and out of the saved material.
		RenderingServer.material_set_param(rid, &"_preview_bed_bound", has_bed)
		if has_bed:
			RenderingServer.material_set_param(rid, &"_preview_height_maps", heights)
			RenderingServer.material_set_param(rid, &"_preview_regions", regions)
			RenderingServer.material_set_param(rid, &"_preview_region_size", float(terrain.region_size))
			RenderingServer.material_set_param(rid, &"_preview_vertex_spacing", terrain.vertex_spacing)


func _ready() -> void:
	var begin:=Time.get_ticks_usec()
	apply_world_presets()
	get_tree().node_added.connect(_style_rim_node_added)
	refresh_style_rim.call_deferred()
	_refresh_world_look.call_deferred()
	apply_authored_lighting()
	if not Engine.is_editor_hint():
		apply_world_clock.call_deferred()
		if not canopy_light_sources.is_empty():
			_install_canopy_light.call_deferred()
	_refresh_visual_surface_projection()
	_apply_native_plant_defaults.call_deferred()
	queue_native_road_finish()
	if Engine.is_editor_hint():
		_connect_native_water_preview.call_deferred()
	else:
		if native_terrain_node() != null or compact_terrain != null:
			var plant_motion := preload("res://scripts/ember_plant_motion.gd").new()
			plant_motion.name = "PlantMotion"
			plant_motion.unit = maxf(0.01, imported_tile_size)
			add_child(plant_motion, false, Node.INTERNAL_MODE_BACK)
		var props := _content_node("Props")
		if props != null:
			ConstructionDraw.apply_saved(props)
			load("res://addons/ember_import/ember_plot_construction.gd").install_saved_rampart_gates(props)

	preload("res://scripts/ember_startup_diagnostics.gd").span("map_ready",begin)

func _install_canopy_light() -> void:
	if not is_inside_tree() or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var light: Node3D = load("res://scripts/ember_canopy_light.gd").new()
	light.name = "EmberCanopyLight"
	add_child(light, false, Node.INTERNAL_MODE_BACK)
	light.setup(self, canopy_light_sources)


func apply_world_clock() -> void:
	if not is_inside_tree() or not day_cycle_enabled:
		if is_instance_valid(_world_clock): _world_clock.stop()
		return
	if world_environment_node() == null or world_sun_node() == null: return
	if not is_instance_valid(_world_clock):
		_world_clock = preload("res://scripts/ember_world_day_cycle.gd").new()
		add_child(_world_clock, false, Node.INTERNAL_MODE_BACK)
		_world_clock.setup(self)
	_world_clock.minutes_per_day = day_cycle_minutes
	_world_clock.noon_elevation = day_cycle_elevation
	_world_clock.path_rotation = day_cycle_heading
	_world_clock.seek(day_cycle_hour)
	_world_clock.play(not Engine.is_editor_hint())


func apply_authored_lighting() -> void:
	if _voxel_mat == null:
		_voxel_mat = EmberVoxelPrefab.voxel_material()
	if _voxel_mat:
		_voxel_mat.set_shader_parameter("local_light_softness", lamp_softness)
	var moon := _content_node("Look/Moon") as DirectionalLight3D
	if moon:
		moon.light_energy = EmberLights.moon_energy(
			sun_intensity, fill_intensity, ambient_alpha, moon_energy_scale
		)
		moon.shadow_enabled = moon_shadows
		EmberLights.tune_moon_shadows(
			moon,
			directional_shadow_distance,
			directional_shadow_splits,
			moon_shadow_bias,
			moon_shadow_normal_bias,
			moon_shadow_blur,
		)
	apply_quality()
	var ts := imported_tile_size if imported_tile_size > 0.0 else 16.0
	var map_range := maxf(ts, lamp_range_tiles * ts * lamp_range_scale)
	var energy := EmberLights.omni_energy(
		lamp_strength0, lamp_falloff, lamp_power * lamp_energy_scale, ambient_alpha
	)
	var col := EmberLights.lamp_point_color(lamp_color, lamp_face_color)
	_tune_look_environment()
	var props := _content_node("Props")
	if props:
		_retune_omnis(props, map_range, energy, col)
		_isolate_lamp_host_shadows(props)
		_omni_shadow_ids.clear()
		refresh_omni_shadow_focus(spawn_world())


func _tune_look_environment() -> void:
	var env_node := _content_node("Look/WorldEnvironment") as WorldEnvironment
	if env_node == null or env_node.environment == null:
		return
	var e := env_node.environment
	# Contact shading belongs to the authored Environment, like exposure.
	e.ssil_enabled = false
	e.sdfgi_enabled = false
	EmberLights.apply_diorama_environment(e,
		_content_node("Look/Sun") as DirectionalLight3D if compact_material_light_mode == 0 else null)


func _apply_compact_material_light() -> void:
	# Godot can retain Nil for newly added exports during a live script reload.
	var mode: int = compact_material_light_mode if typeof(compact_material_light_mode) == TYPE_INT else 0
	var gray: bool = compact_material_gray_preview if typeof(compact_material_gray_preview) == TYPE_BOOL else false
	if is_instance_valid(_visual_surface_projection) and _visual_surface_projection is TerrainProjection:
		_visual_surface_projection.set_material_light(mode, gray)
	if is_inside_tree():
		for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
			if is_ancestor_of(prop):prop.apply_solid_light(mode,gray)
		for patch in get_tree().get_nodes_in_group(&"ember_grass_patches"):
			if is_ancestor_of(patch): patch.set_material_light(mode,gray)
		_tune_look_environment()
	anomaly_materials_changed.emit()


func refresh_compact_material_light() -> void:
	# Reconcile only new look defaults, preserving the live Sun and terrain draft.
	if typeof(compact_material_light_mode) != TYPE_INT:
		compact_material_light_mode = 0
	if typeof(compact_material_gray_preview) != TYPE_BOOL:
		compact_material_gray_preview = false
	_apply_compact_material_light()


func apply_viewport_quality(viewport: Viewport) -> void:
	if not is_instance_valid(viewport): return
	viewport.msaa_3d = msaa_3d as Viewport.MSAA
	viewport.use_debanding = use_debanding
	# Reapplying quality must not restart temporal accumulation.
	if viewport.use_taa != use_taa: viewport.use_taa = use_taa
	viewport.positional_shadow_atlas_size = clampi(lamp_shadow_size, 512, 8192)


func apply_quality() -> void:
	if not is_inside_tree():
		return
	EmberLights.apply_shadow_atlas(
		directional_shadow_size,
		lamp_shadow_size,
		directional_shadow_filter,
		lamp_shadow_filter,
	)
	apply_viewport_quality(get_viewport())
	quality_changed.emit()
	var follow := get_tree().get_first_node_in_group("ember_follow_camera") as EmberFollowCamera
	if follow:
		follow.cam_near = camera_near
		follow.cam_far = play_camera_far()
		follow.apply_exploration_framing(camera_fov, camera_distance, camera_polar, imported_tile_size, camera_min_zoom)
		follow.look_height = camera_look_height


func play_camera_far() -> float:
	return maxf(50.0, camera_far)


func _content_node(path: String) -> Node:
	var n := get_node_or_null(path)
	if n:
		return n
	return get_node_or_null("Map/%s" % path)


func _isolate_lamp_host_shadows(node: Node) -> void:
	var body := node as MeshInstance3D
	if body and node.name == "ShadowBody":
		body.layers = EmberLights.SHADOW_LAYER_LAMP_HOST
	var omni := node as OmniLight3D
	if omni and omni.visible:
		omni.shadow_caster_mask = EmberLights.SHADOW_LAYER_WORLD
	for child in node.get_children():
		_isolate_lamp_host_shadows(child)


func _retune_omnis(node: Node, map_range: float, energy: float, col: Color) -> void:
	var omni := node as OmniLight3D
	if omni:
		if omni.visible and not omni.get_meta(&"ember_keep_light_settings", false):
			omni.light_color = col
			omni.light_energy = energy
			if lamp_use_map_range:
				omni.omni_range = map_range
		return
	for child in node.get_children():
		_retune_omnis(child, map_range, energy, col)


func refresh_omni_shadow_focus(world: Vector3) -> void:
	var props := _content_node("Props")
	if props == null:
		return
	var lamps: Array = []
	_collect_focus_omnis(props, lamps, world)
	lamps.sort_custom(func(a, b): return a[0] < b[0])
	var budget := mini(omni_shadow_count, EmberLights.MAX_OMNI_SHADOWS)
	if Engine.is_editor_hint() and not preview_local_shadows_in_editor:
		budget = 0
	_omni_shadow_candidates = lamps.size()
	_omni_shadow_active = mini(lamps.size(), budget)
	var next_ids: Array = []
	for i in mini(lamps.size(), budget):
		next_ids.append((lamps[i][1] as OmniLight3D).get_instance_id())
	if next_ids == _omni_shadow_ids:
		return
	_omni_shadow_ids = next_ids
	for i in lamps.size():
		var omni: OmniLight3D = lamps[i][1]
		var want := i < budget
		if omni.shadow_enabled != want:
			omni.shadow_enabled = want
		if want:
			EmberLights.tune_omni_shadows(
				omni,
				lamp_shadow_bias,
				lamp_shadow_normal_bias,
				lamp_shadow_blur,
			)


func omni_shadow_active_count() -> int:
	return _omni_shadow_active


func omni_shadow_candidate_count() -> int:
	return _omni_shadow_candidates


func _collect_focus_omnis(node: Node, lamps: Array, world: Vector3) -> void:
	var omni := node as OmniLight3D
	if omni:
		if omni.get_meta(&"ember_keep_light_shadows", false): return
		if omni.visible:
			var parent := omni.get_parent()
			var mid := str(parent.get("model_id")) if parent else ""
			var mount := parent.get_parent() if parent != null else null
			var facade := omni.has_meta(&"ember_facade_light") or (mount != null and (
				str(mount.name).begins_with("АвторскийФонарь") or str(mount.name).begins_with("FacadeLantern")
				or mount.has_meta(&"_ember_wall_decor_asset")))
			if facade or EmberLights.omni_casts_world_shadow(mid):
				lamps.append([omni.global_position.distance_squared_to(world), omni])
			elif omni.shadow_enabled:
				omni.shadow_enabled = false
		return
	for child in node.get_children():
		_collect_focus_omnis(child, lamps, world)


func has_authored_content() -> bool:
	if is_instance_valid(authored_terrain3d):
		return true
	# A native scene may have no props; its saved ground is authored content.
	# Never fall through to legacy reimport for either ground representation.
	if compact_terrain != null and compact_terrain.validation_errors().is_empty():
		return true
	if resolved_visual_surface() != null:
		return true
	var props := _content_node("Props")
	return props != null and props.get_child_count() > 0


func stats() -> Dictionary:
	return _stats.duplicate()


func refresh_cutaway_runtime() -> int:
	# Bind saved scene-owned volumes. Startup never manufactures geometry from
	# the legacy tile map and must not delete authored Cutaways children.
	_cutaways = _content_node("Cutaways") as Node3D
	_cutaway_sections = 0
	_cutaway_active = 0
	for volume in _cutaway_volumes():
		_cutaway_sections += 1
		if not volume.reveal_changed.is_connected(_on_cutaway_reveal_changed):
			volume.reveal_changed.connect(_on_cutaway_reveal_changed)
		if volume.is_revealed(): _cutaway_active += 1
	return _cutaway_sections


func _cutaway_volumes() -> Array[EmberCutawayVolume]:
	var result: Array[EmberCutawayVolume] = []
	if is_instance_valid(_cutaways): _collect_cutaway_volumes(_cutaways, result)
	return result


func _collect_cutaway_volumes(node: Node, result: Array[EmberCutawayVolume]) -> void:
	for child in node.get_children():
		if child is EmberCutawayVolume: result.append(child as EmberCutawayVolume)
		_collect_cutaway_volumes(child, result)


func cutaway_section_count() -> int:
	return _cutaway_sections


func cutaway_active_count() -> int:
	return _cutaway_active


func set_cutaway_preview(revealed: bool, immediate := false) -> void:
	for volume in _cutaway_volumes(): volume.set_revealed(revealed, immediate)


func _on_cutaway_reveal_changed(_revealed: bool) -> void:
	_cutaway_active = 0
	for volume in _cutaway_volumes():
		if volume.is_revealed(): _cutaway_active += 1


func spawn_world() -> Vector3:
	for region in _region_nodes():
		# Read export, do not call EmberRegion methods (editor placeholders).
		if str(region.get("kind")) == "player_start":
			return safe_spawn_world(_region_position(region))
	return safe_spawn_world(Vector3(16, 8, 16))


func safe_spawn_world(point: Vector3) -> Vector3:
	prepare_physics_destination(point)
	# Terrain authoring can raise land around an unchanged entry marker. Resolve
	# against the same physical surface, without rewriting authored node positions.
	if compact_terrain != null or is_instance_valid(authored_terrain3d):
		var floor_sample := surface_floor_sample(point)
		if floor_sample.get("solid", false): point.y = maxf(point.y, floor_sample.position.y)
	return point


func region_world(region_id: String) -> Vector3:
	if region_id.is_empty():
		return spawn_world()
	var region := find_region(region_id)
	if region != null:
		return safe_spawn_world(_region_position(region))
	push_warning("ember map %s: spawn region '%s' not found; using player_start" % [map_id, region_id])
	return spawn_world()


func find_region(region_id: String) -> EmberRegion:
	if region_id.is_empty(): return null
	for region in _region_nodes():
		if region.region_id == region_id or str(region.name) == region_id: return region
	return null


func _region_nodes() -> Array[EmberRegion]:
	var result: Array[EmberRegion] = []
	var visited := {}
	# Free regions keep their established order/default spawn. Object-bound
	# entries and triggers then follow their movable building/NPC under Props.
	for branch in [_content_node("Regions"), _content_node("Props")]:
		if branch == null: continue
		var pending: Array[Node] = []
		pending.assign(branch.get_children())
		# Visit in the same breadth-first order without shifting all remaining
		# scene nodes on every step. Recovery can do this during a physics tick.
		var cursor := 0
		while cursor < pending.size():
			var node := pending[cursor]
			cursor += 1
			if visited.has(node.get_instance_id()): continue
			visited[node.get_instance_id()] = true
			if node is EmberRegion: result.append(node as EmberRegion)
			pending.append_array(node.get_children())
	return result


func _region_position(region: Node3D) -> Vector3:
	if region.is_inside_tree(): return region.global_position
	var world_position := Vector3.ZERO
	var current: Node = region
	while current != null and current != self:
		if current is Node3D: world_position = (current as Node3D).transform * world_position
		current = current.get_parent()
	return world_position


func refresh_region_runtime() -> void:
	# Scene-owned properties are canonical; only runtime bindings/visuals refresh.
	var tile_size := imported_tile_size if imported_tile_size > 0.0 else 16.0
	for area in _region_nodes():
		if area.is_inside_tree() and not Engine.is_editor_hint():
			area.refresh_runtime_binding()
		area.refresh_chest_visual(tile_size)
	var props := _content_node("Props")
	if props != null:
		_refresh_interact_runtime_bindings(props)


func _refresh_interact_runtime_bindings(node: Node) -> void:
	if node is EmberInteract:
		(node as EmberInteract).refresh_runtime_binding()
	for child in node.get_children():
		_refresh_interact_runtime_bindings(child)


func occupying_region_id(world: Vector3, kinds: Array[String]) -> String:
	for area in _region_nodes():
		if area.kind in kinds and area.contains_world_xz(world):
			return area.region_id
	return ""


func world_surface_matches_map() -> bool:
	return _world_surface_matches(visual_surface)


func resolved_visual_surface() -> EmberVoxelModelResource:
	if compact_terrain != null:
		return null
	## The explicit scene reference wins. When the author has saved the Surface
	## but not the .tscn yet, runtime/editor preview still resolve the one
	## canonical map-owned Resource by map_id instead of silently showing legacy
	## terrain. A bad explicit assignment remains visible as a warning.
	if visual_surface != null:
		return visual_surface if _world_surface_matches(visual_surface) else null
	var path := EmberVoxelModelResource.world_surface_path(map_id)
	if not ResourceLoader.exists(path):
		return null
	var candidate := ResourceLoader.load(path) as EmberVoxelModelResource
	return candidate if _world_surface_matches(candidate) else null


func _world_surface_matches(surface: EmberVoxelModelResource) -> bool:
	if surface == null:
		return false
	var surface_owner := str(surface.material.get("semanticOwner", "")).strip_edges()
	if not surface_owner.is_empty() and surface_owner != map_id:
		return false
	var expected := _expected_world_surface_blocks()
	return (
		expected == Vector2i.ZERO
		or (
			surface.size_blocks.x == expected.x
			and surface.size_blocks.z == expected.y
		)
	)


func smooth_column_limit() -> int:
	return clampi(compact_smooth_study_column_limit,TerrainProjection.SmoothSurface.MAX_COLUMNS,2097152)

func refresh_visual_surface_projection() -> void:
	_refresh_visual_surface_projection()


func surface_floor_sample(global_point: Vector3) -> Dictionary:
	return surface_floor_sample_with_candidates(global_point,null)

func surface_floor_sample_with_candidates(global_point: Vector3, candidates: Variant) -> Dictionary:
	if native_terrain == null and is_instance_valid(authored_terrain3d):
		var height: float = authored_terrain3d.data.get_surface_height(global_point)
		if not _native_floor_cover_ids.is_empty():
			var cover_candidates: Variant = candidates
			if cover_candidates == null:
				cover_candidates = _solid_floor_candidates(AABB(global_point, Vector3.ZERO))
			var cover := _solid_floor_sample(global_point, cover_candidates, NATIVE_FLOOR_COVER_META)
			if cover.get("solid", false) and (not is_finite(height) or cover.position.y > height):
				return cover
		if is_finite(height):
			var at := Vector3(global_point.x, height, global_point.z)
			return {"solid": true, "position": at}
		return {"solid": false}
	if not is_instance_valid(_visual_surface_projection):
		return {"solid": false}
	var terrain: Dictionary=_visual_surface_projection.call("floor_surface_sample", global_point)
	var solid:=_solid_floor_sample(global_point,candidates)
	var result:Dictionary=solid if solid.get("solid",false) and (not terrain.get("solid",false) or solid.position.y>terrain.position.y) else terrain
	if terrain.has("cell"):
		result["cell"]=terrain.cell
		var document=_visual_surface_projection.document
		if terrain.cell.x>=0 and terrain.cell.y>=0 and terrain.cell.x<document.width and terrain.cell.y<document.depth:
			var index:int=document.column_index(terrain.cell.x,terrain.cell.y)
			var water:int=document.column_value("water_levels",index)
			result["submerged"]=water>document.column_value("heights",index) and result.get("position",global_point).y<_visual_surface_projection.to_global(Vector3(0,document.origin_y+water,0)).y
	return result


const SOLID_FLOOR_BUCKET := 128.0 # World units. Bounds tests retain the exact query.
const NATIVE_FLOOR_COVER_META := &"ember_native_floor_cover"
var _native_floor_cover_ids: Dictionary = {}
var _solid_floor_started := false
var _solid_floor_entries: Dictionary = {}
var _solid_floor_buckets: Dictionary = {}
var _solid_floor_wide: Dictionary = {}


func _solid_floor_tiles(bounds: AABB) -> Rect2i:
	var low := Vector2i((Vector2(bounds.position.x,bounds.position.z)/SOLID_FLOOR_BUCKET).floor())
	var high := Vector2i((Vector2(bounds.end.x,bounds.end.z)/SOLID_FLOOR_BUCKET).floor())
	return Rect2i(low, high-low+Vector2i.ONE)


func _update_solid_floor_prop(prop: Node3D, active := true) -> void:
	var id := prop.get_instance_id()
	# The native terrain fast path only needs an index when walkable cover is authored.
	if active and prop.get_meta(NATIVE_FLOOR_COVER_META, false) == true:
		_native_floor_cover_ids[id] = true
	elif not _native_floor_cover_ids.is_empty():
		_native_floor_cover_ids.erase(id)
	if not _solid_floor_started: return
	var previous: Dictionary = _solid_floor_entries.get(id,{})
	_solid_floor_entries.erase(id)
	_solid_floor_wide.erase(id)
	if not previous.is_empty():
		for key: Vector2i in previous.keys_used:
			var bucket: Dictionary = _solid_floor_buckets[key]
			bucket.erase(id)
			if bucket.is_empty(): _solid_floor_buckets.erase(key)
	if not active: return
	var box: AABB = prop.surface_floor_bounds()
	var keys: Array[Vector2i] = []
	var tiles := _solid_floor_tiles(box) if box.is_finite() else Rect2i()
	if not box.is_finite() or box==AABB() or tiles.get_area()>64:
		_solid_floor_wide[id]=true
	else:
		for z in range(tiles.position.y,tiles.end.y):
			for x in range(tiles.position.x,tiles.end.x):
				var key:=Vector2i(x,z)
				if not _solid_floor_buckets.has(key):_solid_floor_buckets[key]={}
				_solid_floor_buckets[key][id]=true
				keys.append(key)
	_solid_floor_entries[id]={"node":weakref(prop),"bounds":box,"keys_used":keys}


static func _floor_xz_overlaps(box: AABB, bounds: AABB) -> bool:
	return box==AABB() or (box.end.x>=bounds.position.x and box.position.x<=bounds.end.x and box.end.z>=bounds.position.z and box.position.z<=bounds.end.z)


func _scan_solid_floor_candidates(bounds: AABB) -> Array:
	var candidates: Array = []
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
		if not is_ancestor_of(prop):continue
		if prop.authoring_preview!=null and is_instance_valid(prop.authoring_preview.get_ref()):candidates.append(prop);continue
		if _floor_xz_overlaps(prop.surface_floor_bounds(),bounds):candidates.append(prop)
	return candidates


func _solid_floor_candidates(bounds:AABB)->Array:
	# Editing can replace the physical preview independently of runtime props.
	if Engine.is_editor_hint() or not bounds.is_finite():return _scan_solid_floor_candidates(bounds)
	var tiles := _solid_floor_tiles(bounds)
	if tiles.get_area()>256:return _scan_solid_floor_candidates(bounds)
	if not _solid_floor_started:
		_solid_floor_started=true
		for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
			if is_ancestor_of(prop):_update_solid_floor_prop(prop)
	var ids:=_solid_floor_wide.duplicate()
	for z in range(tiles.position.y,tiles.end.y):
		for x in range(tiles.position.x,tiles.end.x):
			var key:=Vector2i(x,z)
			if _solid_floor_buckets.has(key):ids.merge(_solid_floor_buckets[key])
	var candidates:Array=[]
	for id:int in ids:
		var entry:Dictionary=_solid_floor_entries[id]
		var prop:Node=entry.node.get_ref()
		if is_instance_valid(prop) and prop.is_inside_tree() and _floor_xz_overlaps(entry.bounds,bounds):candidates.append(prop)
	# Candidate order participates in overlapping support and saved placement keys.
	candidates.sort_custom(func(a:Node,b:Node)->bool:return b.is_greater_than(a))
	return candidates

func _solid_floor_sample(global_point: Vector3, candidates: Variant = null, required_meta: StringName = &"") -> Dictionary:
	var result: Dictionary={"solid":false}
	if not is_inside_tree():return result
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface") if candidates==null else candidates:
		if not is_instance_valid(prop) or not is_ancestor_of(prop):continue
		if required_meta != &"" and prop.get_meta(required_meta, false) != true: continue
		var sample: Dictionary=prop.surface_floor_sample(global_point)
		if sample.get("solid",false) and (not result.get("solid",false) or sample.position.y>result.position.y):result=sample
	return result


func _solid_navigation_revision() -> int:
	var values: Array=[]
	for prop in get_tree().get_nodes_in_group(&"ember_solid_surface"):
		if is_ancestor_of(prop):values.append([prop.get_instance_id(),prop.global_transform,prop.get_node("Mesh").mesh.get_instance_id(),prop._floor_revision,prop.get_node("Collision/Shape").disabled,prop.get_node("Collision").collision_layer])
	return hash(values)


func surface_navigation_path(
	global_start: Vector3,
	global_goal: Vector3,
	max_step_voxels := 4,
) -> PackedVector3Array:
	if not is_instance_valid(_visual_surface_projection):
		return PackedVector3Array()
	if _visual_surface_projection is EmberTerrainPilotProjection:
		_visual_surface_projection.object_floor_sampler=_solid_floor_sample
		_visual_surface_projection.set_object_navigation_revision(_solid_navigation_revision())
	return _visual_surface_projection.call(
		"navigation_path", global_start, global_goal, max_step_voxels
	) as PackedVector3Array


func _refresh_visual_surface_projection() -> void:
	if not is_inside_tree():
		return
	var terrain := _editor_terrain_preview if Engine.is_editor_hint() and _editor_terrain_preview != null else compact_terrain
	if terrain != null:
		if not is_instance_valid(_visual_surface_projection) or not _visual_surface_projection is EmberTerrainPilotProjection:
			if is_instance_valid(_visual_surface_projection):
				remove_child(_visual_surface_projection)
				_visual_surface_projection.queue_free()
			_visual_surface_projection = TerrainProjection.new()
			_visual_surface_projection.name = "DerivedCompactWorldTerrain"
			_visual_surface_projection.native_ground_pending=native_terrain!=null
			_visual_surface_projection.source = terrain
			_visual_surface_projection.smooth_column_limit = smooth_column_limit()
			_visual_surface_projection.water_visual_material = compact_water_visual_material
			_visual_surface_projection.water_mesh_step = compact_water_mesh_step
			_visual_surface_projection.water_volume_sides = compact_water_volume_sides
			_visual_surface_projection.material_light_mode = compact_material_light_mode
			_visual_surface_projection.material_gray_preview = compact_material_gray_preview
			_visual_surface_projection.set_ground_style(compact_ground_style)
			_visual_surface_projection.set_smooth_material_blend(compact_smooth_material_blend)
			add_child(_visual_surface_projection)
		else:
			_visual_surface_projection.smooth_column_limit = smooth_column_limit()
			_visual_surface_projection.set_ground_style(compact_ground_style)
			_visual_surface_projection.set_smooth_material_blend(compact_smooth_material_blend)
			_visual_surface_projection.open_document(terrain)
		_visual_surface_projection.set_world_look(world_look)
		_visual_surface_projection.scale = Vector3.ONE * (imported_tile_size / float(TerrainResource.CELLS_PER_BLOCK))
		_visual_surface_projection.object_floor_sampler=_solid_floor_sample
		if native_terrain!=null:_ensure_native_terrain.call_deferred()
		var base_visual := _content_node("Terrain/Mesh") as Node3D
		var base_collision := _content_node("Terrain/Collision") as StaticBody3D
		if base_visual != null:
			base_visual.hide()
		if base_collision != null:
			base_collision.collision_layer = 0
		update_configuration_warnings()
		return
	var terrain_visual := _content_node("Terrain/Mesh") as Node3D
	var terrain_collision := _content_node("Terrain/Collision") as StaticBody3D
	var has_surface_preview := Engine.is_editor_hint() and _editor_surface_preview != null
	var source := _editor_surface_preview if has_surface_preview else resolved_visual_surface()
	# Direct Terrain3D scenes only need a voxel projection when they also own a surface.
	if is_instance_valid(authored_terrain3d) and native_terrain == null \
		and source == null and terrain_visual == null and terrain_collision == null:
		if is_instance_valid(_visual_surface_projection):
			var previous_projection := _visual_surface_projection
			_visual_surface_projection = null
			remove_child(previous_projection)
			previous_projection.queue_free()
		update_configuration_warnings()
		return
	if not is_instance_valid(_visual_surface_projection):
		_visual_surface_projection = SurfaceProjection.new()
		_visual_surface_projection.name = "DerivedVoxelWorldSurface"
		add_child(_visual_surface_projection)
	var expected := _expected_world_surface_blocks()
	_visual_surface_projection.position = _editor_surface_origin if has_surface_preview else surface_origin
	_visual_surface_projection.call(
		"configure",
		source,
		imported_tile_size,
		expected,
		terrain_visual,
		use_visual_surface_physics or (Engine.is_editor_hint() and _editor_surface_preview != null),
		terrain_collision,
	)
	update_configuration_warnings()


func _expected_world_surface_blocks() -> Vector2i:
	if int(_stats.get("width", 0)) > 0 and int(_stats.get("height", 0)) > 0:
		return Vector2i(int(_stats.width), int(_stats.height))
	if authored_size_blocks.x > 0 and authored_size_blocks.y > 0:
		return authored_size_blocks
	# Inspector deserialization can ask before the saved extent is assigned.
	return Vector2i.ZERO


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var terrain := _editor_terrain_preview if Engine.is_editor_hint() and _editor_terrain_preview != null else compact_terrain
	if terrain != null:
		if visual_surface != null:
			warnings.append("У карты назначены два источника земли. Оставьте только компактную землю.")
		# The projection validates the whole Resource before it queues any tiles.
		# Godot asks for configuration warnings again as derived tile nodes appear;
		# scanning every column on each request would stall the 3D editor frame.
		# Keep trusting that successful projection after the final tile too: its
		# lifetime is not a validation boundary. Save still validates the draft.
		var projecting_validated_terrain: bool = _visual_surface_projection is EmberTerrainPilotProjection \
			and _visual_surface_projection.source == terrain \
			and _visual_surface_projection.document != null \
			and (Engine.is_editor_hint() or _visual_surface_projection.pending_tile_count() > 0)
		# The world editor creates its private draft only after validating the source.
		# Its brushes and Undo write bounded values; Save validates the full draft
		# again. Rechecking millions of columns for Godot's idle warning refresh
		# stalls the first frame after a stroke, even with no tiles left to build.
		var editing_validated_draft: bool = Engine.is_editor_hint() \
			and _editor_terrain_preview != null \
			and _editor_terrain_preview == terrain \
			and _visual_surface_projection is EmberTerrainPilotProjection \
			and _visual_surface_projection.source == terrain \
			and _visual_surface_projection.document != null
		if not projecting_validated_terrain and not editing_validated_draft:
			var validation_started := Time.get_ticks_usec() if editor_warning_timing_enabled else 0
			var validation_errors := terrain.validation_errors()
			if validation_started > 0:
				editor_warning_validation_count += 1
				editor_warning_validation_last_start_usec = validation_started
				editor_warning_validation_last_duration_usec = Time.get_ticks_usec() - validation_started
				editor_warning_validation_usec += editor_warning_validation_last_duration_usec
			warnings.append_array(PackedStringArray(validation_errors))
		var expected := _expected_world_surface_blocks()
		if expected != Vector2i.ZERO and (terrain.width != expected.x * TerrainResource.CELLS_PER_BLOCK or terrain.depth != expected.y * TerrainResource.CELLS_PER_BLOCK):
			warnings.append("Размер компактной земли не совпадает с размером карты: ожидается %dx%d ячеек." % [expected.x * TerrainResource.CELLS_PER_BLOCK,expected.y * TerrainResource.CELLS_PER_BLOCK])
		return warnings
	if visual_surface != null and not world_surface_matches_map():
		var expected := _expected_world_surface_blocks()
		warnings.append(
			"Visual Surface не совпадает с картой %s: ожидается %dx%d блоков и semanticOwner=%s."
			% [map_id, expected.x, expected.y, map_id]
		)
	if use_visual_surface_physics and authored_size_blocks == Vector2i.ZERO:
		warnings.append(
			"Physical Surface требует сохранённый authored_size_blocks, чтобы runtime не зависел от legacy map JSON."
		)
	return warnings


func _exit_tree() -> void:
	_native_grass_colors = null
	_solid_floor_started=false
	_native_floor_cover_ids.clear()
	_solid_floor_entries.clear();_solid_floor_buckets.clear();_solid_floor_wide.clear()
	_finish_packed_detail(true)
	_packed_object_index.clear()
	_packed_index_checked = false
	_packed_mesh_failures.clear()
	_restore_physics_activity()
	_finish_object_depth(true)
	_finish_object_far(true)
	_finish_object_lod(true)
	if get_tree().node_added.is_connected(_style_rim_node_added):
		get_tree().node_added.disconnect(_style_rim_node_added)

func _style_rim_node_added(node: Node) -> void:
	if node is GeometryInstance3D: _apply_style_rim_weak.call_deferred(weakref(node))
	if node.has_method("set_world_look") and node != _visual_surface_projection:
		_apply_added_world_look.call_deferred(weakref(node))


func _apply_added_world_look(reference: WeakRef) -> void:
	var node := reference.get_ref() as Node
	if is_instance_valid(node) and is_ancestor_of(node):
		if node is EmberVoxelProp:
			if not _queue_object_look(node):node.restore_object_detail(world_look)
			return
		node.set_world_look(world_look)
		if node.has_method("apply_voxel_light_settings"): node.apply_voxel_light_settings(self)

func _apply_style_rim_weak(reference: WeakRef) -> void:
	# Canvas may remove a transient preview before the deferred binding runs.
	var node:=reference.get_ref() as Node
	if is_instance_valid(node):_apply_style_rim_instance(node)

func refresh_style_rim() -> void:
	if not is_inside_tree(): return
	var scope := get_parent() if get_parent() != null else self
	_apply_style_rim_branch(scope)

func _apply_style_rim_branch(parent: Node) -> void:
	# Derived preview/projection meshes may be internal children.
	for child in parent.get_children(true):
		if child is EmberMapLoader and child!=self:continue
		if child is GeometryInstance3D:_apply_style_rim_instance(child)
		_apply_style_rim_branch(child)

func _apply_style_rim_instance(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree(): return
	var scope := get_parent() if get_parent() != null else self
	if not scope.is_ancestor_of(node): return
	var parent := node.get_parent()
	while parent != null and parent != scope:
		if parent is EmberMapLoader and parent != self: return
		parent = parent.get_parent()
	var visual := node as GeometryInstance3D
	var materials: Array[Material] = []
	if visual.material_override != null: materials.append(visual.material_override)
	elif visual is MeshInstance3D and visual.mesh != null:
		for index in visual.mesh.get_surface_count(): materials.append(visual.get_active_material(index))
	elif visual is MultiMeshInstance3D and visual.multimesh != null and visual.multimesh.mesh != null:
		for index in visual.multimesh.mesh.get_surface_count(): materials.append(visual.multimesh.mesh.surface_get_material(index))
	for material in materials:
		if material is ShaderMaterial and material.shader != null:
			var code: String = material.shader.code
			if code.contains("ember_compact_terrain_body.gdshaderinc") or code.contains("ember_stylized_rim.gdshaderinc") or code.contains("ember_painterly_light.gdshaderinc") or code.contains("ember_voxel_toon_body.gdshaderinc"):
				visual.set_instance_shader_parameter("ember_style_rim_master", compact_style_rim_enabled)
				return
