@tool
extends Node

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const Grade = preload("res://addons/ember_import/ember_native_grade_links.gd")
const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const ROAD_TOOLS := ["road", "curve", "parallel", "road_points", "branch", "ring"]
const PATH_TOOLS := ["road", "curve", "parallel", "branch", "bridge", "ring"]
const TERRACE_TOOLS := ["retaining_wall", "stairs"]
const ROAD_CARDS := ["Брусчатка", "Каменные плиты", "Две полосы · брусчатка", "Две полосы · плиты"]
const ROAD_SWATCHES := [Color("a89a83"), Color("8b9696"), Color("a89a83"), Color("8b9696")]
const TOOLS := {
	"select": ["Выбор", "ToolSelect"],
	"road": ["Прямая", "Path3D"],
	"curve": ["По точкам", "Curve3D"],
	"ring": ["Кольцо", "Curve3D"],
	"parallel": ["Параллельные", "Path3D"],
	"road_points": ["Точки дороги", "ToolMove"],
	"branch": ["Примыкание", "Curve3D"],
	"bridge": ["Мост", "CSGBox3D"],
	"river": ["Река", "Path3D"],
	"retaining_wall": ["Подпорная стена", "CSGBox3D"],
	"wall_road": ["Улица вдоль стены", "Path3D"],
	"stairs": ["Лестница", "Curve3D"],
	"lot": ["Участок", "GridMap"],
	"lot_fence": ["Ограда", "MeshInstance3D"],
	"quarter": ["Квартал", "GridMap"],
	"house": ["Поставить дом", "CSGBox3D"],
	"wall": ["Стены", "StandardMaterial3D"],
	"window": ["Окна", "Window"],
	"door": ["Двери", "MeshInstance3D"],
	"roof": ["Крыша", "CSGPolygon3D"],
	"decor": ["На стену", "OmniLight3D"],
	"approach": ["Подход", "Curve3D"],
	"room": ["Комнаты", "CSGBox3D"],
	"floor": ["Пол", "GridMap"],
	"ceiling": ["Потолок", "PlaneMesh"],
	"furnish": ["На пол", "MeshInstance3D"],
	"pendant": ["На потолок", "OmniLight3D"],
}
const CARDS := {
	"road": ROAD_CARDS,
	"curve": ROAD_CARDS,
	"ring": ROAD_CARDS,
	"parallel": ROAD_CARDS,
	"road_points": ROAD_CARDS,
	"branch": ROAD_CARDS,
	"bridge": ["Деревянный", "Каменный", "Разрушенный"],
	"retaining_wall": ["Кладка · 0,8 м", "Кладка · 1,4 м"],
	"wall_road": ROAD_CARDS,
	"stairs": ["Прямая · 1,6 м", "Прямая · 2,4 м", "С поворотом · 1,6 м", "С поворотом · 2,4 м"],
	"lot": ["Узкий · 6 × 7 м", "Широкий · 9 × 8 м", "Свои размеры"],
	"lot_fence": ["Деревянный забор с калиткой", "Убрать ограду"],
	"quarter": ["Узкие · 6 × 7 м", "Широкие · 9 × 8 м", "Свои размеры"],
	"house": ["Узкий · 1 этаж", "Широкий · 2 этажа", "Свои размеры"],
	"wall": ["Светлая штукатурка", "Тёплая терракота", "Серо-зелёная"],
	"window": ["Прямые · переплёт", "Арочные · переплёт"],
	"door": ["Тёплое дерево", "Сине-зелёная"],
	"roof": ["Двускатная · глина", "Вальмовая · сланец"],
	"decor": ["Настенный фонарь"],
	"floor": ["Доски", "Камень"],
	"ceiling": ["Светлая штукатурка", "Серо-бежевая"],
	"furnish": ["Скамья", "Сундук"],
	"pendant": ["Тёплый фонарь", "Широкий плафон"],
}
const INSTRUCTIONS := {
	"select": "Щёлкните по дому, участку или улице.",
	"road": "Щёлкните по земле дважды, чтобы проложить улицу.",
	"curve": "Поставьте точки улицы · Enter строит. Щелчок по концу готовой улицы продолжает её.",
	"ring": "Укажите центр площади и край кольца. Свободный конец улицы можно выбрать как точку стыка.",
	"parallel": "Поставьте точки по середине коридора · Enter строит обе улицы · Esc отменяет.",
	"road_points": "Щёлкните по дороге и выберите кружок угла. Потяните точку, чтобы передвинуть её.",
	"branch": "Щёлкните по главной улице, затем расставьте точки ответвления · Enter строит.",
	"bridge": "Поставьте два сухих въезда. Щелчок по концу улицы привязывает к нему мост.",
	"river": "Ставьте точки от истока к устью. Щёлкните по воде для примыкания. Enter строит, Shift + щелчок редактирует.",
	"retaining_wall": "Поставьте две точки вдоль уступа. Shift + щелчок по готовой стене выбирает её для обновления.",
	"wall_road": "Выберите покрытие и щёлкните по верху подпорной стены. Край улицы встанет с высокой стороны.",
	"stairs": "Поставьте два конца, а для поворота ещё и площадку между ними. Shift + щелчок выбирает лестницу для правки.",
	"lot": "Выберите размер и щёлкните с нужной стороны улицы.",
	"lot_fence": "Выберите вариант и щёлкните по участку. Проход будет со стороны улицы.",
	"quarter": "Щёлкните по дороге, чтобы увидеть участки по обе стороны.",
	"house": "Выберите дом и щёлкните внутри участка.",
	"wall": "Выберите сторону стены в 3D, затем карточку отделки.",
	"window": "Щёлкните по конкретному окну, затем выберите вариант.",
	"door": "Щёлкните по участку и выберите цвет двери.",
	"roof": "Щёлкните по участку и выберите крышу.",
	"decor": "Наведите на стену и щёлкните, чтобы повесить фонарь.",
	"approach": "Щёлкните по участку дома, чтобы построить дорожку и ступени от улицы.",
	"room": "Поставьте два угла комнаты. У соседних комнат появится проход в общей стене.",
	"floor": "Выберите комнату в 3D и покрытие снизу.",
	"ceiling": "Выберите комнату в 3D и отделку потолка снизу.",
	"furnish": "Выберите предмет снизу и щёлкните по свободному месту на полу.",
	"pendant": "Выберите светильник снизу и щёлкните по комнате под точкой подвеса.",
}
const FACADE_TOOLS := ["wall", "window", "decor"]
const OUTLINE := Color("e0bd7d")
const SELECTED := Color("88d9af")

var _plugin: EditorPlugin
var _scene: Node
var _grade_scene: Node
var _grade_map: EmberMapLoader
var _grade_data: Terrain3DData
var _grade_area := Rect2()
var _grade_pending := false
var _grade_error := ""
var _site: Site
var _room_props: Node3D
var _room_first := Vector2.INF
var _room_pointer := Vector2.INF
var _room_index := -1
var _toolbar: Button
var _left: PanelContainer
var _tools: VBoxContainer
var _bottom: PanelContainer
var _bottom_button: Button
var _cards: HBoxContainer
var _quarter_actions: HFlowContainer
var _status: Label
var _caption: Label
var _camera: Camera3D
var _active := false
var _facade_selection: Dictionary = {}
var _facade_hover: Dictionary = {}
var _mode := 0
var _tool := "select"
var _selected := ""
var _choices := {}
var _custom_lot := Vector2i(8, 8)
var _custom_house := {"width_m": 4.5, "depth_m": 4.0, "floors": 1}
var _library_parts := {}
var _path_points := PackedVector2Array()
var _terrace_selected: Node3D
var _terrace_preview: Dictionary = {}
var _stair_drag := -1
var _stair_offset := Vector2.ZERO
var _stair_points := PackedVector2Array()
var _river_settings := {"width_m": 3.0, "depth_m": 0.85, "source_m": 0.0, "end_m": 0.0}
var _river_targets: Array[Dictionary] = []
var _river_link := {}
var _river_id := ""
var _river_point := -1
var _river_preview := {}
var _river_cursor_join := {}
var _path_radii := PackedFloat32Array()
var _snap_right_angle := false
var _road_geometry: HFlowContainer
var _corner_index := -1
var _corner_preview := NAN
var _corner_label: Label
var _corner_mode: OptionButton
var _corner_radius: SpinBox
var _corner_apply: Button
var _path_join := {}
var _path_existing := ""
var _path_reversed := false
var _separate_segment := false
var _separate_button: Button
var _join_info: Label
var _crossing_button: Button
var _parallel_controls: HBoxContainer
var _parallel_gap: SpinBox
var _parallel_apply: Button
var _parallel_note: Label
var _parallel_layout := {}
var _grade_label: Label
var _grade_road := {}
var _grade := {}
var _road_drag := {}
var _road_point_hover := -1
var _pointer := Vector2.INF
var _lot_preview: Dictionary = {}
var _quarter_lots: Array[Dictionary] = []
var _quarter_excluded := {}
var _quarter_source: Resource
var _quarter_network := false


func attach(plugin: EditorPlugin, toolbar: Button) -> void:
	_plugin = plugin
	set_process(false)
	_toolbar = toolbar
	_toolbar.pressed.connect(_toggle)
	var theme := WorkshopTheme.build(EditorInterface.get_editor_theme())
	_left = PanelContainer.new()
	_left.name = "EmberConstructionTools"
	_left.theme = theme
	var left_column := VBoxContainer.new()
	_left.add_child(left_column)
	for title in ["Улица", "Дом"]:
		var mode := _button(title, "WorkshopSegmentButton")
		mode.pressed.connect(_set_mode.bind(left_column.get_child_count()))
		left_column.add_child(mode)
	_tools = VBoxContainer.new()
	left_column.add_child(_tools)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_left.hide()
	_bottom = PanelContainer.new()
	_bottom.name = "EmberConstructionCards"
	_bottom.theme = theme
	var column := VBoxContainer.new()
	_bottom.add_child(column)
	_caption = Label.new()
	column.add_child(_caption)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(scroll)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	scroll.add_child(_cards)
	_install_road_geometry()
	column.add_child(_road_geometry)
	_quarter_actions = HFlowContainer.new()
	_quarter_actions.add_theme_constant_override("h_separation", 8)
	column.add_child(_quarter_actions)
	_quarter_actions.hide()
	_install_quarter_controls()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_bottom_button = _plugin.add_control_to_bottom_panel(_bottom, "Детали застройки")
	_bottom_button.hide()
	context_changed.call_deferred(EditorInterface.get_edited_scene_root())


func release() -> void:
	close()
	_watch_grade_scene(null)
	_plugin.remove_control_from_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_plugin.remove_control_from_bottom_panel(_bottom)
	_left.queue_free()
	_bottom.queue_free()


func _button(title: String, kind: String, icon_name := "") -> Button:
	var button := Button.new()
	button.text = title
	button.theme_type_variation = kind
	if not icon_name.is_empty():
		var theme := EditorInterface.get_editor_theme()
		if theme.has_icon(icon_name, &"EditorIcons"): button.icon = theme.get_icon(icon_name, &"EditorIcons")
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func context_changed(scene: Node) -> void:
	if scene != _scene: close()
	_watch_grade_scene.call_deferred(scene)


func _watch_grade_scene(scene: Node) -> void:
	if scene != null and not is_instance_valid(scene): return
	var map := scene as EmberMapLoader
	if map == null and scene != null: map = scene.get_node_or_null("Map") as EmberMapLoader
	var terrain := map.authored_terrain3d as Terrain3D if is_instance_valid(map) and map.has_node("Props") else null
	var data := terrain.data if is_instance_valid(terrain) else null
	if _grade_scene == scene and _grade_data == data: return
	if is_instance_valid(_grade_data) and _grade_data.maps_edited.is_connected(_terrain_connections_dirty):
		_grade_data.maps_edited.disconnect(_terrain_connections_dirty)
	_grade_scene = scene
	_grade_map = map
	_grade_data = data
	_grade_pending = false
	_grade_error = ""
	set_process(false)
	if is_instance_valid(_grade_data):
		_grade_data.maps_edited.connect(_terrain_connections_dirty)


func _terrain_connections_dirty(bounds: AABB) -> void:
	var area := Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z)).grow(0.25)
	_grade_area = _grade_area.merge(area) if _grade_pending else area
	_grade_pending = true
	set_process(true)


