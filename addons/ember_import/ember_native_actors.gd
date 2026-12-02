@tool
extends Node

const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")
const ThemeStyle := preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const GroundPicker := preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const BehaviorEditor := preload("res://addons/ember_import/ember_actor_behavior_editor.gd")
const CivilianEditor := preload("res://addons/ember_import/ember_civilian_card_editor.gd")
const SpawnConditionEditor := preload("res://addons/ember_import/ember_actor_spawn_condition_editor.gd")
const EnemyModelEditor := preload("res://addons/ember_import/ember_enemy_model_editor.gd")
const FieldBindingEditor := preload("res://addons/ember_import/ember_field_binding_editor.gd")
const RosterEditor := preload("res://addons/ember_import/ember_actor_roster_editor.gd")
const RosterPlacement := preload("res://addons/ember_import/ember_actor_roster_placement.gd")
const TOOLS := {"select": "Выбрать", "place": "Поставить", "route": "Маршрут", "zone": "Зона появления"}
const ROUTE_HINT := "Перетащи точку, щёлкни по линии для вставки или по земле для добавления в конец. Delete удаляет выбранную точку."
const ROUTE_COLOR := Color("80d8cc")
const ZONE_COLOR := Color("e4bb76")

var _plugin: EditorPlugin
var _toolbar: Button
var _left: PanelContainer
var _library: PanelContainer
var _tab: Button
var _cards: HBoxContainer
var _filter: LineEdit
var _status: Label
var _remove_point: Button
var _route_stage: OptionButton
var _edit_next_route := false
var _route_point := -1
var _route_drag := false
var _route_start := Vector2.INF
var _route_preview := Vector3.INF
var _route_insert := -1
var _settings: Button
var _behavior: BehaviorEditor
var _placed_dialog := AcceptDialog.new()
var _placed_filter := LineEdit.new()
var _placed_list := ItemList.new()
var _spawn: Button
var _spawn_options: AcceptDialog
var _repeat_spawn: CheckButton
var _spawn_delay: SpinBox
var _spawn_error: Label
var _spawn_condition: SpawnConditionEditor
var _clear_zone: Button
var _content: Button
var _model_button: Button
var _model_editor: EnemyModelEditor
var _field_binding: FieldBindingEditor
var _roster_editor: RosterEditor
var _roster_button: Button
var _roster_placement: RosterPlacement
var _binding_button: Button
var _binding_target: Node3D
var _new_civilian: Button
var _edit_civilian: Button
var _civilian_editor: CivilianEditor
var _tool_buttons: Dictionary = {}
var _category_buttons: Array[Button] = []
var _scene: Node
var _props: Node3D
var _map: EmberMapLoader
var _terrain: Node3D
var _selection: Node3D
var _member: CharacterBody3D
var _camera: Camera3D
var _cursor := Vector3.INF
var _tool := "select"
var _enemies := false
var _card: Dictionary = {}
var _entries: Array[Dictionary] = []
var _pending_positions: Array[Vector3] = []
var _zone_first := Vector3.INF


func attach(plugin: EditorPlugin, toolbar: Button) -> void:
	_plugin = plugin
	_toolbar = toolbar
	var theme := ThemeStyle.build(EditorInterface.get_editor_theme())
	_left = PanelContainer.new()
	_left.name = "EmberActorTools"
	_left.theme = theme
	var tools := VBoxContainer.new()
	_left.add_child(tools)
	for key: String in TOOLS:
		var button := _button(TOOLS[key])
		button.toggle_mode = true
		tools.add_child(button)
		button.pressed.connect(_set_tool.bind(key))
		_tool_buttons[key] = button
	_route_stage = OptionButton.new()
	_route_stage.add_item("До этапа квеста")
	_route_stage.add_item("После этапа квеста")
	_route_stage.item_selected.connect(_select_route_stage)
	tools.add_child(_route_stage)
	_remove_point = _button("Удалить точку")
	_remove_point.tooltip_text = "Удалить выбранную точку · Delete. На маршруте остаётся хотя бы одна точка."
	_remove_point.pressed.connect(_remove_selected_route_point)
	tools.add_child(_remove_point)
	_settings = _button("Поведение")
	_settings.pressed.connect(_inspect_behavior)
	tools.add_child(_settings)
	_behavior = BehaviorEditor.new()
	add_child(_behavior)
	_behavior.setup(theme)
	_behavior.applied.connect(_apply_behavior)
	var placed := _button("На карте…")
	placed.pressed.connect(_open_placed_list)
	tools.add_child(placed)
	_build_placed_list(theme)
	_spawn = _button("Настроить спавн")
	_spawn.pressed.connect(_inspect_spawn)
	tools.add_child(_spawn)
	_build_spawn_options(theme)
	_clear_zone = _button("Убрать зону")
	_clear_zone.pressed.connect(_remove_zone)
	tools.add_child(_clear_zone)
	_content = _button("Боевые данные")
	_content.pressed.connect(_open_fighter)
	tools.add_child(_content)
	_model_button = _button("Модель врага")
	_model_button.pressed.connect(_open_enemy_model)
	tools.add_child(_model_button)
	_model_editor = EnemyModelEditor.new()
	_model_editor.theme = theme
	_model_editor.model_chosen.connect(_replace_enemy_model)
	add_child(_model_editor)
	_roster_button = _button("Состав отряда…")
	_roster_button.pressed.connect(_open_roster)
	tools.add_child(_roster_button)
	_roster_editor = RosterEditor.new()
	_roster_editor.theme = theme
	_roster_editor.placement_requested.connect(_start_roster_placement)
	add_child(_roster_editor)
	_binding_button = _button("Привязать бой…")
	_binding_button.tooltip_text = "Выберите на карте объект, который запускает сценовую встречу."
	_binding_button.pressed.connect(_open_field_binding)
	tools.add_child(_binding_button)
	_field_binding = FieldBindingEditor.new()
	_field_binding.setup(_plugin, theme)
	add_child(_field_binding)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_left.hide()

	_library = PanelContainer.new()
	_library.name = "EmberActorLibrary"
	_library.theme = theme
	var column := VBoxContainer.new()
	_library.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var group := ButtonGroup.new()
	for enemy_group in [false, true]:
		var category := _button("Враги" if enemy_group else "Мирные NPC", &"WorkshopSegmentButton")
		category.toggle_mode = true
		category.button_group = group
		category.set_pressed_no_signal(not enemy_group)
		category.pressed.connect(_category.bind(enemy_group))
		top.add_child(category)
		_category_buttons.append(category)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Найти персонажа"
	_filter.clear_button_enabled = true
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(_filter_cards)
	top.add_child(_filter)
	_new_civilian = _button("+ NPC")
	_new_civilian.tooltip_text = "Создать карточку мирного NPC."
	_new_civilian.pressed.connect(_edit_card.bind(false))
	top.add_child(_new_civilian)
	_edit_civilian = _button("Карточка")
	_edit_civilian.tooltip_text = "Изменить общую карточку выбранного мирного NPC."
	_edit_civilian.pressed.connect(_edit_card.bind(true))
	top.add_child(_edit_civilian)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	scroll.add_child(_cards)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_tab = _plugin.add_control_to_bottom_panel(_library, "Библиотека персонажей")
	_tab.hide()
	_civilian_editor = CivilianEditor.new()
	_civilian_editor.setup(_plugin.get_undo_redo(), theme)
	_civilian_editor.published.connect(_refresh_civilian_cards)
	add_child(_civilian_editor)
	EditorInterface.get_selection().selection_changed.connect(_sync_editor_selection)


