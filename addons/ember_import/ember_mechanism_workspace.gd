@tool
extends Window
signal component_selected(circuit: Node3D, id: String)
signal group_selected(label: String)
signal note_selected
signal block_requested(kind: String)
signal document_result(message: String)
## Native scene authoring view. All changes use InspectorActions and the scene history.
const ZoneRules = preload("res://scripts/ember_object_zone_rules.gd")
const MechanismTemplate = preload("res://addons/ember_import/ember_mechanism_template.gd")
const TEMPLATE_DIR := "res://content/editor/mechanism_templates"
const Model = preload("res://scripts/ember_mechanism_graph.gd")
const Notes = preload("res://scripts/ember_mechanism_notes.gd")
const Groups = preload("res://scripts/ember_mechanism_groups.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const GraphPreview = preload("res://addons/ember_import/ember_mechanism_preview.gd")
const ItemParameters := preload("res://scripts/ember_item_parameters.gd")
var _scene: WeakRef
var _circuit: WeakRef
var _actions: RefCounted
var _current_scene := Callable()
var _create := Callable()
var _save := Callable()
var _picker: OptionButton
var _graph: GraphEdit
var _editor_body: VBoxContainer
var _toolbar: HBoxContainer
var _embedded := false
var _layout_circuit: WeakRef
var _revealed_circuit: WeakRef
var _fit_queued := false
var _message: Label
var _kind: OptionButton
var _name: LineEdit
var _target: OptionButton
var _crate: OptionButton
var _clearance: OptionButton
var _stop: OptionButton
var _motion_fields: VBoxContainer
var _waypoint_picker: OptionButton
var _waypoint_list: ItemList
var _return_on_off: CheckBox
var _waypoints := PackedStringArray()
var _start_closed: CheckBox
var _ease_door_motion: CheckBox
var _socket_item: OptionButton
var _companion_hero: OptionButton
var _companion_latch: OptionButton
var _companion_area: OptionButton
var _companion_start: OptionButton
var _pull_acceleration: SpinBox
var _seconds: SpinBox
var _settle: SpinBox
var _weight: SpinBox
var _actor_weight: SpinBox
var _hold: SpinBox
var _pulses: SpinBox
var _input_count: SpinBox
var _active_required: SpinBox
var _reset_on_wrong: CheckBox
var _logic_help: Label
var _presence_tag: LineEdit
var _lift: SpinBox
var _selected := ""
var _document := {}
var _signature := ""
var _property_fields: VBoxContainer
var _context_properties := false
var _remove_button: Button
# UI-only; restored through native editor state, never serialized into the scene.
var _form_circuit: WeakRef
var _form_id := ""
var _form_baseline := {}
var _drafts := {}
var _typed_numbers := {}
var _loading_form := false
var _draft_hint: Label
var _draft_picker: OptionButton
var _discard_form: Button
var _discard_all: Button
var _discard_confirm: ConfirmationDialog
var _apply_button: Button
var _template_menu: MenuButton
var _template_file: FileDialog
var _open_group := ""
var _membership := {}
var _group_back: Button
var _preview := GraphPreview.new()
var _preview_toggle: CheckButton
var _preview_controls: HFlowContainer
var _preview_summary: Label
var _preview_elapsed := 0.0
var _property_picker: OptionButton
var _element_picker: OptionButton
var _code_value: LineEdit
var _quest_picker: OptionButton
var _goal_picker: OptionButton
var _graph_host: WeakRef
var _expand_graph_button: Button

func _init() -> void:
	visible = false

func setup(scene: Node3D, actions: RefCounted, current_scene: Callable = Callable(), create: Callable = Callable(), save: Callable = Callable()) -> void:
	_scene = weakref(scene)
	_actions = actions
	_current_scene = current_scene
	_create = create
	_save = save
	title = "Ember · Механизмы"
	theme = WorkshopTheme.build(EditorInterface.get_editor_theme() if Engine.is_editor_hint() else ThemeDB.get_default_theme())
	min_size = Vector2i(980, 680)
	_build()
	_refresh()
	close_requested.connect(hide)
	if not _actions.scene_binding_changed.is_connected(_refresh): _actions.scene_binding_changed.connect(_refresh)
func root_circuit() -> Node3D:
	return _circuit.get_ref() as Node3D if _circuit != null else null
func focus_component(circuit: Node3D, id: String) -> void:
	if circuit == null: return
	_capture_form()
	if root_circuit() != circuit: _open_group = ""
	if not id.is_empty() and id != _selected:
		var owner_group: Dictionary = Groups.member_index(circuit.snapshot().get("groups", [])).get(id, {})
		_open_group = str(owner_group.get("id", ""))
	_circuit = weakref(circuit)
	_selected = id
	_refresh()
func _available() -> bool:
	return _scene != null and is_instance_valid(_scene.get_ref()) and (not _current_scene.is_valid() or _current_scene.call())
func _build() -> void:
	_editor_body = VBoxContainer.new()
	_editor_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_editor_body)
	_toolbar = HBoxContainer.new()
	_editor_body.add_child(_toolbar)
	var toolbar := _toolbar
	_picker = OptionButton.new()
	_picker.name = "MechanismCircuit"
	_picker.custom_minimum_size.x = 240
	_picker.fit_to_longest_item = false; _picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.item_selected.connect(func(_index):
		_circuit = weakref(_picker.get_selected_metadata())
		_selected = ""
		_render()
	)
	toolbar.add_child(_picker)
	_button(toolbar, "Создать набор", func():
		if not _available(): _message.text = "Карта сменилась. Открой окно заново."; return
		if _create.is_valid(): _create.call(); _refresh()
		else: _message.text = "Создание набора доступно в редакторе Godot."
	)
	_button(toolbar, "Отменить правку", _undo.bind(false))
	_button(toolbar, "Вернуть правку", _undo.bind(true))
	var save := _button(toolbar, "Сохранить сцену", _save_scene)
	save.tooltip_text = "Записать применённые изменения в сцену. Параметры формы сначала применяются к выбранному компоненту."
	_message = Label.new()
	_message.name = "MechanismMessage"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor_body.add_child(_message)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor_body.add_child(split)
	_graph = GraphEdit.new()
	_graph.name = "MechanismGraph"
	_graph.custom_minimum_size.x = 400
	_graph.show_arrange_button = false
	_graph.minimap_size = Vector2(140, 78)
	_graph.add_valid_left_disconnect_type(0)
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.right_disconnects = true
	_graph.connection_request.connect(connect_wire)
	_graph.disconnection_request.connect(disconnect_wire)
	_graph.delete_nodes_request.connect(_delete_nodes)
	_graph.node_selected.connect(func(node: Node): _select(str(node.name)))
	_graph.end_node_move.connect(_move_nodes)
	split.add_child(_graph)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 300
	split.add_child(scroll)
	var fields := VBoxContainer.new()
	_property_fields = fields
	fields.custom_minimum_size.x = 280
	scroll.add_child(fields)
	var hint := Label.new()
	hint.text = "Проведи провод от выхода справа к входу слева.\nСнять провод — потянуть за подключённый вход.\nПеремещение карточки не двигает объект на карте."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(hint)
	_kind = OptionButton.new()
	_kind.name = "MechanismKind"
	for key in Model.LABELS:
		_kind.add_item(str(Model.LABELS[key])); _kind.set_item_metadata(_kind.item_count - 1, key)
	_kind.select(2)
	_kind.item_selected.connect(func(_i): _fill_bindings())
	fields.add_child(_kind)
	_name = LineEdit.new()
	_name.name = "MechanismLabel"
	_name.placeholder_text = "Название компонента"
	fields.add_child(_name)
	_target = _field_picker(fields, "Объект на карте", "MechanismTarget")
	_crate = _field_picker(fields, "Ящик для плиты", "MechanismCrate")
	_clearance = _field_picker(fields, "Зона безопасности двери", "MechanismClearance")
	_stop = _field_picker(fields, "Конечная точка", "MechanismStop")
	_build_motion_fields(fields)
	_start_closed = CheckBox.new()
	_start_closed.text = "Начинать закрытой"
	fields.add_child(_start_closed)
	_start_closed.toggled.connect(func(_on): _capture_form())
	_ease_door_motion = CheckBox.new()
	_ease_door_motion.text = "Плавный разгон и остановка"
	fields.add_child(_ease_door_motion)
	_ease_door_motion.toggled.connect(func(_on): _capture_form())
	_socket_item = _field_picker(fields, "Ключевой предмет", "MechanismSocketItem")
	_build_object_conditions(fields)
	_companion_hero = _field_picker(fields, "Кто может удерживать", "MechanismCompanionHero")
	_companion_latch = _field_picker(fields, "Фиксатор прохода", "MechanismCompanionLatch")
	_companion_area = _field_picker(fields, "Зона восстановления", "MechanismCompanionArea")
	_companion_area.tooltip_text = "Включи дальнюю сторону и сам проход. До фиксации загрузка вернёт отряд к безопасной точке."
	_companion_start = _field_picker(fields, "Безопасная точка", "MechanismCompanionStart")
	_companion_start.tooltip_text = "Marker3D на полу со стороны рычага, вне зоны восстановления."
	_companion_hero.item_selected.connect(func(_i): _show_companion_fields())
	_pull_acceleration = _number(fields, "Ускорение притяжения, м/с²", "MechanismPull", 1.0, 80.0, 12.0)
	_seconds = _number(fields, "Движение, секунд", "MechanismSeconds", 0.1, 3.0, 0.6)
	_stop = _field_picker(fields, "Конечная точка · Marker3D", "MechanismStop")
	_build_motion_fields(fields)
	_settle = _number(fields, "Покой на плите, секунд", "MechanismSettle", 0.0, 3.0, 0.35)
	_weight = _number(fields, "Нужный вес (0 — любой груз)", "MechanismWeight", 0.0, 1000.0, 0.0)
	_actor_weight = _number(fields, "Вес персонажа (0 — не учитывать)", "MechanismActorWeight", 0.0, 1000.0, 1.0)
	_hold = _number(fields, "После выключения входа, секунд", "MechanismHold", 0.05, 120.0, 3.0)
	_pulses = _number(fields, "Нужно импульсов", "MechanismPulses", 1, 999, 3)
	_pulses.step = 1
	_input_count = _number(fields, "Количество входов", "MechanismInputCount", 2, 8, 3)
	_input_count.step = 1
	_active_required = _number(fields, "Сколько должно быть активно", "MechanismActiveRequired", 1, 8, 2)
	_active_required.step = 1
	_reset_on_wrong = CheckBox.new()
	_reset_on_wrong.text = "Сбрасывать при неверном шаге"
	_reset_on_wrong.button_pressed = true
	_reset_on_wrong.toggled.connect(func(_on: bool): _capture_form())
	fields.add_child(_reset_on_wrong)
	_logic_help = Label.new()
	_logic_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(_logic_help)
	var tag_label := Label.new()
	tag_label.text = "Метка тела"
	fields.add_child(tag_label)
	_presence_tag = LineEdit.new()
	_presence_tag.name = "MechanismPresenceTag"
	_presence_tag.placeholder_text = "Пусто — любой персонаж или груз"
	_presence_tag.tooltip_text = "Имя группы Godot, назначенной самому физическому телу."
	_presence_tag.set_meta("field_label", tag_label)
	fields.add_child(_presence_tag)
	_lift = _number(fields, "Подъём двери (Y)", "MechanismLift", 1.0, 256.0, 40.0)
	_lift.allow_greater = true; _lift.allow_lesser = true
	_seconds.allow_greater = true; _settle.allow_greater = true
	_button(fields, "Добавить компонент", _add_component).name = "AddComponent"
	var apply := _button(fields, "Применить параметры", _apply_fields)
	_apply_button = apply
	apply.theme_type_variation = &"WorkshopPrimaryButton"
	apply.tooltip_text = "Применить параметры к компоненту сцены одной командой Undo. Для записи на диск — «Сохранить сцену»."
	_draft_hint = Label.new(); _draft_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_draft_hint.name = "MechanismPendingFields"; fields.add_child(_draft_hint)
	_draft_picker = OptionButton.new(); _draft_picker.name = "MechanismPendingComponents"
	_draft_picker.fit_to_longest_item = false; _draft_picker.clip_text = true; fields.add_child(_draft_picker)
	_draft_picker.item_selected.connect(func(index):
		var draft: Dictionary = _drafts.get(_draft_picker.get_item_metadata(index), {})
		var circuit: Node3D = draft.circuit.get_ref() if not draft.is_empty() else null
		if is_instance_valid(circuit) and circuit.component(str(draft.id)) != null: focus_component(circuit, str(draft.id))
	)
	_discard_form = _button(fields, "Сбросить ввод компонента", discard_form)
	_discard_all = _button(fields, "Сбросить весь ввод…", func(): _discard_confirm.popup_centered(Vector2i(460, 170)))
	_discard_all.tooltip_text = "Сбросить неприменённые поля всех компонентов; сцена и Undo не меняются."
	_discard_confirm = ConfirmationDialog.new(); _discard_confirm.title = "Сбросить ввод механизма?"
	_discard_confirm.ok_button_text = "Сбросить ввод"
	_discard_confirm.dialog_text = "Неприменённые параметры всех компонентов будут сброшены. Сцена и Undo не изменятся."
	_discard_confirm.confirmed.connect(discard_all_forms); _discard_all.add_child(_discard_confirm)
	_name.text_changed.connect(func(_text): _capture_form())
	_presence_tag.text_changed.connect(func(_text): _capture_form())
	for key in _number_controls():
		_number_controls()[key].value_changed.connect(_number_value_changed.bind(key))
		_number_controls()[key].get_line_edit().text_changed.connect(_number_text_changed.bind(key))
		_number_controls()[key].get_line_edit().focus_exited.connect(func(): _restore_number_text.call_deferred(key))
		_number_controls()[key].get_line_edit().text_submitted.connect(func(_text): _restore_number_text.call_deferred(key))
	for picker in [_kind, _target, _crate, _clearance, _socket_item, _stop, _companion_hero, _companion_latch, _companion_area, _companion_start]:
		picker.item_selected.connect(func(_index): _capture_form())
	_update_draft_hint()
	_remove_button = _button(fields, "Удалить выбранный", func():
		if not _selected.is_empty(): _delete_nodes([StringName(_selected)])
	)
