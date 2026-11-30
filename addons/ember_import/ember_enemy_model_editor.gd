@tool
extends AcceptDialog

signal model_chosen(member: Node3D, scene: PackedScene)

const PRESETS := {
	"Кабан": preload("res://prefabs/items/gobkit_shore_boar.scn"),
	"Лесная лиса": preload("res://prefabs/creatures/forest_fox.tscn"),
	"Панцирный жук": preload("res://prefabs/creatures/armored_beetle.tscn"),
	"Запрудник": preload("res://prefabs/creatures/bank_beaver.tscn"),
}

var _member: Node3D
var _choice := OptionButton.new()
var _file := EditorFileDialog.new()
var _error := Label.new()


func _ready() -> void:
	ok_button_text = "Применить модель"
	dialog_hide_on_ok = false
	add_cancel_button("Отмена")
	confirmed.connect(_apply)
	canceled.connect(discard)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice.fit_to_longest_item = false
	row.add_child(_choice)
	var browse := Button.new()
	browse.text = "Из файлов…"
	browse.pressed.connect(func(): _file.popup_centered_ratio(0.7))
	row.add_child(browse)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_error)
	_file.access = EditorFileDialog.ACCESS_RESOURCES
	_file.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	for filter in ["*.tscn", "*.scn", "*.glb", "*.gltf"]:
		_file.add_filter(filter)
	_file.file_selected.connect(_browse)
	add_child(_file)


func edit(member: Node3D, current: PackedScene) -> void:
	_member = member
	title = "Модель · " + str(member.get("field_display_name"))
	_choice.clear()
	_error.text = ""
	for label in PRESETS:
		_add(label, PRESETS[label])
	for model in EmberMapLoader.WorldPresets.npc_models:
		_add(model.resource_path.get_file().get_basename(), model)
	if current != null:
		_select_or_add(current)
	popup_centered()


func discard() -> void:
	_file.hide()
	hide()
	_member = null


func _add(label: String, model: PackedScene) -> void:
	_choice.add_item(label)
	_choice.set_item_metadata(_choice.item_count - 1, model)


func _select_or_add(model: PackedScene) -> void:
	for index in _choice.item_count:
		var candidate := _choice.get_item_metadata(index) as PackedScene
		if candidate.resource_path == model.resource_path:
			_choice.select(index)
			return
	_add(model.resource_path.get_file().get_basename(), model)
	_choice.select(_choice.item_count - 1)


func _browse(path: String) -> void:
	var model := load(path) as PackedScene
	if model == null:
		_error.text = "Выберите сохранённую 3D-модель из проекта."
		return
	_select_or_add(model)
	_error.text = ""


func _apply() -> void:
	if not is_instance_valid(_member) or not _member.is_inside_tree():
		discard()
		return
	var scene := _choice.get_selected_metadata() as PackedScene
	var instance := scene.instantiate() if scene != null else null
	if not instance is Node3D:
		if instance != null:
			instance.free()
		_error.text = "У сцены модели должен быть корневой 3D-узел."
		return
	instance.free()
	model_chosen.emit(_member, scene)
	discard()
