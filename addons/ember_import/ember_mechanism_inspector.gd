@tool
extends VBoxContainer
signal graph_requested
## Context view over the existing Workspace property editor and scene commands.
const MechanismTemplate = preload("res://addons/ember_import/ember_mechanism_template.gd")
const Model = preload("res://scripts/ember_mechanism_graph.gd")
const Geometry = preload("res://scripts/ember_mechanism_role_geometry.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
var _scene: Node3D
var _actions: RefCounted
var _workspace: Window
var _wires: HBoxContainer
var _selection := Callable()
var _object: Node3D
var _title: Label
var _role: Label
var _palette: GridContainer
var _fields: VBoxContainer
var _logic_picker: OptionButton
var _add_motion: Button
var _message: Label
var _logic_menu: MenuButton
var _graph_button: Button
var _bound_button: Button
var _binding_label: Label
var _bind_button: Button
var _wall_button: Button
var _wall_variant_button: Button
var _wall_variant := 0
var _wall_baking := false
var _wall_revision := 0
var _wall_target: WeakRef
var _wall_circuit: WeakRef
var _wall_id := ""
var _wall_first := Vector2.INF
var _wall_hover := Vector2.INF
var _wall_face := 1.0
var _wall_dragging := false
var _spawn_button: Button
var _empty_circuit_button: Button
var _binding_picker: ConfirmationDialog
var _binding_list: ItemList
var _binding_key: OptionButton
var _binding_search: LineEdit
var _binding_candidates: Array[NodePath] = []
var _binding_circuit: WeakRef
var _binding_id := ""
var _place_object := Callable()
var _locate_object := Callable()
var graph_docked := false
var _roles := {}
var _new_circuit: CheckBox
var _focus_circuit: WeakRef
var _focus_id := ""

var placing_parts := false
var _socket_item: OptionButton
var _chest_panel: VBoxContainer
var _chest_loot: ItemList
var _chest_unlock: OptionButton
var _chest_apply: Button
var _chest_result: Label
var _chest_catalog := {}
var _chest_selected: EmberRegion
var _condition_panel: VBoxContainer
var _condition_signal: OptionButton
var _condition_chest_label: Label
var _condition_chest: OptionButton
var _condition_result: Label
var _condition_owner: Node3D
var _fruit_panel: VBoxContainer
var _fruit_offset: Array[SpinBox] = []
var _fruit_tree: Node3D

func setup(scene: Node3D, actions: RefCounted, workspace: Window, wires: HBoxContainer, selection: Callable) -> void:
	_scene = scene; _actions = actions; _workspace = workspace; _wires = wires; _selection = selection
	theme = WorkshopTheme.build(EditorInterface.get_editor_theme() if Engine.is_editor_hint() else ThemeDB.get_default_theme())
	add_theme_constant_override("separation", 8)
	_title = Label.new(); _title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(_title)
	var picker: OptionButton = wires._picker
	picker.get_parent().remove_child(picker); picker.custom_minimum_size.x = 0; picker.fit_to_longest_item = false; picker.clip_text = true
	add_child(picker); picker.show()
	picker.item_selected.connect(_on_circuit_selected)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; add_child(scroll)
	var content := VBoxContainer.new(); content.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(content)
	_new_circuit = CheckBox.new(); _new_circuit.text = "В новом механизме"; content.add_child(_new_circuit)
	_palette = GridContainer.new(); _palette.columns = 2; content.add_child(_palette)
	for entry in [["plate", "Плита", "Area3D"], ["door", "Дверь", "AnimatableBody3D"], ["lever", "Рычаг", "Node3D"], ["lamp", "Лампа", "OmniLight3D"], ["shot_target", "Мишень", "Area3D"], ["socket", "Гнездо", "Marker3D"], ["presence", "Присутствие", "Area3D"]]:
		var kind := str(entry[0]); var button := Button.new(); button.text = str(entry[1])
		button.custom_minimum_size = Vector2(94, 52); button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if Engine.is_editor_hint():
			var theme := EditorInterface.get_editor_theme()
			if theme.has_icon(str(entry[2]), "EditorIcons"): button.icon = theme.get_icon(str(entry[2]), "EditorIcons")
		button.pressed.connect(assign_role.bind(kind)); _palette.add_child(button); _roles[kind] = button
	_socket_item = OptionButton.new()
	_socket_item.name = "MechanismNewSocketItem"
	_socket_item.fit_to_longest_item = false
	_socket_item.clip_text = true
	_socket_item.tooltip_text = "Ключевой предмет, который нужен выбранному маркеру гнезда"
	_socket_item.item_selected.connect(func(_index: int): _update_socket_role())
	content.add_child(_socket_item)
	_build_chest_panel(content)
	_build_condition_panel(content)
	_build_fruit_panel(content)
	_role = Label.new(); _role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; content.add_child(_role)
	_fields = workspace.take_property_editor()
	# Keep reset reachable even when the selected component has been deleted.
	workspace._discard_all.reparent(self)
	var ports := CheckButton.new(); ports.name = "MechanismPorts"; ports.text = "Показать провода"; ports.button_pressed = wires._show_ports
	ports.toggled.connect(wires.set_ports_visible); content.add_child(ports)
	_bound_button = Button.new()
	_bound_button.text = "Выделить объект на карте"
	_bound_button.pressed.connect(_locate_bound_object)
	content.add_child(_bound_button)
	_bound_button.hide()
	_binding_label = Label.new()
	_binding_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_binding_label)
	_binding_label.hide()
	_bind_button = Button.new()
	_bind_button.text = "Привязать объект…"
	_bind_button.pressed.connect(_open_binding_picker)
	content.add_child(_bind_button)
	_bind_button.hide()
	_wall_button = Button.new()
	_wall_button.text = "Выделить пролом в 3D…"
	_wall_button.pressed.connect(_toggle_wall_selection)
	content.add_child(_wall_button)
	_wall_button.hide()
	_wall_variant_button = Button.new()
	_wall_variant_button.text = "Другой контур"
	_wall_variant_button.pressed.connect(_next_wall_outline)
	content.add_child(_wall_variant_button)
	_wall_variant_button.hide()
	_spawn_button = Button.new()
	_spawn_button.text = "Разместить готовую деталь"
	_spawn_button.pressed.connect(_spawn_bound_object)
	content.add_child(_spawn_button)
	_spawn_button.hide()
	content.add_child(_fields)
	_empty_circuit_button = Button.new()
	_empty_circuit_button.text = "Новая пустая схема"
	_empty_circuit_button.pressed.connect(_new_empty_circuit)
	content.add_child(_empty_circuit_button)
	_empty_circuit_button.hide()
	_logic_menu = MenuButton.new(); _logic_menu.text = "+ Логический блок"; content.add_child(_logic_menu)
	for kind in Model.LOGIC_KINDS:
		_logic_menu.get_popup().add_item(str(Model.LABELS[kind]))
		_logic_menu.get_popup().set_item_metadata(_logic_menu.get_popup().item_count - 1, kind)
	_logic_menu.get_popup().id_pressed.connect(func(id):
		if _available(): workspace.add_logic(str(_logic_menu.get_popup().get_item_metadata(id)))
	)
	_add_motion = Button.new(); _add_motion.text = "+ Переместить объект"; content.add_child(_add_motion)
	_add_motion.pressed.connect(_add_graph_block.bind("drive"))
	_logic_picker = OptionButton.new(); _logic_picker.fit_to_longest_item = false; _logic_picker.clip_text = true; content.add_child(_logic_picker)
	_logic_picker.item_selected.connect(func(i): focus_component(wires.circuit(), str(_logic_picker.get_item_metadata(i))))
	_graph_button = Button.new()
	_graph_button.text = "Открыть схему"
	content.add_child(_graph_button)
	_graph_button.pressed.connect(func():
		if not _available(): return
		if graph_docked: graph_requested.emit()
		else: workspace.popup_centered_clamped(Vector2i(1100, 680), 0.9)
	)
	_message = Label.new(); _message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(_message)
	var history := HFlowContainer.new(); add_child(history)
	for entry in [["Отменить правку", false], ["Вернуть правку", true]]:
		var button := Button.new(); button.text = str(entry[0]); button.pressed.connect(workspace._undo.bind(bool(entry[1]))); history.add_child(button)
	var save := Button.new(); save.text = "Сохранить сцену"; add_child(save)
	save.icon = theme.get_icon("Save", "EditorIcons") if theme.has_icon("Save", "EditorIcons") else null
	save.tooltip_text = "Записать применённые изменения сцены. Поля выше сначала применяются кнопкой «Применить параметры»."
	save.pressed.connect(workspace._save_scene)
	workspace.component_selected.connect(_show_component)
	workspace.group_selected.connect(_show_group)
	workspace.note_selected.connect(_show_note)
	workspace.document_result.connect(_set_message)
	wires.component_chosen.connect(focus_component)
	wires.logic_requested.connect(_add_wired_logic)
	actions.scene_binding_changed.connect(refresh)
	refresh()

