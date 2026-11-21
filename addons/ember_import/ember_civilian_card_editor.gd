@tool
extends AcceptDialog

const Session := preload("res://addons/ember_import/ember_game_systems_session.gd")
const DEFAULT_MODEL := preload("res://prefabs/items/shore_keeper_visual.tscn")

signal published(card_id: String)

var _session := Session.new()
var _name_field := LineEdit.new()
var _model_picker := OptionButton.new()
var _actions := OptionButton.new()
var _error := Label.new()
var _picker := EditorFileDialog.new()
var _model: PackedScene
var _browse := Button.new()


func setup(history: EditorUndoRedoManager, theme_style: Theme) -> void:
	title = "Карточка мирного NPC"
	ok_button_text = "Сохранить карточку"
	dialog_hide_on_ok = false
	theme = theme_style
	_session.configure(history)
	_session.published.connect(_publish)
	confirmed.connect(_save)
	canceled.connect(discard)
	add_cancel_button("Отмена")
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 440
	add_child(form)
	_add_label(form, "Имя")
	_name_field.placeholder_text = "Имя, видимое на карте"
	form.add_child(_name_field)
	_add_label(form, "Модель")
	var model_row := HBoxContainer.new()
	form.add_child(model_row)
	_model_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_picker.clip_text = true
	model_row.add_child(_model_picker)
	_model_picker.item_selected.connect(_choose_model)
	_browse.text = "Из файлов…"
	_browse.pressed.connect(func(): _picker.popup_centered_ratio(0.7))
	model_row.add_child(_browse)
	_add_label(form, "Разговор / цепочка действий")
	_actions.fit_to_longest_item = false
	form.add_child(_actions)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_error)
	_picker.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_picker.access = EditorFileDialog.ACCESS_RESOURCES
	_picker.add_filter("*.tscn", "Сцены Godot")
	_picker.add_filter("*.scn", "Двоичные сцены Godot")
	_picker.add_filter("*.glb", "Модели glTF")
	_picker.add_filter("*.gltf", "Сцены glTF")
	_picker.file_selected.connect(_browse_model)
	add_child(_picker)


func edit(card: EmberCivilianCard, default_model: PackedScene) -> void:
	_session.discard()
	if card == null:
		var id := "npc_" + Crypto.new().generate_random_bytes(10).hex_encode()
		if not _session.create("civilian", id, ""):
			return
	else:
		if not _session.open("civilian", {"path": card.resource_path, "resource": card}):
			return
	var draft := _session.draft as EmberCivilianCard
	title = "Новый мирный NPC" if card == null else "Изменить карточку NPC"
	_name_field.text = draft.display_name
	_name_field.editable = not draft.act_character
	_model_picker.disabled = draft.act_character
	_browse.visible = not draft.act_character
	_model = draft.model if draft.model != null else (default_model if default_model != null else DEFAULT_MODEL)
	_fill_models()
	_fill_actions(draft.action_id)
	_error.text = ""
	popup_centered(Vector2i(490, 0))
	_name_field.grab_focus()


func discard() -> void:
	_session.discard()
	_picker.hide()
	hide()


func _add_label(parent: Control, text: String) -> void:
	var caption := Label.new()
	caption.text = text
	parent.add_child(caption)


func _fill_models() -> void:
	_model_picker.clear()
	var models: Array[PackedScene] = EmberMapLoader.WorldPresets.npc_models.duplicate()
	if not _model in models:
		models.append(_model)
	for model in models:
		var label := model.resource_name
		if label.is_empty():
			label = "Модель хранителя берега" if model == DEFAULT_MODEL else model.resource_path.get_file().get_basename()
		_model_picker.add_item(label)
		var index := _model_picker.item_count - 1
		_model_picker.set_item_metadata(index, model)
		if model == _model:
			_model_picker.select(index)


func _choose_model(index: int) -> void:
	_model = _model_picker.get_item_metadata(index) as PackedScene


func _browse_model(path: String) -> void:
	var model := load(path) as PackedScene
	if model == null:
		_error.text = "Выберите 3D-сцену или импортированную модель."
		return
	_model = model
	_fill_models()
	_error.text = ""


func _fill_actions(current: String) -> void:
	_actions.clear()
	_actions.add_item("Без разговора")
	_actions.set_item_metadata(0, "")
	_actions.select(0)
	for action_id in EmberActionCatalog.ids():
		var document := EmberActionCatalog.document(action_id)
		var caption := str(document.get("nameRu", action_id))
		_actions.add_item("%s · %s" % [caption, action_id] if caption != action_id else action_id)
		var index := _actions.item_count - 1
		_actions.set_item_metadata(index, action_id)
		if action_id == current:
			_actions.select(index)
	if not current.is_empty() and _actions.selected == 0:
		_actions.add_item("Связь отсутствует · " + current)
		_actions.set_item_metadata(_actions.item_count - 1, current)
		_actions.select(_actions.item_count - 1)


func _save() -> void:
	_session.set_value("display_name", _name_field.text.strip_edges())
	_session.set_value("model", _model)
	_session.set_value("action_id", _actions.get_selected_metadata())
	if _session.save():
		discard()
	else:
		_error.text = _session.last_error


func _publish() -> void:
	published.emit(_session.path.get_file().get_basename())
