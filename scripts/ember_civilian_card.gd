@tool
class_name EmberCivilianCard
extends Resource

const Characters = preload("res://scripts/ember_character_library.gd")
const ROOT := Characters.CARDS

@export var civilian_id := ""
@export var act_character := false
@export var display_name := "":
	set(value):
		display_name = value
		emit_changed()
@export var model: PackedScene:
	set(value):
		model = value
		emit_changed()
@export var action_id := "":
	set(value):
		action_id = value
		emit_changed()


func validation_errors() -> Array[String]:
	var errors: Array[String] = []
	if display_name.strip_edges().is_empty():
		errors.append("Введите имя персонажа.")
	if model == null or not model.resource_path.begins_with("res://") or not ResourceLoader.exists(model.resource_path, "PackedScene"):
		errors.append("Выберите сохранённую 3D-модель из проекта.")
	else:
		var visual := model.instantiate()
		if not visual is Node3D:
			errors.append("У сцены модели корневой узел должен быть 3D.")
		if visual != null:
			visual.free()
	if not action_id.is_empty() and EmberActionCatalog.owner(action_id).is_empty():
		errors.append("Цепочка разговора «%s» не найдена." % action_id)
	return errors


static func library() -> Array[Resource]:
	var result: Array[Resource] = []
	if not DirAccess.dir_exists_absolute(ROOT):
		return result
	for file in ResourceLoader.list_directory(ROOT):
		if file.get_extension() != "tres":
			continue
		var card := load(ROOT.path_join(file)) as Resource
		if (
			card != null and card.get_script() != null
			and card.get_script().resource_path == "res://scripts/ember_civilian_card.gd"
			and card.civilian_id == file.get_basename() and not card.display_name.is_empty()
		):
			result.append(card)
	return result
