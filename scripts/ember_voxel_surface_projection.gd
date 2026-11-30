@tool
extends Node3D
## Derived, frame-budgeted projection of one EmberVoxelModelResource.
## The Resource remains the only source. World scenes may opt into derived
## collision/navigation; battle scenes keep using the same visual-only renderer.

signal projection_completed

const DEFAULT_CHUNK_SIZE := 16
const PHYSICS_CHUNK_SIZE := 64
const MAX_CHUNKS_PER_FRAME := 12
const REBUILD_BUDGET_USEC := 4000
const SurfaceMaterials = preload("res://scripts/ember_voxel_surface_materials.gd")
const SurfaceMesher = preload("res://scripts/ember_voxel_surface_mesher.gd")
const SurfacePhysics = preload("res://scripts/ember_voxel_surface_physics.gd")
const NativeMesher = preload("res://scripts/ember_voxel_native_mesher.gd")
const Heightfield = preload("res://scripts/ember_voxel_heightfield.gd")
const Solid = preload("res://scripts/ember_voxel_solid_surface.gd")
class ObjectLookJob extends RefCounted:
	var source:EmberVoxelModelResource
	var model:Dictionary
	var pulls:PackedFloat32Array
	var result:Dictionary
	var revision:int
	var task_id:int
	var shadow:ArrayMesh
	func run()->void:
		result=Solid.look_geometry(model,pulls)
		if source.emissive_casts_light and not source.emissive_suppress_host_shadow:shadow=EmberVoxelPrefab._body_mesh(source.model_id,{},model,1.0/source.normalized_density(),source.grid_size())
static var _retired_object_tasks:Array[int]=[]
var _object_owner:EmberVoxelProp
var _object_visual:EmberVoxelProp
var _object_job:ObjectLookJob
var _object_revision:=0
var _object_pending:=false
var _object_supported:=true
var object_frame:Callable

var chunk_size := DEFAULT_CHUNK_SIZE
var _surface: EmberVoxelModelResource
var _fallback_visual: Node3D
var _fallback_collision: StaticBody3D
var _fallback_collision_layer := 1
var _physics_enabled := false
var _expected_blocks := Vector2i.ZERO
var _chunks: Dictionary = {}
var _collision_chunks: Dictionary = {}
var _pending: Array[Vector2i] = []
var _physics_pending: Array[Vector2i] = []
var _physics_live := false
var _completion_emitted := false
var _solid_height_cache := PackedInt32Array()
var _building_solid_heights := PackedInt32Array()
var _navigation_grid_cache: Dictionary = {}
var _water_height_cache: Dictionary = {}
var _water_revision := 0
var _native_mesher: RefCounted
var _heightfield_task_id := -1
var _heightfield_task_output: Dictionary = {}
var _heightfield_generation := 0
var _heightfield_task_generation := -1
var _heightfield_restart_requested := false
var _regional_notification := false
var _pending_height_columns := {}
var editor_hide_water := false
var _hidden_water_material: StandardMaterial3D
var _style_rim_material: ShaderMaterial
# Null outside an explicitly recorded editor session; runtime has no trace work.
var editor_diagnostic_sink: RefCounted


func _init() -> void:
	_native_mesher = NativeMesher.new()


func _enter_tree() -> void:
	add_to_group(&"ember_water_surface_projection")
	if _surface!=null:
		if not _surface.changed.is_connected(_on_surface_changed):_surface.changed.connect(_on_surface_changed)
		if not _surface.geometry_changed.is_connected(_on_geometry_changed):_surface.geometry_changed.connect(_on_geometry_changed)
		_begin_rebuild(true)


