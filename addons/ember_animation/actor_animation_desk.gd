
@tool
extends VBoxContainer
## Authoring view for the same actor and clip references consumed by runtime.

const Assignments = preload("res://scripts/ember_actor_animations.gd")
const Profile = preload("res://addons/animation_workshop/profile.gd")
const Action = preload("res://addons/animation_workshop/action.gd")
const VARIANTS := "res://content/animation_workshop/variants"

signal primary_preview_requested
signal starting_item_changed
signal arm_spacing_changed
signal preview_requested(entity: Dictionary, reference: Dictionary)
signal native_entity_selected(entity: Dictionary)
signal status_changed(message: String)

var entity_picker: OptionButton
var starting_item: OptionButton
var primary_row: HBoxContainer
var primary_label: Label
var primary_picker: OptionButton
var primary_weapon := ""
var primary_scroll: ScrollContainer
var primary_steps: VBoxContainer
var add_primary_step: MenuButton
var preview_primary: Button
var slot_group: OptionButton
var section_picker: OptionButton
var add_slot_button: Button
var slot_dialog: ConfirmationDialog
var slot_name: LineEdit
var slot_section: OptionButton
var slot_item: OptionButton
var slot_role: OptionButton
var slot_notice: Label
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
var _profile_clips := {}
var _defaults := {}
var _supported := {}


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = SIZE_EXPAND_FILL
	entity_picker = OptionButton.new()
	entity_picker.clip_text = true
	add_child(entity_picker)
	entity_picker.item_selected.connect(_choose_actor)
	refresh_entities()
	starting_item = OptionButton.new()
	starting_item.tooltip_text = "Предмет при появлении. Положение берётся из сохранённого крепления. Для применения нажми «Сохранить назначения»."
	add_child(starting_item)
	starting_item.item_selected.connect(_change_starting_item)
	slot_group = OptionButton.new()
	slot_group.add_item("Все слоты")
	slot_group.set_item_metadata(0, "")
	slot_group.add_item("Движения тела")
	slot_group.set_item_metadata(1, "@body")
	var items: Dictionary = Profile.read(preload(Assignments.EQUIPMENT_LIBRARY)).items
	for item in items:
		var prefix := "Снасти · " if items[item].has("activity_binding") else "Оружие · "
		slot_group.add_item(prefix + str(items[item].title))
		slot_group.set_item_metadata(slot_group.item_count - 1, item)
	add_child(slot_group)
	slot_group.item_selected.connect(_filter_slots)
	var slot_tools := HFlowContainer.new()
	add_child(slot_tools)
	section_picker = _options(slot_tools, [["Все разделы", ""], ["Боевые", "combat"], ["Вне боя", "field"]])
	section_picker.item_selected.connect(_filter_slots)
	add_slot_button = _button("Создать слот…", _open_slot_dialog, slot_tools)
	_build_slot_dialog()
	slots = ItemList.new()
	slots.custom_minimum_size.y = 166
	add_child(slots)
	slots.item_selected.connect(_choose_slot)
	primary_row = HBoxContainer.new()
	add_child(primary_row)
	primary_label = Label.new()
	primary_row.add_child(primary_label)
	primary_picker = OptionButton.new()
	primary_picker.fit_to_longest_item = false
	primary_picker.size_flags_horizontal = SIZE_EXPAND_FILL
	primary_picker.tooltip_text = "Первый приём серии. Остальные выбираются через «Добавить удар…». Штатное действие сбрасывает серию. Нажми «Сохранить назначения», чтобы применить выбор."
	primary_row.add_child(primary_picker)
	primary_picker.item_selected.connect(_change_primary)
	primary_scroll = ScrollContainer.new()
	primary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(primary_scroll)
	primary_steps = VBoxContainer.new()
	primary_steps.size_flags_horizontal = SIZE_EXPAND_FILL
	primary_scroll.add_child(primary_steps)
	var series_tools := HFlowContainer.new()
	add_child(series_tools)
	add_primary_step = MenuButton.new()
	add_primary_step.text = "Добавить удар…"
	series_tools.add_child(add_primary_step)
	preview_primary = _button("Просмотр серии…", primary_preview_requested.emit, series_tools)
	add_primary_step.get_popup().id_pressed.connect(_append_primary_step)
	current = _label("")
	_button("Показать назначенный", show_assigned)
	search = LineEdit.new()
	search.placeholder_text = "Поиск совместимых клипов…"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_query): _filter())
	add_child(search)
	variants_only = CheckBox.new()
	variants_only.text = "Варианты"
	variants_only.tooltip_text = "Отдельно сохранённые клипы и отличающиеся варианты профилей."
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