func mount_graph(host: Control) -> void:
	_embedded = true
	_graph_host = weakref(host)
	_editor_body.reparent(host)
	_editor_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.custom_minimum_size.y = 320
	_graph.resized.connect(_queue_fit_graph)
	_toolbar.hide()
	var tools := HFlowContainer.new()
	_editor_body.add_child(tools)
	_editor_body.move_child(tools, 0)
	var add := MenuButton.new()
	add.name = "MechanismAddBlock"
	add.text = "+ Библиотека"
	tools.add_child(add)
	var menu := add.get_popup()
	for category in [
		["События объектов", Model.OUTPUT_LABELS],
		["Условия", ["all", "any", "not", "threshold"]],
		["Время", ["delay", "hold", "pulse"]],
		["Память и порядок", ["latch", "counter", "sequence"]],
		["Действия с объектами", Model.ACTION_KINDS],
	]:
		menu.add_separator(category[0])
		for kind in category[1]:
			var caption: String = Model.LABELS[kind]
			if category[0] == "События объектов": caption += " · " + Model.output_label(kind)
			if category[0] == "Действия с объектами": caption += " · " + " / ".join(Model.Catalog.actions(kind))
			menu.add_item(caption)
			menu.set_item_metadata(menu.item_count - 1, kind)
			menu.set_item_tooltip(menu.item_count - 1, str(Model.EXPLANATIONS.get(kind, "")))
	menu.index_pressed.connect(func(index): block_requested.emit(str(menu.get_item_metadata(index))))
	var fit := _button(tools, "Вся схема", fit_graph)
	fit.tooltip_text = "Показать все карточки текущего механизма"
	_expand_graph_button = _button(tools, "Развернуть", _toggle_graph_window)
	_expand_graph_button.clip_text = false
	close_requested.connect(collapse_graph_window)
	_preview_toggle = CheckButton.new()
	_preview_toggle.text = "Проба сигналов"
	_preview_toggle.tooltip_text = "Включай источники и смотри, какие условия пропускают сигнал."
	_preview_toggle.toggled.connect(_set_graph_preview)
	tools.add_child(_preview_toggle)
	_preview_controls = HFlowContainer.new()
	_editor_body.add_child(_preview_controls)
	_editor_body.move_child(_preview_controls, 1)
	_preview_controls.hide()
	_preview_summary = Label.new()
	_preview_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor_body.add_child(_preview_summary)
	_editor_body.move_child(_preview_summary, 2)
	_preview_summary.hide()
	if Engine.is_editor_hint():
		_template_menu = MenuButton.new()
		_template_menu.name = "MechanismTemplates"
		_template_menu.text = "Заготовки"
		tools.add_child(_template_menu)
		var commands := _template_menu.get_popup()
		commands.add_item("Сохранить как заготовку…", 0)
		commands.add_item("Вставить заготовку…", 1)
		commands.about_to_popup.connect(func():
			var circuit := root_circuit()
			commands.set_item_disabled(0, circuit == null or circuit.components().is_empty())
		)
		commands.id_pressed.connect(func(id): _open_template_file(id == 0))
		var examples := MenuButton.new()
		examples.name = "MechanismExamples"
		examples.text = "Примеры"
		tools.add_child(examples)
		var choices := examples.get_popup()
		for example in [
			["Лампа от рычага", "example_lever_lamp"],
			["Мост на время", "example_timed_bridge"],
			["Решётка с запретной плитой", "example_forbidden_plate"],
			["Плиты, мост и приёмник", "example_light_chain"],
			["Лоток, лёд и мост", "example_frozen_tray"],
			["Шар, зарядник и квестовая дверь", "example_orb_quest"],
		]:
			choices.add_item(example[0])
			choices.set_item_metadata(choices.item_count - 1, TEMPLATE_DIR.path_join(example[1] + ".tres"))
		choices.index_pressed.connect(func(index: int):
			var circuit := _insert_template(str(choices.get_item_metadata(index)))
			if circuit != null:
				_set_graph_preview(true)
				_report_template("Пощёлкай по источникам в пробе или привяжи блоки к объектам карты."))
		_mount_group_tools(tools)
		var note := _button(tools, "+ Заметка", _edit_note)
		note.name = "MechanismAddNote"
		note.tooltip_text = "Добавить заметку на открытую схему"
	var hint := Label.new()
	hint.text = "Соедини выход и вход"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tools.add_child(hint)
	_editor_body.hide()
	_editor_body.add_theme_constant_override("separation", 4)

func _mount_group_tools(toolbar: Control) -> void:
	var menu := MenuButton.new()
	menu.name = "MechanismGroups"
	menu.text = "Группы"
	toolbar.add_child(menu)
	var popup := menu.get_popup()
	popup.add_item("Свернуть выделенные блоки", 0)
	popup.add_item("Открыть группу", 1)
	popup.add_item("Названия и порты…", 2)
	popup.add_item("Разгруппировать", 3)
	popup.about_to_popup.connect(func():
		var group := _selected_group()
		popup.set_item_disabled(0, not _open_group.is_empty() or _selected_members().is_empty())
		for index in [1, 2, 3]: popup.set_item_disabled(index, group.is_empty())
	)
	popup.id_pressed.connect(func(id):
		var group := _selected_group()
		if id != 0 and group.is_empty(): return
		match id:
			0: _group_selection()
			1: _enter_group(str(group.id))
			2: _edit_group(group)
			3: _ungroup(str(group.id))
	)
	_group_back = _button(toolbar, "← Ко всей схеме", _enter_group.bind(""))
	_group_back.hide()

func _group(id: String) -> Dictionary:
	for group in _document.get("groups", []):
		if str(group.id) == id: return group
	return {}

func _selected_members() -> Array[String]:
	var members: Array[String] = []
	for card in _graph.get_children():
		if card is GraphNode and card.selected and card.get_meta("group_id", "") == "" and not card.has_meta("mechanism_note"):
			members.append(str(card.name))
	return members

func _selected_group() -> Dictionary:
	if not _open_group.is_empty(): return _group(_open_group)
	for card in _graph.get_children():
		if card is GraphNode and card.selected:
			var group := _group(str(card.get_meta("group_id", "")))
			if not group.is_empty(): return group
	return {}

func _group_selection() -> void:
	if not _open_group.is_empty(): return
	var members := _selected_members()
	if members.is_empty(): return
	var document := _document.duplicate(true)
	var display := {}
	for card in _graph.get_children():
		if card is GraphNode: display[str(card.name)] = card.position_offset
	# Preserve the actual layout when opening a group cut out of an auto-laid-out view.
	for row in document.nodes:
		if str(row.id) in members: row.position = display[row.id]
	var id := "group_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var group := Groups.make_group(id, members, document, display)
	var groups: Array = document.get("groups", [])
	groups.append(group)
	document["groups"] = groups
	_selected = id
	if _apply(document):
		_graph.set_selected(_graph.get_node(NodePath(id)))
		_edit_group(_group(id))

func _enter_group(id: String) -> void:
	if id == _open_group or (not id.is_empty() and _group(id).is_empty()): return
	var previous := _open_group
	_selected = ""
	_open_group = id
	_render()
	if not id.is_empty(): group_selected.emit(str(_group(id).label))
	if not previous.is_empty() and id.is_empty():
		var card := _graph.get_node_or_null(NodePath(previous)) as GraphNode
		if card != null: _graph.set_selected(card)
	_queue_fit_graph()

func _ungroup(id: String) -> void:
	var document := _document.duplicate(true)
	var groups: Array = document.get("groups", [])
	var index := groups.find_custom(func(group): return str(group.id) == id)
	if index < 0: return
	groups.remove_at(index)
	Notes.release_from_removed_groups(document)
	_apply(document)