func _process(_delta: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		flush_terrain_connections()


func flush_terrain_connections() -> void:
	set_process(false)
	if not _grade_pending or not is_instance_valid(_grade_scene) or not is_instance_valid(_grade_map) or not _grade_map.is_inside_tree():
		return
	_grade_pending = false
	var result := Grade.stage_terrain_edit(Site.new(_grade_map), _grade_area)
	if result.has("error"):
		var message := "Стык с рельефом — %s Ctrl + Z возвращает предыдущую высоту." % result.error
		if message != _grade_error: push_warning(message)
		_grade_error = message
		if _active: _message(message)
		return
	_grade_error = ""
	if result.items.is_empty(): return
	Grade.apply_terrain_edit(_grade_scene, result.items)
	if _active: _plugin.update_overlays()


func _toggle() -> void:
	if _active:
		close()
		return
	var scene := EditorInterface.get_edited_scene_root()
	var map := scene as EmberMapLoader
	if map == null and scene != null: map = scene.get_node_or_null("Map") as EmberMapLoader
	var interior := Rooms.find_map(scene)
	if interior == null and (not is_instance_valid(map) or not is_instance_valid(map.authored_terrain3d) or not map.has_node("Props")):
		return
	_watch_grade_scene(scene)
	_plugin._stop_scene_object_brush()
	EditorInterface.get_selection().clear()
	EditorInterface.set_main_screen_editor("3D")
	_scene = scene
	_room_props = interior.get_node("Props") as Node3D if interior != null else null
	_site = Site.new(map) if interior == null else null
	_library_parts = Facade.library_parts() if interior == null else {}
	_tools.get_parent().get_child(0).visible = interior == null
	_choices.erase("decor")
	_active = true
	_toolbar.set_pressed_no_signal(true)
	_left.show()
	_bottom_button.show()
	_plugin.make_bottom_panel_item_visible(_bottom)
	_set_mode(1 if interior != null else 0)


func close() -> void:
	if not _active: return
	_active = false
	_left.hide()
	if _bottom.is_visible_in_tree(): _plugin.hide_bottom_panel()
	_bottom_button.hide()
	_toolbar.set_pressed_no_signal(false)
	_scene = null
	_site = null
	_room_props = null
	_camera = null
	_selected = ""
	_reset_pointer()
	_plugin.update_overlays()


func _set_mode(value: int) -> void:
	_mode = value
	for index in 2:
		var mode := _tools.get_parent().get_child(index) as Button
		mode.toggle_mode = true
		mode.set_pressed_no_signal(index == _mode)
	_set_tool("room" if _room_props != null else ("select" if _mode == 0 else "house"))


func _set_tool(value: String) -> void:
	_tool = value
	_reset_pointer()
	for child in _tools.get_children():
		_tools.remove_child(child)
		child.queue_free()
	var names := ["select", "road", "curve", "ring", "parallel", "road_points", "branch", "bridge", "lot", "quarter", "retaining_wall", "wall_road", "stairs", "river", "lot_fence"] if _mode == 0 else ["select", "house", "wall", "window", "door", "roof", "decor", "approach"]
	if _room_props != null: names = ["room", "floor", "ceiling", "furnish", "pendant"]
	for name in names:
		var entry: Array = TOOLS[name]
		var button := _button(entry[0], "WorkshopToolButton", entry[1])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.set_pressed_no_signal(name == _tool)
		button.tooltip_text = INSTRUCTIONS[name]
		button.pressed.connect(_set_tool.bind(name))
		_tools.add_child(button)
	_refresh_cards()
	_message(INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _reset_pointer() -> void:
	_facade_selection.clear()
	_facade_hover.clear()
	_path_points.clear()
	_terrace_selected = null
	_terrace_preview.clear()
	_stair_drag = -1
	_stair_points.clear()
	_river_link = {}
	_river_id = ""
	_river_point = -1
	_river_preview = {}
	_river_cursor_join = {}
	_river_targets.clear()
	if _tool == "river" and _site != null:
		_river_targets = Watercourse.targets(_site, "")
	_path_radii.clear()
	_corner_index = -1
	_corner_preview = NAN
	_path_join = {}
	_path_existing = ""
	_path_reversed = false
	_grade_road.clear()
	_grade.clear()
	_parallel_layout.clear()
	_road_drag.clear()
	_road_point_hover = -1
	_room_first = Vector2.INF
	_room_pointer = Vector2.INF
	_room_index = -1
	_pointer = Vector2.INF
	_lot_preview = {}
	_clear_quarter()


func _refresh_cards() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var plan := _site.read_plan() if _site != null else null
	var index: int = plan.index_of(_selected) if plan != null else -1
	var selected_name: String = plan.regions[index].name if index >= 0 else ""
	var room := {}
	if _room_props != null and _room_index >= 0:
		var rooms := Rooms.read(_room_props)
		if _room_index < rooms.size():
			room = rooms[_room_index]
			selected_name = "Комната %d" % (_room_index + 1)
	var name: String = TOOLS[_tool][0]
	_caption.text = name if selected_name.is_empty() else "%s  /  %s" % [name, selected_name]
	var values: Array = CARDS.get(_tool, []).duplicate()
	var parts: Array = _library_parts.get(_tool, [])
	for entry: Dictionary in parts:
		values.append(str(entry.title).capitalize())
	var selected_house := _site.find_piece(Site.HOUSE, _selected) if _site != null and not _selected.is_empty() else null
	var styles: Dictionary = selected_house.get_meta(Site.STYLES, {}) if selected_house != null else {}
	var selected_variant := int(room.get(_tool, styles.get(_tool, _choices.get(_tool, 0))))
	if _tool in ["decor", "house"]:
		selected_variant = int(_choices.get(_tool, 0))
	var wall := _facade_selection.get("wall") as Node3D
	if is_instance_valid(wall) and wall.is_inside_tree():
		var side: float = _facade_selection.side
		var floor := int(wall.get_meta(Facade.Plot.LEVEL_META, 0)) + 1
		_caption.text = "%s  /  %s · этаж %d · %s" % [name, selected_name, floor, "снаружи" if side > 0.0 else "изнутри"]
		if _tool == "window":
			selected_variant = int(wall.get_meta(Facade.Plot.OPENING_META, {}).get("top_shape", 0))
			var insert := wall.get_node_or_null("Wall/FacadeWindow")
			if insert != null:
				selected_variant = -1
				for part_index in parts.size():
					if parts[part_index].previewPath == insert.scene_file_path:
						selected_variant = CARDS.window.size() + part_index
						break
		elif _tool == "wall":
			var layer := wall.get_node_or_null(NodePath(Facade.finish_name(side))) as MeshInstance3D
			if layer != null and layer.material_override is StandardMaterial3D:
				selected_variant = Facade.FINISH_COLORS.find(layer.material_override.albedo_color)
	if _tool in ["road", "road_points"] and index >= 0 and plan.regions[index].kind == "road":
		selected_variant = _site.road_style(plan.regions[index])
	for variant in values.size():
		var icon: String = TOOLS[_tool][1]
		var card := _button(values[variant], "WorkshopCardButton", icon)
		card.custom_minimum_size = Vector2(140, 54)
		card.toggle_mode = true
		card.set_pressed_no_signal(variant == selected_variant)
		var swatches: Array = {"wall": Facade.FINISH_COLORS, "roof": Site.ROOF_COLORS, "door": Site.DOOR_COLORS,
			"floor": Rooms.FLOOR_COLORS, "ceiling": Rooms.CEILING_COLORS}.get(_tool, [])
		if _tool in ROAD_TOOLS or _tool == "wall_road": swatches = ROAD_SWATCHES
		if not swatches.is_empty():
			var mark := GradientTexture2D.new()
			var gradient := Gradient.new()
			gradient.colors = PackedColorArray([swatches[variant].lightened(0.13), swatches[variant].darkened(0.16)])
			mark.gradient = gradient
			mark.width = 28
			mark.height = 26
			card.icon = mark
			for state in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
				card.add_theme_color_override("icon_%s_color" % state, Color.WHITE)
		var entry := _library_part(variant)
		if not entry.is_empty():
			var size: Vector3 = entry.bounds.size
			card.tooltip_text = "Из «Ассетов» · %.2f × %.2f м" % [size.x, size.y]
			if _tool == "window" and is_instance_valid(wall) and not Facade.window_fits(wall, entry.bounds):
				card.disabled = true
				card.tooltip_text += "\nРазмер не подходит выбранному проёму."
		if _tool == "road_points": card.disabled = index < 0 or plan.regions[index].kind != "road"
		card.pressed.connect(_choose.bind(variant))
		_cards.add_child(card)
	if _tool == "river": _river_cards()
	if _tool in ["lot", "quarter", "house"] and selected_variant == 2:
		_size_cards()
	if _tool == "stairs": _selected_turn_stair()
	if _tool in TERRACE_TOOLS and is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree():
		var update := _button("Обновить по рельефу", "WorkshopCardButton", "Reload")
		update.pressed.connect(_rebuild_terrace)
		_cards.add_child(update)
	_quarter_actions.visible = _tool == "quarter"
	if _tool == "quarter": _refresh_quarter_controls()
	_refresh_road_geometry()


func _install_road_geometry() -> void:
	_road_geometry = HFlowContainer.new()
	_road_geometry.add_theme_constant_override("h_separation", 8)
	var snap := _button("Привязка 90°", "WorkshopSegmentButton")
	snap.name = "Snap90"
	snap.toggle_mode = true
	snap.toggled.connect(func(value: bool):
		_snap_right_angle = value
		_refresh_road_grade()
		_plugin.update_overlays())
	_road_geometry.add_child(snap)
	_separate_button = _button("Отдельный отрезок", "WorkshopSegmentButton")
	_separate_button.name = "SeparateRoadSegment"
	_separate_button.toggle_mode = true
	_separate_button.tooltip_text = "Начните с конца улицы и выберите профиль нового отрезка."
	_separate_button.toggled.connect(func(value: bool):
		_separate_segment = value
		_refresh_join_info()
		_plugin.update_overlays())
	_road_geometry.add_child(_separate_button)
	_crossing_button = _button("Перекрёсток", "WorkshopSegmentButton")
	_crossing_button.name = "Crossroads"
	_crossing_button.toggle_mode = true
	_crossing_button.tooltip_text = "Добавьте ветку напротив существующего Т-стыка."
	_crossing_button.toggled.connect(func(_value: bool):
		_refresh_join_info()
		_message("Наведите на существующий Т-стык." if _crossing_button.button_pressed else INSTRUCTIONS.branch)
		_plugin.update_overlays())
	_road_geometry.add_child(_crossing_button)
	_parallel_controls = HBoxContainer.new()
	_parallel_controls.add_theme_constant_override("separation", 8)
	var gap_label := Label.new()
	gap_label.text = "Между краями"
	_parallel_controls.add_child(gap_label)
	_parallel_gap = SpinBox.new()
	_parallel_gap.name = "BankGap"
	_parallel_gap.min_value = Site.Math.MIN_BANK_GAP
	_parallel_gap.max_value = Site.Math.MAX_BANK_GAP
	_parallel_gap.step = 0.5
	_parallel_gap.value = 8.0
	_parallel_gap.suffix = "м"
	_parallel_gap.tooltip_text = "Ширина свободного коридора между краями двух дорог."
	_parallel_gap.value_changed.connect(func(_value: float):
		_refresh_road_grade()
		_plugin.update_overlays())
	_parallel_controls.add_child(_parallel_gap)
	_parallel_apply = _button("Построить обе", "WorkshopSegmentButton")
	_parallel_apply.name = "BuildBankPair"
	_parallel_apply.disabled = true
	_parallel_apply.pressed.connect(_build_parallel)
	_parallel_controls.add_child(_parallel_apply)
	_road_geometry.add_child(_parallel_controls)
	_parallel_note = Label.new()
	_parallel_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parallel_note.custom_minimum_size.x = 270
	_parallel_note.modulate = Color("ffb27a")
	_road_geometry.add_child(_parallel_note)
	_join_info = Label.new()
	_join_info.name = "RoadJoinInfo"
	_road_geometry.add_child(_join_info)
	_corner_label = Label.new()
	_road_geometry.add_child(_corner_label)
	_corner_mode = OptionButton.new()
	_corner_mode.name = "CornerMode"
	for title in ["Свободный", "Чёткий", "Скруглённый"]: _corner_mode.add_item(title)
	_corner_mode.item_selected.connect(_preview_corner_mode)
	_road_geometry.add_child(_corner_mode)
	_corner_radius = SpinBox.new()
	_corner_radius.name = "CornerRadius"
	_corner_radius.suffix = "м"
	_corner_radius.step = 0.05
	_corner_radius.value_changed.connect(func(value: float):
		_corner_preview = value
		_update_corner_button())
	_road_geometry.add_child(_corner_radius)
	_corner_apply = _button("Применить угол", "WorkshopSegmentButton")
	_corner_apply.name = "ApplyCorner"
	_corner_apply.pressed.connect(_apply_corner)
	_road_geometry.add_child(_corner_apply)
	_grade_label = Label.new()
	_grade_label.name = "RoadGrade"
	_road_geometry.add_child(_grade_label)
	_road_geometry.hide()


func _selected_road() -> Dictionary:
	if _site == null: return {}
	var plan: Resource = Site.Plan.read(_site.map)
	var index: int = plan.index_of(_selected) if plan != null else -1
	return plan.regions[index] if index >= 0 and plan.regions[index].kind == "road" else {}


func _refresh_road_geometry() -> void:
	var drawing := _tool in ["curve", "branch", "parallel"]
	_parallel_controls.visible = _tool == "parallel"
	var road := _selected_road() if _tool == "road_points" else {}
	var editable: bool = not road.is_empty() and not road.get("closed_loop", false) and _corner_index > 0 and _corner_index < road.points_m.size() - 1
	_road_geometry.visible = drawing or editable or _tool == "ring"
	_road_geometry.get_node("Snap90").visible = drawing
	_road_geometry.get_node("Snap90").set_pressed_no_signal(_snap_right_angle)
	_separate_button.visible = _tool == "curve"
	_separate_button.disabled = not _path_points.is_empty()
	_separate_button.set_pressed_no_signal(_separate_segment)
	_crossing_button.visible = _tool == "branch"
	_crossing_button.disabled = not _path_points.is_empty()
	_refresh_join_info()
	_refresh_road_grade()
	_corner_label.visible = editable
	_corner_mode.visible = editable
	_corner_radius.visible = editable
	_corner_apply.visible = editable
	if not editable: return
	var current := Site.Math.road_radii(road)[_corner_index]
	var value := _corner_preview if is_finite(_corner_preview) else current
	var limits := Site.Math.road_corner_limits(road, _corner_index)
	_corner_label.text = "Угол %d" % (_corner_index + 1)
	_corner_mode.set_item_disabled(1, not limits.get("sharp", false) and current != 0.0)
	var available: bool = not limits.is_empty() and limits.max >= limits.min
	_corner_mode.set_item_disabled(2, not available and current <= 0.0)
	_corner_mode.select(0 if value < 0.0 else (1 if value == 0.0 else 2))
	_corner_radius.set_block_signals(true)
	_corner_radius.min_value = limits.get("min", 0.0)
	_corner_radius.max_value = maxf(_corner_radius.min_value, limits.get("max", 0.0))
	_corner_radius.set_value_no_signal(value if value > 0.0 else 3.0)
	_corner_radius.set_block_signals(false)
	_corner_radius.visible = value > 0.0
	_update_corner_button()


func _preview_corner_mode(mode: int) -> void:
	_corner_preview = [-1.0, 0.0, _corner_radius.value][mode]
	_corner_radius.visible = mode == 2
	_update_corner_button()


func _update_corner_button() -> void:
	var road := _selected_road()
	var radii := Site.Math.road_radii(road) if not road.is_empty() else PackedFloat32Array()
	_corner_apply.disabled = not is_finite(_corner_preview) or _corner_index <= 0 \
		or _corner_index >= radii.size() - 1 or is_equal_approx(radii[_corner_index], _corner_preview)
	_refresh_road_grade()
	_plugin.update_overlays()


func _apply_corner() -> void:
	var road := _selected_road()
	if road.is_empty() or _corner_index <= 0 or _corner_index >= road.points_m.size() - 1 or not is_finite(_corner_preview):
		return
	var radii := Site.Math.road_radii(road)
	if is_equal_approx(radii[_corner_index], _corner_preview): return
	radii[_corner_index] = _corner_preview
	_build_road(road.points_m, road.id, {}, false, radii)


func _snap_road_point(point: Vector2) -> Vector2:
	if not _snap_right_angle or _tool not in ["curve", "branch", "parallel"] or _path_points.size() < 2: return point
	var last := _path_points[-1]
	var direction := _path_points[-2].direction_to(last)
	var delta := point - last
	if delta.is_zero_approx(): return point
	var turn := clampf(roundf(direction.angle_to(delta) / (PI * 0.5)), -1.0, 1.0)
	var axis := direction.rotated(turn * PI * 0.5)
	return last + axis * snappedf(delta.dot(axis), 0.5)


func _draft_road_radii(append_point: bool) -> PackedFloat32Array:
	var radii := _path_radii.duplicate()
	if append_point:
		if _snap_right_angle and radii.size() > 1:
			radii[radii.size() - 1] = 0.0
		radii.append(-1.0)
	return radii


func _join_hint(plan: Resource) -> Dictionary:
	if plan == null: return {}
	if not _path_join.is_empty():
		var index: int = plan.index_of(_path_join.host)
		if index >= 0:
			var host: Dictionary = plan.regions[index]
			if _path_join.has("end"):
				return Site.Math.road_end_profile(host, _path_join.end)
			var target := _path_join.duplicate()
			target.point = _path_points[0]
			return _branch_hint(plan, target)
	if not _path_points.is_empty() or not _pointer.is_finite(): return {}
	if _tool == "curve":
		var target := _site.road_endpoint(plan.regions, _pointer)
		if not target.is_empty():
			var profile := Site.Math.road_end_profile(target.road, target.end)
			profile.occupied = target.occupied
			return profile
	elif _tool == "branch":
		var target := _branch_target(plan.regions, _pointer)
		if not target.is_empty(): return _branch_hint(plan, target)
	return {}


func _branch_target(regions: Array, point: Vector2) -> Dictionary:
	if _crossing_button.button_pressed: return _site.crossing_anchor(regions, point)
	return _site.branch_anchor(regions, point)


func _opposite_points(plan: Resource, join: Dictionary) -> PackedVector2Array:
	var index: int = plan.index_of(join.get("opposite", ""))
	return plan.regions[index].points_m if index >= 0 else PackedVector2Array()


func _branch_hint(plan: Resource, target: Dictionary) -> Dictionary:
	var host: Dictionary = plan.regions[plan.index_of(target.host)]
	var axis := Site.Math.road_branch_frame(host, target.fraction).y
	var hint := {"point": target.point, "axis": axis, "width": host.parameters.width_m}
	var opposite := _opposite_points(plan, target)
	if opposite.size() >= 2:
		var normal := Vector2(-axis.y, axis.x)
		hint.direction = -normal * signf(axis.cross(opposite[1] - opposite[0]))
	return hint


func _refresh_join_info() -> void:
	_join_info.hide()
	if not _active or _site == null or _tool not in ["curve", "branch"]: return
	var hint := _join_hint(Site.Plan.read(_site.map))
	if hint.is_empty(): return
	var width := 6 if int(_choices.get(_tool, 0)) >= Site.ROAD_SURFACES.size() else 3
	if hint.get("occupied", false):
		_join_info.text = "Этот конец уже соединён"
	elif _tool == "curve" and not _separate_segment:
		_join_info.text = "Продлить улицу · %.0f м" % hint.width
	else:
		var title := "Перекрёсток" if hint.has("direction") else ("Т-стык" if _tool == "branch" else "Стык концов")
		_join_info.text = "%s · %.0f → %d м" % [title, hint.width, width]
	_join_info.show()


func _draw_join_hint(overlay: Control, camera: Camera3D, hint: Dictionary) -> void:
	if hint.is_empty(): return
	var center: Vector2 = hint.point
	var axis: Vector2 = hint.axis
	var side := Vector2(axis.y, -axis.x) * (float(hint.width) * 0.5)
	var color := Color("f18b78") if hint.get("occupied", false) else OUTLINE
	_segment(overlay, camera, center - side, center + side, color)
	if _tool == "curve" and not hint.get("occupied", false):
		_segment(overlay, camera, center, center + axis * 2.0, color)
	if hint.has("direction"):
		var direction: Vector2 = hint.direction
		var tip := center + direction * (float(hint.width) * 0.5 + 2.0)
		_segment(overlay, camera, center - axis * 2.0, center + axis * 2.0, color)
		_segment(overlay, camera, center, tip, color)
		for wing in [-0.5, 0.5]:
			_segment(overlay, camera, tip, tip - direction * 0.8 + axis * wing, color)
	var world := _site.global_surface(center)
	if world.is_finite() and not camera.is_position_behind(world):
		overlay.draw_circle(camera.unproject_position(world + Vector3.UP * 0.11), 5.0, color, true, -1.0, true)


func _draw_road_line(overlay: Control, camera: Camera3D, road: Dictionary, color: Color, edges: bool, profile := {}) -> void:
	var error := Site.Math.road_corner_error(road)
	if not error.is_empty():
		for i in range(1, road.points_m.size()):
			_segment(overlay, camera, road.points_m[i - 1], road.points_m[i], Color("f18b78"))
		return
	var curve := Site.Math.road_curve(road)
	if not edges:
		var samples := curve.get_baked_points()
		for i in range(1, samples.size()):
			_segment(overlay, camera, samples[i - 1], samples[i], color)
		return
	var frames := Site.Math.road_frames(road, curve, 0.5)
	var station := 0.0
	var first := Site.Math.road_pavement_frame(road, frames[0], profile, station)
	for i in range(1, frames.size()):
		station += frames[i].origin.distance_to(first.origin)
		var next := Site.Math.road_pavement_frame(road, frames[i], profile, station)
		_segment(overlay, camera, first.origin, next.origin, color)
		for side in [-1.0, 1.0]:
			_segment(overlay, camera, first.origin + first.x * side, next.origin + next.x * side, color)
		first = next


func _draft_road() -> Dictionary:
	if _path_points.is_empty(): return {}
	if _tool == "ring": return _ring_draft(_pointer)
	var points := _path_points.duplicate()
	var cursor := _snap_road_point(_pointer) if _pointer.is_finite() else Vector2.INF
	var append_point := cursor.is_finite() and points[-1].distance_to(cursor) >= 1.0
	if append_point: points.append(cursor)
	if points.size() < 2: return {}
	var width := 6.0 if int(_choices.get(_tool, 0)) >= Site.ROAD_SURFACES.size() else 3.0
	var road := {"points_m": points, "parameters": {"width_m": width}}
	var radii := _draft_road_radii(append_point)
	for radius in radii:
		if radius != -1.0:
			road.corner_radii_m = radii
			break
	return road


func _ring_draft(edge: Vector2) -> Dictionary:
	var center := _path_points[0]
	if not edge.is_finite() or center.distance_to(edge) < 2.0: return {}
	var plan := _site.read_plan()
	var endpoint := _site.road_endpoint(plan.regions, edge)
	if not endpoint.is_empty(): edge = endpoint.points[-1]
	var points := PackedVector2Array([edge])
	for index in range(1, 8):
		points.append(center + (edge - center).rotated(TAU * index / 8.0))
	var width := 6.0 if int(_choices.get("ring", 0)) >= Site.ROAD_SURFACES.size() else 3.0
	return {"points_m": points, "closed_loop": true, "parameters": {"width_m": width}, "endpoint": endpoint}


func _road_point_preview(road: Dictionary) -> Dictionary:
	var preview := road.duplicate()
	var points: PackedVector2Array = _road_drag.get("points", road.points_m)
	preview.points_m = points
	if is_finite(_corner_preview) and _corner_index > 0 and _corner_index < points.size() - 1:
		var radii := Site.Math.road_radii(preview)
		radii[_corner_index] = _corner_preview
		preview.corner_radii_m = radii
	return preview


func _refresh_road_grade() -> void:
	var road := {}
	if _active and _site != null:
		if _tool == "road_points":
			var selected := _selected_road()
			if not selected.is_empty(): road = _road_point_preview(selected)
		elif _tool in ROAD_TOOLS:
			road = _draft_road()
	if not road.is_empty() and _tool == "parallel": road.gap_m = _parallel_gap.value
	if road != _grade_road:
		_grade_road = road
		_grade = {}
		_parallel_layout = {}
		if not road.is_empty():
			if _tool == "parallel":
				_parallel_layout = Site.Math.parallel_roads(road.points_m, road.parameters.width_m, road.gap_m, _site.extent)
				_grade = _parallel_grade(_parallel_layout.get("roads", []))
			else:
				_grade = _site.road_grade(road)
	_parallel_apply.disabled = _path_points.size() < 2
	_parallel_note.visible = _tool == "parallel" and _parallel_layout.has("error")
	if _parallel_note.visible: _parallel_note.text = _parallel_layout.error
	_grade_label.visible = not _grade.is_empty()
	if _grade.is_empty():
		if _tool == "road": _road_geometry.hide()
		return
	_road_geometry.show()
	var warning: bool = _grade.gaps or not _grade.warnings.is_empty()
	_grade_label.modulate = Color("ffb27a") if warning else Color.WHITE
	var detail := "Уклон до %.0f%% на %.1f м" % [_grade.max_percent, _grade.window] if _grade.max_percent >= 0.0 else "Уклон недоступен"
	if _grade.gaps:
		detail += " · есть разрыв сухой опоры"
	elif warning:
		detail += " · ориентир %.0f%% · проверьте въезд" % _grade.limit
	_grade_label.text = detail


func _parallel_grade(roads: Array) -> Dictionary:
	var combined := {}
	for road: Dictionary in roads:
		var grade := _site.road_grade(road)
		if grade.is_empty(): continue
		if combined.is_empty():
			combined = grade
		else:
			combined.max_percent = maxf(combined.max_percent, grade.max_percent)
			combined.gaps = combined.gaps or grade.gaps
			var warnings: PackedVector2Array = combined.warnings
			warnings.append_array(grade.warnings)
			combined.warnings = warnings
	return combined


func _draw_grade_warnings(overlay: Control, camera: Camera3D) -> void:
	var segments: PackedVector2Array = _grade.get("warnings", PackedVector2Array())
	for index in range(0, segments.size(), 2):
		_segment(overlay, camera, segments[index], segments[index + 1], Color("ffab6b"))


func _library_part(variant: int) -> Dictionary:
	var defaults: Array = CARDS.get(_tool, [])
	var index := variant - defaults.size()
	var entries: Array = _library_parts.get(_tool, [])
	return entries[index] if index >= 0 and index < entries.size() else {}


func _selected_wall_part_fits(wall: Node3D, point: Vector3) -> bool:
	var entry := _library_part(int(_choices.get("decor", 0)))
	return Facade.lantern_fits(wall, point) if entry.is_empty() else Facade.wall_part_fits(wall, point, entry.bounds)


func _message(text: String) -> void:
	_status.text = text


func _choose(variant: int) -> void:
	var previous := int(_choices.get(_tool, 0))
	_choices[_tool] = variant
	if _tool in TERRACE_TOOLS:
		if _tool == "stairs" and (variant >= 2) != (previous >= 2) and not _path_points.is_empty():
			_reset_pointer()
		_refresh_terrace_preview()
		_refresh_cards()
		_plugin.update_overlays()
		return
	if _tool == "quarter":
		if variant != previous: _preview_quarter()
		else: _refresh_cards()
		return
	if _room_props != null:
		_choose_room_card(variant)
		return
	if _mode == 1 and _tool in ["wall", "window"]:
		_apply_facade_card(variant)
		return
	if _tool in ["door", "roof"] and not _selected.is_empty():
		_edit_house_style(variant)
		return
	if _tool in ["road", "road_points"] and not _selected.is_empty() and _path_points.is_empty() and _road_drag.is_empty():
		var road := _site.find_piece(Site.ROAD, _selected)
		if road != null:
			var plan := _site.read_plan()
			var index: int = plan.index_of(_selected)
			if index >= 0 and variant != _site.road_style(plan.regions[index]):
				_build_road(plan.regions[index].points_m, _selected)
			_refresh_cards()
			return
	_refresh_cards()
	_message(INSTRUCTIONS[_tool])


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if not _active: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _tool == "stairs" and _stair_edit_input(camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "road_points":
		if is_finite(_corner_preview) and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_corner_preview = NAN
			_refresh_road_geometry()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _road_drag.is_empty() and event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
				_cancel_road_drag()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event is InputEventMouse:
			if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
				if not _road_drag.is_empty(): _cancel_road_drag()
				return EditorPlugin.AFTER_GUI_INPUT_PASS
			_camera = camera
			return _road_point_input(camera, event)
	if event is InputEventKey and event.pressed and not event.echo:
		if _tool == "river" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _path_points.size() >= 2:
			_commit_river(false)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "river" and event.keycode == KEY_BACKSPACE and _river_id.is_empty() and not _path_points.is_empty():
			_path_points.remove_at(_path_points.size() - 1)
			_river_link = {}
			_refresh_cards()
			_refresh_river_preview()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "quarter":
			_commit_quarter()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "parallel" and _path_points.size() >= 2:
			_build_parallel()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool in ["curve", "branch"] and _path_points.size() >= 2:
			var points := _path_points.duplicate()
			var radii := _path_radii.duplicate()
			if _path_reversed:
				points.reverse()
				radii.reverse()
			_build_road(points, _path_existing, _path_join, false, radii)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if not _path_points.is_empty() or is_instance_valid(_terrace_selected) or _room_first.is_finite() or not _quarter_lots.is_empty():
			_reset_pointer()
			_refresh_cards()
			_message(INSTRUCTIONS[_tool])
			_plugin.update_overlays()
		else:
			close()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not (event is InputEventMouseMotion or event is InputEventMouseButton) or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton and (event.button_index != MOUSE_BUTTON_LEFT or not event.pressed):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	var ray := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	if _room_props != null: return _room_input(camera, event, ray, direction)
	if _mode == 1 and _tool in FACADE_TOOLS:
		_facade_hover = Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		_plugin.update_overlays()
		if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
		_select_facade(_facade_hover)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var surface := ObjectBrush.terrain_intersection(_site.terrain, ray, direction, camera.far)
	var previous_pointer := _pointer
	var snap := 0.25 if _tool in TERRACE_TOOLS or _tool == "river" else 0.5
	_pointer = _site.coords(surface).snapped(Vector2.ONE * snap) if surface.is_finite() else Vector2.INF
	if event is InputEventMouseMotion:
		if _tool in ["curve", "branch"]: _refresh_join_info()
		if _tool in ROAD_TOOLS: _refresh_road_grade()
		if _tool in TERRACE_TOOLS and _pointer != previous_pointer: _refresh_terrace_preview()
		if _tool == "river" and _pointer != previous_pointer: _refresh_river_preview()
		_lot_preview = {}
		if _tool == "lot" and _pointer.is_finite():
			var result := _site.make_lot("preview", _site.read_plan().regions, _pointer, int(_choices.get("lot", 0)), _custom_lot)
			_lot_preview = result.get("region", {})
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _pointer.is_finite():
		if _tool in TERRACE_TOOLS and event.shift_pressed:
			_select_terrace(_pointer)
		elif _tool == "river" and event.shift_pressed:
			_select_river(_pointer)
		else:
			_click(_pointer)
	else:
		_message("Щёлкните по видимой поверхности Terrain3D.")
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _click(point: Vector2) -> void:
	if _tool == "wall_road":
		_wall_road_click(point)
		return
	if _tool == "river":
		_river_click(point)
		return
	if _tool in TERRACE_TOOLS:
		_terrace_click(point)
		return
	if _tool == "quarter":
		_quarter_click(point)
		return
	if _tool in PATH_TOOLS:
		_road_click(point)
		return
	var plan := _site.read_plan()
	if _tool == "lot":
		var id := _next_id(plan, "lot")
		var result := _site.make_lot(id, plan.regions, point, int(_choices.get("lot", 0)), _custom_lot)
		if result.has("error"):
			_message(result.error)
			return
		plan.regions.append(result.region)
		if _commit("Разметить участок", plan):
			_selected = id
			_lot_preview = {}
			_refresh_cards()
			_message("Участок готов. В режиме «Дом» выберите карточку и щёлкните внутри.")
		return
	var lot := _site.lot_at(plan.regions, point)
	if lot.is_empty():
		var road := _site.closest_road(plan.regions, point)
		_selected = road.get("id", "") if _tool == "select" else ""
	else:
		_selected = lot.id
	if _tool == "lot_fence" and not lot.is_empty():
		_edit_lot_fence(plan, lot)
	elif _tool == "approach" and not lot.is_empty():
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house == null:
			_message("Сначала поставьте дом на участке.")
		else:
			var approach := _site.build_approach(house, _site.road_for_lot(plan.regions, lot))
			if approach == null:
				_message("Для дорожки и лестницы не хватает сухого места.")
			else:
				_commit_facade("Пересобрать подход от улицы", [{"parent": house, "removed": house.get_node_or_null("Подход"), "added": approach}])
				_message("Дорожка и ступени ведут к порогу.")
	elif _tool == "house" and not lot.is_empty():
		var old := _site.find_piece(Site.HOUSE, lot.id)
		if old == null:
			var style := int(_choices.get("house", 0))
			var options := {"house": style}
			if style == 2: options.merge(_custom_house)
			_build_house(lot.id, options)
		else:
			_message("Дом выбран. Его отделка, проёмы и крыша доступны слева.")
	else:
		_message(INSTRUCTIONS[_tool])
	_refresh_cards()


func _edit_lot_fence(plan: Resource, lot: Dictionary) -> void:
	var old := _site.find_piece(Site.LOT_FENCE, lot.id)
	var fence: Node3D
	if int(_choices.get("lot_fence", 0)) == 0:
		var result := _site.make_lot_fence(lot, _site.road_for_lot(plan.regions, lot))
		if result.has("error"):
			_message(result.error)
			return
		fence = result.node
	elif old == null:
		_message("У этого участка пока нет ограды.")
		return
	_commit_facade("Поставить ограду участка" if fence != null else "Убрать ограду участка",
		[{"parent": _site.props, "added": fence, "removed": old}])
	_message("Ограда и проход готовы." if fence != null else "Ограда убрана.")


func _refresh_terrace_preview() -> void:
	_terrace_preview.clear()
	if not _path_points.is_empty() and _pointer.is_finite():
		var variant := int(_choices.get(_tool, 0))
		if _tool == "stairs" and variant >= 2 and _path_points.size() < 2: return
		var landing := _path_points[1] if _path_points.size() == 2 else Vector2.INF
		_terrace_preview = _site.terrace_profile(_tool, _path_points[0], _terrace_end(_pointer, landing), variant, landing)
		_message(_terrace_preview.get("error", _stair_angle(_terrace_preview) + "Щёлкните для постройки · Esc отменяет."))


func _terrace_click(point: Vector2) -> void:
	if _path_points.is_empty():
		_terrace_selected = null
		_path_points.append(point)
		_refresh_cards()
		_message("Укажите центр площадки поворота · Esc отменяет." if _tool == "stairs" and int(_choices.get(_tool, 0)) >= 2
			else "Поставьте вторую точку · Esc отменяет.")
		return
	if _tool == "stairs" and int(_choices.get(_tool, 0)) >= 2 and _path_points.size() == 1:
		if point.distance_to(_path_points[0]) < 1.0:
			_message("Отодвиньте площадку от первой точки.")
			return
		_path_points.append(point)
		_message("Укажите конец второго марша. Угол виден в предпросмотре.")
		return
	var landing := _path_points[1] if _path_points.size() == 2 else Vector2.INF
	_commit_terrace(_path_points[0], _terrace_end(point, landing), null, landing)


func _terrace_end(point: Vector2, landing: Vector2) -> Vector2:
	if not landing.is_finite(): return point
	var across := _path_points[0].direction_to(landing).orthogonal()
	var delta := point - landing
	if absf(delta.normalized().dot(across)) < cos(deg_to_rad(3.0)): return point
	return landing + across * across.dot(delta)


func _selected_turn_stair() -> Dictionary:
	if not is_instance_valid(_terrace_selected): return {}
	if not _terrace_selected.is_inside_tree():
		# Undo swaps the generated stair under the same name.
		var restored := _site.props.get_node_or_null(NodePath(str(_terrace_selected.name))) as Node3D
		if restored == null: return {}
		_terrace_selected = restored
	var data: Dictionary = _terrace_selected.get_meta(Site.TERRACE, {})
	return data if data.has("landing") else {}


func _stair_angle(profile: Dictionary) -> String:
	return "Угол %.0f° · " % float(profile.angle) if profile.has("angle") else ""


func _stair_edit_input(camera: Camera3D, event: InputEvent) -> bool:
	if _stair_drag >= 0 and event.is_pressed() and event is InputEventKey and event.keycode == KEY_ESCAPE:
		_end_stair_drag()
		_message("Перетаскивание отменено.")
		return true
	if not event is InputEventMouse: return false
	if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		if _stair_drag >= 0: _end_stair_drag()
		return false
	var data := _selected_turn_stair()
	if data.is_empty(): return false
	_camera = camera
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.shift_pressed: return false
		var index := _point_handle_at(camera, data.points, event.position)
		if index < 0: return false
		var ground := _terrain_mouse_ground(camera, event.position)
		if not ground.is_finite(): return false
		_stair_drag = index
		_stair_points = data.points.duplicate()
		_stair_offset = _stair_points[index] - ground
		_message("Тяните точку · отпустите для применения · Esc отменяет.")
		return true
	if _stair_drag < 0: return false
	var released: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
	if not released and not event is InputEventMouseMotion: return false
	if not released and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_end_stair_drag()
		return true
	var at := _terrain_mouse_ground(camera, event.position)
	if not at.is_finite():
		_terrace_preview = {"error": "Выберите сухую поверхность Terrain3D."}
	else:
		var saved: Vector2 = data.points[_stair_drag]
		var point := saved + (at + _stair_offset - saved).snapped(Vector2.ONE * 0.25)
		if point != _stair_points[_stair_drag] or not _terrace_preview.has("edge"):
			_stair_points[_stair_drag] = point
			_terrace_preview = _site.terrace_profile(_tool, _stair_points[0], _stair_points[2], data.variant, _stair_points[1])
	_message(_terrace_preview.get("error", _stair_angle(_terrace_preview) + "Отпустите для применения."))
	_plugin.update_overlays()
	if released:
		var points := _stair_points.duplicate()
		var valid := not _terrace_preview.has("error")
		_end_stair_drag()
		if valid and points != data.points:
			_choices[_tool] = data.variant
			_commit_terrace(points[0], points[2], _terrace_selected, points[1])
		elif valid:
			_message(_stair_angle(data) + "Перетащите площадку или конец марша.")
	return true


func _end_stair_drag() -> void:
	_stair_drag = -1
	_stair_points.clear()
	_terrace_preview.clear()
	_plugin.update_overlays()


func _select_terrace(point: Vector2) -> void:
	_reset_pointer()
	var distance := INF
	for piece in _site.props.get_children():
		var data: Dictionary = piece.get_meta(Site.TERRACE, {})
		if data.get("kind") != _tool: continue
		var offset := INF
		for index in range(data.points.size() - 1):
			var nearest := Geometry2D.get_closest_point_to_segment(point, data.points[index], data.points[index+1])
			offset = minf(offset, point.distance_to(nearest))
		if offset < distance and offset <= float(Site.TERRACE_WIDTHS[_tool][data.variant]) * 0.5 + 0.35:
			_terrace_selected = piece as Node3D
			distance = offset
	if _terrace_selected == null:
		_message("Щёлкните ближе к сооружению выбранного типа.")
	else:
		var data: Dictionary = _terrace_selected.get_meta(Site.TERRACE)
		_choices[_tool] = data.variant
		var landing: Vector2 = data.points[1] if data.points.size() == 3 else Vector2.INF
		var current := _site.terrace_profile(_tool, data.points[0], data.points[-1], data.variant, landing)
		if current.has("error"):
			_message("Стык изменился. " + str(current.error))
		elif current.edge != data.edge or current.bottoms != data.bottoms or current.get("flights", []) != data.get("flights", []):
			_message("Рельеф изменился. Нажмите «Обновить по рельефу».")
		else:
			_message(_stair_angle(current) + ("Перетащите площадку или конец марша." if landing.is_finite()
				else "Стык с рельефом совпадает. Ширину можно выбрать в карточках."))
	_refresh_cards()


func _rebuild_terrace() -> void:
	if _tool == "stairs": _selected_turn_stair()
	if not is_instance_valid(_terrace_selected) or not _terrace_selected.is_inside_tree(): return
	var data: Dictionary = _terrace_selected.get_meta(Site.TERRACE)
	var landing: Vector2 = data.points[1] if data.points.size() == 3 else Vector2.INF
	if _tool == "stairs" and landing.is_finite() != (int(_choices.get(_tool, 0)) >= 2):
		_message("Для лестницы другой формы поставьте новые точки.")
		return
	_commit_terrace(data.points[0], data.points[-1], _terrace_selected, landing)


func _commit_terrace(first: Vector2, last: Vector2, replaced: Node3D, landing := Vector2.INF) -> void:
	var result := _site.make_terrace_piece(_tool, first, last, int(_choices.get(_tool, 0)), landing)
	if result.has("error"):
		_message(result.error)
		return
	var action := "Подпорная стена" if _tool == "retaining_wall" else "Лестница между уровнями"
	if _tool == "stairs" and replaced != null: result.node.name = replaced.name
	var changes: Array[Dictionary] = [{"parent": _site.props, "added": result.node, "removed": replaced}]
	if replaced != null and replaced.has_meta(Site.WALL_ID):
		var id: String = replaced.get_meta(Site.WALL_ID)
		result.node.set_meta(Site.WALL_ID, id)
		var plan := _site.read_plan()
		var previous: Array = plan.regions.duplicate(true)
		var changed := {}
		var error := ""
		for index in plan.regions.size():
			var road: Dictionary = plan.regions[index]
			var binding: Dictionary = road.get("wall_join", {})
			if binding.get("host", "") != id: continue
			var rebuilt := Grade.road_along_wall(_site, result.node, road.id, _site.road_style(road), binding)
			if rebuilt.has("error"):
				error = rebuilt.error
				break
			changed[road.id] = rebuilt.region
			plan.regions[index] = rebuilt.region
			changes.append({"parent": _site.props, "added": rebuilt.node, "removed": _site.find_piece(Site.ROAD,road.id)})
		if error.is_empty(): error = _update_road_dependents(plan, previous, changed, changes)
		if error.is_empty():
			var errors: Array[String] = plan.validation_errors(_site.extent)
			if not errors.is_empty(): error = errors[0]
		if not error.is_empty():
			for change in changes: change.added.free()
			_message(error)
			return
		_commit_road_plan(action, plan, changed, changes)
	else:
		_commit_facade(action, changes)
	_reset_pointer()
	_terrace_selected = result.node
	_refresh_cards()
	_plugin.update_overlays()
	_message(_stair_angle(result.node.get_meta(Site.TERRACE)) + "Готово. Ctrl + Z отменяет действие.")


func _wall_road_click(point: Vector2) -> void:
	var wall := _wall_at(point)
	if wall == null:
		_message(INSTRUCTIONS.wall_road)
		return
	var plan := _site.read_plan()
	var wall_id: String = wall.get_meta(Site.WALL_ID, "")
	if wall_id.is_empty():
		var number := 1
		var existing_ids := {}
		for region: Dictionary in plan.regions:
			var host: String = region.get("wall_join", {}).get("host", "")
			if not host.is_empty(): existing_ids[host] = true
		while existing_ids.has("wall_%d" % number) or _site.find_piece(Site.WALL_ID, "wall_%d" % number) != null:
			number += 1
		wall_id = "wall_%d" % number
	var index := -1
	var binding := {"host": wall_id}
	for item in plan.regions.size():
		var existing: Dictionary = plan.regions[item].get("wall_join", {})
		if existing.get("host", "") != wall_id: continue
		binding = existing
		index = item
		break
	var id: String = plan.regions[index].id if index >= 0 else _next_id(plan,"road")
	var result := Grade.road_along_wall(_site, wall, id, int(_choices.get("wall_road",0)), binding)
	if result.has("error"):
		_message(result.error)
		return
	var previous: Array = plan.regions.duplicate(true)
	if index >= 0: plan.regions[index] = result.region
	else: plan.regions.append(result.region)
	var changes: Array[Dictionary] = [{"parent": _site.props, "added": result.node, "removed": _site.find_piece(Site.ROAD,id)}]
	var error := _update_road_dependents(plan, previous, {id: result.region}, changes) if index >= 0 else ""
	if index < 0:
		for lot: Dictionary in plan.regions:
			if lot.kind == "construction" and _road_crosses_lot(result.region, lot, plan.regions):
				error = "Улица пересекает участок «%s»." % lot.name
				break
	plan.upgrade_local_layers()
	if error.is_empty():
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	if not error.is_empty():
		for change in changes: change.added.free()
		_message(error)
		return
	_commit_facade("Проложить улицу вдоль стены", changes, [
		{"node": _site.map, "key": Site.Plan.META, "value": plan},
		{"node": _site.map, "key": Site.ORIGIN, "value": _site.origin},
		{"node": wall, "key": Site.WALL_ID, "value": wall_id},
	])
	_selected = id
	_refresh_cards()
	_message("Край улицы привязан к высокой стороне стены.")


func _wall_at(point: Vector2) -> Node3D:
	var closest: Node3D
	var best := INF
	for child in _site.props.get_children():
		var data: Dictionary = child.get_meta(Site.TERRACE,{})
		if data.get("kind") != "retaining_wall": continue
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point,data.points[0],data.points[-1]))
		if distance >= best or distance > float(Site.TERRACE_WIDTHS.retaining_wall[data.variant])*0.5 + 0.75: continue
		best = distance
		closest = child as Node3D
	return closest


func _numeric_card(title: String, value: float, low: float, high: float, step: float, suffix: String) -> SpinBox:
	var group := VBoxContainer.new()
	var label := Label.new()
	label.text = title
	group.add_child(label)
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = step
	field.suffix = suffix
	field.custom_minimum_size.x = 115.0
	field.value = value
	group.add_child(field)
	_cards.add_child(group)
	return field


func _size_cards() -> void:
	if _tool == "house":
		for spec in [["width_m", "Ширина дома", 3.0, 6.5], ["depth_m", "Глубина дома", 3.0, 5.5],
				["floors", "Этажи", 1.0, 2.0]]:
			var key: String = spec[0]
			var field := _numeric_card(spec[1], _custom_house[key], spec[2], spec[3],
				1.0 if key == "floors" else 0.25, "" if key == "floors" else "м")
			field.value_changed.connect(_set_house_size.bind(key))
	else:
		for axis in 2:
			var field := _numeric_card("Ширина участка" if axis == 0 else "Глубина участка",
				_custom_lot[axis], 4.0, 24.0, 1.0, "м")
			field.value_changed.connect(_set_lot_size.bind(axis))


func _set_house_size(value: float, key: String) -> void:
	_custom_house[key] = value


func _set_lot_size(value: float, axis: int) -> void:
	_custom_lot[axis] = int(value)
	if _tool == "quarter":
		_preview_quarter()
	elif _pointer.is_finite():
		var result := _site.make_lot("preview", _site.read_plan().regions, _pointer, 2, _custom_lot)
		_lot_preview = result.get("region", {})
		_plugin.update_overlays()


func _river_cards() -> void:
	var lake := Watercourse.lake_at(_site, _path_points[0]) if not _path_points.is_empty() else {}
	for spec in [["width_m", "Ширина", 2.0, 12.0], ["depth_m", "Глубина", 0.25, 8.0],
			["source_m", "Уровень истока", -512.0, 512.0], ["end_m", "Уровень устья", -512.0, 512.0]]:
		var key: String = spec[0]
		var field := _numeric_card(spec[1], _river_settings[key], spec[2], spec[3], 0.05, "м")
		if key == "source_m" and not lake.is_empty():
			field.value = lake.level
			field.editable = false
		if key == "end_m" and not _river_link.is_empty():
			var join := Watercourse.resolve(_river_link, _river_targets)
			if not join.is_empty(): field.value = join.level
			field.editable = false
		field.value_changed.connect(_river_value_changed.bind(key))
	if _path_points.size() >= 2:
		var masonry := Watercourse.stone_end(_site, Watercourse.resolve(_river_link, _river_targets))
		if not masonry.is_empty() and masonry.end != 0 and (masonry.bank.open_ends & masonry.end) == 0:
			var open_end := _button("Открыть каменный торец", "WorkshopCardButton", "Path3D")
			open_end.pressed.connect(_open_canal_end.bind(masonry.bank, masonry.end))
			_cards.add_child(open_end)
		var apply := _button("Применить русло", "WorkshopCardButton", "Path3D")
		apply.pressed.connect(_commit_river.bind(false))
		_cards.add_child(apply)
	if not _river_id.is_empty():
		var remove := _button("Убрать русло", "WorkshopCardButton", "Remove")
		remove.pressed.connect(_commit_river.bind(true))
		_cards.add_child(remove)


func _river_value_changed(value: float, key: String) -> void:
	_river_settings[key] = value
	_refresh_river_preview()
	_plugin.update_overlays()


func _open_canal_end(bank: Node, end: int) -> void:
	if not is_instance_valid(bank) or not bank.is_inside_tree(): return
	var undo := _plugin.get_undo_redo()
	var before: int = bank.open_ends
	undo.create_action("Открыть каменный торец", UndoRedo.MERGE_DISABLE, _scene)
	undo.add_do_method(self, "_set_canal_opening", bank, before | end)
	undo.add_undo_method(self, "_set_canal_opening", bank, before)
	undo.commit_action()


func _set_canal_opening(bank: Node, ends: int) -> void:
	if not is_instance_valid(bank): return
	bank.open_ends = ends
	if _active and _tool == "river":
		_refresh_cards()
		_refresh_river_preview(false)
		_plugin.update_overlays()


func _river_click(point: Vector2) -> void:
	if not _river_id.is_empty() and _river_point < 0:
		for index in _path_points.size():
			if _path_points[index].distance_to(point) <= 0.75:
				_river_point = index
				_message("Щёлкните по новому месту точки. Enter применяет изменения.")
				_plugin.update_overlays()
				return
		_message("Выберите одну из отмеченных точек русла.")
		return
	if _path_points.is_empty():
		var source := _site.sample(point)
		if not source.get("solid", false):
			_message("Выберите точку истока на Terrain3D.")
			return
		var height: float = source.water_y if source.submerged else float(source.position.y) - 0.25
		var lake := Watercourse.lake_at(_site, point)
		_river_settings.source_m = lake.get("level", snappedf(height + _site.props.global_position.y, 0.05))
		_river_settings.end_m = _river_settings.source_m
		_path_points.append(point)
		_refresh_cards()
		_message("Задайте уровень воды у истока и продолжите линию.")
		return
	if _river_id.is_empty() and (not _river_link.is_empty() or _path_points.size() >= 32):
		_message("Enter применяет русло. Backspace удаляет последнюю точку.")
		return
	var at_end := _river_id.is_empty() or _river_point == _path_points.size() - 1
	var join := Watercourse.snap(point, _river_targets) if at_end else {}
	point = join.get("point", point)
	if _river_id.is_empty():
		if point.distance_to(_path_points[-1]) < 1.0:
			_message("Между соседними точками нужен хотя бы 1 м.")
			return
		_path_points.append(point)
	else:
		_path_points[_river_point] = point
		_river_point = -1
	if at_end:
		_river_link = {"host": join.target.id, "fraction": join.fraction} if not join.is_empty() else {}
		if _river_link.is_empty() and _river_id.is_empty():
			var ground := _site.global_surface(point)
			if ground.is_finite(): _river_settings.end_m = minf(_river_settings.source_m, snappedf(ground.y - 0.25, 0.05))
	_refresh_cards()
	_refresh_river_preview(false)
	_plugin.update_overlays()


func _select_river(point: Vector2) -> void:
	_reset_pointer()
	var at := Watercourse.snap(point, _river_targets)
	if at.is_empty() or str(at.target.id).begins_with("@/"):
		_message("Выберите русло, созданное инструментом «Река». Канал можно выбрать как принимающую линию при прокладке русла.")
		return
	var plan := _site.read_plan()
	var index: int = plan.index_of(at.target.id)
	if index < 0: return
	var river: Dictionary = plan.regions[index]
	var heights: Dictionary = river.get("native_water", {})
	if heights.is_empty(): return
	_river_id = river.id
	_river_targets = Watercourse.edit_targets(_site, plan, _river_id)
	_path_points = river.points_m.duplicate()
	_river_link = river.get("river_join", {}).duplicate()
	_river_settings = {"width_m": river.parameters.width_m, "depth_m": river.parameters.depth_m,
		"source_m": heights.source_m, "end_m": heights.end_m}
	_refresh_cards()
	_refresh_river_preview(false)
	_message("Щёлкните по точке русла, затем по её новому месту. Enter применяет изменения.")


func _refresh_river_preview(hover := true) -> void:
	_river_preview = {}
	_river_cursor_join = {}
	if _path_points.is_empty(): return
	var points := _path_points.duplicate()
	var join := Watercourse.resolve(_river_link, _river_targets)
	if hover and _pointer.is_finite():
		if _river_id.is_empty() and _river_link.is_empty() and _pointer.distance_to(points[-1]) >= 1.0:
			_river_cursor_join = Watercourse.snap(_pointer, _river_targets)
			points.append(_river_cursor_join.get("point", _pointer))
			join = _river_cursor_join
		elif _river_point >= 0:
			points[_river_point] = _pointer
			if _river_point == points.size() - 1:
				join = Watercourse.snap(_pointer, _river_targets)
				points[_river_point] = join.get("point", _pointer)
	if points.size() < 2: return
	if not join.is_empty(): points[-1] = join.point
	_river_preview = Watercourse.profile(_site, points, _river_settings, join)
	if not _river_preview.has("error"):
		var plan := _site.read_plan()
		var bank := Geometry2D.offset_polygon(_river_preview.outline, Watercourse.BANK, Geometry2D.JOIN_ROUND)
		if bank.size() == 1:
			var error := Watercourse.conflict(_site, plan, bank[0], _river_preview)
			if not error.is_empty(): _river_preview.error = error
		if not _river_id.is_empty() and not _river_preview.has("error"):
			var branches := Watercourse.dependent_preview(_site, plan, _river_id, _river_preview)
			_river_preview.branches = branches.profiles
			if branches.has("error"): _river_preview.error = branches.error
	var status := "Продолжите линию или нажмите Enter."
	if not join.is_empty():
		status = "Примыкание · уровень %.2f м · Enter применяет." % float(join.level)
	if not _river_preview.get("branches", []).is_empty():
		status = "Притоков в предпросмотре: %d · Enter применяет всю правку." % _river_preview.branches.size()
	_message(_river_preview.get("error", status))


func _commit_river(remove: bool) -> void:
	var plan := _site.read_plan()
	var id := _river_id if not _river_id.is_empty() else _next_id(plan, "river")
	var region_index: int = plan.index_of(id)
	if remove and region_index < 0: return
	var region: Dictionary = plan.regions[region_index].duplicate(true) if region_index >= 0 else {
		"id": id, "name": "Река " + id.get_slice("_", 1), "kind": "river", "enabled": true,
		"parameters": Site.Math.RIVER_DEFAULTS.duplicate()}
	if not remove:
		region.points_m = _path_points.duplicate()
		region.parameters.width_m = _river_settings.width_m
		region.parameters.depth_m = _river_settings.depth_m
		region.parameters.shore_m = Watercourse.BANK
		region.native_water = {"source_m": _river_settings.source_m, "end_m": _river_settings.end_m}
		region.river_join = _river_link.duplicate()
	var staged := Watercourse.stage_edit(_site, plan, region, remove)
	if staged.has("error"):
		_message(staged.error)
		return
	var before: Resource = Site.Plan.read(_site.map)
	var old_origin: Variant = _site.map.get_meta(Site.ORIGIN, null) if _site.map.has_meta(Site.ORIGIN) else null
	var undo := _plugin.get_undo_redo()
	var action := "Убрать русло" if remove else ("Проложить русло" if region_index < 0 else "Изменить русло")
	undo.create_action(action, UndoRedo.MERGE_DISABLE, _scene)
	undo.add_do_method(self, "_apply_river", _scene, _site.map, plan, _site.origin, staged.changes, staged.transaction, true)
	undo.add_undo_method(self, "_apply_river", _scene, _site.map, before, old_origin, staged.changes, staged.transaction, false)
	for change: Dictionary in staged.changes:
		if change.new != null: undo.add_do_reference(change.new)
		if change.old != null: undo.add_undo_reference(change.old)
	_reset_pointer()
	undo.commit_action()
	_message("Притоков обновлено: %d. Ctrl + Z отменяет всю правку." % int(staged.branches) if staged.branches > 0
		else "Рельеф и вода обновлены. Ctrl + Z отменяет операцию.")


func _apply_river(scene: Node, map: EmberMapLoader, plan: Resource, origin: Variant,
		changes: Array[Dictionary], patch: Dictionary, after: bool) -> void:
	if not is_instance_valid(map) or not is_instance_valid(scene): return
	Watercourse.apply(map.authored_terrain3d, patch, after)
	var props := map.get_node("Props")
	for change in changes:
		_swap_facade_node(scene, props, change.old if after else change.new, change.new if after else change.old)
	_apply(scene, map, plan, origin, null, null)
	if _active and _tool == "river" and scene == _scene:
		_river_targets = Watercourse.edit_targets(_site, _site.read_plan(), _river_id)


func _install_quarter_controls() -> void:
	var network := _button("Связанные улицы", "WorkshopSegmentButton")
	network.name = "QuarterNetwork"
	network.toggle_mode = true
	network.set_pressed_no_signal(_quarter_network)
	network.tooltip_text = "Предложить места вдоль выбранной улицы и связанных с ней дорог."
	network.toggled.connect(_set_quarter_network)
	_quarter_actions.add_child(network)
	for action in [["QuarterAll", "Выбрать все"], ["QuarterNone", "Снять выбор"], ["QuarterApply", "Создать выбранные"]]:
		var button := _button(action[1], "WorkshopSegmentButton")
		button.name = action[0]
		_quarter_actions.add_child(button)
	_quarter_actions.get_node("QuarterAll").pressed.connect(_quarter_select_all.bind(true))
	_quarter_actions.get_node("QuarterNone").pressed.connect(_quarter_select_all.bind(false))
	_quarter_actions.get_node("QuarterApply").pressed.connect(_commit_quarter)


func _refresh_quarter_controls() -> void:
	_quarter_actions.get_node("QuarterNetwork").set_pressed_no_signal(_quarter_network)
	_quarter_actions.get_node("QuarterAll").disabled = _quarter_lots.is_empty()
	_quarter_actions.get_node("QuarterNone").disabled = _quarter_lots.is_empty()
	_quarter_actions.get_node("QuarterApply").disabled = _quarter_excluded.size() == _quarter_lots.size()


func _set_quarter_network(value: bool) -> void:
	_quarter_network = value
	_preview_quarter()


func _quarter_select_all(select_all: bool) -> void:
	_quarter_excluded.clear()
	if not select_all:
		for i in _quarter_lots.size(): _quarter_excluded[i] = true
	_refresh_quarter_selection()


func _refresh_quarter_selection() -> void:
	var selected := _quarter_lots.size() - _quarter_excluded.size()
	_quarter_actions.get_node("QuarterApply").disabled = selected == 0
	_message("Выбрано %d из %d · щелчок меняет выбор · Enter создаёт." % [selected, _quarter_lots.size()])
	_plugin.update_overlays()


func _quarter_click(point: Vector2) -> void:
	for i in _quarter_lots.size():
		if not Site.Math.plot_has_point(_quarter_lots[i], point): continue
		if not _quarter_excluded.erase(i): _quarter_excluded[i] = true
		_refresh_quarter_selection()
		return
	var road := _road_at(Site.Plan.read(_site.map), point)
	_selected = road.get("id", "")
	_preview_quarter()


func _preview_quarter() -> void:
	_clear_quarter()
	if _selected.is_empty():
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])
	else:
		var plan := _site.read_plan()
		_quarter_source = plan
		_quarter_lots = _site.propose_quarter(_selected, plan, int(_choices.get("quarter", 0)), _quarter_network, _custom_lot)
		_refresh_cards()
		if _quarter_lots.is_empty():
			_message("Свободных мест нет. Выберите меньшие участки или другую улицу.")
		else:
			_refresh_quarter_selection()
	_plugin.update_overlays()