func configure(
	next_surface: EmberVoxelModelResource,
	block_scale: float,
	expected_blocks: Vector2i,
	fallback_visual: Node3D,
	enable_physics := false,
	fallback_collision: StaticBody3D = null,
) -> void:
	var scale_value := maxf(0.001, block_scale)
	var configuration_changed := (
		not is_equal_approx(scale.x, scale_value)
		or expected_blocks != _expected_blocks
		or fallback_visual != _fallback_visual
		or enable_physics != _physics_enabled
		or fallback_collision != _fallback_collision
	)
	var source_changed := next_surface != _surface
	if not source_changed and not configuration_changed:
		return
	if _surface != null and _surface.changed.is_connected(_on_surface_changed):
		_surface.changed.disconnect(_on_surface_changed)
	if _surface != null and _surface.geometry_changed.is_connected(_on_geometry_changed):
		_surface.geometry_changed.disconnect(_on_geometry_changed)
	_surface = next_surface
	_expected_blocks = expected_blocks
	_fallback_visual = fallback_visual
	_physics_enabled = enable_physics
	if fallback_collision != _fallback_collision:
		if is_instance_valid(_fallback_collision):
			_fallback_collision.visible = true
			_fallback_collision.collision_layer = _fallback_collision_layer
		_fallback_collision = fallback_collision
		if _fallback_collision != null and _fallback_collision.collision_layer != 0:
			_fallback_collision_layer = _fallback_collision.collision_layer
	scale = Vector3.ONE * scale_value
	if _surface != null:
		_surface.changed.connect(_on_surface_changed)
		_surface.geometry_changed.connect(_on_geometry_changed)
	refresh_style_rim_materials()
	_begin_rebuild(not source_changed and not _chunks.is_empty())


func surface() -> EmberVoxelModelResource:
	return _surface


func refresh_geometry() -> void:
	# configure intentionally ignores the same Resource. Explicit editor refresh
	# must invalidate derived chunks even though canonical data did not change.
	if _surface != null:
		_begin_rebuild(true)

func set_editor_water_hidden(hidden: bool) -> void:
	editor_hide_water = hidden
	for visual in _chunks.values():
		_apply_editor_materials(visual)

func _apply_editor_materials(visual: MeshInstance3D) -> void:
	if visual.mesh == null:
		return
	if _hidden_water_material == null:
		_hidden_water_material = StandardMaterial3D.new()
		_hidden_water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hidden_water_material.albedo_color = Color(0, 0, 0, 0)
		_hidden_water_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for index in visual.mesh.get_surface_count():
		var surface_name: StringName = (visual.mesh as ArrayMesh).surface_get_name(index)
		var surface_material: Material = null
		var is_water := surface_name in ["water", "water_foam"]
		if is_water and editor_hide_water:
			surface_material = _hidden_water_material
		elif not is_water:
			surface_material = _style_rim_material
		visual.set_surface_override_material(index, surface_material)

func refresh_style_rim_materials() -> void:
	_style_rim_material=null
	if _surface!=null and _surface.material.get("object_surface",{}).has("style_rim"):
		_style_rim_material=SurfaceMaterials.opaque_material().duplicate() as ShaderMaterial
		preload("res://scripts/ember_voxel_material_profiles.gd").apply_rim(_style_rim_material,_surface.material)
	for visual: MeshInstance3D in _chunks.values():_apply_editor_materials(visual)

func _on_geometry_changed(indices: PackedInt32Array) -> void:
	_regional_notification = true
	refresh_indices(indices)

