extends SceneTree
## Replays an NPC crossing into a required tile while the terrain worker is delayed.
const Creation = preload("res://addons/ember_import/ember_compact_map_creation.gd")
const Recovery = preload("res://scripts/ember_world_recovery.gd")

class TestMap extends EmberMapLoader:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass

class TestProjection extends EmberTerrainPilotProjection:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass

class Walker extends CharacterBody3D:
	func _physics_process(delta: float) -> void:
		velocity.x = 48.0
		velocity.y = 0.0 if is_on_floor() else velocity.y - 156.8 * delta
		move_and_slide()


func _initialize() -> void:
	run.call_deferred()


func add_tile(projection: TestProjection, key: Vector2i) -> void:
	var tile := projection._new_tile_host("TestTile")
	var collider := tile.get_node("GroundPhysics/Shape") as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = Vector3(64, 4, 64)
	collider.shape = box
	collider.position = Vector3(key.x * 64 + 32, -2, key.y * 64 + 32)
	projection._tiles[key] = tile


func add_walker(world: Node3D, start: Vector3) -> Walker:
	var actor := Walker.new()
	actor.position = start
	actor.collision_layer = 2
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 4.0
	capsule.radius = 1.0
	collider.shape = capsule
	collider.position.y = 2.0
	actor.add_child(collider)
	world.add_child(actor)
	return actor


func run() -> void:
	var creation := Creation.new()
	if not creation.prepare_sections("streamed_character_support", 2, 1, 64):
		printerr(creation.error)
		quit(2)
		return
	var world := Node3D.new()
	root.add_child(world)
	var map := TestMap.new()
	map.name = "Map"
	map.compact_terrain = creation.source.sectioned_copy()
	map.compact_ground_style = 1
	world.add_child(map)
	var projection := TestProjection.new()
	projection.document = map.compact_terrain
	projection.ground_style = 1
	projection.smooth_column_limit = 64 * 64
	map.add_child(projection)
	map._visual_surface_projection = projection
	projection._pending_tile_columns = 12
	projection._pending_tile_rows = 6
	projection._pending_flags.resize(72)
	add_tile(projection, Vector2i.ZERO)
	var recovery := Recovery.new()
	world.add_child(recovery)
	var actor := add_walker(world, Vector3(50, 0.2, 32))
	for frame in 50: await physics_frame
	var held := actor.global_position.x < 64.0 and actor.global_position.y > -1.0 and not actor.is_physics_processing()
	var y_before := actor.global_position.y
	var held_x := actor.global_position.x
	add_tile(projection, Vector2i(1, 0))
	for frame in 25: await physics_frame
	var resumed := actor.is_physics_processing() and actor.global_position.x > 64.0 and actor.is_on_floor()
	projection.camera_anchor = Vector2i.ZERO
	projection._pending.assign([Vector2i.ZERO, Vector2i(1, 0)])
	projection._runtime_support = {Vector2i(1, 0): true}
	projection._prioritize_pending()
	var priority := projection._pending[0] == Vector2i(1, 0)
	actor.set_physics_process(false)
	projection.document.sections.erase(Vector2i(1, 0))
	add_tile(projection, Vector2i(5, 0))
	var walker_at_void := add_walker(world, Vector3(373, 0.2, 32))
	for frame in 35: await physics_frame
	var intentional_void := walker_at_void.global_position.x > 384.0 and walker_at_void.global_position.y < -1.0
	print("STREAMED_CHARACTER_SUPPORT ", JSON.stringify({"held": held, "held_x": held_x, "y_before": y_before, "resumed": resumed, "actor_priority": priority, "intentional_void": intentional_void}))
	world.free()
	quit(0 if held and resumed and priority and intentional_void else 1)