func _edit_group(group: Dictionary) -> void:
	if group.is_empty(): return
	var circuit := root_circuit()
	var original := group.duplicate(true)
	var dialog := ConfirmationDialog.new()
	dialog.exclusive = true
	dialog.title = "Название группы и портов"
	dialog.ok_button_text = "Применить"
	dialog.cancel_button_text = "Отмена"
	dialog.dialog_hide_on_ok = false
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(455, 220)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	var title := _group_name_field(fields, "Группа", str(group.label))
	var port_fields := {"inputs": [], "outputs": []}
	var members: Array = group.members
	for side in ["inputs", "outputs"]:
		var heading := Label.new()
		heading.text = "Входы" if side == "inputs" else "Выходы"
		heading.theme_type_variation = &"HeaderSmall"
		fields.add_child(heading)
		for socket in group[side]:
			var row := _row(str(socket.node))
			var label := str(row.label)
			if side == "inputs": label += " · " + Model.input_label(str(row.kind), int(socket.port))
			port_fields[side].append({"socket": socket.duplicate(), "name_field": _group_name_field(fields, label, str(socket.label))})
		var add := OptionButton.new()
		add.fit_to_longest_item = false
		add.clip_text = true
		add.add_item("Добавить вход…" if side == "inputs" else "Добавить выход…")
		for id in members:
			var row := _row(str(id))
			var count := Model.inputs(str(row.kind), row) if side == "inputs" else int(Model.output(str(row.kind)))
			for port in count:
				if Groups.port_index(group[side], str(id), port) >= 0: continue
				if side == "inputs" and _document.links.any(func(link): return str(link.to) == str(id) and int(link.port) == port): continue
				var label := str(row.label)
				if side == "inputs": label += " · " + Model.input_label(str(row.kind), port)
				add.add_item(label)
				add.set_item_metadata(add.item_count - 1, {"node": id, "port": port, "label": label})
		fields.add_child(add)
		add.disabled = add.item_count == 1
		add.item_selected.connect(_add_group_port_field.bind(add, fields, port_fields[side]))
	var error := Label.new()
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(error)
	dialog.confirmed.connect(func():
		if not _available() or root_circuit() != circuit or _group(str(original.id)) != original:
			dialog.queue_free()
			return
		var document := _document.duplicate(true)
		for entry in document.groups:
			if entry.id != original.id: continue
			entry.label = title.text.strip_edges()
			for side in port_fields:
				entry[side] = []
				for field in port_fields[side]:
					var socket: Dictionary = field.socket.duplicate()
					socket.label = field.name_field.text.strip_edges()
					entry[side].append(socket)
		var errors := Groups.errors(document)
		if not errors.is_empty():
			error.text = errors[0]
		elif _apply(document):
			dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.name = "MechanismGroupEditor"
	dialog.popup_centered_clamped(Vector2i(525, 480))
	title.grab_focus()
	title.select_all()

func _add_group_port_field(index: int, picker: OptionButton, fields: VBoxContainer, sockets: Array) -> void:
	if index <= 0: return
	var socket: Dictionary = picker.get_item_metadata(index)
	var field := _group_name_field(fields, str(socket.label), str(socket.label))
	fields.move_child(field.get_parent(), picker.get_index())
	sockets.append({"socket": socket, "name_field": field})
	picker.set_item_disabled(index, true)
	picker.select(0)

func _group_name_field(parent: VBoxContainer, label: String, text: String) -> LineEdit:
	var row := VBoxContainer.new()
	parent.add_child(row)
	var caption := Label.new()
	caption.text = label
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(caption)
	var field := LineEdit.new()
	field.set_meta("group_name_field", true)
	field.max_length = 80
	field.text = text
	row.add_child(field)
	return field

func _render_group(group: Dictionary) -> void:
	var node := GraphNode.new()
	node.name = str(group.id)
	node.title = str(group.label)
	node.tooltip_text = "Двойной щелчок — открыть группу"
	node.set_meta("group_id", str(group.id))
	node.position_offset = group.position
	node.custom_minimum_size.x = 228
	_graph.add_child(node)
	var subtitle := Label.new()
	subtitle.text = "Блоков: %d" % group.members.size()
	subtitle.add_theme_color_override("font_color", Color("b9acd9"))
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(subtitle)
	for port in maxi(group.inputs.size(), group.outputs.size()):
		var slot := HBoxContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_theme_constant_override("separation", 16)
		for side in ["inputs", "outputs"]:
			var label := Label.new()
			label.text = str(group[side][port].label) if port < group[side].size() else ""
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.custom_minimum_size.x = 92
			label.tooltip_text = label.text
			if side == "outputs": label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			slot.add_child(label)
		node.add_child(slot)
		node.set_slot(port + 1, port < group.inputs.size(), 0, Color("74b8db"), port < group.outputs.size(), 0, Color("67d6bd"))
	node.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
			_enter_group.call_deferred(str(group.id))
	)

func _visible_wire(link: Dictionary) -> Dictionary:
	var source := str(link.from)
	var target := str(link.to)
	var from_port := 0
	var to_port := int(link.port)
	if _open_group.is_empty():
		var from_group: Dictionary = _membership.get(source, {})
		var to_group: Dictionary = _membership.get(target, {})
		if not from_group.is_empty():
			if from_group == to_group: return {}
			from_port = Groups.port_index(from_group.outputs, source, 0)
			source = str(from_group.id)
		if not to_group.is_empty():
			to_port = Groups.port_index(to_group.inputs, target, to_port)
			target = str(to_group.id)
	if from_port < 0 or to_port < 0 or not _graph.has_node(NodePath(source)) or not _graph.has_node(NodePath(target)):
		return {}
	return {"from": source, "from_port": from_port, "to": target, "port": to_port}

func _wire_end(id: String, port: int, side: String) -> Dictionary:
	var group := _group(id)
	if group.is_empty(): return {"node": id, "port": port}
	var sockets: Array = group[side]
	return sockets[port] if port >= 0 and port < sockets.size() else {}


func _edit_note(id := "") -> void:
	if not _available() or root_circuit() == null: return
	var circuit := root_circuit()
	var group := _open_group
	var original := _note(id).duplicate(true)
	var dialog := ConfirmationDialog.new()
	dialog.name = "MechanismNoteEditor"
	dialog.title = "Новая заметка" if original.is_empty() else "Правка заметки"
	dialog.ok_button_text = "Применить"
	dialog.cancel_button_text = "Отмена"
	dialog.dialog_hide_on_ok = false
	dialog.exclusive = true
	add_child(dialog)
	var fields := VBoxContainer.new()
	dialog.add_child(fields)
	var body := TextEdit.new()
	body.name = "NoteText"
	body.placeholder_text = "Что важно знать об этом участке схемы?"
	body.text = str(original.get("text", ""))
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.custom_minimum_size = Vector2(400, 140)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fields.add_child(body)
	var feedback := Label.new()
	fields.add_child(feedback)
	dialog.confirmed.connect(func():
		var text := body.text.strip_edges()
		if text.is_empty() or text.length() > 600:
			feedback.text = "Введи текст заметки до 600 символов."
			return
		if not _available() or root_circuit() != circuit or _note(id) != original or (not group.is_empty() and _group(group).is_empty()):
			dialog.queue_free()
			return
		var document := _document.duplicate(true)
		var notes: Array = document.get("notes", [])
		if original.is_empty():
			var note := {"id": "note_" + Crypto.new().generate_random_bytes(8).hex_encode(), "text": text, "position": _free_position(Vector2(300, 112))}
			if not group.is_empty(): note["group"] = group
			notes.append(note)
		else:
			for note in notes:
				if note.id == id: note.text = text
		document["notes"] = notes
		if _apply(document):
			dialog.queue_free()
		else:
			feedback.text = _message.text
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_clamped(Vector2i(480, 265))
	body.grab_focus()

func _note(id: String) -> Dictionary:
	for note in _document.get("notes", []):
		if str(note.id) == id: return note
	return {}

func _render_note(note: Dictionary) -> void:
	var card := GraphNode.new()
	card.name = str(note.id)
	card.title = "Заметка"
	card.set_meta("mechanism_note", true)
	card.position_offset = note.position
	card.custom_minimum_size.x = 300
	card.tooltip_text = str(note.text)
	for state in ["panel", "panel_selected", "titlebar", "titlebar_selected"]:
		var style := card.get_theme_stylebox(state).duplicate() as StyleBox
		if style is StyleBoxFlat:
			style.bg_color = Color("302b21") if state.begins_with("panel") else Color("55432c")
			card.add_theme_stylebox_override(state, style)
	var body := Label.new()
	body.text = str(note.text)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.max_lines_visible = 4
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.custom_minimum_size = Vector2(274, 54)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(body)
	var edit := Button.new()
	edit.flat = true
	edit.text = "Изменить"
	edit.tooltip_text = "Открыть полный текст заметки"
	edit.pressed.connect(_edit_note.bind(str(note.id)))
	card.get_titlebar_hbox().add_child(edit)
	card.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
			_edit_note.call_deferred(str(note.id))
	)
	_graph.add_child(card)


func _open_template_file(saving: bool) -> void:
	if not _available(): return
	if saving:
		_capture_form()
		if not _drafts.is_empty():
			_report_template("Примени или сбрось черновики параметров перед сохранением заготовки.")
			return
	if is_instance_valid(_template_file): _template_file.queue_free()
	var dialog := FileDialog.new()
	_template_file = dialog
	dialog.access = FileDialog.ACCESS_RESOURCES
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "Сохранить заготовку схемы" if saving else "Вставить заготовку схемы"
	dialog.add_filter("*.tres", "Заготовка механизма")
	add_child(dialog)
	if DirAccess.dir_exists_absolute(TEMPLATE_DIR): dialog.current_dir = TEMPLATE_DIR
	elif saving and DirAccess.make_dir_recursive_absolute(TEMPLATE_DIR) == OK: dialog.current_dir = TEMPLATE_DIR
	if saving and root_circuit() != null:
		dialog.current_file = str(root_circuit().name).to_snake_case().validate_filename() + ".tres"
	var source := weakref(root_circuit()) if root_circuit() != null else null
	dialog.file_selected.connect(func(path):
		if saving:
			_save_template(path, source.get_ref() if source != null else null)
		else:
			_insert_template(path)
	)
	dialog.popup_centered_clamped(Vector2i(760, 520))

func _save_template(path: String, circuit: Node3D) -> bool:
	if not _available() or not is_instance_valid(circuit) or circuit.components().is_empty(): return false
	if not path.begins_with("res://") or path.get_extension().to_lower() != "tres": return false
	if FileAccess.file_exists(path):
		var previous := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if not previous is MechanismTemplate:
			_report_template("Выбери новое имя файла заготовки.")
			return false
	var template := MechanismTemplate.new()
	template.capture(circuit)
	if template.instantiate_document().is_empty():
		_report_template("Исправь ошибки схемы перед сохранением заготовки.")
		return false
	var result := ResourceSaver.save(template, path)
	_report_template("Заготовка сохранена." if result == OK else "Не удалось записать заготовку.")
	if result == OK and Engine.is_editor_hint(): EditorInterface.get_resource_filesystem().update_file(path)
	return result == OK

func _insert_template(path: String) -> Node3D:
	if not _available(): return null
	var template := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MechanismTemplate
	if template == null:
		_report_template("Этот файл не является заготовкой механизма.")
		return null
	var circuit: Node3D = _actions.insert_mechanism_template(_scene.get_ref(), template)
	if circuit == null:
		_report_template("Заготовка содержит ошибки. Схема не вставлена.")
		return null
	var pending := ""
	for child in circuit.components():
		if child.has_meta("pending_binding"):
			pending = child.component_id
			break
	focus_component(circuit, pending)
	_queue_fit_graph()
	_report_template("Заготовка вставлена. Назначь объекты и точки в карточках.")
	return circuit

