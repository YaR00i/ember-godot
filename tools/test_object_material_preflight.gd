extends SceneTree
## Same authored objects, same packed channels/face pixels/collider. The map
## preflight must own CPU work; applying its completed result must not repeat it.
const Solid = preload("res://scripts/ember_voxel_solid_surface.gd")
const Layers = preload("res://scripts/ember_solid_material_layers.gd")
var errors: Array[String] = []
class FixtureMap extends EmberMapLoader:
	func _ready() -> void: set_process(false) # No terrain/scene generation in this fixture.
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok: errors.append(message); push_error(message)
func run() -> void:
	var rows := []
	for model in ["vox_painted_rock_group", "vox_coastal_house_wing", "vox_external_coastal_rock", "vox_painted_oak"]:
		var map := FixtureMap.new(); map.compact_terrain = EmberTerrainPilotResource.new()
		map.world_look = 0; map.compact_ground_style = 1
		root.add_child(map)
		var prefab: PackedScene = load("res://prefabs/voxels/" + model + ".tscn")
		var reference := prefab.instantiate() as EmberVoxelProp; map.add_child(reference)
		var reference_begin := Time.get_ticks_usec(); reference.apply_object_detail(true)
		var reference_us := Time.get_ticks_usec() - reference_begin
		var expected: ArrayMesh = reference.get_node("Mesh").mesh
		var face_pixels: PackedByteArray = expected.get_meta("solid_layer_faces").get_image().get_data() if expected.has_meta("solid_layer_faces") else PackedByteArray()
		var prop := prefab.instantiate() as EmberVoxelProp; map.add_child(prop)
		prop.owner = map
		map._object_details[prop.get_instance_id()] = weakref(prop)
		check(map.required_object_detail_pending(), "startup waits for initial classification: " + model)
		map._object_detail_distances[prop.get_instance_id()] = 0.0
		map._object_detail_pending[prop.get_instance_id()] = true
		check(map.required_object_detail_pending(), "startup waits for required near data: " + model)
		var physical: Shape3D = prop.get_node("Collision/Shape").shape if prop.has_node("Collision/Shape") else null
		Solid.clear_living_cache(); Layers._prepared.clear()
		var deadline := Time.get_ticks_msec() + 30000
		var began := Time.get_ticks_usec()
		while not map._prepare_object_materials(prop,true) and Time.get_ticks_msec() < deadline:
			await process_frame
			map._finish_object_depth(); map._finish_object_far()
		check(Time.get_ticks_msec() < deadline, "preflight completes: " + model)
		var before := Layers.preparations
		var apply_begin := Time.get_ticks_usec(); prop.apply_object_detail(true)
		var applied := Time.get_ticks_usec() - apply_begin
		var actual: ArrayMesh = prop.get_node("Mesh").mesh
		check(Layers.preparations == before, "commit does not repeat CPU face preparation: " + model)
		check(actual.get_surface_count() == expected.get_surface_count(), "surface count: " + model)
		for surface in expected.get_surface_count():
			check(actual.surface_get_arrays(surface) == expected.surface_get_arrays(surface), "all packed mesh channels exact: " + model)
		if not face_pixels.is_empty(): check(actual.get_meta("solid_layer_faces").get_image().get_data() == face_pixels, "face texture bytes exact: " + model)
		if physical != null: check(prop.get_node("Collision/Shape").shape == physical, "published collider retained: " + model)
		map._object_detail_pending.clear()
		check(not map.required_object_detail_pending(), "ready authored objects release startup: " + model)
		rows.append({"model":model,"reference_us":reference_us,"prepare_us":Time.get_ticks_usec()-began,"apply_us":applied})
		map._finish_object_far(true); map._finish_object_depth(true); map.free()
	await stale_preparation(false)
	await stale_preparation(true)
	print("OBJECT_MATERIAL_PREFLIGHT ", JSON.stringify({"passed":errors.is_empty(),"errors":errors,"rows":rows}))
	quit(0 if errors.is_empty() else 1)

func stale_preparation(second_phase: bool) -> void:
	var map := FixtureMap.new(); map.compact_terrain = EmberTerrainPilotResource.new()
	map.world_look = 0; map.compact_ground_style = 1; root.add_child(map)
	var prop := load("res://prefabs/voxels/vox_painted_rock_group.tscn").instantiate() as EmberVoxelProp
	map.add_child(prop); prop.owner = map
	var original: Mesh = prop.get_node("Mesh").mesh
	Solid.clear_living_cache(); Layers._prepared.clear()
	var deadline := Time.get_ticks_msec() + 20000
	while map._object_far_task < 0 and Time.get_ticks_msec() < deadline:
		map._prepare_object_materials(prop,true)
		if map._object_far_task >= 0: break
		await process_frame; map._finish_object_depth(); map._finish_object_far()
	check(map._object_far_task >= 0, "cold near worker admitted")
	if second_phase and map._object_far_task >= 0:
		while not WorkerThreadPool.is_task_completed(map._object_far_task): await process_frame
		map._finish_object_far()
		check(map._object_far_job != null and map._object_far_job.living.is_empty(), "packed-channel face step admitted")
	if map._object_far_job != null:
		var before := Layers.preparations
		map._object_far_resource.notify_geometry_changed(PackedInt32Array())
		check(map._object_far_job.stale, "Source edit invalidates in-flight snapshot")
		while map._object_far_task >= 0 and Time.get_ticks_msec() < deadline:
			await process_frame; map._finish_object_far()
		check(map._object_far_task < 0 and Layers.preparations == before, "stale worker never publishes face data")
		check(prop.get_node("Mesh").mesh == original and map._object_prepared_host == null, "stale result never replaces visible object")
	map._finish_object_far(true); map._finish_object_depth(true); map.free()
