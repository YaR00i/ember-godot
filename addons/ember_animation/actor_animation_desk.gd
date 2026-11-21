
@tool
extends VBoxContainer
## Authoring view for the same actor and clip references consumed by runtime.

const Assignments = preload("res://scripts/ember_actor_animations.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const VARIANTS := "res://content/animation_workshop/variants"

signal preview_requested(entity: Dictionary, reference: Dictionary)
signal native_entity_selected(entity: Dictionary)
signal status_changed(message: String)

var entity_picker: OptionButton
var slots: ItemList
var search: LineEdit
var variants_only: CheckBox
var results: ItemList
var current: Label
var candidate: Label
var assign_button: Button
var save_button: Button
var variant_button: Button
var entity: Dictionary
var slot := ""
var selection: Dictionary
var shown: Dictionary
var saved: Resource
var draft: Resource
var history := UndoRedo.new()
var storage_path := Assignments.PATH
var variants_directory := VARIANTS
var _clip_index: Array[Dictionary] = []
var _entities: Array[Dictionary] = []


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = SIZE_EXPAND_FILL
	entity_picker = OptionButton.new()
	entity_picker.clip_text = true
	add_child(entity_picker)
	entity_picker.item_selected.connect(_choose_actor)
	refresh_entities()
	slots = ItemList.new()
	slots.custom_minimum_size.y = 166
	add_child(slots)
	slots.item_selected.connect(_choose_slot)
	current = _label("")
	_button("Показать назначенный", show_assigned)
	search = LineEdit.new()
	search.placeholder_text = "Поиск совместимых клипов…"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_query): _filter())
	add_child(search)
	variants_only = CheckBox.new()
	variants_only.text = "Мои варианты"
	variants_only.toggled.connect(func(_enabled): _filter())
	add_child(variants_only)
	results = ItemList.new()
	results.custom_minimum_size.y = 172
	results.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(results)
	results.item_selected.connect(_choose_clip)
	candidate = _label("")
	assign_button = _button("Назначить выбранный клип", assign_selected)
	assign_button.theme_type_variation = &"WorkshopPrimaryButton"
	variant_button = _button("Создать отдельный вариант", create_variant)
	var actions := HFlowContainer.new()
	add_child(actions)
	_button("Вернуть штатный", _change.bind({}), actions)
	var history_menu := MenuButton.new()
	history_menu.text = "⋯"
	history_menu.tooltip_text = "История назначений"
	actions.add_child(history_menu)
	var popup := history_menu.get_popup()
	popup.add_item("Отменить", 0)
	popup.add_item("Повторить", 1)
	popup.add_item("Отбросить несохранённые назначения", 2)
	popup.id_pressed.connect(_history_command)
	save_button = _button("Сохранить назначения", save_assignments)
	save_button.theme_type_variation = &"WorkshopPrimaryButton"


func _history_command(id: int) -> void:
	match id:
		0: history.undo()
		1: history.redo()
		2: discard_assignments()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(history):
		history.free()


func mount_library(host: Control) -> void:
	for control in [search, variants_only, results, candidate, assign_button, variant_button]:
		control.reparent(host, false)


func has_changes() -> bool:
	return draft != null and draft.actors != saved.actors


func refresh_entities() -> void:
	var previous: String = entity.get("id", "")
	_entities = Assignments.entities()
	entity_picker.clear()
	for entry in _entities:
		entity_picker.add_item(entry.name)
		var index := entity_picker.item_count - 1
		entity_picker.set_item_metadata(index, entry)
		if entry.id == previous:
			entity_picker.select(index)
			entity = entry


func start() -> void:
	saved = Assignments.read(storage_path)
	draft = saved.duplicate(true)
	refresh_sources()
	if entity_picker.item_count > 0:
		entity_picker.select(0)
		_choose_actor(0)


