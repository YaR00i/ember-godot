extends Node3D
## Runtime compaction for the existing authored snow patches. The original
## physical ground remains the support; snow compresses toward it under a foot.
const Surface := preload("res://scripts/ember_surface_cover.gd")
const Detail := preload("res://scripts/ember_detail_scatter.gd")
const Preparation := preload("res://scripts/ember_detail_preparation.gd")
const RESOLUTION := 256
const MAX_GPU_PATCHES := 32
const MAX_BACKING_PATCHES := 128
const CACHE_DISTANCE_M := 12.0
const DENSE_DISTANCE_M := 8.0
const STAMP_SPAN_M := 0.44

var map: EmberMapLoader
var automatic_contacts := true
var _records := {}
var _visuals: Array[WeakRef] = []
var _feet := {}
var _foot_soles := {}
var _foot_forwards := {}
var _kernels := {}
var _planes := {}
var _press: ShaderMaterial
var _press_copy: ShaderMaterial
var _copy: BlitMaterial
var _gpu_count := 0
var _poll := 0.0
var contact_stamps := 0
var gpu_allocations := 0
var gpu_releases := 0
var _clock := 0
var _detail_priority_pending := true
var _object_version := 0
var _frame_us := PackedInt32Array()
var _frame_cursor := 0

static func ensure(owner_map: EmberMapLoader) -> Node3D:
	var runtime := owner_map.get_node_or_null("SnowRuntime")
	if runtime == null:
		runtime = load("res://scripts/ember_snow_runtime.gd").new()
		runtime.name = "SnowRuntime"
		runtime.map = owner_map
		owner_map.add_child(runtime, false, Node.INTERNAL_MODE_BACK)
	return runtime

func _ready() -> void:
	process_priority = 100
	_frame_us.resize(512)
	map.surface_object_changed.connect(_objects_changed)
	_press = ShaderMaterial.new();_press.shader=preload("res://shaders/ember_snow_press.gdshader")
	_press_copy=ShaderMaterial.new();_press_copy.shader=preload("res://shaders/ember_snow_press_copy.gdshader")
	_copy = BlitMaterial.new(); _copy.blend_mode = BlitMaterial.BLEND_MODE_DISABLED
	var world := map.get_parent()
	for node in world.find_children("*", "", true, false): _consider_visual(node)
	get_tree().node_added.connect(_consider_visual)

func _objects_changed(_change: Variant) -> void:
	_object_version+=1

func _consider_visual(node: Node) -> void:
	if node.has_method("_gait_contact_phase"):
		_visuals.append(weakref(node))

func register_patch(patch: Node3D, material: ShaderMaterial, apron: float) -> void:
	var id := patch.get_instance_id()
	var signature := hash([patch.density_mask, map._visual_surface_projection.column_revision()])
	var record: Dictionary = _records.get(id, {})
	if not record.is_empty() and record.signature != signature:
		_release(record)
		record = {}
	if record.is_empty():
		var width := Detail.PATCH_M * map.imported_tile_size
		record = {"patch": weakref(patch), "signature": signature, "cpu": null, "gpu": null,"scratch":null,
			"floor_image": null, "floor_texture": null, "building": false,
			"span": width * (1.0 + 2.0 * apron), "start": -width * apron,
			"center": width * 0.5, "material": material, "original": patch._folded_leaves.mesh,
			"last": 0, "dense": false,"object_version":-1,"candidates":[]}
		_records[id] = record
	else:
		record.material = material
		record.original = patch._folded_leaves.mesh
		record.dense = false
	_bind(record)

func _process(dt: float) -> void:
	var started:=Time.get_ticks_usec()
	_clock += 1
	if automatic_contacts:
		for reference in _visuals:
			var visual := reference.get_ref() as Node3D
			if is_instance_valid(visual) and visual.is_inside_tree() and visual.is_visible_in_tree(): _sample_feet(visual)
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.25
		_visuals = _visuals.filter(func(reference: WeakRef): return is_instance_valid(reference.get_ref()))
		_residency()
	_frame_us[_frame_cursor%512]=Time.get_ticks_usec()-started
	_frame_cursor+=1