func _commit_quarter() -> void:
	if _quarter_lots.is_empty() or _quarter_excluded.size() == _quarter_lots.size(): return
	var plan := _site.read_plan()
	if not Site.Plan.same(plan, _quarter_source):
		_preview_quarter()
		_message("План изменился. Проверьте обновлённые предложения.")
		return
	var added := 0
	var obstacles := _site._quarter_obstacles()
	for i in _quarter_lots.size():
		if _quarter_excluded.has(i): continue
		var lot := _quarter_lots[i].duplicate(true)
		if not _site._quarter_lot_available(lot, obstacles):
			_preview_quarter()
			_message("Место изменилось. Проверьте обновлённые предложения.")
			return
		lot.id = _next_id(plan, "lot")
		plan.regions.append(lot)
		added += 1
	if _commit("Создать участки квартала", plan):
		_clear_quarter()
		_refresh_cards()
		_message("Создано участков: %d. На них можно ставить дома." % added)
		_plugin.update_overlays()


func _clear_quarter() -> void:
	_quarter_lots.clear()
	_quarter_excluded.clear()
	_quarter_source = null


func _draw_quarter(overlay: Control, camera: Camera3D) -> void:
	for i in _quarter_lots.size():
		var corners := Site.Math.plan_controls(_quarter_lots[i])
		var polygon := PackedVector2Array()
		for corner in corners:
			var at := _site.global_surface(corner) + Vector3.UP * 0.10
			if not at.is_finite() or camera.is_position_behind(at): break
			polygon.append(camera.unproject_position(at))
		if polygon.size() != 4: continue
		var selected := not _quarter_excluded.has(i)
		var color := SELECTED if selected else Color("c5cbc5")
		overlay.draw_colored_polygon(polygon, Color(color, 0.22 if selected else 0.08))
		polygon.append(polygon[0])
		overlay.draw_polyline(polygon, color, 2.0, true)


