@tool
extends Node
## Disposable projection of existing saved scatter. Never writes native regions
## or authored masks. Returning to an edited/alternate world uses the old path.
const Bundle = preload("res://scripts/prototypes/ember_terrain_prepared_bundle.gd")
const Storage = preload("res://scripts/prototypes/ember_derived_data_cache.gd")
const Profile = preload("res://scripts/ember_grass_profile.gd")
const Patch = preload("res://scripts/ember_grass_patch.gd")
const CONTRACT := 2
const CELL_SIZE := 32
const FILE := "native-instancer.res"
const ENABLE_ARGUMENT := "--ember-foliage-instancer"
const ENABLE_ENV := "EMBER_TERRAIN3D_INSTANCER"
const MAX_GROUPS := 64
static var preparation_mode := false
var bridge: Node
var active := false
var released := false
var dataset_id := ""
var failure := ""
var upload_us := 0
var material_us := 0
var cull_range := 0.0
var cull_range_updates := 0
var _shrink_pending := false
var _shrink_since_ms := 0
var _root_y := Vector2.ZERO
var _cell_radius := 0.0
var _geometry_radius := 0.0
var _root_bounds := AABB()
var _has_root_bounds := false
var patches: Dictionary = {}
var slots: Array[int] = []
var materials: Array[ShaderMaterial] = []
var _anomaly: Node
var _support_snapshot := ""
var _support_check_pending := false

static func enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return "--ember-foliage-legacy" not in args and (ENABLE_ARGUMENT in args or OS.get_environment(ENABLE_ENV) == "1")

static func packaged_path(source: String) -> String:
	return "res://ember-prepared/native-instancer/" + source.simplify_path().sha256_text() + ".res"

static func world_frame(node: Node3D) -> Transform3D:
	var frame := node.transform
	var parent := node.get_parent()
	while parent is Node3D:
		frame = parent.transform * frame
		parent = parent.get_parent()
	return frame

static func eligible(patch: Node, map: Node) -> bool:
	if not patch is Patch or not patch.painted_only or patch.detail_kind not in [0, 3] or patch.planting_bounds.has_area(): return false
	if not patch._detail_preview.is_empty() or patch._cover_preview != null: return false
	var parent := patch.get_parent()
	while parent != null and parent != map:
		if parent is CollisionObject3D or parent is EmberVoxelProp or parent.has_method("world_cover_action") or parent.has_method("world_interaction_definition"): return false
		parent = parent.get_parent()
	return parent == map

static func pattern_values(pattern: Resource) -> Dictionary:
	var result := {}
	if pattern == null: return result
	for property in pattern.get_property_list():
		var local_name := str(property.name)
		if not (int(property.usage) & PROPERTY_USAGE_STORAGE) or local_name in ["script", "resource_name", "resource_local_to_scene"]: continue
		var value: Variant = pattern.get(local_name)
		if value is Resource: value = value.resource_path
		result[local_name] = value
	return result

static func patch_signature(patch: Node3D) -> String:
	return Storage.digest([world_frame(patch), patch._saved_density_mask(), patch.detail_kind,
		patch.scatter_seed, patch.tuft_size, patch.detail_jitter, patch.detail_variation,
		patch.detail_yaw, patch.flower_growth, pattern_values(patch.cover_pattern)])

static func group_key(patch: Node) -> String:
	return Storage.digest([patch.detail_kind, patch.flower_growth, pattern_values(patch.cover_pattern)])