func _options(parent: Control, rows: Array) -> OptionButton:
	var picker := OptionButton.new()
	parent.add_child(picker)
	for row in rows:
		picker.add_item(row[0])
		picker.set_item_metadata(picker.item_count - 1, row[1])
	return picker


func _build_slot_dialog() -> void:
	slot_dialog = ConfirmationDialog.new()
	add_child(slot_dialog)
	slot_dialog.ok_button_text = "Создать слот"
	slot_dialog.dialog_hide_on_ok = false
	var form := VBoxContainer.new()
	slot_dialog.add_child(form)
	slot_name = LineEdit.new()
	slot_name.placeholder_text = "Название, например «Высокая стойка»"
	slot_name.max_length = 80
	form.add_child(slot_name)
	slot_section = _options(form, [["Боевые", "combat"], ["Вне боя", "field"]])
	slot_role = _options(form, [["Действие · один раз", "action"], ["Стойка · повторять", "stance"]])
	var items: Dictionary = Profile.read(preload(Assignments.EQUIPMENT_LIBRARY)).items
	var options := [["Пустые руки", ""]]
	for id in items:
		if not items[id].has("activity_binding"): options.append([items[id].title, id])
	slot_item = _options(form, options)
	slot_notice = Label.new()
	form.add_child(slot_notice)
	slot_dialog.confirmed.connect(_create_slot)


func _open_slot_dialog() -> void:
	slot_dialog.title = "Новый слот · " + String(entity.name)
	slot_notice.text = ""
	slot_name.clear()
	slot_role.select(0)
	slot_section.select(1 if section_picker.get_selected_metadata() == "field" else 0)
	slot_item.select(0)
	for i in slot_item.item_count:
		if slot_item.get_item_metadata(i) == slot_group.get_selected_metadata(): slot_item.select(i)
	slot_dialog.popup_centered(Vector2i(370, 240))
	slot_name.grab_focus()


func _create_slot() -> void:
	var after := draft.duplicate(true)
	var id: String = after.add_slot(entity.id, slot_name.text, slot_section.get_selected_metadata(), slot_item.get_selected_metadata(), slot_role.get_selected_metadata())
	if id.is_empty():
		slot_notice.text = "Введи название, которое ещё свободно в этой группе."
		return
	slot_dialog.hide()
	slot_group.select(0)
	section_picker.select(slot_section.selected + 1)
	slot = id
	selection = {}
	shown = {}
	history.create_action("Создать слот")
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()
	_filter()
	show_assigned()
	status_changed.emit("Слот создан. Выбери клип сейчас или сохрани пустой слот.")


func _filter_slots(_index: int) -> void:
	_refresh_slots()
	if slots.item_count > 0: _choose_slot(0)
	else:
		slot = ""
		selection = {}
		_show({})
		_refresh_slots()


func selected_definition() -> Dictionary:
	return draft.authored_slots(entity.id).get(slot, {}) if draft != null and not entity.is_empty() else {}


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
	return draft != null and (draft.primary_transitions != saved.primary_transitions or draft.primary_windows != saved.primary_windows or draft.primary_slots != saved.primary_slots or draft.starting_actions != saved.starting_actions or draft.custom_slots != saved.custom_slots or draft.actors != saved.actors or draft.arm_spacing_degrees != saved.arm_spacing_degrees or draft.held_motion_fits != saved.held_motion_fits)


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

	_refresh_slot_defaults()


func start() -> void:
	saved = Assignments.read(storage_path)
	draft = saved.duplicate(true)
	refresh_sources()
	if entity_picker.item_count > 0:
		entity_picker.select(0)
		_choose_actor(0)