func _road_point_input(camera: Camera3D, event: InputEventMouse) -> int:
	var plan: Resource = Site.Plan.read(_site.map)
	var index: int = plan.index_of(_selected) if plan != null else -1
	var road: Dictionary = plan.regions[index] if index >= 0 and plan.regions[index].kind == "road" else {}
	if event is InputEventMouseMotion:
		if not _road_drag.is_empty():
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_move_road_point(camera, event.position)
			else:
				_cancel_road_drag()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		_road_point_hover = _point_handle_at(camera, road.get("points_m", PackedVector2Array()), event.position)
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event.pressed:
		if _road_drag.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_PASS
		_move_road_point(camera, event.position)
		_finish_road_drag(plan)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var handle := _point_handle_at(camera, road.get("points_m", PackedVector2Array()), event.position)
	var ground := _terrain_mouse_ground(camera, event.position)
	if handle >= 0:
		if handle == 0 and (road.has("road_join") or road.has("road_end_join")):
			_message("Точка стыка закреплена на исходной улице.")
		elif ground.is_finite():
			_corner_index = handle
			_corner_preview = NAN
			_refresh_road_geometry()
			_road_drag = {"index": handle, "road": road.duplicate(true), "plan": plan, "start": ground,
				"points": road.points_m.duplicate(), "error": ""}
			_message("Тяните точку · отпустите для применения · Esc отменяет.")
	else:
		var picked := _road_at(plan, ground)
		_selected = picked.get("id", "")
		_road_point_hover = -1
		_corner_index = -1
		_corner_preview = NAN
		_refresh_cards()
		_message(INSTRUCTIONS[_tool] if picked.is_empty() else "Перетащите одну из отмеченных точек.")
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _road_at(plan: Resource, point: Vector2) -> Dictionary:
	var closest := {}
	var distance := INF
	if plan == null or not point.is_finite(): return closest
	for road: Dictionary in plan.regions:
		if road.kind != "road" or not road.get("enabled", true) or _site.find_piece(Site.ROAD, road.id) == null:
			continue
		var curve := Site.Math.road_curve(road)
		var offset := curve.get_closest_offset(point)
		var gap := curve.sample_baked(offset).distance_to(point)
		var profile := Site.Math.road_attachment_profile(road, plan.regions)
		if gap <= Site.Math.road_half_width(road, profile, offset) + 0.35 and gap < distance:
			closest = road
			distance = gap
	return closest