func refresh_indices(indices: PackedInt32Array) -> void:
	if _object_owner!=null:
		_object_supported=true;_begin_rebuild(true);return
	if indices.is_empty():
		_begin_rebuild(true)
		return
	if not _surface_is_valid():
		return
	_water_height_cache.clear()
	_water_revision += 1
	_completion_emitted = false
	var size := _surface.grid_size()
	var columns := {}
	for index in indices:
		if index < 0 or index >= _surface.voxels.size():
			continue
		columns[Vector2i(index % size.x, (int(float(index) / size.x)) % size.z)] = true
	var dirty := {}
	var physics_dirty := {}
	for cell in columns:
		for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset
			if next.x >= 0 and next.y >= 0 and next.x < size.x and next.y < size.z:
				dirty[Vector2i(int(float(next.x) / chunk_size), int(float(next.y) / chunk_size))] = true
				physics_dirty[Vector2i(int(float(next.x) / PHYSICS_CHUNK_SIZE), int(float(next.y) / PHYSICS_CHUNK_SIZE))] = true
	for chunk in dirty:
		if chunk not in _pending:
			_pending.append(chunk)
		if editor_diagnostic_sink != null: editor_diagnostic_sink.visual_dirty(chunk,_pending.size())
	# Initial imports retain their existing full asynchronous heightfield job.
	# Completed projections resample only the edited columns, not the dense map.
	if _physics_enabled and _surface.physical:
		if _heightfield_task_id >= 0:
			for cell in columns: _pending_height_columns[cell] = true
		else:
			if _building_solid_heights.size() != size.x * size.z and _solid_height_cache.size() == size.x * size.z:
				_building_solid_heights = _solid_height_cache.duplicate()
			if _building_solid_heights.size() == size.x * size.z:
				for cell in columns:
					_building_solid_heights[cell.x + cell.y * size.x] = SurfacePhysics.solid_height_at(_surface, cell)
				for chunk in physics_dirty:
					if chunk not in _physics_pending: _physics_pending.append(chunk)
					if editor_diagnostic_sink != null: editor_diagnostic_sink.physics_dirty(chunk,_physics_pending.size())
		_navigation_grid_cache.clear()


func pending_chunk_count() -> int:
	if _object_owner!=null and _object_supported:return int(_object_pending or _object_job!=null)
	return _pending.size()


func rendered_chunk_count() -> int:
	if _object_owner!=null and _object_supported:return int(is_instance_valid(_object_visual))
	return _chunks.size()


func pending_physics_chunk_count() -> int:
	return _physics_pending.size() + (1 if _heightfield_task_id >= 0 else 0)


func collision_chunk_count() -> int:
	return _collision_chunks.size()


func physics_is_ready() -> bool:
	if _object_owner!=null and _object_supported:return is_projection_complete() and _object_visual.has_node("Collision/Shape")
	return (
		_physics_enabled and _surface_is_valid() and _heightfield_task_id < 0
		and _physics_pending.is_empty()
		and not _collision_chunks.is_empty() and _physics_live
	)


func is_projection_complete() -> bool:
	if _object_owner!=null and _object_supported:return not _object_pending and _object_job==null and is_instance_valid(_object_visual)
	return (
		_surface_is_valid() and _pending.is_empty()
		and (
			not _physics_enabled
			or (_heightfield_task_id < 0 and _physics_pending.is_empty())
		)
	)


func floor_surface_sample(global_point: Vector3) -> Dictionary:
	if is_instance_valid(_object_visual):return _object_visual.surface_floor_sample(global_point)
	if not _surface_is_valid():
		return {"solid": false}
	var local_point := to_local(global_point)
	var density := _surface.normalized_density()
	var cell := Vector2i(
		floori(local_point.x * float(density)),
		floori(local_point.z * float(density)),
	)
	var size := _surface.grid_size()
	var height := -1
	if (
		cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.z
		and _solid_height_cache.size() == size.x * size.z
	):
		height = _solid_height_cache[cell.x + cell.y * size.x]
	else:
		height = SurfacePhysics.solid_height_at(_surface, cell)
	if height < 0:
		return {"solid": false, "cell": cell}
	return {
		"solid": true,
		"cell": cell,
		"height_voxel": height,
		"position": to_global(Vector3(
			local_point.x,
			float(height + 1) / float(density),
			local_point.z,
		)),
	}


func navigation_path(
	global_start: Vector3,
	global_goal: Vector3,
	max_step_voxels := 4,
) -> PackedVector3Array:
	var result := PackedVector3Array()
	if not _surface_is_valid():
		return result
	var local_start := to_local(global_start)
	var local_goal := to_local(global_goal)
	var start := Vector2i(floori(local_start.x), floori(local_start.z))
	var goal := Vector2i(floori(local_goal.x), floori(local_goal.z))
	var grid := _navigation_grid_cache
	if grid.is_empty():
		grid = SurfacePhysics.navigation_grid(_surface)
	var blocks: Array[Vector2i] = SurfacePhysics.find_block_path_from_grid(
		grid, start, goal, max_step_voxels
	)
	if blocks.is_empty():
		return result
	var width := int(grid.get("width", 0))
	var heights: PackedInt32Array = grid.get("heights", PackedInt32Array())
	var density := _surface.normalized_density()
	for block in blocks:
		var height := heights[block.x + block.y * width]
		result.append(to_global(Vector3(
			float(block.x) + 0.5,
			float(height + 1) / float(density),
			float(block.y) + 0.5,
		)))
	return result