func _build_chest_panel(parent: Control) -> void:
	_chest_panel = VBoxContainer.new()
	_chest_panel.name = "MechanismChestSettings"
	parent.add_child(_chest_panel)
	var loot_label := Label.new()
	loot_label.text = "Добыча"
	_chest_panel.add_child(loot_label)
	_chest_loot = ItemList.new()
	_chest_loot.name = "MechanismChestLoot"
	_chest_loot.select_mode = ItemList.SELECT_MULTI
	_chest_loot.custom_minimum_size.y = 150
	_chest_loot.tooltip_text = "Щёлкни по предметам, которые будут внутри сундука."
	_chest_panel.add_child(_chest_loot)
	# Plain clicks toggle individual entries; a large multi-selection doesn't need a modifier.
	_chest_loot.gui_input.connect(_toggle_chest_loot)
	var unlock_label := Label.new()
	unlock_label.text = "Условие открытия"
	_chest_panel.add_child(unlock_label)
	_chest_unlock = OptionButton.new()
	_chest_unlock.name = "MechanismChestUnlock"
	_chest_unlock.fit_to_longest_item = false
	_chest_unlock.clip_text = true
	_chest_panel.add_child(_chest_unlock)
	var buttons := HFlowContainer.new()
	_chest_panel.add_child(buttons)
	_chest_apply = Button.new()
	_chest_apply.name = "ApplyMechanismChest"
	_chest_apply.text = "Применить"
	_chest_apply.pressed.connect(_apply_chest)
	buttons.add_child(_chest_apply)
	var discard := Button.new()
	discard.name = "DiscardMechanismChest"
	discard.text = "Отменить ввод"
	discard.pressed.connect(func(): _show_chest(_chest_selected))
	buttons.add_child(discard)
	_chest_result = Label.new()
	_chest_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chest_panel.add_child(_chest_result)
	_chest_panel.hide()


