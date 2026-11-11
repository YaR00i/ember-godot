@tool
extends StaticBody3D

@export var size := Vector3.ONE:
	set(value):
		size = value.max(Vector3.ONE * 0.01)
		if is_node_ready():
			_apply_size()


func _ready() -> void:
	_apply_size()


func _apply_size() -> void:
	var visual: MeshInstance3D = $Mesh
	var collider: CollisionShape3D = $Collision
	(visual.mesh as BoxMesh).size = size
	(collider.shape as BoxShape3D).size = size
	visual.position.y = size.y * 0.5
	collider.position.y = size.y * 0.5