func refresh_sources() -> void:
	_clip_index.clear()
	for entry in _entities:
		if entry.family != "vroid":
			_index_source(Assignments.stock_reference(entry, &""), entry.name)
	_index_source({"model": Assignments.MIRA_MODEL, "library": Assignments.MIRA_LIBRARY, "family": "vroid"}, "Движения игры · Ember")
	_index_source({"model": Assignments.HOSHI_MODEL, "library": Assignments.HUMAN_LIBRARY, "family": "vroid"}, "Общие движения VRoid")
	var packs := "res://content/animation_workshop/mixamo"
	var manifest := packs.path_join("library_index.json")
	if FileAccess.file_exists(manifest):
		var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
		if entries is Dictionary:
			for record in entries.get("libraries", []):
				_index_source({"model": record.scene, "library": packs.path_join(record.file), "family": "vroid"}, record.title)
	for path in Profile.library_paths():
		var library := load(path) as AnimationLibrary
		var profile := Profile.read(library)
		if profile.get("rig", {}).get("roles", {}).get("hips") != Profile.ROLES.hips: continue
		_index_source({"model": profile.scene, "library": path, "family": "vroid"}, profile.title, library)
	var variants := DirAccess.get_files_at(variants_directory) if DirAccess.dir_exists_absolute(variants_directory) else PackedStringArray()
	for filename in variants:
		if filename.get_extension() != "res": continue
		var path := variants_directory.path_join(filename)
		var library := load(path) as AnimationLibrary
		if library == null: continue
		var origin: Dictionary = library.get_meta(&"ember_clip_origin", {})
		if origin.is_empty(): continue
		_index_source({"model": origin.model, "library": path, "family": origin.family}, "Варианты Ember", library)
	_clip_index.sort_custom(func(a: Dictionary, b: Dictionary): return String(a.title).naturalnocasecmp_to(b.title) < 0)
	_filter()


func _index_source(reference: Dictionary, pack: String, library: AnimationLibrary = null) -> void:
	if library == null: library = Assignments.library_for(reference, true)
	if library == null: return
	for key in library.get_animation_list():
		var clip := library.get_animation(key)
		var title := String(Action.settings(clip).get("title", clip.resource_name))
		if title.is_empty(): title = String(key).replace("_", " ")
		var row := reference.duplicate()
		row.merge({"clip": String(key), "title": title, "pack": pack}, true)
		_clip_index.append(row)


func _choose_actor(index: int) -> void:
	var previous_family: String = entity.get("family", "")
	entity = entity_picker.get_item_metadata(index)
	if previous_family != entity.family:
		search.clear()
		variants_only.set_pressed_no_signal(false)
	slot = ""
	selection.clear()
	shown.clear()
	_refresh_slots()
	_filter()
	if slots.item_count > 0:
		slots.select(0)
		_choose_slot(0)
	else:
		native_entity_selected.emit(entity)


func _choose_slot(index: int) -> void:
	slot = slots.get_item_metadata(index)
	_refresh_slots()
	show_assigned()


func _refresh_slots() -> void:
	slots.clear()
	var supported := Assignments.slots_for(entity)
	for key: String in supported:
		var label_row: Array = supported[key]
		var active := _effective(saved, key)
		var text := "%s · %s" % [label_row[0], _title(active)]
		var i := slots.add_item(text)
		slots.set_item_metadata(i, key)
		slots.set_item_tooltip(i, text)
		if slot == key: slots.select(i)
	var persisted := _effective(saved, slot)
	var pending := _effective(draft, slot)
	current.text = "Сохранено · " + _title(persisted)
	if pending != persisted: current.text += "\nПосле сохранения · " + _title(pending)
	save_button.disabled = draft.actors == saved.actors
	_update_actions()


func _effective(document: Resource, key: String) -> Dictionary:
	if entity.is_empty() or key.is_empty() or document == null: return {}
	var reference: Dictionary = Assignments.human_choice(document, entity.id, key) if entity.family == "vroid" else document.choice(entity.id, key)
	return Assignments.default_clip(entity, key) if reference.is_empty() else reference


func _title(reference: Dictionary) -> String:
	for entry in _clip_index:
		if _matches_reference(entry, reference): return entry.title
	return String(reference.get("clip", "")).replace("_", " ")


func _filter() -> void:
	results.clear()
	if entity.is_empty(): return
	var words := search.text.to_lower().replace("_", " ").split(" ", false)
	for row in _clip_index:
		if row.family != entity.family: continue
		if variants_only.button_pressed and not row.library.begins_with(variants_directory + "/") and not (row.library.begins_with("user://") and "_variant" in row.clip):
			continue
		var haystack := ("%s %s %s" % [row.title, row.clip, row.pack]).to_lower().replace("_", " ")
		var matches := true
		for word in words:
			if not haystack.contains(word):
				matches = false
				break
		if not matches: continue
		var text := "%s · %s" % [row.title, row.pack]
		var i := results.add_item(text)
		results.set_item_metadata(i, row)
		results.set_item_tooltip(i, text)
		if _matches_reference(row, selection): results.select(i)