func water_surface_sample(global_point: Vector3) -> Dictionary:
	## Converts one world-space footprint into the canonical X/Z water column.
	## Consumers never duplicate fill-height or overlay-mask interpretation.
	if not _surface_is_valid():
		return {"wet": false}
	var local_point := to_local(global_point)
	var density := _surface.normalized_density()
	var cell := Vector2i(
		floori(local_point.x * float(density)),
		floori(local_point.z * float(density)),
	)
	var origin := to_global(Vector3.ZERO)
	var block_world_size := origin.distance_to(to_global(Vector3.RIGHT))
	var size := _surface.grid_size()
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.z:
		return {"wet": false, "cell": cell, "block_world_size": block_world_size}
	if not _water_height_cache.has(cell):
		_water_height_cache[cell] = SurfaceMesher.water_height_at(_surface, cell)
	var height := int(_water_height_cache[cell])
	if height < 0:
		return {"wet": false, "cell": cell, "block_world_size": block_world_size}
	var local_surface := Vector3(
		local_point.x,
		(float(height + 1) + 0.085) / float(density),
		local_point.z,
	)
	return {
		"wet": true,
		"cell": cell,
		"position": to_global(local_surface),
		"block_world_size": block_world_size,
	}


func water_revision() -> int:
	return _water_revision


func rebuild(preserve_existing := true) -> void:
	_begin_rebuild(preserve_existing)


func drain_next_chunk() -> bool:
	if _pending.is_empty() or not _surface_is_valid():
		return false
	var chunk: Vector2i = _pending.pop_front()
	var size := _surface.grid_size()
	var region_min := Vector3i(chunk.x * chunk_size, 0, chunk.y * chunk_size)
	var region_size := Vector3i(
		mini(chunk_size, size.x - region_min.x),
		size.y,
		mini(chunk_size, size.z - region_min.z),
	)
	var voxel_size := 1.0 / float(_surface.normalized_density())
	var opaque := SurfaceMaterials.opaque_material()
	var transparent := SurfaceMaterials.water_material()
	var foam := SurfaceMaterials.foam_material()
	var traced := editor_diagnostic_sink != null
	var native_ready := _native_mesher != null and NativeMesher.available()
	var adapter_started := Time.get_ticks_usec() if traced else 0
	var native_projection: Dictionary = (
		_native_mesher.build_surface_region(
			_surface,
			region_min,
			region_size,
			voxel_size,
			opaque,
			transparent,
		)
		if native_ready
		else {}
	)
	var adapter_usec := Time.get_ticks_usec()-adapter_started if traced and native_ready else 0
	var mesh := native_projection.get("mesh") as Mesh
	var stock_usec := 0
	if mesh == null:
		var stock_started := Time.get_ticks_usec() if traced else 0
		mesh = SurfaceMesher.build_region(
			_surface, region_min, region_size, voxel_size
		)
		if traced: stock_usec = Time.get_ticks_usec()-stock_started
		native_projection = {"position": Vector3.ZERO, "scale": Vector3.ONE}
	var assignment_started := Time.get_ticks_usec() if traced else 0
	var visual := _chunks.get(chunk) as MeshInstance3D
	if mesh.get_surface_count() > 0:
		if visual == null:
			visual = MeshInstance3D.new()
			visual.name = "SurfaceChunk_%d_%d" % [chunk.x, chunk.y]
			add_child(visual)
			_chunks[chunk] = visual
		for surface_index in mesh.get_surface_count():
			var surface_name: StringName = mesh.surface_get_name(surface_index)
			mesh.surface_set_material(
				surface_index,
				transparent if surface_name == "water"
				else foam if surface_name == "water_foam"
				else opaque,
			)
		visual.position = native_projection.get("position", Vector3.ZERO)
		visual.scale = native_projection.get("scale", Vector3.ONE)
		visual.mesh = mesh
		_apply_editor_materials(visual)
	elif visual != null:
		remove_child(visual)
		visual.queue_free()
		_chunks.erase(chunk)
	if traced:
		editor_diagnostic_sink.visual_rebuilt(chunk,"native" if stock_usec == 0 and native_projection.has("mesh") else "stock","" if native_projection.has("mesh") else "native_unavailable" if not native_ready else "adapter_returned_no_mesh",adapter_usec,stock_usec,Time.get_ticks_usec()-assignment_started,_pending.size())
	if _pending.is_empty():
		_set_fallback_visible(false)
	_finish_if_ready()
	return true


