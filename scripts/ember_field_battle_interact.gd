@tool
extends EmberInteract

const FIELD := preload("res://scripts/ember_field_encounter.gd")

@export_node_path("Node3D") var field_path: NodePath


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		add_to_group(FIELD.OBJECT_ENTRIES)


func field_host() -> Node3D:
	if field_path.is_empty():
		return null
	var host := get_node_or_null(field_path)
	return host as Node3D if host != null and host.get_script() == FIELD else null


func _ready() -> void:
	if not Engine.is_editor_hint():
		super._ready()


func refresh_runtime_binding() -> void:
	if Engine.is_editor_hint():
		return
	if activation_mode == "press":
		add_to_group("ember_interact")
	else:
		remove_from_group("ember_interact")
	collision_mask = 2 if activation_mode == "enter" else 0
	set_deferred("monitoring", activation_mode == "enter")


func runtime_route(_flags_override: Variant = null) -> Dictionary:
	var host := field_host()
	return {"available": true, "scriptId": "", "primary": true} if Engine.is_editor_hint() else {
		"available": host != null and host.field_spawn_is_open(),
		"scriptId": "", "primary": true
	}


func _on_body_entered(body: Node3D) -> void:
	if activation_mode == "enter" and body is EmberPlayer:
		activate_from.call_deferred(body)


func prompt() -> String:
	return note if not note.is_empty() else "Начать бой"


func activate_from(actor: Node3D) -> String:
	var host := field_host()
	if host == null or not actor is EmberPlayer:
		return "Боевой площадке нужен объект привязки."
	if not host.field_entry_ready():
		return ""
	var error: Error = host.engage("player")
	if error == OK or error == ERR_BUSY:
		return ""
	return host.last_error if not host.last_error.is_empty() else "Встреча сейчас недоступна."


func _get_configuration_warnings() -> PackedStringArray:
	return ["Укажите боевую площадку."] if field_host() == null else []