func _toggle_chest_loot(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not event.ctrl_pressed:
		var index := _chest_loot.get_item_at_position(event.position, true)
		if index < 0: return
		var picked := _chest_loot.is_selected(index)
		if picked: _chest_loot.deselect(index)
		else: _chest_loot.select(index, false)
		_chest_loot.accept_event()


func _show_chest(chest: EmberRegion) -> void:
	_chest_selected = chest
	_chest_panel.visible = chest != null
	if chest == null: return
	_chest_result.text = ""
	_chest_loot.clear()
	if _chest_catalog.is_empty():
		_chest_catalog = EmberItemCatalog.definitions()
	var items := _chest_catalog.duplicate()
	for id in chest.loot_ids:
		if not items.has(id): items[id] = {"nameRu": "%s (нет в библиотеке)" % id}
	var ids := items.keys()
	ids.sort_custom(func(a, b):
		return str(items[a].get("nameRu", a)).naturalnocasecmp_to(str(items[b].get("nameRu", b))) < 0)
	for id in ids:
		var index := _chest_loot.add_item(str(items[id].get("nameRu", id)))
		_chest_loot.set_item_metadata(index, str(id))
		if id in chest.loot_ids: _chest_loot.select(index, false)
	var current: Dictionary = _actions.chest_settings(chest)
	_fill_circuit_outputs(_chest_unlock, chest, current.path, current.id, "Свободный доступ")
	_chest_panel.tooltip_text = "Нажми «Применить» перед сохранением сцены."


func _fill_circuit_outputs(picker: OptionButton, target: Node3D, current_path: NodePath, current_id: String, empty_label: String) -> void:
	picker.clear()
	picker.add_item(empty_label)
	picker.set_item_metadata(0, {"path": NodePath(""), "id": ""})
	var chosen := 0 if current_path.is_empty() and current_id.is_empty() else -1
	for node in _scene.find_children("*", "Node3D", true, false):
		if node.get_script() != EmberRegion.MechanismCircuit or node.binding_scene() != _scene:
			continue
		var path := target.get_path_to(node)
		for block in node.components():
			var id: String = block.component_id
			if not node.can_read_output(id):
				continue
			var label := "%s · %s" % [str(node.name), str(block.label)]
			var index := picker.item_count
			picker.add_item(label)
			var state := "полностью открыта" if block.kind == "door" else "активен сигнал"
			picker.get_popup().set_item_tooltip(index, "%s (%s)" % [label, state])
			picker.set_item_metadata(index, {"path": path, "id": id})
			if current_path == path and current_id == id:
				chosen = index
	if chosen < 0:
		chosen = picker.item_count
		picker.add_item("Привязка потеряна")
		picker.set_item_metadata(chosen, {"path": current_path, "id": current_id})
		picker.set_item_disabled(chosen, true)
	picker.select(chosen)


func _build_fruit_panel(content: Control) -> void:
	_fruit_panel = VBoxContainer.new()
	_fruit_panel.name = "MechanismFruitTree"
	content.add_child(_fruit_panel)
	var label := Label.new()
	label.text = "Положение яблока относительно ствола, м"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fruit_panel.add_child(label)
	for index in 3:
		var row := HBoxContainer.new()
		var axis := Label.new()
		axis.text = ["X", "Y", "Z"][index]
		row.add_child(axis)
		var coordinate := SpinBox.new()
		coordinate.name = "FruitOffset" + axis.text
		coordinate.min_value = 0.25 if index == 1 else -120.0
		coordinate.max_value = 120.0
		coordinate.step = 0.05
		coordinate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(coordinate)
		_fruit_offset.append(coordinate)
		_fruit_panel.add_child(row)
	var buttons := HFlowContainer.new()
	_fruit_panel.add_child(buttons)
	var apply := Button.new()
	apply.name = "ApplyFruitOffset"
	apply.text = "Применить"
	apply.pressed.connect(func():
		if not is_instance_valid(_fruit_tree): return
		var offset := Vector3(_fruit_offset[0].value, _fruit_offset[1].value, _fruit_offset[2].value)
		if _actions.set_fruit_tree_offset(_scene, _fruit_tree, offset / float(_fruit_tree.block_size)):
			_set_message("Положение яблока сохранено в сцене."))
	buttons.add_child(apply)
	var discard := Button.new()
	discard.name = "DiscardFruitOffset"
	discard.text = "Отменить ввод"
	discard.pressed.connect(func(): _show_fruit_tree(_fruit_tree))
	buttons.add_child(discard)
	_fruit_panel.hide()


func _show_fruit_tree(tree: Node3D) -> void:
	_fruit_tree = tree
	_fruit_panel.visible = is_instance_valid(tree)
	if not _fruit_panel.visible:
		return
	var meters: Vector3 = tree.fruit_offset_blocks * tree.block_size
	for axis in 3:
		_fruit_offset[axis].value = meters[axis]


func _build_condition_panel(content: Control) -> void:
	_condition_panel = VBoxContainer.new()
	_condition_panel.name = "MechanismDetailCondition"
	content.add_child(_condition_panel)
	var label := Label.new()
	label.name = "ConditionHeading"
	_condition_panel.add_child(label)
	_condition_signal = OptionButton.new()
	_condition_signal.name = "MechanismDetailSignal"
	_condition_signal.fit_to_longest_item = false
	_condition_signal.clip_text = true
	_condition_panel.add_child(_condition_signal)
	_condition_chest_label = Label.new()
	_condition_chest_label.text = "Перестать подходить после открытия сундука"
	_condition_chest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_condition_panel.add_child(_condition_chest_label)
	_condition_chest = OptionButton.new()
	_condition_chest.name = "MechanismInterestChest"
	_condition_chest.fit_to_longest_item = false
	_condition_chest.clip_text = true
	_condition_panel.add_child(_condition_chest)
	var buttons := HFlowContainer.new()
	_condition_panel.add_child(buttons)
	var apply := Button.new()
	apply.name = "ApplyMechanismDetailCondition"
	apply.text = "Применить"
	apply.pressed.connect(_apply_detail_condition)
	buttons.add_child(apply)
	var discard := Button.new()
	discard.name = "DiscardMechanismDetailCondition"
	discard.text = "Отменить ввод"
	discard.pressed.connect(func(): _show_detail_condition(_condition_owner))
	buttons.add_child(discard)
	_condition_result = Label.new()
	_condition_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_condition_panel.add_child(_condition_result)
	_condition_panel.hide()


func _show_detail_condition(target: Node3D) -> void:
	_condition_owner = target
	_condition_panel.visible = is_instance_valid(target)
	if not _condition_panel.visible:
		return
	_condition_result.text = ""
	var interest := target is Marker3D
	var label := _condition_panel.get_node("ConditionHeading") as Label
	label.text = "Перестать подходить по сигналу" if interest else "Появление предмета"
	var prefix := "" if interest else "spawn_"
	var path := NodePath(str(target.get(prefix + "circuit_path"))) if target.get(prefix + "circuit_path") != null else NodePath("")
	var id := str(target.get(prefix + "component_id")) if target.get(prefix + "component_id") != null else ""
	_fill_circuit_outputs(_condition_signal, target, path, id, "Без условия по сигналу" if interest else "С начала игры")
	_condition_chest_label.visible = interest
	_condition_chest.visible = interest
	if not interest:
		return
	var saved_path := NodePath(str(target.get("chest_path"))) if target.get("chest_path") != null else NodePath("")
	_condition_chest.clear()
	_condition_chest.add_item("Без привязки к сундуку")
	_condition_chest.set_item_metadata(0, NodePath(""))
	var chosen := 0 if saved_path.is_empty() else -1
	for node in _scene.find_children("*", "Area3D", true, false):
		if not node is EmberRegion or node.kind != "chest" or node.owner != _scene:
			continue
		var chest_path := target.get_path_to(node)
		var index := _condition_chest.item_count
		_condition_chest.add_item(str(node.get_parent().name) + " · " + str(node.name))
		_condition_chest.set_item_metadata(index, chest_path)
		if chest_path == saved_path: chosen = index
	if chosen < 0:
		chosen = _condition_chest.item_count
		_condition_chest.add_item("Сундук не найден")
		_condition_chest.set_item_metadata(chosen, saved_path)
		_condition_chest.set_item_disabled(chosen, true)
	_condition_chest.select(chosen)


func _valid_condition_selection(picker: OptionButton) -> bool:
	return picker.selected >= 0 and not picker.is_item_disabled(picker.selected)


func _apply_detail_condition() -> void:
	if not is_instance_valid(_condition_owner):
		return
	var interest := _condition_owner is Marker3D
	if not _valid_condition_selection(_condition_signal) or (interest and not _valid_condition_selection(_condition_chest)):
		_condition_result.text = "Замени потерянную привязку."
		return
	var signal_data: Dictionary = _condition_signal.get_selected_metadata()
	var chest: NodePath = _condition_chest.get_selected_metadata() if interest else NodePath("")
	var error: String = _actions.set_mechanism_condition(_scene, _condition_owner, signal_data.path, signal_data.id, chest)
	_condition_result.text = "Настройки применены." if error.is_empty() else error


func _apply_chest() -> void:
	if not is_instance_valid(_chest_selected):
		return
	var loot: Array[String] = []
	for index in _chest_loot.get_selected_items():
		loot.append(str(_chest_loot.get_item_metadata(index)))
	if _chest_unlock.selected < 0 or _chest_unlock.is_item_disabled(_chest_unlock.selected):
		_chest_result.text = "Выбери действующий блок или свободный доступ."
		return
	var lock: Dictionary = _chest_unlock.get_selected_metadata()
	var error: String = _actions.set_mechanism_chest(_scene, _chest_selected, loot, lock.path, lock.id)
	_chest_result.text = "Настройки применены." if error.is_empty() else error


func use_docked_graph(locate_object: Callable, place_object: Callable) -> void:
	graph_docked = true
	_locate_object = locate_object
	_place_object = place_object
	_empty_circuit_button.show()
	_logic_menu.hide()
	_workspace.block_requested.connect(_add_graph_block)
	_bound_button.visible = _wires.focused_target() != null
	find_child("MechanismPorts", true, false).hide()
	_logic_picker.hide()
	refresh()

func _new_empty_circuit() -> void:
	if not _available(): return
	var circuit: Node3D = _actions.create_empty_mechanism(_scene)
	if circuit == null: return
	_wires.refresh_circuits()
	for i in _wires._picker.item_count:
		if _wires._picker.get_item_metadata(i).get_ref() == circuit:
			_wires._picker.select(i)
			_on_circuit_selected(i)
			graph_requested.emit()
			return

func _add_graph_block(kind: String) -> void:
	if not _available(): return
	var circuit: Node3D = _wires.circuit()
	if circuit == null:
		_new_empty_circuit()
		circuit = _wires.circuit()
	if circuit == null: return
	_workspace.focus_component(circuit, "")
	var id: String = _workspace.add_pending_block(kind) if Model.needs_object(kind) else _workspace.add_logic(kind)
	if not id.is_empty():
		focus_component(circuit, id)
		_workspace.fit_graph.call_deferred()

func _binding_controls(component: Node = null) -> void:
	var object_role := graph_docked and component != null and Model.needs_object(component.kind)
	var bound := _wires.focused_target() as Node3D if object_role else null
	_bound_button.visible = bound != null
	_binding_label.visible = object_role
	_bind_button.visible = object_role
	_wall_button.visible = Engine.is_editor_hint() and object_role and component.kind == "destroyed"
	if wall_selection_active() and (not _wall_button.visible or component.component_id != _wall_id or _wall_circuit.get_ref() != _wires.circuit()):
		cancel_wall_selection()
	_spawn_button.visible = object_role and bound == null and component.kind in ["shot_target", "presence", "lamp", "lever"]
	if not object_role: return
	var host := Geometry.object_for(bound)
	_binding_label.text = "Объект: " + str(host.name) if host != null else "Объект не привязан"
	if bound == null and component.kind == "impact" and component.crate_path.is_empty():
		_binding_label.text = "Сначала выбери движущееся тело и примени параметры."
	if bound == null and component.kind in ["drive", "stop", "attract"] and component.stop_path.is_empty():
		_binding_label.text = "Сначала задай конечную точку и примени параметры."
	if bound == null and component.has_meta("template_requirements"):
		var snapshot: Dictionary = _wires.circuit().snapshot()
		for row in snapshot.nodes:
			if row.id != component.component_id: continue
			var missing := MechanismTemplate.missing_bindings(row)
			if not missing.is_empty():
				_binding_label.text = "Сначала назначь и примени: " + ", ".join(missing)
			break
	_bind_button.text = "Сменить привязку…" if bound != null else "Привязать объект…"

func _toggle_wall_selection() -> void:
	if wall_selection_active():
		cancel_wall_selection()
		return
	var circuit := _wires.circuit() as Node3D
	if circuit == null or circuit.component(_focus_id) == null: return
	_wall_circuit = weakref(circuit)
	_wall_variant = 0
	_wall_variant_button.show()
	_wall_id = _focus_id
	_wall_button.text = "Отменить выделение пролома"
	_set_message("Потяни ЛКМ между углами участка на широкой грани стены. Enter — применить, Esc — отменить.")

func wall_selection_active() -> bool:
	return not _wall_id.is_empty()

func cancel_wall_selection() -> void:
	_wall_revision += 1
	_wall_baking = false
	_wall_variant_button.hide()
	_wall_target = null
	_wall_circuit = null
	_wall_id = ""
	_wall_first = Vector2.INF
	_wall_hover = Vector2.INF
	_wall_dragging = false
	_wall_button.text = "Выделить пролом в 3D…"
	_set_message("")

func forward_wall_input(camera: Camera3D, event: InputEvent) -> bool:
	if not wall_selection_active(): return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cancel_wall_selection()
			return true
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_apply_wall_selection()
			return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if _wall_baking: return true
		if event.pressed:
			_begin_wall_drag(camera, event.position)
		elif _wall_dragging:
			_update_wall_drag(camera, event.position)
			_wall_dragging = false
		return true
	if event is InputEventMouseMotion and _wall_dragging:
		_update_wall_drag(camera, event.position)
		return true
	return false

func _begin_wall_drag(camera: Camera3D, at: Vector2) -> void:
	var origin := camera.project_ray_origin(at)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(at) * camera.far, 1)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var target := hit.get("collider") as Node3D
	var circuit := _wall_circuit.get_ref() as Node3D
	if target == null or circuit == null or not circuit.owns_target(target): return
	var wall := Geometry.wall_box(target)
	if wall.is_empty():
		_set_message("Выбери цельную каменную стену с собственной коллизией.")
		return
	var frame := Geometry.wall_frame(wall)
	var depth_axis: int = 2 - wall.axis
	if absf(frame.basis[depth_axis].normalized().dot(hit.normal)) < 0.42:
		_set_message("Начни выделение на широкой грани стены.")
		return
	var local := frame.affine_inverse() * Vector3(hit.position)
	_wall_target = weakref(target)
	_wall_face = signf(frame.basis[depth_axis].dot(hit.normal))
	_wall_first = _wall_corner(wall, local)
	_wall_hover = _wall_first
	_wall_dragging = true