func drain_next_physics_chunk(wait_for_heightfield := true) -> bool:
	_consume_heightfield_task(wait_for_heightfield)
	if _physics_pending.is_empty() or not _surface_is_valid() or not _physics_enabled:
		return false
	var chunk: Vector2i = _physics_pending.pop_front()
	var physics_started := Time.get_ticks_usec() if editor_diagnostic_sink != null else 0
	var size := _surface.grid_size()
	var region_min := Vector3i(chunk.x * PHYSICS_CHUNK_SIZE, 0, chunk.y * PHYSICS_CHUNK_SIZE)
	var region_size := Vector3i(
		mini(PHYSICS_CHUNK_SIZE, size.x - region_min.x),
		size.y,
		mini(PHYSICS_CHUNK_SIZE, size.z - region_min.z),
	)
	var collision_result := SurfacePhysics.build_collision_region_result(
		_surface,
		region_min,
		region_size,
		1.0 / float(_surface.normalized_density()),
		_building_solid_heights,
	)
	var mesh := collision_result.get("mesh", ArrayMesh.new()) as ArrayMesh
	var height_start: Vector2i = collision_result.get("start", Vector2i.ZERO)
	var height_extent: Vector2i = collision_result.get("extent", Vector2i.ZERO)
	var region_heights: PackedInt32Array = collision_result.get(
		"heights", PackedInt32Array()
	)
	if (
		_building_solid_heights.size() == size.x * size.z
		and region_heights.size() == height_extent.x * height_extent.y
	):
		for local_z in height_extent.y:
			for local_x in height_extent.x:
				_building_solid_heights[
					height_start.x + local_x + (height_start.y + local_z) * size.x
				] = region_heights[local_x + local_z * height_extent.x]
	var body := _collision_chunks.get(chunk) as StaticBody3D
	if mesh.get_surface_count() > 0:
		if body == null:
			body = StaticBody3D.new()
			body.name = "SurfaceCollision_%d_%d" % [chunk.x, chunk.y]
			body.add_to_group("ember_battle_walkable")
			body.collision_mask = 0
			body.collision_layer = 1 if _physics_live else 0
			var shape := CollisionShape3D.new()
			shape.name = "Shape"
			body.add_child(shape)
			add_child(body)
			_collision_chunks[chunk] = body
		var collision_shape := body.get_node("Shape") as CollisionShape3D
		var concave := mesh.create_trimesh_shape() as ConcavePolygonShape3D
		if concave != null:
			# Heightfield walls are gameplay boundaries from either side; enabling
			# backfaces also keeps ray/floor queries independent of winding.
			concave.backface_collision = true
		collision_shape.shape = concave
	elif body != null:
		remove_child(body)
		body.queue_free()
		_collision_chunks.erase(chunk)
	if _physics_pending.is_empty():
		if not _collision_chunks.is_empty():
			_solid_height_cache = _building_solid_heights
			_building_solid_heights = PackedInt32Array()
			_navigation_grid_cache = SurfacePhysics.navigation_grid_from_solid_heights(
				_surface, _solid_height_cache
			)
			_physics_live = true
			for collision in _collision_chunks.values():
				(collision as StaticBody3D).collision_layer = 1
			_set_fallback_collision_active(false)
		else:
			_solid_height_cache = _building_solid_heights
			_building_solid_heights = PackedInt32Array()
			_navigation_grid_cache.clear()
			_physics_live = false
			_set_fallback_collision_active(true)
	_finish_if_ready()
	if editor_diagnostic_sink != null: editor_diagnostic_sink.physics_rebuilt(chunk,Time.get_ticks_usec()-physics_started,_physics_pending.size())
	return true