func _under_foot(ankle: Vector3) -> Dictionary:
	var local:=map.to_local(ankle)/(Detail.PATCH_M*map.imported_tile_size)
	var address:=Vector2i(Vector2(local.x,local.z).floor())
	var patch:=get_tree().get_first_node_in_group(Detail.ground_cover_group(map.get_instance_id(),Surface.SNOW,address)) as Node3D
	if patch==null or not _records.has(patch.get_instance_id()):return {}
	var record:Dictionary=_records[patch.get_instance_id()]
	if record.object_version!=_object_version:
		var bounds:=patch.global_transform*AABB(Vector3(record.start,-10000,record.start),Vector3(record.span,20000,record.span))
		record.candidates=map._solid_floor_candidates(bounds)
		record.object_version=_object_version
	return map.surface_floor_sample_with_candidates(ankle,record.candidates)

func _sample_feet(visual: Node3D) -> void:
	var actor := visual.get("actor") as Node3D
	var skeleton := visual.get("skeleton") as Skeleton3D
	var indices: Array = visual.get("_gait_foot_bones")
	if not is_instance_valid(actor) or not is_instance_valid(skeleton) or indices.size() != 2: return
	var grounded := not actor is CharacterBody3D or (actor as CharacterBody3D).is_on_floor()
	if actor.get_parent() is EmberPartyFollowers:
		var leader := actor.get_parent().leader as CharacterBody3D
		if leader != null: grounded = leader.is_on_floor()
	var motion := visual.get("motion") as AnimationPlayer
	var clip := str(visual.get("current_motion"))
	var contact_phase: float = visual._gait_contact_phase(clip)
	var phase := -1.0
	if contact_phase >= 0.0 and motion != null and motion.current_animation_length > 0.0:
		phase = fposmod(motion.current_animation_position / motion.current_animation_length - contact_phase, 1.0)
	var avatar := visual.get("avatar") as Node3D
	var bones: Dictionary = avatar.get_meta("hoshi_bones", {}) if avatar != null else {}
	var unit: float = visual.get("unit")
	for side in 2:
		var key := Vector2i(visual.get_instance_id(), side)
		var stance := phase < 0.0 or fposmod(phase-side*0.5, 1.0) <= (0.46 if clip.begins_with("walk") else 0.25)
		if not grounded:
			_feet.erase(key)
			continue
		var ankle := skeleton.to_global(skeleton.get_bone_global_pose(indices[side]).origin)
		if Surface.painted_density_at(map,ankle,Surface.SNOW)<0.02:_feet.erase(key);continue
		var sample := _under_foot(ankle)
		if not sample.get("solid", false) or absf(ankle.y-sample.position.y-unit*0.09) > unit*0.16:
			_feet.erase(key)
			continue
		var forward := -actor.global_basis.z
		var toe_name := "LeftToes" if side == 0 else "RightToes"
		if bones.has(toe_name):
			forward = skeleton.to_global(skeleton.get_bone_global_pose(bones[toe_name]).origin)-ankle
		forward.y = 0.0
		if forward.length_squared() < 0.0001: forward = -actor.global_basis.z
		var point: Vector3 = sample.position
		var amount:=Surface.painted_density_at(map,point,Surface.SNOW)
		var depth:float=(Surface.snow_preview.x if Surface.snow_preview.x>0 else Surface.Snow.cover_depth_m)*unit*Surface.snow_mass(amount)
		var clearance:=skeleton.to_global(skeleton.get_bone_global_rest(indices[side]).origin).y-actor.global_position.y
		clearance=clampf(clearance,unit*0.02,unit*0.16)
		var terrain_weight:Vector2=visual.get("_terrain_step_weight") if visual.get("_terrain_step_weight")!=null else Vector2.ZERO
		if terrain_weight[side]>0.1:clearance=unit*0.09
		var sole:=ankle.y-clearance
		if amount<0.02 or (not stance and sole>point.y+depth):
			_feet.erase(key)
			continue
		var compression:=clampf((point.y+depth-sole)/maxf(depth,unit*0.01),0.0,1.0) if depth>unit*0.01 else (1.0 if stance else 0.0)
		# The planted sole bears weight. A passing foot brushes the upper snow.
		if not stance:compression=minf(compression,0.28)
		if compression<0.05:continue
		var previous: Vector3 = _feet.get(key, point+Vector3.UP*unit)
		if previous.distance_to(point) < unit*0.025 and absf(sole-float(_foot_soles.get(key,sole)))<unit*0.025 and Vector3(_foot_forwards.get(key,forward)).normalized().dot(forward.normalized())>0.98: continue
		var count := mini(8, maxi(1, ceili(previous.distance_to(point)/(unit*0.05)))) if _feet.has(key) else 1
		for step in count:
			apply_contact(previous.lerp(point, float(step+1)/count) if _feet.has(key) else point, forward.normalized(), side,compression)
		_feet[key] = point
		_foot_soles[key]=sole
		_foot_forwards[key]=forward

