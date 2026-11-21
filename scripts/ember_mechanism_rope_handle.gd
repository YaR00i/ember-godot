extends "res://scripts/ember_interact.gd"

var rope: Area3D

func _ready() -> void:
	var reach := CollisionShape3D.new()
	reach.name = "Shape"
	var sphere := SphereShape3D.new()
	sphere.radius = rope.radius * 6.0
	reach.shape = sphere
	add_child(reach)
	super._ready()

func distance_to_world(world: Vector3) -> float:
	# Let F prefer the crate when standing at its pickup point. The rope
	# remains selectable by approaching its loose end on the other side.
	return super.distance_to_world(world) + rope.radius * 3.0

func refresh_runtime_binding() -> void:
	monitoring = false
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(rope): add_to_group("ember_interact")

func runtime_route(_flags: Variant = null) -> Dictionary:
	return {"available": is_instance_valid(rope) and rope.is_available(), "primary": true, "scriptId": ""}

func prompt() -> String:
	return "Взять конец верёвки"

func activate_from(actor: Node3D) -> String:
	return rope.grab(actor)