func _choose_clip(index: int) -> void:
	selection = (results.get_item_metadata(index) as Dictionary).duplicate()
	_show(selection)


func _show(reference: Dictionary) -> void:
	shown = reference.duplicate()
	_update_actions()
	if not shown.is_empty(): preview_requested.emit(entity, shown)


func show_assigned() -> void:
	_show(_effective(draft, slot))


func _update_actions() -> void:
	candidate.text = "В просмотре · " + _title(shown) if not shown.is_empty() else ""
	if not shown.is_empty():
		var usage := PackedStringArray()
		for entry in _entities:
			for key: String in Assignments.slots_for(entry):
				var reference: Dictionary = Assignments.human_choice(saved, entry.id, key) if entry.family == "vroid" else saved.choice(entry.id, key)
				if reference.is_empty(): reference = Assignments.default_clip(entry, key)
				if _matches_reference(shown, reference):
					usage.append(entry.name)
					break
		if not usage.is_empty(): candidate.text += "\nИспользуется: " + ", ".join(usage)
	var valid := not slot.is_empty() and not shown.is_empty()
	assign_button.disabled = not valid
	variant_button.disabled = not valid


func assign_selected() -> void:
	if assign_button.disabled: return
	if not String(shown.get("library", "")).begins_with("res://") and not String(shown.get("library", "")).is_empty():
		status_changed.emit("Создай отдельный вариант в проекте, чтобы назначить личный клип в игру.")
		return
	_change(shown)


func _change(reference: Dictionary) -> void:
	if slot.is_empty(): return
	var link := {}
	for field in ["model", "library", "clip", "family"]:
		if reference.has(field): link[field] = reference[field]
	if link == draft.choice(entity.id, slot): return
	var before := draft.duplicate(true)
	var after := draft.duplicate(true)
	after.assign(entity.id, slot, link)
	history.create_action("Назначить анимацию")
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(before))
	history.commit_action()


func _set_draft(value: Resource) -> void:
	draft = value
	_refresh_slots()


func discard_assignments() -> void:
	history.clear_history()
	_set_draft(saved.duplicate(true))
	show_assigned()
	status_changed.emit("Возвращены сохранённые назначения.")


func save_assignments() -> bool:
	var error: Error = draft.save(storage_path)
	if error != OK:
		status_changed.emit("Не удалось сохранить назначения. " + error_string(error))
		return false
	saved = draft.duplicate(true)
	_refresh_slots()
	status_changed.emit("Назначения сохранены. Остров прочитает их при запуске.")
	return true


func create_variant(adjusted: Animation = null, adjusted_model := "") -> void:
	if shown.is_empty(): return
	var source := Assignments.library_for(shown)
	var id := StringName(shown.clip)
	if source == null or not source.has_animation(id): return
	var clip := (source.get_animation(id) if adjusted == null else adjusted).duplicate() as Animation
	var model := String(shown.model) if adjusted_model.is_empty() else adjusted_model
	var title := _title(shown) + " · " + String(entity.name)
	clip.resource_name = title
	var action := Action.settings(clip).duplicate()
	if not action.is_empty():
		action.title = title
		clip.set_meta(Action.META, action)
	var result := AnimationLibrary.new()
	result.add_animation(id, clip)
	result.set_meta(&"ember_clip_origin", {"model": model, "family": shown.family})
	var path := variants_directory.path_join("%s-%d.res" % [String(id).validate_filename(), Time.get_ticks_usec()])
	var error := DirAccess.make_dir_recursive_absolute(variants_directory)
	if error == OK: error = ResourceSaver.save(result, path)
	if error != OK:
		status_changed.emit("Не удалось сохранить вариант. " + error_string(error))
		return
	selection = {"model": model, "family": shown.family, "library": path, "clip": String(id)}
	search.clear()
	variants_only.set_pressed_no_signal(true)
	refresh_sources()
	_show(selection)
	status_changed.emit("«%s» сохранён в проекте. Назначь его выбранному слоту." % title)


func _matches_reference(left: Dictionary, right: Dictionary) -> bool:
	return not right.is_empty() and left.library == right.library and left.model == right.model and left.clip == right.clip


func _button(title: String, callback: Callable, host: Control = null) -> Button:
	var button := Button.new()
	button.text = title
	(self if host == null else host).add_child(button)
	button.pressed.connect(callback)
	return button


func _label(value: String) -> Label:
	var control := Label.new()
	control.text = value
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(control)
	return control