func _terrain_mouse_ground(camera: Camera3D, pixel: Vector2) -> Vector2:
	var surface := ObjectBrush.terrain_intersection(_site.terrain, camera.project_ray_origin(pixel),
		camera.project_ray_normal(pixel), camera.far)
	return _site.coords(surface) if surface.is_finite() else Vector2.INF


func _point_handle_at(camera: Camera3D, points: PackedVector2Array, pixel: Vector2) -> int:
	var closest := -1
	var distance := 13.0
	for index in points.size():
		var at := _site.global_surface(points[index]) + Vector3.UP * 0.12
		if not at.is_finite() or camera.is_position_behind(at): continue
		var gap := camera.unproject_position(at).distance_to(pixel)
		if gap < distance:
			closest = index
			distance = gap
	return closest


func _move_road_point(camera: Camera3D, pixel: Vector2) -> void:
	var point := _terrain_mouse_ground(camera, pixel)
	var index: int = _road_drag.index
	var saved: PackedVector2Array = _road_drag.road.points_m
	var draft := saved.duplicate()
	_road_drag.error = "Выберите сухую поверхность Terrain3D."
	if point.is_finite():
		var delta: Vector2 = point - _road_drag.start
		if delta.length() >= 0.10:
			draft[index] = (saved[index] + delta).snapped(Vector2.ONE * 0.5)
		if _site.dry(draft[index]).is_finite():
			_road_drag.error = Site.Math.road_ring_error(_road_point_preview(_road_drag.road).merged({"points_m": draft}, true),
				_site.extent) if _road_drag.road.get("closed_loop", false) else Site.Math.path_error(draft, _site.extent)
	_road_drag.points = draft
	_refresh_road_grade()
	_plugin.update_overlays()


