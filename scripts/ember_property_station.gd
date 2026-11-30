extends "res://scripts/ember_mechanism_socket.gd"
## A held item stays the same world instance when changed or seated here.

const Parameters := preload("res://scripts/ember_item_parameters.gd")
var _cached_item := ""
var _cache_valid := false


func _ready() -> void:
	super._ready()
	var state: EmberExploreState = _circuit().progress_state
	if state != null: state.progress_changed.connect(_invalidate_occupant)


func accepts_carried_item(body: Node3D) -> bool:
	return is_instance_valid(component) and is_instance_valid(body) and str(body.get("item_id")) == component.socket_item_id


func prompt() -> String:
	if not is_instance_valid(component): return ""
	var caption := Parameters.description(component.property_rule)
	if component.kind == "property_charger":
		return "Настроить шар · " + caption if component.value else "Зарядник ждёт этап квеста"
	if not _occupant_id().is_empty(): return "Забрать предмет · " + caption
	return "Вставить предмет · " + caption


func activate_from(actor: Node3D) -> String:
	var circuit := _circuit()
	var state: EmberExploreState = circuit.progress_state if circuit != null else null
	if state == null or state.combat_party_locked or not circuit.diagnostics.is_empty():
		return "Механизм недоступен"
	if not is_instance_valid(actor) or not _reachable(actor):
		return "Подойди к гнезду"
	var held := _held_body(actor)
	if component.kind == "property_charger":
		if not component.value: return "Зарядник ждёт этап квеста"
		if not accepts_carried_item(held): return "Возьми подходящий предмет"
		return "Установлено: " + Parameters.description(component.property_rule) if held.change_carried_parameter(actor, component.property_rule) else "Предмет недоступен"
	var occupant := _occupant_id()
	if not occupant.is_empty():
		if held != null: return "Освободи руки"
		for body in get_tree().get_nodes_in_group("ember_world_item_bodies"):
			if body.pickup_id == occupant and body.progress_state == state and body.undock_item(actor, _socket_id()):
				return "Предмет в руках"
		return "Предмет ещё загружается"
	if not accepts_carried_item(held): return "Возьми подходящий предмет"
	if not Parameters.matches(held.item_parameters(), component.property_rule):
		return "Нужно: " + Parameters.description(component.property_rule)
	return "Предмет установлен" if held.dock_carried_item(actor, _socket_id(), global_transform) else "Предмет недоступен"


func sync_inserted_item() -> bool:
	var id := _occupant_id()
	if id.is_empty(): return false
	var row: Dictionary = _circuit().progress_state.world_items.get(id, {})
	return int(row.get("count", 0)) > 0 and row.get("itemId") == component.socket_item_id and Parameters.matches(row.get("properties", {}), component.property_rule)


func _occupant_id() -> String:
	if _cache_valid: return _cached_item
	var circuit := _circuit()
	var state: EmberExploreState = circuit.progress_state if circuit != null else null
	if state == null: return ""
	var socket := _socket_id()
	_cached_item = ""
	for id in state.world_items:
		var row: Dictionary = state.world_items[id]
		if row.get("socketId", "") == socket and int(row.get("count", 0)) > 0:
			_cached_item = id
			break
	_cache_valid = true
	return _cached_item


func _socket_id() -> String:
	return "world:" + _circuit().socket_flag_key(component.component_id)


func _invalidate_occupant() -> void:
	_cache_valid = false


func _held_body(actor: Node3D) -> Node3D:
	var held: WeakRef = actor.get_meta("ember_carried_item") if actor.has_meta("ember_carried_item") else null
	return held.get_ref() as Node3D if held != null else null


func _reachable(actor: Node3D) -> bool:
	if not is_finite(distance_to_world(actor.global_position)) or absf(global_position.y - actor.global_position.y) > _reach * 2.8:
		return false
	var excluded: Array[RID] = []
	if actor is CollisionObject3D: excluded.append(actor.get_rid())
	var first := actor.global_position + Vector3.UP * _reach
	var last := global_position + global_basis.z.normalized() * _reach * 0.16
	var ray := PhysicsRayQueryParameters3D.create(first, last, 1, excluded)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
