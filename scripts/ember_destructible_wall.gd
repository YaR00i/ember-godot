extends Node3D
## Owns the shared visual and collision of the wall. Each plug reads its own flag.
@export_node_path("MeshInstance3D") var visual_path: NodePath
@export_node_path("CollisionShape3D") var collision_path: NodePath

var _state: EmberExploreState
var _visual: MeshInstance3D
var _collision: CollisionShape3D
var _layer: int
var _mask: int
var _visible: bool
var _disabled: bool
var _active_flags := {}
var _applied := {}

func _ready() -> void:
	_state = get_node_or_null("/root/EmberExploreProgress") as EmberExploreState
	_visual = get_node_or_null(visual_path) as MeshInstance3D
	_collision = get_node_or_null(collision_path) as CollisionShape3D
	if _state == null or _visual == null or _collision == null: return
	_layer = _collision.get_parent().collision_layer
	_mask = _collision.get_parent().collision_mask
	_visible = _visual.visible
	_disabled = _collision.disabled
	_state.progress_changed.connect(_sync)
	refresh_roles()

func _exit_tree() -> void:
	if _state != null and _state.progress_changed.is_connected(_sync):
		_state.progress_changed.disconnect(_sync)
		_visual.visible = _visible
		_collision.set_deferred("disabled", _disabled)
	_active_flags.clear()
	_applied.clear()
	request_ready()

func refresh_roles() -> void:
	_active_flags.clear()
	for role in get_parent().get_children():
		var id := str(role.get_meta("mechanism_role_id", ""))
		if id.is_empty() or not has_node(NodePath(id)): continue
		var section := role.get_node_or_null("BreakableSection")
		if section != null: _active_flags[id] = section.destroyed_flag
	_sync()

func _sync() -> void:
	if _state == null or _visual == null or _collision == null: return
	var destroyed := {}
	for id in _active_flags:
		if _state.flags.get(_active_flags[id], false): destroyed[id] = true
	if _applied == destroyed and _visual.visible == (_visible and destroyed.is_empty()): return
	_applied = destroyed
	var any_destroyed := not destroyed.is_empty()
	var pieces := get_children()
	_visual.visible = _visible and not any_destroyed
	_collision.set_deferred("disabled", _disabled or any_destroyed)
	for piece: StaticBody3D in pieces:
		var id := str(piece.get_meta("wall_opening_id", ""))
		var active := any_destroyed and not destroyed.has(id)
		piece.visible = _visible and active
		piece.set_deferred("collision_layer", _layer if active and not _disabled else 0)
		piece.set_deferred("collision_mask", _mask if active and not _disabled else 0)

func accepts_hit_collider(id: String, collider: Node) -> bool:
	return collider == get_node_or_null(NodePath(id))
