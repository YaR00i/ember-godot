extends SceneTree

const TerrainProjection = preload("res://scripts/prototypes/ember_terrain_pilot_projection.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	if not value: errors.append(label)

func run() -> void:
	var projection := TerrainProjection.new()
	root.add_child(projection)
	projection.set_process(false)
	var original_host := projection._new_tile_host("LegacyTile")
	var original_body: StaticBody3D = original_host.get_node("GroundPhysics")
	expect(PhysicsServer3D.body_get_space(original_body.get_rid()).is_valid(), "legacy body is registered before handoff")
	projection.set_height_source(RefCounted.new())
	expect(not PhysicsServer3D.body_get_space(original_body.get_rid()).is_valid(), "native handoff unregisters existing legacy body")

	var key := Vector2i.ZERO
	var dry := {"cache_key": "dry", "data": {"ground_arrays": [], "water_arrays": []}}
	projection._rebuild_tile(key, dry)
	expect(not projection._tiles.has(key), "dry native result owns no scene host")

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT])
	var wet := {"cache_key": "wet", "data": {"ground_arrays": [], "water_arrays": arrays}}
	projection._rebuild_tile(key, wet)
	var host: Node3D = projection._tiles.get(key)
	expect(is_instance_valid(host), "wet result publishes host")
	if is_instance_valid(host):
		var water: MeshInstance3D = host.get_node("Water")
		expect(water.mesh != null and water.mesh.get_surface_count() == 1, "wet result publishes mesh")
		var body: StaticBody3D = host.get_node("GroundPhysics")
		expect(not PhysicsServer3D.body_get_space(body.get_rid()).is_valid(), "water host has no registered legacy body")
		projection.set_height_source(null)
		expect(body.collision_layer == 1 and PhysicsServer3D.body_get_space(body.get_rid()).is_valid(), "fallback restores registered legacy body")
		expect(PhysicsServer3D.body_get_space(original_body.get_rid()).is_valid(), "fallback restores the original legacy body")
		projection.set_height_source(RefCounted.new())
	projection._rebuild_tile(key, dry)
	expect(not projection._tiles.has(key) and not projection.has_visible_water(1), "drained native tile releases water host")
	projection._rebuild_tile(key, wet)
	expect(projection._tiles.has(key) and projection.has_visible_water(1), "water can return after drainage")
	projection.free()
	print("NATIVE_WATER_HOST ", JSON.stringify({"pass": errors.is_empty(), "errors": errors}))
	quit(0 if errors.is_empty() else 1)

