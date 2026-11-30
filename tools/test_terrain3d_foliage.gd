extends SceneTree
const Native = preload("res://scripts/ember_terrain3d_foliage.gd")
const Patch = preload("res://scripts/ember_grass_patch.gd")
const Profile = preload("res://scripts/ember_grass_profile.gd")
const MapData = preload("res://scripts/ember_terrain3d_map_resource.gd")

class TestMap extends EmberMapLoader:
	func _ready() -> void: pass
	func _exit_tree() -> void: pass

class TestPatch extends Patch:
	# This test owns publication; the full scene's streaming route is tested by
	# the independent packaged-map A/B, not replaced by a second smoke harness.
	func _register_detail_poll() -> void: pass
	func _process(_delta: float) -> void: pass

class TestProjection extends Node3D:
	var document := EmberTerrainPilotResource.new()
	var detail_policy := preload("res://scripts/prototypes/ember_world_detail_policy.gd").new()
	func editor_detail_active() -> bool: return true
	func detail_fade_world_anchor() -> Vector3: return Vector3(32,0,32)

class Bridge extends Node:
	var terrain: Node3D
	var projection: Node3D

func _init() -> void:
	run.call_deferred()

func run() -> void:
	assert(ClassDB.class_exists("Terrain3D"))
	var map := TestMap.new(); map.name = "Map"; map.imported_tile_size = 16.0; map.world_look = 0
	map.native_terrain = MapData.new()
	map.native_terrain.data_directory = "user://foliage-test-empty-regions"
	DirAccess.make_dir_recursive_absolute(map.native_terrain.data_directory)
	var projection := TestProjection.new(); projection.name = "DerivedCompactWorldTerrain"
	projection.document.palette = PackedColorArray([Color.GREEN])
	projection.document.palette_surface_roles = PackedStringArray(["grass"])
	projection.document.palette_material_ids = PackedStringArray([""])
	map.add_child(projection); map._visual_surface_projection = projection
	var patches: Array[Node] = []
	for kind in [0,3]:
		var patch := TestPatch.new(); patch.name = "Patch" + str(kind)
		patch.painted_only = true; patch.detail_kind = kind
		patch.density_cells = {Vector2i.ZERO:255}
		if kind == 3: patch.cover_pattern = EmberCompactTerrainPattern.new()
		map.add_child(patch); patches.append(patch)
	# Exact negative region/cell seams and non-unit spacing, then native roundtrip.
	var seams: Array[Transform3D] = []
	for x in [-1024.001,-1024.0,-0.001,0.0,127.999,128.0,1024.0]:
		seams.append(Transform3D(Basis.IDENTITY,Vector3(x,7,x)))
	var cells := Native.prepare_cells({"groups":[{"transforms":seams}]},256,4.0)
	var restored: Array[Transform3D] = []
	for location: Vector2i in cells.groups[0].regions:
		for cell: Vector2i in cells.groups[0].regions[location]:
			var entry: Array = cells.groups[0].regions[location][cell]
			assert(entry[0].get_typed_builtin()==TYPE_TRANSFORM3D and entry[1].size()==entry[0].size())
			for pose: Transform3D in entry[0]:
				assert(Vector2i(floori(pose.origin.x/128.0),floori(pose.origin.z/128.0))==cell)
				pose.origin += Vector3(location.x*1024.0,0,location.y*1024.0)
				restored.append(pose)
	for pose in seams:
		var found := false
		for copy in restored:
			if pose.origin.distance_to(copy.origin)<0.0001 and pose.basis==copy.basis: found = true
		assert(found)
	assert(cells.groups[0].regions.has(Vector2i(-2,-2)))
	assert(cells.groups[0].regions.has(Vector2i(1,1)))
	var terrain: Node3D = ClassDB.instantiate("Terrain3D")
	terrain.region_size = 64; terrain.vertex_spacing = 16.0; terrain.free_editor_textures = false
	root.add_child(terrain)
	terrain.set_clipmap_target(map)
	terrain.collision.mode = 0
	var height := Image.create_empty(64,64,false,Image.FORMAT_RF)
	var maps: Array[Image] = [height,null,null]
	terrain.data.import_images(maps,Vector3.ZERO)
	var bridge := Bridge.new(); bridge.terrain = terrain; bridge.projection = projection
	map.add_child(bridge)
	root.add_child(map)
	var groups := []
	for patch in patches:
		var poses: Array[Transform3D] = [Transform3D(Basis.IDENTITY,Vector3(32,0,32)),Transform3D(Basis.IDENTITY,Vector3(64,0,48))]
		var buffer := Profile.packed_buffer(poses,Profile.buffer_profile(Profile.settings()) if patch.detail_kind==0 else Profile.UNSCALED)
		var transformed := Native.buffer_transforms(buffer,Transform3D.IDENTITY)
		var path := str(map.get_path_to(patch))
		groups.append({"example":path,"transforms":transformed,"patches":{path:{"signature":Native.patch_signature(patch),"record_key":"fixture","instances":transformed.size()}}})
	var source := "res://tools/test_terrain3d_foliage.gd"
	var data := {"contract":Native.CONTRACT,"profile":Profile.buffer_profile(Profile.settings()),"frame":Native.world_frame(map),"units":16.0,"native_stamp":map.native_terrain.region_stamp(),"source":source,"source_sha256":FileAccess.get_sha256(source),"groups":groups}
	data = Native.prepare_cells(data,terrain.region_size,terrain.vertex_spacing)
	# The saved artifact must retain native typed arrays, not only in-memory cells.
	assert(Native.save_dataset(data,"user://foliage-native-smoke").error=="")
	data = ResourceLoader.load("user://foliage-native-smoke/"+Native.FILE,"Resource",ResourceLoader.CACHE_MODE_IGNORE).get_meta("prepared_foliage")
	var consumer := Native.new(); bridge.add_child(consumer); consumer.bridge = bridge
	var wrong := data.duplicate(true); wrong.layout.vertex_spacing = 8.0
	assert(not await consumer.bind_dataset(wrong))
	for patch in patches: assert(patch.native_foliage_owner==null)
	assert(await consumer.bind_dataset(data),consumer.failure)
	assert(consumer.slots.size()==2)
	assert(not await consumer.bind_dataset(data)) # A consumer cannot publish twice.
	var camera := Camera3D.new(); root.add_child(camera); camera.current = true
	camera.position = Vector3(4000,1000,4000); consumer._process(0)
	var far_range: float = consumer.cull_range
	var updates: int = consumer.cull_range_updates
	for i in 10: consumer._process(0)
	assert(consumer.cull_range_updates==updates)
	# Sustained approach crosses multiple lower buckets. The original timer
	# restarted at each crossing and could retain the far range indefinitely.
	camera.position = Vector3(3000,500,3000); consumer._process(0)
	consumer._shrink_since_ms -= 400
	var started: int = consumer._shrink_since_ms
	camera.position = Vector3(1500,200,1500); consumer._process(0)
	assert(consumer._shrink_since_ms==started and consumer.cull_range==far_range)
	consumer._shrink_since_ms -= 351
	camera.position = Vector3(32,64,32); consumer._process(0)
	assert(consumer.cull_range < far_range and consumer.cull_range_updates==updates+1)
	assert(not consumer._shrink_pending)
	camera.position = Vector3(4000,1000,4000); consumer._process(0)
	assert(consumer.cull_range==far_range and consumer.cull_range_updates==updates+2)
	camera.position = Vector3(32,64,32); consumer._process(0)
	assert(consumer._shrink_pending)
	camera.position = Vector3(4000,1000,4000); consumer._process(0)
	assert(not consumer._shrink_pending) # Condition cleared: next approach starts anew.
	camera.free()
	for patch in patches:
		var query: Dictionary = patch.native_foliage_query()
		assert(query.active and query.instances>0)
		assert(patch._visual.multimesh==null and patch._detail_transform_cache.is_empty())
	for material in consumer.materials:
		assert(material.get_shader_parameter("world_detail_fade_range")==Vector2(256,384))
		assert(material.get_shader_parameter("world_detail_anchor")==Vector3(32,0,32))
	# A derived physics/LOD announcement with unchanged authored props does not
	# invalidate the prepared projection.
	consumer._invalidate_surface(AABB(Vector3.ZERO,Vector3.ONE)); consumer._check_support()
	assert(consumer.active)
	map.world_look=1; consumer._process(0)
	assert(not consumer.active and consumer.slots.is_empty())
	for patch in patches: assert(patch.native_foliage_owner==null)
	for location in terrain.data.get_region_locations(): assert(terrain.data.get_region(location).instances.is_empty())
	map.free(); terrain.free()
	print("TERRAIN3D_FOLIAGE_PASS")
	quit()