func _report_template(message: String) -> void:
	_message.text = message
	_message.show()
	document_result.emit(message)

func reveal_graph() -> void:
	_editor_body.show()
	var circuit := root_circuit()
	if circuit != null and (_revealed_circuit == null or _revealed_circuit.get_ref() != circuit):
		_queue_fit_graph()

func _toggle_graph_window() -> void:
	if _editor_body.get_parent() == self:
		collapse_graph_window()
		return
	_editor_body.reparent(self)
	_editor_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_expand_graph_button.text = "Вернуть вниз"
	popup_centered_clamped(Vector2i(1440, 820), 0.9)
	_queue_fit_graph()


func collapse_graph_window() -> void:
	if not _embedded or not is_instance_valid(_editor_body) or _editor_body.get_parent() != self: return
	var host := _graph_host.get_ref() as Control
	if host == null: return
	_editor_body.reparent(host)
	_expand_graph_button.text = "Развернуть"
	hide()
	_queue_fit_graph()


func _queue_fit_graph() -> void:
	if _fit_queued or not _graph.is_visible_in_tree():
		return
	_fit_queued = true
	_fit_when_laid_out.call_deferred()

func _fit_when_laid_out() -> void:
	# The bottom panel and GraphEdit both apply their layout after opening.
	await get_tree().process_frame
	await get_tree().process_frame
	_fit_queued = false
	fit_graph()

func fit_graph() -> void:
	var circuit := root_circuit()
	if not is_instance_valid(_graph) or not _graph.is_visible_in_tree() or circuit == null or _graph.size.y < 160:
		return
	_revealed_circuit = weakref(circuit)
	var bounds := Rect2()
	var found := false
	for card in _graph.get_children():
		if not card is GraphNode:
			continue
		var rect := Rect2(card.position_offset, card.size.max(card.get_combined_minimum_size()))
		bounds = bounds.merge(rect) if found else rect
		found = true
	if not found:
		return
	var available := (_graph.size - Vector2(64, 84)).max(Vector2(1, 1))
	_graph.zoom = clampf(minf(available.x / maxf(bounds.size.x, 1.0), available.y / maxf(bounds.size.y, 1.0)), _graph.zoom_min, 1.0)
	_graph.scroll_offset = bounds.get_center() * _graph.zoom - (_graph.size + Vector2(0, 36)) * 0.5

func _display_positions(document: Dictionary) -> Dictionary:
	var positions := {}
	var heights := {}
	var used: Array[Rect2] = []
	var overlap := false
	for row in document.nodes:
		var at: Vector2 = row.get("position", Vector2.ZERO)
		var height := 66 + 24 * maxi(1, Model.inputs(str(row.kind), row))
		heights[str(row.id)] = height
		var card := Rect2(at, Vector2(218, height))
		for previous in used:
			if card.intersects(previous):
				overlap = true
				break
		used.append(card)
		positions[str(row.id)] = at
	if not overlap:
		return positions
	var order := Model.order(document)
	# Broken links are still editable. Lay out the unresolved cards as well.
	for id in positions:
		if not id in order:
			order.append(id)
	var ranks := {}
	var lanes := {}
	for id in order:
		var rank := int(ranks.get(id, 0))
		var y := float(lanes.get(rank, 32.0))
		positions[id] = Vector2(32 + rank * 300, y)
		lanes[rank] = y + maxf(136.0, float(heights[id]) + 28.0)
		for link in document.links:
			if str(link.from) == id:
				var destination := str(link.to)
				ranks[destination] = maxi(int(ranks.get(destination, 0)), rank + 1)
	return positions

func _build_motion_fields(fields: VBoxContainer) -> void:
	_motion_fields = VBoxContainer.new()
	fields.add_child(_motion_fields)
	var label := Label.new()
	label.text = "Промежуточные точки"
	_motion_fields.add_child(label)
	_waypoint_list = ItemList.new()
	_waypoint_list.custom_minimum_size.y = 76
	_motion_fields.add_child(_waypoint_list)
	var tools := HBoxContainer.new()
	_motion_fields.add_child(tools)
	_button(tools, "↑", _move_waypoint.bind(-1))
	_button(tools, "↓", _move_waypoint.bind(1))
	_button(tools, "Убрать", _remove_waypoint)
	_waypoint_picker = _field_picker(_motion_fields, "Добавить Marker3D", "MechanismWaypoint")
	_waypoint_picker.item_selected.connect(_add_waypoint)
	_return_on_off = CheckBox.new()
	_return_on_off.text = "Возвращать при выключении"
	_motion_fields.add_child(_return_on_off)
	_return_on_off.toggled.connect(func(_on): _capture_form())
	_motion_fields.hide()

func _add_waypoint(index: int) -> void:
	if index <= 0 or _waypoints.size() >= 16: return
	_waypoints.append(str(_waypoint_picker.get_item_metadata(index)))
	_waypoint_picker.select(0)
	_render_waypoints(_waypoints.size() - 1)
	_capture_form()

func _move_waypoint(direction: int) -> void:
	var selected := _waypoint_list.get_selected_items()
	if selected.is_empty(): return
	var from := selected[0]
	var to := from + direction
	if to < 0 or to >= _waypoints.size(): return
	var point := _waypoints[from]
	_waypoints[from] = _waypoints[to]
	_waypoints[to] = point
	_render_waypoints(to)
	_capture_form()

func _remove_waypoint() -> void:
	var selected := _waypoint_list.get_selected_items()
	if selected.is_empty(): return
	_waypoints.remove_at(selected[0])
	_render_waypoints(mini(selected[0], _waypoints.size() - 1))
	_capture_form()

func _render_waypoints(selected := -1) -> void:
	_waypoint_list.clear()
	for point in _waypoints:
		var index := _waypoint_list.add_item(point.get_file())
		_waypoint_list.set_item_tooltip(index, point)
	if selected >= 0: _waypoint_list.select(selected)

func _load_motion_fields(row: Dictionary) -> void:
	_waypoints = PackedStringArray(row.get("waypoints", [])).duplicate()
	_return_on_off.button_pressed = bool(row.get("return_on_off", true))
	_render_waypoints()

func _button(parent: Node, label: String, callback: Callable) -> Button:
	var button := Button.new(); button.text = label
	button.clip_text = true; button.tooltip_text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	if parent is HBoxContainer or parent is HFlowContainer:
		button.custom_minimum_size.x = button.get_theme_font("font").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x + 24
	return button
func _field_picker(parent: Node, title_text: String, node_name: String) -> OptionButton:
	var label := Label.new(); label.text = title_text; parent.add_child(label)
	var picker := OptionButton.new(); picker.name = node_name
	picker.set_meta("field_label", label)
	picker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	picker.fit_to_longest_item = false
	parent.add_child(picker)
	return picker


func _build_object_conditions(fields: VBoxContainer) -> void:
	_property_picker = _field_picker(fields, "Параметр предмета", "MechanismProperty")
	_element_picker = _field_picker(fields, "Значение", "MechanismElement")
	_code_value = LineEdit.new()
	_code_value.name = "MechanismCode"
	_code_value.placeholder_text = "Значение от 0 до 999999"
	fields.add_child(_code_value)
	_quest_picker = _field_picker(fields, "Квест", "MechanismQuest")
	_goal_picker = _field_picker(fields, "Цель", "MechanismQuestObjective")
	_property_picker.item_selected.connect(func(_index):
		_fill_parameter_values(str(_property_picker.get_selected_metadata()), "")
		_code_value.text = "0"
		_show_property_value()
		_capture_form())
	_quest_picker.item_selected.connect(func(_index):
		_fill_goal_picker("")
		_capture_form())
	_element_picker.item_selected.connect(func(_index): _capture_form())
	_goal_picker.item_selected.connect(func(_index): _capture_form())
	_code_value.text_changed.connect(func(_value): _capture_form())


func _show_property_value() -> void:
	var code := ItemParameters.is_integer(str(_property_picker.get_selected_metadata()))
	_element_picker.visible = _property_picker.visible and not code
	_element_picker.get_meta("field_label").visible = _element_picker.visible
	_code_value.visible = _property_picker.visible and code


func _fill_parameter_values(property: String, selected: String) -> void:
	_element_picker.clear()
	if ItemParameters.is_integer(property): return
	_element_picker.add_item("— выбери значение —")
	_element_picker.set_item_metadata(0, "")
	var definition := ItemParameters.definition(property)
	if definition != null:
		for value in definition.values:
			_element_picker.add_item(str(value.label))
			_element_picker.set_item_metadata(_element_picker.item_count - 1, str(value.id))
	_select_saved_parameter(_element_picker, selected)