func release() -> void:
	close()
	var selection := EditorInterface.get_selection()
	if selection.selection_changed.is_connected(_sync_editor_selection):
		selection.selection_changed.disconnect(_sync_editor_selection)
	_plugin.remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_plugin.remove_control_from_bottom_panel(_library)
	_left.queue_free()
	_library.queue_free()


func active() -> bool:
	return is_instance_valid(_scene)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and active() and not _enemies:
		_refresh_published_characters.call_deferred()


func _refresh_published_characters() -> void:
	if not active() or _enemies:
		return
	var published := Placement.library(false)
	if published == _entries:
		return
	var selected := _card.get("civilian") as EmberCivilianCard
	_refresh_civilian_cards(selected.civilian_id if selected != null else "")


func toggle() -> void:
	if active():
		close()
		return
	var scene := EditorInterface.get_edited_scene_root()
	var map := scene as EmberMapLoader
	if map == null and scene != null:
		map = scene.get_node_or_null("Map") as EmberMapLoader
	if map == null or not is_instance_valid(map.authored_terrain3d) or not map.has_node("Props"):
		_toolbar.set_pressed_no_signal(false)
		return
	_scene = scene
	_map = map
	_props = map.get_node("Props") as Node3D
	_terrain = map.authored_terrain3d
	var selection := EditorInterface.get_selection()
	if _terrain in selection.get_selected_nodes():
		selection.clear()
	EditorInterface.set_main_screen_editor("3D")
	_toolbar.set_pressed_no_signal(true)
	_left.show()
	_tab.show()
	_plugin.make_bottom_panel_item_visible(_library)
	_entries = Placement.library(_enemies)
	_filter_cards(_filter.text)
	_sync_editor_selection()
	_set_tool("select")


func close() -> void:
	if not active() and not _left.visible:
		return
	_scene = null
	_map = null
	_props = null
	_terrain = null
	_selection = null
	_member = null
	_edit_next_route = false
	_reset_route_pointer()
	_binding_target = null
	_camera = null
	_cursor = Vector3.INF
	_card = {}
	_entries.clear()
	_pending_positions.clear()
	_zone_first = Vector3.INF
	if _civilian_editor.visible:
		_civilian_editor.discard()
	_spawn_options.hide()
	_behavior.hide()
	_placed_dialog.hide()
	_field_binding.hide()
	_roster_editor.discard()
	_roster_placement = null
	if _model_editor.visible:
		_model_editor.discard()
	_left.hide()
	if _library.is_visible_in_tree():
		_plugin.hide_bottom_panel()
	_tab.hide()
	_toolbar.set_pressed_no_signal(false)
	_plugin.update_overlays()


func context_changed(scene: Node) -> void:
	if scene != _scene:
		close()


func _button(title: String, kind: StringName = &"WorkshopToolButton") -> Button:
	var button := Button.new()
	button.text = title
	button.theme_type_variation = kind
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func _category(value: bool) -> void:
	_enemies = value
	for index in _category_buttons.size():
		_category_buttons[index].set_pressed_no_signal(index == int(value))
	_card = {}
	_entries = Placement.library(value)
	_filter_cards(_filter.text)
	_set_tool("select")


func _filter_cards(query: String) -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for entry in _entries:
		if not query.strip_edges().is_empty() and not ("%s %s" % [entry.name, entry.tip]).containsn(query.strip_edges()):
			continue
		var card := _button(entry.name)
		card.tooltip_text = entry.tip
		card.custom_minimum_size = Vector2(132, 36)
		card.toggle_mode = true
		card.button_group = group
		card.set_pressed_no_signal(_card == entry)
		card.pressed.connect(_choose.bind(entry))
		_cards.add_child(card)
	if _cards.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "Подходящих персонажей нет."
		_cards.add_child(empty)


func _choose(entry: Dictionary) -> void:
	_card = entry
	_set_tool("place")


func _edit_card(existing: bool) -> void:
	var card := _selected_civilian_card() if existing else null
	if existing and card == null:
		return
	_civilian_editor.edit(card, _map.default_npc_model)


func _selected_civilian_card() -> EmberCivilianCard:
	if _selected() and _selection is CharacterBody3D:
		var placed := _selection.get("civilian_card") as EmberCivilianCard
		if placed != null and _tool != "place":
			return placed
	return _card.get("civilian") as EmberCivilianCard


func _refresh_civilian_cards(card_id: String) -> void:
	if not active() or _enemies:
		return
	_entries = Placement.library(false)
	_card = {}
	for entry in _entries:
		var card := entry.get("civilian") as EmberCivilianCard
		if card != null and card.civilian_id == card_id:
			_card = entry
			break
	if not _card.is_empty() and not _filter.text.strip_edges().is_empty():
		if not ("%s %s" % [_card.name, _card.tip]).containsn(_filter.text.strip_edges()):
			_filter.clear()
	if _tool == "place" and _card.is_empty():
		_set_tool("select")
	_filter_cards(_filter.text)
	_refresh_actions()


func _set_tool(name: String) -> void:
	_tool = name
	_reset_route_pointer()
	if name != "roster":
		_roster_placement = null
	_cursor = Vector3.INF
	_pending_positions.clear()
	_zone_first = Vector3.INF
	match name:
		"place":
			_placement_status()
		"route":
			_status.text = ROUTE_HINT
		"zone":
			_status.text = "Укажите два противоположных угла зоны на земле."
		"roster":
			_roster_prompt()
		_:
			_status.text = "Выберите персонажа на карте или карточку в библиотеке."
	for key: String in _tool_buttons:
		_tool_buttons[key].set_pressed_no_signal(key == _tool)
	_refresh_actions()
	_plugin.update_overlays()