func clear_projection() -> void:
	_pending_height_columns.clear()
	_heightfield_generation += 1
	_heightfield_restart_requested = false
	_water_height_cache.clear()
	_water_revision += 1
	_pending.clear()
	_physics_pending.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_chunks.clear()
	_collision_chunks.clear()
	_physics_live = false
	_solid_height_cache = PackedInt32Array()
	_building_solid_heights = PackedInt32Array()
	_navigation_grid_cache.clear()
	visible = false
	_set_fallback_visible(true)
	_set_fallback_collision_active(true)


static func poll_retired_object_tasks()->void:
	for id in _retired_object_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(id):WorkerThreadPool.wait_for_task_completion(id);_retired_object_tasks.erase(id)

func _process(_delta: float) -> void:
	poll_retired_object_tasks()
	if _object_owner!=null and _object_supported:
		_drain_object_preview();return
	# A 24x24 map at the canonical 16-art-voxel density contains 576 small
	# chunks. One chunk per frame left the player's area on legacy terrain for
	# several seconds. Drain several cheap chunks, but stop at a wall-clock
	# budget so large edits never turn back into a single-frame remesh freeze.
	var started_at := Time.get_ticks_usec()
	var drained := 0
	# Physical chunks are coarser (4x4 gameplay blocks), so one early chunk per
	# frame advances collision without starving the visual queue.
	if _heightfield_task_id >= 0 or not _physics_pending.is_empty():
		drain_next_physics_chunk(false)
	while (
		drained < MAX_CHUNKS_PER_FRAME
		and not _pending.is_empty()
		and (drained == 0 or Time.get_ticks_usec() - started_at < REBUILD_BUDGET_USEC)
	):
		drain_next_chunk()
		drained += 1


func object_presentation_pending()->bool:
	return _object_owner!=null and _object_supported and not is_instance_valid(_object_visual)

func _restore_object_physics()->void:
	if not is_instance_valid(_object_owner):return
	if _object_owner.authoring_preview!=null and _object_owner.authoring_preview.get_ref()==_object_visual:
		_object_owner.authoring_preview=null;_object_owner._invalidate_floor_faces()
		var body:=_object_owner.get_node_or_null("Collision") as StaticBody3D
		if body!=null:PhysicsServer3D.body_set_collision_layer(body.get_rid(),body.collision_layer)

func _drain_object_preview()->void:
	if is_instance_valid(_object_visual) and (_object_owner.authoring_preview==null or _object_owner.authoring_preview.get_ref()!=_object_visual):_activate_object_physics()
	if is_instance_valid(_object_visual) and _object_visual._world_look!=_object_owner._world_look:
		_object_visual.set_world_look(_object_owner._world_look)
	if _object_job!=null and WorkerThreadPool.is_task_completed(_object_job.task_id):
		WorkerThreadPool.wait_for_task_completion(_object_job.task_id)
		var completed_job:=_object_job;_object_job=null
		if completed_job.revision==_object_revision:
			if completed_job.result.is_empty():
				# Unowned additions use the same ordinary voxel fallback as publication.
				_restore_object_physics()
				if is_instance_valid(_object_visual):_object_visual.free();_object_visual=null
				_object_supported=false;_object_pending=false;_begin_rebuild(true);return
			var meshes:=Solid.look_meshes(completed_job.model,completed_job.result)
			if object_frame.is_valid():global_transform=object_frame.call()
			var next:=EmberVoxelPrefab.preview_from_looks(completed_job.source,meshes,_object_owner.block_world_size,completed_job.shadow)
			var original:=_object_owner.get_node_or_null("Mesh") as MeshInstance3D
			if original!=null:
				next.get_node("Mesh").layers=original.layers;next.get_node("Mesh").cast_shadow=original.cast_shadow
			add_child(next,false,Node.INTERNAL_MODE_BACK)
			next.set_world_look(_object_owner._world_look)
			if is_instance_valid(_object_visual):_object_visual.free()
			for chunk in _chunks.values():chunk.free()
			_chunks.clear();_pending.clear();_object_visual=next;_object_pending=false
			_activate_object_physics()
			_finish_if_ready()
	if _object_job==null and _object_pending:
		var job:=ObjectLookJob.new();job.source=_surface.duplicate_model();job.revision=_object_revision
		job.model=job.source.to_definition(true).model
		job.pulls=Solid.living_pulls(PackedStringArray(job.source.solid_surface.material_ids))
		_object_job=job;job.task_id=WorkerThreadPool.add_task(job.run,false,"Canvas object looks")