func _update_wall_drag(camera: Camera3D, at: Vector2) -> void:
	var target := _wall_target.get_ref() as Node3D if _wall_target != null else null
	var wall := Geometry.wall_box(target)
	if wall.is_empty(): return
	var inverse := Geometry.wall_frame(wall).affine_inverse()
	var origin := inverse * camera.project_ray_origin(at)
	var direction := inverse.basis * camera.project_ray_normal(at)
	var depth_axis: int = 2 - wall.axis
	if absf(direction[depth_axis]) < 0.00001: return
	var depth: float = _wall_face * wall.size[depth_axis] * 0.5
	var point := origin + direction * ((depth - origin[depth_axis]) / direction[depth_axis])
	_wall_hover = _wall_corner(wall, point)

func _wall_corner(wall: Dictionary, point: Vector3) -> Vector2:
	var bottom: float = -wall.size.y * 0.5
	return Vector2(point[wall.axis], bottom if point.y < bottom + 0.12 else point.y)

func _next_wall_outline() -> void:
	if _wall_baking: return
	_wall_variant += 1
	_wires._request()

func _apply_wall_selection() -> void:
	if _wall_baking or _wall_dragging: return
	var target := _wall_target.get_ref() as Node3D if _wall_target != null else null
	var wall := Geometry.wall_box(target)
	var circuit := _wall_circuit.get_ref() as Node3D if _wall_circuit != null else null
	if wall.is_empty() or circuit == null: return
	var opening := Geometry.wall_opening(wall, _wall_first, _wall_hover)
	if opening.size.x < 0.2 or opening.size.y < 0.2:
		_set_message("Выдели область шириной и высотой от 20 см.")
		return
	var outline := Geometry.breach_outline(opening, wall, _wall_variant)
	var outlines := Geometry.wall_openings(target, _wall_id)
	if Geometry.opening_overlaps(outline, outlines):
		_set_message("Участки проломов должны быть раздельными.")
		return
	outlines[_wall_id] = outline
	var revision := _wall_revision
	_wall_baking = true
	var baked := await Geometry.bake_wall_partition(wall, outlines, _scene)
	if not is_inside_tree() or revision != _wall_revision: return
	_wall_baking = false
	if not is_instance_valid(target) or not is_instance_valid(circuit) or baked.is_empty():
		_set_message("Пролом не построен. Для вырезания нужен замкнутый меш стены.")
		return
	var answer: Dictionary = _actions.assign_mechanism_role(_scene, target, "destroyed", circuit, "", _wall_id, outline, baked)
	if not answer.ok:
		_set_message(str(answer.error))
		return
	cancel_wall_selection()
	focus_component(circuit, str(answer.id))
	_set_message("Участок пролома применён. Сохрани сцену.")