func _selected() -> bool:
	return is_instance_valid(_selection) and _selection.is_inside_tree()


func _selected_member() -> CharacterBody3D:
	return _member if is_instance_valid(_member) and _member.is_inside_tree() else Placement.actor(_selection)


func _refresh_actions() -> void:
	var selected := _selected()
	var enemy := _selected_enemy_placement()
	_tool_buttons["route"].disabled = not selected
	_tool_buttons["zone"].disabled = not enemy
	var stage_rule := _route_stage_rule()
	_route_stage.visible = _tool == "route" and not stage_rule.is_empty()
	_route_stage.select(int(_edit_next_route and not stage_rule.is_empty()))
	_route_stage.tooltip_text = "Условие перехода задаётся в «Поведение»." if not stage_rule.is_empty() else ""
	_remove_point.visible = _tool == "route"
	_remove_point.disabled = not selected or _route_point < 0 or _route_point >= _selected_route().size() or _selected_route().size() <= 1
	_settings.disabled = not selected
	_spawn.visible = enemy
	_clear_zone.visible = _tool == "zone" and enemy
	_clear_zone.disabled = not enemy or not _selection.has_node("SpawnZone")
	_content.visible = selected and not _selection is CharacterBody3D
	_model_button.visible = enemy and not _selected_member() is EmberFieldEnemy
	_roster_button.visible = enemy
	_new_civilian.visible = not _enemies
	_edit_civilian.visible = not _enemies
	_edit_civilian.disabled = _selected_civilian_card() == null
	_binding_button.disabled = not is_instance_valid(_binding_target)


func _sync_editor_selection() -> void:
	if not active():
		return
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var node: Node = selected[0] if selected.size() == 1 else null
	_binding_target = _selected_binding_target(node)
	var member: CharacterBody3D
	while node != null and node != _props:
		if node is CharacterBody3D:
			member = node
		var actor_root := _actor_root(member) if member != null else null
		if actor_root == null and node.has_meta(Placement.PLACEMENT) and node.get_parent() == _props:
			actor_root = node as Node3D
			member = Placement.actor(actor_root)
		if actor_root != null:
			if _selection != actor_root or _member != member:
				_edit_next_route = false
				_reset_route_pointer()
			_selection = actor_root
			_member = member
			_binding_target = null
			if (_tool == "zone" or _tool == "roster") and not _selected_enemy_placement():
				_set_tool("select")
			else:
				_refresh_actions()
				_plugin.update_overlays()
			return
		node = node.get_parent()
	_selection = null
	_member = null
	_edit_next_route = false
	if _tool in ["route", "zone", "roster"]:
		_set_tool("select")
	else:
		_refresh_actions()
		_plugin.update_overlays()


func _selected_binding_target(node: Node) -> Node3D:
	if node != null and node.name == &"FieldBattleBinding":
		node = node.get_parent()
	while node != null and node != _props:
		if node.has_meta(Placement.PLACEMENT):
			return null
		if node is Node3D and node.owner == _scene and node.get_parent() != _props:
			var parent := node.get_parent()
			if parent != null and parent.get_script() == Placement.FIELD_ENCOUNTER:
				return node if not node is Area3D else null
		if node.get_parent() == _props and node.owner == _scene:
			return node as Node3D if node.get_script() != Placement.FIELD_ENCOUNTER else null
		node = node.get_parent()
	return null


func _open_field_binding() -> void:
	if is_instance_valid(_binding_target):
		_field_binding.open(_scene, _binding_target)


func _select_actor(root: Node3D, member: CharacterBody3D = null) -> void:
	var body := member if member != null else Placement.actor(root)
	if root != _selection or body != _member:
		_edit_next_route = false
		_reset_route_pointer()
	var selection := EditorInterface.get_selection()
	if selection.get_selected_nodes() != [body]:
		selection.clear()
		selection.add_node(body)
	EditorInterface.edit_node(body)
	_selection = root
	_member = body
	_binding_target = null
	_refresh_actions()
	_plugin.update_overlays()


func _route_stage_rule() -> Dictionary:
	if _selected() and _selection.get_script() == Placement.CIVILIAN_ACTIVITY:
		return _selection.activity_condition()
	return {}


func _select_route_stage(index: int) -> void:
	_edit_next_route = index == 1 and not _route_stage_rule().is_empty()
	_reset_route_pointer()
	_cursor = Vector3.INF
	_status.text = ROUTE_HINT
	_refresh_actions()
	_plugin.update_overlays()


func _active_route_property() -> StringName:
	return &"next_route" if _edit_next_route and not _route_stage_rule().is_empty() else Placement.route_property(_selection)


func _selected_route() -> Array[NodePath]:
	return _selected_member().get(_active_route_property())


func _build_placed_list(theme_style: Theme) -> void:
	_placed_dialog.title = "Персонажи на карте"
	_placed_dialog.theme = theme_style
	_placed_dialog.ok_button_text = "Выбрать на карте"
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(470, 320)
	_placed_dialog.add_child(column)
	_placed_filter.placeholder_text = "Найти по имени или узлу"
	_placed_filter.clear_button_enabled = true
	_placed_filter.text_changed.connect(_fill_placed_list)
	column.add_child(_placed_filter)
	_placed_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_placed_list.item_selected.connect(func(_index: int) -> void: _placed_dialog.get_ok_button().disabled = false)
	_placed_list.item_activated.connect(func(_index: int) -> void: _choose_placed_actor())
	column.add_child(_placed_list)
	_placed_dialog.confirmed.connect(_choose_placed_actor)
	add_child(_placed_dialog)


func _open_placed_list() -> void:
	if not active():
		return
	_placed_filter.clear()
	_fill_placed_list("")
	_placed_dialog.popup_centered()
	_placed_filter.grab_focus()


func _fill_placed_list(query: String) -> void:
	_placed_list.clear()
	_placed_dialog.get_ok_button().disabled = true
	if not active():
		return
	var filter := query.strip_edges().to_lower()
	for node in _props.find_children("*", "CharacterBody3D", true, false):
		var body := node as CharacterBody3D
		if _actor_root(body) == null:
			continue
		var caption := _actor_caption(body)
		var path := str(_props.get_path_to(body))
		if not filter.is_empty() and not (caption + " " + path).to_lower().contains(filter):
			continue
		var index := _placed_list.add_item("%s   ·   %s" % [caption, path])
		_placed_list.set_item_metadata(index, _scene.get_path_to(body))
		if _selected() and body == _selected_member():
			_placed_list.select(index)
			_placed_dialog.get_ok_button().disabled = false