func _finish_road_drag(plan: Resource) -> void:
	var draft := _road_drag
	_road_drag = {}
	var index: int = plan.index_of(draft.road.id) if plan != null else -1
	if plan != draft.plan or index < 0 or plan.regions[index] != draft.road:
		_message("План изменился. Выберите точку заново.")
	elif not draft.error.is_empty():
		_message(draft.error)
	elif draft.points == draft.road.points_m:
		_message("Перетащите одну из отмеченных точек.")
	else:
		_build_road(draft.points, draft.road.id, {}, true)
	_refresh_road_grade()
	_plugin.update_overlays()


func _cancel_road_drag() -> void:
	_road_drag.clear()
	_road_point_hover = -1
	_refresh_road_grade()
	_message("Перетаскивание отменено.")
	_plugin.update_overlays()


func _draw_road_points(overlay: Control, camera: Camera3D) -> void:
	var plan: Resource = Site.Plan.read(_site.map)
	if plan == null: return
	var index: int = plan.index_of(_selected)
	if index < 0 or plan.regions[index].kind != "road": return
	var road: Dictionary = plan.regions[index]
	var points: PackedVector2Array = _road_drag.get("points", road.points_m)
	var valid: bool = _road_drag.get("error", "").is_empty()
	var color := SELECTED if valid else Color("f18b78")
	var preview := _road_point_preview(road)
	var profile := Site.Math.road_attachment_profile(road, plan.regions)
	_draw_road_line(overlay, camera, preview, color, preview.has("corner_radii_m") or not profile.is_empty(), profile)
	_draw_grade_warnings(overlay, camera)
	for i in points.size():
		var at := _site.global_surface(points[i]) + Vector3.UP * 0.12
		if not at.is_finite() or camera.is_position_behind(at): continue
		var pixel := camera.unproject_position(at)
		var locked := i == 0 and (road.has("road_join") or road.has("road_end_join"))
		var focused: bool = i == _road_drag.get("index", _road_point_hover) or i == _corner_index
		var radius := 8.0 if focused else 6.0
		if locked:
			overlay.draw_rect(Rect2(pixel - Vector2(5, 5), Vector2(10, 10)), OUTLINE, false, 2.0)
		else:
			overlay.draw_circle(pixel, radius + 2.0, Color("24312b"), true, -1.0, true)
			overlay.draw_circle(pixel, radius, color if focused else Color("e5efe7"), true, -1.0, true)


func _road_click(point: Vector2) -> void:
	var plan := _site.read_plan()
	if _tool == "ring" and not _path_points.is_empty():
		var draft := _ring_draft(point)
		if draft.is_empty():
			_message("Увеличьте радиус кольца.")
			return
		var end: Dictionary = draft.endpoint
		if end.get("occupied", false):
			_message("Этот конец уже соединён. Выберите свободный конец.")
			return
		_build_road(draft.points_m, "", {"host": end.road.id, "end": end.end} if not end.is_empty() else {})
		return
	if _tool == "bridge":
		var endpoint := _site.road_endpoint(plan.regions, point)
		if not endpoint.is_empty(): point = endpoint.points[-1]
	if _path_points.is_empty():
		_selected = ""
		if _tool == "branch":
			var anchor := _branch_target(plan.regions, point)
			if anchor.is_empty():
				_message("Выберите существующий Т-стык без встречной ветки." if _crossing_button.button_pressed else "Щёлкните по главной дороге между её концами.")
				return
			_path_join = {"host": anchor.host, "fraction": anchor.fraction}
			if anchor.has("opposite"): _path_join.opposite = anchor.opposite
			_path_points.append(anchor.point)
			_path_radii.append(-1.0)
		elif _tool == "curve":
			var endpoint := _site.road_endpoint(plan.regions, point)
			if endpoint.get("occupied", false):
				_message("Этот конец уже соединён. Выберите свободный конец.")
				return
			if endpoint.is_empty():
				if _separate_segment:
					_message("Щёлкните по свободному концу существующей улицы.")
					return
				_path_points.append(point)
				_path_radii.append(-1.0)
			elif _separate_segment or endpoint.road.has("wall_join"):
				_path_points.append(endpoint.points[-1])
				_path_radii.append(-1.0)
				_path_join = {"host": endpoint.road.id, "end": endpoint.end}
			else:
				_path_points = endpoint.points
				_path_radii = Site.Math.road_radii(endpoint.road)
				_path_reversed = endpoint.end == 0
				if _path_reversed: _path_radii.reverse()
				_path_existing = endpoint.road.id
				_path_join = endpoint.road.get("road_end_join", endpoint.road.get("road_join", {}))
				_choices[_tool] = _site.road_style(endpoint.road)
		else:
			_path_points.append(point)
			if _tool == "parallel": _path_radii.append(-1.0)
		_refresh_cards()
		if _path_join.has("opposite"):
			_message("Проведите улицу с указанной стороны · Enter строит · Esc отменяет.")
		elif _tool == "ring":
			_message("Укажите радиус. Для стыка щёлкните по свободному концу улицы.")
		else:
			_message("Поставьте конец · Esc отменяет." if _tool in ["road", "bridge"] else "Добавьте точки · Enter строит · Esc отменяет.")
		return
	if _tool == "bridge":
		var result := _site.make_bridge(_path_points[0], point, int(_choices.get("bridge", 0)))
		if result.has("error"):
			_message(result.error)
			return
		result.node.set_meta(Grade.BRIDGE_LINKS, Grade.bridge_links(_site, plan.regions,
			result.node.get_meta(Site.Plot.BRIDGE_AXES_META)))
		_commit_facade("Поставить мост", [{"parent": _site.props, "added": result.node}])
		_reset_pointer()
		_message("Мост готов.")
		return
	point = _snap_road_point(point)
	if _path_points[-1].distance_to(point) < 1.0:
		_message("Между соседними точками нужен хотя бы 1 м.")
		return
	if _tool == "road":
		_build_road(PackedVector2Array([_path_points[0], point]))
	else:
		if _path_points.size() == 32:
			_message("На линии 32 точки. Нажмите Enter, чтобы построить её.")
			return
		_path_radii = _draft_road_radii(true)
		_path_points.append(point)
		_refresh_road_grade()
		_message("Продолжайте линию или нажмите Enter.")


func _room_input(camera: Camera3D, event: InputEvent, ray: Vector3, direction: Vector3) -> int:
	var start := _room_props.to_local(ray)
	var line := _room_props.global_basis.inverse() * direction
	var distance := -start.y / line.y if not is_zero_approx(line.y) else INF
	if distance < 0.0 or distance > camera.far:
		_room_pointer = Vector2.INF
	else:
		var at := start + line * distance
		_room_pointer = Vector2(at.x, at.z)
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _room_pointer.is_finite(): _room_click(_room_pointer)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _room_click(point: Vector2) -> void:
	var rooms := Rooms.read(_room_props)
	if _tool == "room":
		var corner := point.snapped(Vector2.ONE)
		if not _room_first.is_finite():
			_room_first = corner
			_message("Поставьте противоположный угол · Esc отменяет.")
			return
		var rect := Rooms.room_rect(_room_first, corner)
		var error := Rooms.validation(rect, rooms)
		if not error.is_empty():
			_message(error)
			return
		rooms.append({"bounds": rect, "floor": 0, "ceiling": 0, "items": []})
		_room_first = Vector2.INF
		_room_index = rooms.size() - 1
		_commit_rooms("Построить комнату", rooms)
		_message("Комната готова. Проход появляется в общей стене.")
		return
	_room_index = Rooms.room_at(rooms, point)
	if _room_index < 0:
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])
		return
	if _tool in ["furnish", "pendant"]:
		var room: Dictionary = rooms[_room_index]
		var rect := Rect2(room.bounds)
		var location := point.snapped(Vector2.ONE * 0.25)
		if not rect.grow(-0.65).has_point(location):
			_message("Оставьте место у стены и прохода.")
			return
		for item in room.items:
			if item.tool == _tool and location.distance_to(rect.position + item.at) < 0.55:
				_message("В этом месте уже есть предмет.")
				return
		room.items.append({"tool": _tool, "variant": int(_choices.get(_tool, 0)), "at": location - rect.position})
		_commit_rooms("Разместить предмет" if _tool == "furnish" else "Повесить светильник", rooms)
		_message("Предмет закреплён на поверхности.")
	else:
		_refresh_cards()
		_message("Выберите вариант на нижней полке.")


func _choose_room_card(variant: int) -> void:
	var rooms := Rooms.read(_room_props)
	if _tool in ["floor", "ceiling"] and _room_index >= 0 and _room_index < rooms.size():
		var room: Dictionary = rooms[_room_index]
		if room[_tool] != variant:
			room[_tool] = variant
			_commit_rooms("Изменить покрытие пола" if _tool == "floor" else "Изменить отделку потолка", rooms)
			_message("Отделка комнаты изменена.")
		else:
			_refresh_cards()
	else:
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])


func _commit_rooms(action: String, rooms: Array) -> void:
	var previous := _room_props.get_node_or_null(NodePath(Rooms.NAME))
	_commit_facade(action, [{"parent": _room_props, "removed": previous, "added": Rooms.build(rooms)}])


func _draw_rooms(overlay: Control, camera: Camera3D) -> void:
	var rooms := Rooms.read(_room_props)
	var bounds := Rect2()
	var color := SELECTED
	if _tool == "room" and _room_first.is_finite() and _room_pointer.is_finite():
		var draft := Rooms.room_rect(_room_first, _room_pointer.snapped(Vector2.ONE))
		bounds = Rect2(draft)
		color = SELECTED if Rooms.validation(draft, rooms).is_empty() else Color("d97c69")
	else:
		var index := _room_index
		if index < 0 and _room_pointer.is_finite(): index = Rooms.room_at(rooms, _room_pointer)
		if index >= 0 and index < rooms.size(): bounds = Rect2(rooms[index].bounds)
	if not bounds.has_area(): return
	var y := Rooms.HEIGHT if _tool in ["ceiling", "pendant"] else 0.025
	var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end,
		Vector2(bounds.position.x, bounds.end.y), bounds.position]
	var points := PackedVector2Array()
	for corner: Vector2 in corners:
		var point := _room_props.to_global(Vector3(corner.x, y, corner.y))
		if camera.is_position_behind(point): return
		points.append(camera.unproject_position(point))
	overlay.draw_polyline(points, color, 2.0, true)