func draw_wall_selection(overlay: Control, camera: Camera3D) -> void:
	if not wall_selection_active() or not is_instance_valid(camera): return
	var target := _wall_target.get_ref() as Node3D if _wall_target != null else null
	var wall := Geometry.wall_box(target)
	if wall.is_empty(): return
	var opening := Geometry.wall_opening(wall, _wall_first, _wall_hover)
	if not opening.has_area(): return
	var depth: float = _wall_face * (wall.size[2 - wall.axis] * 0.5 + 0.015)
	var frame := Geometry.wall_frame(wall)
	for previous: PackedVector2Array in Geometry.wall_openings(target, _wall_id).values():
		_draw_wall_outline(overlay, camera, frame, wall.axis, depth, previous, Color(0.98, 0.71, 0.34))
	var outline := Geometry.breach_outline(opening, wall, _wall_variant)
	_draw_wall_outline(overlay, camera, frame, wall.axis, depth, outline, Color(0.42, 0.92, 0.95))

func _draw_wall_outline(overlay: Control, camera: Camera3D, frame: Transform3D, axis: int,
		depth: float, outline: PackedVector2Array, color: Color) -> void:
	if outline.is_empty(): return
	var polygon := PackedVector2Array()
	for point in outline:
		var local := Vector3(point.x, point.y, depth) if axis == 0 else Vector3(depth, point.y, point.x)
		var world := frame * local
		if camera.is_position_behind(world): return
		polygon.append(camera.unproject_position(world))
	overlay.draw_colored_polygon(polygon, Color(color, 0.18))
	polygon.append(polygon[0])
	overlay.draw_polyline(polygon, color, 2.0, true)