func _select_saved_parameter(picker: OptionButton, id: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			return
	picker.add_item("Не найдено · " + id)
	picker.set_item_metadata(picker.item_count - 1, id)
	picker.select(picker.item_count - 1)


func _fill_goal_picker(selected: String) -> void:
	var quest_id := str(_quest_picker.get_selected_metadata())
	_goal_picker.clear()
	_goal_picker.add_item("— выбери цель —")
	_goal_picker.set_item_metadata(0, "")
	for objective in EmberQuestCatalog.definition(quest_id).get("objectives", []):
		if str(_kind.get_selected_metadata()) == "quest_goal" and objective.get("progressMode", "flag") != "flag": continue
		_goal_picker.add_item(str(objective.get("textRu", objective.id)))
		_goal_picker.set_item_metadata(_goal_picker.item_count - 1, str(objective.id))
	_choose(_goal_picker, selected)


func _fill_object_conditions(kind: String, row: Dictionary) -> void:
	var property_role := kind in Model.Catalog.PROPERTY_KINDS
	_property_picker.visible = property_role
	_property_picker.get_meta("field_label").visible = property_role
	var rule: Dictionary = row.get("property_rule", {})
	if property_role:
		var property := str(rule.get("property", "element"))
		_property_picker.clear()
		var definitions := ItemParameters.definitions()
		for id in definitions:
			_property_picker.add_item(definitions[id].display_name)
			_property_picker.set_item_metadata(_property_picker.item_count - 1, id)
		_select_saved_parameter(_property_picker, property)
		var numeric := ItemParameters.is_integer(property)
		_fill_parameter_values(property, str(rule.get("value", "ice" if property == "element" else "")))
		_code_value.text = str(rule.get("value", 0)) if numeric else "0"
	_show_property_value()
	var quest_role := kind in Model.Catalog.QUEST_KINDS
	for picker in [_quest_picker, _goal_picker]:
		picker.visible = quest_role
		picker.get_meta("field_label").visible = quest_role
	if quest_role:
		var binding: Dictionary = row.get("quest_binding", {})
		_quest_picker.clear()
		_quest_picker.add_item("— выбери квест —")
		_quest_picker.set_item_metadata(0, "")
		for id in EmberQuestCatalog.ids():
			_quest_picker.add_item(str(EmberQuestCatalog.definition(id).get("titleRu", id)))
			_quest_picker.set_item_metadata(_quest_picker.item_count - 1, id)
		_choose(_quest_picker, str(binding.get("quest", "")))
		_fill_goal_picker(str(binding.get("objective", "")))


func _read_object_conditions(row: Dictionary) -> void:
	row.erase("property_rule")
	row.erase("quest_binding")
	if row.kind in Model.Catalog.PROPERTY_KINDS:
		var key := str(_property_picker.get_selected_metadata())
		var value: Variant
		if ItemParameters.is_integer(key):
			var code := _code_value.text.strip_edges()
			value = int(code) if code.is_valid_int() else code
		else:
			value = _element_picker.get_selected_metadata()
		row["property_rule"] = {"property": key, "value": value}
	if row.kind in Model.Catalog.QUEST_KINDS:
		var quest := str(_quest_picker.get_selected_metadata())
		var goal := str(_goal_picker.get_selected_metadata())
		row["quest_binding"] = {"quest": quest, "objective": goal} if not quest.is_empty() or not goal.is_empty() else {}
func _number(parent: Node, text: String, node_name: String, minimum: float, maximum: float, value: float) -> SpinBox:
	var label := Label.new(); label.text = text; parent.add_child(label)
	var number := SpinBox.new(); number.name = node_name
	number.set_meta("field_label", label)
	number.min_value = minimum; number.max_value = maximum; number.step = 0.05; number.value = value
	parent.add_child(number)
	return number
func _refresh() -> void:
	_capture_form()
	if not is_instance_valid(_picker) or not _available(): return
	var selected := root_circuit()
	_picker.clear()
	var scene := _scene.get_ref() as Node3D
	var nodes: Array[Node] = [scene]
	nodes.append_array(scene.find_children("*", "Node3D", true, false))
	for node in nodes:
		if node.has_method("toggle_lever") and node.has_method("snapshot"):
			_picker.add_item(str(node.name))
			_picker.set_item_metadata(_picker.item_count - 1, node)
			if node == selected: _picker.select(_picker.item_count - 1)
	_circuit = weakref(_picker.get_selected_metadata()) if _picker.item_count > 0 else null
	_render()
func _render() -> void:
	_capture_form()
	for node in _graph.get_children():
		if node is GraphNode: _graph.remove_child(node); node.queue_free()
	_graph.clear_connections()
	var circuit := root_circuit()
	if circuit == null:
		_document = {}
		_message.text = "Открой «Примеры» или свяжи свои объекты в 3D." if _embedded else "В сцене нет механизма. Нажми «Создать набор»."
		_message.show()
		_layout_circuit = null
		_open_group = ""
		_set_graph_preview(false)
		if is_instance_valid(_preview_toggle): _preview_toggle.disabled = true
		if is_instance_valid(_group_back): _group_back.hide()
		return
	_document = circuit.snapshot()
	var switched: bool = _layout_circuit == null or _layout_circuit.get_ref() != circuit
	if is_instance_valid(_preview_toggle): _preview_toggle.disabled = false
	var open := _group(_open_group)
	if open.is_empty():
		_open_group = ""
		open = {}
	_membership = Groups.member_index(_document.get("groups", []))
	if is_instance_valid(_group_back):
		_group_back.visible = not open.is_empty()
		_group_back.tooltip_text = str(open.get("label", ""))
	var errors: Array[String] = circuit.document_errors(_document)
	_message.text = errors[0] if not errors.is_empty() else ("" if _embedded else "Изменения схемы сохраняются вместе со сценой.")
	_message.visible = not _message.text.is_empty()
	var positions := _display_positions(_document) if _embedded else {}
	_layout_circuit = weakref(circuit)
	if open.is_empty():
		for group in _document.get("groups", []): _render_group(group)
	for row in _document.nodes:
		var id := str(row.id)
		if (open.is_empty() and _membership.has(id)) or (not open.is_empty() and id not in open.members): continue
		var node := GraphNode.new()
		node.name = str(row.id)
		node.title = str(row.label) if _embedded else str(row.label) + " · " + str(Model.LABELS.get(str(row.kind), row.kind))
		node.tooltip_text = str(row.label) + " · " + str(Model.LABELS.get(str(row.kind), row.kind))
		node.position_offset = positions.get(str(row.id), row.get("position", Vector2.ZERO))
		node.custom_minimum_size.x = 218
		if _embedded:
			for control in node.get_titlebar_hbox().get_children():
				if control is Label: control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_graph.add_child(node)
		if _embedded:
			var kind := str(row.kind)
			var category := "Логика · " + str(Model.LABELS[kind])
			var tint := Color("b9acd9")
			if Model.needs_object(kind):
				category = "Источник" if kind in Model.SOURCE_KINDS else "Действие"
				tint = Color("8bcdbd") if kind in Model.SOURCE_KINDS else Color("e0b37e")
				var target := circuit.get_node_or_null(NodePath(str(row.target))) as Node3D if not str(row.target).is_empty() else null
				var host := preload("res://scripts/ember_mechanism_role_geometry.gd").object_for(target)
				category += " · " + (str(host.name) if host != null else "Нет объекта")
				if host == null: tint = Color("f0b16f")
			var badge := Label.new()
			badge.name = "BindingSummary"
			badge.text = category
			badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			badge.add_theme_color_override("font_color", tint)
			badge.add_theme_font_size_override("font_size", 12)
			node.add_child(badge)
		var input_count := Model.inputs(str(row.kind), row)
		for port in maxi(1, input_count):
			var slot := HBoxContainer.new()
			slot.name = "Signal%d" % port
			var input_label := Label.new()
			input_label.name = "Input"
			input_label.text = Model.input_label(str(row.kind), port) if input_count > 0 else ""
			if not open.is_empty():
				var input_index := Groups.port_index(open.inputs, id, port)
				if input_index >= 0: input_label.text = str(open.inputs[input_index].label)
			slot.add_child(input_label)
			var output_label := Label.new()
			output_label.name = "Output"
			output_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			output_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			output_label.text = Model.output_label(str(row.kind)) + " →" if port == 0 and Model.output(str(row.kind)) else ""
			if port == 0 and not open.is_empty():
				var output_index := Groups.port_index(open.outputs, id, 0)
				if output_index >= 0: output_label.text = str(open.outputs[output_index].label) + " →"
			slot.add_child(output_label)
			node.add_child(slot)
			node.set_slot(port + int(_embedded), port < input_count, 0, Color("74b8db"), port == 0 and Model.output(str(row.kind)), 0, Color("67d6bd"))
		if _embedded:
			var status := Label.new()
			status.name = "PreviewStatus"
			status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			status.hide()
			node.add_child(status)
	if Engine.is_editor_hint():
		for note in _document.get("notes", []):
			if str(note.get("group", "")) == _open_group: _render_note(note)
	for link in _document.links:
		var wire := _visible_wire(link)
		if not wire.is_empty(): _graph.connect_node(wire.from, wire.from_port, wire.to, wire.port)
	if not _selected.is_empty():
		_select(_selected)
		var selected_card := _graph.get_node_or_null(NodePath(_selected)) as GraphNode
		if _embedded and selected_card != null and not selected_card.selected: selected_card.selected = true
	else: _fill_bindings()
	if _embedded and switched and _editor_body.is_visible_in_tree():
		_revealed_circuit = null
		_queue_fit_graph()
	_signature = ""
	if is_instance_valid(_preview_toggle) and _preview_toggle.button_pressed:
		if switched or _preview.document != _document: _reset_graph_preview()
		else: _draw_graph_preview()
func _select(id: String) -> void:
	_capture_form()
	_selected = id
	for row in _document.get("nodes", []):
		if str(row.id) != id: continue
		_loading_form = true; _typed_numbers.clear()
		_name.text = str(row.label)
		for i in _kind.item_count:
			if str(_kind.get_item_metadata(i)) == str(row.kind): _kind.select(i)
		_fill_bindings(row)
		_load_motion_fields(row)
		_start_closed.button_pressed = bool(row.get("start_closed", false))
		_ease_door_motion.button_pressed = bool(row.get("ease_door_motion", false))
		_pull_acceleration.value = float(row.get("pull_acceleration", 12.0))
		_seconds.value = float(row.get("seconds", 0.6))
		_settle.value = float(row.get("settle", 0.35))
		_weight.value = float(row.get("required_weight", 0.0))
		_actor_weight.value = float(row.get("character_weight", 1.0))
		_hold.value = Model.seconds(row)
		_pulses.value = int(row.get("pulse_count", 3))
		_input_count.value = int(row.get("input_count", 3))
		_active_required.value = int(row.get("active_required", 2))
		_reset_on_wrong.button_pressed = bool(row.get("reset_on_wrong", true))
		_presence_tag.text = str(row.get("presence_tag", ""))
		var offset: Vector3 = row.get("offset", Vector3(0, 40, 0))
		_lift.value = offset.y
		for number in _number_controls().values(): number.get_line_edit().text = str(number.value)
		_form_circuit = weakref(root_circuit()); _form_id = id
		_form_baseline = _control_values()
		var draft: Dictionary = _drafts.get(_form_key(), {})
		if not draft.is_empty():
			var merged := _form_baseline.duplicate(true)
			for key in draft.values:
				if key == "raw" or draft.values[key] != draft.base.get(key): merged[key] = draft.values[key]
			for key in draft.base:
				if not draft.values.has(key): merged.erase(key)
			_restore_controls(merged)
		_loading_form = false
		_capture_form(); _update_draft_hint()
		component_selected.emit(root_circuit(), id)
		return
	_form_id = ""
	_update_draft_hint()
	var group := _group(id)
	if not group.is_empty(): group_selected.emit(str(group.label))
	elif not _note(id).is_empty(): note_selected.emit()

func _fill_bindings(row: Dictionary = {}) -> void:
	var circuit := root_circuit()
	var kind := str(_kind.get_selected_metadata())
	var candidates: Array[Node] = []
	if circuit != null: candidates = circuit.binding_scene().find_children("*", "Node3D", true, false)
	_crate.get_meta("field_label").text = "Движущееся тело" if kind == "impact" else "Груз для плиты"
	for pair in [[_target, "target"], [_crate, "crate"], [_clearance, "clearance"], [_stop, "stop"]]:
		var picker: OptionButton = pair[0]
		picker.clear(); picker.add_item("— выбери объект —"); picker.set_item_metadata(0, "")
		if _context_properties and pair[1] == "crate": picker.set_item_text(0, "Любой персонаж / предмет")
		var current := str(row.get(pair[1], ""))
		for node in candidates:
			if not circuit.owns_target(node): continue
			var accepted: bool = node is Marker3D if pair[1] == "stop" else node is RigidBody3D and (kind == "impact" or ZoneRules.body_box(node) != null) if pair[1] == "crate" else node is Area3D and not node is EmberInteract if pair[1] == "clearance" else (node is Area3D and not node is EmberInteract) if kind in ["plate", "presence"] else (node is AnimatableBody3D or preload("res://scripts/ember_mechanism_role_geometry.gd").helper_for(node, _selected) != null) if kind == "door" else (node is MeshInstance3D or node is Light3D) if kind == "lamp" else Model.Catalog.special_binding_error(kind, node).is_empty() if kind in ["light_receiver", "elemental_tray"] or kind in Model.Catalog.PROPERTY_KINDS else node is Node3D if kind == "lever" else node.get_script() == preload("res://scripts/ember_mechanism_shot_target.gd") if kind == "shot_target" else node is Marker3D if kind == "socket" else preload("res://scripts/ember_mechanism_role_geometry.gd").can_move_target(node) if kind in ["drive", "stop"] else node is PhysicsBody3D if kind == "impact" else node.get_script() == preload("res://scripts/ember_camera_zone.gd") if kind == "camera" else false
			if pair[1] == "target" and kind in ["destroyed", "release_rope"]:
				accepted = preload("res://scripts/ember_mechanism_role_geometry.gd").valid_destruction_target(kind, node)
			if pair[1] == "target" and kind == "attract": accepted = node is RigidBody3D
			if not accepted: continue
			var path := str(circuit.get_path_to(node))
			picker.add_item(str(node.name) if _context_properties else path); picker.set_item_metadata(picker.item_count - 1, path)
			picker.get_popup().set_item_tooltip(picker.item_count - 1, path)
			if path == current: picker.select(picker.item_count - 1)
		if picker.selected == 0 and not current.is_empty():
			picker.add_item("Сохранено · " + current); picker.set_item_metadata(picker.item_count - 1, current); picker.select(picker.item_count - 1)
		picker.disabled = (pair[1] == "crate" and kind not in ["plate", "impact"]) or (pair[1] == "clearance" and kind != "door") or (pair[1] == "stop" and kind not in ["drive", "stop", "attract"]) or (pair[1] == "target" and (kind in Model.LOGIC_KINDS or kind in Model.Catalog.QUEST_KINDS))
		picker.visible = not picker.disabled
		picker.get_meta("field_label").visible = picker.visible
		if _context_properties and pair[1] == "target" and kind != "drive":
			picker.hide(); picker.get_meta("field_label").hide()
		if _context_properties and pair[1] == "clearance" and circuit != null:
			var area := circuit.get_node_or_null(NodePath(current)) if not current.is_empty() else null
			if area != null and area.get_parent().has_meta("mechanism_role_id"):
				picker.hide(); picker.get_meta("field_label").hide()
	_stop.get_meta("field_label").text = "Точка притяжения" if kind == "attract" else "Конечная точка" if kind == "drive" else "Маркер упора"
	_motion_fields.visible = kind == "drive"
	if _motion_fields.visible:
		_waypoint_picker.clear()
		_waypoint_picker.add_item("— выбери точку —")
		_waypoint_picker.set_item_metadata(0, "")
		for i in range(1, _stop.item_count):
			_waypoint_picker.add_item(_stop.get_item_text(i))
			_waypoint_picker.set_item_metadata(_waypoint_picker.item_count - 1, _stop.get_item_metadata(i))
	_fill_companion_fields(circuit, candidates, row)
	_start_closed.visible = kind == "door"
	_ease_door_motion.visible = kind == "door"
	_socket_item.visible = kind == "socket" or kind in Model.Catalog.PROPERTY_KINDS
	_socket_item.get_meta("field_label").visible = _socket_item.visible
	if _socket_item.visible:
		if kind == "socket":
			fill_socket_items(_socket_item, str(row.get("socket_item", "")))
		else:
			_socket_item.clear()
			for id in EmberItemCatalog.ids():
				var item := EmberItemCatalog.definition(id)
				if not item.get("worldCarryable", false): continue
				_socket_item.add_item(str(item.get("nameRu", id)))
				_socket_item.set_item_metadata(_socket_item.item_count - 1, id)
			_choose(_socket_item, str(row.get("socket_item", "mechanism_orb")))
	_fill_object_conditions(kind, row)
	_presence_tag.visible = kind == "presence"
	_presence_tag.get_meta("field_label").visible = _presence_tag.visible
	_hold.get_meta("field_label").text = {"delay": "До включения, секунд", "pulse": "Длительность импульса, секунд"}.get(kind, "После выключения входа, секунд")
	_input_count.get_meta("field_label").text = "Количество шагов" if kind == "sequence" else "Количество входов"
	_reset_on_wrong.visible = kind == "sequence"
	_logic_help.text = str(Model.EXPLANATIONS.get(kind, ""))
	_logic_help.visible = not _logic_help.text.is_empty()
	for pair in [[_pull_acceleration, kind == "attract"], [_seconds, kind in ["door", "drive"]], [_lift, kind == "door"], [_settle, kind == "plate"], [_weight, kind == "plate"], [_actor_weight, kind == "plate"], [_hold, kind in ["hold", "delay", "pulse"]], [_pulses, kind == "counter"], [_input_count, kind in Model.VARIABLE_INPUT_KINDS], [_active_required, kind == "threshold"]]:
		pair[0].visible = pair[1]
		pair[0].get_meta("field_label").visible = pair[1]
func _fill_companion_fields(circuit: Node3D, candidates: Array[Node], row: Dictionary) -> void:
	_init_companion_picker(_companion_hero, "Любой герой · переключатель")
	for id in EmberPartyState.HERO_IDS:
		_add_companion_option(_companion_hero, EmberPartyState.hero_display_name(id), id)
	_choose(_companion_hero, str(row.get("companion_hero_id", "")))
	_init_companion_picker(_companion_latch, "Без фиксатора")
	_init_companion_picker(_companion_area, "Без зоны")
	_init_companion_picker(_companion_start, "Без маркера")
	if circuit != null:
		for component_row in _document.get("nodes", []):
			if component_row.kind == "latch":
				_add_companion_option(_companion_latch, str(component_row.label), str(component_row.id))
		for node in candidates:
			if not circuit.owns_target(node): continue
			var path := str(circuit.get_path_to(node))
			if node is Marker3D:
				_add_companion_option(_companion_start, str(node.name), path)
			elif node is Area3D and not node is EmberInteract:
				var shape := node.get_node_or_null("Shape") as CollisionShape3D
				if shape != null and shape.shape is BoxShape3D:
					_add_companion_option(_companion_area, str(node.name), path)
	var old_flag := str(row.get("companion_completion_flag", ""))
	if not old_flag.is_empty():
		_add_companion_option(_companion_latch, "Сохранённый флаг · " + old_flag, old_flag)
	_choose(_companion_latch, str(row.get("companion_latch", old_flag)))
	_choose(_companion_area, str(row.get("companion_recovery_area", "")))
	_choose(_companion_start, str(row.get("companion_recovery_start", "")))
	_show_companion_fields()

func _init_companion_picker(picker: OptionButton, title: String) -> void:
	picker.clear()
	_add_companion_option(picker, title, "")
	picker.select(0)

func _add_companion_option(picker: OptionButton, title: String, id: String) -> void:
	picker.add_item(title)
	var index := picker.item_count - 1
	picker.set_item_metadata(index, id)
	picker.get_popup().set_item_tooltip(index, id)

func _show_companion_fields() -> void:
	var is_lever := str(_kind.get_selected_metadata()) == "lever"
	var companion := is_lever and _companion_hero.selected > 0
	for picker in [_companion_hero, _companion_latch, _companion_area, _companion_start]:
		picker.visible = is_lever if picker == _companion_hero else companion
		picker.get_meta("field_label").visible = picker.visible

func _read_companion_fields(row: Dictionary) -> void:
	var old_flag := str(row.get("companion_completion_flag", ""))
	for key in ["companion_hero_id", "companion_latch", "companion_completion_flag", "companion_recovery_area", "companion_recovery_start"]:
		row.erase(key)
	if row.kind != "lever" or _companion_hero.selected <= 0:
		return
	row["companion_hero_id"] = str(_companion_hero.get_selected_metadata())
	var latch := str(_companion_latch.get_selected_metadata())
	if not latch.is_empty():
		row["companion_completion_flag" if latch == old_flag else "companion_latch"] = latch
	for pair in [["companion_recovery_area", _companion_area], ["companion_recovery_start", _companion_start]]:
		var path := str(pair[1].get_selected_metadata())
		if not path.is_empty():
			row[pair[0]] = path

func fill_socket_items(picker: OptionButton, current: String) -> void:
	picker.clear()
	picker.add_item("— выбери ключевой предмет —")
	picker.set_item_metadata(0, "")
	for item_id in EmberItemCatalog.native_ids():
		var definition := EmberItemCatalog.definition(item_id)
		var path := str(definition.get("worldScene", ""))
		if definition.get("kind") != "key" or path.is_empty() or not ResourceLoader.exists(path, "PackedScene"):
			continue
		picker.add_item(str(definition.get("nameRu", item_id)))
		picker.set_item_metadata(picker.item_count - 1, item_id)
		if item_id == current: picker.select(picker.item_count - 1)
	if picker.selected <= 0 and not current.is_empty():
		picker.add_item("Недоступно · " + current)
		picker.set_item_metadata(picker.item_count - 1, current)
		picker.select(picker.item_count - 1)


func take_property_editor() -> VBoxContainer:
	_context_properties = true
	_remove_button.text = "Убрать из механизма"
	_lift.get_meta("field_label").text = "Высота подъёма"
	_seconds.get_meta("field_label").text = "Время движения, с"
	_settle.get_meta("field_label").text = "Задержка срабатывания, с"
	_hold.get_meta("field_label").text = "Удержание после выключения, с"
	_property_fields.custom_minimum_size.x = 0
	for control in _property_fields.get_children():
		if control is Label: control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for control in _property_fields.find_children("*", "OptionButton", true, false):
		control.clip_text = true; control.fit_to_longest_item = false
	_property_fields.get_child(0).hide()
	_kind.hide(); _property_fields.get_node("AddComponent").hide()
	_property_fields.get_parent().hide()
	_property_fields.get_parent().remove_child(_property_fields)
	_fill_bindings(_row(_selected))
	return _property_fields

func add_pending_block(kind: String) -> String:
	if not Model.needs_object(kind) or not _available() or root_circuit() == null: return ""
	_capture_form()
	_form_id = ""
	var id := "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var document := _document.duplicate(true)
	_add_to_open_group(document, id)
	var pending := {
		"id": id, "kind": kind, "label": Model.LABELS[kind],
		"target": "", "pending_binding": true, "position": _free_position(),
	}
	if kind in Model.Catalog.PROPERTY_KINDS:
		pending["socket_item"] = "mechanism_orb"
		pending["property_rule"] = {"property": "element", "value": "ice"}
	document.nodes.append(pending)
	_selected = id
	_apply(document)
	return id if root_circuit().component(id) != null else ""

func add_logic(kind: String, source_id: String = "", world_position: Variant = null) -> String:
	if (kind not in Model.LOGIC_KINDS and kind not in Model.Catalog.QUEST_KINDS) or not _available() or root_circuit() == null: return ""
	_capture_form(); _form_id = ""
	for i in _kind.item_count:
		if str(_kind.get_item_metadata(i)) == kind: _kind.select(i); break
	_name.text = str(Model.LABELS[kind]); _fill_bindings()
	_hold.value = 0.2 if kind == "pulse" else 3.0
	_pulses.value = 3
	_input_count.value = 3
	_active_required.value = 2
	_reset_on_wrong.button_pressed = true
	var id := "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var document := _document.duplicate(true)
	var row := _fields(id)
	_add_to_open_group(document, id)
	if world_position != null: row["world_position"] = world_position
	document.nodes.append(row)
	if not source_id.is_empty(): Groups.add_wire(document, {"from": source_id, "to": id, "port": 1 if kind == "sequence" else 0})
	_selected = id; _apply(document)
	return id if root_circuit().component(id) != null else ""

func _add_to_open_group(document: Dictionary, id: String) -> void:
	for group in document.get("groups", []):
		if str(group.id) == _open_group: group.members.append(id)

func _row(id: String) -> Dictionary:
	for row in _document.get("nodes", []):
		if str(row.id) == id: return row.duplicate(true)
	return {}
func _fields(id: String) -> Dictionary:
	var row := _row(id)
	row["id"] = id; row["kind"] = str(_kind.get_selected_metadata())
	row["label"] = _name.text.strip_edges() if not _name.text.strip_edges().is_empty() else str(Model.LABELS.get(row.kind, row.kind))
	for pair in [["target", _target], ["crate", _crate], ["clearance", _clearance], ["stop", _stop]]:
		var picked: Variant = pair[1].get_selected_metadata()
		row[pair[0]] = "" if picked == null else str(picked)
	if row.kind not in ["drive", "stop", "attract"]: row.erase("stop")
	if row.kind == "attract":
		var pull: float = _pull_acceleration.value
		if not row.has("pull_acceleration") or not _form_baseline.has("pull_acceleration") or not is_equal_approx(pull, float(_form_baseline.pull_acceleration)):
			row["pull_acceleration"] = pull
	if row.kind == "drive":
		row["waypoints"] = _waypoints.duplicate()
		row["return_on_off"] = _return_on_off.button_pressed
	if row.kind == "door" and _start_closed.button_pressed: row["start_closed"] = true
	else: row.erase("start_closed")
	if row.kind == "door" and _ease_door_motion.button_pressed: row["ease_door_motion"] = true
	else: row.erase("ease_door_motion")
	for entry in [["seconds", _seconds], ["settle", _settle], ["hold_seconds", _hold],
			["required_weight", _weight], ["character_weight", _actor_weight]]:
		var field: String = entry[0]
		var value: float = entry[1].value
		if not row.has(field) or not _form_baseline.has(field) or not is_equal_approx(value, float(_form_baseline[field])):
			row[field] = value
	if row.kind == "socket" or row.kind in Model.Catalog.PROPERTY_KINDS:
		row["socket_item"] = str(_socket_item.get_selected_metadata())
	else:
		row.erase("socket_item")
	_read_object_conditions(row)
	_read_companion_fields(row)
	if row.kind == "counter": row["pulse_count"] = int(_pulses.value)
	if row.kind in Model.VARIABLE_INPUT_KINDS: row["input_count"] = int(_input_count.value)
	else: row.erase("input_count")
	if row.kind == "threshold": row["active_required"] = int(_active_required.value)
	else: row.erase("active_required")
	if row.kind == "sequence": row["reset_on_wrong"] = _reset_on_wrong.button_pressed
	else: row.erase("reset_on_wrong")
	if row.kind == "presence": row["presence_tag"] = _presence_tag.text.strip_edges()
	var offset: Vector3 = row.get("offset", Vector3(0, 40, 0))
	if row.kind == "door" and (not _form_baseline.has("lift") or not is_equal_approx(_lift.value, float(_form_baseline.lift))):
		offset.y = _lift.value
	row["offset"] = offset
	row["position"] = row.get("position", _free_position())
	return row
func _free_position(card_size := Vector2(218, 86)) -> Vector2:
	var origin := _graph.scroll_offset / _graph.zoom
	for y in 20:
		for x in 3:
			var at := origin + Vector2(40 + x * 340, 56 + y * 152)
			var candidate := Rect2(at, card_size).grow(12)
			var occupied := false
			for card in _graph.get_children():
				if card is GraphNode and candidate.intersects(Rect2(card.position_offset, card.size.max(card.get_combined_minimum_size()))):
					occupied = true
					break
			if not occupied: return at
	return origin + Vector2(40, 56 + 20 * 152)

func _add_component() -> void:
	if root_circuit() == null or not _flush_numbers(): return
	var id := "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var document := _document.duplicate(true)
	document.nodes.append(_fields(id))
	_selected = id
	_apply(document)
	var node := _graph.get_node_or_null(NodePath(id)) as GraphNode
	if node:
		_graph.set_selected(node)
		_graph.scroll_offset = node.position_offset * _graph.zoom - Vector2(120, 120)
func _apply_fields() -> void:
	if not _flush_numbers(): return
	if _selected.is_empty(): _message.text = "Выбери карточку в схеме."; return
	var document := _document.duplicate(true)
	for index in document.nodes.size():
		if str(document.nodes[index].id) == _selected: document.nodes[index] = _fields(_selected)
	_apply(document)
func connect_wire(source: StringName, source_port: int, target: StringName, target_port: int) -> void:
	if _document.is_empty(): return
	if source == target and not _group(str(source)).is_empty(): return
	var start := _wire_end(str(source), source_port, "outputs")
	var end := _wire_end(str(target), target_port, "inputs")
	if start.is_empty() or end.is_empty(): return
	var document := _document.duplicate(true)
	document.links.append({"from": str(start.node), "to": str(end.node), "port": int(end.port)})
	_apply(document)

func disconnect_wire(source: StringName, source_port: int, target: StringName, target_port: int) -> void:
	if _document.is_empty(): return
	var start := _wire_end(str(source), source_port, "outputs")
	var end := _wire_end(str(target), target_port, "inputs")
	if start.is_empty() or end.is_empty(): return
	var document := _document.duplicate(true)
	var index: int = document.links.find_custom(func(link): return str(link.from) == str(start.node) and str(link.to) == str(end.node) and int(link.port) == int(end.port))
	if index < 0: return
	document.links.remove_at(index)
	_apply(document)
func _delete_nodes(names: Array[StringName]) -> void:
	var document := _document.duplicate(true)
	Groups.remove_members(document.get("groups", []), names)
	Notes.release_from_removed_groups(document)
	if document.has("notes"):
		document.notes = document.notes.filter(func(note): return StringName(str(note.id)) not in names)
	for index in range(document.nodes.size() - 1, -1, -1):
		if StringName(str(document.nodes[index].id)) in names: document.nodes.remove_at(index)
	for index in range(document.links.size() - 1, -1, -1):
		if StringName(str(document.links[index].from)) in names or StringName(str(document.links[index].to)) in names: document.links.remove_at(index)
	_selected = ""
	_apply(document)
func _move_nodes() -> void:
	var document := _document.duplicate(true)
	for row in document.nodes:
		var node := _graph.get_node_or_null(NodePath(str(row.id))) as GraphNode
		if node: row["position"] = node.position_offset
	for group in document.get("groups", []):
		var node := _graph.get_node_or_null(NodePath(str(group.id))) as GraphNode
		if node == null: continue
		var shift: Vector2 = node.position_offset - group.position
		group.position = node.position_offset
		for row in document.nodes:
			if str(row.id) in group.members: row.position += shift
		for note in document.get("notes", []):
			if str(note.get("group", "")) == str(group.id): note.position += shift
	for note in document.get("notes", []):
		var card := _graph.get_node_or_null(NodePath(str(note.id))) as GraphNode
		if card != null: note.position = card.position_offset
	_apply(document)

func _apply(document: Dictionary) -> bool:
	_capture_form()
	if not _available() or root_circuit() == null: _message.text = "Карта сменилась. Открой окно заново."; return false
	var result: Dictionary = _actions.apply_mechanism_document(root_circuit(), document)
	if not result.ok:
		_message.text = str(result.error)
		_message.show()
	else: _render()
	document_result.emit(str(result.error) if not result.ok else "Изменения применены")
	return result.ok

func _undo(redo: bool) -> void:
	_capture_form()
	if not _available() or root_circuit() == null: return
	var history: Object = _actions.get("_undo_redo")
	if history.has_method("get_history_undo_redo"): history = history.get_history_undo_redo(history.get_object_history_id(root_circuit()))
	if redo: history.redo()
	else: history.undo()
	_refresh()
func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		if is_instance_valid(_preview_toggle) and _preview_toggle.button_pressed and _editor_body.is_visible_in_tree():
			_preview_elapsed += _delta
			if _preview_elapsed >= 0.05:
				_preview.step(_preview_elapsed)
				_preview_elapsed = 0.0
				_draw_graph_preview()
		return
	var circuit := root_circuit()
	if not visible or circuit == null: return
	var signature := str(circuit.values)
	if signature == _signature: return
	_signature = signature
	for row in _document.get("nodes", []):
		var node := _graph.get_node_or_null(NodePath(str(row.id))) as GraphNode
		if node:
			var on := bool(circuit.values.get(str(row.id), false))
			node.self_modulate = Color(0.7, 1.0, 0.85) if on else Color.WHITE
			var input_count := Model.inputs(str(row.kind), row)
			for port in maxi(1, input_count):
				var input_label := node.get_node("Signal%d/Input" % port) as Label
				var output_label := node.get_node("Signal%d/Output" % port) as Label
				if port < input_count:
					var input_on := false
					for wire in _document.links:
						if str(wire.to) == str(row.id) and int(wire.port) == port: input_on = bool(circuit.values.get(str(wire.from), false))
					input_label.text = Model.input_label(str(row.kind), port) + ": " + ("ДА" if input_on else "НЕТ")
				if port == 0 and Model.output(str(row.kind)): output_label.text = Model.output_label(str(row.kind)) + (": ДА" if on else ": НЕТ")
	for link in _document.get("links", []):
		var wire := _visible_wire(link)
		if not wire.is_empty():
			_graph.set_connection_activity(wire.from, wire.from_port, wire.to, wire.port, 1.0 if bool(circuit.values.get(str(link.from), false)) else 0.0)

func _set_graph_preview(on: bool) -> void:
	if not is_instance_valid(_preview_toggle): return
	on = on and root_circuit() != null
	_preview_toggle.set_pressed_no_signal(on)
	_preview_controls.visible = on
	_preview_summary.visible = on
	if on: _reset_graph_preview()
	else:
		_preview.reset({})
		_draw_graph_preview()


func _reset_graph_preview() -> void:
	_preview.reset(_document)
	_preview_elapsed = 0.0
	for child in _preview_controls.get_children():
		_preview_controls.remove_child(child)
		child.queue_free()
	for row in _document.get("nodes", []):
		var receiver: bool = row.kind == "light_receiver"
		if row.kind not in Model.SOURCE_KINDS and not receiver: continue
		var source := CheckButton.new()
		source.text = "%s · луч доходит" % row.label if receiver else str(row.label)
		source.tooltip_text = "Имитирует свободный путь от прожектора в пробе" if receiver else str(Model.LABELS[row.kind])
		source.set_pressed_no_signal(receiver)
		source.toggled.connect(_graph_preview_signal.bind(str(row.id)))
		_preview_controls.add_child(source)
	_button(_preview_controls, "Сбросить пробу", _reset_graph_preview)
	_draw_graph_preview()


func _graph_preview_signal(value: bool, id: String) -> void:
	if not is_instance_valid(_preview_toggle) or not _preview_toggle.button_pressed: return
	if _preview_elapsed > 0.0:
		_preview.step(_preview_elapsed)
		_preview_elapsed = 0.0
	_preview.signals[id] = value
	_preview.step(0.0)
	_draw_graph_preview()


func _draw_graph_preview() -> void:
	var running := _preview_toggle.button_pressed
	var summary := {}
	var active_action := {}
	var outgoing := {}
	var values: Dictionary = _preview.frame.get("values", {})
	for link in _document.get("links", []):
		outgoing[link.from] = true
		var wire := _visible_wire(link)
		if not wire.is_empty():
			_graph.set_connection_activity(wire.from, wire.from_port, wire.to, wire.port,
				1.0 if running and bool(values.get(link.from, false)) else 0.0)
	for row in _document.get("nodes", []):
		var on := running and _preview.active(row)
		if row.kind in Model.ACTION_KINDS:
			if not on and summary.is_empty(): summary = row
			if on and (active_action.is_empty() or not outgoing.has(row.id)): active_action = row
		var card := _graph.get_node_or_null(NodePath(str(row.id))) as GraphNode
		if card == null: continue
		card.self_modulate = Color("a1e6bd") if on else Color.WHITE
		var label := card.get_node_or_null("PreviewStatus") as Label
		if label != null:
			label.visible = running
			if running:
				label.text = _preview.reason(row)
				label.tooltip_text = label.text
	if running:
		if summary.is_empty(): summary = active_action
		_preview_summary.text = ""
		if not summary.is_empty():
			var completed := Model.output(summary.kind) and bool(values.get(summary.id, false))
			var status := Model.output_label(summary.kind) if completed else _preview.reason(summary)
			_preview_summary.text = "%s · %s" % [summary.label, status]


func _unhandled_key_input(event: InputEvent) -> void:
	if not (visible or (_embedded and _editor_body.is_visible_in_tree() and _graph.has_focus())) or not event is InputEventKey or not event.pressed: return
	if event.keycode == KEY_ESCAPE:
		if visible and _embedded: collapse_graph_window()
		elif visible: hide()
		elif _preview_toggle.button_pressed: _set_graph_preview(false)
		else: return
		get_viewport().set_input_as_handled()
	elif event.ctrl_pressed or event.meta_pressed:
		if event.keycode == KEY_Z:
			_undo(event.shift_pressed); get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Y:
			_undo(true); get_viewport().set_input_as_handled()


func _number_controls() -> Dictionary:
	return {"pull_acceleration": _pull_acceleration, "seconds": _seconds, "settle": _settle, "required_weight": _weight, "character_weight": _actor_weight, "hold_seconds": _hold, "pulse_count": _pulses, "input_count": _input_count, "active_required": _active_required, "lift": _lift}

func export_form_state() -> Dictionary:
	_capture_form()
	var scene: Node = _scene.get_ref() if _scene != null else null
	var entries := []
	if not is_instance_valid(scene): return {}
	for draft in _drafts.values():
		var circuit: Node = draft.circuit.get_ref()
		if not is_instance_valid(circuit) or (circuit != scene and not scene.is_ancestor_of(circuit)): continue
		entries.append({"circuit": scene.get_path_to(circuit), "id": draft.id, "base": draft.base.duplicate(true), "values": draft.values.duplicate(true)})
	return {"drafts": entries}

func import_form_state(state: Dictionary) -> void:
	var scene: Node = _scene.get_ref() if _scene != null else null
	if not is_instance_valid(scene): return
	_drafts.clear(); _form_id = ""; _form_baseline.clear(); _typed_numbers.clear()
	var entries: Variant = state.get("drafts", [])
	if not entries is Array: entries = []
	for entry in entries:
		if not entry is Dictionary or not entry.get("base") is Dictionary or not entry.get("values") is Dictionary: continue
		var keys := ["label", "kind", "target", "crate", "clearance", "seconds", "settle", "required_weight", "character_weight", "hold_seconds", "lift", "raw"]
		if not entry.base.has_all(keys) or not entry.values.has_all(keys) or not entry.values.raw is Dictionary: continue
		var path := NodePath(str(entry.get("circuit", "")))
		if path.is_empty() or path.is_absolute(): continue
		var circuit := scene.get_node_or_null(path) as Node3D
		if circuit == null or not circuit.has_method("component") or not circuit.has_method("snapshot"): continue
		if circuit != scene and not scene.is_ancestor_of(circuit): continue
		var id := str(entry.get("id", ""))
		if id.is_empty(): continue
		var key := "%d/%s" % [circuit.get_instance_id(), id]
		_drafts[key] = {"circuit": weakref(circuit), "id": id, "base": entry.base.duplicate(true), "values": entry.values.duplicate(true)}
	_select(_selected); _update_draft_hint()

func _form_key() -> String:
	var circuit: Node3D = _form_circuit.get_ref() if _form_circuit != null else null
	return "%d/%s" % [circuit.get_instance_id(), _form_id] if is_instance_valid(circuit) and not _form_id.is_empty() else ""

func _control_values() -> Dictionary:
	var values := {"label": _name.text, "kind": str(_kind.get_selected_metadata()), "raw": {}}
	for pair in [["target", _target], ["crate", _crate], ["clearance", _clearance], ["stop", _stop]]:
		var picked: Variant = pair[1].get_selected_metadata()
		values[pair[0]] = "" if picked == null else str(picked)
	if values.kind == "drive":
		values["waypoints"] = _waypoints.duplicate()
		values["return_on_off"] = _return_on_off.button_pressed
	if values.kind == "door":
		values["start_closed"] = _start_closed.button_pressed
		values["ease_door_motion"] = _ease_door_motion.button_pressed
	if values.kind == "sequence": values["reset_on_wrong"] = _reset_on_wrong.button_pressed
	if values.kind == "presence": values["presence_tag"] = _presence_tag.text
	if values.kind == "socket" or values.kind in Model.Catalog.PROPERTY_KINDS:
		values["socket_item"] = str(_socket_item.get_selected_metadata())
	_read_object_conditions(values)
	var selected_row := _row(_selected)
	if selected_row.has("companion_completion_flag"):
		values["companion_completion_flag"] = selected_row.companion_completion_flag
	_read_companion_fields(values)
	for key in _number_controls():
		values[key] = _number_controls()[key].value
		if _typed_numbers.has(key): values.raw[key] = _typed_numbers[key]
	return values

func _choose(picker: OptionButton, value: String) -> void:
	for index in picker.item_count:
		if str(picker.get_item_metadata(index)) == value: picker.select(index); return

func _restore_controls(values: Dictionary) -> void:
	_name.text = str(values.label); _choose(_kind, str(values.kind))
	_fill_bindings(values)
	_load_motion_fields(values)
	_start_closed.button_pressed = bool(values.get("start_closed", false))
	_ease_door_motion.button_pressed = bool(values.get("ease_door_motion", false))
	_reset_on_wrong.button_pressed = bool(values.get("reset_on_wrong", true))
	_presence_tag.text = str(values.get("presence_tag", ""))
	for key in _number_controls(): _number_controls()[key].value = float(values.get(key, 3 if key == "pulse_count" else _number_controls()[key].value))
	_typed_numbers.clear()
	for key in values.get("raw", {}):
		_number_controls()[key].get_line_edit().text = str(values.raw[key]); _typed_numbers[key] = str(values.raw[key])

func _number_text_changed(text: String, key: String) -> void:
	if _loading_form: return
	_typed_numbers[key] = text; _capture_form()

func _number_value_changed(_value: float, key: String) -> void:
	if _loading_form: return
	_typed_numbers.erase(key); _capture_form()

func _restore_number_text(key: String) -> void:
	if _typed_numbers.has(key): _number_controls()[key].get_line_edit().text = str(_typed_numbers[key])

func _capture_form() -> void:
	if _loading_form or _form_baseline.is_empty() or _form_key().is_empty(): return
	var key := _form_key()
	var values := _control_values()
	if values == _form_baseline: _drafts.erase(key)
	else: _drafts[key] = {"circuit": _form_circuit, "id": _form_id, "base": _form_baseline.duplicate(true), "values": values}
	_update_draft_hint()

func _update_draft_hint() -> void:
	if not is_instance_valid(_draft_hint): return
	var count := _drafts.size()
	_draft_hint.visible = count > 0
	_draft_hint.text = "Не применено: %d. Ввод сохраняется при выборе компонента." % count
	_draft_picker.clear(); _draft_picker.visible = count > 1
	for key in _drafts:
		var draft: Dictionary = _drafts[key]
		var circuit: Node3D = draft.circuit.get_ref()
		var valid := is_instance_valid(circuit) and circuit.component(str(draft.id)) != null
		_draft_picker.add_item((str(circuit.name) + " · " if is_instance_valid(circuit) else "") + str(draft.values.label) + ("" if valid else " · удалён"))
		var index := _draft_picker.item_count - 1
		_draft_picker.set_item_metadata(index, key); _draft_picker.set_item_disabled(index, not valid)
		if key == _form_key(): _draft_picker.select(index)
	_discard_form.visible = _drafts.has(_form_key())
	_discard_all.visible = count > 0
	if is_instance_valid(_apply_button): _apply_button.disabled = _row(_selected).is_empty()

func discard_form() -> void:
	_drafts.erase(_form_key()); _form_baseline.clear(); _typed_numbers.clear()
	_select(_selected)

func discard_all_forms() -> void:
	_drafts.clear(); _form_baseline.clear(); _typed_numbers.clear()
	_select(_selected)

func _flush_numbers() -> bool:
	_loading_form = true
	for key in _typed_numbers:
		var number: SpinBox = _number_controls()[key]
		var text := str(_typed_numbers[key]).replace(",", ".")
		var expression := Expression.new()
		if expression.parse(text) != OK:
			number.get_line_edit().text = str(_typed_numbers[key])
			_loading_form = false; _form_error("Проверь число в поле: " + str(number.get_meta("field_label").text)); return false
		var value: Variant = expression.execute([], null, false)
		if expression.has_execute_failed() or (not value is float and not value is int) or not is_finite(float(value)):
			number.get_line_edit().text = str(_typed_numbers[key])
			_loading_form = false; _form_error("Проверь число в поле: " + str(number.get_meta("field_label").text)); return false
		if key == "pulse_count" and (float(value) < 1.0 or float(value) > 999.0 or float(value) != floorf(float(value))):
			number.get_line_edit().text = str(_typed_numbers[key])
			_loading_form = false; _form_error("Задай целое число импульсов от 1 до 999."); return false
		if key in ["input_count", "active_required"] and (value != floorf(value) or value < number.min_value or value > number.max_value):
			number.get_line_edit().text = str(_typed_numbers[key])
			_loading_form = false; _form_error("Укажи целое число входов в допустимом диапазоне."); return false
		number.get_line_edit().text = str(value); number.apply()
	_typed_numbers.clear(); _loading_form = false
	return true

func _save_scene() -> bool:
	_capture_form()
	if not _drafts.is_empty():
		_form_error("Сначала примени или сбрось ввод (%d)." % _drafts.size()); return false
	if not _available() or not _save.is_valid():
		_form_error("Сохранение доступно для текущей сцены в редакторе Godot."); return false
	var result: Variant = _save.call()
	if result is int and result != OK:
		_form_error("Не удалось сохранить сцену: " + error_string(result)); return false
	document_result.emit("Сцена сохранена"); return true

func _form_error(message: String) -> void:
	_message.text = message
	document_result.emit(message)