func _select_facade(hit: Dictionary) -> void:
	_facade_selection = {}
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall):
		_message(INSTRUCTIONS[_tool])
		_refresh_cards()
		return
	if _tool == "window" and (not hit.opening or Facade.Plot.placed_opening_kind(wall) != Facade.Plot.WALL_WINDOW):
		_message("Щёлкните по стеклу или в границах оконного проёма.")
		_refresh_cards()
		return
	_selected = str(wall.get_parent().get_meta(Site.HOUSE))
	_facade_selection = hit
	if _tool == "decor":
		if not _selected_wall_part_fits(wall, hit.local):
			_message("Выберите свободное место на стене рядом с проёмом.")
		else:
			var entry := _library_part(int(_choices.get("decor", 0)))
			var mount := Facade.make_lantern(hit.local, hit.side) if entry.is_empty() else Facade.make_wall_part(wall, hit.local, hit.side, entry.previewPath)
			if mount == null:
				_message("Шаблон не удалось разместить. Проверьте модель в «Ассетах».")
			else:
				_commit_facade("Разместить настенную деталь", [{"parent": wall, "added": mount}])
				_message("Деталь закреплена на стене.")
	else:
		_message("Выберите вариант на нижней полке.")
	_refresh_cards()


func _apply_facade_card(variant: int) -> void:
	var wall := _facade_selection.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree():
		_message(INSTRUCTIONS[_tool])
		return
	if _tool == "wall":
		var side: float = _facade_selection.side
		var finish := Facade.Plot.wall_finish(Facade.FINISH_COLORS[variant], 0, 1.0)
		var changes: Array[Dictionary] = []
		for piece in Facade.side_walls(wall):
			var layer := Facade.finish_surface(piece, side, finish)
			if layer != null:
				changes.append({"parent": piece, "added": layer, "removed": piece.get_node_or_null(NodePath(layer.name))})
		if not changes.is_empty():
			_commit_facade("Изменить отделку стороны стены", changes)
			_message("Отделка стороны стены изменена.")
		return
	var options := Facade.Plot.placed_opening_options(wall, 1.0)
	if options.is_empty(): return
	var entry := _library_part(variant)
	var insert: Node3D
	if entry.is_empty():
		options.top_shape = variant
		options.grid = 1 if variant == 0 else 2
	else:
		insert = Facade.make_window_insert(wall, entry.previewPath)
		if insert == null:
			_message("Размер окна из «Ассетов» не совпадает с выбранным проёмом.")
			return
		options.top_shape = 0
	var finish := Facade.Plot.window_wall_finish(wall)
	var next := Facade.Plot.remake_opening_wall(wall, options, finish.color, finish.finish, 1.0, insert)
	if next == null:
		if insert != null: insert.free()
		_message("Вариант не помещается в этот проём.")
		return
	var old_body := wall.get_node("Wall")
	var new_body := next.get_node("Wall")
	var changes: Array[Dictionary] = [{"parent": wall, "added": new_body, "removed": old_body}]
	for side in [1.0, -1.0]:
		var layer := wall.get_node_or_null(NodePath(Facade.finish_name(side))) as MeshInstance3D
		if layer != null:
			var updated := Facade.finish_surface(next, side, layer.material_override)
			if updated != null:
				changes.append({"parent": wall, "added": updated, "removed": layer})
	var metadata := [
		{"node": wall, "key": Facade.Plot.OPENING_META, "value": next.get_meta(Facade.Plot.OPENING_META, null)},
		{"node": wall, "key": Facade.Plot.INITIAL_FINISH_META, "value": next.get_meta(Facade.Plot.INITIAL_FINISH_META, null)},
	]
	next.remove_child(new_body)
	next.free()
	_commit_facade("Заменить окно", changes, metadata)
	_message("Выбранное окно заменено.")


func _edit_house_style(variant: int) -> void:
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	var styles: Dictionary = house.get_meta(Site.STYLES).duplicate()
	styles[_tool] = variant
	var metadata := [{"node": house, "key": Site.STYLES, "value": styles}]
	if _tool == "door":
		var materials := []
		var finish := Facade.Plot.wall_finish(Site.DOOR_COLORS[variant], 0, 1.0)
		for wall in house.get_children():
			for part in Facade.Plot.finish_parts(wall, Facade.Plot.FINISH_DOOR):
				materials.append({"node": part, "material": finish})
		_commit_facade("Изменить цвет двери", [], metadata, materials)
		return
	var plan := _site.read_plan()
	var lot: Dictionary = plan.regions[plan.index_of(_selected)]
	var output := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles)
	if output.has("error"):
		_message(output.error)
		return
	var preview: Node3D = output.node
	var roof := preview.get_node("PlotRoof") as Node3D
	preview.remove_child(roof)
	preview.free()
	_commit_facade("Заменить крышу", [{"parent": house, "added": roof, "removed": house.get_node("PlotRoof")}], metadata)


func _commit_facade(label: String, changes: Array[Dictionary], metadata: Array = [], materials: Array = []) -> void:
	var history := _plugin.get_undo_redo()
	history.create_action(label, UndoRedo.MERGE_DISABLE, _scene)
	for change in changes:
		var added: Node = change.added
		var removed: Node = change.get("removed")
		history.add_do_method(self, "_swap_facade_node", _scene, change.parent, removed, added)
		history.add_undo_method(self, "_swap_facade_node", _scene, change.parent, added, removed)
		if added != null: history.add_do_reference(added)
		if removed != null: history.add_undo_reference(removed)
	for item in metadata:
		var key: StringName = item.key
		var node: Node = item.node
		history.add_do_method(node, "set_meta", key, item.value)
		history.add_undo_method(node, "set_meta", key, node.get_meta(key) if node.has_meta(key) else null)
	for item in materials:
		history.add_do_property(item.node, &"material_override", item.material)
		history.add_undo_property(item.node, &"material_override", item.node.material_override)
	history.add_do_method(self, "_refresh_facade_view")
	history.add_undo_method(self, "_refresh_facade_view")
	history.commit_action()


func _swap_facade_node(scene: Node, parent: Node, removed: Node, added: Node3D) -> void:
	if removed != null: parent.remove_child(removed)
	if added != null: Facade.Plot.attach(scene, parent, added)


func _refresh_facade_view() -> void:
	if _active:
		_refresh_cards()
		_plugin.update_overlays()


func _build_parallel() -> void:
	var style := int(_choices.get("parallel", 0))
	var width := 6.0 if style >= Site.ROAD_SURFACES.size() else 3.0
	var gap := _parallel_gap.value
	var layout := Site.Math.parallel_roads(_path_points, width, gap, _site.extent)
	if layout.has("error"):
		_message(layout.error)
		return
	var plan := _site.read_plan()
	for road: Dictionary in layout.roads:
		for lot: Dictionary in plan.regions:
			if lot.kind == "construction" and _road_crosses_lot(road, lot, plan.regions):
				_message("Одна из улиц пересекает участок «%s»." % lot.name)
				return

	var changes: Array[Dictionary] = []
	var changed := {}
	var error := ""
	for road: Dictionary in layout.roads:
		var id := _next_id(plan, "road")
		var built := _site.make_road(id, road.points_m, style, {}, road.corner_radii_m)
		if built.has("error"):
			error = "Улица %d. %s" % [changes.size() + 1, built.error]
			break
		if changes.is_empty():
			built.region.bank_guide = {
				"points_m": layout.center.points_m.duplicate(),
				"corner_radii_m": layout.center.corner_radii_m.duplicate(),
				"gap_m": gap,
			}
		plan.regions.append(built.region)
		changed[id] = built.region
		changes.append({"parent": _site.props, "added": built.node})
	if error.is_empty():
		plan.upgrade_local_layers()
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	if not error.is_empty():
		for change in changes: change.added.free()
		_message(error)
		return
	_commit_road_plan("Проложить две параллельные улицы", plan, changed, changes)
	_reset_pointer()
	_refresh_cards()
	_message("Две улицы готовы. Каждую можно править через «Точки дороги».")


func _commit_road_plan(label: String, plan: Resource, changed: Dictionary, changes: Array[Dictionary]) -> void:
	_stage_road_medians(plan, changed, changes)
	_commit_facade(label, changes, [
		{"node": _site.map, "key": Site.Plan.META, "value": plan},
		{"node": _site.map, "key": Site.ORIGIN, "value": _site.origin},
	])


func _build_road(points: PackedVector2Array, id := "", join := {}, moving_point := false,
		radii := PackedFloat32Array()) -> void:
	var plan := _site.read_plan()
	var old_regions: Array = plan.regions.duplicate(true)
	var index: int = plan.index_of(id) if not id.is_empty() else -1
	if index < 0:
		id = _next_id(plan, "road")
	elif join.is_empty():
		join = plan.regions[index].get("road_end_join", plan.regions[index].get("road_join", {}))
	var loop: bool = _tool == "ring" or (index >= 0 and plan.regions[index].get("closed_loop", false))
	var host := {}
	if not join.is_empty():
		var host_index: int = plan.index_of(join.host)
		if host_index < 0:
			_message("Главная дорога больше недоступна.")
			return
		host = plan.regions[host_index]
		if not join.has("end"):
			var direction_error := Site.Math.road_branch_error(host, join.fraction, points, _opposite_points(plan, join))
			if not direction_error.is_empty():
				_message(direction_error)
				return
	var editing_corner := _tool == "road_points" and not radii.is_empty()
	var style := _site.road_style(plan.regions[index]) if moving_point or editing_corner else int(_choices.get(_tool, 0))
	if radii.is_empty() and index >= 0: radii = Site.Math.road_radii(plan.regions[index])
	var output := {}
	if index >= 0 and plan.regions[index].has("wall_join"):
		if moving_point:
			_message("Эта дорога следует за подпорной стеной. Для продолжения добавьте отдельный отрезок.")
			return
		var binding: Dictionary = plan.regions[index].wall_join
		var wall := _site.find_piece(Site.WALL_ID, binding.host)
		if wall == null:
			_message("Подпорная стена для дороги отсутствует.")
			return
		output = Grade.road_along_wall(_site, wall, id, style, binding)
	else:
		output = _site.make_road(id, points, style, join, radii, host, loop)
	if output.has("error"):
		_message(output.error)
		return
	if index >= 0:
		if plan.regions[index].has("bank_guide"): output.region.bank_guide = plan.regions[index].bank_guide
		plan.regions[index] = output.region
	else:
		plan.regions.append(output.region)
	var changes: Array[Dictionary] = [{"parent": _site.props, "added": output.node, "removed": _site.find_piece(Site.ROAD, id)}]
	var changed_roads := {id: output.region}
	var error := _update_road_dependents(plan, old_regions, changed_roads, changes) if index >= 0 else ""
	if index < 0 and (loop or join.has("end") or join.has("opposite")):
		for lot: Dictionary in plan.regions:
			if lot.kind == "construction" and _road_crosses_lot(output.region, lot, plan.regions):
				error = "Новая улица пересекает участок «%s»." % lot.name
				break
	if error.is_empty():
		plan.upgrade_local_layers()
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	if not error.is_empty():
		for change in changes: change.added.free()
		_message(error)
		return
	var action := "Построить кольцо" if loop else ("Собрать перекрёсток" if index < 0 and join.has("opposite") else "Проложить улицу")
	if _tool == "road_points":
		action = "Изменить угол дороги" if editing_corner else ("Сдвинуть точку дороги" if moving_point else "Изменить профиль дороги")
	_commit_road_plan(action, plan, changed_roads, changes)
	var corner := _corner_index
	_reset_pointer()
	_corner_index = corner
	_selected = id
	_refresh_cards()
	if _tool == "road_points":
		_message("Дорога, примыкания и подходы обновлены.")
	else:
		_message("Перекрёсток готов." if join.has("opposite") else "Улица готова. «Участок» ориентирует дом по её краю.")


func _update_road_dependents(plan: Resource, previous: Array, changed: Dictionary,
		changes: Array[Dictionary]) -> String:
	# Hosts precede their connections in the plan, so one pass follows a whole chain.
	for index in plan.regions.size():
		var branch: Dictionary = plan.regions[index]
		var join: Dictionary = branch.get("road_end_join", branch.get("road_join", {})).duplicate()
		var host_id: String = join.get("host", "")
		var source_id: String = join.get("opposite", "")
		if not changed.has(host_id) and not changed.has(source_id): continue
		var host: Dictionary = plan.regions[plan.index_of(host_id)]
		var points: PackedVector2Array = branch.points_m.duplicate()
		if join.has("end"):
			points[0] = host.points_m[0 if join.end == 0 else -1]
		else:
			if source_id.is_empty():
				if host.get("closed_loop", false):
					points[0] = Site.Math.road_branch_frame(host, join.fraction).origin
				else:
					var anchor := Site.Math.road_branch_anchor(host, points[0], false)
					if anchor.is_empty(): return "После правки не помещается существующее примыкание."
					points[0] = anchor.point
					join.fraction = anchor.fraction
			else:
				var source: Dictionary = plan.regions[plan.index_of(source_id)]
				points[0] = source.points_m[0]
				join.fraction = source.road_join.fraction
			var error := Site.Math.road_branch_error(host, join.fraction, points, _opposite_points(plan, join))
			if not error.is_empty(): return error
		var built := _site.make_road(branch.id, points, _site.road_style(branch), join, Site.Math.road_radii(branch), host,
			branch.get("closed_loop", false))
		if built.has("error"): return str(built.error)
		plan.regions[index] = built.region
		changed[branch.id] = built.region
		changes.append({"parent": _site.props, "added": built.node, "removed": _site.find_piece(Site.ROAD, branch.id)})
	for lot: Dictionary in plan.regions:
		if lot.get("kind") != "construction": continue
		var old_road := _site.road_for_lot(previous, lot)
		if not changed.has(old_road.get("id", "")): continue
		var road: Dictionary = changed[old_road.id]
		if _road_crosses_lot(road, lot, plan.regions):
			return "Улица пересекает участок «%s»." % lot.name
		var fence := _site.find_piece(Site.LOT_FENCE, lot.id)
		if fence != null:
			var rebuilt := _site.make_lot_fence(lot, road)
			if rebuilt.has("error"):
				return "После правки улицы не помещается ограда участка «%s»." % lot.name
			changes.append({"parent": _site.props, "added": rebuilt.node, "removed": fence})
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house == null: continue
		var approach := _site.build_approach(house, road)
		if approach == null: return "После правки к дому «%s» не помещается подход." % house.name
		changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
	return Grade.stage_moved_bridges(_site, previous, changed, changes)


func _stage_road_medians(plan: Resource, changed: Dictionary, changes: Array[Dictionary]) -> void:
	var replacements := {}
	for change in changes:
		var node: Node3D = change.added
		if node.has_meta(Site.ROAD): replacements[node.get_meta(Site.ROAD)] = node
	var affected := changed.duplicate()
	for road: Dictionary in changed.values():
		var host: String = road.get("road_join", {}).get("host", "")
		if not host.is_empty() and not affected.has(host):
			var index: int = plan.index_of(host)
			if index >= 0: affected[host] = plan.regions[index]
	for id in affected:
		var replaced := replacements.has(id)
		var node := (replacements[id] if replaced else _site.find_piece(Site.ROAD, id)) as MeshInstance3D
		if node == null: continue
		var median := _site.make_median(node, affected[id], plan.regions)
		if replaced:
			if median != null: node.add_child(median)
		else:
			var previous := node.get_node_or_null(NodePath(Site.MEDIAN))
			if median != null or previous != null:
				changes.append({"parent": node, "added": median, "removed": previous})