func _open_binding_picker() -> void:
	var circuit := _wires.circuit() as Node3D
	var component: Node = circuit.component(_focus_id) if circuit != null else null
	if component == null: return
	if not is_instance_valid(_binding_picker):
		_binding_picker = ConfirmationDialog.new()
		_binding_picker.title = "Привязать объект"
		_binding_picker.ok_button_text = "Привязать"
		var body := VBoxContainer.new()
		_binding_picker.add_child(body)
		_binding_key = OptionButton.new()
		body.add_child(_binding_key)
		_binding_search = LineEdit.new()
		_binding_search.placeholder_text = "Найти объект по имени"
		_binding_search.text_changed.connect(_filter_binding_candidates)
		body.add_child(_binding_search)
		_binding_list = ItemList.new()
		_binding_list.custom_minimum_size = Vector2(500, 300)
		_binding_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(_binding_list)
		_binding_list.item_activated.connect(func(_i): _confirm_binding())
		_binding_picker.confirmed.connect(_confirm_binding)
		_binding_picker.dialog_hide_on_ok = false
		add_child(_binding_picker)
	_binding_circuit = weakref(circuit)
	_binding_id = _focus_id
	_binding_key.visible = component.kind == "socket"
	if _binding_key.visible: _workspace.fill_socket_items(_binding_key, component.socket_item_id)
	_binding_search.clear()
	_binding_candidates.clear()
	var candidates := _scene.find_children("*", "Node3D", true, false)
	for node in candidates:
		if not circuit.owns_target(node) or node.owner == null or node.has_meta("mechanism_role_id") or node.has_meta("mechanism_object_path"):
			continue
		if component.kind == "socket" and not node is Marker3D: continue
		if component.kind == "lamp" and not (node is Light3D or node is MeshInstance3D): continue
		if not Model.Catalog.special_binding_error(component.kind, node).is_empty(): continue
		if component.kind == "presence" and node is EmberInteract: continue
		if not Geometry.valid_destruction_target(component.kind, node):
			if component.kind != "destroyed" or not Geometry.can_author_breakable_section(node): continue
		if component.kind == "impact" and not node is PhysicsBody3D: continue
		if component.kind == "camera" and node.get_script() != preload("res://scripts/ember_camera_zone.gd"): continue
		if component.kind == "attract" and not node is RigidBody3D: continue
		if component.kind in ["drive", "stop"] and not Geometry.can_move_target(node): continue
		_binding_candidates.append(_scene.get_path_to(node))
	_filter_binding_candidates("")
	_binding_picker.popup_centered()
	_binding_search.grab_focus()

func _filter_binding_candidates(query: String) -> void:
	_binding_list.clear()
	var current := _selection.call() as Node3D if _selection.is_valid() else null
	var current_path := _scene.get_path_to(current) if is_instance_valid(current) and _scene.is_ancestor_of(current) else NodePath()
	for path in _binding_candidates:
		if not query.is_empty() and not str(path).containsn(query): continue
		var index := _binding_list.add_item(str(path))
		_binding_list.set_item_metadata(index, path)
		if path == current_path: _binding_list.select(index)