func _refresh_slot_defaults() -> void:
	_defaults.clear()
	_supported.clear()
	for actor in _entities:
		var stock := Assignments.library_for(Assignments.stock_reference(actor, &"")) if actor.family == "vroid" else null
		var supported := Assignments.slots_for(actor, stock)
		var defaults := {}
		for key: String in supported:
			defaults[key] = Assignments.default_clip(actor, key, stock)
		_defaults[actor.id] = defaults
		_supported[actor.id] = supported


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
	var profiles := Profile.library_paths()
	var canonical_index := profiles.find(Assignments.EQUIPMENT_LIBRARY)
	if canonical_index >= 0: profiles.remove_at(canonical_index)
	profiles.insert(0, Assignments.EQUIPMENT_LIBRARY)
	_profile_clips.clear()
	for path in profiles:
		var library := load(path) as AnimationLibrary
		var profile := Profile.read(library)
		if profile.get("rig", {}).get("roles", {}).get("hips") != Profile.ROLES.hips: continue
		var shared := path == Assignments.EQUIPMENT_LIBRARY
		_index_source({"model": profile.scene, "library": path, "family": "vroid"}, "Общие движения" if shared else profile.title, library)
	_profile_clips.clear()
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
	var profile := Profile.read(library)
	for key in library.get_animation_list():
		var clip := library.get_animation(key)
		if key == &"RESET" or not _keyed(clip, reference.family == "vroid"): continue
		var inherited := false
		if not profile.is_empty():
			var previous: Array = _profile_clips.get(key, [])
			for other in previous:
				if _same_pose_tracks(other.clip, clip, other.rest, profile.rig.rest):
					inherited = true
					break
			if not inherited:
				previous.append({"clip":clip, "rest":profile.rig.rest})
				_profile_clips[key] = previous
		var title := String(Action.settings(clip).get("title", clip.resource_name))
		if title.is_empty() or title == String(key): title = _motion_title(key)
		if not str(Action.settings(clip).get("weapon", "")).is_empty(): title += " (" + String(key).replace("_", " ").capitalize() + ")"
		var row := reference.duplicate()
		row.weapon = Action.settings(clip).get("weapon", "")
		row.handoff = clip.has_marker(&"grip") or clip.has_marker(&"release")
		var alternate: bool = not profile.is_empty() and reference.library != Assignments.EQUIPMENT_LIBRARY
		var section := "Варианты мастерской" if alternate else pack
		row.merge({"clip": String(key), "title": title, "pack": section, "origin":pack, "alternate":alternate, "inherited": inherited}, true)
		_clip_index.append(row)


static func _keyed(clip: Animation, skeleton_only := false) -> bool:
	for t in clip.get_track_count():
		if not clip.track_is_enabled(t) or clip.track_get_key_count(t) == 0: continue
		if not skeleton_only or (clip.track_get_type(t) in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D] and clip.track_get_path(t).get_subname_count() == 1): return true
	return false


func _motion_title(key: String) -> String:
	var id := key.trim_suffix("_stowed")
	for slot_name: String in Assignments.HUMAN_SLOTS:
		var row: Array = Assignments.HUMAN_SLOTS[slot_name]
		if id in row.slice(1):
			var title := String(row[0])
			if id == "idle_alt" or id == "walk_adventure": title += " · вариант"
			return title + (" · оружие убрано" if key.ends_with("_stowed") else "")
	return {"staff_draw":"Посох · доставание всем телом", "staff_draw_transition":"Посох · переход к хвату",
		"staff_strike":"Посох · удар"}.get(key, key.replace("_", " ").capitalize())