func apply_contact(point: Vector3, forward: Vector3, side := 0, compression := 1.0) -> int:
	var local := map.to_local(point) / (Detail.PATCH_M*map.imported_tile_size)
	var address := Vector2i(Vector2(local.x, local.z).floor())
	var count := 0
	for dz in range(-1,2):
		for dx in range(-1,2):
			var patch := get_tree().get_first_node_in_group(Detail.ground_cover_group(map.get_instance_id(),Surface.SNOW,address+Vector2i(dx,dz))) as Node3D
			if patch == null or not _records.has(patch.get_instance_id()): continue
			var record: Dictionary = _records[patch.get_instance_id()]
			var at := patch.to_local(point)
			var uv: Vector2 = (Vector2(at.x,at.z)-Vector2.ONE*record.start)/record.span
			var radius: float = STAMP_SPAN_M*map.imported_tile_size/record.span*0.5
			if uv.x < -radius or uv.y < -radius or uv.x > 1.0+radius or uv.y > 1.0+radius: continue
			var ground: Dictionary = map._visual_surface_projection.floor_surface_sample(point)
			# A bridge/rock above the terrain must not press through to the lower snow.
			if not ground.get("solid",false) or absf(ground.position.y-point.y) > map.imported_tile_size*0.10: continue
			if Surface.painted_density_at(map,point,Surface.SNOW) < 0.02: continue
			if record.cpu == null:
				record.cpu = Image.create(RESOLUTION,RESOLUTION,false,Image.FORMAT_RGBA8)
				record.cpu.fill(Color(0,0,0,0))
			if _distance(record) < CACHE_DISTANCE_M*map.imported_tile_size: _activate(record)
			var direction := patch.global_basis.inverse()*forward
			var bin := posmod(roundi(Vector2(direction.x,direction.z).angle()/TAU*32.0),32)
			var size := ceili(STAMP_SPAN_M*map.imported_tile_size/record.span*RESOLUTION)
			var kernel := _kernel(bin,side,size)
			var rect := Rect2i(Vector2i((uv*RESOLUTION-Vector2.ONE*size*0.5).floor()),Vector2i.ONE*size)
			_cpu_stamp(record.cpu,kernel.image,rect,compression)
			if record.gpu != null:
				var sources: Array[Texture2D]=[record.gpu,kernel.texture]
				var targets: Array[DrawableTexture2D]=[]
				record.scratch.blit_rect_multi(rect,sources,targets,Color(compression,compression,0,1),0,_press)
				record.gpu.blit_rect(rect,record.scratch,Color.WHITE,0,_press_copy)
			record.last = _clock
			count += 1
	contact_stamps += count
	return count

func _kernel(bin: int, side: int, size: int) -> Dictionary:
	var key := Vector3i(bin,side,size)
	if _kernels.has(key): return _kernels[key]
	var image := Image.create(size,size,false,Image.FORMAT_RGBA8)
	var angle := float(bin)/32.0*TAU
	var direction := Vector2.from_angle(angle)
	var tangent := Vector2(-direction.y,direction.x)
	for y in size:
		for x in size:
			var offset := ((Vector2(x,y)+Vector2.ONE*0.5)/size-Vector2.ONE*0.5)*STAMP_SPAN_M
			var p := Vector2(offset.dot(tangent)*(1.0 if side==0 else -1.0),offset.dot(direction))
			var heel := Vector2(p.x/0.055,(p.y+0.085)/0.075).length()
			var toe := Vector2((p.x+0.012)/0.083,(p.y-0.045)/0.115).length()
			var d := minf(heel,toe)
			var core := 1.0-smoothstep(0.80,1.08,d)
			var rim := smoothstep(0.95,1.13,d)*(1.0-smoothstep(1.13,1.50,d))*0.34
			image.set_pixel(x,y,Color(core,rim,0,1))
	var value := {"image":image,"texture":ImageTexture.create_from_image(image)}
	_kernels[key] = value
	return value

