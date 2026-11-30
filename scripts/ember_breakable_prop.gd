extends StaticBody3D
## The authored body stays bound to the graph after its collision and visual disappear.
@export var destroyed_flag := ""
@export var fragments: PackedScene
@export var hit_feedback := "Объект разрушен"
@export_node_path("Node3D") var visual_path: NodePath
@export_node_path("MeshInstance3D") var wall_visual_path: NodePath
@export_node_path("CollisionShape3D") var wall_collision_path: NodePath
@export_node_path("StaticBody3D") var wall_remainder_path: NodePath
var _state: EmberExploreState
var _wall_visual: MeshInstance3D
var _wall_collision: CollisionShape3D
var _wall_remainder: StaticBody3D
var _wall_layer := 0
var _wall_visible := true
var _section: Node3D
var _section_shapes: Array[CollisionShape3D] = []
var _section_visible := true
var _body_shape: CollisionShape3D
var _applied_destroyed: Variant = null

func _ready() -> void:
	_body_shape = get_node_or_null("BodyShape") as CollisionShape3D
	if not wall_visual_path.is_empty():
		_wall_visual = get_node_or_null(wall_visual_path) as MeshInstance3D
		_wall_collision = get_node_or_null(wall_collision_path) as CollisionShape3D
		_wall_remainder = get_node_or_null(wall_remainder_path) as StaticBody3D
		if is_instance_valid(_wall_visual) and is_instance_valid(_wall_collision):
			_wall_visible = _wall_visual.visible
			_wall_layer = _wall_collision.get_parent().collision_layer
	if has_meta("mechanism_object_path"):
		_section = get_node_or_null(get_meta("mechanism_object_path")) as Node3D
		if _section != null and wall_visual_path.is_empty() and not has_meta("wall_fragment_size"):
			_section_visible = _section.visible
			for node in _section.find_children("*", "CollisionShape3D", true, false):
				if node.get_parent() != self and not node.disabled:
					_section_shapes.append(node)
	_state = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	if _state != null:
		_state.progress_changed.connect(_sync)
	_sync()

func _exit_tree() -> void:
	if _state != null and _state.progress_changed.is_connected(_sync):
		_state.progress_changed.disconnect(_sync)
	if is_instance_valid(_section) and _applied_destroyed == true:
		_set_section_destroyed(false)
	_section_shapes.clear()
	_applied_destroyed = null
	request_ready()

func is_destroyed() -> bool:
	return _state != null and bool(_state.flags.get(destroyed_flag, false))

func reset_flag_keys() -> PackedStringArray:
	return PackedStringArray([destroyed_flag]) if not destroyed_flag.is_empty() else PackedStringArray()

func receive_world_hit(_actor: Node3D, direction: Vector3) -> bool:
	if _state == null or _state.combat_party_locked or destroyed_flag.is_empty() or is_destroyed():
		return false
	if not _state.set_flag(destroyed_flag, true):
		return false
	if fragments != null:
		var effect := fragments.instantiate() as Node3D
		if effect != null:
			get_tree().current_scene.add_child(effect)
			if _section == null or _body_shape == null:
				effect.play(global_transform, 1.0, direction)
			elif _wall_visual != null or has_meta("wall_fragment_size"):
				_play_sized_fragments(effect, direction)
			else:
				_play_section_fragments(effect, direction)
	return true

func world_hit_feedback() -> String:
	return hit_feedback

func accepts_hit_collider(collider: Node) -> bool:
	if _section == null: return false
	var partition := _wall_partition()
	if partition != null:
		return collider == _section or partition.accepts_hit_collider(str(get_parent().get_meta("mechanism_role_id")), collider)
	if has_meta("wall_fragment_size") and wall_visual_path.is_empty(): return false
	return _section == collider or _section.is_ancestor_of(collider)

func _wall_partition() -> Node:
	if _section == null or not get_parent().has_meta("mechanism_role_id"): return null
	var partition := _section.get_node_or_null("WallPartition")
	var id := str(get_parent().get_meta("mechanism_role_id"))
	return partition if partition != null and partition.has_node(NodePath(id)) else null

func _play_section_fragments(effect: Node3D, direction: Vector3) -> void:
	var parts: Array[Node] = _section.find_children("*", "MeshInstance3D", true, false).filter(
		func(node): return node.mesh != null and node.visible and node.get_meta("break_fragment", true)
	)
	if _section is MeshInstance3D and _section.mesh != null:
		parts.push_front(_section)
	if parts.size() >= 2 and parts.size() <= 24:
		for child in effect.get_children():
			effect.remove_child(child)
			child.queue_free()
		for part in parts:
			var fragment := MeshInstance3D.new()
			fragment.mesh = part.mesh
			fragment.material_override = part.material_override
			for surface in part.mesh.get_surface_count():
				fragment.set_surface_override_material(surface, part.get_surface_override_material(surface))
			fragment.transform = global_transform.affine_inverse() * part.global_transform
			effect.add_child(fragment)
		effect.play(global_transform, 1.0, direction, _body_shape.position)
	else:
		_play_sized_fragments(effect, direction)

func _play_sized_fragments(effect: Node3D, direction: Vector3) -> void:
	var size: Vector3 = get_meta("wall_fragment_size") if has_meta("wall_fragment_size") else (_body_shape.shape as BoxShape3D).size
	var pose := global_transform.translated_local(_body_shape.position - Vector3.UP * size.y * 0.5)
	if get_meta("wall_axis", 0) == 2:
		pose.basis = pose.basis.rotated(pose.basis.y.normalized(), -PI * 0.5)
		size = Vector3(size.z, size.y, size.x)
	pose = pose.scaled_local(size / Vector3(0.8, 0.74, 0.75))
	effect.play(pose, 1.0, direction)

func _sync() -> void:
	var destroyed := is_destroyed()
	if destroyed == _applied_destroyed: return
	_applied_destroyed = destroyed
	var intact := not destroyed
	if _section != null:
		_set_section_destroyed(destroyed)
	var visual := get_node_or_null(visual_path) as Node3D
	if visual != null:
		visual.visible = intact
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", not intact)

func _set_section_destroyed(destroyed: bool) -> void:
	if _wall_partition() != null: return
	if is_instance_valid(_wall_visual) and is_instance_valid(_wall_collision) and is_instance_valid(_wall_remainder):
		_wall_visual.visible = _wall_visible and not destroyed
		_wall_collision.set_deferred("disabled", destroyed)
		_wall_remainder.visible = _wall_visible and destroyed
		_wall_remainder.set_deferred("collision_layer", _wall_layer if destroyed else 0)
		return
	if not wall_visual_path.is_empty() or has_meta("wall_fragment_size"): return
	_section.visible = _section_visible and not destroyed
	for shape in _section_shapes:
		if is_instance_valid(shape): shape.set_deferred("disabled", destroyed)