## Compare rest-relative keyed values. Profiles can carry fewer secondary hair bones.
static func _same_pose_tracks(a: Animation, b: Animation, rest_a: Dictionary, rest_b: Dictionary) -> bool:
	if Action.settings(a) != Action.settings(b) or a.get_marker_names() != b.get_marker_names(): return false
	if not is_equal_approx(a.length, b.length) or a.loop_mode != b.loop_mode: return false
	for marker in a.get_marker_names():
		if not is_equal_approx(a.get_marker_time(marker), b.get_marker_time(marker)): return false
	var remaining := {}
	for j in b.get_track_count():
		var path := b.track_get_path(j)
		if path.get_subname_count() != 1: return false
		remaining[[path.get_subname(0), b.track_get_type(j)]] = j
	for i in a.get_track_count():
		var path := a.track_get_path(i)
		if path.get_subname_count() != 1: return false
		var bone := path.get_subname(0)
		if not rest_b.has(bone) and String(bone).begins_with("J_Sec_"): continue
		var kind := a.track_get_type(i)
		var key := [bone,kind]
		if not remaining.has(key) or not rest_a.has(bone) or not rest_b.has(bone): return false
		var j: int = remaining[key]
		remaining.erase(key)
		if a.track_get_key_count(i) != b.track_get_key_count(j) or a.track_is_enabled(i) != b.track_is_enabled(j) or a.track_get_interpolation_type(i) != b.track_get_interpolation_type(j) or a.track_get_interpolation_loop_wrap(i) != b.track_get_interpolation_loop_wrap(j): return false
		var from: Transform3D = rest_a[bone]
		var to: Transform3D = rest_b[bone]
		for k in a.track_get_key_count(i):
			if not is_equal_approx(a.track_get_key_time(i,k), b.track_get_key_time(j,k)) or not is_equal_approx(a.track_get_key_transition(i,k), b.track_get_key_transition(j,k)): return false
			var v: Variant = a.track_get_key_value(i,k)
			var w: Variant = b.track_get_key_value(j,k)
			if kind == Animation.TYPE_ROTATION_3D:
				var expected: Quaternion = to.basis.get_rotation_quaternion() * from.basis.get_rotation_quaternion().inverse() * v
				if absf(expected.normalized().dot(w.normalized())) < 0.999999: return false
			elif kind == Animation.TYPE_POSITION_3D:
				if (to.origin + (v - from.origin)).distance_to(w) > 0.00002: return false
			elif v != w: return false
	return remaining.is_empty()


func _choose_actor(index: int) -> void:
	var previous_family: String = entity.get("family", "")
	entity = entity_picker.get_item_metadata(index)
	if previous_family != entity.family:
		search.clear()
		variants_only.set_pressed_no_signal(false)
	slot_group.visible = entity.family == "vroid"
	section_picker.visible = slot_group.visible
	add_slot_button.visible = slot_group.visible
	if not slot_group.visible:
		slot_group.select(0)
		section_picker.select(0)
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
	_filter()
	_refresh_slots()
	show_assigned()


func _refresh_starting_item() -> void:
	starting_item.visible = entity.family == "vroid"
	if not starting_item.visible: return
	starting_item.clear()
	var actor: String = entity.id
	var inherit := actor.begins_with("civilian/")
	if inherit:
		starting_item.add_item("При появлении · как у мирных NPC")
		starting_item.set_item_metadata(0, null)
	starting_item.add_item("При появлении · без предмета")
	starting_item.set_item_metadata(starting_item.item_count - 1, "")
	var library := preload(Assignments.EQUIPMENT_LIBRARY)
	for key: String in _supported.get(actor, {}):
		if not library.has_animation(key): continue
		var action := Action.settings(library.get_animation(key))
		if action.get("slot") != "equip": continue
		var title: String = _supported[actor][key][0]
		starting_item.add_item("При появлении · " + title)
		starting_item.set_item_metadata(starting_item.item_count - 1, key)
	var selected = draft.starting_actions.get(actor, null if inherit else "")
	for index in starting_item.item_count:
		if starting_item.get_item_metadata(index) == selected:
			starting_item.select(index)
			break