func _cpu_stamp(image: Image, kernel: Image, rect: Rect2i, compression: float) -> void:
	var clipped := rect.intersection(Rect2i(Vector2i.ZERO,Vector2i.ONE*RESOLUTION))
	for y in range(clipped.position.y,clipped.end.y):
		for x in range(clipped.position.x,clipped.end.x):
			var value := kernel.get_pixel(x-rect.position.x,y-rect.position.y)
			var old := image.get_pixel(x,y)
			image.set_pixel(x,y,Color(maxf(old.r,value.r*compression),maxf(old.g,value.g*compression),0,1))

func _distance(record: Dictionary) -> float:
	var patch := record.patch.get_ref() as Node3D
	var camera := get_viewport().get_camera_3d()
	if patch == null or camera == null: return INF
	var center := patch.to_global(Vector3(record.center,0,record.center))
	center.y = camera.global_position.y
	return center.distance_to(camera.global_position)

func _activate(record: Dictionary) -> void:
	if record.gpu == null:
		if _gpu_count >= MAX_GPU_PATCHES:
			var farthest: Dictionary = {}
			var distance := -1.0
			for other: Dictionary in _records.values():
				if other.gpu != null and _distance(other) > distance: farthest=other;distance=_distance(other)
			if _distance(record) >= distance: return
			if not farthest.is_empty(): _release(farthest)
		record.gpu = DrawableTexture2D.new()
		record.gpu.setup(RESOLUTION,RESOLUTION,DrawableTexture2D.DRAWABLE_FORMAT_RGBA8,Color(0,0,0,0),false)
		record.scratch=DrawableTexture2D.new()
		record.scratch.setup(RESOLUTION,RESOLUTION,DrawableTexture2D.DRAWABLE_FORMAT_RGBA8,Color(0,0,0,0),false)
		var upload:=ImageTexture.create_from_image(record.cpu)
		for texture in [record.gpu,record.scratch]: texture.blit_rect(Rect2i(Vector2i.ZERO,Vector2i.ONE*RESOLUTION),upload,Color.WHITE,0,_copy)
		_gpu_count+=1
		gpu_allocations += 1
	_bind(record)
	if not record.building and record.floor_image == null: _prepare_floor(record)
	_update_mesh(record)

func _bind(record: Dictionary) -> void:
	var material := record.material as ShaderMaterial
	material.set_shader_parameter("snow_pressure_enabled",record.gpu!=null)
	if record.gpu != null: material.set_shader_parameter("snow_pressure",record.gpu)

func _prepare_floor(record: Dictionary) -> void:
	record.building = true
	var patch := record.patch.get_ref() as Node3D
	if patch == null: record.building=false;return
	var projection := map._visual_surface_projection
	var preparation := Preparation.for_projection(projection)
	if not preparation.available():
		if not await preparation.wait_for_turn(self):record.building=false;return
	var image := Image.create(73,73,false,Image.FORMAT_RGBAF)
	var chunk_started:=Time.get_ticks_usec()
	for y in 73:
		for x in 73:
			var p: Vector2 = Vector2.ONE*record.start+Vector2(x,y)/72.0*record.span
			var hit: Dictionary = projection.floor_surface_sample(patch.to_global(Vector3(p.x,0,p.y)))
			image.set_pixel(x,y,Color(patch.to_local(hit.position).y+0.035 if hit.get("solid",false) else 0,1 if hit.get("solid",false) else 0,0,1))
		if y%4 == 3:
			preparation.finish_detail(chunk_started)
			await get_tree().process_frame
			if not is_instance_valid(patch) or not patch.is_inside_tree(): record.building=false;return
			if not _records.has(patch.get_instance_id()) or _records[patch.get_instance_id()].signature!=record.signature:record.building=false;return
			if not preparation.available():
				if not await preparation.wait_for_turn(self):record.building=false;return
			chunk_started=Time.get_ticks_usec()
	record.floor_image = image
	record.building = false
	_update_mesh(record)