func _confirm_binding() -> void:
	var circuit := _binding_circuit.get_ref() as Node3D if _binding_circuit != null else null
	var component: Node = circuit.component(_binding_id) if circuit != null else null
	var selected := _binding_list.get_selected_items()
	if component == null or selected.is_empty():
		_binding_picker.title = "Выбери объект в списке"
		return
	var target := _scene.get_node_or_null(_binding_list.get_item_metadata(selected[0])) as Node3D
	var key := str(_binding_key.get_selected_metadata()) if component.kind == "socket" else ""
	var answer: Dictionary = _actions.assign_mechanism_role(_scene, target, component.kind, circuit, key, _binding_id)
	if not answer.ok:
		_binding_picker.title = str(answer.error)
		return
	_binding_picker.hide()
	_binding_picker.title = "Привязать объект"
	focus_component(circuit, str(answer.id))
	_set_message("Объект привязан")

func _spawn_bound_object() -> void:
	var circuit := _wires.circuit() as Node3D
	var component: Node = circuit.component(_focus_id) if circuit != null else null
	if component == null or not _place_object.is_valid(): return
	var answer: Dictionary = _place_object.call(circuit, component.kind, _focus_id)
	if answer.is_empty():
		_set_message("Не удалось разместить деталь. Проверь схему и место размещения.")
		return
	focus_component(circuit, str(answer.id))
	_set_message("Объект размещён и привязан")

func _locate_bound_object() -> void:
	var object := _wires.focused_target() as Node3D
	if is_instance_valid(object) and _locate_object.is_valid():
		_locate_object.call(Geometry.object_for(object))

func _available() -> bool:
	return is_instance_valid(_scene) and _scene.is_inside_tree() and _workspace._available()

func release_view() -> void:
	if is_instance_valid(_wires) and is_instance_valid(_wires._picker) and _wires._picker.item_selected.is_connected(_on_circuit_selected):
		_wires._picker.item_selected.disconnect(_on_circuit_selected)
	if is_instance_valid(_wires) and is_instance_valid(_wires._picker) and _wires._picker.get_parent() == self:
		remove_child(_wires._picker); _wires.add_child(_wires._picker); _wires._picker.hide()

func _on_circuit_selected(_index: int) -> void:
	_show_chest(null)
	_show_detail_condition(null)
	_show_fruit_tree(null)
	_focus_id = ""; _object = null
	_wires._selected = ""; _wires._draft = ""
	var circuit: Node3D = _wires.circuit()
	if circuit == null: refresh(); return
	_workspace.focus_component(circuit, "")
	_palette.hide(); _new_circuit.visible = placing_parts and _wires._picker.item_count > 0; _fields.hide(); _role.hide()
	_title.text = str(circuit.name)
	_logic_menu.disabled = false
	_refresh_component_picker(circuit)
	_update_socket_role()
	_binding_controls()
	_wires.request_overlay()
	_set_message("Выбери карточку схемы или объект на карте." if graph_docked else "Выбери предмет в3D или логический блок.")

func refresh() -> void:
	if not _available(): return
	_chest_panel.hide()
	_condition_panel.hide()
	_fruit_panel.hide()
	_wires._picker.visible = _wires._picker.item_count > 0
	if _focus_circuit != null and not _focus_id.is_empty():
		var focused := _focus_circuit.get_ref() as Node3D
		if focused != null and focused.is_inside_tree() and _scene.is_ancestor_of(focused) and focused.component(_focus_id) != null:
			focus_component(focused, _focus_id); return
		_focus_id = ""
	var object: Node3D = _selection.call() as Node3D if _selection.is_valid() else null
	if object != null and object != _scene and _scene.is_ancestor_of(object):
		_object = object
		var parent: Node = object
		while parent != null and parent != _scene:
			if parent.has_meta("mechanism_role_id"): _object = parent.get_parent() as Node3D; break
			parent = parent.get_parent()
	else: _object = null
	if _object is EmberRegion and _object.kind == "chest":
		_show_chest(_object)
		_binding_controls()
		_fields.hide()
		_new_circuit.hide()
		_palette.hide()
		_socket_item.hide()
		_role.hide()
		_logic_picker.hide()
		_title.text = "Сундук · " + str(_object.name)
		_set_message("")
		return
	var interest := _object is Marker3D and _object.is_in_group(EmberPartyFollowers.INTEREST_GROUP)
	var world_item := is_instance_valid(_object) and _object.has_meta("mechanism_item_placement")
	if interest or world_item:
		_binding_controls()
		_fields.hide()
		_new_circuit.hide()
		_palette.hide()
		_socket_item.hide()
		_role.hide()
		_logic_picker.hide()
		_show_detail_condition(_object)
		_title.text = ("Точка интереса · " if interest else "Предмет · ") + str(_object.name)
		_set_message("Поставь рядом с объектом и поверни к нему ось −Z." if interest else "")
		return
	if is_instance_valid(_object) and _object.get_script() == preload("res://scripts/ember_fruit_tree.gd"):
		_binding_controls()
		_fields.hide()
		_new_circuit.hide()
		_palette.hide()
		_socket_item.hide()
		_role.hide()
		_logic_picker.hide()
		_show_fruit_tree(_object)
		_title.text = "Яблоня · " + str(_object.name)
		_set_message("Удар по стволу сбивает яблоко. Подбор в игре по F.")
		return
	if is_instance_valid(_object) and _object.has_method("snapshot") and _object.has_method("toggle_lever"):
		_wires.refresh_circuits()
		for i in _wires._picker.item_count:
			if _wires._picker.get_item_metadata(i).get_ref() == _object:
				_wires._picker.select(i); _on_circuit_selected(i); return
	var circuit: Node3D = _wires.circuit()
	var id := ""
	if is_instance_valid(_object):
		for owner_node in _scene.find_children("*", "Node3D", true, false):
			if not owner_node.has_method("snapshot") or not owner_node.has_method("toggle_lever"): continue
			for row in owner_node.snapshot().nodes:
				if str(row.target).is_empty(): continue
				var bound := Geometry.object_for(owner_node.get_node_or_null(NodePath(str(row.target))) as Node3D)
				if bound == _object:
					circuit = owner_node; id = str(row.id); break
			if not id.is_empty(): break
	_logic_menu.disabled = circuit == null
	_refresh_component_picker(circuit)
	if not id.is_empty(): focus_component(circuit, id); return
	if graph_docked:
		_wires._selected = ""
		if circuit != null: _workspace.focus_component(circuit, "")
		_wires.request_overlay()
	_binding_controls()
	_title.text = str(_object.name) if is_instance_valid(_object) else ("Механизмы сцены" if graph_docked else "Выбери объект в3D")
	_palette.visible = is_instance_valid(_object) and not bool(_palette.get_meta("mechanism_tool_hidden", false)); _new_circuit.visible = (placing_parts or _palette.visible) and _wires._picker.item_count > 0; _fields.hide(); _role.hide()
	_set_message("Выбери роль предмета" if is_instance_valid(_object) else ("Открой схему или выбери объект на карте." if graph_docked else "Или выбери логический блок в списке."))
	for kind in _roles: _roles[kind].disabled = not is_instance_valid(_object)
	_update_socket_role()

