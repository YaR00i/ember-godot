extends RefCounted
## Place the existing plate, door and physical crate around a generated cache anchor.
const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
const Component := preload("res://scripts/ember_mechanism_component.gd")
const Crate := preload("res://prefabs/items/chapter1_delivery_crate.tscn")
const Chest := preload("res://prefabs/items/treasure_chest.tscn")

static func make_chest(map_id: String, loot: Array[String]) -> EmberRegion:
	var chest := Chest.instantiate() as EmberRegion
	chest.name = "RunChest"
	chest.map_id = map_id
	chest.region_id = "run_chest"
	chest.loot_ids.assign(loot)
	chest.repeatable = false
	return chest

static func build(map_id: String, loot: Array[String], room_id := "") -> Node3D:
	var circuit := Circuit.new()
	circuit.name = "PressureCache" if room_id.is_empty() else "Cache_" + room_id
	circuit.circuit_id = "dungeon_pressure_cache" if room_id.is_empty() else room_id + "_cache"
	circuit.links.assign([{"from": "plate", "to": "door", "port": 0}])
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#5b5767")
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("#bd9454")

	var shell := StaticBody3D.new()
	shell.name = "CacheWalls"
	circuit.add_child(shell)
	for x in [-1.35, 1.35]:
		_box(shell, Vector3(x, 0.63, -0.1), Vector3(0.28, 1.26, 2.45), stone)
	_box(shell, Vector3(0, 0.63, -1.32), Vector3(2.8, 1.26, 0.28), stone)

	var grate := AnimatableBody3D.new()
	grate.name = "Grate"
	grate.position = Vector3(0, 0, 1.06)
	circuit.add_child(grate)
	_shape(grate, Vector3(0, 0.76, 0), Vector3(2.42, 1.52, 0.22))
	for bar in range(-4, 5):
		_mesh(grate, Vector3(0.28 * bar, 0.75, 0), Vector3(0.11, 1.5, 0.14), brass)
	_area(circuit, "Clearance", Vector3(0, 0.8, 1.06), Vector3(2.4, 1.6, 1.1))
	# Keep both carry poses' drop positions on the plate and clear of the grate.
	var plate_size := Vector3(1.45, 0.56, 2.90)
	var plate_area := _area(circuit, "WeightPlate", Vector3(1.7, 0.24, 2.75), plate_size)
	var plate_surface := Vector3(plate_size.x - 0.10, 0.05, plate_size.z - 0.10)
	_mesh(plate_area, Vector3(0, -0.215, 0), plate_surface, brass).name = "Visual"
	var hint := Label3D.new()
	hint.text = "Поставь ящик на плиту"
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.position.y = 1.08
	hint.font_size = 34
	hint.outline_size = 9
	hint.pixel_size = 0.007
	hint.visibility_range_end = 20.0
	plate_area.add_child(hint)

	var crate := Crate.instantiate() as RigidBody3D
	crate.name = "CacheCrate"
	crate.position = Vector3(-1.85, 0.10, 2.05)
	crate.set("pickup_id", "dungeon_cache_crate" if room_id.is_empty() else room_id + "_crate")
	crate.set("map_id", map_id)
	crate.set("visual_size", 1.0)
	crate.set("return_radius", 8.0)
	circuit.add_child(crate)

	var chest := make_chest(map_id, loot)
	if not room_id.is_empty():
		chest.region_id = room_id + "_chest"
	chest.chest_circuit_path = NodePath("..")
	chest.chest_component_id = "door"
	circuit.add_child(chest)

	var plate := Component.new()
	plate.name = "Plate"
	plate.component_id = "plate"
	plate.kind = "plate"
	plate.label = "Поставить ящик на плиту"
	plate.target_path = NodePath("../WeightPlate")
	plate.character_weight = 0.0
	plate.required_weight = 2.5
	circuit.add_child(plate)
	var door := Component.new()
	door.name = "Door"
	door.component_id = "door"
	door.kind = "door"
	door.label = "Решётка тайника"
	door.target_path = NodePath("../Grate")
	door.clearance_path = NodePath("../Clearance")
	door.open_offset = Vector3(0, 1.9, 0)
	door.start_closed = true
	circuit.add_child(door)
	return circuit

static func _area(parent: Node3D, title: String, at: Vector3, size: Vector3) -> Area3D:
	var area := Area3D.new()
	area.name = title
	area.position = at
	area.collision_layer = 0
	area.collision_mask = 6
	_shape(area, Vector3.ZERO, size)
	parent.add_child(area)
	return area

static func _box(parent: CollisionObject3D, at: Vector3, size: Vector3, material: Material) -> void:
	_shape(parent, at, size)
	_mesh(parent, at, size, material)

static func _shape(parent: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var collision := CollisionShape3D.new()
	if not parent.has_node("Shape"):
		collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = at
	parent.add_child(collision)

static func _mesh(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	visual.position = at
	visual.mesh = mesh
	parent.add_child(visual)
	return visual