func _road_crosses_lot(road: Dictionary, lot: Dictionary, regions: Array) -> bool:
	var curve := Site.Math.road_curve(road)
	var footprint := Site.Math.plan_controls(lot)
	if road.get("closed_loop", false):
		var outline := curve.get_baked_points().slice(0, -1)
		var half := float(road.parameters.width_m) * 0.5
		var outside := Geometry2D.offset_polygon(outline, half)
		var inside := Geometry2D.offset_polygon(outline, -half)
		return not outside.is_empty() and not Geometry2D.intersect_polygons(footprint, outside[0]).is_empty() \
			and (inside.is_empty() or not Geometry2D.clip_polygons(footprint, inside[0]).is_empty())
	var profile := Site.Math.road_attachment_profile(road, regions)
	if not profile.is_empty():
		return not Geometry2D.intersect_polygons(footprint, Site.Math.road_end_outline(road, curve, profile)).is_empty()
	var join_style := Geometry2D.JOIN_MITER if road.has("corner_radii_m") else Geometry2D.JOIN_ROUND
	for surface in Geometry2D.offset_polyline(curve.get_baked_points(), float(road.parameters.width_m) * 0.5,
			join_style, Geometry2D.END_BUTT):
		if not Geometry2D.intersect_polygons(footprint, surface).is_empty(): return true
	return false


func _build_house(id: String, styles: Dictionary) -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(id)
	if index < 0: return
	var lot: Dictionary = plan.regions[index]
	var output := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles)
	if output.has("error"):
		_message(output.error)
		return
	if _commit("Собрать фасад дома", plan, output.node, _site.find_piece(Site.HOUSE, id)):
		_message("Дом собран. Выберите категорию слева, чтобы поменять детали.")


func _next_id(plan: Resource, prefix: String) -> String:
	var index := 1
	while plan.index_of("%s_%d" % [prefix, index]) >= 0: index += 1
	return "%s_%d" % [prefix, index]


func _commit(label: String, plan: Resource, added: Node3D = null, removed: Node3D = null) -> bool:
	plan.upgrade_local_layers()
	var errors: Array[String] = plan.validation_errors(_site.extent)
	if not errors.is_empty():
		if added != null: added.free()
		_message(errors[0])
		return false
	var undo := _plugin.get_undo_redo()
	var map := _site.map
	var before: Resource = Site.Plan.read(map)
	var origin: Vector2 = _site.origin
	var old_origin: Variant = map.get_meta(Site.ORIGIN) if map.has_meta(Site.ORIGIN) else null
	undo.create_action(label, UndoRedo.MERGE_DISABLE, _scene)
	undo.add_do_method(self, "_apply", _scene, map, plan, origin, added, removed)
	undo.add_undo_method(self, "_apply", _scene, map, before, old_origin, removed, added)
	if added != null: undo.add_do_reference(added)
	if removed != null: undo.add_undo_reference(removed)
	undo.commit_action()
	return true


func _apply(scene: Node, map: EmberMapLoader, plan: Resource, origin: Variant, added: Node3D, removed: Node3D) -> void:
	if not is_instance_valid(map) or not is_instance_valid(scene): return
	var props := map.get_node("Props")
	if is_instance_valid(removed): props.remove_child(removed)
	if is_instance_valid(added):
		props.add_child(added, true)
		_own_branch(added, scene)
	map.set_meta(Site.Plan.META, plan)
	map.set_meta(Site.ORIGIN, origin)
	if _active and scene == _scene:
		_refresh_cards()
		_plugin.update_overlays()


func _own_branch(node: Node, scene: Node) -> void:
	node.owner = scene
	for child in node.get_children(): _own_branch(child, scene)


func draw(overlay: Control) -> void:
	if not _active: return
	var camera := _camera
	if not is_instance_valid(camera):
		var viewport := EditorInterface.get_editor_viewport_3d(0)
		if viewport != null: camera = viewport.get_camera_3d()
	if not is_instance_valid(camera): return
	if _room_props != null:
		_draw_rooms(overlay, camera)
		return
	if _mode == 1 and _tool in FACADE_TOOLS:
		_draw_facade_target(overlay, camera)
		return
	if _tool == "road_points":
		_draw_road_points(overlay, camera)
		return
	if _tool in TERRACE_TOOLS:
		_draw_terrace(overlay, camera)
		return
	if _tool == "wall_road":
		if not _pointer.is_finite(): return
		var wall := _wall_at(_pointer)
		if wall == null: return
		var preview := Grade.wall_alignment(_site, wall, int(_choices.get("wall_road",0)))
		if not preview.has("error"):
			_segment(overlay, camera, preview.points[0], preview.points[1], OUTLINE)
			_segment(overlay, camera, preview.edge[0], preview.edge[1], SELECTED)
		return
	if _tool == "river":
		_draw_river(overlay, camera)
		return
	for region: Dictionary in _site.read_plan().regions:
		if region.kind == "construction":
			_outline(overlay, camera, Site.Math.plan_controls(region), SELECTED if region.id == _selected else OUTLINE)
	if _tool == "quarter":
		_draw_quarter(overlay, camera)
		return
	if not _lot_preview.is_empty():
		_outline(overlay, camera, Site.Math.plan_controls(_lot_preview), SELECTED)
	if _tool == "parallel":
		_draw_parallel(overlay, camera)
		return
	var hint := _join_hint(Site.Plan.read(_site.map)) if _tool in ["curve", "branch"] else {}
	if _tool in PATH_TOOLS:
		var road := _draft_road()
		if not road.is_empty():
			var profile := hint if _path_join.has("end") else {}
			var valid := profile.is_empty() or Site.Math.road_end_error(profile, road.points_m, road.parameters.width_m).is_empty()
			if _tool == "ring":
				var endpoint: Dictionary = road.endpoint
				valid = not endpoint.get("occupied", false) and Site.Math.road_ring_error(road, _site.extent).is_empty()
				if not endpoint.is_empty():
					_draw_join_hint(overlay, camera, Site.Math.road_end_profile(endpoint.road, endpoint.end))
			if hint.has("direction"):
				var direction: Vector2 = hint.direction
				valid = direction.dot(road.points_m[1] - road.points_m[0]) > 0.0
			_draw_road_line(overlay, camera, road, SELECTED if valid else Color("f18b78"), _tool in ROAD_TOOLS, profile)
			_draw_grade_warnings(overlay, camera)
	_draw_join_hint(overlay, camera, hint)


func _draw_river(overlay: Control, camera: Camera3D) -> void:
	if _river_preview.has("outline"):
		var color := Color("8ce1e8") if not _river_preview.has("error") else Color("f18b78")
		_draw_river_outline(overlay, camera, _river_preview, color)
		for branch: Dictionary in _river_preview.get("branches", []):
			_draw_river_outline(overlay, camera, branch, color)
	for index in _path_points.size():
		var point := _path_points[index] + _site.origin
		var at := Vector3(point.x, _river_settings.source_m, point.y)
		if _river_preview.has("axis"):
			at.y = Watercourse.level_at(_river_preview, _river_preview.axis.get_closest_offset(_path_points[index]))
		if at.is_finite() and not camera.is_position_behind(at):
			overlay.draw_circle(camera.unproject_position(at), 6.0 if index == _river_point else 4.0, SELECTED)
	if not _river_cursor_join.is_empty():
		var point: Vector2 = _river_cursor_join.point + _site.origin
		var at := Vector3(point.x, _river_cursor_join.level, point.y)
		if not camera.is_position_behind(at):
			overlay.draw_circle(camera.unproject_position(at), 7.0, Color("8ce1e8"), false, 2.0, true)


func _draw_river_outline(overlay: Control, camera: Camera3D, profile: Dictionary, color: Color) -> void:
	var outline: PackedVector2Array = profile.outline
	var axis: Curve2D = profile.axis
	for index in outline.size():
		var a := outline[index]
		var b := outline[(index + 1) % outline.size()]
		var world_a := a + _site.origin
		var world_b := b + _site.origin
		var start := Vector3(world_a.x, Watercourse.level_at(profile, axis.get_closest_offset(a)), world_a.y)
		var finish := Vector3(world_b.x, Watercourse.level_at(profile, axis.get_closest_offset(b)), world_b.y)
		if not camera.is_position_behind(start) and not camera.is_position_behind(finish):
			overlay.draw_line(camera.unproject_position(start), camera.unproject_position(finish), color, 2.0, true)


func _draw_terrace(overlay: Control, camera: Camera3D) -> void:
	var profile := _terrace_preview
	var stair := _selected_turn_stair() if _tool == "stairs" else {}
	if _stair_drag < 0 and is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree():
		profile = _terrace_selected.get_meta(Site.TERRACE)
	var edge: PackedVector3Array = profile.get("edge", PackedVector3Array())
	if not stair.is_empty():
		var points: PackedVector2Array = _stair_points if _stair_drag >= 0 else stair.points
		var color := Color("f18b78") if profile.has("error") else SELECTED
		if profile.has("error"):
			_segment(overlay, camera, points[0], points[1], color)
			_segment(overlay, camera, points[1], points[2], color)
		_draw_stair_handles(overlay, camera, points, color)
	if edge.is_empty():
		if not _path_points.is_empty() and _pointer.is_finite():
			if _path_points.size() == 2:
				_segment(overlay, camera, _path_points[0], _path_points[1], SELECTED)
			_segment(overlay, camera, _path_points[-1], _pointer, Color("f18b78"))
		return
	var variant := int(profile.get("variant", _choices.get(_tool, 0)))
	if profile.has("flights"):
		for flight: Dictionary in profile.flights:
			_draw_stair_flight(overlay, camera, flight.edge, flight.bottoms.size(), flight.width)
		var outline: PackedVector3Array = profile.landing
		for index in outline.size():
			_terrace_line(overlay, camera, outline[index], outline[(index + 1) % outline.size()])
		return
	if _tool == "stairs":
		_draw_stair_flight(overlay, camera, edge, profile.bottoms.size(), Site.TERRACE_WIDTHS[_tool][variant])
		return
	var span := edge[-1] - edge[0]
	span.y = 0.0
	var side := span.normalized().cross(Vector3.UP) * float(Site.TERRACE_WIDTHS[_tool][variant]) * 0.5
	for index in range(edge.size() - 1):
		_terrace_line(overlay, camera, edge[index] - side, edge[index + 1] - side)
		_terrace_line(overlay, camera, edge[index] + side, edge[index + 1] + side)
	_terrace_line(overlay, camera, edge[-1] - side, edge[-1] + side)


func _draw_stair_handles(overlay: Control, camera: Camera3D, points: PackedVector2Array, color: Color) -> void:
	for index in points.size():
		var at := _site.global_surface(points[index]) + Vector3.UP * 0.12
		if not at.is_finite() or camera.is_position_behind(at): continue
		var pixel := camera.unproject_position(at)
		var radius := 8.0 if index == 1 or index == _stair_drag else 6.0
		overlay.draw_circle(pixel, radius + 2.0, Color("24312b"), true, -1.0, true)
		overlay.draw_circle(pixel, radius, color if index == 1 or index == _stair_drag else Color("e5efe7"), true, -1.0, true)


func _draw_stair_flight(overlay: Control, camera: Camera3D, edge: PackedVector3Array, count: int, width: float) -> void:
	var span := edge[1] - edge[0]
	var rise := span.y / count
	span.y = 0.0
	var stride := span / count
	var side := span.normalized().cross(Vector3.UP) * width * 0.5
	for index in count:
		var front := edge[0] + stride * index + Vector3.UP * rise * (index + 1)
		var back := front + stride
		_terrace_line(overlay, camera, front - side, front + side)
		for sign in [-1.0, 1.0]:
			var offset := side * float(sign)
			_terrace_line(overlay, camera, front + offset - Vector3.UP * rise, front + offset)
			_terrace_line(overlay, camera, front + offset, back + offset)
	_terrace_line(overlay, camera, edge[-1] - side, edge[-1] + side)


func _terrace_line(overlay: Control, camera: Camera3D, first: Vector3, last: Vector3) -> void:
	var a := _site.props.to_global(first + Vector3.UP * 0.05)
	var b := _site.props.to_global(last + Vector3.UP * 0.05)
	if not camera.is_position_behind(a) and not camera.is_position_behind(b):
		overlay.draw_line(camera.unproject_position(a), camera.unproject_position(b), SELECTED, 2.0, true)


func _draw_parallel(overlay: Control, camera: Camera3D) -> void:
	if _parallel_layout.has("error"):
		var draft := _draft_road()
		if not draft.is_empty():
			var points: PackedVector2Array = draft.points_m
			for index in range(1, points.size()):
				_segment(overlay, camera, points[index - 1], points[index], Color("f18b78"))
		return
	if _parallel_layout.is_empty(): return
	_draw_road_line(overlay, camera, _parallel_layout.center, OUTLINE, false)
	for bank: Dictionary in _parallel_layout.roads:
		_draw_road_line(overlay, camera, bank, SELECTED, true)
	_draw_grade_warnings(overlay, camera)


func _draw_facade_target(overlay: Control, camera: Camera3D) -> void:
	var hit := _facade_hover if _tool == "decor" or _facade_selection.is_empty() else _facade_selection
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var local: Vector3 = hit.local
	if _tool == "decor":
		var mark := wall.to_global(local)
		if not camera.is_position_behind(mark):
			var color := SELECTED if _selected_wall_part_fits(wall, local) else Color("d97c69")
			overlay.draw_circle(camera.unproject_position(mark), 5.0, color, true, -1.0, true)
		return
	var rect := Rect2(0, 0, Facade.Plot.wall_end(wall), Facade.Plot.WALL_HEIGHT_M)
	if _tool == "window":
		if not hit.opening or Facade.Plot.placed_opening_kind(wall) != Facade.Plot.WALL_WINDOW: return
		rect = Facade.opening_rect(wall)
	else:
		for piece in Facade.side_walls(wall):
			var x := wall.to_local(piece.global_position).x
			rect = rect.merge(Rect2(x, 0, Facade.Plot.wall_end(piece), rect.size.y))
	var points := PackedVector2Array()
	var z: float = hit.side * (Facade.Plot.wall_depth(wall) * 0.5 + 0.025)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var point := wall.to_global(Vector3(corner.x, corner.y, z))
		if camera.is_position_behind(point): return
		points.append(camera.unproject_position(point))
	points.append(points[0])
	overlay.draw_polyline(points, SELECTED if hit == _facade_selection else OUTLINE, 2.0, true)


func _outline(overlay: Control, camera: Camera3D, points: PackedVector2Array, color: Color) -> void:
	for index in points.size():
		_segment(overlay, camera, points[index], points[(index + 1) % points.size()], color)


func _segment(overlay: Control, camera: Camera3D, first: Vector2, last: Vector2, color: Color) -> void:
	var a := _site.global_surface(first)
	var b := _site.global_surface(last)
	if not a.is_finite() or not b.is_finite() or camera.is_position_behind(a) or camera.is_position_behind(b): return
	overlay.draw_line(camera.unproject_position(a + Vector3.UP * 0.10),
		camera.unproject_position(b + Vector3.UP * 0.10), color, 2.0, true)