func _activate_object_physics()->void:
	_object_owner.authoring_preview=weakref(_object_visual);_object_owner._invalidate_floor_faces()
	var body:=_object_owner.get_node_or_null("Collision") as StaticBody3D
	if body!=null:
		var derived:=_object_visual.get_node_or_null("Collision") as StaticBody3D
		if derived!=null:derived.collision_layer=body.collision_layer;derived.collision_mask=body.collision_mask
		PhysicsServer3D.body_set_collision_layer(body.get_rid(),0)

func _exit_tree() -> void:
	if _object_job!=null:_retired_object_tasks.append(_object_job.task_id);_object_job=null
	_restore_object_physics()
	if _surface != null and _surface.changed.is_connected(_on_surface_changed):
		_surface.changed.disconnect(_on_surface_changed)
	if _surface != null and _surface.geometry_changed.is_connected(_on_geometry_changed):
		_surface.geometry_changed.disconnect(_on_geometry_changed)


func _on_surface_changed() -> void:
	if _regional_notification:
		_regional_notification = false
		return
	_begin_rebuild(true)


func _begin_rebuild(preserve_existing := false) -> void:
	if _surface!=null and not _surface.solid_surface.is_empty() and get_parent() is EmberVoxelProp:
		_object_owner=get_parent()
		if _object_supported:
			_object_revision+=1;_object_pending=true;_completion_emitted=false;visible=true
			return
	_pending_height_columns.clear()
	_heightfield_generation += 1
	_heightfield_restart_requested = false
	_water_height_cache.clear()
	_water_revision += 1
	_pending.clear()
	_physics_pending.clear()
	_completion_emitted = false
	if not preserve_existing:
		for child in get_children():
			remove_child(child)
			child.queue_free()
		_chunks.clear()
		_collision_chunks.clear()
		_physics_live = false
		_solid_height_cache = PackedInt32Array()
		_navigation_grid_cache.clear()
	if not _surface_is_valid():
		for collision in _collision_chunks.values():
			var body := collision as StaticBody3D
			if body != null:
				body.collision_layer = 0
		_physics_live = false
		_solid_height_cache = PackedInt32Array()
		_building_solid_heights = PackedInt32Array()
		_navigation_grid_cache.clear()
		visible = false
		_set_fallback_visible(true)
		_set_fallback_collision_active(true)
		return
	visible = true
	var size := _surface.grid_size()
	var count_x := ceili(float(size.x) / float(chunk_size))
	var count_z := ceili(float(size.z) / float(chunk_size))
	for z in count_z:
		for x in count_x:
			_pending.append(Vector2i(x, z))
	if _physics_enabled and _surface.physical:
		_building_solid_heights = PackedInt32Array()
		if _heightfield_task_id >= 0:
			_heightfield_restart_requested = true
		else:
			_start_heightfield_task()
	else:
		for collision in _collision_chunks.values():
			var body := collision as StaticBody3D
			if body != null:
				remove_child(body)
				body.queue_free()
		_collision_chunks.clear()
		_physics_live = false
		_solid_height_cache = PackedInt32Array()
		_building_solid_heights = PackedInt32Array()
		_navigation_grid_cache.clear()
		_set_fallback_collision_active(true)
	# Never flash an empty scene. Existing chunks remain visible during refresh;
	# otherwise the semantic fallback stays until the first exact pass completes.
	_set_fallback_visible(not preserve_existing or _chunks.is_empty())
	if _physics_enabled:
		_set_fallback_collision_active(not preserve_existing or _collision_chunks.is_empty())


