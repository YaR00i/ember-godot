@tool
extends RefCounted

const Item := preload("res://scripts/ember_world_item_3d.gd")
const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")
const Example := preload("res://content/editor/mechanism_templates/example_orb_quest.tres")


static func add_objects(scene: Node3D) -> Dictionary:
	var result := {}
	for spec in [["ice", "IceStation", -3.0], ["code", "CodeStation", 0.0], ["socket", "SocketStation", 3.0]]:
		var marker := Marker3D.new()
		marker.position = Vector3(spec[2], 0.6, 0.0)
		result[spec[0]] = attach(scene, marker, spec[1])
	var door := AnimatableBody3D.new()
	door.sync_to_physics = false
	door.position = Vector3(6, 0.5, 0)
	result.door = attach(scene, door, "Door")
	var clearance := Area3D.new()
	clearance.position = door.position
	attach(scene, clearance, "Clearance")
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	clearance.add_child(shape)
	shape.owner = scene
	var orb := Item.new()
	orb.pickup_id = "orb_fixture_item"
	orb.item_id = "mechanism_orb"
	orb.map_id = "orb_fixture"
	orb.carryable = true
	orb.visual_size = 1.0
	orb.position = Vector3(0, 0.7, 2)
	attach(scene, orb, "Orb")
	return result


static func bind(document: Dictionary, circuit: Node3D, targets: Dictionary) -> void:
	for row in document.nodes:
		var target: Node = targets.get(str(row.get("original_id", _id(row.label))))
		if target == null: continue
		row.target = str(circuit.get_path_to(target))
		row.erase("pending_binding")
		if row.kind == "door":
			row.clearance = str(circuit.get_path_to(target.get_parent().get_node("Clearance")))


static func _id(label: String) -> String:
	return {"Зарядник льда": "ice", "Зарядник кода": "code", "Гнездо шара": "socket", "Дверь": "door"}.get(label, "")


static func attach(parent: Node3D, child: Node3D, label: String) -> Node3D:
	child.name = label
	parent.add_child(child)
	child.owner = parent
	return child
