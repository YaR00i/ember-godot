@tool
extends RefCounted
## Authoring for the existing EmberRegion transition and spawn nodes.

const EXIT := "Выход"
const ARRIVAL := "Прибытие"


static func map_for(scene: Node) -> EmberMapLoader:
	if not is_instance_valid(scene) or scene.scene_file_path.is_empty(): return null
	var map := scene as EmberMapLoader
	if map == null: map = scene.get_node_or_null("Map") as EmberMapLoader
	if map == null or not is_instance_valid(map.authored_terrain3d) or not map.has_node("Regions"): return null
	if EmberMapTransition.scene_path(map.map_id) != scene.scene_file_path: return null
	return map


static func make_endpoint(regions: Node3D, gate: Vector3, arrival: Vector3, width: float, unit: float) -> Dictionary:
	var inward := Vector3(arrival.x - gate.x, 0.0, arrival.z - gate.z)
	if inward.length() < unit * 1.5: return {}
	var world_basis := Basis.looking_at(inward.normalized())
	var to_local := regions.global_transform.affine_inverse()
	return {
		"exit_transform": to_local * Transform3D(world_basis, gate),
		"arrival_transform": to_local * Transform3D(world_basis, arrival),
		"size": Vector3(width, 2.6, 1.0) * unit,
	}


static func build_end(endpoint: Dictionary, map_id: String, target_id: String, token: String) -> Node3D:
	var passage := Node3D.new()
	passage.name = "Переход к %s" % target_id
	var exit := EmberRegion.new()
	exit.name = EXIT
	exit.collision_layer = 0
	exit.collision_mask = 0
	exit.monitoring = false
	exit.monitorable = false
	exit.region_id = token + "_exit"
	exit.map_id = map_id
	exit.target_map_id = target_id
	exit.target_region_id = token + "_arrival"
	exit.transform = endpoint.exit_transform
	passage.add_child(exit)
	var box := BoxShape3D.new()
	box.size = endpoint.size
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = box
	shape.position.y = box.size.y * 0.5 - box.size.z * 0.15
	exit.add_child(shape)
	var arrival := EmberRegion.new()
	arrival.name = ARRIVAL
	arrival.kind = "arrival"
	arrival.collision_layer = 0
	arrival.collision_mask = 0
	arrival.monitoring = false
	arrival.monitorable = false
	arrival.region_id = exit.target_region_id
	arrival.map_id = map_id
	arrival.transform = endpoint.arrival_transform
	passage.add_child(arrival)
	return passage


static func add_end(scene: Node, regions: Node3D, passage: Node3D) -> void:
	regions.add_child(passage, true)
	passage.owner = scene
	var exit := passage.get_node(EXIT)
	exit.owner = scene
	exit.get_node("Shape").owner = scene
	passage.get_node(ARRIVAL).owner = scene