func _choose_placed_actor() -> void:
	var rows := _placed_list.get_selected_items()
	if rows.is_empty() or not active():
		return
	var body := _scene.get_node_or_null(_placed_list.get_item_metadata(rows[0])) as CharacterBody3D
	var root := _actor_root(body)
	if root == null:
		return
	_set_tool("select")
	_select_actor(root, body)
	_placed_dialog.hide()


func _actor_caption(body: CharacterBody3D) -> String:
	if body.get_script() == Placement.CIVILIAN_ACTIVITY:
		if body.civilian_card != null:
			return body.civilian_card.display_name
		if not body.activity_text.is_empty():
			return body.activity_text
	elif not body.field_display_name.is_empty():
		return body.field_display_name
	return str(body.name)


func _inspect_behavior() -> void:
	if _selected():
		var body := _selected_member()
		if body is EmberFieldEnemy and body.unit != null and body.unit.field_profile != null:
			EditorInterface.edit_resource(body.unit.field_profile)
		else:
			_behavior.open(body, _actor_caption(body))


func _apply_behavior(body: CharacterBody3D, changes: Dictionary) -> void:
	if not active() or not is_instance_valid(body):
		return
	var root := _actor_root(body)
	if root == null:
		return
	var previous := {}
	for key: String in changes.keys():
		var value: Variant = body.get(key)
		if value == changes[key]:
			changes.erase(key)
		else:
			previous[key] = value
	if changes.is_empty():
		return
	var history := _plugin.get_undo_redo()
	history.create_action("Настроить поведение персонажа", UndoRedo.MERGE_DISABLE, _scene)
	_record_actor_instance_edit(history, body)
	if changes.has("next_activity_condition") and not changes.next_activity_condition.is_empty() and body.next_route.is_empty():
		var point := Placement.marker(Vector3.ZERO)
		history.add_do_method(self, "_attach_marker", root, point, _scene)
		history.add_undo_method(self, "_detach", root, point)
		history.add_do_reference(point)
		var initial_route: Array[NodePath] = [NodePath(point.name)]
		changes["next_route"] = initial_route
		previous["next_route"] = body.next_route
	for key: String in changes:
		history.add_do_property(body, key, changes[key])
		history.add_undo_property(body, key, previous[key])
	history.add_do_method(self, "_update_actor_controls")
	history.add_undo_method(self, "_update_actor_controls")
	history.commit_action()
	_status.text = "Поведение обновлено. Точки можно настроить в «Маршрут»."


func _update_actor_controls() -> void:
	_reset_route_pointer()
	_refresh_actions()
	_plugin.update_overlays()


func _inspect_spawn() -> void:
	if not _selected_enemy_placement():
		return
	_repeat_spawn.set_pressed_no_signal(_selection.get("field_respawn_enabled"))
	_spawn_delay.set_value_no_signal(_selection.get("respawn_delay_seconds"))
	_spawn_delay.get_line_edit().text = str(_spawn_delay.value)
	_spawn_delay.editable = _repeat_spawn.button_pressed
	_spawn_error.text = ""
	_spawn_condition.load_rule(_selection.get("spawn_condition"))
	_spawn_options.popup_centered(Vector2i(420, 400))
	_fit_spawn_popup.call_deferred()


func _build_spawn_options(theme: Theme) -> void:
	_spawn_options = AcceptDialog.new()
	_spawn_options.title = "Появление отряда"
	_spawn_options.ok_button_text = "Применить"
	_spawn_options.dialog_hide_on_ok = false
	_spawn_options.add_cancel_button("Отмена")
	_spawn_options.confirmed.connect(_apply_spawn_options)
	_spawn_options.theme = theme
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 390
	_spawn_options.add_child(column)
	var condition_label := Label.new()
	condition_label.text = "Условие появления"
	column.add_child(condition_label)
	_spawn_condition = SpawnConditionEditor.new()
	column.add_child(_spawn_condition)
	_spawn_condition.mode.item_selected.connect(func(_index: int) -> void: _fit_spawn_popup.call_deferred())
	var area_hint := Label.new()
	area_hint.text = "Если задана зона, игрок должен также войти в неё."
	area_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(area_hint)
	_repeat_spawn = CheckButton.new()
	_repeat_spawn.text = "Возрождать после победы"
	column.add_child(_repeat_spawn)
	_spawn_delay = SpinBox.new()
	_spawn_delay.min_value = 1.0
	_spawn_delay.max_value = 600.0
	_spawn_delay.suffix = "с до возрождения"
	column.add_child(_spawn_delay)
	_repeat_spawn.toggled.connect(func(enabled: bool) -> void: _spawn_delay.editable = enabled)
	_spawn_error = Label.new()
	_spawn_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_spawn_error)
	add_child(_spawn_options)


func _fit_spawn_popup() -> void:
	if _spawn_options.visible:
		_spawn_error.text = ""
		_spawn_options.size = Vector2i(420, 445 if _spawn_condition.mode.selected == 2 else 400)


func _apply_spawn_options() -> void:
	if not _selected_enemy_placement():
		_spawn_options.hide()
		return
	var repeat := _repeat_spawn.button_pressed
	var condition := _spawn_condition.read_rule()
	if not condition.get("ok", false):
		_spawn_error.text = condition.error
		return
	var rule: Dictionary = condition.rule
	var before_rule: Dictionary = _selection.get("spawn_condition")
	var entered := _spawn_delay.get_line_edit().text.trim_suffix(_spawn_delay.suffix).strip_edges()
	var delay: float = _selection.get("respawn_delay_seconds")
	if repeat:
		if not entered.is_valid_float() or float(entered) < _spawn_delay.min_value or float(entered) > _spawn_delay.max_value:
			_spawn_error.text = "Введите задержку от 1 до 600 секунд."
			_spawn_delay.get_line_edit().grab_focus()
			_spawn_delay.get_line_edit().select_all()
			return
		delay = float(entered)
	if rule != before_rule or repeat != _selection.get("field_respawn_enabled") or not is_equal_approx(delay, _selection.get("respawn_delay_seconds")):
		var history := _plugin.get_undo_redo()
		history.create_action("Настроить появление", UndoRedo.MERGE_DISABLE, _scene)
		history.add_do_property(_selection, "field_respawn_enabled", repeat)
		history.add_undo_property(_selection, "field_respawn_enabled", _selection.get("field_respawn_enabled"))
		history.add_do_property(_selection, "respawn_delay_seconds", delay)
		history.add_undo_property(_selection, "respawn_delay_seconds", _selection.get("respawn_delay_seconds"))
		history.add_do_property(_selection, "spawn_condition", rule)
		history.add_undo_property(_selection, "spawn_condition", before_rule)
		history.commit_action()
	_spawn_options.hide()