func _change_starting_item(index: int) -> void:
	var after := draft.duplicate(true)
	var key = starting_item.get_item_metadata(index)
	if key == null or (key == "" and not String(entity.id).begins_with("civilian/")):
		after.starting_actions.erase(entity.id)
	else:
		after.starting_actions[entity.id] = key
	if after.starting_actions == draft.starting_actions: return
	history.create_action("Предмет при появлении · " + String(entity.name))
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func _refresh_slots() -> void:
	_refresh_starting_item()
	slots.clear()
	var supported: Dictionary = _supported.get(entity.id, {}).duplicate()
	var authored: Dictionary = draft.authored_slots(entity.id) if entity.family == "vroid" else {}
	var items: Dictionary = Profile.read(preload(Assignments.EQUIPMENT_LIBRARY)).items
	for id in authored:
		var def: Dictionary = authored[id]
		var label := str(items.get(def.weapon, {}).get("title", "Пустые руки"))
		var role := "стойка" if def.role == "stance" else "действие"
		supported[id] = ["%s · %s (%s)" % [label, def.title, role], id, def.weapon]
	var group: String = slot_group.get_selected_metadata()
	var section: String = section_picker.get_selected_metadata()
	for key: String in supported:
		var label_row: Array = supported[key]
		var weapon: String = label_row[2] if label_row.size() > 2 and (authored.has(key) or key not in Assignments.HUMAN_SLOTS) else ""
		var category: String = authored.get(key, {}).get("section", "field" if weapon.is_empty() else "combat")
		if not section.is_empty() and category != section: continue
		if group == "@body" and not weapon.is_empty(): continue
		if group not in ["", "@body"] and weapon != group: continue
		var active := _effective(saved, key)
		var text := String(label_row[0]) if key not in Assignments.HUMAN_SLOTS and entity.family == "vroid" else "%s · %s" % [label_row[0], _title(active)]
		var i := slots.add_item(text)
		slots.set_item_metadata(i, key)
		slots.set_item_tooltip(i, "%s\nID · %s" % [_title(active), key])
		if slot == key: slots.select(i)
	var selected: Array = supported.get(slot, [])
	primary_weapon = selected[2] if selected.size() > 2 and slot not in Assignments.HUMAN_SLOTS else ""
	if group not in ["", "@body"]: primary_weapon = group
	_refresh_primary(items)
	var persisted := _effective(saved, slot)
	var pending := _effective(draft, slot)
	current.text = "Сохранено · " + _title(persisted)
	if pending != persisted: current.text += "\nПосле сохранения · " + _title(pending)
	save_button.disabled = not has_changes()
	_update_actions()


func _refresh_primary(items: Dictionary) -> void:
	primary_row.visible = entity.family == "vroid" and not items.get(primary_weapon, {}).has("activity_binding")
	primary_scroll.visible = false
	preview_primary.visible = primary_row.visible
	add_primary_step.visible = primary_row.visible
	if not primary_row.visible: return
	primary_label.text = "ЛКМ · " + str(items.get(primary_weapon, {}).get("title", "Пустые руки"))
	primary_picker.clear()
	var actor := str(entity.id)
	var inherit := actor.begins_with("civilian/")
	if inherit:
		primary_picker.add_item("Как у мирных NPC")
		primary_picker.set_item_metadata(0, null)
	primary_picker.add_item("Штатное действие")
	primary_picker.set_item_metadata(primary_picker.item_count - 1, "")
	var options: Dictionary = draft.primary_options(actor, primary_weapon)
	for id in options:
		primary_picker.add_item(options[id])
		primary_picker.set_item_metadata(primary_picker.item_count - 1, id)
	var selected: Variant = draft.primary_slots.get(actor, {}).get(primary_weapon, null if inherit else "")
	var steps := _primary_sequence()
	preview_primary.disabled = steps.is_empty()
	preview_primary.tooltip_text = "Выбери первый приём по ЛКМ." if steps.is_empty() else "Проиграть серию на персонаже и настроить окно продолжения."
	if selected != null and not steps.is_empty(): selected = steps[0]
	if selected != null and selected != "" and not options.has(selected):
		primary_picker.add_item("Слот недоступен · действует штатное")
		primary_picker.set_item_metadata(primary_picker.item_count - 1, selected)
	for index in primary_picker.item_count:
		if primary_picker.get_item_metadata(index) == selected:
			primary_picker.select(index)
			break

	for child in primary_steps.get_children():
		primary_steps.remove_child(child)
		child.queue_free()
	var popup := add_primary_step.get_popup()
	popup.clear()
	for id in options:
		popup.add_item(options[id])
		popup.set_item_metadata(popup.item_count - 1, id)
	add_primary_step.visible = not steps.is_empty() and not options.is_empty()
	for step in range(1, steps.size()):
		var row := HBoxContainer.new()
		primary_steps.add_child(row)
		var label := Label.new()
		label.text = "Удар %d" % (step + 1)
		row.add_child(label)
		var picker := OptionButton.new()
		picker.fit_to_longest_item = false
		picker.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(picker)
		for id in options:
			picker.add_item(options[id])
			picker.set_item_metadata(picker.item_count - 1, id)
			if id == steps[step]: picker.select(picker.item_count - 1)
		if not options.has(steps[step]):
			picker.add_item("Слот недоступен")
			picker.select(picker.item_count - 1)
			picker.set_item_disabled(picker.item_count - 1, true)
		picker.item_selected.connect(_replace_primary_step.bind(step, picker))
		_button("↑", _move_primary_step_up.bind(step), row).tooltip_text = "Переместить удар раньше"
		_button("×", _remove_primary_step.bind(step), row).tooltip_text = "Удалить удар из серии"

	primary_scroll.visible = steps.size() > 1
	if primary_scroll.visible:
		var row_height: float = primary_steps.get_child(0).get_combined_minimum_size().y
		primary_scroll.custom_minimum_size.y = mini(steps.size() - 1, 3) * (row_height + primary_steps.get_theme_constant("separation"))


