@tool
extends Resource

enum Kind { CHOICE, INTEGER }

@export var parameter_id := ""
@export var display_name := ""
@export var kind: Kind = Kind.CHOICE
@export var values: Array[Dictionary] = []


static func valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64 or id.begins_with("-") or id.begins_with("_"): return false
	return id.replace("-", "_").is_valid_ascii_identifier() or (
		id[0].is_valid_int() and ("p" + id.replace("-", "_")).is_valid_ascii_identifier())


static func integer_valid(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value == floorf(value) and value >= 0 and value <= 999999


func value_entry(id: String) -> Dictionary:
	for row in values:
		if row.get("id") == id: return row
	return {}


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if not valid_id(parameter_id) or parameter_id != parameter_id.to_lower():
		errors.append("У параметра нужен ID латиницей в нижнем регистре.")
	if display_name.strip_edges().is_empty(): errors.append("Введи название параметра.")
	if kind == Kind.CHOICE and values.is_empty(): errors.append("Добавь хотя бы одно значение.")
	var seen := {}
	for row in values:
		var id := str(row.get("id", ""))
		var legal := valid_id(id) and id == id.to_lower() if kind == Kind.CHOICE else (
			id.is_valid_int() and integer_valid(id.to_int()) and id == str(id.to_int()))
		if not legal:
			errors.append("Некорректный ID значения «%s»." % id)
		elif seen.has(id):
			errors.append("Значение «%s» уже существует." % id)
		seen[id] = true
		if kind == Kind.CHOICE and str(row.get("label", "")).strip_edges().is_empty():
			errors.append("Введи название значения «%s»." % id)
		var effect: Variant = row.get("effect")
		if effect != null and (not effect is PackedScene or not effect.resource_path.begins_with("res://")
				or not _scene_is_3d(effect)):
			errors.append("Эффект «%s» должен быть сохранённой 3D-сценой." % id)
	return errors


static func _scene_is_3d(scene: PackedScene) -> bool:
	var state := scene.get_state()
	if state.get_node_count() == 0: return false
	var root_type := state.get_node_type(0)
	if not root_type.is_empty(): return ClassDB.is_parent_class(root_type, &"Node3D")
	var base := state.get_node_instance(0)
	return base != null and base != scene and _scene_is_3d(base)