func focus_component(circuit: Node3D, id: String) -> void:
	if not _available() or circuit == null or not _scene.is_ancestor_of(circuit) or circuit.component(id) == null: return
	_show_chest(null)
	_show_detail_condition(null)
	_show_fruit_tree(null)
	_focus_circuit = weakref(circuit); _focus_id = id
	_wires._picker.show()
	for i in _wires._picker.item_count:
		if _wires._picker.get_item_metadata(i).get_ref() == circuit: _wires._picker.select(i); break
	_wires._selected = id; _workspace.focus_component(circuit, id)

func _show_note() -> void:
	_show_graph_annotation("Заметка", "Двойной щелчок открывает полный текст заметки.")

func _show_group(label: String) -> void:
	_show_graph_annotation(label, "Названия входов и выходов можно изменить в меню «Группы».")
	_role.text = "Группа схемы"
	_role.show()

func _show_graph_annotation(label: String, hint: String) -> void:
	if not _available(): return
	_focus_id = ""
	_object = null
	_wires._selected = ""
	_title.text = label
	_role.hide()
	_fields.hide()
	_palette.hide()
	_binding_controls()
	_wires.request_overlay()
	_set_message(hint)

func _show_component(circuit: Node3D, id: String) -> void:
	if not _available(): return
	var component: Node = circuit.component(id) if circuit != null else null
	if component == null: return
	_focus_circuit = weakref(circuit); _focus_id = id
	_add_motion.disabled = false
	_logic_menu.disabled = false
	for i in _wires._picker.item_count:
		if _wires._picker.get_item_metadata(i).get_ref() == circuit: _wires._picker.select(i); break
	_refresh_component_picker(circuit)
	_title.text = str(component.label); _role.text = str(Model.LABELS[component.kind]); _role.show()
	_palette.hide(); _new_circuit.visible = placing_parts and _wires._picker.item_count > 0; _fields.show(); _set_message("")
	_wires._selected = id
	_binding_controls(component)
	_wires.request_overlay()
	_update_socket_role()

func _refresh_component_picker(circuit: Node3D) -> void:
	_logic_picker.clear()
	if graph_docked or circuit == null:
		_logic_picker.hide()
		return
	for row in circuit.snapshot().nodes:
		if str(row.kind) in Model.LOGIC_KINDS:
			_logic_picker.add_item(str(row.label))
			_logic_picker.set_item_metadata(_logic_picker.item_count - 1, str(row.id))
	_logic_picker.visible = _logic_picker.item_count > 0

func select_native_object() -> void:
	_focus_id = ""; refresh()

func _set_message(message: String) -> void:
	_message.text = message; _message.visible = not message.is_empty()

func _update_socket_role() -> void:
	_socket_item.visible = _palette.visible and _object is Marker3D
	if not _socket_item.visible:
		_roles["socket"].disabled = true
		_roles["socket"].tooltip_text = "Выбери Marker3D внутри объекта с отверстием"
		return
	var selected := str(_socket_item.get_selected_metadata()) if _socket_item.item_count > 0 else ""
	_workspace.fill_socket_items(_socket_item, selected)
	_roles["socket"].disabled = _socket_item.selected <= 0
	_roles["socket"].tooltip_text = "Назначить маркеру выбранный ключевой предмет"


func assign_role(kind: String) -> void:
	if not _available(): return
	var item_id := str(_socket_item.get_selected_metadata()) if kind == "socket" and _socket_item.selected > 0 else ""
	var result: Dictionary = _actions.assign_mechanism_role(_scene, _object, kind, null if _new_circuit.button_pressed else _wires.circuit(), item_id)
	if not result.ok: _set_message(str(result.error)); return
	_new_circuit.button_pressed = false
	_wires.refresh_circuits(); focus_component(result.circuit, str(result.id))

func _add_wired_logic(circuit: Node3D, kind: String, source_id: String, world_position: Vector3) -> void:
	if not _available() or circuit != _wires.circuit(): return
	_workspace.focus_component(circuit, "")
	var id: String = _workspace.add_logic(kind, source_id, world_position)
	if not id.is_empty():
		focus_component(circuit, id); _wires.continue_from(circuit, id)