func _primary_sequence() -> PackedStringArray:
	return Action.primary_sequence(draft.primary_slots_for(entity.id).get(primary_weapon)).duplicate()


func _append_primary_step(id: int) -> void:
	var popup := add_primary_step.get_popup()
	var steps := _primary_sequence()
	steps.append(popup.get_item_metadata(popup.get_item_index(id)))
	_store_primary(steps)


func _replace_primary_step(option: int, step: int, picker: OptionButton) -> void:
	var steps := _primary_sequence()
	steps[step] = picker.get_item_metadata(option)
	_store_primary(steps)


func _move_primary_step_up(step: int) -> void:
	var steps := _primary_sequence()
	var prior := steps[step - 1]
	steps[step - 1] = steps[step]
	steps[step] = prior
	_store_primary(steps)


func _remove_primary_step(step: int) -> void:
	var steps := _primary_sequence()
	steps.remove_at(step)
	_store_primary(steps)


func _change_primary(index: int) -> void:
	var choice: Variant = primary_picker.get_item_metadata(index)
	var steps := _primary_sequence()
	if choice == null or choice == "" or steps.is_empty():
		_store_primary(choice)
	else:
		steps[0] = choice
		_store_primary(steps)


func edit_primary_transition(key: String, settings: Dictionary, actor: String, weapon: String) -> void:
	var after := draft.duplicate(true)
	after.set_primary_transition(actor, weapon, key, settings)
	if after.primary_transitions == draft.primary_transitions: return
	history.create_action("Переход между приёмами")
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func edit_primary_window(seconds: float, actor: String, weapon: String) -> void:
	var after := draft.duplicate(true)
	after.set_primary_window(actor, weapon, seconds)
	if after.primary_windows == draft.primary_windows: return
	history.create_action("Окно продолжения серии")
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func _store_primary(binding: Variant) -> void:
	var after := draft.duplicate(true)
	after.set_primary_slot(entity.id, primary_weapon, binding)
	if after.primary_slots == draft.primary_slots: return
	history.create_action("Серия по ЛКМ")
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func _effective(document: Resource, key: String) -> Dictionary:
	if entity.is_empty() or key.is_empty() or document == null: return {}
	var reference: Dictionary = Assignments.human_choice(document, entity.id, key) if entity.family == "vroid" else document.choice(entity.id, key)
	return _defaults.get(entity.id, {}).get(key, {}) if reference.is_empty() else reference


func _title(reference: Dictionary) -> String:
	if reference.is_empty(): return "Клип не назначен"
	for entry in _clip_index:
		if _matches_reference(entry, reference): return entry.title
	return String(reference.get("clip", "")).replace("_", " ")


func _filter() -> void:
	results.clear()
	if entity.is_empty(): return
	var definition := selected_definition()
	var words := search.text.to_lower().replace("_", " ").split(" ", false)
	for row in _clip_index:
		if row.family != entity.family or row.inherited: continue
		if not definition.is_empty() and (row.get("handoff", false) or (not str(row.get("weapon", "")).is_empty() and row.weapon != definition.weapon)): continue
		if row.alternate and not variants_only.button_pressed: continue
		if variants_only.button_pressed and not row.alternate and not row.library.begins_with(variants_directory + "/"):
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
		results.set_item_tooltip(i, "%s · %s" % [row.title, row.origin])
		if _matches_reference(row, selection): results.select(i)