func _open_fighter() -> void:
	if _selected() and not _selection is CharacterBody3D:
		var unit_id: String = _selected_member().get("combat_unit_id")
		var path := EmberCombatUnitCatalog.resource_path(unit_id)
		if not path.is_empty():
			close()
			_plugin._open_native_actor_fighter(unit_id, path)


func _open_roster() -> void:
	if _selected_enemy_placement():
		_roster_editor.open(_selection)


func _start_roster_placement(host: Node3D, rows: Array[Dictionary], encounter: EmberEncounterResource, signature: String) -> void:
	_roster_placement = RosterPlacement.new()
	_roster_placement.host = host
	_roster_placement.rows = rows
	_roster_placement.encounter = encounter
	_roster_placement.signature = signature
	if _roster_placement.next_row() < 0:
		_finish_roster()
	else:
		_set_tool("roster")


func _roster_prompt() -> void:
	var index := _roster_placement.next_row()
	var row := _roster_placement.rows[index]
	var unit := EmberCombatUnitCatalog.resource(row.unit_id)
	_status.text = "Поставьте %s · участник %d из %d. Esc отменяет изменения." % [
		unit.display_name if unit != null else row.unit_id, index + 1, _roster_placement.rows.size()]


func _place_roster_member(point: Vector3) -> void:
	if not _selected() or _selection != _roster_placement.host:
		_set_tool("select")
		return
	for other in _roster_placement.reserved_positions():
		var distance := (other - point).slide(Vector3.UP).length()
		if distance < 0.85 or distance > 12.0:
			_status.text = "Оставьте от 0,85 до 12 м до остальных участников."
			return
	_roster_placement.rows[_roster_placement.next_row()]["position"] = point
	if _roster_placement.next_row() < 0:
		_finish_roster()
	else:
		_roster_prompt()


func _finish_roster() -> void:
	var target := _roster_placement.host
	var patch := _roster_placement.prepare(_scene)
	_set_tool("select")
	if patch.has("error"):
		_status.text = patch.error
		return
	var previous: Dictionary = patch.previous
	var next: Dictionary = patch.next
	if previous == next:
		_status.text = "Расстановка уже совпадает с составом."
		return
	var history := _plugin.get_undo_redo()
	history.create_action("Обновить состав и расстановку", UndoRedo.MERGE_DISABLE, _scene)
	history.add_do_method(self, "_swap_roster", _scene, target, previous, next)
	history.add_undo_method(self, "_swap_roster", _scene, target, next, previous)
	for member in next.members:
		if member not in previous.members:
			history.add_do_reference(member)
	for marker in next.markers:
		history.add_do_reference(marker)
	for member in previous.members:
		if member not in next.members:
			history.add_undo_reference(member)
	for marker in previous.markers:
		history.add_undo_reference(marker)
	history.commit_action()
	_select_actor(target)
	_status.text = "Состав обновлён. Сохраните сцену, чтобы записать расстановку."
	if next.id != previous.id:
		_entries = Placement.library(_enemies)
		_card = {}
		_filter_cards(_filter.text)


func _swap_roster(root: Node, host: Node3D, previous: Dictionary, next: Dictionary) -> void:
	for child in previous.members:
		if child not in next.members and child.get_parent() == host:
			host.remove_child(child)
	for marker in previous.markers:
		if marker.get_parent() == host:
			host.remove_child(marker)
	for child in next.members + next.markers:
		if child.get_parent() == null:
			host.add_child(child)
			_own_branch(child, root)
	for actor in next.members:
		actor.set("encounter_member_index", next.indices[actor])
	host.set("encounter_id", next.id)
	_plugin.update_overlays()


func _open_enemy_model() -> void:
	if not _selected_enemy_placement():
		return
	var member := _selected_member()
	if member is EmberFieldEnemy:
		return
	var skin := _enemy_skin(member)
	var current := ResourceLoader.load(skin.scene_file_path) as PackedScene if skin != null else null
	_model_editor.edit(member, current)


func _enemy_skin(member: Node3D) -> Node3D:
	var visual := member.get_node_or_null("Visual")
	if visual == null:
		return null
	for child in visual.get_children():
		if child is Node3D and not child.scene_file_path.is_empty():
			return child
	return null


func _replace_enemy_model(member: Node3D, scene: PackedScene) -> void:
	var previous := _enemy_skin(member)
	if previous != null and previous.scene_file_path == scene.resource_path:
		return
	var visual := member.get_node_or_null("Visual") as Node3D
	if visual == null or not _props.is_ancestor_of(member):
		return
	var next := scene.instantiate() as Node3D
	if next == null:
		return
	if scene == EnemyModelEditor.PRESETS["Кабан"]:
		next.scale *= Placement.BOAR_PROFILE.model_scale
		next.rotation.y += Placement.BOAR_PROFILE.model_yaw
		next.position.y += Placement.BOAR_PROFILE.ground_offset
	var history := _plugin.get_undo_redo()
	history.create_action("Сменить модель врага", UndoRedo.MERGE_DISABLE, _scene)
	history.add_do_method(self, "_swap_enemy_model", visual, previous, next, _scene)
	history.add_undo_method(self, "_swap_enemy_model", visual, next, previous, _scene)
	history.add_do_reference(next)
	if previous != null:
		history.add_undo_reference(previous)
	history.commit_action()