func _update_mesh(record: Dictionary) -> void:
	var patch := record.patch.get_ref() as Node3D
	if patch == null or not is_instance_valid(patch._folded_leaves): return
	var dense := record.gpu!=null and record.floor_image!=null and _distance(record)<DENSE_DISTANCE_M*map.imported_tile_size
	if dense:
		if record.floor_texture == null: record.floor_texture=ImageTexture.create_from_image(record.floor_image)
		if not _planes.has(record.span):
			var plane := PlaneMesh.new();plane.size=Vector2.ONE*record.span;plane.subdivide_width=191;plane.subdivide_depth=191
			_planes[record.span]=plane
		patch._folded_leaves.mesh = _planes[record.span]
		record.material.set_shader_parameter("snow_floor",record.floor_texture)
		record.material.set_shader_parameter("snow_grid_center",Vector2.ONE*record.center)
		record.material.set_shader_parameter("snow_grid_span",record.span)
	elif record.dense:
		patch._folded_leaves.mesh=record.original
	record.material.set_shader_parameter("snow_grid_mesh",dense)
	patch._folded_leaves.extra_cull_margin=map.imported_tile_size*0.65
	record.dense=dense

func _release(record: Dictionary) -> void:
	if record.gpu==null and record.floor_texture==null and not record.dense:return
	if record.gpu != null: gpu_releases+=1;_gpu_count-=1
	record.gpu=null;record.scratch=null;record.floor_texture=null
	record.material.set_shader_parameter("snow_pressure",null)
	record.material.set_shader_parameter("snow_pressure_enabled",false)
	_update_mesh(record)

func release_render_cache() -> void:
	for record: Dictionary in _records.values(): _release(record)

func _residency() -> void:
	var backing: Array[Dictionary] = []
	var nearby: Array[Dictionary] = []
	for id in _records.keys():
		var record: Dictionary = _records[id]
		var patch := record.patch.get_ref() as Node3D
		if not is_instance_valid(patch) or not patch.is_inside_tree():
			_release(record);_records.erase(id);continue
		if record.cpu == null: continue
		backing.append(record)
		if _distance(record) < CACHE_DISTANCE_M*map.imported_tile_size: nearby.append(record)
		else: _release(record)
	if backing.size()>MAX_BACKING_PATCHES:
		backing.sort_custom(func(a: Dictionary,b: Dictionary): return a.last<b.last)
		for i in backing.size()-MAX_BACKING_PATCHES:
			_release(backing[i]);backing[i].cpu=null;backing[i].floor_image=null
	nearby.sort_custom(func(a: Dictionary,b: Dictionary): return _distance(a)<_distance(b))
	# Select the resident set before allocating; oversubscription must not churn
	# textures every quarter second when the camera remains still.
	for i in nearby.size():
		if i<MAX_GPU_PATCHES and nearby[i].cpu!=null: _activate(nearby[i])
		else: _release(nearby[i])

func stats() -> Dictionary:
	var gpu := 0
	var cpu_bytes := 0
	for record: Dictionary in _records.values():
		if record.gpu!=null: gpu+=1
		if record.cpu!=null: cpu_bytes+=record.cpu.get_data_size()
		if record.floor_image!=null: cpu_bytes+=record.floor_image.get_data_size()
	var times:=_frame_us.slice(0,mini(512,_frame_cursor));times.sort()
	var timing:=Vector3.ZERO
	if not times.is_empty():timing=Vector3(times[int((times.size()-1)*0.95)],times[int((times.size()-1)*0.99)],times[-1])/1000.0
	return {"gpu_patches":gpu,"gpu_pressure_bytes":gpu*RESOLUTION*RESOLUTION*8,"cpu_bytes":cpu_bytes,"frame_cpu_p95_p99_max_ms":timing,
		"stamps":contact_stamps,"allocations":gpu_allocations,"releases":gpu_releases}