static func buffer_transforms(buffer: PackedFloat32Array, frame: Transform3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	result.resize(int(float(buffer.size()) / Profile.BUFFER_STRIDE))
	for index in result.size():
		var i := index * Profile.BUFFER_STRIDE
		var basis := Basis(Vector3(buffer[i],buffer[i+4],buffer[i+8]),Vector3(buffer[i+1],buffer[i+5],buffer[i+9]),Vector3(buffer[i+2],buffer[i+6],buffer[i+10]))
		result[index] = frame * Transform3D(basis, Vector3(buffer[i+3],buffer[i+7],buffer[i+11]))
	return result

static func build_dataset(map: Node, source: String, manifest: Dictionary, details_directory: String) -> Dictionary:
	if map.get("native_terrain") == null: return {"error":"No native terrain", "groups":[]}
	var groups := {}
	var store := Storage.new()
	store.directory = details_directory; store.magic = "EDSCATR1"; store.max_bytes = 4*1024*1024
	var count := 0
	for path: String in manifest.get("patches", {}):
		var patch: Node = map.get_node_or_null(NodePath(path))
		if not eligible(patch, map): continue
		var key: Variant = manifest.patches[path]
		if not key is String: continue
		var record: Dictionary = store.read(key)
		var looks: Dictionary = record.get("looks", {})
		if not looks.has(0): continue
		var profile := Profile.buffer_profile(Profile.settings()) if patch.detail_kind == 0 else Profile.UNSCALED
		var buffer: Variant = Profile.saved_buffer(record, 0, looks[0].size(), profile)
		if buffer == null: continue # No new scatter, resampling or implicit density change.
		var group := group_key(patch)
		if not groups.has(group): groups[group] = {"example":path,"patches":{},"transforms":[]}
		var transforms := buffer_transforms(buffer, world_frame(patch))
		groups[group].transforms.append_array(transforms)
		groups[group].patches[path] = {"signature":patch_signature(patch),"record_key":key,"instances":transforms.size()}
		count += transforms.size()
	if groups.size() > MAX_GROUPS: return {"error":"Too many distinct native foliage groups", "groups":[]}
	var data := {"error":"", "contract":CONTRACT, "source":source, "source_sha256":FileAccess.get_sha256(source),
		"native_stamp":map.native_terrain.region_stamp(), "frame":world_frame(map), "units":map.imported_tile_size,
		"profile":Profile.buffer_profile(Profile.settings()), "groups":groups.values(), "instances":count}
	return prepare_cells(data, map.native_terrain.region_size, map.native_terrain.vertex_spacing)

## Converts the existing exact world buffers once, during preparation. Native
## cells store region-local transforms; floor is essential on negative seams.
static func prepare_cells(data: Dictionary, region_size: int, spacing: float) -> Dictionary:
	if region_size < CELL_SIZE or spacing <= 0.0: return {"error":"Invalid native grid"}
	var region_world := region_size * spacing
	var cell_world := CELL_SIZE * spacing
	for group: Dictionary in data.get("groups", []):
		if not group.has("transforms"): return {"error":"Expected exact world transforms"}
		var regions := {}
		var bounds := {}
		var y := Vector2(INF,-INF)
		var basis_bound := 0.0
		var root_bounds := AABB()
		var first := true
		for pose: Transform3D in group.transforms:
			root_bounds = AABB(pose.origin,Vector3.ZERO) if first else root_bounds.expand(pose.origin)
			first = false
			var location := Vector2i(floori(pose.origin.x / region_world),floori(pose.origin.z / region_world))
			var corner := Vector3(location.x * region_world,0,location.y * region_world)
			var local := pose; local.origin -= corner
			var cell := Vector2i(floori(local.origin.x / cell_world),floori(local.origin.z / cell_world))
			if not regions.has(location): regions[location] = {}; bounds[location] = {}
			if not regions[location].has(cell):
				var poses: Array[Transform3D] = []
				regions[location][cell] = [poses,PackedColorArray(),true]
				bounds[location][cell] = AABB(local.origin,Vector3.ZERO)
			regions[location][cell][0].append(local)
			bounds[location][cell] = bounds[location][cell].expand(local.origin)
			y.x = minf(y.x,pose.origin.y); y.y = maxf(y.y,pose.origin.y)
			basis_bound = maxf(basis_bound,sqrt(pose.basis.x.length_squared()+pose.basis.y.length_squared()+pose.basis.z.length_squared()))
		for cells: Dictionary in regions.values():
			for entry: Array in cells.values():
				var colors := PackedColorArray()
				colors.resize(entry[0].size()); colors.fill(Color.WHITE)
				entry[1] = colors
		var radius := 0.0
		for cells: Dictionary in bounds.values():
			for box: AABB in cells.values(): radius = maxf(radius,box.size.length()*0.5)
		group.erase("transforms")
		group.regions = regions; group.root_y = y if y.x != INF else Vector2.ZERO
		group.cell_radius = radius; group.basis_bound = basis_bound; group.root_bounds = root_bounds
	data.contract = CONTRACT
	data.layout = {"region_size":region_size,"vertex_spacing":spacing,"cell_size":CELL_SIZE}
	return data

static func save_dataset(data: Dictionary, directory: String) -> Dictionary:
	if not str(data.get("error", "")).is_empty(): return data
	if DirAccess.make_dir_recursive_absolute(directory) != OK: return {"error":"Cannot create native foliage directory"}
	var resource := Resource.new()
	resource.set_meta("prepared_foliage", data)
	var temporary := directory.path_join("native-instancer-stage.res")
	var error := ResourceSaver.save(resource, temporary, ResourceSaver.FLAG_COMPRESS)
	if error == OK: error = DirAccess.rename_absolute(temporary, directory.path_join(FILE))
	return {"error":"" if error == OK else error_string(error), "path":directory.path_join(FILE), "instances":data.get("instances",0)}

func load_prepared(native_bridge: Node) -> bool:
	bridge = native_bridge
	if preparation_mode or Engine.is_editor_hint() or not enabled(): return false
	var map: EmberMapLoader = bridge.projection.get_parent()
	var current: Node = map
	var artifact := ""
	while current != null:
		if not current.scene_file_path.is_empty():
			var local := Bundle.map_root(current.scene_file_path).path_join(FILE)
			var shipped := packaged_path(current.scene_file_path)
			if ResourceLoader.exists(local): artifact = local
			elif ResourceLoader.exists(shipped): artifact = shipped
		current = current.get_parent()
	if artifact.is_empty(): return false
	var resource := ResourceLoader.load(artifact, "Resource", ResourceLoader.CACHE_MODE_IGNORE) as Resource
	if resource == null: return false
	var data: Dictionary = resource.get_meta("prepared_foliage", {})
	return await bind_dataset(data)

func bind_dataset(data: Dictionary) -> bool:
	var map: EmberMapLoader = bridge.projection.get_parent()
	if data.get("contract") != CONTRACT or data.get("profile") != Profile.buffer_profile(Profile.settings()) or data.get("frame") != world_frame(map) or data.get("units") != map.imported_tile_size: return false
	if data.get("native_stamp") != map.native_terrain.region_stamp(): return false
	if not OS.has_feature("template") and FileAccess.get_sha256(str(data.get("source",""))) != data.get("source_sha256"): return false
	var groups: Array = data.get("groups", [])
	if groups.size() > MAX_GROUPS: return false
	if not slots.is_empty() or active or released: return false
	if data.get("layout",{}) != {"region_size":int(bridge.terrain.region_size),"vertex_spacing":float(bridge.terrain.vertex_spacing),"cell_size":CELL_SIZE}: return false
	# Validate all claims and native destinations before either consumer takes ownership.
	for group: Dictionary in groups:
		var count := 0
		for location: Vector2i in group.get("regions",{}):
			if bridge.terrain.data.get_region(location) == null: return false
			for cell: Vector2i in group.regions[location]:
				if cell.x < 0 or cell.y < 0 or cell.x >= int(float(int(bridge.terrain.region_size))/CELL_SIZE) or cell.y >= int(float(int(bridge.terrain.region_size))/CELL_SIZE): return false
				var entry: Array = group.regions[location][cell]
				if entry.size()!=3 or not entry[0] is Array or entry[0].get_typed_builtin() not in [TYPE_NIL,TYPE_TRANSFORM3D] or not entry[1] is PackedColorArray or entry[0].size()!=entry[1].size(): return false
				count += entry[0].size()
		var expected := 0
		for record: Dictionary in group.patches.values(): expected += int(record.instances)
		if count != expected: return false
		for path: String in group.patches:
			var patch: Node = map.get_node_or_null(NodePath(path))
			if not eligible(patch,map) or patch_signature(patch) != group.patches[path].signature: return false
	var scene: Node = map
	while scene.get_parent() != null and scene.get_parent() != get_tree().root: scene = scene.get_parent()
	for node in scene.find_children("*", "Node3D", true, false):
		if node.get_script() != null and node.get_script().resource_path == "res://scripts/ember_world_anomaly_3d.gd": _anomaly = node; break
	if map.world_look != 0 or (is_instance_valid(_anomaly) and _anomaly.enabled): return false
	dataset_id = Storage.digest([CONTRACT,data.source,data.source_sha256,data.native_stamp,data.profile,data.layout])
	profile_at_bind = data.profile.duplicate()
	# Claim before asynchronous material work; cancelled legacy jobs cannot publish.
	for group: Dictionary in groups:
		for path: String in group.patches:
			var patch: Node = map.get_node(NodePath(path))
			var record: Dictionary = group.patches[path].duplicate()
			record.patch = weakref(patch); record.group_id = -1
			patches[patch.get_instance_id()] = record
			patch.set_native_foliage_owner(self)
	for group: Dictionary in groups:
		var example := map.get_node(NodePath(group.example)) as Node3D
		var local_started := Time.get_ticks_usec()
		var material: ShaderMaterial = example.native_foliage_material(map,bridge.projection)
		while not Patch.Materials.prepare_terrain_features_step(material): await get_tree().process_frame
		material_us += Time.get_ticks_usec()-local_started
		var mesh: ArrayMesh = example.prepared_coloured_look_mesh(0, bridge.projection.document.palette_surface_roles.find("grass"))
		var holder := MeshInstance3D.new(); holder.mesh = mesh
		var packed := PackedScene.new(); packed.pack(holder); holder.free()
		var slot: int = bridge.terrain.assets.get_mesh_count()
		var asset = ClassDB.instantiate("Terrain3DMeshAsset")
		asset.name = "Ember prepared " + str(slot); asset.scene_file = packed; asset.material_override = material
		asset.height_offset = 0.0; asset.last_lod = 0; asset.last_shadow_lod = 0; asset.shadow_impostor = 0
		asset.cast_shadows = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root_bounds = _root_bounds.merge(group.root_bounds) if _has_root_bounds else group.root_bounds
		_has_root_bounds = true
		var box := mesh.get_aabb()
		var extent := box.position.abs().max(box.end.abs())
		var geometry := extent.length() * float(group.basis_bound)
		# Shader wind/deformation allowance, in the map's metre units.
		_geometry_radius = maxf(_geometry_radius,geometry + 2.0 * map.imported_tile_size)
		_cell_radius = maxf(_cell_radius,float(group.cell_radius))
		_root_y.x = minf(_root_y.x,group.root_y.x); _root_y.y = maxf(_root_y.y,group.root_y.y)
		_update_cull_range()
		asset.lod0_range = cull_range; asset.fade_margin = 0.0
		bridge.terrain.assets.set_mesh_asset(slot,asset)
		slots.append(slot); materials.append(material)
		local_started = Time.get_ticks_usec()
		for location: Vector2i in group.regions:
			var region = bridge.terrain.data.get_region(location)
			var instances: Dictionary = region.instances
			var cells: Dictionary = group.regions[location]
			for entry: Array in cells.values():
				# Binary Resource metadata drops nested Array element typing.
				# Replace once; no spatial processing or second resident buffer.
				if entry[0].get_typed_builtin() != TYPE_TRANSFORM3D:
					var typed: Array[Transform3D] = []; typed.assign(entry[0])
					entry[0] = typed
				entry[2] = true
			instances[slot] = cells
			region.instances = instances
		upload_us += Time.get_ticks_usec()-local_started
		for path: String in group.patches:
			var patch: Node = map.get_node(NodePath(path))
			patches[patch.get_instance_id()].group_id = slot
		group.regions = {} # Native regions become the sole resident transform owner.
	var started := Time.get_ticks_usec()
	bridge.terrain.instancer.update_mmis()
	upload_us += Time.get_ticks_usec()-started
	for slot in slots:
		var expected := 0
		for record: Dictionary in patches.values():
			if record.group_id == slot: expected += int(record.instances)
		if native_instance_count(slot) != expected:
			release("Native instancer rejected placements"); return false
	active = true
	bridge.terrain.data.maps_edited.connect(_invalidate_terrain)
	_support_snapshot = support_snapshot(map)
	map.surface_object_changed.connect(_invalidate_surface)
	set_process(true); _process(0.0)
	return active

func native_instance_count(slot: int) -> int:
	var count := 0
	for location in bridge.terrain.data.get_region_locations():
		var region = bridge.terrain.data.get_region(location)
		for entry in region.instances.get(slot,{}).values(): count += entry[0].size()
	return count

func query_patch(patch: Node) -> Dictionary:
	var value: Dictionary = patches.get(patch.get_instance_id(), {})
	return {"claimed":not value.is_empty(),"active":active and not value.is_empty(),"instances":value.get("instances",0),"group_id":value.get("group_id",-1),"record_key":value.get("record_key",""),"dataset_id":dataset_id}

func _process(_delta: float) -> void:
	if not active: return
	var map: EmberMapLoader = bridge.projection.get_parent()
	if map.world_look != 0 or (is_instance_valid(_anomaly) and _anomaly.enabled) or Profile.buffer_profile(Profile.settings()) != _profile():
		release("Alternate look, anomaly or grass profile changed"); return
	_update_cull_range()
	var projection: Node3D = bridge.projection
	for material in materials:
		material.set_shader_parameter("material_light_mode",map.compact_material_light_mode)
		material.set_shader_parameter("material_gray_preview",map.compact_material_gray_preview)
		material.set_shader_parameter("world_detail_fade_enabled", projection.editor_detail_active())
		material.set_shader_parameter("world_detail_fade_range",Vector2(projection.detail_policy.detail_fade_begin_m,projection.detail_policy.detail_fade_end_m)*map.imported_tile_size)
		material.set_shader_parameter("world_detail_anchor",projection.detail_fade_world_anchor())

# Godot culls from the cell AABB centre. Bound every centre that could
# contain a root in the actor's horizontal fade cylinder, including cliffs.
# 32m buckets expand immediately; shrinking waits for sustained lower demand.
func _update_cull_range() -> void:
	var map: EmberMapLoader = bridge.projection.get_parent()
	var anchor: Vector3 = bridge.projection.detail_fade_world_anchor()
	var camera := get_viewport().get_camera_3d()
	var offset := camera.global_position.distance_to(anchor) if camera != null else 0.0
	var vertical := maxf(absf(_root_y.x-anchor.y),absf(_root_y.y-anchor.y))
	var fade: float = bridge.projection.detail_policy.detail_fade_end_m * map.imported_tile_size
	var needed := offset + Vector2(fade,vertical).length() + _cell_radius + 2.0*_geometry_radius
	if not bridge.projection.editor_detail_active():
		var eye := camera.global_position if camera != null else anchor
		needed = eye.distance_to(_root_bounds.get_center()) + _root_bounds.size.length()*0.5 + _cell_radius + 2.0*_geometry_radius
	var bucket: float = 32.0 * map.imported_tile_size
	var next := ceilf(needed / bucket) * bucket + bucket
	if next == cull_range:
		_shrink_pending = false
		return
	if next < cull_range:
		if not _shrink_pending:
			_shrink_pending = true; _shrink_since_ms = Time.get_ticks_msec()
			return
		if Time.get_ticks_msec() - _shrink_since_ms < 750: return
	_shrink_pending = false
	cull_range = next; cull_range_updates += 1
	for slot in slots:
		var asset = bridge.terrain.assets.get_mesh_asset(slot)
		# Range-only updates need no editor thumbnail rebuild. Terrain3D uses
		# unchanged cells to update RID ranges without recreating MultiMeshes.
		asset.set_block_signals(true)
		asset.lod0_range = cull_range
		asset.set_block_signals(false)
	if not slots.is_empty(): bridge.terrain.instancer.update_mmis()

var profile_at_bind: Array = []
func _profile() -> Array:
	if profile_at_bind.is_empty(): profile_at_bind = Profile.buffer_profile(Profile.settings())
	return profile_at_bind

func _invalidate_terrain(_bounds: AABB) -> void: release("Terrain edited")
static func support_snapshot(map: Node) -> String:
	var values := []
	for node in map.find_children("*", "Node3D", true, false):
		if node is EmberVoxelProp: values.append([str(map.get_path_to(node)),node.model_id,world_frame(node)])
	return Storage.digest(values)

func _invalidate_surface(_bounds: AABB) -> void:
	if not active or _support_check_pending: return
	_support_check_pending = true
	_check_support.call_deferred()

func _check_support() -> void:
	_support_check_pending = false
	if active and support_snapshot(bridge.projection.get_parent()) != _support_snapshot:
		release("Authored support object moved, added or removed")

func release(reason := "Detached") -> void:
	if released: return
	released = true
	active = false; failure = reason; set_process(false)
	if not patches.is_empty(): print("NATIVE_FOLIAGE_RELEASE ",reason," dataset=",dataset_id)
	if is_instance_valid(bridge) and is_instance_valid(bridge.terrain):
		for slot in slots:
			bridge.terrain.instancer.clear_by_mesh(slot)
	for record: Dictionary in patches.values():
		var patch: Node = record.patch.get_ref()
		if patch != null: patch.set_native_foliage_owner(null)
	slots.clear(); materials.clear()

func _exit_tree() -> void:
	release()