func _start_heightfield_task() -> void:
	if not _surface_is_valid() or not _physics_enabled or not _surface.physical:
		return
	var size := _surface.grid_size()
	_heightfield_task_output = {}
	_heightfield_task_generation = _heightfield_generation
	# The worker receives an isolated immutable snapshot. Surface edits can then
	# continue safely; a stale result is discarded and rebuilt from the latest bytes.
	var values := _surface.voxels.duplicate()
	_heightfield_task_id = WorkerThreadPool.add_task(
		Heightfield.build_column_heights_into.bind(
			values, size, _surface.palette.size() - 1, _heightfield_task_output
		),
		false,
		"Ember Surface heightfield",
	)


func _consume_heightfield_task(wait_for_result: bool) -> bool:
	if _heightfield_task_id < 0:
		return false
	if not wait_for_result and not WorkerThreadPool.is_task_completed(_heightfield_task_id):
		return false
	var wait_error := WorkerThreadPool.wait_for_task_completion(_heightfield_task_id)
	var task_generation := _heightfield_task_generation
	var output := _heightfield_task_output
	_heightfield_task_id = -1
	_heightfield_task_generation = -1
	_heightfield_task_output = {}
	var restart := _heightfield_restart_requested
	_heightfield_restart_requested = false
	if (
		wait_error != OK
		or task_generation != _heightfield_generation
		or not _surface_is_valid()
		or not _physics_enabled
		or not _surface.physical
	):
		if restart and _surface_is_valid() and _physics_enabled and _surface.physical:
			_start_heightfield_task()
		return false
	var heights: PackedInt32Array = output.get("heights", PackedInt32Array())
	var size := _surface.grid_size()
	if heights.size() != size.x * size.z:
		_set_fallback_collision_active(true)
		return false
	_building_solid_heights = heights
	# A stroke can arrive while the initial immutable worker is still running.
	# Repair just those columns before using its result for collision chunks.
	for cell in _pending_height_columns:
		if cell.x < size.x and cell.y < size.z:
			_building_solid_heights[cell.x+cell.y*size.x] = SurfacePhysics.solid_height_at(_surface,cell)
	_pending_height_columns.clear()
	var physics_count_x := ceili(float(size.x) / float(PHYSICS_CHUNK_SIZE))
	var physics_count_z := ceili(float(size.z) / float(PHYSICS_CHUNK_SIZE))
	for z in physics_count_z:
		for x in physics_count_x:
			_physics_pending.append(Vector2i(x, z))
	return true


func _surface_is_valid() -> bool:
	if _surface == null:
		return false
	if _expected_blocks.x > 0 and _surface.size_blocks.x != _expected_blocks.x:
		return false
	if _expected_blocks.y > 0 and _surface.size_blocks.z != _expected_blocks.y:
		return false
	var size := _surface.grid_size()
	return (
		_surface.palette.size() >= 2
		and _surface.voxels.size() == size.x * size.y * size.z
	)


func _set_fallback_visible(next_visible: bool) -> void:
	if is_instance_valid(_fallback_visual):
		_fallback_visual.visible = next_visible


func _set_fallback_collision_active(active: bool) -> void:
	if is_instance_valid(_fallback_collision):
		_fallback_collision.visible = active
		_fallback_collision.collision_layer = _fallback_collision_layer if active else 0


func _finish_if_ready() -> void:
	if _completion_emitted or not is_projection_complete():
		return
	_completion_emitted = true
	projection_completed.emit()