func _swap_enemy_model(visual: Node3D, previous: Node3D, next: Node3D, owner: Node) -> void:
	if previous != null:
		visual.remove_child(previous)
	if next != null:
		visual.add_child(next)
		next.owner = owner
	_plugin.update_overlays()


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _route_drag:
			_reset_route_pointer(false)
			_plugin.update_overlays()
		elif _tool == "select":
			close()
		else:
			_set_tool("select")
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "route" and _selected() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_DELETE:
		_reset_route_pointer(false)
		_remove_selected_route_point()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "route" and _selected() and _route_drag and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		return _route_input(camera, event)
	if not (event is InputEventMouseMotion or event is InputEventMouseButton) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if _tool == "route" and _selected():
		return _route_input(camera, event)
	if _tool == "select":
		_plugin.update_overlays()
		if event is InputEventMouseButton and event.pressed:
			if event.ctrl_pressed or event.shift_pressed:
				return EditorPlugin.AFTER_GUI_INPUT_PASS
			var picked := _pick_actor(camera, event.position)
			if not picked.is_empty():
				_select_actor(picked.root, picked.member)
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and not event.pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_cursor = GroundPicker.terrain_intersection(_terrain, camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	_plugin.update_overlays()
	if event is InputEventMouseMotion:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not _cursor.is_finite():
		_status.text = "На этой точке нет поверхности Terrain3D."
	elif _tool == "place" and _card.is_empty():
		_status.text = "Сначала выберите карточку в библиотеке."
	elif _tool == "place" and not _card.is_empty():
		_place_at(_cursor)
	elif _tool == "zone" and _selected_enemy_placement():
		_place_zone_corner(_cursor)
	elif _tool == "roster":
		_place_roster_member(_cursor)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _actor_root(body: CharacterBody3D) -> Node3D:
	if body == null or not _props.is_ancestor_of(body):
		return null
	if body.get_script() == Placement.CIVILIAN_ACTIVITY:
		return body
	var parent := body.get_parent() as Node3D
	if (body is EmberFieldEnemy or body.get_script() == Placement.LEGACY_FIELD_ENEMY) \
			and parent != null and parent.get_script() == Placement.FIELD_ENCOUNTER:
		if parent.has_meta(Placement.PLACEMENT) or not body.patrol_points.is_empty():
			return parent
	return null


func _selected_enemy_placement() -> bool:
	return _selected() and not _selection is CharacterBody3D and _selection.has_meta(Placement.PLACEMENT)


func _pick_actor(camera: Camera3D, pixel: Vector2) -> Dictionary:
	var nearest := {}
	var distance := 26.0
	for node in _props.find_children("*", "CharacterBody3D", true, false):
		var member := node as CharacterBody3D
		var root := _actor_root(member)
		if root == null:
			continue
		var at := member.global_position + Vector3.UP * 0.65
		if camera.is_position_behind(at):
			continue
		var delta := camera.unproject_position(at).distance_to(pixel)
		if delta < distance:
			nearest = {"root": root, "member": member}
			distance = delta
	return nearest


func _placement_status() -> void:
	if _card.is_empty():
		_status.text = "Выберите карточку снизу."
	elif _card.has("roster") and _card.roster.size() > 1:
		var index := _pending_positions.size()
		_status.text = "Поставьте %d из %d · %s. Esc отменяет расстановку." % [
			index + 1, _card.roster.size(), _card.roster[index].display_name]
	else:
		_status.text = "%s · щёлкните по земле." % _card.name


func _place_at(point: Vector3) -> void:
	var origin := point
	var offsets: Array[Vector3] = []
	if _card.has("roster"):
		for other in _pending_positions:
			var separation := (other - point).slide(Vector3.UP).length()
			if separation < 0.85:
				_status.text = "Здесь уже стоит участник группы. Выберите другую точку."
				return
			if separation > 12.0:
				_status.text = "Выберите точку в пределах 12 м от остальных участников."
				return
		_pending_positions.append(point)
		if _pending_positions.size() < _card.roster.size():
			_placement_status()
			return
		origin = _pending_positions[0]
		for position in _pending_positions:
			offsets.append(position - origin)
	var root := Placement.create(_card, offsets)
	if root is CharacterBody3D:
		var home := Placement.marker(Vector3.ZERO)
		root.add_child(home)
		var route: Array[NodePath] = [NodePath(home.name)]
		root.set("route", route)
	var history := _plugin.get_undo_redo()
	history.create_action("Поставить персонажа", UndoRedo.MERGE_DISABLE, _scene)
	history.add_do_method(self, "_attach_actor", _props, root, _scene, origin)
	history.add_do_reference(root)
	history.add_undo_method(self, "_detach", _props, root)
	history.commit_action()
	_select_actor(root)
	_set_tool("select")


func _reset_route_pointer(clear_selection := true) -> void:
	_route_drag = false
	_route_start = Vector2.INF
	_route_preview = Vector3.INF
	_route_insert = -1
	if clear_selection:
		_route_point = -1


func _route_markers() -> Array[Marker3D]:
	var result: Array[Marker3D] = []
	var body := _selected_member()
	for path in _selected_route():
		result.append(body.get_node_or_null(path) as Marker3D)
	return result


func _route_input(camera: Camera3D, event: InputEvent) -> int:
	var markers := _route_markers()
	_cursor = GroundPicker.terrain_intersection(_terrain, camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	if _route_drag:
		if event is InputEventMouseMotion and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_reset_route_pointer(false)
		elif event is InputEventMouseButton and not event.pressed:
			if _cursor.is_finite() and _route_start.distance_to(event.position) >= 4.0:
				_move_route_point(_route_point, _cursor)
			elif not _cursor.is_finite() and _route_start.distance_to(event.position) >= 4.0:
				_status.text = "Точка осталась на месте. Здесь нет поверхности Terrain3D."
			_reset_route_pointer(false)
		else:
			_route_preview = _cursor if _route_start.distance_to(event.position) >= 4.0 else Vector3.INF
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseButton and not event.pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var hit := _hit_route(camera, event.position, markers)
	_route_insert = int(hit.get("insert", -1))
	_plugin.update_overlays()
	if event is InputEventMouseMotion:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var index := int(hit.get("point", -1))
	if index >= 0:
		_route_point = index
		_route_drag = true
		_route_start = event.position
		_status.text = "Точка %d выбрана. Перетащи её или нажми Delete." % (index + 1)
		_refresh_actions()
	elif _cursor.is_finite():
		_add_route_point(_cursor, _route_insert)
	else:
		_status.text = "На этой точке нет поверхности Terrain3D."
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _hit_route(camera: Camera3D, pixel: Vector2, markers: Array[Marker3D]) -> Dictionary:
	var points: Array[Vector2] = []
	var point_index := -1
	var distance := 8.0
	for index in markers.size():
		var marker := markers[index]
		var at := marker.global_position + Vector3.UP * 0.06 if marker != null else Vector3.INF
		var screen := camera.unproject_position(at) if at.is_finite() and not camera.is_position_behind(at) else Vector2.INF
		points.append(screen)
		var offset := pixel.distance_to(screen)
		if offset < distance:
			distance = offset
			point_index = index
	if point_index >= 0:
		return {"point": point_index}
	return {"insert": _hit_route_segment(pixel, points)}


func _hit_route_segment(pixel: Vector2, points: Array[Vector2]) -> int:
	var insertion := -1
	var distance := 9.0
	for index in range(1, points.size()):
		var from := points[index - 1]
		var to := points[index]
		if not from.is_finite() or not to.is_finite() or from.distance_squared_to(to) < 1.0:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(pixel, from, to)
		var offset := pixel.distance_to(closest)
		if offset < distance and closest != from and closest != to:
			distance = offset
			insertion = index
	return insertion


func _add_route_point(world_point: Vector3, insert_at := -1) -> void:
	var root := _selection
	var point := Placement.marker(root.to_local(world_point))
	var body := _selected_member()
	var property := _active_route_property()
	var path := NodePath("../" + str(point.name)) if body != root else NodePath(point.name)
	var previous: Array[NodePath] = body.get(property)
	for existing_path in previous:
		var existing := body.get_node_or_null(existing_path) as Marker3D
		if existing != null and existing.global_position.distance_to(world_point) < 0.15:
			point.free()
			_status.text = "В этом месте уже есть точка маршрута."
			return
	var route := previous.duplicate()
	var index := insert_at if insert_at >= 0 else route.size()
	route.insert(index, path)
	var history := _plugin.get_undo_redo()
	history.create_action("Добавить точку маршрута", UndoRedo.MERGE_DISABLE, _scene)
	_record_actor_instance_edit(history, body)
	history.add_do_method(self, "_attach_marker", root, point, _scene)
	history.add_do_property(body, property, route)
	history.add_do_reference(point)
	history.add_undo_property(body, property, previous)
	history.add_undo_method(self, "_detach", root, point)
	history.add_do_method(self, "_refresh_actions")
	history.add_undo_method(self, "_refresh_actions")
	history.commit_action()
	_route_point = index
	_status.text = "Точка %d из %d добавлена." % [index + 1, route.size()]
	_refresh_actions()


func _move_route_point(index: int, world: Vector3) -> void:
	var markers := _route_markers()
	if index < 0 or index >= markers.size() or markers[index] == null:
		return
	for other in markers.size():
		if other != index and markers[other] != null and markers[other].global_position.distance_to(world) < 0.15:
			_status.text = "В этом месте уже есть точка маршрута."
			return
	var point := markers[index]
	if point.global_position.distance_to(world) < 0.015:
		return
	var root := _selection
	var member := _selected_member()
	var property := _active_route_property()
	var history := _plugin.get_undo_redo()
	history.create_action("Передвинуть точку маршрута", UndoRedo.MERGE_DISABLE, _scene)
	if _can_move_route_marker(point, member, index):
		history.add_do_property(point, "position", (point.get_parent() as Node3D).to_local(world))
		history.add_undo_property(point, "position", point.position)
	else:
		_record_actor_instance_edit(history, member)
		var replacement := Placement.marker(root.to_local(world))
		replacement.basis = root.global_basis.inverse() * point.global_basis
		var previous := _selected_route()
		var updated := previous.duplicate()
		updated[index] = NodePath(replacement.name) if member == root else NodePath("../" + str(replacement.name))
		history.add_do_method(self, "_attach_marker", root, replacement, _scene)
		history.add_do_property(member, property, updated)
		history.add_do_reference(replacement)
		history.add_undo_property(member, property, previous)
		history.add_undo_method(self, "_detach", root, replacement)
	history.add_do_method(self, "_refresh_actions")
	history.add_undo_method(self, "_refresh_actions")
	history.commit_action()
	_status.text = "Точка %d перемещена." % (index + 1)


func _record_actor_instance_edit(history: EditorUndoRedoManager, body: CharacterBody3D) -> void:
	# The current map stores property overrides on nested instances.
	var owner := body.owner
	while owner != null and owner != _scene:
		if not _scene.is_editable_instance(owner):
			history.add_do_method(_scene, "set_editable_instance", owner, true)
			history.add_undo_method(_scene, "set_editable_instance", owner, false)
		owner = owner.owner


func _can_move_route_marker(marker: Marker3D, member: CharacterBody3D, index: int) -> bool:
	if marker.get_parent() != _selection or marker.owner != _scene or not marker.get_meta(Placement.ROUTE_POINT, false):
		return false
	var route_key := Placement.route_property(_selection)
	for body in Placement.members(_selection):
		for key in [route_key, &"next_route"]:
			if not (key in body):
				continue
			var paths: Array[NodePath] = body.get(key)
			for slot in paths.size():
				if body == member and key == _active_route_property() and slot == index:
					continue
				if body.get_node_or_null(paths[slot]) == marker:
					return false
	return true


func _remove_selected_route_point() -> void:
	if not _selected() or _route_point < 0:
		return
	var root := _selection
	var body := _selected_member()
	var property := _active_route_property()
	var previous := _selected_route()
	if previous.size() <= 1 or _route_point >= previous.size():
		return
	var route := previous.duplicate()
	var point := body.get_node_or_null(route.pop_at(_route_point)) as Marker3D
	var history := _plugin.get_undo_redo()
	history.create_action("Убрать точку маршрута", UndoRedo.MERGE_DISABLE, _scene)
	_record_actor_instance_edit(history, body)
	history.add_do_property(body, property, route)
	history.add_undo_property(body, property, previous)
	# A point in an authored route can refer to a marker shared with other actors.
	if point != null and point.get_meta(Placement.ROUTE_POINT, false) and _can_move_route_marker(point, body, _route_point):
		history.add_do_method(self, "_detach", root, point)
		history.add_undo_method(self, "_attach_marker", root, point, _scene)
		history.add_undo_reference(point)
	history.add_do_method(self, "_refresh_actions")
	history.add_undo_method(self, "_refresh_actions")
	history.commit_action()
	_route_point = mini(_route_point, route.size() - 1)
	_refresh_actions()
	_status.text = "Точек маршрута: %d." % route.size()


func _place_zone_corner(point: Vector3) -> void:
	if not _zone_first.is_finite():
		_zone_first = point
		_status.text = "Щёлкните по противоположному углу зоны."
		return
	var first := _selection.to_local(_zone_first)
	var second := _selection.to_local(point)
	var span := (first - second).abs()
	if span.x < 0.5 or span.z < 0.5:
		_status.text = "Зона должна быть шириной и длиной хотя бы полметра."
		return
	var center := (first + second) * 0.5
	var low := minf(first.y, second.y)
	var high := maxf(first.y, second.y)
	for x in [first.x, second.x, center.x]:
		for z in [first.z, second.z, center.z]:
			var at := _selection.to_global(Vector3(x, center.y, z))
			var height: float = _terrain.data.get_surface_height(at)
			if is_finite(height):
				var local_y := _selection.to_local(Vector3(at.x, height, at.z)).y
				low = minf(low, local_y)
				high = maxf(high, local_y)
	center.y = (low + high + 1.0) * 0.5
	var zone := Placement.spawn_zone(center, Vector3(span.x, high - low + 3.0, span.z))
	_change_zone(zone)
	_zone_first = Vector3.INF
	_status.text = "Зона готова. При входе в неё появится отряд."


func _remove_zone() -> void:
	_change_zone(null)
	_zone_first = Vector3.INF
	_status.text = "Зона снята. Отряд появится при загрузке карты."


func _change_zone(next: Area3D) -> void:
	var root := _selection
	var previous := root.get_node_or_null("SpawnZone") as Area3D
	if previous == null and next == null:
		return
	var history := _plugin.get_undo_redo()
	history.create_action("Изменить зону появления", UndoRedo.MERGE_DISABLE, _scene)
	history.add_do_method(self, "_swap_zone", root, previous, next, _scene)
	history.add_undo_method(self, "_swap_zone", root, next, previous, _scene)
	if next != null:
		history.add_do_reference(next)
	if previous != null:
		history.add_undo_reference(previous)
	history.commit_action()


func _swap_zone(root: Node3D, previous: Area3D, next: Area3D, owner: Node) -> void:
	if previous != null:
		root.remove_child(previous)
	if next != null:
		root.add_child(next)
		_own_branch(next, owner)
	if active():
		_refresh_actions()
		if root == _selection and _tool == "zone":
			_status.text = ("Зона готова. При входе в неё появится отряд."
				if next != null else "Укажите два противоположных угла зоны на земле.")
	_plugin.update_overlays()


func _attach_actor(parent: Node3D, root: Node3D, owner: Node, point: Vector3) -> void:
	parent.add_child(root)
	root.global_position = point
	_own_branch(root, owner)
	_plugin.update_overlays()


func _own_branch(node: Node, owner: Node) -> void:
	node.owner = owner
	if not node.scene_file_path.is_empty():
		return
	for child in node.get_children():
		_own_branch(child, owner)


func _attach_marker(parent: Node3D, marker: Marker3D, owner: Node) -> void:
	parent.add_child(marker)
	marker.owner = owner
	_plugin.update_overlays()


func _detach(parent: Node, node: Node) -> void:
	if node.get_parent() == parent:
		parent.remove_child(node)
	if node == _selection:
		_selection = null
		_member = null
		if active():
			_set_tool("select")
	_plugin.update_overlays()


func draw(overlay: Control) -> void:
	if not is_instance_valid(_camera) or _camera.get_viewport() != EditorInterface.get_editor_viewport_3d(0):
		_camera = EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	if not is_instance_valid(_camera):
		return
	for index in _pending_positions.size():
		var at := _pending_positions[index] + Vector3.UP * 0.12
		if not _camera.is_position_behind(at):
			var marker := _camera.unproject_position(at)
			overlay.draw_circle(marker, 6, ROUTE_COLOR, true, -1.0, true)
	if _roster_placement != null:
		for row in _roster_placement.rows:
			if row.has("position") and not _camera.is_position_behind(row.position):
				overlay.draw_circle(_camera.unproject_position(row.position), 6, ROUTE_COLOR, true, -1.0, true)
	if _selected_enemy_placement():
		var zone := _selection.get_node_or_null("SpawnZone") as Area3D
		if zone != null:
			var shape_node := zone.get_node_or_null("Shape") as CollisionShape3D
			var shape := shape_node.shape as BoxShape3D if shape_node != null else null
			if shape != null:
				var half := shape.size * 0.5
				_draw_zone(overlay, shape_node.to_global(-half), shape_node.to_global(half))
	if _zone_first.is_finite() and _cursor.is_finite():
		_draw_zone(overlay, _zone_first, _cursor)
	var points: Array[Vector2] = []
	if _selected():
		var markers := _route_markers()
		for index in markers.size():
			var point := markers[index]
			var at := point.global_position if point != null else Vector3.INF
			if _route_drag and index == _route_point and _route_preview.is_finite():
				at = _route_preview
			at += Vector3.UP * 0.06
			var pixel := _camera.unproject_position(at) if at.is_finite() and not _camera.is_position_behind(at) else Vector2.INF
			points.append(pixel)
			if pixel.is_finite() and index > 0 and points[index - 1].is_finite():
				var color := ZONE_COLOR if index == _route_insert else ROUTE_COLOR
				overlay.draw_line(points[index - 1], pixel, color, 3.0 if index == _route_insert else 2.0, true)
		for index in points.size():
			var pixel := points[index]
			if not pixel.is_finite():
				continue
			var selected := _tool == "route" and index == _route_point
			overlay.draw_circle(pixel, 7.0 if selected else 4.5, ZONE_COLOR if selected else ROUTE_COLOR, true, -1.0, true)
			if _tool == "route":
				overlay.draw_string(overlay.get_theme_default_font(), pixel + Vector2(9, -7), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	if _cursor.is_finite() and not _camera.is_position_behind(_cursor):
		var cursor := _camera.unproject_position(_cursor)
		overlay.draw_arc(cursor, 12, 0, TAU, 24, ROUTE_COLOR, 2, true)
		if _tool == "route" and not _route_drag and _route_insert < 0 and not points.is_empty() and points[-1].is_finite():
			overlay.draw_dashed_line(points[-1], cursor, ROUTE_COLOR, 1.5)


func _draw_zone(overlay: Control, first: Vector3, second: Vector3) -> void:
	var outline := PackedVector2Array()
	for corner in [first, Vector3(second.x, first.y, first.z), second,
			Vector3(first.x, first.y, second.z), first]:
		var height: float = _terrain.data.get_surface_height(corner)
		if is_finite(height):
			corner.y = height + 0.07
		if _camera.is_position_behind(corner):
			return
		outline.append(_camera.unproject_position(corner))
	overlay.draw_colored_polygon(outline.slice(0, 4), Color(ZONE_COLOR, 0.18))
	overlay.draw_polyline(outline, ZONE_COLOR, 2.0, true)