func _choose_clip(index: int) -> void:
	selection = (results.get_item_metadata(index) as Dictionary).duplicate()
	_show(selection)


func _show(reference: Dictionary) -> void:
	shown = reference.duplicate()
	_update_actions()
	preview_requested.emit(entity, shown)


func show_assigned() -> void:
	_show(_effective(draft, slot))


func _update_actions() -> void:
	candidate.text = "В просмотре · " + _title(shown) if not shown.is_empty() else ""
	if not shown.is_empty():
		var usage := PackedStringArray()
		for entry in _entities:
			var keys: Array = _supported.get(entry.id, {}).keys()
			keys.append_array(saved.authored_slots(entry.id).keys())
			for key: String in keys:
				var reference: Dictionary = Assignments.human_choice(saved, entry.id, key) if entry.family == "vroid" else saved.choice(entry.id, key)
				if reference.is_empty():
					if entry.family == "vroid" and key not in Assignments.HUMAN_SLOTS: continue
					reference = _defaults[entry.id][key]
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
	var equipment := preload(Assignments.EQUIPMENT_LIBRARY)
	if not selected_definition().is_empty() or (entity.family == "vroid" and slot not in Assignments.HUMAN_SLOTS and equipment.has_animation(slot)):
		var model := (load(entity.model) as PackedScene).instantiate()
		var rig := Assignments.Review.skeleton_in(model)
		var clip := Assignments.clip_for(shown, Assignments.player_in(model), rig)
		var error := ""
		if not selected_definition().is_empty():
			error = Assignments.configure_authored_clip(clip, selected_definition(), Profile.read(equipment), rig)
		else:
			error = Assignments.equipment_clip_error(clip, equipment.get_animation(slot), rig) if clip != null else "Несовместимый скелет."
		model.free()
		if not error.is_empty():
			status_changed.emit(error)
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


func edit_held_fit(slot_id: String, context: String, degrees: Vector3) -> void:
	if entity.get("family") != "vroid" or draft == null: return
	var after := draft.duplicate(true)
	after.set_held_fit(entity.id, slot_id, context, degrees)
	if after.held_motion_fits == draft.held_motion_fits: return
	history.create_action("Хват в движении · " + String(entity.name))
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func edit_arm_spacing(degrees: float) -> void:
	if entity.get("family") != "vroid" or draft == null: return
	if is_equal_approx(degrees, draft.arm_spacing_for(entity.id)): return
	var after := draft.duplicate(true)
	after.set_arm_spacing(entity.id, degrees)
	history.create_action("Развод рук · " + String(entity.name))
	history.add_do_method(_set_draft.bind(after))
	history.add_undo_method(_set_draft.bind(draft))
	history.commit_action()


func _set_draft(value: Resource) -> void:
	var carry_changed: bool = draft.starting_action_for(entity.id) != value.starting_action_for(entity.id)
	var angle_changed: bool = draft.arm_spacing_degrees != value.arm_spacing_degrees or draft.held_motion_fits != value.held_motion_fits
	draft = value
	if not _supported.get(entity.id, {}).has(slot) and selected_definition().is_empty():
		slot = ""
		selection = {}
		_show({})
	_refresh_slots()
	if angle_changed: arm_spacing_changed.emit()
	if carry_changed: starting_item_changed.emit()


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


func create_variant(adjusted: Animation = null, adjusted_model := "", reversed := false) -> void:
	if shown.is_empty(): return
	var source := Assignments.library_for(shown)
	var id := StringName(shown.clip)
	if source == null or not source.has_animation(id): return
	var clip := (source.get_animation(id) if adjusted == null else adjusted).duplicate() as Animation
	var model := String(shown.model) if adjusted_model.is_empty() else adjusted_model
	var title := _title(shown) + " · " + String(entity.name)
	if reversed:
		var data := Action.settings(clip)
		if data.get("slot") in ["equip", "unequip"] and not str(data.get("weapon", "")).is_empty():
			id = StringName(str(data.weapon) + ("_stow" if data.slot == "unequip" else "_draw"))
		title = "%s · обратно · %s" % [data.get("title", _title(shown)), entity.name]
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

