extends "res://scripts/ember_interact.gd"
## Projection of one circuit component and one installed item in ExploreState.
const INSERT_SECONDS := 0.72
const SEAT_PHASE := 0.78
var component: Node
var _item: Node3D
var _shown_item_id := ""
var _actor: WeakRef
var _hero_id := ""
var _elapsed := 0.0
var _seated := false
var _definition: Dictionary
var _reach := 0.75


static func item_scene(item_id: String) -> PackedScene:
	var definition := EmberItemCatalog.definition(item_id)
	if str(definition.get("kind", "")) != "key":
		return null
	var path := str(definition.get("worldScene", ""))
	return load(path) as PackedScene if not path.is_empty() and ResourceLoader.exists(path, "PackedScene") else null


func _ready() -> void:
	_definition = EmberItemCatalog.definition(component.socket_item_id)
	var map := _circuit().binding_scene().get_node_or_null("Map") as EmberMapLoader
	if map != null and map.imported_tile_size > 0.0:
		_reach = map.imported_tile_size * 0.65
	super._ready()
	set_physics_process(false)


func refresh_runtime_binding() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	add_to_group("ember_interact")


func _circuit() -> Node:
	return component.get_parent() if is_instance_valid(component) else null


func _installed_id() -> String:
	var circuit := _circuit()
	if circuit == null or circuit.progress_state == null:
		return ""
	return str(circuit.progress_state.flags.get(circuit.socket_flag_key(component.component_id), ""))


func runtime_route(_flags: Variant = null) -> Dictionary:
	var circuit := _circuit()
	return {"available": circuit != null and circuit.diagnostics.is_empty(), "primary": true, "scriptId": ""}


func distance_to_world(world: Vector3) -> float:
	var offset := world - global_position
	offset.y = 0.0
	# An upright opening has an approach side. A floor or ceiling opening
	# can be approached from any horizontal direction.
	var normal := global_basis.z.normalized()
	normal.y = 0.0
	if normal.length_squared() > 0.01 and offset.dot(normal) <= 0.01:
		return INF
	return offset.length() if offset.length() <= _reach else INF


func prompt() -> String:
	if not _installed_id().is_empty():
		return "%s · заполнено" % component.label
	var item_name := str(_definition.get("nameRu", component.socket_item_id))
	var state := _progress()
	return ("Вставить: " if state != null and int(state.inventory.get(component.socket_item_id, 0)) > 0 else "Нужен предмет: ") + item_name


func activate_from(actor: Node3D) -> String:
	if not _installed_id().is_empty():
		return "Предмет уже вставлен"
	if _actor != null:
		return ""
	var state := _progress()
	if state == null or state.combat_party_locked:
		return "Гнездо недоступно"
	if int(state.inventory.get(component.socket_item_id, 0)) <= 0:
		return prompt()
	var player := actor as EmberPlayer
	if not is_instance_valid(player):
		return "Подойди к отверстию"
	if not is_finite(distance_to_world(player.global_position)) or absf(global_position.y - player.global_position.y) > player.tile_size * 1.8:
		return "Подойди к отверстию"
	var entry := global_position + global_basis.z.normalized() * player.tile_size * 0.12
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * player.tile_size * 0.65, entry, 1, [player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return "Гнездо закрыто препятствием"
	if not player.begin_socket_insertion(self):
		return "Освободи руки"
	if not _show_item(component.socket_item_id):
		player.end_socket_insertion(self)
		return "У предмета нет модели"
	_actor = weakref(player)
	_hero_id = player.controlled_hero_id
	_elapsed = 0.0
	_seated = false
	_item.global_transform = player.socket_item_hand_pose()
	set_physics_process(true)
	return ""


func hand_target() -> Dictionary:
	if _actor == null:
		return {}
	var phase := clampf(_elapsed / INSERT_SECONDS, 0.0, 1.0)
	var player := _actor.get_ref() as EmberPlayer
	if player == null:
		return {}
	var local_basis := global_basis.orthonormalized()
	var unit := player.tile_size
	var reach := smoothstep(0.08, 0.50, phase)
	var seat := smoothstep(0.50, SEAT_PHASE, phase)
	var start := player.global_position + Vector3.UP * unit * 0.86 + local_basis.x * unit * 0.22
	var entry := global_position + local_basis.z * unit * 0.22
	var point_position := start.lerp(entry, reach).lerp(global_position + local_basis.z * unit * 0.03, seat)
	return {"position": point_position, "normal": local_basis.z, "weight": smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(SEAT_PHASE, 1.0, phase))}


func _physics_process(delta: float) -> void:
	var player := _actor.get_ref() as EmberPlayer if _actor != null else null
	var state := _progress()
	if not is_instance_valid(player) or state == null or state.combat_party_locked or player.controlled_hero_id != _hero_id or player._ui_blocks_movement() or not runtime_available(state.flags):
		_finish(player)
		return
	_elapsed += delta
	var phase := clampf(_elapsed / INSERT_SECONDS, 0.0, 1.0)
	if not _seated:
		var hand := player.socket_item_hand_pose()
		var pose := global_transform
		var approach := pose.translated(global_basis.z.normalized() * player.tile_size * 0.22)
		if phase < 0.50:
			_item.global_transform = hand
		else:
			var advance := smoothstep(0.50, SEAT_PHASE, phase)
			_item.global_transform = hand.interpolate_with(approach, smoothstep(0.50, 0.58, phase)).interpolate_with(pose, advance)
		if phase >= SEAT_PHASE:
			var circuit := _circuit()
			_seated = state.install_socket_item(circuit.socket_flag_key(component.component_id), component.socket_item_id)
			if not _seated:
				_finish(player)
				return
			_item.transform = Transform3D.IDENTITY
	if phase >= 1.0:
		_finish(player)


func cancel_insertion() -> void:
	if _actor != null:
		_finish(_actor.get_ref() as EmberPlayer)


func _finish(player: EmberPlayer) -> void:
	if is_instance_valid(player):
		player.end_socket_insertion(self)
	_actor = null
	set_physics_process(false)
	sync_inserted_item()


func sync_inserted_item() -> bool:
	var installed := _installed_id()
	if _actor == null and installed != _shown_item_id:
		_show_item(installed)
	return not installed.is_empty()


func _show_item(item_id: String) -> bool:
	if is_instance_valid(_item):
		remove_child(_item)
		_item.queue_free()
	_item = null
	_shown_item_id = item_id
	if item_id.is_empty():
		return true
	var scene := item_scene(item_id)
	if scene == null:
		return false
	var instance := scene.instantiate()
	var visual := instance as Node3D
	if visual == null:
		instance.free()
		return false
	# Inventory presentation is never another physical/pickable world item.
	for node in visual.find_children("*", "CollisionObject3D", true, false):
		node.collision_layer = 0
		node.collision_mask = 0
	if visual is CollisionObject3D:
		visual.collision_layer = 0
		visual.collision_mask = 0
	_item = Node3D.new()
	_item.name = "InsertedItem"
	add_child(_item)
	visual.process_mode = Node.PROCESS_MODE_DISABLED
	_item.add_child(visual)
	return true
