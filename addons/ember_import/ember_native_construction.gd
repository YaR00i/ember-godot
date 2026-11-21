@tool
extends Node

const Site = preload("res://addons/ember_import/ember_native_construction_site.gd")
const HouseMeshes = preload("res://addons/ember_import/ember_house_mesh_edits.gd")
const Levels = preload("res://addons/ember_import/ember_native_level.gd")
const Grade = preload("res://addons/ember_import/ember_native_grade_links.gd")
const RoadFinish = preload("res://scripts/ember_native_road_finish.gd")
const Roadside = preload("res://addons/ember_import/ember_native_roadside.gd")
const HedgePath = preload("res://scripts/ember_hedge_path.gd")
const Watercourse = preload("res://addons/ember_import/ember_native_watercourse.gd")
const Canal = preload("res://addons/ember_import/ember_native_canal.gd")
const Rooms = preload("res://addons/ember_import/ember_native_rooms.gd")
const RoomFurnisher = preload("res://addons/ember_import/ember_room_furnisher.gd")
const FurnishCatalog = preload("res://addons/ember_import/ember_room_furnish_catalog.gd")
const FurnishPicker = preload("res://addons/ember_import/ember_visual_library_picker.gd")
const Facade = preload("res://addons/ember_import/ember_native_facade.gd")
const ObjectBrush = preload("res://addons/ember_import/ember_voxel_object_brush.gd")
const WorkshopTheme = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const TraversalRoute = preload("res://scripts/ember_traversal_route.gd")
const SurfaceCursor = preload("res://addons/ember_import/ember_construction_cursor.gd")
const TRAVERSAL_TYPES := ["route_cable", "route_vine", "route_pipe", "route_ice"]
const ROAD_TOOLS := ["road", "curve", "parallel", "road_points", "branch", "ring"]
const PATH_TOOLS := ["road", "curve", "parallel", "branch", "ring"]
const TERRACE_TOOLS := ["retaining_wall", "stairs"]
const MAP_TOOL_GROUPS := [
	["Дорога", "Path3D", ["road", "curve", "road_points", "branch", "ring", "parallel", "bridge", "roadside"]],
	["Участки", "GridMap", ["lot", "quarter", "lot_fence", "hedge"]],
	["Уровни и склоны", "PlaneMesh", ["level", "retaining_wall", "wall_road", "stairs"]],
	["Вода", "MeshInstance3D", ["river", "water_level"]],
]
const FREE_MAP_TOOLS := ["road", "curve", "branch", "ring", "parallel", "road_points",
	"river", "hedge", "stairs", "retaining_wall"]
const QUAY_POINTER_TOOLS := ["level", "bridge", "road", "curve", "road_points", "branch",
	"stairs", "lot", "quarter", "house", "contour", "open_contour", "lot_fence", "approach"]
const ROAD_CARDS := ["Брусчатка", "Каменные плиты", "Две полосы · брусчатка", "Две полосы · плиты"]

const TOOLS := {
	"traversal": ["Трассы", "Path3D"],
	"select": ["Выбор", "ToolSelect"],
	"select_inside": ["Выбрать дом", "ToolSelect"],
	"road": ["Прямая", "Path3D"],
	"curve": ["По точкам", "Curve3D"],
	"ring": ["Кольцо", "Curve3D"],
	"parallel": ["Параллельные", "Path3D"],
	"road_points": ["Точки дороги", "ToolMove"],
	"branch": ["Примыкание", "Curve3D"],
	"bridge": ["Мост", "CSGBox3D"],
	"river": ["Река", "Path3D"],
	"water_level": ["Уровень озера или моря", "PlaneMesh"],
	"level": ["Выровнять площадку", "PlaneMesh"],
	"retaining_wall": ["Подпорная стена", "CSGBox3D"],
	"wall_road": ["Улица вдоль стены", "Path3D"],
	"stairs": ["Лестница", "Curve3D"],
	"lot": ["Участок", "GridMap"],
	"lot_fence": ["Ограда", "MeshInstance3D"],
	"hedge": ["Изгородь", "Path3D"],
	"roadside": ["Вдоль улицы", "Path3D"],
	"quarter": ["Разбить вдоль улицы", "GridMap"],
	"house": ["Поставить дом", "CSGBox3D"],
	"contour": ["Контур дома", "GridMap"],
	"open_contour": ["Стены и ограды", "Path3D"],
	"wall": ["Стены", "StandardMaterial3D"],
	"window": ["Окна", "Window"],
	"door": ["Двери", "MeshInstance3D"],
	"balcony": ["Балкон", "MeshInstance3D"],
	"roof": ["Крыша", "CSGPolygon3D"],
	"decor": ["На стену", "OmniLight3D"],
	"approach": ["Подход", "Curve3D"],
	"room": ["Комнаты", "CSGBox3D"],
	"room_contour": ["Комната по точкам", "GridMap"],
	"room_template": ["Шаблоны комнат", "PackedScene"],
	"room_furnish_plan": ["Обставить комнату", "MeshInstance3D"],
	"room_platform": ["Площадка по точкам", "PlaneMesh"],
	"room_platform_rail": ["Ограждение площадки", "MeshInstance3D"],
	"room_split": ["Разделить комнату", "ToolAddNode"],
	"room_wall": ["Общая стена", "ToolMove"],
	"room_balcony": ["Выход на балкон", "MeshInstance3D"],
	"room_basement_entry": ["Выход на улицу", "PackedScene"],
	"basement_entry": ["Люк цоколя", "PackedScene"],
	"room_finish": ["Отделка стен", "Material"],
	"room_decor": ["На стену", "MeshInstance3D"],
	"room_window": ["Свет из окна", "SpotLight3D"],
	"room_stair": ["Межэтажная лестница", "Curve3D"],
	"room_passage": ["Проход", "MeshInstance3D"],
	"floor": ["Пол", "GridMap"],
	"ceiling": ["Потолок", "PlaneMesh"],
	"furnish": ["На пол", "MeshInstance3D"],
	"pendant": ["На потолок", "OmniLight3D"],
	"room_surface": ["На мебель", "MeshInstance3D"],
}
const CARDS := {
	"traversal": ["Канат", "Лиана", "Труба", "Ледяной спуск"],
	"road": ROAD_CARDS,
	"curve": ROAD_CARDS,
	"ring": ROAD_CARDS,
	"parallel": ROAD_CARDS,
	"road_points": ["Брусчатка", "Каменные плиты"],
	"branch": ROAD_CARDS,
	"bridge": ["Деревянный", "Каменный", "Разрушенный"],
	"retaining_wall": ["Кладка · 0,8 м", "Кладка · 1,4 м"],
	"wall_road": ROAD_CARDS,
	"stairs": ["Прямая · 1,6 м", "Прямая · 2,4 м", "С поворотом · 1,6 м", "С поворотом · 2,4 м"],
	"lot": ["Узкий · 6 × 7 м", "Широкий · 9 × 8 м", "Свои размеры"],
	"lot_fence": ["Дощатый забор", "Реечный забор", "Каменная ограда", "Убрать ограду"],
	"quarter": ["Узкие · 6 × 7 м", "Широкие · 9 × 8 м", "Свои размеры"],
	"house": ["Узкий · 1 этаж", "Широкий · 2 этажа", "Свои размеры"],
	"contour": ["Сетка · 1 м", "Сетка · 25 см"],
	"open_contour": ["Сетка · 1 м", "Сетка · 25 см"],
	"wall": ["Светлая штукатурка", "Тёплая терракота", "Серо-зелёная"],
	"window": ["Прямоугольное", "Арочное", "Треугольное"],
	"door": ["Тёплое дерево", "Сине-зелёная"],
	"roof": Site.ROOF_TINTS,
	"decor": ["Настенный фонарь"],
	"room_contour": ["Сетка · 1 м", "Сетка · 25 см"],
	"room_platform": ["Сетка · 1 м", "Сетка · 25 см"],
	"room_platform_rail": Rooms.STAIR_GUARD_STYLES,
	"room_finish": Rooms.WALL_FINISHES,
	"floor": ["Доски", "Камень"],
	"ceiling": ["Светлая штукатурка", "Серо-бежевая"],
	"furnish": ["Скамья", "Сундук", "Стол", "Кровать", "Кухонная тумба", "Деревянный стул", "Столик", "Шкаф", "Буфет",
		"Каменная печь", "Дровница", "Табурет", "Корзина", "Комод", "Большой стол", "Ковёр"],
	"room_decor": ["Полка"],
	"room_surface": ["Тарелка"],
	"pendant": ["Тёплый фонарь", "Широкий плафон"],
}
const INSTRUCTIONS := {
	"traversal": "Укажите начало и конец на поверхности. Shift + щелчок выбирает готовую трассу.",
	"select": "Щёлкните по объекту застройки. Варианты и действия появятся снизу.",
	"select_inside": "Щёлкните по фасаду дома, у которого комнаты находятся в этой сцене.",
	"road": "Начните на земле или на свободном конце улицы, затем поставьте вторую точку.",
	"curve": "Поставьте точки улицы · Enter строит. Щелчок по концу готовой улицы продолжает её.",
	"ring": "Укажите центр площади и край кольца. Свободный конец улицы можно выбрать как точку стыка.",
	"parallel": "Поставьте точки по середине коридора · Enter строит обе улицы · Esc отменяет.",
	"road_points": "Выберите улицу в 3D. Тяните кружок для правки точки или ромб для переноса перекрёстка.",
	"branch": "Выберите главную улицу, затем поставьте точки. Щелчок по другой улице стыкует конец. Enter строит.",
	"bridge": "Выберите два сухих въезда или включите «Причал». Shift + щелчок по настилу открывает его профиль.",
	"river": "Начните на земле или у берега озера. Щёлкните по реке или каналу, чтобы состыковать устье. Enter применяет, Shift + щелчок выбирает русло.",
	"water_level": "Выберите поверхность моря или озера. Задайте высоту и проверьте подсвеченные стыки.",
	"level": "Поставьте углы на поверхности. Первый угол задаёт высоту. Shift + щелчок выбирает готовую площадку.",
	"retaining_wall": "Поставьте две точки вдоль уступа. Shift + щелчок по готовой стене выбирает её для обновления.",
	"wall_road": "Выберите покрытие и щёлкните по верху подпорной стены. Край улицы встанет с высокой стороны.",
	"stairs": "Поставьте два конца, а для поворота ещё и площадку между ними. Shift + щелчок выбирает лестницу для правки.",
	"lot": "Щёлкните рядом с улицей, чтобы создать участок, или внутри готового участка, чтобы изменить его.",
	"lot_fence": "Выбери секции и вход, затем щёлкни по участку. Вход будет со стороны улицы.",
	"hedge": "ЛКМ ставит точки изгороди · Enter строит · Backspace убирает точку · Esc отменяет.",
	"roadside": "Щёлкните по нужной половине улицы или краю участка. Shift + щелчок по готовому ряду открывает его для правки.",
	"quarter": "Выберите сторону внизу и щёлкните по дороге, чтобы увидеть свободные места.",
	"house": "Выберите дом и щёлкните внутри участка.",
	"open_contour": "ЛКМ ставит точки · Enter строит · Backspace убирает точку · Shift + ЛКМ выбирает готовую линию.",
	"contour": "Выберите участок · ЛКМ ставит углы · щелчок по первому углу замыкает · Backspace убирает точку · Esc сбрасывает.",
	"wall": "Выберите сторону стены в 3D, затем карточку отделки.",
	"window": "Щёлкните по окну для правки или по свободной стене для установки.",
	"door": "Выберите дверь или место на стене. На верхнем этаже нужен балкон.",
	"balcony": "Щёлкни по наружной стене второго этажа. Ширина, вылет и перила доступны снизу.",
	"roof": "Щёлкни по дому. Внизу отдельно выбираются кровля, форма и отделка деталей.",
	"decor": "Щёлкни по предмету для правки или по свободной стене для установки.",
	"approach": "Щёлкни по дому. Внизу можно выбрать крыльцо, козырёк и колонны или обновить подход от улицы.",
	"room": "Поставьте два угла комнаты. У соседних комнат появится проход в общей стене.",
	"room_contour": "ЛКМ ставит углы · щелчок по первой точке замыкает · Backspace убирает точку · Esc отменяет.",
	"room_template": "Выберите комнату для сохранения или карточку шаблона для размещения.",
	"room_furnish_plan": "Щёлкни по комнате, выбери её назначение и посмотри расстановку.",
	"room_platform": "2-й этаж · ЛКМ ставит углы · щелчок по первой точке замыкает · Backspace убирает точку · Esc отменяет.",
	"room_platform_rail": "Щёлкни по ограждению в 3D и выбери его материал снизу.",
	"room_split": "Поставь две точки на границе одной комнаты · Esc отменяет.",
	"room_wall": "Потяни жёлтую точку поперёк стены · шаг 25 см · дверь сдвигается вместе со стеной.",
	"room_stair": "Выбери направление снизу. Щёлкни на текущем этаже, затем на соседнем · Esc отменяет.",
	"room_balcony": "На втором этаже щёлкни по наружной стене комнаты. Выбери балкон снизу.",
	"room_basement_entry": "Выбери «Цоколь», затем щёлкни по наружной стене для ответной двери.",
	"basement_entry": "Выбери участок с домом. В карточках можно поставить люк, перенести его или открыть интерьер.",
	"room_finish": "Щёлкни по перегородке и выбери отделку снизу. Там же можно выбрать другую сторону.",
	"room_decor": "Выбери деталь снизу, затем щёлкни по стене со стороны комнаты на нужной высоте.",
	"room_window": "Щёлкни по наружной стене комнаты или по окну, чтобы задать проём и свет.",
	"room_passage": "Щёлкни по общей стене. Ширина и отступ от жёлтой точки доступны снизу.",
	"floor": "Выберите комнату в 3D и покрытие снизу.",
	"ceiling": "Выберите комнату в 3D и отделку потолка снизу.",
	"furnish": "Выберите предмет снизу и щёлкните по свободному месту на полу.",
	"pendant": "Выберите светильник и щёлкните по сетке потолка.",
	"room_surface": "Выберите предмет и наведитесь на столешницу. Щелчок ставит его на клетку.",
}
const FACADE_TOOLS := ["wall", "window", "door", "decor", "balcony"]
const FACADE_PLACEMENT_TOOLS := ["window", "door", "decor"]
const FACADE_TOOL_GROUPS := [
	["Дом и стены", "MeshInstance3D", ["house", "wall", "contour", "open_contour", "roof"]],
	["Окна и двери", "Window", ["window", "door"]],
	["Балконы и детали", "OmniLight3D", ["balcony", "decor", "approach", "basement_entry"]],
]
const BUILD_GRID_MAJOR := 1.0
const BUILD_GRID_FINE := 0.25
const ROOM_PLACEMENT_TOOLS := ["furnish", "room_decor", "pendant", "room_surface"]
const ROOM_GRID_TOOLS := ["room", "room_contour", "room_template", "room_furnish_plan", "room_platform", "room_split", "room_wall", "room_stair", "floor", "ceiling", "furnish", "pendant"]
const BRIDGE_RAILS := ["preset", "lattice", "posts", "stone", "none"]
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
var _room_item_index := -1
var _room_item_mode := ""
var _room_surface_hover := {}
var _room_surface_host := -1
var _decor_path := NodePath()
var _decor_placement := ""
var _room_level := 0
var _room_basement_depth := Rooms.STOREY_HEIGHT
var _room_hidden_meshes: Array[VisualInstance3D] = []
var _room_stair_start := Vector2.INF
var _room_stair_down := false
var _room_guard_edge := -1
var _room_stair_width := 1.5
var _room_first := Vector2.INF
var _room_draft := PackedVector2Array()
var _room_rail_edge := {}
var _room_wall_drag := {}
var _room_split_preview := {}
var _room_balcony_edge := {}
var _room_window_edge := {}
var _room_window_at := 0.0
var _room_hatches: Array[Dictionary] = []
var _placing_hatch := false
var _room_balconies: Array[Dictionary] = []
var _room_finish_target := {}
var _room_finish_hover := {}
var _room_shelf_hover := {}
var _room_passage_wall := {}
var _room_passage_hover := {}
var _room_passage_draft := {}
var _room_pointer := Vector2.INF
var _room_index := -1
var _room_template: Resource
var _room_template_preview := {}
var _furnish_room_kind := 0
var _furnish_room_preview := {}
var _furnish_profile := 1
var _furnish_utensils := false
var _furnish_set := FurnishCatalog.DEFAULT_SET
var _furnish_seed := 0
var _furnish_picks := {}
var _furnish_pins := {}
var _furnish_sources := {}
var _furnish_meshes := {}
var _furnish_selected := ""
var _furnish_ghost: Node3D
var _furnish_picker: Window
var _furnish_applying := false
var _toolbar: Button
var _left: PanelContainer
var _tools: VBoxContainer
var _bottom: PanelContainer
var _bottom_button: Button
var _cards: HBoxContainer
var _variant_cards: HBoxContainer
var _variant_scroll: ScrollContainer
var _settings_body: VBoxContainer
var _settings_toggle: Button
var _parameter_visibility := {}
var _gallery_group: ButtonGroup
var _card_renderer: EmberVoxelPreviewRenderer
var _card_images: Dictionary = {}
var _card_waiting: Dictionary = {}
var _card_buttons: Dictionary = {}
var _opening_settings_tab := 0
var _roof_settings_tab := 0
var _window_controls: HFlowContainer
var _window_draft := {}
var _opening_card := -1
var _opening_asset := ""
var _opening_move_hit := {}
var _decor_draft := {}
var _lantern_preview_bounds := Rect2()
var _facade_snap := true
var _facade_actions: HBoxContainer
var _facade_apply: Button
var _moving_opening := false
var _quarter_actions: HFlowContainer
var _status: Label
var _caption: Label
var _camera: Camera3D
var _active := false
var _facade_selection: Dictionary = {}
var _balcony_outline := PackedVector3Array()
var _balcony_fits := true
var _splitting_wall := false
var _drawing_yard_wall := false
var _yard_wall_height := 1.75
var _yard_wall_depth := 0.375
var _yard_wall_start: Dictionary = {}
var _yard_wall_preview: Dictionary = {}
var _wall_drag: Dictionary = {}
var _editing_house_corners := false
var _contour_storey := 0
var _contour_floor_mode := false
var _redraw_upper_floor := false
var _roof_straight_from := -1
var _roof_straight_hover := -1
var _roof_detail_edge := 0
var _canopy_preview := {}
var _contour_draft := PackedVector2Array()
var _contour_cursor := Vector2.INF
var _contour_vertex := -1
var _contour_wall_drag := {}
var _open_contour_path := NodePath()
var _contour_operation := 0
var _contour_finish := 0
var _contour_fence_asset := ""
var _contour_edge := {}
var _contour_join := {}
var _facade_hover: Dictionary = {}
var _mode := 0
var _tool := "select"
var _selection_options: Array[Dictionary] = []
var _selection_target := {}
var _selection_hover := {}
var _selected := ""
var _choices := {}
var _custom_lot := Vector2i(8, 8)
var _custom_house := {"width_m": 4.5, "depth_m": 4.0, "floors": 1}
var _house_variant_dir := "res://content/editor/house_variants"
var _house_variant := {}
var _library_parts := {}
var _path_points := PackedVector2Array()
var _path_lifts := PackedFloat32Array()
var _road_lift_toggle: CheckBox
var _road_lift_value: SpinBox
var _road_lift_apply: Button
var _road_span_toggle: CheckBox
var _road_span_support: OptionButton
var _road_arch_count: SpinBox
var _road_arch_count_apply: Button
var _road_bridge_button: Button
var _road_wall_finish: OptionButton
var _road_arch_width: SpinBox
var _road_arch_apply: Button
var _road_arch_remove: Button
var _bridge_start := {}
var _bridge_offer := {}
var _bridge_bend := 0.24
var _bridge_rise := 0.0
var _bridge_pier_count := 0
var _bridge_is_pier := false
var _bridge_rail := 0
var _bridge_rail_target: StaticBody3D
var _bridge_edit_path := NodePath()
var _bridge_loaded_id := 0
var _bridge_pointer := Vector2.INF
var _bridge_hover := {}
var _bridge_preview := {}
var _level_id := ""
var _level_corners := PackedVector2Array()
var _level_by_contour := false
var _level_walls := PackedInt32Array()
var _level_quay := {}
var _level_gate_mode := false
var _level_gate_width := 3.2
var _level_height := NAN
var _level_drag := -1
var _level_height_drag := {}
var _level_drag_contour := PackedVector2Array()
var _level_drag_gates: Array = []
var _level_error := ""
var _level_line_corner := -1
var _level_line_boundary := PackedVector2Array()
var _level_paving_edit := false
var _level_paving_closed := false
var _level_inset_corner := -1
var _level_paving_draft := PackedVector2Array()
var _level_paving_zone := 0
var _level_paving_drag := -1
var _level_ring_edit := false
var _terrace_selected: Node3D
var _terrace_preview: Dictionary = {}
var _stair_drag := -1
var _stair_offset := Vector2.ZERO
var _stair_points := PackedVector2Array()
const RIVER_DEFAULTS := {"width_m": Watercourse.DEFAULT_WIDTH, "depth_m": Watercourse.DEFAULT_DEPTH,
	"shore_m": Watercourse.DEFAULT_SHORE, "source_m": 0.0, "end_m": 0.0,
	"flow": Site.Math.RIVER_DEFAULTS.flow}
var _river_settings := RIVER_DEFAULTS.duplicate()
var _river_targets: Array[Dictionary] = []
var _river_link := {}
var _river_source_host := ""
var _river_id := ""
var _river_point := -1
var _river_level_point := -1
var _river_width_point := -1
var _water_bake_pid := -1
var _river_preview := {}
var _water_level_target := {}
var _water_level_value := 0.0
var _water_level_preview := {}
var _river_cursor_join := {}
var _river_hover_host := ""
var _river_hover_water := {}
var _path_radii := PackedFloat32Array()
var _snap_right_angle := false
var _road_geometry: HFlowContainer
var _corner_index := -1
var _corner_preview := NAN
var _road_width_preview := NAN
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
var _parallel_canal: CheckBox
var _parallel_apply: Button
var _parallel_note: Label
var _parallel_layout := {}
var _grade_label: Label
var _try_bridge_button: Button
var _grade_road := {}
var _road_passage := {}
var _through_preview := {}
var _upper_crossings: Array[Dictionary] = []
var _crossing_timer: Timer
var _road_passage_plan: Resource
var _grade := {}
var _road_drag := {}
var _road_preview_pending := false
var _road_point_hover := -1
var _pointer := Vector2.INF
var _surface_cursor := {}
var _surface_grid := SurfaceCursor.new()
var _cursor_pixel := Vector2.INF
var _cursor_viewport: Viewport
var _cursor_host: Control
var _grid_toggle: CheckBox
var _snap_map_grid := true
var _traversal_points := PackedVector3Array()
var _traversal_hover := Vector3.INF
var _traversal_route_path: Path3D
var _traversal_point := -1
var _traversal_draft: Curve3D
var _traversal_source: Curve3D
var _traversal_gizmo := false
var _points_3d_button: Button
var _points_done_button: Button
var _points_save_button: Button
var _row_settings := {}
var _row_layout := {}
var _row_source: Node3D
var _lot_preview: Dictionary = {}
var _house_outline: Dictionary = {}
var _house_moving := false
var _house_move_point := Vector2.INF
var _lot_edit := {}
var _lot_edit_source: Resource
var _lot_edit_error := ""
var _quarter_lots: Array[Dictionary] = []
var _quarter_excluded := {}
var _quarter_source: Resource
var _quarter_network := false
var _quarter_side := 0


func attach(plugin: EditorPlugin, toolbar: Button) -> void:
	_plugin = plugin
	_crossing_timer = Timer.new()
	_crossing_timer.one_shot = true
	_crossing_timer.wait_time = 0.12
	add_child(_crossing_timer)
	_crossing_timer.timeout.connect(_measure_draft_overpass)
	set_process(false)
	_toolbar = toolbar
	_toolbar.pressed.connect(_toggle)
	var theme := WorkshopTheme.build(EditorInterface.get_editor_theme())
	_left = PanelContainer.new()
	_left.name = "EmberConstructionTools"
	_left.theme = theme
	var left_column := VBoxContainer.new()
	_left.add_child(left_column)
	for title in ["Карта", "Снаружи", "Внутри"]:
		var mode := _button(title, "WorkshopSegmentButton")
		mode.pressed.connect(_set_mode.bind(left_column.get_child_count()))
		left_column.add_child(mode)
	_tools = VBoxContainer.new()
	left_column.add_child(_tools)
	_grid_toggle = CheckBox.new()
	_grid_toggle.name = "ConstructionGridSnap"
	_grid_toggle.text = "Привязка к сетке"
	_grid_toggle.button_pressed = _snap_map_grid
	_grid_toggle.toggled.connect(_set_grid_snap)
	left_column.add_child(_grid_toggle)
	_plugin.add_control_to_container(EditorPlugin.CONTAINER_SPATIAL_EDITOR_SIDE_LEFT, _left)
	_left.hide()
	_bottom = PanelContainer.new()
	_bottom.name = "EmberConstructionCards"
	_bottom.theme = theme
	var column := VBoxContainer.new()
	_bottom.add_child(column)
	_caption = Label.new()
	column.add_child(_caption)
	_install_point_toolbar()
	_facade_actions = HBoxContainer.new()
	_facade_actions.name = "FacadePlacementActions"
	_facade_actions.hide()
	column.add_child(_facade_actions)
	_facade_apply = _button("Подтвердить · Enter", "WorkshopPrimaryButton", "CheckBox")
	_facade_apply.name = "ConfirmFacadePlacement"
	_facade_apply.pressed.connect(_confirm_facade_placement)
	_facade_actions.add_child(_facade_apply)
	var cancel := _button("Отменить · Esc", "WorkshopSegmentButton")
	cancel.pressed.connect(_cancel_facade_placement)
	_facade_actions.add_child(cancel)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(scroll)
	_cards = HBoxContainer.new()
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 8)
	scroll.add_child(_cards)
	_window_controls = HFlowContainer.new()
	_window_controls.name = "WindowSettings"
	_window_controls.hide()
	column.add_child(_window_controls)
	_install_road_geometry()
	column.add_child(_road_geometry)
	_install_card_gallery()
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
	_disconnect_cursor_host()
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
	if not result.items.is_empty(): Grade.apply_terrain_edit(_grade_scene, result.items)
	if not result.items.is_empty() or _has_roadside(_grade_map): _grade_map.queue_native_road_finish()
	if _tool == "roadside": _preview_roadside()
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
	_room_balconies.clear()
	if interior != null: _read_room_balconies()
	_room_level = 0
	_room_stair_down = false
	_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT) if _room_props != null else Rooms.STOREY_HEIGHT
	_room_stair_width = Rooms.read_stair(_room_props).get("width", 1.5) if _room_props != null else 1.5
	_site = Site.new(map) if interior == null else null
	_library_parts = Facade.library_parts()
	for index in 2:
		_tools.get_parent().get_child(index).visible = interior == null
	_choices.erase("decor")
	_active = true
	_toolbar.set_pressed_no_signal(true)
	_left.show()
	_bottom_button.show()
	_plugin.make_bottom_panel_item_visible(_bottom)
	_set_mode(2 if interior != null else 0)


func close() -> void:
	if not _active: return
	_active = false
	_left.hide()
	if _bottom.is_visible_in_tree(): _plugin.hide_bottom_panel()
	_bottom_button.hide()
	_toolbar.set_pressed_no_signal(false)
	_scene = null
	_site = null
	_clear_room_slice()
	_room_props = null
	_camera = null
	_selected = ""
	_reset_pointer()
	_plugin.update_overlays()


func _set_mode(value: int) -> void:
	_clear_room_slice()
	_mode = value
	_room_index = -1
	_room_props = null
	if _mode == 2:
		var interior := Rooms.find_map(_scene)
		if interior != null:
			_room_props = interior.get_node("Props") as Node3D
		elif _site != null:
			var house := _site.find_piece(Site.HOUSE, _selected)
			if house != null and house.has_meta(Rooms.SHELL_META) and house.has_node(NodePath(Rooms.NAME)):
				_room_props = house
		if _room_props != null:
			_room_level = 0
			_room_stair_down = false
			_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
			_room_stair_width = Rooms.read_stair(_room_props).get("width", 1.5)
	for index in 3:
		var mode := _tools.get_parent().get_child(index) as Button
		mode.toggle_mode = true
		mode.set_pressed_no_signal(index == _mode)
	var initial := "select" if _mode == 0 else "house"
	if _mode == 2: initial = "select_inside" if _room_props == null else "room"
	_set_tool(initial)


func _set_tool(value: String) -> void:
	_tool = value
	var facade_grid := _mode == 1 and _tool in FACADE_PLACEMENT_TOOLS
	_grid_toggle.visible = (_mode == 0 and _tool in FREE_MAP_TOOLS) or facade_grid
	_grid_toggle.set_pressed_no_signal(_facade_snap if facade_grid else _snap_map_grid)
	if _tool in ["room_platform", "room_platform_rail"]: _room_level = 1
	_reset_pointer()
	if _room_props != null: _sync_room_slice()
	for child in _tools.get_children():
		_tools.remove_child(child)
		child.queue_free()
	var names := []
	if _mode == 1:
		_add_tool_button("select")
		_add_tool_groups(FACADE_TOOL_GROUPS)
	if _mode == 0:
		names = []
		_add_tool_button("select")
		_add_tool_groups(MAP_TOOL_GROUPS)
		_add_tool_button("traversal")
	if _mode == 2: names = ["select_inside"]
	if _room_props != null:
		names = ["room_contour", "room", "room_template", "room_split", "room_wall", "room_finish", "room_passage", "room_stair", "room_platform", "room_platform_rail", "room_balcony", "room_basement_entry", "room_window", "floor", "ceiling"]
		if _room_props.has_meta(Rooms.SHELL_META):
			for legacy in ["room_balcony", "room_basement_entry", "room_window"]: names.erase(legacy)
			if _room_props.get_meta(Rooms.SHELL_FLOORS_META, 1) < 2:
				names.erase("room_platform")
				names.erase("room_platform_rail")
			names.push_front("select_inside")
	for name in names: _add_tool_button(name)
	if _room_props != null:
		_add_tool_groups([["Расстановка", "MeshInstance3D", ROOM_PLACEMENT_TOOLS + ["room_furnish_plan"]]])
	_refresh_cards()
	_message(INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _add_tool_groups(groups: Array) -> void:
	for group in groups:
		var tools: Array = group[2]
		var expanded := _tool in tools
		var button := _button(group[0], "WorkshopSegmentButton", group[1])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.set_pressed_no_signal(expanded)
		button.pressed.connect(_select_tool_group.bind(button, tools))
		_tools.add_child(button)
		if expanded:
			for name in tools: _add_tool_button(name, true)


func _select_tool_group(button: Button, tools: Array) -> void:
	if _tool in tools:
		button.set_pressed_no_signal(true)
	else:
		_set_tool(tools[0])


func _add_tool_button(name: String, nested := false) -> void:
	var entry: Array = TOOLS[name]
	var button := _button(("   " if nested else "") + entry[0], "WorkshopToolButton", entry[1])
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.set_pressed_no_signal(name == _tool)
	button.tooltip_text = INSTRUCTIONS[name]
	if name == "select" and _mode == 1:
		button.pressed.connect(_set_mode.bind(0))
	else:
		button.pressed.connect(_set_tool.bind(name))
	_tools.add_child(button)


func _reset_pointer() -> void:
	_contour_wall_drag.clear()
	_selection_options.clear()
	_selection_target = {}
	_selection_hover = {}
	_leave_traversal_gizmo()
	_hide_construction_cursor()
	_traversal_points.clear()
	_traversal_hover = Vector3.INF
	_traversal_route_path = null
	_traversal_point = -1
	_traversal_draft = null
	_traversal_source = null
	_house_moving = false
	_house_move_point = Vector2.INF
	_contour_storey = 0
	_contour_floor_mode = false
	_redraw_upper_floor = false
	_canopy_preview.clear()
	_roof_straight_from = -1
	_roof_straight_hover = -1
	_contour_draft.clear()
	_contour_cursor = Vector2.INF
	_contour_vertex = -1
	_open_contour_path = NodePath()
	_contour_operation = 0
	_contour_edge.clear()
	_contour_join.clear()
	_row_settings = {}
	_row_layout = {}
	_row_source = null
	_facade_selection.clear()
	_facade_hover.clear()
	_decor_path = NodePath()
	_decor_placement = ""
	_splitting_wall = false
	_drawing_yard_wall = false
	_yard_wall_start.clear()
	_yard_wall_preview.clear()
	_wall_drag.clear()
	_editing_house_corners = false
	_window_draft.clear()
	_opening_card = -1
	_opening_asset = ""
	_opening_move_hit.clear()
	_decor_draft.clear()
	_moving_opening = false
	_path_points.clear()
	_path_lifts.clear()
	if _road_lift_toggle != null: _road_lift_toggle.set_pressed_no_signal(false)
	if _road_span_toggle != null: _road_span_toggle.set_pressed_no_signal(false)
	if _road_span_support != null: _road_span_support.select(0)
	if _road_arch_count != null: _road_arch_count.set_value_no_signal(1)
	_bridge_pier_count = 0
	_bridge_is_pier = false
	_bridge_start.clear()
	_bridge_offer.clear()
	_bridge_pointer = Vector2.INF
	_bridge_hover.clear()
	_bridge_preview.clear()
	_bridge_rail_target = null
	_bridge_edit_path = NodePath()
	_bridge_loaded_id = 0
	_level_id = ""
	_level_corners.clear()
	_level_walls.clear()
	_level_quay = {}
	_level_gate_mode = false
	_level_height = NAN
	_level_drag = -1
	_level_height_drag.clear()
	_level_error = ""
	_level_line_corner = -1
	_level_line_boundary.clear()
	_level_paving_edit = false
	_level_paving_closed = false
	_level_inset_corner = -1
	_level_paving_draft.clear()
	_level_paving_zone = 0
	_level_paving_drag = -1
	_level_ring_edit = false
	_terrace_selected = null
	_terrace_preview.clear()
	_stair_drag = -1
	_stair_points.clear()
	_river_link = {}
	_river_source_host = ""
	if not _river_id.is_empty(): _river_settings = RIVER_DEFAULTS.duplicate()
	_river_id = ""
	_river_point = -1
	_river_level_point = -1
	_river_width_point = -1
	_river_preview = {}
	_water_level_target = {}
	_water_level_preview = {}
	_river_cursor_join = {}
	_river_hover_host = ""
	_river_hover_water = {}
	_river_targets.clear()
	if _tool == "river" and _site != null:
		_river_targets = Watercourse.targets(_site, "")
	_path_radii.clear()
	_corner_index = -1
	_corner_preview = NAN
	_road_width_preview = NAN
	_road_drag.clear()
	_path_existing = ""
	_path_reversed = false
	_grade_road.clear()
	_grade.clear()
	_road_passage.clear()
	_through_preview.clear()
	_upper_crossings.clear()
	if is_instance_valid(_crossing_timer): _crossing_timer.stop()
	_road_passage_plan = null
	_parallel_layout.clear()
	_road_drag.clear()
	_road_point_hover = -1
	_room_first = Vector2.INF
	_room_template = null
	_room_template_preview.clear()
	_clear_furnish_ghost()
	_furnish_room_preview.clear()
	_furnish_picks.clear()
	_furnish_pins.clear()
	_furnish_sources.clear()
	_furnish_meshes.clear()
	if is_instance_valid(_furnish_picker): _furnish_picker.queue_free()
	_room_item_index = -1
	_room_item_mode = ""
	_room_surface_host = -1
	_room_surface_hover.clear()
	_room_stair_start = Vector2.INF
	_room_guard_edge = -1
	_room_draft.clear()
	_room_rail_edge = {}
	_room_wall_drag.clear()
	_room_split_preview.clear()
	_room_balcony_edge = {}
	_room_window_edge = {}
	_placing_hatch = false
	_room_finish_target = {}
	_room_finish_hover = {}
	_room_shelf_hover = {}
	_room_passage_wall = {}
	_room_passage_hover = {}
	_room_passage_draft = {}
	_room_pointer = Vector2.INF
	_room_index = -1
	_pointer = Vector2.INF
	_lot_preview = {}
	_lot_edit.clear()
	_lot_edit_source = null
	_lot_edit_error = ""
	_clear_quarter()


func _refresh_cards() -> void:
	_balcony_outline.clear()
	_house_outline.clear()
	_window_controls.hide()
	_sync_facade_actions()
	_refresh_point_toolbar()
	if not is_instance_valid(_variant_cards): _install_card_gallery()
	_card_buttons.clear()
	_gallery_group = ButtonGroup.new()
	for row in [_cards, _variant_cards]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	_sync_card_gallery.call_deferred()
	if _mode == 0 and _tool == "select":
		_quarter_actions.hide()
		_road_geometry.hide()
		_selection_cards()
		return
	if _tool == "traversal":
		_caption.text = "Трасса · точки в 3D" if _traversal_gizmo else "Трассы"
		if _traversal_gizmo: return
		if _has_traversal_path():
			_traversal_point_cards()
			return
		for index in TRAVERSAL_TYPES.size():
			var card := _gallery_card(CARDS.traversal[index], "Path3D", index == int(_choices.get("traversal", 0)),
				_choose.bind(index))
			_preview_model_card(card, "route:%d" % index, _traversal_gallery_model.bind(index))
		return
	var plan := _site.read_plan() if _site != null else null
	var index: int = plan.index_of(_selected) if plan != null else -1
	var selected_name: String = plan.regions[index].name if index >= 0 else ""
	var room := {}
	if _room_props != null and _room_index >= 0:
		var rooms := Rooms.read(_room_props)
		if _room_index < rooms.size():
			room = rooms[_room_index]
			selected_name = "%s %d" % ["Площадка" if Rooms.is_platform(room) else "Комната", _room_index + 1]
	var name: String = TOOLS[_tool][0]
	_caption.text = name if selected_name.is_empty() else "%s  /  %s" % [name, selected_name]
	if _tool == "lot" and not _lot_edit.is_empty():
		_lot_cards()
		_quarter_actions.hide()
		_refresh_road_geometry()
		return
	if _tool == "lot": _lot_placement_cards()
	var values: Array = CARDS.get(_tool, []).duplicate()
	var first_material := values.size()
	var surface_tool := _tool in ["floor", "ceiling"]
	var coverings := Rooms.covering_materials(_tool) if surface_tool else []
	for material: Dictionary in coverings: values.append(material.title)
	var parts: Array = _library_parts.get(_tool, [])
	for entry: Dictionary in parts:
		values.append(str(entry.title).capitalize())
	var selected_house := _site.find_piece(Site.HOUSE, _selected) if _site != null and not _selected.is_empty() else null
	var styles: Dictionary = selected_house.get_meta(Site.STYLES, {}) if selected_house != null else {}
	var contour := styles.has(Site.CONTOUR)
	if _tool == "house" and selected_house != null: values.clear()
	var roof_forms := _tool == "roof" and selected_house != null and not contour
	if roof_forms or (_tool == "roof" and selected_house == null): values.clear()
	var selected_variant := int(room.get(_tool, styles.get(_tool, _choices.get(_tool, 0))))
	var covering: Dictionary = room.get(Rooms.covering_key(_tool), {}) if surface_tool else {}
	if not covering.is_empty():
		var material_index := coverings.find_custom(func(material: Dictionary): return material.texture == covering.texture)
		if material_index >= 0: selected_variant = first_material + material_index
	if _tool == "room_platform_rail":
		selected_variant = -1 if _room_rail_edge.is_empty() else Rooms.platform_rail_style(Rooms.read(_room_props), _room_rail_edge)
	if _tool == "room_finish":
		selected_variant = -1
		if not _room_finish_target.is_empty():
			selected_variant = Rooms.partition_finish(Rooms.read(_room_props), _room_finish_target, _room_finish_target.owner)
			_caption.text = "%s  /  Комната %d · %s" % [name, _room_finish_target.owner + 1, Rooms.level_label(_room_level)]
	if _room_props != null and _tool in ROOM_PLACEMENT_TOOLS:
		var item := _selected_room_item(Rooms.read(_room_props))
		if not item.is_empty():
			selected_variant = int(item.variant)
			if item.has("asset"):
				var card := parts.find_custom(func(entry: Dictionary): return entry.previewPath == item.asset)
				selected_variant = CARDS[_tool].size() + card if card >= 0 else -1
	if _tool == "roof": selected_variant = Site.roof_color_index(styles)
	if _tool == "door": selected_variant = -1
	if _tool in ["decor", "house"]:
		selected_variant = int(_choices.get(_tool, 0))
	if _tool == "house" and not _house_variant.is_empty(): selected_variant = -1
	if _tool == "decor" and _decor_mount() != null and _decor_draft.is_empty(): selected_variant = _decor_variant(_decor_mount())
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
		elif _tool == "door" and Facade.Plot.placed_opening_kind(wall) == Facade.Plot.WALL_DOOR:
			var insert := _facade_opening_insert(wall, true)
			if insert != null:
				var part_index := parts.find_custom(func(part: Dictionary): return part.previewPath == insert.scene_file_path)
				if part_index >= 0: selected_variant = CARDS.door.size() + part_index
			else:
				var finish := Facade.Plot.piece_finish(wall, 1.0, Facade.Plot.FINISH_DOOR)
				selected_variant = Site.DOOR_COLORS.find(finish.get("color"))
		elif _tool == "wall":
			var module := Facade.wall_module(wall)
			if module != null:
				var part_index := parts.find_custom(func(part: Dictionary): return part.previewPath == module.scene_file_path)
				if part_index >= 0: selected_variant = CARDS.wall.size() + part_index
			var layer := wall.get_node_or_null(NodePath(Facade.finish_name(side))) as MeshInstance3D
			if module == null and layer != null and layer.material_override is StandardMaterial3D:
				selected_variant = Facade.FINISH_COLORS.find(layer.material_override.albedo_color)
	if _tool in ["window", "door"] and _opening_card >= 0: selected_variant = _opening_card
	if roof_forms: _roof_form_gallery(styles)
	if _tool in ["road", "road_points"] and index >= 0 and plan.regions[index].kind == "road":
		selected_variant = _site.road_style(plan.regions[index])
		if _tool == "road_points": selected_variant %= Site.ROAD_SURFACES.size()
	for variant in values.size():
		var icon: String = TOOLS[_tool][1]
		var card := _gallery_card(values[variant], icon, variant == selected_variant, _choose.bind(variant))
		var swatches: Array = {"wall": Facade.FINISH_COLORS, "roof": Site.ROOF_COLORS, "door": Site.DOOR_COLORS,
			"floor": Rooms.FLOOR_COLORS, "ceiling": Rooms.CEILING_COLORS,
			"room_finish": [Rooms.DEFAULT_WALL_COLOR] + Facade.FINISH_COLORS}.get(_tool, [])
		if variant < swatches.size(): _card_texture(card, _card_swatch(swatches[variant]))
		if _tool in ROAD_TOOLS or _tool in ["wall_road", "road_points"]:
			var material := Site.Plot.road_surface_material(Site.ROAD_SURFACES[variant % Site.ROAD_SURFACES.size()], 1.0)
			_card_texture(card, material.albedo_texture if material.albedo_texture != null else _card_swatch(material.albedo_color))
		elif _tool in ["window", "door"] and variant < first_material:
			var kind := _tool
			_preview_model_card(card, "facade:%s:%d" % [kind, variant], _opening_gallery_model.bind(kind, variant))
		elif _tool == "bridge":
			var style: String = Site.BRIDGE_STYLES[variant]
			_preview_model_card(card, "bridge:" + style, _bridge_gallery_model.bind(style))
		elif _tool == "roof" and contour:
			var roof := selected_house.get_node_or_null("PlotRoof") as Node3D
			if roof != null:
				var key := "contour-roof:%d:%d" % [hash([styles[Site.CONTOUR], styles.get("contour_eave_m", 0.25)]), variant]
				_preview_model_card(card, key, _contour_roof_gallery_model.bind(roof, variant))
		else:
			_preview_builtin_card(card, _tool, variant, first_material)
		if _tool == "room_platform_rail": card.disabled = _room_rail_edge.is_empty()
		if surface_tool:
			card.disabled = room.is_empty() or (_tool == "ceiling" and Rooms.is_platform(room))
			if variant >= first_material:
				var material: Dictionary = coverings[variant - first_material]
				_card_texture(card, load(material.texture) as Texture2D)
				card.tooltip_text = "Повтор рисунка по умолчанию %.2f м" % material.repeat_m
		var entry := _library_part(variant)
		if not entry.is_empty():
			var size: Vector3 = entry.bounds.size
			card.tooltip_text = "Из «Ассетов» · %.2f × %.2f м" % [size.x, size.y]
			var preview_path: String = entry.previewPath
			_preview_asset_card(card, preview_path)
			if _tool in ["window", "door"]: card.tooltip_text += "\nРазмер проёма подстраивается под модель."
		if _tool == "room_finish": card.disabled = _room_finish_target.is_empty()
		if _tool == "road_points": card.disabled = index < 0 or plan.regions[index].kind != "road"
	if _tool == "house" and selected_house == null: _house_variant_cards()
	if _tool in ["window", "door"] and is_instance_valid(wall) and wall.is_inside_tree(): _opening_fields(wall)
	if _tool == "road_points" and index >= 0 and plan.regions[index].kind == "road":
		_road_width_card(plan.regions[index])
		_road_point_cards(plan, plan.regions[index])
		_road_curb_card(plan.regions[index])
		if plan.regions[index].get("closed_loop", false): _ring_entry_curb_cards(plan.regions[index])
	if _tool == "bridge":
		if not _bridge_offer.is_empty():
			var apply := _button("Построить этот мост", "WorkshopSegmentButton")
			apply.pressed.connect(_bridge_click)
			_cards.add_child(apply)
			var cancel := _button("Вернуться к дороге", "WorkshopSegmentButton")
			cancel.pressed.connect(_cancel_road_bridge)
			_cards.add_child(cancel)
			return
		var legacy := is_instance_valid(_bridge_rail_target) and not _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META)
		if not legacy:
			var pier_mode := CheckBox.new()
			pier_mode.name = "BridgePierMode"
			pier_mode.text = "Причал"
			pier_mode.tooltip_text = "Первый щелчок на берегу или у дороги, второй — по морю."
			pier_mode.set_pressed_no_signal(_bridge_is_pier)
			pier_mode.disabled = is_instance_valid(_bridge_rail_target)
			pier_mode.toggled.connect(_bridge_pier_mode_changed)
			_cards.add_child(pier_mode)
			var bend := _numeric_card("Длина поворота", _bridge_bend * 100.0, 8, 45, 1, "%")
			bend.tooltip_text = "Больше значение — дольше мост следует направлению дороги на въездах."
			bend.value_changed.connect(_bridge_bend_changed)
			if not _bridge_is_pier:
				var rise := _numeric_card("Подъём пролёта", _bridge_rise, -2.0, 4.0, 0.05, "м")
				rise.set_value_no_signal(_bridge_rise)
				rise.tooltip_text = "Меняет высоту середины. Оба въезда остаются на своей высоте."
				rise.value_changed.connect(_bridge_rise_changed)
			var piers := _numeric_card("Опоры", _bridge_pier_count, 1.0 if _bridge_is_pier else 0.0, 8.0, 1.0, "")
			piers.name = "BridgePierCount"
			piers.tooltip_text = "Распределяет каменные опоры над перепадом. Ноль оставляет исходный пролёт."
			piers.value_changed.connect(_bridge_piers_changed)
		var rails := VBoxContainer.new()
		var label := Label.new()
		label.text = "Ограждение"
		rails.add_child(label)
		var rail := OptionButton.new()
		rail.name = "BridgeRail"
		for title in ["По типу моста", "Деревянная решётка", "Деревянные стойки", "Каменный парапет", "Без ограждения"]:
			rail.add_item(title)
		rail.select(_bridge_rail)
		rail.item_selected.connect(_bridge_rail_changed)
		rails.add_child(rail)
		_cards.add_child(rails)
		if is_instance_valid(_bridge_rail_target) and _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META):
			var apply := _button("Применить профиль", "WorkshopCardButton", "Curve3D")
			apply.pressed.connect(_commit_bridge_profile)
			_cards.add_child(apply)
	if _tool in ["contour", "open_contour"]: _contour_cards()
	if _tool in ["window", "door", "lot_fence", "open_contour", "wall"]:
		var title := "Своя секция из Blender…" if _tool in ["lot_fence", "open_contour", "wall"] else "Свой ассет из Blender…"
		var author := _button(title, "WorkshopCardButton", "PackedScene")
		author.name = "OpenFacadeAssetAuthoring"
		author.pressed.connect(_open_facade_asset_authoring)
		_cards.add_child(author)
	if _tool == "wall" and Facade.wall_module(wall) != null:
		var restore := _button("Вернуть обычную стену", "WorkshopCardButton", "UndoRedo")
		restore.name = "RestoreWallModule"
		restore.pressed.connect(_apply_wall_module.bind(wall, {}))
		_cards.add_child(restore)
	if _room_props != null: _room_level_controls()
	if not covering.is_empty(): _room_covering_cards(covering)
	if _tool in ["furnish", "pendant"]: _room_item_cards()
	if _tool == "room_decor": _room_shelf_cards()
	if _tool == "room_surface": _room_surface_cards()
	if _tool == "room_template": _room_template_cards(room)
	if _tool == "room_furnish_plan": _furnish_room_cards(room)
	if _tool == "room_window": _room_window_cards()
	if _tool == "room_passage": _room_passage_cards()
	if _tool == "room_finish": _room_finish_side_card()
	if _tool in ["room_balcony", "room_basement_entry"]: _room_balcony_cards()
	if _tool == "basement_entry": _basement_hatch_cards(selected_house)
	if _tool == "decor": _wall_decor_cards()
	if _tool == "river": _river_cards()
	if _tool == "level": _level_cards()
	if _tool == "lot_fence":
		var gate := _choice_card("Вход с улицы", ["Столбы", "Открытые деревянные ворота", "Каменный портал"],
			int(_choices.get("lot_gate", 0)))
		gate.name = "LotGateStyle"
		gate.item_selected.connect(func(index: int): _choices.lot_gate = index)
	if _tool == "roadside": _roadside_cards()
	if _tool == "water_level" and not _water_level_target.is_empty():
		var level := _numeric_card("Высота воды", _water_level_value, -512.0, 512.0, 0.05, "м")
		level.value_changed.connect(_preview_water_level)
		var apply := _button("Применить уровень", "WorkshopCardButton", "PlaneMesh")
		apply.pressed.connect(_commit_water_level)
		_cards.add_child(apply)
	if _tool == "house" and selected_house != null:
		_house_edit_cards(selected_house)
		_house_mesh_card(selected_house)
	elif _tool == "roof" and selected_house != null:
		_house_mesh_card(selected_house)
	if _tool == "contour" and selected_house != null and not selected_house.has_meta(Rooms.SHELL_META):
		_house_apron_card(selected_house)
	elif _tool in ["lot", "quarter", "house"] and selected_variant == 2:
		_size_cards()
	if _tool == "approach" and selected_house != null: _porch_cards(selected_house)
	if _tool == "balcony" and is_instance_valid(wall) and wall.is_inside_tree(): _balcony_cards(wall)
	if _tool == "wall": _yard_wall_cards(wall)
	if _tool == "wall":
		_round_part_cards(wall)
		var split := _button("Разделить стену", "WorkshopCardButton")
		split.name = "SplitFacadeWall"
		split.toggle_mode = true
		split.set_pressed_no_signal(_splitting_wall)
		split.pressed.connect(func():
			_splitting_wall = split.button_pressed
			if _splitting_wall:
				_editing_house_corners = false
				_stop_yard_wall()
			_refresh_cards()
			_message("Укажите точку прямо на стене · Esc отменяет." if _splitting_wall else INSTRUCTIONS.wall)
			_plugin.update_overlays())
		_cards.add_child(split)
		var corners := _button("Углы корпуса", "WorkshopCardButton")
		corners.name = "HouseCorners"
		corners.toggle_mode = true
		corners.set_pressed_no_signal(_editing_house_corners)
		corners.pressed.connect(func():
			_editing_house_corners = corners.button_pressed
			_stop_yard_wall()
			_splitting_wall = false
			_wall_drag.clear()
			_refresh_cards()
			_message("Щёлкните по стене корпуса и потяните угловую точку." if _editing_house_corners else INSTRUCTIONS.wall)
			_plugin.update_overlays())
		_cards.add_child(corners)
		if _editing_house_corners and selected_house != null and not selected_house.get_meta(Site.STYLES, {}).get("corner_offsets_m", PackedVector2Array()).is_empty():
			var reset := _button("Выпрямить углы", "WorkshopCardButton")
			reset.name = "ResetHouseCorners"
			reset.pressed.connect(func(): _rebuild_house(selected_house, {"corner_offsets_m": PackedVector2Array()}, "Выпрямить углы"))
			_cards.add_child(reset)
	if _tool == "roof" and selected_house != null:
		if contour:
			_contour_roof_form_cards(selected_house, styles.get(Site.CONTOUR_ROOF, {}))
			var edit := _button("Править точки крыши", "WorkshopPrimaryButton", "Curve3D")
			edit.name = "EditRoofOutline"
			edit.pressed.connect(func():
				_set_tool("contour")
				_set_contour_storey(2))
			_cards.add_child(edit)
			var supports := _button("Опоры навеса", "WorkshopCardButton", "MeshInstance3D")
			supports.name = "EditCanopySupports"
			supports.pressed.connect(_open_canopy_supports)
			_cards.add_child(supports)
			_contour_eave_cards(selected_house, styles)
			if selected_house.has_node("WingRoof"):
				var paint := _choice_card("Цвет крыши крыла", ["Как основная"] + Site.ROOF_TINTS, int(styles.get("wing_roof_color", 0)))
				paint.name = "ContourWingRoofColor"
				paint.item_selected.connect(func(index: int):
					_rebuild_house(selected_house, {"wing_roof_color": index}, "Изменить цвет крыла"))
		else:
			_house_contour_card(selected_house)
			_roof_size_cards(selected_house)
	if _tool == "stairs": _selected_turn_stair()
	if _tool in TERRACE_TOOLS and is_instance_valid(_terrace_selected) and _terrace_selected.is_inside_tree():
		var update := _button("Обновить по рельефу", "WorkshopCardButton", "Reload")
		update.pressed.connect(_rebuild_terrace)
		_cards.add_child(update)
		if _tool == "retaining_wall":
			var street := _button("Продолжить улицей", "WorkshopSegmentButton", "Path3D")
			street.pressed.connect(_preview_road_along_wall.bind(_terrace_selected))
			_cards.add_child(street)
	_quarter_actions.visible = _tool == "quarter"
	if _tool == "quarter": _refresh_quarter_controls()
	_refresh_road_geometry()


func _install_card_gallery() -> void:
	var old_scroll := _cards.get_parent() as ScrollContainer
	var column := old_scroll.get_parent()
	_variant_scroll = ScrollContainer.new()
	_variant_scroll.name = "ConstructionVariants"
	_variant_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_variant_scroll)
	column.move_child(_variant_scroll, old_scroll.get_index())
	_variant_cards = HBoxContainer.new()
	_variant_cards.name = "VariantCards"
	_variant_cards.add_theme_constant_override("separation", 8)
	_variant_scroll.add_child(_variant_cards)
	_settings_body = VBoxContainer.new()
	_settings_body.name = "ConstructionParameters"
	column.add_child(_settings_body)
	column.move_child(_settings_body, old_scroll.get_index())
	old_scroll.reparent(_settings_body, false)
	_window_controls.reparent(_settings_body, false)
	_road_geometry.reparent(_settings_body, false)
	_settings_toggle = _button("Параметры", "WorkshopSegmentButton", "GuiOptionButton")
	_settings_toggle.name = "ConstructionParameterToggle"
	_settings_toggle.toggle_mode = true
	_settings_toggle.toggled.connect(func(expanded: bool):
		_parameter_visibility[_tool] = expanded
		_settings_body.visible = expanded)
	_caption.get_parent().add_child(_settings_toggle)
	_settings_toggle.hide()


func _sync_card_gallery() -> void:
	if not is_instance_valid(_variant_cards): return
	_variant_scroll.visible = _variant_cards.get_child_count() > 0
	_cards.get_parent().visible = _cards.get_child_count() > 0
	var has_parameters := _cards.get_child_count() > 0 or _window_controls.visible or _road_geometry.visible
	_settings_toggle.visible = _variant_scroll.visible and has_parameters
	var expanded: bool = _parameter_visibility.get(_tool, true)
	_settings_toggle.set_pressed_no_signal(expanded)
	_settings_body.visible = expanded or not _settings_toggle.visible


func _gallery_card(title: String, icon: String, chosen: bool, action: Callable, group: ButtonGroup = null) -> Button:
	var card := _button(title, "WorkshopCardButton", icon)
	card.custom_minimum_size = Vector2(140, 52)
	card.tooltip_text = title
	card.toggle_mode = true
	card.button_group = group if group != null else _gallery_group
	card.set_pressed_no_signal(chosen)
	card.pressed.connect(action)
	_variant_cards.add_child(card)
	return card


func _card_swatch(color: Color) -> Texture2D:
	var mark := GradientTexture2D.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([color.lightened(0.13), color.darkened(0.12)])
	mark.gradient = gradient
	mark.width = 80
	mark.height = 58
	return mark


func _card_texture(card: Button, texture: Texture2D) -> void:
	if texture == null: return
	card.icon = texture
	card.custom_minimum_size.y = 110
	card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	card.expand_icon = true
	card.add_theme_constant_override("icon_max_width", 82)
	for state in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
		card.add_theme_color_override("icon_%s_color" % state, Color.WHITE)


func _preview_model_card(card: Button, key: String, build: Callable) -> void:
	if not _register_card_preview(card, key): return
	var model := build.call() as Node3D
	if model == null:
		_card_waiting.erase(key)
		return
	if model.name.is_empty(): model.name = "ConstructionPreview"
	for child in model.find_children("*", "", true, false): child.owner = model
	var packed := PackedScene.new()
	var error := packed.pack(model)
	model.free()
	if error == OK:
		_card_renderer.queue_packed_preview(key, packed)
	else:
		_card_waiting.erase(key)


func _preview_asset_card(card: Button, path: String) -> void:
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"): return
	var key := "asset:" + path
	if not _register_card_preview(card, key): return
	var packed := load(path) as PackedScene
	if packed != null:
		_card_renderer.queue_packed_preview(key, packed)
	else:
		_card_waiting.erase(key)


func _register_card_preview(card: Button, key: String) -> bool:
	_card_buttons[key] = weakref(card)
	if _card_images.has(key):
		_card_texture(card, _card_images[key])
		return false
	if _card_waiting.has(key): return false
	if not is_instance_valid(_card_renderer):
		_card_renderer = EmberVoxelPreviewRenderer.new()
		_card_renderer.preview_ready.connect(_on_construction_card_ready)
		_card_renderer.preview_failed.connect(func(id: String, _reason: String): _card_waiting.erase(id))
		add_child(_card_renderer)
	_card_waiting[key] = true
	return true


func _on_construction_card_ready(key: String, texture: Texture2D) -> void:
	_card_waiting.erase(key)
	_card_images[key] = texture
	if not _card_buttons.has(key): return
	var card := _card_buttons[key].get_ref() as Button
	if is_instance_valid(card): _card_texture(card, texture)


func _roof_form_gallery(styles: Dictionary) -> void:
	var selected_shape := Site.roof_shape(styles)
	var color := Site.roof_color_index(styles)
	var finish := int(styles.get("roof_texture", 0))
	for index in 4:
		var card := _gallery_card(Site.Plot.ROOF_FINISHES[index], "MeshInstance3D", index == selected_shape,
			_edit_house_style.bind(color, {"roof_shape": index}))
		var key := "roof:%d:%d:%d" % [index, color, finish]
		_preview_model_card(card, key, _roof_gallery_model.bind(index, color, finish))


func _roof_gallery_model(shape: int, color: int, finish: int) -> Node3D:
	var tint: Color = Site.ROOF_COLORS[color]
	var model := Site.Plot.make_roof(Vector2(4.6, 3.8), shape, 1.45, tint, 1.0)
	if model != null and finish > 0 and finish < Site.ROOF_TEXTURES.size():
		Site.Plot.set_initial_finish(model, Site.Plot.wall_finish(Color.WHITE.lerp(tint, 0.35), Site.ROOF_TEXTURES[finish], 1.0))
	return model


func _traversal_gallery_model(index: int) -> Node3D:
	var route := TraversalRoute.new()
	route.kind = "custom"
	route.route_mode = [TraversalRoute.Mode.CABLE, TraversalRoute.Mode.VINE, TraversalRoute.Mode.PIPE, TraversalRoute.Mode.ICE][index]
	route.collision_layer = 0
	route.collision_mask = 0
	var path := Path3D.new()
	path.name = "RoutePath"
	path.curve = EmberObjectInspectorActions.traversal_curve(
		PackedVector3Array([Vector3(-35, 18, 0), Vector3(0, 5, -5), Vector3(35, 0, 4)]), Vector3.ZERO)
	route.add_child(path)
	return route


func _contour_roof_gallery_model(roof: Node3D, color: int) -> Node3D:
	var preview := Node3D.new()
	var tint: Color = Site.ROOF_COLORS[color]
	var material := Site.Plot.wall_finish(tint, 0, 1.0)
	var inverse := roof.global_transform.affine_inverse()
	for visual: MeshInstance3D in roof.find_children("*", "MeshInstance3D", true, false):
		if visual.mesh == null: continue
		var part := MeshInstance3D.new()
		part.mesh = visual.mesh
		part.material_override = material
		part.transform = inverse * visual.global_transform
		preview.add_child(part)
	return preview


func _preview_builtin_card(card: Button, tool: String, variant: int, builtins: int) -> void:
	if variant >= builtins: return
	var key := "%s:%d" % [tool, variant]
	match tool:
		"lot_fence":
			if variant < 3: _preview_model_card(card, key, _fence_gallery_model.bind(variant))
		"lot", "quarter":
			if variant < Site.GRIDS.size(): _preview_model_card(card, key, _plot_gallery_model.bind(tool, variant))
		"house":
			if variant < 2: _preview_model_card(card, key, _house_gallery_model.bind(variant))
		"stairs", "retaining_wall":
			_preview_model_card(card, key, _terrace_gallery_model.bind(tool, variant))
		"furnish", "pendant", "room_surface":
			_preview_model_card(card, key, Rooms.make_item.bind({"tool": tool, "variant": variant, "at": Vector2.ZERO}, 0.65))
		"room_decor":
			_preview_model_card(card, key, _preview_room_shelf)
		"decor":
			_preview_model_card(card, key, Facade.make_lantern.bind(Vector3.ZERO, 1.0))
		"room_platform_rail":
			var style: int = [Site.Plot.RAIL_WOOD, Site.Plot.RAIL_METAL, Site.Plot.RAIL_STONE][variant]
			_preview_model_card(card, key, Site.Plot.make_railing.bind(Vector3.LEFT, Vector3.RIGHT, 0.0, 1.0, style))
		"floor":
			var room_outline := Site.Math.rectangle_points(Rect2(-1.5, -1.0, 3.0, 2.0))
			_preview_model_card(card, key, Rooms._polygon_floor_pattern.bind(room_outline, variant, Vector2.ZERO))


func _preview_room_shelf() -> Node3D:
	var room := Node3D.new()
	room.add_child(Rooms.make_wall_item(room, {"wall_at": Vector2.ZERO, "normal": Vector2.DOWN, "height": 0.55}))
	return room


func _plot_gallery_model(tool: String, variant: int) -> Node3D:
	var model := Node3D.new()
	var size: Vector2 = Vector2(Site.GRIDS[variant])
	var material := Site.Plot.wall_finish(Color("8aa470"), 0, 1.0)
	for index in (3 if tool == "quarter" else 1):
		var origin := Vector2((size.x + 0.8) * index, 0.0)
		var outline := Site.Math.rectangle_points(Rect2(origin, size))
		model.add_child(Site.Plot.make_polygon_slab("Участок%d" % index, outline, -0.25, 0.0, material))
	return model


func _house_gallery_model(variant: int) -> Node3D:
	var model := Node3D.new()
	var settings := _site.house_settings({"house": variant, "roof": 0})
	var frame := Transform2D.IDENTITY
	var layout := Site.Layout.defaults(settings.floors, settings.width_m)
	var ground := func(at: Vector2) -> Vector3: return Vector3(at.x, 0.0, at.y)
	for part in Site.Plot.make_editable_house(settings, layout, frame, ground, 0.0, 1.0):
		model.add_child(part, true)
	return model


func _terrace_gallery_model(tool: String, variant: int) -> Node3D:
	var width: float = Site.TERRACE_WIDTHS[tool][variant]
	var model := Node3D.new()
	if tool == "retaining_wall":
		_site._append_retaining_wall(model, {"edge": PackedVector3Array([Vector3(0, 1.4, 0), Vector3(5, 1.4, 0)]),
			"bottoms": PackedFloat32Array([0, 0]), "width": width})
		return model
	const RISE := 0.18
	const TREAD := 0.32
	var turning := variant >= 2
	var bottoms := PackedFloat32Array()
	bottoms.resize(6 if turning else 12)
	_site._append_steps(model, Vector3.ZERO, Vector2.DOWN, RISE, TREAD, width if turning else TREAD, width, bottoms)
	if turning:
		var turn := Vector3(width * 0.5, RISE * bottoms.size(), TREAD * (bottoms.size() - 1) + width * 0.5)
		_site._append_steps(model, turn, Vector2.RIGHT, RISE, TREAD, TREAD, width, bottoms)
	return model


func _fence_gallery_model(style: int) -> Node3D:
	var gate := Site.Plot.GAP_M * 0.5
	var layout := {"approach": PackedVector2Array([Vector2.ZERO, Vector2(0, 2)]), "runs": [
		PackedVector2Array([Vector2(3.2, 0), Vector2(gate, 0)]),
		PackedVector2Array([Vector2(-gate, 0), Vector2(-3.2, 0)])]}
	var ground := func(at: Vector2) -> Vector3: return Vector3(at.x, 0.0, at.y)
	return Site.Plot.make_street_front(layout, ground, 1.0, style)


func _bridge_gallery_model(style: String) -> Node3D:
	return Site.Plot.make_street_bridge(Vector3(-2.75, 0.25, 0.0), Vector3(2.75, 0.25, 0.0), 2.4, 1.0, style)


func _opening_gallery_model(kind: String, variant: int) -> Node3D:
	var door := kind == "door"
	var opening := Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW
	var options := Site.Plot.opening_defaults(opening)
	options.casing = true
	if door:
		options.panel_color = Site.DOOR_COLORS[variant]
	else:
		options.top_shape = variant
		options.grid = 1 if variant == 0 else 2
		options.sill = true
	var surface := func(point: Vector2) -> Vector3: return Vector3(point.x, 0.0, point.y)
	return Site.Plot.make_wall(Vector2.ZERO, Vector2(2.65, 0), opening, surface, 1.0, 0.0, false, [], options)


func _road_width_card(road: Dictionary) -> void:
	var group := VBoxContainer.new()
	var label := Label.new()
	label.text = "Ширина"
	group.add_child(label)
	var select := OptionButton.new()
	select.name = "RoadWidth"
	select.add_item("3 м")
	select.add_item("6 м")
	var width_m: float = road.parameters.width_m
	select.select(0 if is_equal_approx(width_m, 3.0) else (1 if is_equal_approx(width_m, 6.0) else -1))
	if select.selected < 0:
		select.tooltip_text = "Текущая ширина %.2f м" % width_m
	select.disabled = _canal_bank_street(road.id)
	if select.disabled: select.tooltip_text = "Ширина береговой улицы определяется профилем канала."
	select.item_selected.connect(func(index: int): _change_road_profile(road.id, index, "width"))
	group.add_child(select)
	_cards.add_child(group)


func _add_path_point_choice(count: int, selected: int, choose: Callable) -> void:
	if count <= 0: return
	var captions: Array[String] = []
	for i in count:
		captions.append("Начало" if i == 0 else ("Конец" if i == count - 1 else "Точка %d" % (i + 1)))
	var selection := _choice_card("Точка пути", captions, selected)
	selection.name = "ConstructionPathPoint"
	selection.item_selected.connect(choose)


func _road_point_cards(plan: Resource, road: Dictionary) -> void:
	var canal := _editable_canal(road.id)
	var guide := _canal_guide(plan, canal) if canal != null else {}
	var points: PackedVector2Array = guide.get("points_m", road.points_m)
	_add_path_point_choice(points.size(), _corner_index, _select_road_path_point)
	if _corner_index < 0 or _corner_index >= points.size(): return
	if canal == null and road.has("wall_join"): return
	var first_label := "Ширина полотна в точке"
	var width := Site.Math.road_point_width(road, _corner_index)
	var minimum := 1.5
	var maximum := 16.0
	if canal != null:
		var profile: PackedFloat32Array = guide.get("gap_profile_m", PackedFloat32Array())
		width = (profile[_corner_index] if _corner_index < profile.size() and profile[_corner_index] > 0.0 else float(guide.gap_m)) * Canal.WATER_WIDTH_FRACTION
		first_label = "Ширина воды в точке"
		minimum = 5.0 * Canal.WATER_WIDTH_FRACTION
		maximum = Site.Math.MAX_BANK_GAP * Canal.WATER_WIDTH_FRACTION
	var field := _numeric_card(first_label, _road_width_preview if is_finite(_road_width_preview) else width,
		minimum, maximum, 0.05, "м")
	field.name = "PathPointWidth"
	var apply := _button("Применить ширину", "WorkshopSegmentButton")
	var reset := _button("Ширина по умолчанию", "WorkshopSegmentButton")
	field.value_changed.connect(func(value: float):
		_road_width_preview = value
		_refresh_road_grade()
		_plugin.update_overlays())
	apply.pressed.connect(func(): _apply_path_width(field.value))
	reset.pressed.connect(_apply_path_width.bind(0.0))
	_cards.add_child(apply)
	_cards.add_child(reset)


func _select_road_path_point(index: int) -> void:
	_corner_index = index
	_corner_preview = NAN
	_road_width_preview = NAN
	_refresh_cards()
	_plugin.update_overlays()


func _apply_path_width(value: float) -> void:
	if not _road_drag.is_empty(): return
	var road := _selected_road()
	if road.is_empty() or _corner_index < 0: return
	var canal := _editable_canal(road.id)
	if canal == null:
		var widths: PackedFloat32Array = road.get("road_widths_m", PackedFloat32Array()).duplicate()
		widths.resize(road.points_m.size())
		if _corner_index >= widths.size(): return
		widths[_corner_index] = value
		_build_road(road.points_m, road.id, {}, false, PackedFloat32Array(), {}, PackedFloat32Array(), {},
			{"point_widths": widths})
		return
	var guide := _canal_guide(_site.read_plan(), canal)
	var points: PackedVector2Array = guide.points_m
	var gaps: PackedFloat32Array = guide.get("gap_profile_m", PackedFloat32Array()).duplicate()
	gaps.resize(points.size())
	if _corner_index >= gaps.size(): return
	gaps[_corner_index] = value / Canal.WATER_WIDTH_FRACTION
	var stage := _stage_canal_axis(canal, points, gaps)
	if stage.has("error"):
		_message(stage.error)
		return
	_commit_road_plan("Изменить ширину канала", stage.plan, stage.roads, stage.changes, stage.patch)
	_road_width_preview = NAN
	_refresh_cards()
	_message("Русло и обе береговые улицы обновлены.")
	_plugin.update_overlays()


func _change_road_profile(id: String, choice: int, field: String) -> void:
	if not _road_drag.is_empty(): return
	var count := Site.ROAD_SURFACES.size()
	if _canal_bank_street(id):
		if field == "width": return
		field = "surface"
		choice %= count
	var resize := field != "surface"
	var plan := _site.read_plan()
	var index: int = plan.index_of(id)
	if index < 0: return
	var road: Dictionary = plan.regions[index]
	var pair_id: String = road.get("road_join", {}).get("opposite", "")
	if pair_id.is_empty():
		for arm: Dictionary in plan.regions:
			if arm.get("enabled", true) and arm.get("road_join", {}).get("opposite", "") == id:
				pair_id = arm.id
				break
	var pair_index: int = plan.index_of(pair_id)
	var styles := {}
	for current: Dictionary in [road, plan.regions[pair_index]] if pair_index >= 0 else [road]:
		var style := _site.road_style(current)
		var next := choice
		if field == "width": next = choice * count + style % count
		elif field == "surface": next = style - style % count + choice
		var resized := resize and not is_equal_approx(current.parameters.width_m, 6.0 if next >= count else 3.0)
		if next != style or resized: styles[current.id] = next
	if styles.is_empty(): return
	# The first arm precedes its opposite in the saved road network.
	var root: Dictionary = plan.regions[mini(index, pair_index)] if pair_index >= 0 else road
	var staged := _stage_road(root.points_m, root.id, {}, false, PackedFloat32Array(),
		{}, PackedFloat32Array(), {}, {"styles": styles, "resize": resize})
	if staged.has("error"):
		_refresh_cards()
		_message(staged.error)
		return
	var label: String = {"width": "Сменить ширину улицы", "surface": "Сменить покрытие улицы"}.get(field, "Изменить профиль улицы")
	_commit_road_plan(label, staged.plan, staged.roads, staged.changes)
	_message("Улица, стыки и бордюры обновлены.")


func _road_curb_card(road: Dictionary) -> void:
	var piece := _site.find_piece(Site.ROAD, road.id) as MeshInstance3D
	if piece == null: return
	var group := VBoxContainer.new()
	var label := Label.new()
	label.text = "Бордюр"
	group.add_child(label)
	var select := OptionButton.new()
	select.name = "RoadCurb"
	for title in ["Тёсаный камень", "Гранитные блоки", "Без бордюра"]:
		select.add_item(title)
	select.select(Site.Plan.CURB_STYLES.find(road.get("curb_style", RoadFinish.default_curb_style(piece))))
	select.item_selected.connect(_choose_road_curb.bind(road.id))
	group.add_child(select)
	_cards.add_child(group)


func _choose_road_curb(index: int, id: String) -> void:
	var plan := _site.read_plan()
	var row: int = plan.index_of(id)
	if row < 0: return
	var road: Dictionary = plan.regions[row]
	var style: String = Site.Plan.CURB_STYLES[index]
	var piece := _site.find_piece(Site.ROAD, id) as MeshInstance3D
	if piece == null or road.get("curb_style", RoadFinish.default_curb_style(piece)) == style: return
	road.curb_style = style
	_commit_facade("Сменить бордюр дороги", [], [{"node": _site.map, "key": Site.Plan.META, "value": plan}], [], true)
	_message("Бордюр обновлён.")


func _ring_entry_curb_cards(road: Dictionary) -> void:
	var active := road.has("ring_curb_offset_m")
	var mode := _choice_card("Стыки въездов", ["Поперечный шов", "Бордюр по дуге кольца"], int(active))
	mode.name = "RingEntryCurbMode"
	var limit: float = Site.Plan.RING_CURB_MAX_OFFSET
	var offset := _numeric_card("Сдвиг бордюра на въездах", road.get("ring_curb_offset_m", 0.0), -limit, limit, 0.01, "м")
	offset.name = "RingEntryCurbOffset"
	offset.editable = active
	offset.tooltip_text = "Плюс сдвигает ряд внутрь полотна кольца. Минус — наружу."
	mode.item_selected.connect(func(index: int): offset.editable = index == 1)
	var apply := _button("Применить стыки въездов", "WorkshopCardButton")
	apply.name = "ApplyRingEntryCurb"
	apply.pressed.connect(func():
		offset.apply()
		_set_ring_entry_curb(road.id, mode.selected == 1, offset.value))
	_cards.add_child(apply)


func _set_ring_entry_curb(id: String, enabled: bool, offset: float) -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(id)
	if index < 0 or not plan.regions[index].get("closed_loop", false): return
	var road: Dictionary = plan.regions[index]
	if enabled:
		road.ring_curb_offset_m = offset
	elif not road.erase("ring_curb_offset_m"):
		return
	_commit_facade("Изменить стыки въездов", [], [{"node": _site.map, "key": Site.Plan.META, "value": plan}], [], true)
	_message("Стыки въездов обновлены.")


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
	_parallel_canal = CheckBox.new()
	_parallel_canal.text = "Каменный канал"
	_parallel_canal.tooltip_text = "Выкопать канал между дорогами и поставить каменные борта."
	_parallel_controls.add_child(_parallel_canal)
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
	_road_lift_toggle = CheckBox.new()
	_road_lift_toggle.name = "RaiseNextRoadPoint"
	_road_lift_toggle.text = "Поднять следующую точку"
	_road_lift_toggle.tooltip_text = "H · Подъём над землёй. Под полотном будет каменная кладка."
	_road_lift_toggle.toggled.connect(func(_raised: bool):
		_refresh_road_geometry()
		_plugin.update_overlays())
	_road_geometry.add_child(_road_lift_toggle)
	_road_lift_value = SpinBox.new()
	_road_lift_value.name = "RoadPointLift"
	_road_lift_value.min_value = 0.0
	_road_lift_value.max_value = 12.0
	_road_lift_value.step = 0.05
	_road_lift_value.value = 1.0
	_road_lift_value.suffix = "м над землёй"
	_road_lift_value.value_changed.connect(func(_value: float):
		_refresh_road_grade()
		_plugin.update_overlays())
	_road_geometry.add_child(_road_lift_value)
	_road_lift_apply = _button("Применить подъём", "WorkshopSegmentButton")
	_road_lift_apply.name = "ApplyRoadLift"
	_road_lift_apply.pressed.connect(_apply_road_lift)
	_road_geometry.add_child(_road_lift_apply)
	_road_span_toggle = CheckBox.new()
	_road_span_toggle.name = "StoneRoadSpan"
	_road_span_toggle.text = "Дорога через перепад"
	_road_span_toggle.tooltip_text = "Держит высоту между двумя сухими въездами. Опору можно выбрать ниже."
	_road_span_toggle.toggled.connect(func(_enabled: bool):
		_refresh_road_geometry()
		_plugin.update_overlays())
	_road_geometry.add_child(_road_span_toggle)
	_road_span_support = OptionButton.new()
	_road_span_support.name = "RoadSpanSupport"
	_road_span_support.add_item("Опора · Сплошная кладка")
	_road_span_support.add_item("Опора · Арка")
	_road_span_support.tooltip_text = "Кладка до земли или проём над перепадом."
	_road_span_support.item_selected.connect(func(_item: int):
		if _tool == "road_points":
			_change_road_structure()
		_refresh_road_geometry())
	_road_geometry.add_child(_road_span_support)
	_road_arch_count = SpinBox.new()
	_road_arch_count.name = "RoadArchCount"
	_road_arch_count.min_value = 1
	_road_arch_count.max_value = 8
	_road_arch_count.step = 1
	_road_arch_count.prefix = "Арки"
	_road_arch_count.tooltip_text = "Арки распределяются по пролёту. Между ними остаются каменные простенки."
	_road_geometry.add_child(_road_arch_count)
	_road_arch_count_apply = _button("Применить арки", "WorkshopSegmentButton")
	_road_arch_count_apply.name = "ApplyRoadArchCount"
	_road_arch_count_apply.pressed.connect(func():
		_change_road_structure()
		_refresh_road_geometry())
	_road_geometry.add_child(_road_arch_count_apply)
	_road_bridge_button = _button("Поставить мост…", "WorkshopSegmentButton")
	_road_bridge_button.tooltip_text = "Открывает инструмент «Мост» с выбором настила и ограждения."
	_road_bridge_button.pressed.connect(_set_tool.bind("bridge"))
	_road_geometry.add_child(_road_bridge_button)
	_road_wall_finish = OptionButton.new()
	_road_wall_finish.name = "RoadWallFinish"
	_road_wall_finish.tooltip_text = "Текстура стен и свода под дорогой."
	for id in [2, 1, 6, 11, 5]:
		_road_wall_finish.add_item(Site.Plot.WALL_FINISHES[id].title, id)
	_road_wall_finish.item_selected.connect(func(_item: int):
		if _tool == "road_points": _change_road_structure())
	_road_geometry.add_child(_road_wall_finish)
	_road_arch_width = SpinBox.new()
	_road_arch_width.name = "RoadArchWidth"
	_road_arch_width.min_value = 1.5
	_road_arch_width.max_value = 14.0
	_road_arch_width.step = 0.1
	_road_arch_width.value = 5.0
	_road_arch_width.prefix = "Арка"
	_road_arch_width.suffix = "м"
	_road_arch_width.tooltip_text = "Ширина арки вдоль верхней дороги. Оставьте запас по бокам нижнего полотна."
	_road_geometry.add_child(_road_arch_width)
	_road_arch_apply = _button("Арка у точки", "WorkshopSegmentButton")
	_road_arch_apply.name = "ApplyRoadArch"
	_road_arch_apply.pressed.connect(_change_road_structure.bind(1))
	_road_geometry.add_child(_road_arch_apply)
	_road_arch_remove = _button("Убрать арку", "WorkshopSegmentButton")
	_road_arch_remove.pressed.connect(_change_road_structure.bind(-1))
	_road_geometry.add_child(_road_arch_remove)
	_grade_label = Label.new()
	_grade_label.name = "RoadGrade"
	_road_geometry.add_child(_grade_label)
	_try_bridge_button = _button("Примерить мост", "WorkshopSegmentButton", "CSGBox3D")
	_try_bridge_button.name = "TryBridge"
	_try_bridge_button.hide()
	_try_bridge_button.pressed.connect(_try_road_bridge)
	_road_geometry.add_child(_try_bridge_button)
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
	var editable: bool = not road.is_empty() and _editable_canal(road.id) == null and not road.get("closed_loop", false) and _corner_index > 0 and _corner_index < road.points_m.size() - 1
	var can_raise := _tool == "curve" and not _path_points.is_empty() and not _road_span_toggle.button_pressed
	var structure: Dictionary = road.get("road_structure", {})
	var edit_span: bool = structure.get("span", false)
	var edit_structure: bool = road.has("road_lift_m") or edit_span
	var draw_structure := _tool == "curve" and (_road_span_toggle.button_pressed \
		or _road_lift_toggle.button_pressed or _path_lifts.count(0.0) < _path_lifts.size())
	_road_span_toggle.visible = _tool == "curve"
	_road_span_toggle.disabled = not _path_points.is_empty()
	_road_span_support.visible = edit_span or (_road_span_toggle.visible and _road_span_toggle.button_pressed)
	if edit_span:
		_road_span_support.select(1 if structure.get("auto_arch", true) else 0)
		_road_arch_count.set_value_no_signal(structure.get("arch_count", 1))
	_road_arch_count.visible = _road_span_support.visible and _road_span_support.selected == 1
	_road_arch_count_apply.visible = edit_span and _road_arch_count.visible
	_road_bridge_button.visible = _tool == "curve" and _path_points.is_empty()
	_road_wall_finish.visible = draw_structure or edit_structure
	if edit_structure:
		_road_wall_finish.select(_road_wall_finish.get_item_index(int(structure.get("finish", 2))))
	var edit_arch: bool = edit_structure and not edit_span \
		and _corner_index > 0 and _corner_index < road.points_m.size() - 1
	_road_arch_width.visible = edit_arch
	_road_arch_apply.visible = edit_arch
	_road_arch_remove.visible = edit_arch and not structure.get("openings", []).is_empty()
	var edit_lift: bool = _tool == "road_points" and not road.is_empty() and _editable_canal(road.id) == null \
		and not edit_span and not road.get("closed_loop", false) and not road.has("wall_join") \
		and _corner_index >= 0 and _corner_index < road.points_m.size() \
		and not (_corner_index == 0 and (road.has("road_end_join") or road.has("road_join"))) \
		and not (_corner_index == road.points_m.size() - 1 and road.has("road_finish_join"))
	_road_lift_toggle.visible = can_raise
	_road_lift_value.visible = (can_raise and _road_lift_toggle.button_pressed) or edit_lift
	_road_lift_apply.visible = edit_lift
	if edit_lift: _road_lift_value.set_value_no_signal(_road_lifts(road)[_corner_index])
	_road_geometry.visible = drawing or editable or edit_lift or edit_structure or _tool == "ring"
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
	return last + axis * (snappedf(delta.dot(axis), 0.5) if _snap_map_grid else delta.dot(axis))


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
	if _tool in ["curve", "road"]:
		var target := _site.road_endpoint(plan.regions, _pointer)
		if not target.is_empty():
			var profile := Site.Math.road_end_profile(target.road, target.end)
			profile.occupied = target.occupied
			profile.anchor_road = target.road.id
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
	var hint := {"point": target.point, "axis": axis, "width": host.parameters.width_m, "anchor_road": host.id}
	var opposite := _opposite_points(plan, target)
	if opposite.size() >= 2:
		var normal := Vector2(-axis.y, axis.x)
		hint.direction = -normal * signf(axis.cross(opposite[1] - opposite[0]))
	return hint


func _refresh_join_info() -> void:
	_join_info.hide()
	if not _active or _site == null or _tool not in ["road", "curve", "branch"]: return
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
	if road.get("road_structure", {}).get("span", false):
		var levels := _road_span_levels(road)
		if not levels.is_finite(): return
		var stations := Site.Math.road_frames(road, curve, 0.5)
		for i in range(1, stations.size()):
			var first := Site.Math.road_pavement_frame(road, stations[i - 1], profile, curve.get_closest_offset(stations[i - 1].origin))
			var last := Site.Math.road_pavement_frame(road, stations[i], profile, curve.get_closest_offset(stations[i].origin))
			var first_y := lerpf(levels.x, levels.y, curve.get_closest_offset(first.origin) / curve.get_baked_length()) + 0.10
			var last_y := lerpf(levels.x, levels.y, curve.get_closest_offset(last.origin) / curve.get_baked_length()) + 0.10
			for side in [-1.0, 0.0, 1.0]:
				var from: Vector2 = first.origin + first.x * side + _site.origin
				var to: Vector2 = last.origin + last.x * side + _site.origin
				_water_level_segment(overlay, camera, Vector3(from.x, first_y, from.y), Vector3(to.x, last_y, to.y), color)
		return
	var lift := Site.Math.road_lift_profile(road, curve)
	if not edges and lift == null:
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
		var from_lift := 0.0
		var to_lift := 0.0
		if lift != null:
			var length := curve.get_baked_length()
			from_lift = lift.sample(curve.get_closest_offset(first.origin) / length)
			to_lift = lift.sample(curve.get_closest_offset(next.origin) / length)
		_segment(overlay, camera, first.origin, next.origin, color, from_lift, to_lift)
		for side in [-1.0, 1.0]:
			var a: Vector2 = first.origin + first.x * side
			var b: Vector2 = next.origin + next.x * side
			_segment(overlay, camera, a, b, color, from_lift, to_lift)
			if to_lift > 0.05 and i % 3 == 0:
				var ground := _site.global_surface(b)
				if ground.is_finite(): _water_level_segment(overlay, camera, ground, ground + Vector3.UP * to_lift, OUTLINE)
		first = next
	if lift != null:
		var amounts: PackedFloat32Array = road.road_lift_m
		for i in amounts.size():
			if amounts[i] <= 0.0: continue
			var at := _road_handle_position(road.points_m[i], null, amounts[i])
			if at.is_finite() and not camera.is_position_behind(at):
				_draw_overlay_marker(overlay, camera.unproject_position(at), OUTLINE, "+%.2f м · камень" % amounts[i])


func _road_lifts(road: Dictionary) -> PackedFloat32Array:
	var saved: PackedFloat32Array = road.get("road_lift_m", PackedFloat32Array())
	if not saved.is_empty(): return saved.duplicate()
	var lifts := PackedFloat32Array()
	lifts.resize(road.points_m.size())
	return lifts


func _apply_road_lift() -> void:
	var road := _selected_road()
	if road.is_empty() or _corner_index < 0 or _corner_index >= road.points_m.size(): return
	var lifts := _road_lifts(road)
	lifts[_corner_index] = _road_lift_value.value
	_build_road(road.points_m, road.id, {}, false, PackedFloat32Array(), {}, lifts)


func _change_road_structure(arch := 0) -> void:
	var road := _selected_road()
	if road.is_empty(): return
	var structure: Dictionary = road.get("road_structure", {}).duplicate(true)
	if not road.has("road_lift_m") and not structure.get("span", false): return
	structure.finish = _road_wall_finish.get_selected_id()
	if structure.get("span", false):
		structure.auto_arch = _road_span_support.selected == 1
		structure.arch_count = int(_road_arch_count.value)
		if not structure.auto_arch: structure.openings = []
	if arch != 0:
		if _corner_index <= 0 or _corner_index >= road.points_m.size() - 1: return
		var curve := Site.Math.road_curve(road)
		var fraction := curve.get_closest_offset(road.points_m[_corner_index]) / curve.get_baked_length()
		var openings: Array = structure.get("openings", []).duplicate()
		for index in range(openings.size() - 1, -1, -1):
			if absf(openings[index].x - fraction) * curve.get_baked_length() < openings[index].y * 0.5:
				openings.remove_at(index)
				break
		if arch > 0: openings.append(Vector2(fraction, _road_arch_width.value))
		elif openings == structure.get("openings", []):
			_message("Выберите точку рядом с существующей аркой.")
			return
		structure.openings = openings
	_build_road(road.points_m, road.id, {}, true, PackedFloat32Array(), {}, PackedFloat32Array(), structure)


func _road_span_structure() -> Dictionary:
	return {"span": true, "auto_arch": _road_span_support.selected == 1,
		"arch_count": int(_road_arch_count.value), "finish": _road_wall_finish.get_selected_id()}


func _draft_road() -> Dictionary:
	if _path_points.is_empty(): return {}
	if _tool == "ring": return _ring_draft(_pointer)
	var points := _path_points.duplicate()
	var cursor := _snap_road_point(_pointer) if _pointer.is_finite() else Vector2.INF
	if _pointer.is_finite() and _tool in ["road", "curve"]:
		cursor = Levels.quay_gate(_site, _pointer).get("point", cursor)
	var span := _tool == "curve" and _road_span_toggle.button_pressed
	var finish := _road_finish_anchor(_pointer, [_path_join.get("host", "")]) if _tool == "branch" or span else {}
	if span and finish.is_empty() and cursor.is_finite():
		finish = _span_end_anchor(_site.read_plan(), cursor)
	if not finish.is_empty(): cursor = finish.point
	var append_point := cursor.is_finite() and points[-1].distance_to(cursor) >= 1.0
	if append_point: points.append(cursor)
	if points.size() < 2: return {}
	var width := 6.0 if int(_choices.get(_tool, 0)) >= Site.ROAD_SURFACES.size() else 3.0
	var road := {"points_m": points, "parameters": {"width_m": width, "edge_m": 0.5}}
	if not _path_existing.is_empty(): road.id = _path_existing
	if _path_join.has("end"): road.road_end_join = _path_join
	if span:
		road.road_structure = _road_span_structure()
		if not finish.is_empty(): road.road_finish_join = {"host": finish.host, "fraction": finish.fraction}
		var plan := _site.read_plan()
		road.span_preview_lift = Vector2(_site.road_lift_at(_road_link_host(plan, _path_join), points[0]),
			_site.road_lift_at(_road_link_host(plan, finish), points[-1]))
	if _tool == "curve" and _path_lifts.size() == _path_points.size() and not span:
		var lifts := _path_lifts.duplicate()
		if append_point: lifts.append(_road_lift_value.value if _road_lift_toggle.button_pressed else 0.0)
		if lifts.count(0.0) < lifts.size():
			road.road_lift_m = lifts
			road.road_structure = {"finish": _road_wall_finish.get_selected_id()}
	if _tool in ["road", "curve"] and not road.has("road_lift_m"):
		var structure := _quay_road_structure(points, road.get("road_structure", {}), true)
		if structure.has("quay_entry"): road.road_structure = structure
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


func _road_span_lifts(road: Dictionary) -> Vector2:
	if road.has("span_preview_lift"): return road.span_preview_lift
	var start: Dictionary = road.get("road_end_join", road.get("road_join", {}))
	var finish: Dictionary = road.get("road_finish_join", {})
	if start.is_empty() and finish.is_empty(): return Vector2.ZERO
	var plan: Resource = Site.Plan.read(_site.map)
	if plan == null: return Vector2.ZERO
	return Vector2(_site.road_lift_at(_road_link_host(plan, start), road.points_m[0]),
		_site.road_lift_at(_road_link_host(plan, finish), road.points_m[-1]))


func _road_span_levels(road: Dictionary) -> Vector2:
	return _site.road_span_levels(road, _road_span_lifts(road)) + Vector2.ONE * _site.props.global_position.y


func _road_point_preview(road: Dictionary) -> Dictionary:
	var preview := road.duplicate()
	var points: PackedVector2Array = _road_drag.get("points", road.points_m)
	preview.points_m = points
	if points.size() != road.points_m.size() and road.has("road_widths_m"):
		preview.road_widths_m = Site.Math.road_widths_for_points(road, points)
	if is_finite(_road_width_preview) and _corner_index >= 0 and _corner_index < points.size():
		var widths: PackedFloat32Array = preview.get("road_widths_m", PackedFloat32Array()).duplicate()
		widths.resize(points.size())
		widths[_corner_index] = _road_width_preview
		preview.road_widths_m = widths
	if _road_drag.has("junction") and preview.has("corner_radii_m"):
		preview.corner_radii_m = _road_drag.radii
	if is_finite(_corner_preview) and _corner_index > 0 and _corner_index < points.size() - 1:
		var radii := Site.Math.road_radii(preview)
		radii[_corner_index] = _corner_preview
		preview.corner_radii_m = radii
	if preview.get("road_structure", {}).get("span", false):
		preview.span_preview_lift = _road_span_lifts(preview)
	return preview


func _refresh_road_grade() -> void:
	var road := {}
	if _active and _site != null:
		if _tool == "road_points":
			var selected: Dictionary = _road_drag.road if _road_drag.has("junction") else _selected_road()
			if not selected.is_empty() and _road_drag.get("error", "").is_empty() and _editable_canal(selected.id) == null:
				road = _road_point_preview(selected)
		elif _tool in ROAD_TOOLS:
			road = _draft_road()
	if not road.is_empty() and _tool == "parallel": road.gap_m = _parallel_gap.value
	var passage_plan: Resource = Site.Plan.read(_site.map) if not road.is_empty() and _tool in ["road", "curve", "road_points"] else null
	if road != _grade_road or passage_plan != _road_passage_plan:
		_grade_road = road
		_road_passage_plan = passage_plan
		_grade = {}
		_road_passage = {}
		_through_preview = {}
		_upper_crossings.clear()
		if is_instance_valid(_crossing_timer): _crossing_timer.stop()
		_parallel_layout = {}
		if not road.is_empty():
			if _tool == "parallel":
				_parallel_layout = Site.Math.parallel_roads(road.points_m, road.parameters.width_m, road.gap_m, _site.extent)
				_grade = _parallel_grade(_parallel_layout.get("roads", []))
			else:
				_grade = _site.road_grade(road)
				if passage_plan != null:
					_road_passage = _site.road_passage(road, passage_plan.regions)
					if _tool in ["road", "curve"] and _path_existing.is_empty():
						var crossings := _site.road_crossings(road, passage_plan.regions)
						_through_preview = _site.through_crossing(road, crossings, passage_plan.regions)
						for item: Dictionary in crossings:
							if item.kind == "over": _upper_crossings.append(item)
						if not _upper_crossings.is_empty() and is_instance_valid(_crossing_timer): _crossing_timer.start()
	_parallel_apply.disabled = _path_points.size() < 2
	_parallel_note.visible = _tool == "parallel" and _parallel_layout.has("error")
	if _parallel_note.visible: _parallel_note.text = _parallel_layout.error
	_show_road_grade()


func _show_road_grade() -> void:
	_grade_label.visible = not _grade.is_empty()
	var crossings: PackedVector2Array = _grade.get("water", PackedVector2Array())
	_try_bridge_button.visible = not crossings.is_empty() and _tool in ["road", "curve", "branch"] \
		and _path_existing.is_empty() and _grade_road.get("points_m", PackedVector2Array()).size() == 2
	if _grade.is_empty():
		if _tool == "road": _road_geometry.hide()
		return
	_road_geometry.show()
	var warning: bool = _grade.gaps or not _grade.warnings.is_empty() or _road_passage.has("error") or _through_preview.has("error")
	_grade_label.modulate = Color("ffb27a") if warning else Color.WHITE
	var detail := "Уклон до %.0f%% на %.1f м" % [_grade.max_percent, _grade.window] if _grade.max_percent >= 0.0 else "Уклон недоступен"
	if not crossings.is_empty():
		detail += " · дорога пересекает воду"
	elif _grade.gaps:
		detail += " · есть разрыв сухой опоры"
	elif not _grade.warnings.is_empty():
		detail += " · ориентир %.0f%% · проверьте въезд" % _grade.limit
	if not _through_preview.is_empty(): detail += " · " + _through_preview.get("error", "Перекрёсток")
	if not _road_passage.is_empty(): detail += " · " + _road_passage_label(_road_passage)
	elif not _upper_crossings.is_empty(): detail += " · Пролёт над дорогой"
	_grade_label.text = detail


func _try_road_bridge() -> void:
	if not _try_bridge_button.visible: return
	var points: PackedVector2Array = _grade_road.points_m
	var first := points[0]
	var last := points[1]
	var regions: Array = _site.read_plan().regions
	var start := Grade.bridge_anchor(regions, first, _path_join.get("host", ""))
	if start.link.is_empty() and not _site.crossing_floor(start.point).is_finite():
		_message("Для начала моста поставьте первую точку на дорогу или на сухой берег.")
		return
	var finish := Grade.bridge_anchor(regions, last)
	var preview := Grade.bridge_draft(_site, regions, start, finish, _bridge_bend, _bridge_rise)
	if preview.has("error"):
		_message(preview.error)
		return
	var draft := {"tool": _tool, "points": _path_points.duplicate(), "join": _path_join.duplicate(true),
		"radii": _path_radii.duplicate(), "lifts": _path_lifts.duplicate(), "pointer": _pointer}
	_set_tool("bridge")
	_bridge_offer = draft
	_bridge_start = start
	_bridge_hover = finish
	_bridge_pointer = last
	_bridge_preview = preview
	_refresh_cards()
	_message("Проверьте пролёт. «Построить этот мост» применяет, Esc возвращает к дороге.")
	_plugin.update_overlays()


func _cancel_road_bridge() -> void:
	var draft := _bridge_offer.duplicate(true)
	_set_tool(draft.tool)
	_path_points = draft.points
	_path_join = draft.join
	_path_radii = draft.radii
	_path_lifts = draft.lifts
	_pointer = draft.pointer
	_refresh_cards()
	_refresh_road_grade()
	_plugin.update_overlays()


func _measure_draft_overpass() -> void:
	if _upper_crossings.is_empty() or _grade_road.is_empty() or _road_passage_plan == null: return
	var road := _grade_road
	var join: Dictionary = road.get("road_end_join", {})
	var finish: Dictionary = road.get("road_finish_join", {})
	var built := _site.make_road(_next_id(_road_passage_plan, "road"), road.points_m, int(_choices.get(_tool, 0)), join,
		Site.Math.road_radii(road), _road_link_host(_road_passage_plan, join), false, finish,
		road.get("road_lift_m", PackedFloat32Array()), road.get("road_structure", {}),
		_road_link_host(_road_passage_plan, finish), false)
	if built.has("error"):
		var item := _upper_crossings[0]
		var at: Vector2 = item.point + _site.origin
		_road_passage = {"point": Vector3(at.x, item.height, at.y), "height": 0.0, "error": built.error}
	else:
		for item in _upper_crossings:
			var passage := _site.road_passage(item.host, [built.region], built.node)
			if passage.has("error") or not passage.is_empty() and passage.height < _road_passage.get("height", INF):
				_road_passage = passage
			if _road_passage.has("error"): break
		built.node.free()
	_show_road_grade()
	_plugin.update_overlays()


func _road_passage_label(passage: Dictionary) -> String:
	return passage.get("error", "Зазор под аркой %.2f м" % passage.height)


func _draw_road_passage(overlay: Control, camera: Camera3D, passage: Dictionary) -> void:
	if passage.is_empty(): return
	var floor_point: Vector3 = passage.point
	if camera.is_position_behind(floor_point): return
	var blocked := passage.has("error")
	var color := Color("f18b78") if blocked else Color("9cdfff")
	var ceiling := floor_point + Vector3.UP * float(passage.height)
	_water_level_segment(overlay, camera, floor_point, ceiling, color)
	_draw_overlay_marker(overlay, camera.unproject_position(ceiling), color, _road_passage_label(passage))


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


func _message(text: String) -> void:
	_status.text = text


func _choose(variant: int) -> void:
	if _tool == "house": _house_variant.clear()
	var previous := int(_choices.get(_tool, 0))
	_choices[_tool] = variant
	if _tool == "traversal":
		_refresh_cards()
		return
	if _tool in TERRACE_TOOLS:
		if _tool == "stairs" and (variant >= 2) != (previous >= 2) and not _path_points.is_empty():
			_reset_pointer()
		_refresh_terrace_preview()
		_refresh_cards()
		_plugin.update_overlays()
		return
	if _tool == "bridge" and is_instance_valid(_bridge_rail_target):
		_refresh_cards()
		return
	if _tool == "quarter":
		if variant != previous: _preview_quarter()
		else: _refresh_cards()
		return
	if _room_props != null:
		_choose_room_card(variant)
		return
	if _tool == "decor":
		var mount := _decor_mount()
		if not _decor_draft.is_empty():
			_decor_draft = _decor_target(_decor_draft)
		elif mount != null and _decor_placement.is_empty() and _decor_variant(mount) != variant:
			_decor_draft = _decor_target({"wall": mount.get_parent(), "local": mount.position, "side": Facade.mount_side(mount), "action": "replace"})
		_refresh_cards()
		if not _decor_draft.is_empty(): _message(_decor_draft.get("error", "Вариант выбран · Enter подтвердить · Esc отменить."))
		_plugin.update_overlays()
		return
	if _mode == 1 and _tool in ["wall", "window", "door"]:
		_apply_facade_card(variant)
		return
	if _tool == "roof" and not _selected.is_empty():
		_edit_house_style(variant)
		_refresh_cards()
		return
	if _tool == "road_points":
		_change_road_profile(_selected, variant, "surface")
		_refresh_cards()
		return
	if _tool == "road" and not _selected.is_empty() and _path_points.is_empty() and _road_drag.is_empty():
		var road := _site.find_piece(Site.ROAD, _selected)
		if road != null:
			_change_road_profile(_selected, variant, "profile")
			_refresh_cards()
			return
	_refresh_cards()
	_message(INSTRUCTIONS[_tool])


func forward_input(camera: Camera3D, event: InputEvent) -> int:
	if not _active: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _mode == 1 and _tool in FACADE_PLACEMENT_TOOLS and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not event.is_command_or_control_pressed() and not event.alt_pressed and _facade_has_draft():
			_confirm_facade_placement()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_ESCAPE and (_facade_has_draft() or _moving_opening or not _decor_placement.is_empty()):
			_cancel_facade_placement()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _traversal_gizmo:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER] \
				and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
			_finish_traversal_gizmo()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _mode == 0 and _tool == "select": return _selection_input(camera, event)
	if _mode == 0 and event is InputEventMouse:
		_track_construction_cursor(camera, event)
	if _tool == "traversal": return _traversal_input(camera, event)
	if _tool == "house" and _house_moving: return _house_move_input(camera, event)
	if _tool == "room_wall": return _room_wall_input(camera, event)
	if _tool == "room_split" and event is InputEventKey and event.pressed and event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		_room_first = Vector2.INF
		_room_split_preview.clear()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _tool in ["contour", "open_contour"]: return _contour_input(camera, event)
	if _tool == "level":
		_camera = camera
		return _level_input(camera, event)
	if _tool == "wall" and _drawing_yard_wall:
		return _yard_wall_input(camera, event)
	if _tool == "wall" and _wall_move_input(camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "stairs" and _stair_edit_input(camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "road_points":
		if (is_finite(_corner_preview) or is_finite(_road_width_preview)) \
				and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_corner_preview = NAN
			_road_width_preview = NAN
			_refresh_cards()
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
		if _tool == "curve" and _road_lift_toggle.visible and event.physical_keycode == KEY_H \
				and not event.is_command_or_control_pressed() and not event.alt_pressed:
			_road_lift_toggle.button_pressed = not _road_lift_toggle.button_pressed
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "curve" and event.keycode == KEY_BACKSPACE and not _path_points.is_empty() \
				and (_path_existing.is_empty() or _path_points.size() > _selected_path_size()):
			_path_points.remove_at(_path_points.size() - 1)
			_path_radii.remove_at(_path_radii.size() - 1)
			if not _path_lifts.is_empty(): _path_lifts.remove_at(_path_lifts.size() - 1)
			if _path_points.is_empty(): _reset_pointer()
			_refresh_road_geometry()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "roadside" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _row_settings.is_empty():
			_commit_roadside()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "bridge" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and is_instance_valid(_bridge_rail_target):
			if _bridge_rail_target.has_meta(Site.Plot.BRIDGE_PROFILE_META): _commit_bridge_profile()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "hedge":
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
				_commit_hedge()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			if event.keycode == KEY_BACKSPACE and not _path_points.is_empty():
				_path_points.remove_at(_path_points.size() - 1)
				_plugin.update_overlays()
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "river" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _path_points.size() >= 2:
			_commit_river(false)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _tool == "river" and event.keycode == KEY_BACKSPACE and _river_id.is_empty() and not _path_points.is_empty():
			var levels: Dictionary = _river_settings.get("point_levels", {})
			var widths: Dictionary = _river_settings.get("point_widths", {})
			levels.erase(_path_points.size() - 1)
			widths.erase(_path_points.size() - 1)
			_path_points.remove_at(_path_points.size() - 1)
			_river_link = {}
			if _path_points.is_empty(): _river_source_host = ""
			elif levels.has(_path_points.size() - 1): _river_settings.end_m = levels[_path_points.size() - 1]
			_refresh_river_preview()
			_refresh_cards()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _tool == "lot" and not _lot_edit.is_empty():
			_commit_lot_edit()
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
			var lifts := _path_lifts.duplicate()
			if _path_reversed:
				points.reverse()
				radii.reverse()
				lifts.reverse()
			var structure := {}
			if _tool == "curve":
				if _road_span_toggle.button_pressed:
					structure = _road_span_structure()
					lifts.clear()
				elif lifts.count(0.0) < lifts.size():
					structure.finish = _road_wall_finish.get_selected_id()
			_build_road(points, _path_existing, _path_join, false, radii, {}, lifts, structure)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _furnish_applying and _tool == "room_furnish_plan":
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not _furnish_room_preview.is_empty() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_furnish_room()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _room_template != null and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_room_template()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not _room_item_mode.is_empty() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_room_item_mode = ""
		_message(INSTRUCTIONS[_tool])
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "room_stair" and _room_stair_start.is_finite() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_room_stair_start = Vector2.INF
		_sync_room_slice()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool in ["room_contour", "room_platform"] and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_BACKSPACE and not _room_draft.is_empty():
			_room_draft.remove_at(_room_draft.size() - 1)
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_ESCAPE and not _room_draft.is_empty():
			_room_draft.clear()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if not _bridge_offer.is_empty():
			_cancel_road_bridge()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _splitting_wall or _editing_house_corners:
			_splitting_wall = false
			_editing_house_corners = false
			_refresh_cards()
			_message(INSTRUCTIONS.wall)
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _decor_placement.is_empty():
			_decor_placement = ""
			_message("Размещение отменено.")
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _placing_hatch:
			_placing_hatch = false
			_message(INSTRUCTIONS.basement_entry)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _moving_opening:
			_moving_opening = false
			_message("Перенос отменён.")
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if not _path_points.is_empty() or not _bridge_start.is_empty() or is_instance_valid(_terrace_selected) or _room_first.is_finite() or not _quarter_lots.is_empty() or not _lot_edit.is_empty() or not _row_settings.is_empty() or is_instance_valid(_bridge_rail_target):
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
	if _tool == "select_inside":
		if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
		var hit := Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		if not hit.is_empty():
			var house := (hit.wall as Node3D).get_parent() as Node3D
			if house != null:
				_selected = str(house.get_meta(Site.HOUSE))
				if house.has_meta(Rooms.SHELL_META) or house.has_node(NodePath(Rooms.ENTRY)):
					_open_house_interior()
				else:
					_message("У этого дома пока нет комнат. Создать интерьер можно в «Снаружи».")
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _room_props != null:
		if _tool in ["room_balcony", "room_basement_entry"]: return _select_room_balcony(camera, event)
		if _tool == "room_finish": return _select_room_finish(camera, event)
		if _tool == "room_decor": return _select_room_shelf(camera, event)
		if _tool == "room_surface": return _room_surface_input(event, ray, direction, camera.far)
		if _tool == "room_window": return _select_room_window(camera, event)
		if _tool == "room_passage": return _select_room_passage(camera, event)
		if _tool == "room_platform_rail": return _select_platform_rail(camera, event)
		return _room_input(camera, event, ray, direction)
	if _mode == 1 and _tool in FACADE_TOOLS:
		_facade_hover = Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		_plugin.update_overlays()
		if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
		if _tool == "decor":
			var mount := Facade.pick_mount(_site.props, Site.HOUSE, ray, direction, camera.far, _facade_hover) if _decor_placement.is_empty() else null
			_decor_click(_facade_hover, mount)
		elif _splitting_wall:
			_split_facade_wall(_facade_hover)
		elif _moving_opening:
			var target := _opening_target(_facade_hover)
			if target.has("error"): _message(target.error)
			else:
				_opening_move_hit = _facade_hover.duplicate()
				_sync_facade_actions()
				_message("Место переноса выбрано · Enter подтвердить · Esc отменить.")
		else:
			_select_facade(_facade_hover)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool in ["house", "roof", "approach"] and event is InputEventMouseButton:
		var hit := Facade.pick(_site.props, Site.HOUSE, ray, direction, camera.far)
		if not hit.is_empty():
			_selected = str(hit.wall.get_parent().get_meta(Site.HOUSE))
			_refresh_cards()
			_message("Перенос, габариты и интерьер доступны снизу." if _tool == "house" else INSTRUCTIONS[_tool])
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	var hit := _construction_hit(ray, direction, camera.far)
	var surface: Vector3 = hit.get("position", Vector3.INF)
	if _mode == 0: _surface_cursor = _cursor_marker(hit, surface, _construction_coords(surface), 0.0)
	if _tool == "bridge":
		if not _bridge_offer.is_empty():
			_surface_cursor.clear()
			return EditorPlugin.AFTER_GUI_INPUT_PASS
		if event is InputEventMouseButton and event.shift_pressed:
			_select_bridge_rail(ray, direction, camera.far)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _bridge_is_pier and not _bridge_start.is_empty():
			var water := Watercourse.pick_surface(_site, ray, direction, surface, camera.far, [])
			if water.has("position"):
				surface = water.position
				_surface_cursor = _cursor_marker({"kind": "Вода", "normal": Vector3.UP},
					surface, _construction_coords(surface), 0.0)
		_update_bridge_pointer(_site.coords(surface) if surface.is_finite() else Vector2.INF, hit.get("road", ""))
		_bridge_grid_anchor()
		if event is InputEventMouseButton: _bridge_click()
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS if event is InputEventMouseMotion else EditorPlugin.AFTER_GUI_INPUT_STOP
	var previous_pointer := _pointer
	var previous_host := _river_hover_host
	if _tool == "water_level":
		var water_hit := Watercourse.pick_surface(_site, ray, direction, surface, camera.far, [])
		if water_hit.has("position"):
			var water_at: Vector3 = water_hit.position
			_surface_cursor = _cursor_marker({"kind": "Вода", "normal": Vector3.UP},
				water_at, _construction_coords(water_at), 0.0)
		else:
			_surface_cursor.clear()
		if event is InputEventMouseButton:
			if water_hit.has("position"):
				_water_level_target = Watercourse.lake_at(_site, _site.coords(water_hit.position))
				if _water_level_target.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_STOP
				_water_level_value = _water_level_target.level
				_refresh_cards()
				_preview_water_level(_water_level_value)
			else:
				_message(INSTRUCTIONS.water_level)
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS if event is InputEventMouseMotion else EditorPlugin.AFTER_GUI_INPUT_STOP
	if _tool == "river":
		_river_hover_water = Watercourse.pick_surface(_site, ray, direction, surface, camera.far, _river_targets)
		_river_hover_host = _river_hover_water.get("host", "")
		surface = _river_hover_water.get("position", surface)
	var snap := _map_grid_step()
	if _tool == "roadside" or (_tool == "river" and not _river_hover_water.is_empty()): snap = 0.0
	_pointer = _construction_coords(surface, snap)
	if _mode == 0 and surface.is_finite():
		_surface_cursor = _cursor_marker(hit, surface, _pointer, snap)
		if _tool == "river" and not _river_hover_water.is_empty():
			_surface_cursor.kind = "Вода"
			_surface_cursor.normal = Vector3.UP
			_surface_cursor.linked = not _river_hover_host.is_empty()
	if event is InputEventMouseMotion:
		if _tool in ["curve", "branch"]: _refresh_join_info()
		if _tool in ROAD_TOOLS:
			_refresh_road_grade()
			_road_grid_anchor()
		if _tool in TERRACE_TOOLS and _pointer != previous_pointer: _refresh_terrace_preview()
		if _tool == "river" and (_pointer != previous_pointer or _river_hover_host != previous_host):
			if _river_point >= 0:
				_refresh_river_preview(true)
			else:
				_refresh_river_cursor()
		_lot_preview = {}
		if _tool == "lot" and _lot_edit.is_empty() and _pointer.is_finite():
			var result := _draft_lot("preview", _site.read_plan().regions, _pointer, int(_choices.get("lot", 0)))
			_lot_preview = result.get("region", {})
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _pointer.is_finite():
		if _tool == "lot" and not _lot_edit.is_empty() and event.shift_pressed:
			_pick_lot_entrance(_pointer)
		elif _tool in TERRACE_TOOLS and event.shift_pressed:
			_select_terrace(_pointer)
		elif _tool == "roadside":
			_roadside_click(_pointer, event.shift_pressed, camera, event.position)
		elif _tool == "river" and event.shift_pressed:
			_select_river(_pointer)
		else:
			_click(_pointer)
	else:
		_message("Щёлкните по видимой опоре.")
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _selection_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_selection_options.clear()
		_selection_target = {}
		_selection_hover = {}
		_refresh_cards()
		_message(INSTRUCTIONS.select)
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed \
			or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	_selection_options = _map_selection_hits(camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	_selection_target = _selection_options[0] if _selection_options.size() == 1 else {}
	_measure_selection_box(_selection_target)
	_selection_hover = {}
	_selected = ""
	_refresh_cards()
	_message(INSTRUCTIONS.select if _selection_options.is_empty() else
		("Выберите действие." if _selection_options.size() == 1 else "Выберите объект внизу. Наведение подсвечивает его на карте."))
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _map_selection_hits(ray: Vector3, direction: Vector3, limit: float) -> Array[Dictionary]:
	var plan := _site.read_plan()
	var ground := ObjectBrush.terrain_intersection(_site.terrain, ray, direction, limit)
	var end := ray + direction * (minf(limit, ray.distance_to(ground) + 0.05) if ground.is_finite() else limit)
	var options := _selection_mesh_hits(ray, end, plan)
	if not options.is_empty() and options[0].kind == "bridge" \
			and not options.any(func(item: Dictionary): return item.kind in ["river", "canal"]):
		var deck: Vector3 = options[0].position
		var floor: float = _site.surface_height(deck)
		if is_finite(floor) and deck.y > floor:
			options.append_array(_selection_mesh_hits(deck, Vector3(deck.x, floor - 0.05, deck.z), plan, true))
	if options.is_empty() and ground.is_finite():
		var road := _road_at(plan, _site.coords(ground), [], true)
		if not road.is_empty():
			options.append(_selection_region("road", road, _site.find_piece(Site.ROAD, road.id)))
	var lot := _site.lot_at(plan.regions, _site.coords(ground)) if ground.is_finite() else {}
	for item in options:
		if item.kind == "house" or item.kind == "lot":
			var index: int = plan.index_of(item.id)
			if index >= 0:
				lot = plan.regions[index]
				break
	if not lot.is_empty() and not options.any(func(item: Dictionary): return item.kind == "lot" and item.id == lot.id):
		options.append(_selection_region("lot", lot))
	return options


func _selection_mesh_hits(first: Vector3, last: Vector3, plan: Resource, only_water := false) -> Array[Dictionary]:
	var found := {}
	var scenario := _site.props.get_world_3d().scenario
	for object_id in RenderingServer.instances_cull_ray(first, last, scenario):
		var mesh := instance_from_id(object_id) as MeshInstance3D
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree() or not _site.props.is_ancestor_of(mesh):
			continue
		var candidate := _selection_owner(mesh, plan)
		if candidate.is_empty() or (only_water and (candidate.kind not in ["river", "canal"] or mesh.name != &"Вода")):
			continue
		var hit := ObjectBrush.PlacementMath.mesh_surface_hit(mesh, first, last)
		if hit.is_empty(): continue
		candidate.position = hit.position
		candidate.distance = first.distance_to(hit.position)
		var key := [candidate.kind, candidate.id]
		if not found.has(key) or candidate.distance < found[key].distance:
			found[key] = candidate
	var hits: Array[Dictionary] = []
	hits.assign(found.values())
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	return hits


func _selection_owner(mesh: MeshInstance3D, plan: Resource) -> Dictionary:
	var node: Node = mesh
	while node != null and node != _site.props:
		for entry in [[Site.HOUSE, "house"], [Site.ROAD, "road"], [Site.LOT_FENCE, "lot"], [Watercourse.TAG, "river"]]:
			var id: String = str(node.get_meta(entry[0], ""))
			var index: int = plan.index_of(id) if not id.is_empty() else -1
			if index >= 0 and plan.regions[index].get("enabled", true):
				return _selection_region(entry[1], plan.regions[index], node)
		if node is StaticBody3D and node.get_meta(Site.Plot.BRIDGE_STYLE_META, false) is String:
			var title := "Причал" if node.get_meta(Site.Plot.BRIDGE_PROFILE_META, {}).get("pier", false) else "Мост"
			return {"kind": "bridge", "node": node, "id": _site.props.get_path_to(node), "title": title}
		if node is Path3D and node.has_meta(Watercourse.LEGACY):
			return {"kind": "canal", "node": node, "id": "@/" + str(_site.props.get_path_to(node)), "title": "Канал"}
		if node.get_script() == TraversalRoute:
			var route_kind: int = node.route_mode
			var title: String = ["Канат", "Лиана", "Труба", "Верёвка", "Ледяной спуск"][route_kind]
			return {"kind": "traversal", "node": node, "id": _site.props.get_path_to(node), "title": title}
		node = node.get_parent()
	return {}


func _selection_region(kind: String, region: Dictionary, node: Node = null) -> Dictionary:
	var labels := {"house": "Дом", "lot": "Участок", "road": "Дорога", "river": "Река"}
	var title: String = region.get("name", "")
	var type: String = labels[kind]
	return {"kind": kind, "node": node, "id": region.id, "region": region,
		"title": type if title.is_empty() else (title if kind != "house" and title.begins_with(type) else type + " · " + title)}


func _selection_cards() -> void:
	_caption.text = "Выбор" if _selection_target.is_empty() else _selection_target.title
	if _selection_target.is_empty():
		for candidate in _selection_options:
			var choice := _button(candidate.title, "WorkshopCardButton", "ToolSelect")
			choice.mouse_entered.connect(_preview_selection.bind(candidate))
			choice.mouse_exited.connect(_preview_selection.bind({}))
			choice.pressed.connect(_choose_selection.bind(candidate))
			_cards.add_child(choice)
		return
	if _selection_options.size() > 1:
		var back := _button("Другой объект", "WorkshopSegmentButton")
		back.pressed.connect(_choose_selection.bind({}))
		_cards.add_child(back)
	var item := _selection_target
	var title: String = {"lot": "Править участок", "house": "Снаружи", "bridge": "Настроить мост"}.get(item.kind, "Править точки")
	var edit := _button(title, "WorkshopPrimaryButton")
	edit.pressed.connect(_edit_map_selection.bind(item, false))
	_cards.add_child(edit)
	if item.kind == "house" and is_instance_valid(item.node):
		var inside := _button("Внутри", "WorkshopSegmentButton")
		inside.disabled = not item.node.has_meta(Rooms.SHELL_META) and not item.node.has_node(NodePath(Rooms.ENTRY))
		inside.tooltip_text = "Комнаты можно добавить в инструменте «Снаружи»." if inside.disabled else ""
		inside.pressed.connect(_edit_map_selection.bind(item, true))
		_cards.add_child(inside)
		_house_mesh_card(item.node)


func _preview_selection(item: Dictionary) -> void:
	_measure_selection_box(item)
	_selection_hover = item
	_plugin.update_overlays()


func _choose_selection(item: Dictionary) -> void:
	_measure_selection_box(item)
	_selection_target = item
	_selection_hover = {}
	_refresh_cards()
	_message("Выберите объект." if item.is_empty() else "Выберите действие.")
	_plugin.update_overlays()


func _edit_map_selection(item: Dictionary, interior: bool) -> void:
	if item.kind != "lot" and (not is_instance_valid(item.node) or not _site.props.is_ancestor_of(item.node)):
		_message("Объект изменился. Выберите его заново на карте.")
		return
	match item.kind:
		"house":
			_selected = item.id
			_set_mode(1)
			if interior: _open_house_interior()
		"lot":
			var plan := _site.read_plan()
			var index: int = plan.index_of(item.id)
			if index < 0: return
			_set_tool("lot")
			_select_lot_edit(plan.regions[index])
		"road":
			_set_tool("road_points")
			_selected = item.id
			_refresh_cards()
		"bridge":
			_set_tool("bridge")
			_edit_picked_bridge(item.node)
		"river", "canal":
			_set_tool("river")
			_edit_picked_water(item)
		"traversal":
			_set_tool("traversal")
			_select_traversal(item.node)
	_plugin.update_overlays()


func _measure_selection_box(item: Dictionary) -> void:
	if item.get("kind") not in ["house", "bridge"] or item.has("box") or not is_instance_valid(item.node):
		return
	var box := AABB()
	var has_mesh := false
	for mesh: MeshInstance3D in item.node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		var bounds := mesh.global_transform * mesh.get_aabb()
		box = box.merge(bounds) if has_mesh else bounds
		has_mesh = true
	if has_mesh: item.box = box


func _draw_map_selection(overlay: Control, camera: Camera3D) -> void:
	var item := _selection_hover if not _selection_hover.is_empty() else _selection_target
	if item.is_empty(): return
	if item.kind == "lot":
		_outline(overlay, camera, Site.Math.plan_controls(item.region), SELECTED)
		return
	if not is_instance_valid(item.node) or not item.node.is_inside_tree(): return
	if item.kind == "road":
		_draw_road_line(overlay, camera, item.region, SELECTED, true)
		return
	var node := item.node as Node3D
	if item.has("box"):
		var box: AABB = item.box
		for index in 8:
			for bit in [1, 2, 4]:
				if (index & bit) == 0:
					_draw_grid_segment(overlay, camera, box.get_endpoint(index), box.get_endpoint(index | bit), SELECTED, 2.0)
	var path := node.get_node_or_null("RoutePath") as Path3D if item.kind == "traversal" else node as Path3D
	if path != null and path.curve != null:
		var line := path.curve.get_baked_points()
		for index in range(1, line.size()):
			_draw_grid_segment(overlay, camera, path.to_global(line[index - 1]), path.to_global(line[index]), SELECTED, 3.0)
	var at: Vector3 = item.get("position", node.global_position)
	if not camera.is_position_behind(at):
		_draw_overlay_marker(overlay, camera.unproject_position(at), SELECTED, item.title)


func _traversal_input(camera: Camera3D, event: InputEvent) -> int:
	_camera = camera
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				_reset_pointer()
				_refresh_cards()
			KEY_BACKSPACE:
				_traversal_points.clear()
			KEY_ENTER, KEY_KP_ENTER:
				_apply_traversal_point()
			_:
				return EditorPlugin.AFTER_GUI_INPUT_PASS
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var hit := _construction_hit(camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	var point: Vector3 = hit.get("position", Vector3.INF)
	_traversal_hover = point
	_surface_cursor = _cursor_marker(hit, point, _construction_coords(point), 0.0)
	_plugin.update_overlays()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed: return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.shift_pressed:
			_select_traversal(hit.get("target") as Node)
		elif _has_traversal_path():
			var index := _point_handle_at(camera, _traversal_handles(), event.position)
			if index >= 0: _select_traversal_point(index)
		elif point.is_finite():
			if _traversal_points.is_empty():
				_traversal_points.append(point)
				_message("Укажите конечную опору трассы.")
			else:
				_finish_traversal(point)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS


func _finish_traversal(last: Vector3) -> void:
	var points := EmberObjectInspectorActions.traversal_control_points(_traversal_points[0], last)
	var kind: String = TRAVERSAL_TYPES[int(_choices.get("traversal", 0))]
	var route: Node3D = _plugin._interact_actions.place_traversal_path(_scene, kind, points)
	if route == null:
		_message("Концы трассы должны отстоять хотя бы на метр.")
		return
	_select_traversal(route)


func _select_traversal(node: Node) -> void:
	while node != null and node != _site.props:
		if node.get_script() == TraversalRoute:
			_traversal_route_path = node.get_node_or_null("RoutePath") as Path3D
			if _traversal_route_path == null or _traversal_route_path.curve == null:
				_message("У этой трассы нет редактируемой кривой.")
				return
			_traversal_points.clear()
			_traversal_draft = null
			_traversal_source = null
			_traversal_point = mini(1, _traversal_route_path.curve.point_count - 1)
			_refresh_cards()
			_message("Выберите точку трассы, измените координаты и примените. «Править точки в 3D» открывает ручки кривой.")
			return
		node = node.get_parent()
	_message("Щёлкните по видимой части готовой трассы с Shift.")


func _has_traversal_path() -> bool:
	return is_instance_valid(_traversal_route_path) and _traversal_route_path.is_inside_tree()


func _install_point_toolbar() -> void:
	var column := _caption.get_parent()
	var header := HFlowContainer.new()
	header.add_theme_constant_override("h_separation", 8)
	column.add_child(header)
	column.move_child(header, _caption.get_index())
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption.reparent(header, false)
	_points_3d_button = _button("Править точки в 3D", "WorkshopPrimaryButton", "Path3D")
	_points_3d_button.name = "ConstructionEditPoints3D"
	_points_3d_button.pressed.connect(_edit_points_in_3d)
	_points_done_button = _button("Готово · Enter", "WorkshopSegmentButton")
	_points_done_button.name = "ConstructionFinishPoints3D"
	_points_done_button.pressed.connect(_finish_traversal_gizmo)
	_points_save_button = _button("Сохранить карту", "WorkshopPrimaryButton", "Save")
	_points_save_button.name = "ConstructionSaveMap"
	_points_save_button.tooltip_text = "Сохранить всю открытую карту (Ctrl + S)."
	_points_save_button.pressed.connect(_save_traversal_map)
	for button in [_points_3d_button, _points_done_button, _points_save_button]:
		header.add_child(button)
		button.hide()


func _refresh_point_toolbar() -> void:
	if not is_instance_valid(_points_3d_button): _install_point_toolbar()
	var route_selected := _tool == "traversal" and _has_traversal_path() and _traversal_route_path.curve != null
	var editable := route_selected or (_tool == "road_points" and not _selected_road().is_empty()) \
		or (_tool == "river" and not _river_id.is_empty() and _path_points.size() >= 2) \
		or (_tool == "level" and _level_ready())
	_points_3d_button.visible = editable and not _traversal_gizmo
	_points_done_button.visible = _traversal_gizmo
	_points_save_button.visible = route_selected


func _edit_points_in_3d() -> void:
	if not _active or not _points_3d_button.visible: return
	var focused := get_window().gui_get_focus_owner()
	if focused != null: focused.release_focus()
	EditorInterface.set_main_screen_editor("3D")
	var viewport := EditorInterface.get_editor_viewport_3d(0)
	if not is_instance_valid(_camera) and viewport != null: _camera = viewport.get_camera_3d()
	match _tool:
		"traversal":
			if _traversal_draft != null:
				_apply_traversal_point()
				if _traversal_draft != null: return
			_traversal_gizmo = true
			_hide_construction_cursor()
			_traversal_route_path.get_parent()._edit_route_points()
			_refresh_cards()
			_message("Точки меняются сразу. «Готово» возвращает к трассе. «Сохранить карту» записывает изменения на диск.")
		"road_points":
			if _corner_index < 0: _select_road_path_point(0)
			if _editable_canal(_selected) != null:
				_message("Перетащите точку канала. Ширина воды в выбранной точке доступна внизу.")
			else:
				_message("Перетащите точку дороги. Ширина и подъём выбранной точки доступны внизу.")
		"river":
			_message("Щёлкните по точке русла, затем укажите новое место. Ширина и уровень выбранной точки доступны внизу.")
		"level":
			_message("Перетащите углы площадки или вертикальный маркер высоты. Enter применяет форму и основание.")
	_plugin.update_overlays()


func _leave_traversal_gizmo() -> void:
	if not _traversal_gizmo: return
	_traversal_gizmo = false
	var selection := EditorInterface.get_selection()
	if is_instance_valid(_traversal_route_path) and _traversal_route_path in selection.get_selected_nodes():
		selection.remove_node(_traversal_route_path)


func _finish_traversal_gizmo() -> void:
	if not _traversal_gizmo: return
	_leave_traversal_gizmo()
	if _has_traversal_path() and _traversal_route_path.curve != null:
		_traversal_point = mini(_traversal_point, _traversal_route_path.curve.point_count - 1)
	_refresh_cards()
	_message("Правки трассы в сцене. Нажмите «Сохранить карту» или Ctrl + S, чтобы записать их на диск.")
	_plugin.update_overlays()


func _save_traversal_map() -> void:
	if not _has_traversal_path() or EditorInterface.get_edited_scene_root() != _scene: return
	if _traversal_draft != null:
		_apply_traversal_point()
		if _traversal_draft != null: return
	if EditorInterface.save_scene() != OK:
		_message("Карту не удалось сохранить. Правки пока открыты в редакторе.")
		return
	_finish_traversal_gizmo()
	_message("Карта сохранена.")


func _traversal_point_cards() -> void:
	if not _has_traversal_path(): return
	var curve := _traversal_route_path.curve
	if curve == null: return
	_add_path_point_choice(curve.point_count, _traversal_point, _select_traversal_point)
	if _traversal_point >= 0 and _traversal_point < curve.point_count:
		var active: Curve3D = _traversal_draft if _traversal_draft != null else curve
		var point := _traversal_route_path.to_global(active.get_point_position(_traversal_point))
		for axis in 3:
			var field := _numeric_card(["X", "Высота", "Z"][axis], point[axis], -8192.0, 8192.0, 0.05, "м")
			field.value_changed.connect(_set_traversal_coordinate.bind(axis))
		var apply := _button("Применить точку", "WorkshopSegmentButton")
		apply.pressed.connect(_apply_traversal_point)
		_cards.add_child(apply)

	var add := _button("Новая трасса", "WorkshopSegmentButton", "Add")
	add.pressed.connect(_set_tool.bind("traversal"))
	_cards.add_child(add)


func _select_traversal_point(index: int) -> void:
	_traversal_point = index
	_refresh_cards()
	_plugin.update_overlays()


func _set_traversal_coordinate(value: float, axis: int) -> void:
	if not _has_traversal_path() or _traversal_point < 0: return
	if _traversal_draft == null:
		_traversal_source = _traversal_route_path.curve
		_traversal_draft = _traversal_source.duplicate()
	var point := _traversal_route_path.to_global(_traversal_draft.get_point_position(_traversal_point))
	point[axis] = value
	_traversal_draft.set_point_position(_traversal_point, _traversal_route_path.to_local(point))
	_plugin.update_overlays()


func _apply_traversal_point() -> void:
	if _traversal_draft == null or not _has_traversal_path(): return
	if _traversal_route_path.curve != _traversal_source:
		_traversal_draft = null
		_traversal_source = null
		_refresh_cards()
		_message("Трасса изменилась. Выберите точку заново.")
		_plugin.update_overlays()
		return
	if not _plugin._interact_actions.replace_traversal_curve(_scene, _traversal_route_path, _traversal_draft):
		_message("Между соседними точками трассы нужен хотя бы метр.")
		return
	_traversal_draft = null
	_traversal_source = null
	_refresh_cards()
	_message("Точки трассы обновлены. Ctrl + Z отменяет изменение.")
	_plugin.update_overlays()


func _traversal_handles() -> PackedVector3Array:
	var handles := PackedVector3Array()
	if not _has_traversal_path(): return handles
	var curve: Curve3D = _traversal_draft if _traversal_draft != null else _traversal_route_path.curve
	if curve == null: return handles
	for index in curve.point_count:
		handles.append(_traversal_route_path.to_global(curve.get_point_position(index)))
	return handles


func _draw_traversal(overlay: Control, camera: Camera3D) -> void:
	var points := _traversal_handles()
	var line := PackedVector3Array()
	if not points.is_empty():
		var curve: Curve3D = _traversal_draft if _traversal_draft != null else _traversal_route_path.curve
		for at in curve.get_baked_points(): line.append(_traversal_route_path.to_global(at))
	else:
		points = _traversal_points.duplicate()
		if _traversal_hover.is_finite() and not points.is_empty():
			points = EmberObjectInspectorActions.traversal_control_points(points[0], _traversal_hover)
			line = points
	for index in range(1, line.size()):
		_water_level_segment(overlay, camera, line[index - 1], line[index], SELECTED)
	for index in points.size():
		var at := points[index]
		if camera.is_position_behind(at): continue
		if index == _traversal_point:
			_draw_overlay_marker(overlay, camera.unproject_position(at), OUTLINE, "Точка %d · %.2f м" % [index + 1, at.y])
		else:
			overlay.draw_circle(camera.unproject_position(at), 5.0, SELECTED)



func _click(point: Vector2) -> void:
	if _tool == "hedge":
		_hedge_click(point)
		return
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
		var saved := _site.lot_at(plan.regions, point)
		if not saved.is_empty():
			_select_lot_edit(saved)
			return
		if not _lot_edit.is_empty():
			_select_lot_edit({})
			return
		var id := _next_id(plan, "lot")
		var result := _draft_lot(id, plan.regions, point, int(_choices.get("lot", 0)))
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
	if _tool == "basement_entry" and _placing_hatch:
		_place_basement_hatch(lot, point)
		return
	_selected = lot.get("id", "")
	if _tool == "lot_fence" and not lot.is_empty():
		_edit_lot_fence(plan, lot)
	elif _tool == "approach" and not lot.is_empty():
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house == null:
			_message("Сначала поставьте дом на участке.")
		else:
			_message(INSTRUCTIONS.approach)
	elif _tool == "house" and not lot.is_empty():
		var old := _site.find_piece(Site.HOUSE, lot.id)
		if old == null:
			var style := int(_choices.get("house", 0))
			var options := {"house": style}
			if style == 2: options.merge(_custom_house)
			if _house_variant.is_empty(): _build_house(lot.id, options)
			else: _place_house_variant(lot, plan)
		else:
			_message("Перенос, габариты и интерьер доступны снизу. Отделка, проёмы и крыша — слева.")
	else:
		_message(INSTRUCTIONS[_tool])
	_refresh_cards()


func _select_lot_edit(lot: Dictionary) -> void:
	_lot_edit = lot.duplicate(true)
	_lot_edit_source = Site.Plan.read(_site.map)
	_lot_edit_error = ""
	_lot_preview.clear()
	_selected = lot.get("id", "")
	_refresh_cards()
	_message(INSTRUCTIONS.lot if lot.is_empty() else "Shift + щелчок у фасада ставит вход. Enter применяет правку.")


func _contour_step() -> float:
	if _tool == "contour" and _contour_storey == 2 and _contour_operation == 4: return BUILD_GRID_FINE
	return BUILD_GRID_FINE if int(_choices.get(_tool, 0)) == 1 else BUILD_GRID_MAJOR


func _contour_layout() -> Dictionary:
	if _selected.is_empty() or _site == null: return {}
	var plan := Site.Plan.read(_site.map)
	if plan == null: return {}
	var index: int = plan.index_of(_selected)
	if index < 0: return {}
	var lot: Dictionary = plan.regions[index]
	if lot.kind != "construction": return {}
	var closed := _tool == "contour"
	var piece: Node3D
	if closed: piece = _site.find_piece(Site.HOUSE, _selected)
	elif not _open_contour_path.is_empty(): piece = _site.props.get_node_or_null(_open_contour_path) as Node3D
	var saved := {}
	var contour := {}
	if piece != null:
		if closed:
			saved = piece.get_meta(Site.STYLES, {})
			if not saved.has(Site.CONTOUR): return {}
			contour = saved[Site.CONTOUR]
		else:
			saved = piece.get_meta(Site.OPEN_CONTOUR, {})
			contour = saved
	var frame := Site.Math.plot_frame(lot)
	var rect := Site.Math.plot_rect(lot)
	var level := _site.construction_global_surface(frame * rect.get_center()).y
	var grid: Transform2D = contour.get("frame", frame)
	var storey := _contour_storey if closed and piece != null else 0
	var footprint := PackedVector2Array()
	var floor_mode := storey == 1 and _contour_floor_mode
	if piece != null:
		if not closed: level = float(contour.level)
		elif piece.has_meta(Rooms.SHELL_META): level = piece.global_position.y
		else: level = (piece.get_node("PlotFloor") as Node3D).global_position.y
	if storey == 1:
		level += Site.Plot.storey_height(saved, 0)
		if floor_mode:
			contour = {} if _redraw_upper_floor else {"points": Site.upper_floor_outline(saved)}
		else:
			footprint = Site.upper_floor_outline(saved)
			contour = contour.get(Site.UPPER_CONTOUR, {})
	elif storey == 2:
		level = Site.contour_roof_base(saved, level) + Site.CONTOUR_ROOF_THICKNESS
		contour = {"points": Site.contour_roof_outline(saved)}
	return {"lot": lot, "grid": grid, "level": level + 0.035, "closed": closed, "storey": storey,
		"piece": piece, "editing": piece != null and not contour.is_empty(), "saved": saved, "footprint": footprint,
		"floor_mode": floor_mode,
		"points": contour.get("points", _contour_draft), "contour": contour,
		"roof_follows": storey == 2 and Site.contour_uses_rounded_roof(saved)}


func _contour_cards() -> void:
	var layout := _contour_layout()
	if _tool == "contour" and not layout.is_empty() and layout.piece != null:
		var embedded: bool = layout.piece.has_meta(Rooms.SHELL_META)
		if embedded:
			var mode := _choice_card("Правка дома", ["Сдвинуть наружную стену", "Крыша"], int(layout.storey == 2))
			mode.name = "RoomHouseContourMode"
			mode.item_selected.connect(func(index: int): _set_contour_storey(2 if index == 1 else 0))
			if layout.storey == 0:
				var hint := Label.new()
				hint.text = "Потяните линию стены. Проёмы и границы комнат последуют за ней."
				hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_cards.add_child(hint)
				return
		else:
			var floor := _choice_card("Уровень", ["Первый этаж", "Второй этаж", "Крыша"], layout.storey)
			floor.name = "ContourStorey"
			floor.item_selected.connect(_set_contour_storey)
			if layout.storey == 1:
				var layer := _choice_card("Второй этаж", ["Пол", "Стены"], 0 if layout.floor_mode else 1)
				layer.name = "UpperStoreyPart"
				layer.item_selected.connect(func(index: int): _set_upper_floor_mode(index == 0))
		if layout.storey == 2:
			_contour_roof_cards(layout.piece, layout.saved)
			if _contour_operation == 4: _canopy_cards(layout)
		elif layout.floor_mode:
			_upper_floor_cards(layout)
		elif layout.editing:
			_contour_radius_cards(layout)
		else:
			var confirm := _button("Построить этаж · Enter", "WorkshopPrimaryButton", "CheckBox")
			confirm.pressed.connect(func(): _apply_contour(_contour_layout(), _contour_draft))
			_cards.add_child(confirm)
			var base: Dictionary = layout.saved[Site.CONTOUR]
			if float(base.get("corner_radius", 0.0)) > 0.0:
				var repeat := _button("Повторить контур первого этажа", "WorkshopCardButton", "Duplicate")
				repeat.name = "RepeatRoundedGroundContour"
				repeat.pressed.connect(func(): _apply_contour(_contour_layout(), base.points, -1, base.corner_radius))
				_cards.add_child(repeat)
	if _tool == "open_contour":
		var sections: Array = _library_parts.get("lot_fence", [])
		var titles := ["Каменная стена", "Деревянная ограда"]
		for section in sections: titles.append(section.title)
		var source: String = layout.get("saved", {}).get("fence_asset", _contour_fence_asset)
		var found := sections.find_custom(func(section: Dictionary): return section.previewPath == source)
		var material := _choice_card("Секции", titles, _contour_finish if found < 0 else found + 2)
		material.name = "ContourMaterial"
		if not layout.is_empty() and layout.piece != null:
			material.select(int(layout.saved.timber) if found < 0 else found + 2)
			material.item_selected.connect(func(i: int):
				_apply_contour(layout, layout.points, mini(i, 1), -1.0, sections[i - 2].previewPath if i >= 2 else ""))
			if not layout.saved.timber and layout.points.size() >= 3:
				_contour_radius_cards(layout)
			var join := _button("Ответвление", "WorkshopCardButton", "Curve3D")
			join.name = "BranchContour"
			join.pressed.connect(func():
				_contour_operation = 3
				_message("Щёлкни по ребру выбранной линии, затем поставь точки ответвления.")
				_plugin.update_overlays())
			_cards.add_child(join)
			var add := _button("Новая линия", "WorkshopCardButton", "Add")
			add.pressed.connect(func():
				_reset_pointer()
				_refresh_cards()
				_message("Поставьте первую точку новой линии.")
				_plugin.update_overlays())
			_cards.add_child(add)
			var remove := _button("Убрать линию", "WorkshopCardButton", "Remove")
			remove.name = "RemoveContour"
			remove.pressed.connect(func():
				var current := _contour_layout()
				var piece := current.get("piece") as Node3D
				if piece == null: return
				if not _site.open_contour_dependents(piece.name).is_empty():
					_message("Сначала убери ответвления от этой линии.")
					return
				_commit_facade("Убрать стену или ограду", [{"parent": _site.props, "removed": piece, "added": null}])
				_message("Линия убрана · Ctrl + Z возвращает её."))
			_cards.add_child(remove)
		else:
			material.item_selected.connect(func(i: int):
				_contour_finish = mini(i, 1)
				_contour_fence_asset = sections[i - 2].previewPath if i >= 2 else "")
	if not layout.is_empty() and layout.editing and not layout.roof_follows:
		var labels := ["Переместить", "Вставить на ребро", "Удалить"]
		if layout.storey == 2: labels.append_array(["Спрямить свес", "Опоры навеса"])
		var operation := _choice_card("Правка точек", labels, mini(_contour_operation, labels.size() - 1))
		operation.name = "ContourOperation"
		operation.item_selected.connect(func(i: int):
			_contour_operation = i
			_contour_vertex = -1
			_roof_straight_from = -1
			_roof_straight_hover = -1
			_contour_edge.clear()
			_canopy_preview.clear()
			_message(["Потяните точку.", "Щёлкните по ребру, чтобы вставить точку.",
				"Щёлкните по точке, чтобы удалить её.", "Выберите два угла по сторонам выемки.",
				"Щёлкни по сетке крыши, чтобы поставить опору. Щелчок по опоре убирает её."][i])
			if layout.storey == 2: _refresh_cards()
			_plugin.update_overlays())


func _set_upper_floor_mode(enabled: bool) -> void:
	_contour_floor_mode = enabled
	_redraw_upper_floor = false
	_contour_draft.clear()
	_contour_vertex = -1
	_contour_operation = 0
	_contour_edge.clear()
	_contour_cursor = Vector2.INF
	_refresh_cards()
	_plugin.update_overlays()
	_message("Перетащите края пола или нарисуйте новый контур." if enabled
		else "Поставьте стены на полу второго этажа.")


func _upper_floor_cards(layout: Dictionary) -> void:
	if _redraw_upper_floor:
		var apply := _button("Построить пол · Enter", "WorkshopPrimaryButton", "CheckBox")
		apply.name = "ApplyUpperFloor"
		apply.pressed.connect(func(): _apply_contour(_contour_layout(), _contour_draft))
		_cards.add_child(apply)
	else:
		var draw := _button("Нарисовать пол заново", "WorkshopCardButton", "Curve3D")
		draw.name = "RedrawUpperFloor"
		draw.pressed.connect(func():
			_redraw_upper_floor = true
			_contour_draft.clear()
			_contour_vertex = -1
			_contour_operation = 0
			_contour_cursor = Vector2.INF
			_refresh_cards()
			_plugin.update_overlays()
			_message("Поставьте углы пола, затем нажмите Enter."))
		_cards.add_child(draw)
	var repeat := _button("Повторить пол нижнего этажа", "WorkshopCardButton", "Duplicate")
	repeat.name = "RepeatLowerFloor"
	repeat.pressed.connect(func():
		var current := _contour_layout()
		var shape := Site.contour_geometry(current.saved[Site.CONTOUR])
		if not shape.has("error"): _set_upper_floor_outline(current, shape.outline))
	_cards.add_child(repeat)


func _contour_radius_cards(layout: Dictionary) -> void:
	var radius := _numeric_card("Радиус углов · 0 — прямые", layout.contour.get("corner_radius", 0.0), 0.0, 8.0, 0.25, "м")
	radius.name = "ContourCornerRadius" if layout.closed else "OpenContourCornerRadius"
	var apply := _button("Применить форму углов", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyContourCornerRadius" if layout.closed else "ApplyOpenContourCornerRadius"
	apply.pressed.connect(func():
		radius.apply()
		var current := _contour_layout()
		if not current.is_empty() and current.piece == layout.piece and current.storey == layout.storey:
			_apply_contour(current, current.points, -1, radius.value))
	_cards.add_child(apply)


func _contour_roof_cards(house: Node3D, styles: Dictionary) -> void:
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
	_contour_roof_form_cards(house, profile)
	if Site.contour_uses_rounded_roof(styles):
		var hint := Label.new()
		hint.text = "Крыша следует дугам стен. Свес задаётся в инструменте «Крыша»."
		_cards.add_child(hint)
	var reset := _button("Контур по стенам", "WorkshopCardButton", "Reload")
	reset.name = "ResetRoofOutline"
	reset.disabled = not profile.has("points")
	reset.pressed.connect(func():
		var next := profile.duplicate(true)
		next.erase("points")
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Вернуть контур крыши по стенам"))
	_cards.add_child(reset)
	if int(profile.get("form", Site.Plot.ContourRoof.FLAT)) != Site.Plot.ContourRoof.FLAT: return
	var guard := _choice_card("Ограждение крыши", ["Без ограждения", "По краю"], int(profile.get("guardrail", false)))
	guard.name = "RoofGuardrail"
	guard.item_selected.connect(func(value: int):
		var next := profile.merged({"guardrail": value == 1}, true)
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Изменить ограждение крыши"))


func _cover_roof_recesses_card(house: Node3D, styles: Dictionary, profile: Dictionary) -> void:
	var outline := Site.contour_roof_outline(styles)
	if not outline.is_empty() and not Site.contour_uses_rounded_roof(styles):
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for point in outline: bounds = bounds.expand(point)
		var rectangle := Site.Math.rectangle_points(bounds)
		if not Geometry2D.clip_polygons(rectangle, outline).is_empty():
			var cover := _button("Крыша над выемками", "WorkshopCardButton", "CSGBox3D")
			cover.name = "CoverRoofRecesses"
			cover.tooltip_text = "Продлевает крышу над выемками в контуре дома."
			cover.pressed.connect(func():
				_edit_contour_roof(house, {Site.CONTOUR_ROOF: profile.merged({"points": rectangle}, true)}, "Перекрыть выемки крышей"))
			_cards.add_child(cover)


func _roof_detail_cards(house: Node3D, profile: Dictionary) -> void:
	var variants := ["ridge", "hip", "eave"]
	var names := ["Горизонтальный конёк", "Наклонные рёбра", "Карниз"]
	var selector := _choice_card("Детали кровли", names, _roof_detail_edge)
	selector.name = "RoofDetailEdge"
	selector.item_selected.connect(func(index: int):
		_roof_detail_edge = index
		_refresh_cards())
	var kind: String = variants[_roof_detail_edge]
	var slot := "roof_eave" if kind == "eave" else "roof_ridge"
	var selected: String = profile.get(kind + "_asset", "")
	var group := ButtonGroup.new()
	var defaults := ["Штатный конёк", "Штатные рёбра", "Штатный карниз"]
	var reset := _gallery_card(defaults[_roof_detail_edge], "Curve3D", selected.is_empty(),
		_choose_roof_detail.bind(house, kind, ""), group)
	reset.name = "RestoreRoof" + kind.capitalize()
	for entry in _library_parts.get(slot, []):
		var path: String = entry.previewPath
		var card := _gallery_card(entry.title, "MeshInstance3D", path == selected,
			_choose_roof_detail.bind(house, kind, path), group)
		card.name = path.get_file().get_basename()
		card.tooltip_text = names[_roof_detail_edge] + " · " + entry.title
		_preview_asset_card(card, path)
	var labels := ["Своя деталь конька из Blender…", "Своя деталь ребра из Blender…", "Свой карниз из Blender…"]
	var author := _button(labels[_roof_detail_edge], "WorkshopCardButton", "PackedScene")
	author.name = "OpenRoof" + kind.capitalize() + "Authoring"
	var dimensions := Vector2(0.52, 0.23) if kind == "eave" else Vector2(0.46, 0.145)
	var depth := 0.18 if kind == "eave" else 0.14
	author.pressed.connect(func(): _plugin.open_facade_authoring(slot, dimensions, depth, selected, kind))
	_cards.add_child(author)
	if not selected.is_empty() and not house.has_node("PlotRoof/" + Site.Plot.RoofCovering.DETAIL_NODES[kind]):
		var hint := Label.new()
		hint.text = "Деталь появится, когда на крыше будет достаточно места на этом участке."
		_cards.add_child(hint)


func _choose_roof_detail(house: Node3D, kind: String, path: String) -> void:
	var styles: Dictionary = house.get_meta(Site.STYLES)
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {}).duplicate()
	var key := kind + "_asset"
	if path.is_empty(): profile.erase(key)
	else: profile[key] = path
	_edit_contour_roof(house, {Site.CONTOUR_ROOF: profile}, "Изменить деталь кровли")


func _contour_eave_cards(house: Node3D, styles: Dictionary) -> void:
	var profile: Dictionary = styles.get(Site.CONTOUR_ROOF, {})
	if not profile.get("points", PackedVector2Array()).is_empty(): return
	var value := float(styles.get("contour_eave_m", 0.25))
	var axes: Vector2 = profile.get("eaves_m", Vector2.ONE * value)
	var rectangle := Site.rectangular_contour_bounds(Site._contour_top_points(styles)).has_area()
	var eave := _numeric_card("Свес по ширине" if rectangle else "Свес крыши", axes.x, 0.125, 1.25, 0.025, "м")
	eave.name = "ContourRoofEave"
	var depth := _numeric_card("Свес по длине", axes.y, 0.125, 1.25, 0.025, "м") if rectangle else null
	var apply_eave := _button("Применить свес", "WorkshopCardButton")
	apply_eave.name = "ApplyContourRoofEave"
	apply_eave.pressed.connect(func():
		eave.apply()
		var next := profile.duplicate(true)
		if depth != null:
			depth.apply()
			next.eaves_m = Vector2(eave.value, depth.value)
		_edit_contour_roof(house, {"contour_eave_m": eave.value, Site.CONTOUR_ROOF: next}, "Изменить свес крыши"))
	_cards.add_child(apply_eave)


func _contour_roof_form_cards(house: Node3D, profile: Dictionary) -> void:
	var form := int(profile.get("form", Site.Plot.ContourRoof.FLAT))
	var card := _choice_card("Форма крыши", ["Плоская", "Двускатная", "Вальмовая · по периметру"], form)
	card.name = "ContourRoofForm"
	var styles: Dictionary = house.get_meta(Site.STYLES)
	if Site.contour_uses_rounded_roof(styles):
		card.set_item_disabled(Site.Plot.ContourRoof.HIPPED, true)
		card.tooltip_text = "Скруглённый контур поддерживает плоскую и двускатную крышу."
	card.item_selected.connect(func(index: int):
		var next := profile.merged({"form": index}, true)
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Изменить форму крыши"))
	_cover_roof_recesses_card(house, styles, profile)
	var rectangular := Site.rectangular_contour_bounds(Site._contour_top_points(styles)).has_area()
	if form == Site.Plot.ContourRoof.FLAT:
		if rectangular: _contour_parapet_cards(house, styles, profile)
		return
	_roof_texture_card(styles, Site.contour_roof_texture(styles))
	_roof_detail_cards(house, profile)
	var eave_colors := ["По умолчанию", "Тёплый коричневый", "Тёмный коричневый", "Светлый серо-бежевый"]
	_roof_detail_card(_cards, "Цвет карниза", "roof_eave", eave_colors, styles)
	if rectangular: _roof_detail_card(_cards, "Профиль карниза", "roof_eave_profile", Site.Plot.EAVE_PROFILES, styles)
	var shared: bool = form == Site.Plot.ContourRoof.HIPPED and profile.get("shared_ridge", false)
	if form == Site.Plot.ContourRoof.HIPPED:
		var outline := Site.contour_roof_outline(styles)
		var joint := _choice_card("Коньки", ["Обычные", "На одной высоте"], int(shared))
		joint.name = "ContourRoofSharedRidge"
		joint.set_item_disabled(1, not Site.Plot.ContourRoof.is_right_angled(outline))
		joint.tooltip_text = "Одна отметка для связанных крыльев. Стороны крыши идут вдоль сетки."
		joint.item_selected.connect(func(index: int):
			var next := profile.merged({"shared_ridge": index == 1}, true)
			if index == 1 and not next.has("rise_m"):
				var current := Site.Plot.ContourRoof.plan(outline, form, false)
				var nominal := Site.Plot.ContourRoof.peak_run(current.faces) * tan(deg_to_rad(float(profile.get("pitch_deg", 35.0))))
				next.rise_m = clampf(nominal, 0.25, Site.CONTOUR_ROOF_MAX_RISE_M)
			_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Изменить высоту коньков"))
	if form == Site.Plot.ContourRoof.GABLE:
		if rectangular: _contour_gable_detail_cards(styles)
		_roof_detail_card(_cards, "Цвет фронтона", "roof_gable", ["В цвет стены"] + CARDS.wall, styles)
		_roof_detail_card(_cards, "Балки фронтона", "braces", ["Только обводка", "С раскосами"], {"braces": true}.merged(styles, true))
		var ridge := _choice_card("Направление конька", ["Вдоль X сетки", "Вдоль Z сетки"], int(profile.get("across_x", false)))
		ridge.name = "ContourRoofRidge"
		ridge.item_selected.connect(func(index: int):
			var next := profile.merged({"across_x": index == 1}, true)
			_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Повернуть конёк крыши"))
	var by_height := shared or profile.has("rise_m")
	var method := _choice_card("Размер скатов", ["По углу", "По высоте"], int(by_height))
	method.name = "ContourRoofSizeMode"
	method.disabled = shared
	var pitch := _numeric_card("Угол скатов", profile.get("pitch_deg", 35.0), 15.0, 70.0, 1.0, "°")
	pitch.name = "ContourRoofPitch"
	var rise := _numeric_card("Высота над карнизом", profile.get("rise_m", 2.0),
		0.25, Site.CONTOUR_ROOF_MAX_RISE_M, 0.05, "м")
	rise.name = "ContourRoofRise"
	var cut := _numeric_card("Срез над карнизом", profile.get("cut_m", 0.0), 0.0, Site.CONTOUR_ROOF_MAX_RISE_M, 0.05, "м")
	cut.name = "ContourRoofCut"
	cut.tooltip_text = "0 сохраняет верхушку. Значение ниже конька образует плоскую площадку."
	pitch.get_parent().visible = not by_height
	rise.get_parent().visible = by_height
	method.item_selected.connect(func(index: int):
		pitch.get_parent().visible = index == 0
		rise.get_parent().visible = index == 1
		if index == 1 and not profile.has("rise_m"):
			var data := Site.Plot.ContourRoof.plan(Site.contour_roof_outline(styles), form, profile.get("across_x", false))
			rise.value = Site.Plot.ContourRoof.peak_run(data.faces) * tan(deg_to_rad(pitch.value)))
	var apply := _button("Применить размеры", "WorkshopCardButton")
	apply.name = "ApplyContourRoofPitch"
	apply.pressed.connect(func():
		cut.apply()
		var next := profile.duplicate(true)
		next.cut_m = cut.value
		if method.selected == 0:
			pitch.apply()
			next.erase("rise_m")
			next.pitch_deg = pitch.value
		else:
			rise.apply()
			next.rise_m = rise.value
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Изменить размеры скатов"))
	_cards.add_child(apply)


func _contour_parapet_cards(house: Node3D, styles: Dictionary, profile: Dictionary) -> void:
	var height := _numeric_card("Высота каменного парапета", profile.get("parapet_height_m", 0.0), 0.0, 3.0, 0.05, "м")
	height.name = "ContourParapetHeight"
	var apply := _button("Применить парапет", "WorkshopCardButton")
	apply.pressed.connect(func():
		height.apply()
		var next := profile.merged({"parapet_height_m": height.value}, true)
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: next}, "Изменить парапет"))
	_cards.add_child(apply)
	if float(profile.get("parapet_height_m", 0.0)) > 0.0:
		_roof_detail_card(_cards, "Цвет парапета", "roof_eave",
			["По умолчанию", "Тёплый коричневый", "Тёмный коричневый", "Светлый серо-бежевый"], styles)


func _contour_gable_detail_cards(styles: Dictionary) -> void:
	var ridge_default := "Как кровля" if Site.contour_roof_texture(styles) > 0 else "Без накладки"
	_roof_detail_card(_cards, "Конёк", "roof_ridge", [ridge_default] + Site.ROOF_TINTS, styles)
	_roof_detail_card(_cards, "Дымоход", "chimney", ["Без дымохода", "Каменный"], styles)
	if styles.get("chimney", false):
		_roof_detail_card(_cards, "Колпак дымохода", "chimney_cap", ["Открытый", "Плоский металлический", "Двускатный"], styles)
	_roof_detail_card(_cards, "Слуховое окно", "dormer", ["Без окна", "Правый скат", "Левый скат"], styles)
	_roof_detail_card(_cards, "Окно во фронтоне", "gable_window", ["Без окна", "Переднее"], styles)


func _set_contour_storey(level: int) -> void:
	_contour_storey = level
	_contour_floor_mode = level == 1
	_redraw_upper_floor = false
	_contour_wall_drag.clear()
	_canopy_preview.clear()
	_roof_straight_from = -1
	_roof_straight_hover = -1
	_contour_draft.clear()
	_contour_cursor = Vector2.INF
	_contour_vertex = -1
	_contour_operation = 0
	_contour_edge.clear()
	_refresh_cards()
	var layout := _contour_layout()
	if level == 2:
		_message("Крыша следует скруглённым стенам." if layout.get("roof_follows", false)
			else "Перетащите угол крыши. Правка применяется при отпускании мыши.")
	elif level == 1:
		_message("Выберите пол или стены второго этажа.")
	else:
		_message("Редактируется контур %d-го этажа." % (level + 1))
	_plugin.update_overlays()


func _contour_edge_at(layout: Dictionary, camera: Camera3D, pixel: Vector2, wall_surface := false) -> Dictionary:
	var points: PackedVector2Array = layout.points
	if wall_surface and not layout.closed:
		points = layout.grid.affine_inverse() * Site.open_contour_line(layout.saved)
	var nearest := {}
	var distance := 13.0
	for i in points.size() if layout.closed else points.size() - 1:
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var start := _contour_world(layout, a)
		var end := _contour_world(layout, b)
		if camera.is_position_behind(start) or camera.is_position_behind(end): continue
		var pixel_a := camera.unproject_position(start)
		var pixel_b := camera.unproject_position(end)
		var hit := Geometry2D.get_closest_point_to_segment(pixel, pixel_a, pixel_b)
		var gap := hit.distance_to(pixel)
		if gap >= distance: continue
		var world := _road_drag_ground(camera, hit, null, layout.level)
		if not world.is_finite(): continue
		var local: Vector2 = layout.grid.affine_inverse() * world
		distance = gap
		var on_edge := Geometry2D.get_closest_point_to_segment(local, a, b)
		if layout.storey == 2: on_edge = a.move_toward(b, snappedf(a.distance_to(on_edge), _contour_step()))
		nearest = {"index": i, "point": on_edge}
	return nearest


func _start_contour_branch(layout: Dictionary) -> void:
	if _contour_edge.is_empty(): return
	var points: PackedVector2Array = layout.grid.affine_inverse() * Site.open_contour_line(layout.saved)
	if points.size() < 2: return
	var length := 0.0
	var offset := 0.0
	var edge: int = _contour_edge.index
	var point: Vector2 = _contour_edge.point
	for i in range(1, points.size()):
		if i - 1 == edge: offset = length + points[i - 1].distance_to(point)
		length += points[i - 1].distance_to(points[i])
	var plan_point: Vector2 = layout.grid * point
	var frame := Site.Math.plot_frame(layout.lot)
	_contour_join = {"host": str(layout.piece.name), "station": offset / length}
	_open_contour_path = NodePath()
	_contour_operation = 0
	_contour_edge.clear()
	_contour_draft = PackedVector2Array([frame.affine_inverse() * plan_point])
	_message("Примыкание выбрано. Поставь следующие точки и нажми Enter.")
	_refresh_cards()
	_plugin.update_overlays()


func _edit_contour_point(layout: Dictionary, index: int, inserted := Vector2.INF) -> void:
	if index < 0: return
	if layout.closed and layout.storey != 2 and not layout.floor_mode:
		var plan := _site.read_plan()
		var built := _site.edit_contour(layout.lot, _site.road_for_lot(plan.regions, layout.lot), layout.piece, index, inserted, layout.storey)
		_install_contour(layout, built)
	else:
		var points: PackedVector2Array = layout.points.duplicate()
		if inserted.is_finite(): points.insert(index + 1, inserted)
		else: points.remove_at(index)
		_apply_contour(layout, points)


func _contour_world(layout: Dictionary, local: Vector2) -> Vector3:
	var at: Vector2 = layout.grid * local + _site.origin
	return Vector3(at.x, layout.level, at.y)


func _contour_handle_at(layout: Dictionary, camera: Camera3D, pixel: Vector2) -> int:
	var handles := PackedVector3Array()
	for at in layout.points: handles.append(_contour_world(layout, at))
	return _point_handle_at(camera, handles, pixel)


func _open_canopy_supports() -> void:
	_set_tool("contour")
	_set_contour_storey(2)
	_contour_operation = 4
	_refresh_cards()
	_message("Щёлкни по сетке крыши, чтобы поставить опору. Щелчок по опоре убирает её.")
	_plugin.update_overlays()


func _canopy_cards(layout: Dictionary) -> void:
	var saved: Dictionary = layout.saved.get(Site.CONTOUR_ROOF, {})
	var material := _choice_card("Опоры", ["Деревянные", "Каменные"], int(saved.get("canopy_stone", false)))
	material.name = "CanopySupportMaterial"
	material.item_selected.connect(func(index: int):
		_edit_contour_roof(layout.piece, {Site.CONTOUR_ROOF: saved.merged({"canopy_stone": index == 1}, true)}, "Изменить опоры навеса"))
	var done := _button("Вернуться к крыше", "WorkshopCardButton", "Back")
	done.name = "FinishCanopySupports"
	done.pressed.connect(_set_tool.bind("roof"))
	_cards.add_child(done)


func _canopy_at(layout: Dictionary, point: Vector2) -> Dictionary:
	var roof: Dictionary = layout.saved.get(Site.CONTOUR_ROOF, {})
	var anchors: PackedVector2Array = roof.get("canopy_supports", PackedVector2Array())
	var removed := anchors.find(point)
	var contour: Dictionary = layout.saved[Site.CONTOUR]
	var floor_outline: PackedVector2Array = Site.contour_geometry(contour).get("outline", PackedVector2Array())
	var cover := Site.contour_support_cover(layout.saved, point, layout.points)
	var error := Site.canopy_anchor_error(point, cover, floor_outline) if removed < 0 else ""
	if error.is_empty() and removed < 0:
		for anchor in anchors:
			if anchor.distance_to(point) < 0.70:
				error = "Оставьте не меньше 0,7 м между опорами навеса."
				break
	var foot := _site.canopy_foot(layout.grid, point) if error.is_empty() else Vector3.INF
	if not foot.is_finite() and removed < 0 and error.is_empty():
		error = "Опоре навеса нужна сухая площадка без резкого перепада."
	if foot.is_finite(): foot = _site.props.to_global(foot)
	var top := _contour_world(layout, point)
	var roof_y := Site.contour_roof_base(layout.saved, 0.0)
	top.y += Site.contour_support_top(layout.saved, point, 0.0) - roof_y - Site.CONTOUR_ROOF_THICKNESS - 0.035
	if foot.is_finite() and top.y - foot.y < 2.2 and removed < 0:
		error = "Под навесом нужна высота от 2,2 м."
	return {"foot": foot, "top": top, "remove": removed, "point": point, "error": error}


func _toggle_canopy_support(layout: Dictionary, point: Vector2) -> void:
	var placement := _canopy_at(layout, point)
	if not placement.error.is_empty():
		_message(placement.error)
		return
	var roof: Dictionary = layout.saved.get(Site.CONTOUR_ROOF, {}).duplicate()
	var anchors: PackedVector2Array = roof.get("canopy_supports", PackedVector2Array()).duplicate()
	if placement.remove >= 0: anchors.remove_at(placement.remove)
	else: anchors.append(point)
	if anchors.is_empty(): roof.erase("canopy_supports")
	else: roof.canopy_supports = anchors
	_canopy_preview.clear()
	_edit_contour_roof(layout.piece, {Site.CONTOUR_ROOF: roof}, "Убрать опору навеса" if placement.remove >= 0 else "Поставить опору навеса")


func _straighten_roof_eave(layout: Dictionary, vertex: int) -> void:
	if vertex < 0: return
	if _roof_straight_from < 0:
		_roof_straight_from = vertex
		_message("Выберите второй угол · Esc отменяет выбор.")
		return
	var points := Site.Plot.ContourRoof.straightened_outline(layout.points, _roof_straight_from, vertex)
	if points.is_empty():
		_message("Выберите угол с другой стороны выемки. Прямая должна проходить снаружи кровли.")
		return
	_apply_contour(layout, points)


func _contour_input(camera: Camera3D, event: InputEvent) -> int:
	var pass_input := EditorPlugin.AFTER_GUI_INPUT_PASS
	var stop_input := EditorPlugin.AFTER_GUI_INPUT_STOP
	_camera = camera
	if event is InputEventKey and event.pressed and not event.echo:
		if not _contour_wall_drag.is_empty() and (event.keycode == KEY_ESCAPE or
				(event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y])):
			_contour_wall_drag.clear()
			_plugin.update_overlays()
			_message("Сдвиг отменён.")
			return stop_input if event.keycode == KEY_ESCAPE else pass_input
		if event.keycode == KEY_ESCAPE and _contour_storey == 2 and _contour_operation == 4:
			_set_tool("roof")
			return stop_input
		if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
			var dragging := _contour_vertex >= 0
			if _roof_straight_from >= 0:
				_roof_straight_from = -1
				_roof_straight_hover = -1
				_message("Выберите два угла по сторонам выемки.")
			elif dragging: _contour_vertex = -1
			elif event.keycode == KEY_ESCAPE and _redraw_upper_floor:
				_set_upper_floor_mode(true)
			elif event.keycode == KEY_ESCAPE:
				if _contour_draft.is_empty():
					_selected = ""
					_open_contour_path = NodePath()
					_contour_operation = 0
				_contour_draft.clear()
				_contour_join.clear()
				_refresh_cards()
			_contour_cursor = Vector2.INF
			_plugin.update_overlays()
			_contour_edge.clear()
			return stop_input if event.keycode == KEY_ESCAPE else pass_input
		if event.keycode == KEY_BACKSPACE and not _contour_draft.is_empty():
			_contour_draft.remove_at(_contour_draft.size() - 1)
			if _contour_draft.is_empty(): _contour_join.clear()
			_plugin.update_overlays()
			return stop_input
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not event.is_command_or_control_pressed() and not _contour_draft.is_empty():
			_apply_contour(_contour_layout(), _contour_draft)
			return stop_input
	if not event is InputEventMouse: return pass_input
	if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_contour_vertex = -1
		_contour_wall_drag.clear()
		_roof_straight_hover = -1
		_contour_cursor = Vector2.INF
		_contour_edge.clear()
		_plugin.update_overlays()
		return pass_input
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not click and not event is InputEventMouseMotion: return pass_input
	var layout := _contour_layout()
	if _tool == "open_contour" and click and event.pressed and event.shift_pressed and _contour_draft.is_empty():
		_select_contour_lot(camera, event.position)
		return stop_input
	if layout.is_empty():
		if not click or not event.pressed: return pass_input
		_select_contour_lot(camera, event.position)
		return stop_input
	if not is_finite(float(layout.level)): return pass_input
	if _room_shell_wall_layout(layout):
		return _room_shell_wall_input(camera, event, layout, click)
	if layout.storey == 2 and _contour_operation == 4:
		var at := _road_drag_ground(camera, event.position, null, layout.level)
		var anchor: Vector2 = (layout.grid.affine_inverse() * at).snapped(Vector2.ONE * _contour_step()) if at.is_finite() else Vector2.INF
		if anchor.is_finite():
			if click and event.pressed: _toggle_canopy_support(layout, anchor)
			elif _canopy_preview.get("point", Vector2.INF) != anchor: _canopy_preview = _canopy_at(layout, anchor)
		else:
			_canopy_preview.clear()
		_plugin.update_overlays()
		return stop_input if click else pass_input
	if layout.roof_follows:
		if click and event.pressed: _select_contour_lot(camera, event.position)
		return stop_input if click else pass_input
	var point := _road_drag_ground(camera, event.position, null, layout.level)
	_contour_cursor = (layout.grid.affine_inverse() * point).snapped(Vector2.ONE * _contour_step()) if point.is_finite() else Vector2.INF
	var points: PackedVector2Array = layout.points
	var editing: bool = layout.editing
	if not editing and layout.closed and points.size() >= 3:
		var start := _contour_world(layout, points[0])
		if _point_handle_at(camera, PackedVector3Array([start]), event.position) == 0:
			_contour_cursor = points[0]
	var straightening: bool = editing and layout.storey == 2 and _contour_operation == 3
	if straightening: _roof_straight_hover = _contour_handle_at(layout, camera, event.position)
	elif editing and _contour_operation in [1, 3]:
		_contour_edge = _contour_edge_at(layout, camera, event.position, _contour_operation == 3)
	_plugin.update_overlays()
	if not click: return stop_input if _contour_vertex >= 0 else pass_input
	if editing:
		if event.pressed:
			var vertex := _contour_handle_at(layout, camera, event.position)
			if straightening:
				_straighten_roof_eave(layout, vertex)
			elif _contour_operation == 3:
				_start_contour_branch(layout)
			elif _contour_operation == 1:
				_edit_contour_point(layout, _contour_edge.get("index", -1), _contour_edge.get("point", Vector2.INF))
			elif _contour_operation == 2:
				_edit_contour_point(layout, vertex)
			else:
				_contour_vertex = vertex
				if vertex < 0: _select_contour_lot(camera, event.position)
		elif _contour_vertex >= 0:
			var vertex := _contour_vertex
			_contour_vertex = -1
			if _contour_cursor.is_finite() and points[vertex] != _contour_cursor:
				var revised := points.duplicate()
				revised[vertex] = _contour_cursor
				if layout.closed and Geometry2D.is_polygon_clockwise(revised) != Geometry2D.is_polygon_clockwise(points):
					_message("Новый угол переворачивает контур. Перетащите его на другую точку.")
				else:
					_apply_contour(layout, revised)
		return stop_input
	if not event.pressed or not _contour_cursor.is_finite(): return stop_input
	var frame: Transform2D = Site.Math.plot_frame(layout.lot)
	var inside := Site.Math.plot_rect(layout.lot).grow(0.001).has_point(frame.affine_inverse() * (layout.grid * _contour_cursor))
	if not inside:
		_message("Поставьте точку внутри границы участка.")
	elif not layout.footprint.is_empty() and not Geometry2D.is_point_in_polygon(_contour_cursor, layout.footprint):
		_message("Поставьте точку на полу второго этажа.")
	elif layout.closed and points.size() >= 3 and _contour_cursor == points[0]:
		_apply_contour(layout, points)
	else:
		var candidate := points.duplicate()
		candidate.append(_contour_cursor)
		var error := Site.contour_error(candidate, false)
		if error.is_empty(): _contour_draft = candidate
		else: _message(error)
	return stop_input


static func _room_shell_wall_layout(layout: Dictionary) -> bool:
	return layout.closed and layout.storey == 0 and layout.piece != null and layout.piece.has_meta(Rooms.SHELL_META)


func _room_shell_wall_input(camera: Camera3D, event: InputEventMouse, layout: Dictionary, click: bool) -> int:
	var guide := layout.merged({"level": float(layout.level) + 1.15}, true)
	var intercept := _road_drag_ground(camera, event.position, null, guide.level)
	var local := Vector2.INF
	if intercept.is_finite(): local = guide.grid.affine_inverse() * intercept
	if _contour_wall_drag.is_empty():
		_contour_edge = _contour_edge_at(guide, camera, event.position)
		_plugin.update_overlays()
		if not click or not event.pressed: return EditorPlugin.AFTER_GUI_INPUT_PASS
		if _contour_edge.is_empty() or not local.is_finite():
			_select_contour_lot(camera, event.position)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		var index: int = _contour_edge.index
		var points: PackedVector2Array = layout.points
		var normal := points[index].direction_to(points[(index + 1) % points.size()]).orthogonal()
		_contour_wall_drag = {"edge": index, "start": local, "normal": normal, "offset": 0.0, "move": {}}
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var draft := _contour_wall_drag
	if local.is_finite():
		var offset := snappedf(Vector2(draft.normal).dot(local - Vector2(draft.start)), BUILD_GRID_FINE)
		if not is_equal_approx(offset, float(draft.offset)):
			draft.offset = offset
			draft.move = Rooms.slide_shell_wall(layout.points, draft.edge, offset)
			_message(draft.move.get("error", "Сдвиг %.2f м · Отпустите, чтобы применить." % offset))
	_plugin.update_overlays()
	if click and not event.pressed:
		_contour_wall_drag = {}
		if local.is_finite() and not is_zero_approx(float(draft.offset)) and not draft.move.has("error"):
			var plan := _site.read_plan()
			var road := _site.road_for_lot(plan.regions, layout.lot)
			var result := _site.move_room_house_wall(layout.lot, road, layout.piece, draft.edge, draft.offset)
			_install_contour(layout, result, "Сдвинуть наружную стену и границы комнат")
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _select_contour_lot(camera: Camera3D, pixel: Vector2) -> void:
	var point := _terrain_mouse_ground(camera, pixel)
	var lot := _site.lot_at(_site.read_plan().regions, point) if point.is_finite() else {}
	_selected = lot.get("id", "")
	_roof_straight_from = -1
	_roof_straight_hover = -1
	_open_contour_path = NodePath()
	_contour_cursor = Vector2.INF
	_contour_edge.clear()
	_contour_operation = 0
	var message: String = INSTRUCTIONS[_tool]
	if _tool == "open_contour":
		_pick_open_contour(camera, pixel)
		if not _open_contour_path.is_empty(): message = "Потяните точку или выберите операцию внизу."
	_refresh_cards()
	if _selected.is_empty():
		message = "Сначала выберите размеченный участок."
	elif _contour_layout().is_empty():
		message = "Для нового контура выберите свободный участок. У дома из шаблона свои инструменты в «Стенах»."
	_message(message)
	_plugin.update_overlays()


func _pick_open_contour(camera: Camera3D, pixel: Vector2) -> void:
	var eye := camera.project_ray_origin(pixel)
	var query := PhysicsRayQueryParameters3D.create(eye, eye + camera.project_ray_normal(pixel) * camera.far)
	var hit := _site.props.get_world_3d().direct_space_state.intersect_ray(query)
	var node := hit.get("collider") as Node
	while node != null and node != _site.props:
		if node.get_parent() == _site.props and node.has_meta(Site.OPEN_CONTOUR):
			_selected = node.get_meta(Site.OPEN_CONTOUR).lot_id
			_open_contour_path = NodePath(node.name)
			return
		node = node.get_parent()
	var saved_lot := _selected
	for child in _site.props.get_children():
		if not child.has_meta(Site.OPEN_CONTOUR): continue
		_selected = child.get_meta(Site.OPEN_CONTOUR).lot_id
		_open_contour_path = NodePath(child.name)
		var layout := _contour_layout()
		if not layout.is_empty() and not _contour_edge_at(layout, camera, pixel, true).is_empty(): return
	_selected = saved_lot
	_open_contour_path = NodePath()


func _apply_contour(layout: Dictionary, points: PackedVector2Array, material := -1, corner_radius := -1.0,
		fence_asset := "") -> void:
	if layout.is_empty(): return
	var house := layout.piece as Node3D
	if layout.floor_mode:
		_set_upper_floor_outline(layout, points)
		return
	if layout.storey == 2:
		var profile: Dictionary = layout.saved.get(Site.CONTOUR_ROOF, {})
		_edit_contour_roof(house, {Site.CONTOUR_ROOF: profile.merged({"points": points}, true)}, "Изменить контур крыши")
		return
	if not layout.closed:
		var data: Dictionary = layout.saved.merged({"frame": layout.grid, "points": points.duplicate(),
			"level": layout.level - 0.035, "lot_id": layout.lot.id}, true)
		data.merge(_contour_join, true)
		if material >= 0:
			data.timber = material == 1
			data.fence_asset = fence_asset
			data.erase("fence_half_depth")
		elif not data.has("timber"):
			data.timber = _contour_finish == 1
			data.fence_asset = _contour_fence_asset
		if corner_radius >= 0.0 and not is_equal_approx(Site.open_contour_radius(data), corner_radius):
			data.corner_radius = corner_radius
		elif corner_radius >= 0.0:
			return
		_install_contour(layout, _site.make_open_contour(layout.lot, data, str(house.name) if house != null else ""))
		return
	var base: Dictionary = layout.saved.get(Site.CONTOUR, {"frame": layout.grid}).duplicate(true)
	var contour: Dictionary = base if layout.storey == 0 else base.get(Site.UPPER_CONTOUR, {})
	contour.points = points.duplicate()
	if corner_radius >= 0.0:
		if layout.editing and is_equal_approx(float(contour.get("corner_radius", 0.0)), corner_radius): return
		contour.corner_radius = corner_radius
	if not contour.has("ids"):
		# Each key identifies both the corner and its outgoing wall.
		var ids := PackedInt32Array()
		for i in points.size(): ids.append(i)
		contour.ids = ids
	if layout.storey == 1: base[Site.UPPER_CONTOUR] = contour
	var styles: Dictionary = layout.saved.merged({Site.CONTOUR: base}, true)
	var plan := _site.read_plan()
	var road := _site.road_for_lot(plan.regions, layout.lot)
	_install_contour(layout, _site.make_house(layout.lot, road, styles, house))


func _set_upper_floor_outline(layout: Dictionary, points: PackedVector2Array) -> void:
	var styles: Dictionary = layout.saved.duplicate(true)
	styles[Site.CONTOUR][Site.UPPER_FLOOR] = points.duplicate()
	var plan := _site.read_plan()
	var road := _site.road_for_lot(plan.regions, layout.lot)
	var built := _site.make_house(layout.lot, road, styles, layout.piece)
	if built.has("node"): _redraw_upper_floor = false
	_install_contour(layout, built, "Изменить пол второго этажа")


func _install_contour(layout: Dictionary, built: Dictionary, house_action := "Изменить контур дома") -> void:
	if built.has("error"):
		_message(built.error)
		_refresh_cards()
		return
	var piece := layout.piece as Node3D
	var node := built.node as Node3D
	var action := house_action if piece != null else "Построить дом по контуру"
	if not layout.closed:
		action = "Изменить стену или ограду" if piece != null else "Построить стену или ограду"
		node.name = piece.name if piece != null else StringName(_next_open_contour_name())
	var changes: Array[Dictionary] = [{"parent": _site.props, "removed": piece, "added": node}]
	if not layout.closed and piece != null:
		var error := _site.rebuild_open_contour_dependents(layout.lot, node, changes)
		if not error.is_empty():
			for change in changes: change.added.free()
			_message(error)
			_refresh_cards()
			return
	_contour_draft.clear()
	_contour_cursor = Vector2.INF
	_contour_join.clear()
	_contour_edge.clear()
	if not layout.closed: _open_contour_path = NodePath(node.name)
	_commit_facade(action, changes)
	_message("Правка применена · Ctrl + Z отменяет · Ctrl + S сохраняет сцену.")


func _next_open_contour_name() -> String:
	var index := 1
	while _site.props.has_node(NodePath("ОградаПоТочкам%d" % index)): index += 1
	return "ОградаПоТочкам%d" % index


func _draw_grid_segment(overlay: Control, camera: Camera3D, a: Vector3, b: Vector3, color: Color, width := 1.0) -> void:
	if camera.is_position_behind(a) or camera.is_position_behind(b): return
	overlay.draw_line(camera.unproject_position(a), camera.unproject_position(b), color, width, true)


func _draw_build_grid(overlay: Control, camera: Camera3D, bounds: Rect2, step: float,
		world_at: Callable, boundary := PackedVector2Array()) -> void:
	for axis in 2:
		for i in range(ceili(bounds.position[axis] / step), floori(bounds.end[axis] / step) + 1):
			var a := bounds.position
			var b := bounds.end
			a[axis] = i * step
			b[axis] = a[axis]
			var major := is_equal_approx(a[axis], snappedf(a[axis], BUILD_GRID_MAJOR))
			var ink := Color(0.78, 0.93, 0.89, 0.56 if major else 0.26)
			if boundary.is_empty():
				_draw_grid_segment(overlay, camera, world_at.call(a), world_at.call(b), ink)
				continue
			for line in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), boundary):
				_draw_grid_segment(overlay, camera, world_at.call(line[0]), world_at.call(line[-1]), ink)


func _draw_contour(overlay: Control, camera: Camera3D) -> void:
	var layout := _contour_layout()
	if layout.is_empty() or not is_finite(float(layout.level)): return
	var inverse: Transform2D = layout.grid.affine_inverse()
	var boundary: PackedVector2Array = layout.footprint if not layout.footprint.is_empty() else inverse * Site.Math.plan_controls(layout.lot)
	var bounds := Rect2(boundary[0], Vector2.ZERO)
	for at in boundary: bounds = bounds.expand(at)
	var world_at := func(point: Vector2) -> Vector3: return _contour_world(layout, point)
	_draw_build_grid(overlay, camera, bounds, _contour_step(), world_at, boundary)
	for i in boundary.size():
		_draw_grid_segment(overlay, camera, _contour_world(layout, boundary[i]),
			_contour_world(layout, boundary[(i + 1) % boundary.size()]), Color(0.78, 0.93, 0.89, 0.84), 1.5)
	if _room_shell_wall_layout(layout):
		_draw_room_shell_wall(overlay, camera, layout)
		return
	var points: PackedVector2Array = layout.points.duplicate()
	var editing: bool = layout.editing
	var closed: bool = editing and layout.closed
	var color := SELECTED
	if _contour_cursor.is_finite():
		if _contour_vertex >= 0:
			points[_contour_vertex] = _contour_cursor
		elif not editing and not points.is_empty():
			closed = layout.closed and points.size() >= 3 and _contour_cursor == points[0]
			if not closed and points[-1] != _contour_cursor: points.append(_contour_cursor)
		var error := Site.contour_error(points, closed)
		if layout.storey == 2 and closed: error = Site.contour_roof_error(layout.lot, layout.saved, points, true)
		elif layout.floor_mode and closed: error = Site.upper_floor_error(layout.lot, layout.saved, points)
		if not error.is_empty() or not Geometry2D.is_point_in_polygon(_contour_cursor, boundary):
			color = Color("f18b78")
		elif closed and _contour_vertex >= 0 and Geometry2D.is_polygon_clockwise(points) != Geometry2D.is_polygon_clockwise(layout.points):
			color = Color("f18b78")
	var route := points
	if closed and layout.storey < 2 and float(layout.contour.get("corner_radius", 0.0)) > 0.0:
		var shape := Site.contour_geometry(layout.contour.merged({"points": points}, true))
		if shape.has("error"):
			color = Color("f18b78")
		else:
			route = shape.outline
			if _contour_operation == 1:
				for i in points.size():
					_draw_grid_segment(overlay, camera, _contour_world(layout, points[i]),
						_contour_world(layout, points[(i + 1) % points.size()]), OUTLINE, 1.0)
	if not layout.closed and editing and Site.open_contour_radius(layout.saved) > 0.0:
		var projected := Site.open_contour_line(layout.saved.merged({"points": points}, true))
		if projected.is_empty():
			color = Color("f18b78")
		else:
			route = inverse * projected
			if _contour_operation == 1:
				for i in range(1, points.size()):
					_draw_grid_segment(overlay, camera, _contour_world(layout, points[i - 1]),
						_contour_world(layout, points[i]), OUTLINE, 1.0)
	var count := route.size() if closed else maxi(route.size() - 1, 0)
	for i in count:
		_draw_grid_segment(overlay, camera, _contour_world(layout, route[i]),
			_contour_world(layout, route[(i + 1) % route.size()]), color, 3.0)
	if layout.storey == 2 and _contour_operation == 4:
		var profile: Dictionary = layout.saved.get(Site.CONTOUR_ROOF, {})
		for anchor in profile.get("canopy_supports", PackedVector2Array()):
			_draw_wall_handle(overlay, camera, _contour_world(layout, anchor), SELECTED)
		if not _canopy_preview.is_empty():
			var shade := Color("f18b78") if not _canopy_preview.error.is_empty() else SELECTED
			var top: Vector3 = _canopy_preview.top
			var foot: Vector3 = _canopy_preview.foot
			_draw_wall_handle(overlay, camera, top, shade)
			if foot.is_finite():
				_draw_grid_segment(overlay, camera, foot, top, shade, 3.0)
				_draw_wall_handle(overlay, camera, foot, shade)
		return
	if layout.roof_follows: return
	for i in points.size():
		_draw_wall_handle(overlay, camera, _contour_world(layout, points[i]), OUTLINE if i == 0 or editing else color)
	if layout.storey == 2 and _contour_operation == 3 and _roof_straight_from >= 0 and _roof_straight_from < points.size():
		var first := _contour_world(layout, points[_roof_straight_from])
		_draw_wall_handle(overlay, camera, first, SELECTED)
		if _roof_straight_hover >= 0 and _roof_straight_hover < points.size() and _roof_straight_hover != _roof_straight_from:
			var next := Site.Plot.ContourRoof.straightened_outline(points, _roof_straight_from, _roof_straight_hover)
			var valid := not next.is_empty() and Site.contour_roof_error(layout.lot, layout.saved, next, true).is_empty()
			var last := _contour_world(layout, points[_roof_straight_hover])
			_draw_grid_segment(overlay, camera, first, last, SELECTED if valid else Color("f18b78"), 4.0)
	if not editing and not closed and _contour_cursor.is_finite():
		_draw_wall_handle(overlay, camera, _contour_world(layout, _contour_cursor), color)
	if editing and _contour_operation in [1, 3] and not _contour_edge.is_empty():
		var at: Vector2 = _contour_edge.point
		var edge: int = _contour_edge.index
		if _contour_operation == 3 and not layout.closed:
			_draw_wall_handle(overlay, camera, _contour_world(layout, at), SELECTED)
		elif edge < points.size():
			var minimum := 0.25 if layout.storey == 2 else Site.CONTOUR_MIN_EDGE
			var fits := _contour_operation == 3 or minf(at.distance_to(points[edge]), at.distance_to(points[(edge + 1) % points.size()])) >= minimum - 0.001
			if fits and closed and layout.storey != 2:
				var contour: Dictionary = layout.saved[Site.CONTOUR]
				if layout.storey == 1: contour = contour[Site.UPPER_CONTOUR]
				var wall := layout.piece.get_node(NodePath(Site.contour_wall_name(Site.contour_ids(contour)[edge], layout.storey))) as Node3D
				var cut := Site.contour_wall_station(points, edge, at) - float(wall.get_meta(Site.CONTOUR_WALL_CUT, 0.0))
				fits = Facade.wall_split_error(wall, cut).is_empty()
			_draw_wall_handle(overlay, camera, _contour_world(layout, at), SELECTED if fits else Color("f18b78"))


func _lot_placement_cards() -> void:
	var mode := _choice_card("Размещение", ["Вдоль улицы", "Свободно по сетке"], int(_choices.get("lot_placement", 0)))
	mode.name = "LotPlacement"
	mode.item_selected.connect(func(index: int):
		_choices.lot_placement = index
		_lot_preview = {}
		_refresh_cards()
		_plugin.update_overlays())
	if _choices.get("lot_placement", 0) == 0: return
	var turn := _choice_card("Поворот участка", ["0°", "90°", "180°", "270°"], int(_choices.get("lot_turn", 0)))
	turn.item_selected.connect(func(index: int):
		_choices.lot_turn = index
		_lot_preview = {}
		_plugin.update_overlays())


func _draft_lot(id: String, regions: Array, point: Vector2, style: int) -> Dictionary:
	return _site.make_lot(id, regions, point, style, _custom_lot,
		_choices.get("lot_placement", 0) == 1, int(_choices.get("lot_turn", 0)))


func _lot_cards() -> void:
	var size := Vector2i(Site.Math.plot_rect(_lot_edit).size)
	for axis in 2:
		var field := _numeric_card("Ширина участка" if axis == 0 else "Глубина участка", size[axis], 4, 24, 1, "м")
		field.value_changed.connect(_resize_lot_edit.bind(axis))
	var free: bool = _lot_edit.get("free_placement", false)
	var entrance := _numeric_card("Вход вдоль стороны" if free else "Вход вдоль улицы", float(_lot_edit.get("entrance_fraction", 0.5)) * 100, 1, 99, 1, "%")
	entrance.tooltip_text = "Маркер в 3D показывает положение входа."
	entrance.value_changed.connect(func(value: float):
		_lot_edit.entrance_fraction = value / 100.0
		_lot_edit_error = ""
		_plugin.update_overlays())
	var apply := _button("Применить участок", "WorkshopCardButton", "GridMap")
	apply.pressed.connect(_commit_lot_edit)
	_cards.add_child(apply)
	var remove := _button("Удалить участок", "WorkshopSegmentButton")
	remove.pressed.connect(_remove_lot)
	_cards.add_child(remove)


func _remove_lot() -> void:
	var plan := _site.read_plan()
	var id: String = _lot_edit.get("id", "")
	var index: int = plan.index_of(id)
	if index < 0 or plan.regions[index].kind != "construction":
		_select_lot_edit({})
		return
	if _site.find_piece(Site.HOUSE, id) != null or not _site.open_contour_outlines(id).is_empty():
		_message("На участке есть дом или стены. Сначала удали или перенеси их.")
		return
	var fence := _site.find_piece(Site.LOT_FENCE, id)
	plan.regions.remove_at(index)
	if _commit("Удалить участок", plan, null, fence):
		_select_lot_edit({})
		_message("Участок удалён. Ctrl + Z восстанавливает участок и ограду.")


func _pick_lot_entrance(point: Vector2) -> void:
	if _lot_edit.get("free_placement", false):
		var at := Site.Math.plot_frame(_lot_edit).affine_inverse() * point
		var rect := Site.Math.plot_rect(_lot_edit)
		_lot_edit.entrance_fraction = clampf(snappedf(inverse_lerp(rect.position.x, rect.end.x, at.x), 0.01), 0.01, 0.99)
		_lot_edit_error = ""
		_refresh_cards()
		return
	var road := _site.road_for_lot(_site.read_plan().regions, _lot_edit)
	if road.is_empty(): return
	var center := _lot_edit.duplicate()
	center.entrance_fraction = 0.5
	var frontage := Site.Math.street_frontage(road, center)
	if frontage.is_empty(): return
	var curve := Site.Math.road_curve(road)
	var stations: Vector2 = frontage.stations
	var fraction := inverse_lerp(stations.x, stations.y, curve.get_closest_offset(point))
	_lot_edit.entrance_fraction = clampf(snappedf(fraction, 0.01), 0.01, 0.99)
	_lot_edit_error = ""
	_refresh_cards()


func _resize_lot_edit(value: float, axis: int) -> void:
	var rect := Site.Math.plot_rect(_lot_edit)
	var frame := Site.Math.plot_frame(_lot_edit)
	var size := Vector2i(rect.size)
	frame.origin = frame * rect.position
	if axis == 0: frame.origin += frame.x * (float(size.x) - value) * 0.5
	size[axis] = int(value)
	_lot_edit.plot_frame = frame
	_lot_edit.plot_size_m = size
	if not _lot_edit.has("entrance_fraction"): _lot_edit.entrance_fraction = 0.5
	_lot_edit.bounds = Site.Math.plot_bounds(frame, size)
	_lot_edit_error = ""
	_plugin.update_overlays()


func _commit_lot_edit() -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(_lot_edit.get("id", ""))
	if index < 0:
		_select_lot_edit({})
		return
	var saved: Dictionary = plan.regions[index]
	if Site.Plan.read(_site.map) != _lot_edit_source:
		_select_lot_edit(saved)
		_message("План изменился. Настройте участок ещё раз.")
		return
	var draft := _lot_edit.duplicate(true)
	if saved == draft:
		_message("Измените размеры или положение входа.")
		return
	var road := _site.road_for_lot(plan.regions, draft)
	var error := _lot_edit_conflict(plan.regions, saved, draft, road)
	var changes: Array[Dictionary] = []
	if error.is_empty():
		var fence := _site.find_piece(Site.LOT_FENCE, draft.id)
		if fence != null:
			var built := _site.make_lot_fence(draft, road,
				int(fence.get_meta(Site.LOT_FENCE_STYLE, 0)), int(fence.get_meta(Site.LOT_GATE_STYLE, 0)),
				fence.get_meta(Site.LOT_FENCE_ASSET, ""))
			if built.has("error"): error = built.error
			else: changes.append({"parent": _site.props, "added": built.node, "removed": fence})
	var house := _site.find_piece(Site.HOUSE, draft.id)
	if error.is_empty() and house != null and _site.entrance_wall(house) != null:
		var approach := _site.build_approach(house, road, draft)
		if approach == null: error = "От нового входа не получается провести сухой подход к двери."
		else:
			changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
			_site.stage_apron_connection(house, draft, approach, changes)
	if error.is_empty():
		plan.regions[index] = draft
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	_lot_edit_error = error
	if not error.is_empty():
		for change in changes: change.added.free()
		_message(error)
	else:
		_commit_facade("Изменить участок", changes, [{"node": _site.map, "key": Site.Plan.META, "value": plan}])
		_lot_edit_source = Site.Plan.read(_site.map)
		_message("Участок обновлён. Ctrl + Z отменяет правку.")
	_plugin.update_overlays()


func _lot_edit_conflict(regions: Array, saved: Dictionary, draft: Dictionary, road: Dictionary) -> String:
	if road.is_empty() and not draft.get("free_placement", false): return "Участку нужна улица для входа."
	if Site.Math.street_frontage(road, draft).is_empty():
		return "Калитка не помещается. Сдвиньте вход к середине передней стороны."
	if draft.get("plot_size_m") == saved.get("plot_size_m"): return ""
	var boundary := Site.Math.plan_controls(draft)
	if not Rect2i(Vector2i.ZERO, _site.extent).encloses(draft.bounds):
		return "Новая граница выходит за карту."
	for other: Dictionary in regions:
		if other.id == draft.id or not other.get("enabled", true): continue
		if other.kind == "road" and Rect2i(other.bounds).intersects(draft.bounds) and _road_crosses_lot(other, draft, regions):
			return "Новая граница пересекает улицу."
		if other.kind in ["construction", "lake", "placement", "grove"] \
				and not Geometry2D.intersect_polygons(boundary, Site.Math.plan_controls(other)).is_empty():
			return "Новая граница пересекает «%s»." % other.name
	if not _site._quarter_lot_available(draft, _site._quarter_obstacles(draft.id)):
		return "Новая граница заходит на объект или выходит за сухой рельеф."
	var limit := Site.Math.plot_rect(draft).grow(0.001)
	var inverse := Site.Math.plot_frame(draft).affine_inverse()
	for outline in _site.open_contour_outlines(draft.id):
		for point in outline:
			if not limit.has_point(inverse * point): return "Новая граница оставляет часть ограды за участком."
	var house := _site.find_piece(Site.HOUSE, draft.id)
	if house != null and not _lot_contains_house(draft, house):
		return "Дом вместе с крышей должен помещаться в новой границе."
	return ""


func _lot_contains_house(lot: Dictionary, house: Node3D) -> bool:
	var inverse := Site.Math.plot_frame(lot).affine_inverse()
	var rect := Site.Math.plot_rect(lot).grow(0.01)
	var approach := house.get_node_or_null("Подход")
	var precise: bool = house.get_meta(Site.STYLES, {}).has(Site.CONTOUR)
	for mesh: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree(): continue
		if approach != null and approach.is_ancestor_of(mesh): continue
		var vertices := mesh.mesh.get_faces() if precise else PackedVector3Array()
		if vertices.is_empty():
			var box := mesh.get_aabb()
			for i in 8: vertices.append(box.get_endpoint(i))
		for vertex in vertices:
			var point := _site.coords(mesh.to_global(vertex))
			if not rect.has_point(inverse * point): return false
	return true


func _draw_lot_edit(overlay: Control, camera: Camera3D) -> void:
	var road := _site.road_for_lot(_site.read_plan().regions, _lot_edit)
	var frontage := Site.Math.street_frontage(road, _lot_edit)
	var color := SELECTED if _lot_edit_error.is_empty() and not frontage.is_empty() else Color("f18b78")
	_outline(overlay, camera, Site.Math.plan_controls(_lot_edit), color)
	if frontage.is_empty(): return
	var gate: Vector2 = frontage.approach[0]
	_segment(overlay, camera, gate, frontage.approach[1], color, 0.0, 0.0, true)
	var house := _site.find_piece(Site.HOUSE, _lot_edit.id)
	if house != null:
		var door := _site.entrance_frame(house)
		if door != Transform3D.IDENTITY:
			var point := _site.coords(_site.props.to_global(door.origin))
			_segment(overlay, camera, gate, point, color)
	var at := _site.construction_global_surface(gate)
	if at.is_finite() and not camera.is_position_behind(at):
		_draw_overlay_marker(overlay, camera.unproject_position(at), color, "Вход")


func _edit_lot_fence(plan: Resource, lot: Dictionary) -> void:
	var old := _site.find_piece(Site.LOT_FENCE, lot.id)
	var fence: Node3D
	var style := int(_choices.get("lot_fence", 0))
	var asset: String = _library_part(style).get("previewPath", "")
	if style >= CARDS.lot_fence.size() and asset.is_empty():
		_message("Выбранной секции больше нет в библиотеке.")
		return
	var changes: Array[Dictionary] = []
	if style < CARDS.lot_fence.size() - 1 or not asset.is_empty():
		if not asset.is_empty(): style = 0
		var gate := int(_choices.get("lot_gate", 0))
		if old != null and int(old.get_meta(Site.LOT_FENCE_STYLE, 0)) == style \
				and int(old.get_meta(Site.LOT_GATE_STYLE, 0)) == gate and old.get_meta(Site.LOT_FENCE_ASSET, "") == asset:
			_message("У участка уже выбраны эти секции и вход.")
			return
		var road := _site.road_for_lot(plan.regions, lot)
		var result := _site.make_lot_fence(lot, road, style, gate, asset)
		if result.has("error"):
			_message(result.error)
			return
		fence = result.node
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house != null:
			var approach := _site.build_approach(house, road, lot, Transform3D.IDENTITY, {}, true)
			if approach == null:
				fence.free()
				_message("Через калитку не получается провести подход к двери.")
				return
			changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
			_site.stage_apron_connection(house, lot, approach, changes)
	elif old == null:
		_message("У этого участка пока нет ограды.")
		return
	changes.append({"parent": _site.props, "added": fence, "removed": old})
	_commit_facade("Поставить ограду участка" if fence != null else "Убрать ограду участка", changes)
	_message("Ограда и проход готовы." if fence != null else "Ограда убрана.")


func _level_cards() -> void:
	var shape := _choice_card("Граница", ["Два угла", "По точкам", "Набережная", "По линии"],
		3 if _level_quay.has("line") else (2 if not _level_quay.is_empty() else int(_level_by_contour)))
	shape.name = "LevelBoundary"
	shape.disabled = not _level_corners.is_empty()
	shape.item_selected.connect(func(index: int):
		_level_by_contour = index > 0
		_level_quay = {"paving": "paving", "masonry": 6, "rail": Site.Plot.RAIL_STONE, "gates": []} if index >= 2 else {}
		if index == 3: _level_quay.line = {"width": 8.0}
		_refresh_cards()
		_message(_level_hint()))
	if _level_quay.has("line"): _level_line_cards()
	if _level_corners.is_empty(): return
	if not _level_quay.is_empty(): _quay_cards()
	if _level_by_contour and _level_ready():
		var label := Label.new()
		label.text = "Ctrl + щелчок по ребру · кладка" if _level_quay.is_empty() else "Ctrl + щелчок по ребру · ограждение"
		_cards.add_child(label)
	var height := _numeric_card("Высота площадки", _level_height, -512, 512, 0.05, "м")
	height.name = "PlatformHeight"
	height.value_changed.connect(_set_level_height)
	var apply := _button("Применить площадку", "WorkshopCardButton", "PlaneMesh")
	apply.disabled = not _level_ready()
	apply.pressed.connect(_commit_level)
	_cards.add_child(apply)


func _set_level_height(value: float) -> void:
	_level_height = clampf(value, -512.0, 512.0)
	_level_error = ""
	var field := _cards.find_child("PlatformHeight", true, false) as SpinBox
	if field != null: field.set_value_no_signal(_level_height)
	_plugin.update_overlays()


func _level_height_handle() -> Vector3:
	if not _level_ready() or not is_finite(_level_height): return Vector3.INF
	var center := _level_rect().get_center() + _site.origin
	return Vector3(center.x, _level_height + 0.65, center.y)


func _level_hint() -> String:
	if _level_quay.has("line"):
		return "Поставьте точки оси. Щёлкните по внутренней точке, чтобы настроить поворот. Enter применяет."
	return "Поставьте углы контура. Enter применяет." if _level_by_contour else INSTRUCTIONS.level


func _level_line_cards() -> void:
	var line: Dictionary = _level_quay.line
	var width := _numeric_card("Ширина площадки", line.width, 4, 24, 0.5, "м")
	width.name = "LevelLineWidth"
	width.value_changed.connect(func(value: float):
		line.width = value
		_update_level_line())
	var i := _level_line_corner
	if i <= 0 or i >= _level_corners.size() - 1: return
	var radii: PackedFloat32Array = line.get("radii", PackedFloat32Array())
	var radius := _numeric_card("Радиус угла", radii[i] if i < radii.size() else 0.0, 0, 40, 0.25, "м")
	radius.name = "LevelLineRadius"
	radius.value_changed.connect(func(value: float):
		var next: PackedFloat32Array = line.get("radii", PackedFloat32Array())
		next.resize(_level_corners.size())
		next[i] = value
		line.radii = next
		_update_level_line())
	var layouts := ["setts", "continuous"]
	var corners: Dictionary = line.get("corner_paving", {})
	var layout := _choice_card("Укладка на резком углу", ["Каменный ряд", "Сплошное мощение"],
		layouts.find(corners.get(i, "setts")))
	layout.name = "LevelCornerPaving"
	layout.allow_reselect = true
	layout.tooltip_text = "Действует на выбранном резком углу при радиусе 0 м."
	layout.disabled = radius.value > 0.0
	radius.value_changed.connect(func(value: float): layout.disabled = value > 0.0)
	layout.item_selected.connect(func(index: int):
		corners[i] = layouts[index]
		line.corner_paving = corners)


func _update_level_line() -> void:
	var result := Levels.line_outline(_level_corners, _level_quay.line)
	_level_error = result.get("error", "")
	var points: PackedVector2Array = result.get("points", PackedVector2Array())
	if not points.is_empty() and points != _level_line_boundary:
		if not _level_line_boundary.is_empty():
			_level_quay.gates = Levels.project_line_gates(_level_line_boundary, points, _level_quay.gates)
			var edges: Array = []
			for edge: int in _level_quay.line.get("rail_off", []):
				edges.append({"edge": edge, "along": 0.5, "width": 0.0})
			_level_quay.line.rail_off = Levels.project_line_gates(_level_line_boundary, points, edges).map(
				func(edge: Dictionary) -> int: return edge.edge)
		_level_line_boundary = points
	_plugin.update_overlays()


func _quay_cards() -> void:
	var grade := CheckBox.new()
	grade.name = "QuayGradeGround"
	grade.text = "Выравнивать рельеф"
	grade.set_pressed_no_signal(_level_quay.get("grade_ground", false))
	grade.toggled.connect(func(enabled: bool): _level_quay.grade_ground = enabled)
	_cards.add_child(grade)
	_paving_joint_cards()
	_paving_ring_cards()
	var split: Dictionary = _level_quay.get("paving_split", {})
	var ring: Dictionary = _level_quay.get("paving_ring", {})
	var finish: Dictionary = _level_quay if split.is_empty() else split.zones[_level_paving_zone]
	var editing_ring := _level_ring_edit and not ring.is_empty()
	if editing_ring: finish = ring
	if _level_paving_edit and _level_paving_closed: finish = _level_quay.get("paving_inset", {})
	if not finish.is_empty(): _paving_finish_cards(finish, editing_ring)
	var finishes := [6, 2]
	var masonry := _choice_card("Подпорная кладка", ["Светлый тёсаный камень", "Тёмная кладка"], finishes.find(_level_quay.masonry))
	masonry.item_selected.connect(func(index: int): _level_quay.masonry = finishes[index])
	var rails := [-1, Site.Plot.RAIL_STONE, Site.Plot.RAIL_METAL, Site.Plot.RAIL_WOOD]
	var rail := _choice_card("Ограждение", ["Без ограждения", "Камень", "Металл", "Дерево"], rails.find(_level_quay.rail))
	rail.item_selected.connect(func(index: int): _level_quay.rail = rails[index])
	var curbs := ["Светлый камень", "Гранит", "Без бордюра"]
	var curb := _choice_card("Бордюр площадки", curbs, Site.Plan.CURB_STYLES.find(_level_quay.get("curb", Site.Plan.CURB_DEFAULT)))
	curb.item_selected.connect(func(index: int): _level_quay.curb = Site.Plan.CURB_STYLES[index])
	if not _level_ready(): return
	var width := _numeric_card("Ширина нового прохода", _level_gate_width, 1.6, 8.0, 0.1, "м")
	width.value_changed.connect(func(value: float): _level_gate_width = value)
	var gate := _button("Отметить проход", "WorkshopCardButton")
	gate.name = "QuayEntrance"
	gate.toggle_mode = true
	gate.set_pressed_no_signal(_level_gate_mode)
	gate.toggled.connect(func(enabled: bool):
		_level_gate_mode = enabled
		if enabled:
			_level_paving_edit = false
			_level_ring_edit = false
			_refresh_cards()
			_message("Щёлкните по ребру. Щелчок по отмеченному проходу удаляет его."))
	_cards.add_child(gate)


func _paving_finish_cards(settings: Dictionary, editing_ring: bool, prefix := "LevelPaving") -> Array[SpinBox]:
	var finishes := Levels.PAVING_FINISHES.keys()
	var labels := Levels.PAVING_FINISHES.values().map(func(finish: Dictionary) -> String: return finish.title)
	var paving := _choice_card("Мощение", labels, finishes.find(settings.paving))
	paving.name = prefix + "Finish"
	paving.item_selected.connect(func(index: int): settings.paving = finishes[index])
	var scale := _numeric_card("Масштаб мощения", settings.get("paving_scale", 1.0),
		Levels.PAVING_SCALE_MIN, Levels.PAVING_SCALE_MAX, 0.05, "×")
	scale.name = prefix + "Scale"
	scale.tooltip_text = ("Задаёт примерный размер камней. Кладка подгоняется под ширину зоны."
		if editing_ring else "2× увеличивает размер камней вдвое.")
	scale.value_changed.connect(func(value: float): settings.paving_scale = value)
	var angle := _numeric_card("Поворот рисунка", settings.get("paving_angle_deg", 0.0), -180, 180, 1.0, "°")
	angle.name = prefix + "Angle"
	angle.tooltip_text = "Поворот рисунка относительно контура зоны."
	angle.value_changed.connect(func(value: float): settings.paving_angle_deg = value)
	return [scale, angle]


func _paving_joint_cards() -> void:
	if _level_outline().size() < 3: return
	var edit := _button("Стык по точкам", "WorkshopCardButton", "Curve3D")
	edit.name = "LevelPavingJoint"
	edit.toggle_mode = true
	edit.set_pressed_no_signal(_level_paving_edit)
	edit.toggled.connect(func(enabled: bool):
		_level_paving_edit = enabled
		if enabled:
			_level_gate_mode = false
			_level_ring_edit = false
		_refresh_cards()
		_plugin.update_overlays()
		if enabled: _paving_joint_hint())
	_cards.add_child(edit)
	if _level_paving_edit:
		var mode := _choice_card("Форма стыка", ["От края до края", "Замкнутый контур"], int(_level_paving_closed))
		mode.name = "LevelPavingJointMode"
		mode.item_selected.connect(func(i: int):
			_level_paving_closed = i == 1
			_level_paving_draft.clear()
			_level_paving_drag = -1
			_level_error = ""
			_refresh_cards()
			_plugin.update_overlays()
			_paving_joint_hint())
	var key := _paving_joint_key()
	var joint: Dictionary = _level_quay.get(key, {})
	if joint.is_empty(): return
	if key == "paving_split":
		var zone := _choice_card("Зона мощения", ["Первая зона", "Вторая зона"], _level_paving_zone)
		zone.name = "LevelPavingZone"
		zone.item_selected.connect(func(i: int):
			_level_paving_zone = i
			_refresh_cards()
			_plugin.update_overlays())
	elif _level_inset_corner >= 0:
		_inset_radius_card(joint)
	var curb := _choice_card("Каменный ряд стыка", ["Светлый камень", "Гранит", "Без ряда"],
		Site.Plan.CURB_STYLES.find(joint.curb))
	curb.name = "LevelPavingJointCurb"
	curb.item_selected.connect(func(i: int): joint.curb = Site.Plan.CURB_STYLES[i])
	var width := _numeric_card("Ширина ряда", joint.width, 0.10, 0.60, 0.01, "м")
	width.name = "LevelPavingJointWidth"
	width.value_changed.connect(func(value: float): joint.width = value)
	var remove := _button("Убрать вставку" if key == "paving_inset" else "Убрать стык", "WorkshopCardButton", "Remove")
	remove.name = "LevelRemovePavingJoint"
	remove.pressed.connect(func():
		_level_quay.erase(key)
		_level_inset_corner = -1
		_level_paving_zone = 0
		_level_error = ""
		_refresh_cards()
		_plugin.update_overlays())
	_cards.add_child(remove)


func _inset_radius_card(zone: Dictionary) -> void:
	var corner := _level_inset_corner
	var maximum := floorf(Levels.MeshPaving.inset_radius_limit(zone.points, corner) * 20.0) / 20.0
	if maximum <= 0.0: return
	var radii: PackedFloat32Array = zone.get("corner_radii_m", PackedFloat32Array())
	radii.resize(zone.points.size())
	var radius := _numeric_card("Радиус угла вставки", minf(radii[corner], maximum), 0.0, maximum, 0.05, "м")
	radius.name = "LevelInsetCornerRadius"
	radius.tooltip_text = "0 м оставляет острый угол. Максимум зависит от соседних отрезков."
	radius.value_changed.connect(func(value: float):
		var next: PackedFloat32Array = zone.get("corner_radii_m", PackedFloat32Array())
		next.resize(zone.points.size())
		next[corner] = value
		zone.corner_radii_m = next
		_level_error = Levels.paving_inset_error(_level_outline(), _level_quay)
		if not _level_error.is_empty(): _message(_level_error)
		_plugin.update_overlays())


func _paving_joint_key() -> String:
	return "paving_inset" if _level_paving_edit and _level_paving_closed else "paving_split"


func _paving_joint_hint() -> void:
	if _level_paving_closed:
		_message("Выберите вершину, чтобы задать радиус, или перетащите её. Enter применяет."
			if _level_quay.has("paving_inset") else "Поставьте точки внутри площадки и щёлкните по первой, чтобы замкнуть контур.")
	else:
		_message("Щёлкните по зоне или перетащите точку стыка." if _level_quay.has("paving_split")
			else "Начните у края, поставьте точки внутри и завершите на другом краю. Backspace убирает точку.")


func _paving_ring_cards() -> void:
	if _level_outline().size() < 3: return
	var edit := _button("Круговая зона", "WorkshopCardButton", "CircleShape2D")
	edit.name = "LevelPavingRing"
	edit.toggle_mode = true
	edit.set_pressed_no_signal(_level_ring_edit)
	edit.toggled.connect(func(enabled: bool):
		_level_ring_edit = enabled
		if enabled:
			_level_gate_mode = false
			_level_paving_edit = false
			_message("Щёлкните по центру круга. Enter применяет настройки.")
		_refresh_cards()
		_plugin.update_overlays())
	_cards.add_child(edit)
	var ring: Dictionary = _level_quay.get("paving_ring", {})
	if not _level_ring_edit or ring.is_empty(): return
	for spec in [["inner_m", "Внутренний радиус", "LevelRingInner", Levels.Ring.MIN_INNER],
			["outer_m", "Внешний радиус", "LevelRingOuter", 0.5]]:
		var key: String = spec[0]
		var radius := _numeric_card(spec[1], ring[key], spec[3], 32.0, 0.05, "м")
		radius.name = spec[2]
		radius.value_changed.connect(func(value: float):
			ring[key] = value
			_validate_paving_ring())
	var layouts := ["rings", "radial"]
	var layout := _choice_card("Раскладка круга", ["Кольцами", "Радиальными рядами"], layouts.find(ring.layout))
	layout.name = "LevelRingLayout"
	layout.item_selected.connect(func(i: int): ring.layout = layouts[i])
	var curb := _choice_card("Бордюр круга", ["Светлый камень", "Гранит", "Без бордюра"],
		Site.Plan.CURB_STYLES.find(ring.curb))
	curb.name = "LevelRingCurb"
	curb.item_selected.connect(func(i: int):
		ring.curb = Site.Plan.CURB_STYLES[i]
		_validate_paving_ring())
	var width := _numeric_card("Ширина бордюра круга", ring.width, 0.10, 0.60, 0.01, "м")
	width.name = "LevelRingCurbWidth"
	width.tooltip_text = "В узком кольце бордюры сужаются, чтобы оставить место для мощения."
	width.value_changed.connect(func(value: float):
		ring.width = value
		_validate_paving_ring())
	var remove := _button("Убрать круговую зону", "WorkshopCardButton", "Remove")
	remove.name = "LevelRemovePavingRing"
	remove.pressed.connect(func():
		_level_quay.erase("paving_ring")
		_validate_paving_ring()
		_refresh_cards())
	_cards.add_child(remove)


func _validate_paving_ring() -> void:
	_level_error = Levels.paving_ring_error(_level_outline(), _level_quay)
	if not _level_error.is_empty(): _message(_level_error)
	_plugin.update_overlays()


func _level_ring_input(camera: Camera3D, event: InputEventMouse) -> int:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event.pressed: return EditorPlugin.AFTER_GUI_INPUT_STOP
	var at: Variant = Plane(Vector3.UP, _level_height + 0.1).intersects_ray(
		camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
	if not at is Vector3: return EditorPlugin.AFTER_GUI_INPUT_STOP
	var point := _site.coords(at).snapped(Vector2.ONE * 0.25)
	if not _level_quay.has("paving_ring"):
		_level_quay.paving_ring = {"inner_m": 1.25, "outer_m": 3.0, "layout": "rings",
			"paving": "rectangular_setts", "paving_scale": 1.0, "paving_angle_deg": 0.0,
			"curb": Site.Plan.CURB_DEFAULT, "width": RoadFinish.SETT_WIDTH}
	_level_quay.paving_ring.center = point
	_refresh_cards()
	_validate_paving_ring()
	if _level_error.is_empty(): _message("Центр задан. Настройте радиусы и раскладку, затем нажмите Enter.")
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _level_paving_input(camera: Camera3D, event: InputEventMouse) -> int:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_level_paving_drag = -1
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseMotion and _level_paving_drag < 0:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT: return EditorPlugin.AFTER_GUI_INPUT_PASS
		if not event.pressed:
			_level_paving_drag = -1
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	var at: Variant = Plane(Vector3.UP, _level_height + 0.1).intersects_ray(
		camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
	if not at is Vector3: return EditorPlugin.AFTER_GUI_INPUT_STOP
	var raw := _site.coords(at)
	var outline := _level_outline()
	var edge := Levels.edge_at(outline, raw)
	var point := raw.snapped(Vector2.ONE * 0.25)
	var joint: Dictionary = _level_quay.get(_paving_joint_key(), {})
	if _level_paving_drag >= 0:
		var path: PackedVector2Array = joint.points
		var endpoint := not _level_paving_closed and (_level_paving_drag == 0 or _level_paving_drag == path.size() - 1)
		path[_level_paving_drag] = edge.point if endpoint and edge.distance <= Levels.QUAY_SNAP else point
		joint.points = path
		_level_error = Levels.paving_inset_error(outline, _level_quay) if _level_paving_closed \
			else Levels.paving_split(outline, path).get("error", "")
	elif not joint.is_empty():
		for i in joint.points.size():
			var cursor := camera.unproject_position(_level_corner(joint.points[i]))
			if cursor.distance_to(event.position) > 12.0: continue
			_level_paving_drag = i
			if _level_paving_closed:
				_level_inset_corner = i
				_refresh_cards()
				_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if _level_paving_closed: return EditorPlugin.AFTER_GUI_INPUT_STOP
		var result := Levels.paving_split(outline, joint.points)
		for i in result.get("zones", []).size():
			if Geometry2D.is_point_in_polygon(raw, result.zones[i]):
				_level_paving_zone = i
				_refresh_cards()
				break
	elif _level_paving_closed:
		var close := _level_paving_draft.size() >= 3 and camera.unproject_position(
			_level_corner(_level_paving_draft[0])).distance_to(event.position) <= 12.0
		_add_paving_inset_point(outline, point, close)
	else:
		_add_paving_joint_point(outline, point, edge)
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _add_paving_inset_point(outline: PackedVector2Array, point: Vector2, close: bool) -> void:
	if close:
		var inset := {"points": _level_paving_draft.duplicate(), "paving": "rectangular_setts",
			"paving_scale": 1.0, "paving_angle_deg": 0.0, "curb": Site.Plan.CURB_DEFAULT, "width": RoadFinish.SETT_WIDTH}
		_level_error = Levels.paving_inset_error(outline, _level_quay.merged({"paving_inset": inset}, true))
		if not _level_error.is_empty():
			_message(_level_error)
			return
		_level_quay.paving_inset = inset
		_level_inset_corner = 0
		_level_paving_draft.clear()
		_refresh_cards()
		_paving_joint_hint()
	elif _level_paving_draft.size() >= 32:
		_message("Щёлкните по первой точке, чтобы замкнуть контур.")
	elif Geometry2D.is_point_in_polygon(point, outline) and Levels.edge_at(outline, point).distance >= 0.02:
		if not _level_paving_draft.has(point): _level_paving_draft.append(point)
		_level_error = ""
	else:
		_message("Поставьте точку внутри площадки.")


func _add_paving_joint_point(outline: PackedVector2Array, point: Vector2, edge: Dictionary) -> void:
	if edge.distance <= Levels.QUAY_SNAP:
		if _level_paving_draft.is_empty():
			_level_paving_draft.append(edge.point)
			return
		var path := _level_paving_draft.duplicate()
		path.append(edge.point)
		var result := Levels.paving_split(outline, path)
		if result.has("error"):
			_level_error = result.error
			_message(_level_error)
			return
		var finish := {"paving": _level_quay.paving, "paving_scale": _level_quay.get("paving_scale", 1.0),
			"paving_angle_deg": _level_quay.get("paving_angle_deg", 0.0)}
		_level_quay.paving_split = {"points": result.points, "zones": [finish, finish.duplicate()],
			"curb": Site.Plan.CURB_DEFAULT, "width": RoadFinish.SETT_WIDTH}
		_level_paving_draft.clear()
		_level_error = ""
		_refresh_cards()
		_message("Щёлкните по зоне и настройте её покрытие. Enter применяет стык и настройки.")
	elif _level_paving_draft.is_empty():
		_message("Первая точка стыка должна лежать на краю площадки.")
	elif _level_paving_draft.size() >= 31:
		_message("Линия стыка уже набрана. Поставьте последнюю точку на краю.")
	elif Geometry2D.is_point_in_polygon(point, outline):
		_level_paving_draft.append(point)
		_level_error = ""
	else:
		_message("Поставьте точку стыка внутри площадки.")


func _level_ready() -> bool:
	return _level_corners.size() >= (3 if _level_by_contour and not _level_quay.has("line") else 2)


func _level_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
			_reset_pointer()
			_refresh_cards()
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_PASS
		if event.keycode == KEY_BACKSPACE and _level_paving_edit and not _level_paving_draft.is_empty():
			_level_paving_draft.resize(_level_paving_draft.size() - 1)
			_level_error = ""
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _level_ready():
			_commit_level()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event.keycode == KEY_ESCAPE:
			_reset_pointer()
			_refresh_cards()
			_message(INSTRUCTIONS.level)
			_plugin.update_overlays()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _level_ring_edit and not event.shift_pressed: return _level_ring_input(camera, event)
	if _level_paving_edit and not event.shift_pressed:
		return _level_paving_input(camera, event)
	if not _level_height_drag.is_empty():
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var delta: Vector2 = event.position - _level_height_drag.pixel
			var axis: Vector2 = _level_height_drag.axis
			_set_level_height(snappedf(float(_level_height_drag.height) + delta.dot(axis) / axis.length_squared(), 0.05))
			_surface_cursor.clear()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_level_height_drag.clear()
			_message("Высота задана. Enter пересобирает площадку и её основание.")
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion and _level_drag >= 0:
		var plane := Plane(Vector3.UP, _level_height)
		var at: Variant = plane.intersects_ray(camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
		if at != null:
			_level_corners[_level_drag] = _site.coords(at).snapped(Vector2.ONE * _site.terrain.vertex_spacing)
			_level_grid_anchor(camera, event.position)
			if _level_quay.has("line"): _update_level_line()
			else:
				if not _level_quay.is_empty():
					_level_quay.gates = Levels.follow_quay_edges(_level_drag_contour, _level_corners, _level_drag_gates)
				_level_error = ""
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseMotion and not event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_level_grid_anchor(camera, event.position)
		_plugin.update_overlays()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event.pressed:
		_level_drag = -1
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var hit := _construction_hit(camera.project_ray_origin(event.position),
		camera.project_ray_normal(event.position), camera.far)
	var raw: Vector3 = hit.get("position", Vector3.INF)
	var point := _construction_coords(raw, _site.terrain.vertex_spacing)
	_surface_cursor = _cursor_marker(hit, raw, point, _site.terrain.vertex_spacing)
	if event.shift_pressed:
		_select_level(_construction_coords(raw))
	elif _level_by_contour and _level_ready() and event.is_command_or_control_pressed():
		_toggle_level_wall(camera, event.position)
	elif _level_gate_mode and _level_ready():
		_toggle_quay_gate(camera, event.position)
	else:
		var height_handle := _level_height_handle()
		if height_handle.is_finite() and not camera.is_position_behind(height_handle):
			var screen := camera.unproject_position(height_handle)
			var axis := camera.unproject_position(height_handle + Vector3.UP) - screen
			if axis.length() > 5.0 and screen.distance_to(event.position) <= 16.0:
				_level_height_drag = {"pixel": event.position, "axis": axis, "height": _level_height}
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		for i in (_level_corners.size() if _level_ready() else 0):
			var at := _level_corner(_level_corners[i])
			if not camera.is_position_behind(at) and camera.unproject_position(at).distance_to(event.position) <= 13.0:
				_level_drag = i
				if _level_quay.has("line"):
					_level_line_corner = i
					_refresh_cards()
					_plugin.update_overlays()
				_level_drag_contour = _level_corners.duplicate()
				_level_drag_gates = _level_quay.get("gates", []).duplicate(true)
				return EditorPlugin.AFTER_GUI_INPUT_STOP
		var ground := _level_pointer_height(hit, point)
		if not ground.is_finite() and point.is_finite() and not _level_quay.is_empty():
			var seabed := _site.sample(point)
			if seabed.get("solid", false):
				ground = _site.props.to_global(seabed.position)
				ground.y = maxf(ground.y, float(seabed.water_y) + _site.props.global_position.y + 0.6)
		var limit := 32 if _level_quay.has("line") else 48
		var adding := _level_id.is_empty() and (_level_corners.size() < limit if _level_by_contour else not _level_ready())
		if ground.is_finite() and adding:
			if _level_corners.has(point): return EditorPlugin.AFTER_GUI_INPUT_STOP
			if not _level_by_contour and _level_corners.size() == 1 \
					and (point.x == _level_corners[0].x or point.y == _level_corners[0].y):
				_message("Укажите противоположный угол, чтобы у площадки были ширина и длина.")
				return EditorPlugin.AFTER_GUI_INPUT_STOP
			_level_corners.append(point)
			if _level_corners.size() == 1: _level_height = ground.y
			if _level_quay.has("line"): _update_level_line()
			_refresh_cards()
			_message(_level_hint() if _level_by_contour else
				("Выберите противоположный угол." if not _level_ready() else "Задайте высоту. Enter применяет."))
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _level_outline() -> PackedVector2Array:
	return _level_line_boundary if _level_quay.has("line") else _level_corners


func _level_edge_hit(camera: Camera3D, pixel: Vector2) -> Dictionary:
	var best := 14.0
	var hit := {}
	var points := _level_outline()
	for i in points.size():
		var first := _level_corner(points[i])
		var last := _level_corner(points[(i + 1) % points.size()])
		if camera.is_position_behind(first) or camera.is_position_behind(last): continue
		var a := camera.unproject_position(first)
		var b := camera.unproject_position(last)
		if a.distance_squared_to(b) < 0.01: continue
		var nearest := Geometry2D.get_closest_point_to_segment(pixel, a, b)
		var distance := pixel.distance_to(nearest)
		if distance >= best: continue
		best = distance
		var plane := Plane(Vector3.UP, first.y)
		var at: Variant = plane.intersects_ray(camera.project_ray_origin(nearest), camera.project_ray_normal(nearest))
		if at is Vector3:
			hit = {"edge": i, "along": clampf((at - first).dot(last - first) / first.distance_squared_to(last), 0.0, 1.0)}
	return hit


func _toggle_quay_gate(camera: Camera3D, pixel: Vector2) -> void:
	var hit := _level_edge_hit(camera, pixel)
	if hit.is_empty(): return
	var index: int = hit.edge
	var points := _level_outline()
	var length := points[index].distance_to(points[(index + 1) % points.size()])
	var gates: Array = _level_quay.gates
	var existing := gates.find_custom(func(gate: Dictionary): return gate.edge == index and absf(gate.along - hit.along) * length <= 0.6)
	if existing >= 0:
		gates.remove_at(existing)
		_message("Проход снят.")
	elif minf(hit.along, 1.0 - hit.along) * length >= _level_gate_width * 0.5:
		gates.append({"id": str(ResourceUID.create_id()), "edge": index, "along": hit.along, "width": _level_gate_width})
		_message("Проход отмечен. К нему можно подвести дорогу, лестницу или причал.")
	else:
		_message("Отступите от угла, чтобы проход поместился на ребре.")
	_level_error = ""


func _toggle_level_wall(camera: Camera3D, pixel: Vector2) -> void:
	var hit := _level_edge_hit(camera, pixel)
	if hit.is_empty(): return
	var edge: int = hit.edge
	if _level_quay.has("line"):
		var off: Array = _level_quay.line.get("rail_off", [])
		if off.has(edge): off.erase(edge)
		else: off.append(edge)
		_level_quay.line.rail_off = off
		return
	var existing := _level_walls.find(edge)
	if existing >= 0: _level_walls.remove_at(existing)
	else: _level_walls.append(edge)
	_level_error = ""
	if _level_quay.is_empty():
		_message("Кладка снята с ребра." if existing >= 0 else "По ребру будет кладка с проходом у лестницы.")
	else:
		_message("Ограждение снято с ребра." if existing >= 0 else "На ребре будет ограждение с отмеченными проходами.")


func _select_level(point: Vector2) -> void:
	_reset_pointer()
	for node in _site.props.get_children():
		if not node.has_meta(Levels.TAG): continue
		var level: Dictionary = node.get_meta(Levels.TAG)
		var rect: Rect2 = level.rect
		if not Levels.contains(level, point, 0.1): continue
		_level_id = level.id
		_level_height = level.height
		_level_corners = level.get("points", PackedVector2Array()).duplicate()
		_level_by_contour = not _level_corners.is_empty()
		if not _level_by_contour: _level_corners = PackedVector2Array([rect.position, rect.end])
		_level_walls = level.get("walls", PackedInt32Array()).duplicate()
		_level_quay = level.get("quay", {}).duplicate(true)
		_level_paving_closed = _level_quay.has("paving_inset") and not _level_quay.has("paving_split")
		if _level_quay.has("line"):
			_level_line_boundary = _level_corners
			_level_corners = _level_quay.line.points.duplicate()
		if not _level_quay.is_empty() and not _level_quay.has("grade_ground"):
			_level_quay.grade_ground = not level.patch.cells.is_empty()
		break
	_refresh_cards()
	_message(INSTRUCTIONS.level if _level_id.is_empty() else "Перетащите угол или измените высоту. Enter применяет.")


func _level_corner(point: Vector2) -> Vector3:
	var at := point + _site.origin
	return Vector3(at.x, _level_height + 0.10, at.y)


func _level_rect() -> Rect2:
	return Levels.bounds(_level_corners)


func _draw_level(overlay: Control, camera: Camera3D) -> void:
	if _level_corners.is_empty() or not is_finite(_level_height): return
	var color := SELECTED if _level_error.is_empty() else Color("f18b78")
	if not _level_ready() and _surface_cursor.has("point"):
		var next: Vector2 = _surface_cursor.point
		var preview := _level_corners.duplicate()
		if _level_by_contour or preview[0].x != next.x and preview[0].y != next.y:
			preview.append(next)
			if not _level_by_contour: preview = Site.Math.rectangle_points(Levels.bounds(preview))
			var count := preview.size() - int(_level_by_contour)
			for index in count:
				_water_level_segment(overlay, camera, _level_corner(preview[index]),
					_level_corner(preview[(index + 1) % preview.size()]), color)
	var points := _level_outline() if _level_by_contour else Site.Math.rectangle_points(_level_rect()) if _level_ready() else PackedVector2Array()
	if _level_quay.has("line"):
		for i in range(1, _level_corners.size()):
			_water_level_segment(overlay, camera, _level_corner(_level_corners[i - 1]), _level_corner(_level_corners[i]), OUTLINE)
	var count := points.size() if _level_ready() else points.size() - 1
	for i in count:
		var guarded: bool = i in _level_walls if not _level_quay.has("line") else i not in _level_quay.line.get("rail_off", [])
		var edge_color := OUTLINE if guarded and _level_error.is_empty() else color
		_water_level_segment(overlay, camera, _level_corner(points[i]), _level_corner(points[(i + 1) % points.size()]), edge_color)
	for point in _level_corners:
		var at := _level_corner(point)
		if not camera.is_position_behind(at):
			overlay.draw_circle(camera.unproject_position(at), 7.0, color, true, -1.0, true)
	var height_handle := _level_height_handle()
	if height_handle.is_finite() and not camera.is_position_behind(height_handle):
		_water_level_segment(overlay, camera, height_handle - Vector3.UP * 0.55, height_handle, OUTLINE)
		_draw_overlay_marker(overlay, camera.unproject_position(height_handle), OUTLINE, "Высота %.2f м" % _level_height)
	_draw_quay_gates(overlay, camera)
	_draw_paving_joint(overlay, camera)
	_draw_paving_ring(overlay, camera)


func _draw_paving_ring(overlay: Control, camera: Camera3D) -> void:
	var ring: Dictionary = _level_quay.get("paving_ring", {})
	if ring.is_empty(): return
	var color := Color("ffd482") if _level_error.is_empty() else Color("f18b78")
	for radius: float in [ring.inner_m, ring.outer_m]:
		var circle := Levels.Ring.circle(ring.center, radius)
		for i in circle.size():
			_water_level_segment(overlay, camera, _level_corner(circle[i]), _level_corner(circle[(i + 1) % circle.size()]), color)
	var center := _level_corner(ring.center)
	if _level_ring_edit and not camera.is_position_behind(center):
		overlay.draw_circle(camera.unproject_position(center), 5.0, color, true, -1.0, true)


func _draw_paving_joint(overlay: Control, camera: Camera3D) -> void:
	var split: Dictionary = _level_quay.get("paving_split", {})
	var path: PackedVector2Array = split.get("points", _level_paving_draft)
	var color := Color("ffd482") if _level_error.is_empty() else Color("f18b78")
	var active := _level_paving_edit and not _level_paving_closed
	if _level_paving_closed: path = split.get("points", PackedVector2Array())
	if not split.is_empty() and active:
		var zones: Array = Levels.paving_split(_level_outline(), path).get("zones", [])
		if not zones.is_empty():
			var zone: PackedVector2Array = zones[_level_paving_zone]
			for i in zone.size():
				_water_level_segment(overlay, camera, _level_corner(zone[i]), _level_corner(zone[(i + 1) % zone.size()]), SELECTED)
	_draw_paving_outline(overlay, camera, path, color, active, false)
	var inset: Dictionary = _level_quay.get("paving_inset", {})
	var inset_active := _level_paving_edit and _level_paving_closed
	if inset_active or not inset.is_empty():
		if inset.is_empty():
			_draw_paving_outline(overlay, camera, _level_paving_draft, color, inset_active, false)
		else:
			var shape: PackedVector2Array = Levels.MeshPaving.inset_shape(inset).points
			_draw_paving_outline(overlay, camera, shape, color, false, true)
			if inset_active:
				for i in inset.points.size():
					var at := _level_corner(inset.points[i])
					if camera.is_position_behind(at): continue
					var size := 7.0 if i == _level_inset_corner else 5.0
					overlay.draw_circle(camera.unproject_position(at), size, color, true, -1.0, true)


func _draw_paving_outline(overlay: Control, camera: Camera3D, path: PackedVector2Array,
		color: Color, handles: bool, closed: bool) -> void:
	for i in path.size():
		var at := _level_corner(path[i])
		if i > 0 or closed: _water_level_segment(overlay, camera, _level_corner(path[i - 1]), at, color)
		if handles and not camera.is_position_behind(at):
			overlay.draw_circle(camera.unproject_position(at), 5.0, color, true, -1.0, true)


func _draw_quay_gates(overlay: Control, camera: Camera3D) -> void:
	var points := _level_outline()
	var record := {"points": points}
	for gate: Dictionary in _level_quay.get("gates", []):
		if gate.edge < 0 or gate.edge >= points.size(): continue
		var at := _level_corner(Levels.gate_point(record, gate))
		if not camera.is_position_behind(at):
			overlay.draw_circle(camera.unproject_position(at), 8.0, Color("ffd482"), true, -1.0, true)


func _commit_level() -> void:
	if not _level_ready() or not is_finite(_level_height): return
	if not _level_paving_draft.is_empty():
		_message("Щёлкните по первой точке, чтобы замкнуть контур." if _level_paving_closed
			else "Завершите линию стыка на краю площадки.")
		return
	var old: Node3D
	var id := _level_id
	for node in _site.props.get_children():
		if node.get_meta(Levels.TAG, {}).get("id", "") == id and not id.is_empty():
			old = node
			break
	if old == null:
		if not id.is_empty():
			_message("Выберите сохранённую площадку заново.")
			return
		id = str(ResourceUID.create_id())
	var points := _level_outline() if _level_by_contour else PackedVector2Array()
	var walls := _level_walls
	if _level_quay.has("line"):
		var current := Levels.line_outline(_level_corners, _level_quay.line)
		if current.has("error"):
			_message(current.error)
			return
		points = current.points
		_level_quay.line.points = _level_corners.duplicate()
		walls = PackedInt32Array()
		for i in points.size():
			if i not in _level_quay.line.get("rail_off", []): walls.append(i)
	var rect := Levels.bounds(points) if not points.is_empty() else _level_rect()
	var level := _stage_level(id, rect, old, points, walls, _level_height, _level_quay)
	if not level.has("error"):
		_commit_facade("Изменить площадку" if old != null else "Создать площадку", level.changes, [
			{"node": _site.map, "key": Site.Plan.META, "value": level.plan},
			{"node": _site.map, "key": Site.ORIGIN, "value": _site.origin},
		], [], false, level.patch)
		_level_id = id
		if _level_quay.has("paving_split"):
			_level_quay.paving_split.points = level.changes[0].added.get_meta(Levels.TAG).quay.paving_split.points
		if not _level_by_contour: _level_corners = PackedVector2Array([rect.position, rect.end])
		_refresh_cards()
		_message("Площадка и связанные проходы обновлены. Ctrl + Z отменяет правку.")
	_level_error = level.get("error", "")
	if not _level_error.is_empty(): _message(_level_error)
	_plugin.update_overlays()


func _stage_level(id: String, rect: Rect2, old: Node3D, points: PackedVector2Array, walls: PackedInt32Array,
		height: float, quay: Dictionary, stair := {}) -> Dictionary:
	var level := Levels.stage(_site, id, rect, height, old, points, walls, quay, stair)
	if level.has("error"): return level
	var plan := _site.read_plan()
	var changes: Array[Dictionary] = [{"parent": _site.props, "added": level.node, "removed": old}]
	var roads := {}
	_site.terrain_draft = level.heights
	_site.deck_draft = level.node.get_meta(Levels.TAG)
	var error := Levels.build_paving(_site, level)
	if error.is_empty(): error = Levels.build_walls(_site, level)
	if error.is_empty():
		error = _stage_level_connections(plan, roads, changes, level.area, old, level.node.get_meta(Levels.TAG), stair.get("old"))
	var new_stair: Node3D
	if error.is_empty() and not stair.is_empty():
		var built := _quay_stair(stair, level.node.get_meta(Levels.TAG))
		error = built.get("error", "")
		if error.is_empty():
			new_stair = built.node
			var previous_stair: Node3D = stair.get("old")
			if previous_stair != null: new_stair.name = previous_stair.name
			changes.append({"parent": _site.props, "added": new_stair, "removed": previous_stair})
	if error.is_empty() and not quay.is_empty():
		error = Grade.stage_level_piers(_site, level.node.get_meta(Levels.TAG), plan.regions, changes)
	if error.is_empty(): _stage_road_medians(plan, roads, changes)
	_site.terrain_draft = {}
	_site.deck_draft = {}
	if not error.is_empty():
		for change in changes:
			if change.added != null: change.added.free()
		return {"error": error}
	return {"plan": plan, "changes": changes, "patch": level.patch, "stair": new_stair}


func _stage_level_connections(plan: Resource, changed: Dictionary, changes: Array[Dictionary],
		area: Rect2, old: Node3D, record: Dictionary, skip_stair: Node3D = null) -> String:
	var previous: Array = plan.regions.duplicate(true)
	var original: Dictionary = old.get_meta(Levels.TAG) if old != null else record
	var old_rect: Rect2 = original.rect
	var rect: Rect2 = record.rect
	var houses := {}
	var house_error := _stage_level_houses(plan, original, record, houses, changes)
	if not house_error.is_empty(): return house_error
	var walls := {}
	for piece in _site.props.get_children():
		var data: Dictionary = piece.get_meta(Site.TERRACE, {})
		if data.is_empty() or piece == skip_stair: continue
		var points: PackedVector2Array = data.points.duplicate()
		if not Grade._near(area, points, _site.origin, 1.5): continue
		if data.kind == "retaining_wall" and record.points.is_empty() and Levels.wall_follows(points, old_rect, _site.terrain.vertex_spacing):
			for i in points.size(): points[i] = Levels.move_anchor(points[i], old_rect, rect)
		elif data.kind == "stairs":
			points = Levels.stair_connections(points, original, record)
		var landing := points[1] if points.size() == 3 else Vector2.INF
		var exit_length := 0.0
		if data.kind == "stairs" and not landing.is_finite():
			var first_inside := Levels.contains(record, points[0], 0.01)
			var last_inside := Levels.contains(record, points[-1], 0.01)
			if first_inside != last_inside: exit_length = 0.65
		var coastal_stair: bool = data.kind == "stairs" and Levels.quay_stair_ends(record, points)
		var rebuilt := _quay_stair({"points": points, "variant": data.variant}, record) if coastal_stair else \
			_site.make_terrace_piece(data.kind, points[0], points[-1], data.variant, landing, exit_length)
		if rebuilt.has("error"): return "%s — %s" % [piece.name, rebuilt.error]
		var fresh: Node3D = rebuilt.node
		fresh.name = piece.name
		if piece.has_meta(Site.WALL_ID):
			var id: String = piece.get_meta(Site.WALL_ID)
			fresh.set_meta(Site.WALL_ID, id)
			walls[id] = fresh
		changes.append({"parent": _site.props, "added": fresh, "removed": piece})
	for i in plan.regions.size():
		var road: Dictionary = plan.regions[i]
		if road.kind != "road" or road.has("support_placement_id") or not road.get("enabled", true): continue
		var binding: Dictionary = road.get("wall_join", {})
		var wall: Node3D = walls.get(binding.get("host", ""))
		var profile := Site.Math.road_attachment_profile(road, plan.regions)
		var outline := Site.Math.road_end_outline(road, Site.Math.road_curve(road), profile)
		if wall == null and not Grade._near(area, outline, _site.origin, 0.0): continue
		if _canal_bank_street(road.id): return "Площадка затрагивает береговую улицу канала."
		var join: Dictionary = road.get("road_end_join", road.get("road_join", {}))
		var host_index: int = plan.index_of(join.get("host", ""))
		if changed.has(join.get("host", "")) or changed.has(join.get("opposite", "")) or changed.has(road.get("road_finish_join", {}).get("host", "")):
			changed[road.id] = road
			continue
		var host: Dictionary = plan.regions[host_index] if host_index >= 0 else {}
		var built := {}
		if wall != null:
			built = Grade.road_along_wall(_site, wall, road.id, _site.road_style(road), binding)
		else:
			var points: PackedVector2Array = Levels.move_quay_ends(road.points_m, original, record)
			var structure := _quay_road_structure(points, road.get("road_structure", {}), not road.has("road_lift_m"), record)
			if structure.has("error"): return structure.error
			built = _site.make_road(road.id, points, _site.road_style(road), join,
				Site.Math.road_radii(road), host, road.get("closed_loop", false),
				road.get("road_finish_join", {}), road.get("road_lift_m", PackedFloat32Array()),
				structure, _road_link_host(plan, road.get("road_finish_join", {})), true, float(road.parameters.width_m),
				Site.Math.road_widths_for_points(road, points))
		if built.has("error"): return "%s — %s" % [road.name, built.error]
		for key in ["wall_join", "curb_style", "bank_guide", "ring_curb_offset_m"]:
			if road.has(key): built.region[key] = road[key]
		changes.append({"parent": _site.props, "added": built.node, "removed": _site.find_piece(Site.ROAD, road.id)})
		plan.regions[i] = built.region
		changed[road.id] = built.region
	var error := _update_road_dependents(plan, previous, changed, changes, {}, houses)
	if not error.is_empty(): return error
	for lot: Dictionary in plan.regions:
		if lot.kind != "construction": continue
		var house: Node3D = houses.get(lot.id, _site.find_piece(Site.HOUSE, lot.id))
		if house == null or not Grade._near(area, Site.Math.plan_controls(lot), _site.origin, 1.0): continue
		var road := _site.road_for_lot(plan.regions, lot)
		if (road.is_empty() and not lot.get("free_placement", false)) or changed.has(road.get("id", "")): continue
		var fence := _site.find_piece(Site.LOT_FENCE, lot.id)
		if fence != null and houses.has(lot.id):
			var rebuilt := _site.make_lot_fence(lot, road, int(fence.get_meta(Site.LOT_FENCE_STYLE, 0)),
				int(fence.get_meta(Site.LOT_GATE_STYLE, 0)), fence.get_meta(Site.LOT_FENCE_ASSET, ""))
			if rebuilt.has("error"): return rebuilt.error
			changes.append({"parent": _site.props, "added": rebuilt.node, "removed": fence})
		var approach := _site.build_approach(house, road, lot)
		if approach == null: return "%s — к двери не помещается подход." % house.name
		if houses.has(lot.id):
			house.add_child(approach)
			var balcony_error := _site.rebuild_house_balconies(lot, house, _site.find_piece(Site.HOUSE, lot.id))
			if not balcony_error.is_empty(): return balcony_error
		else:
			changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
			_site.stage_apron_connection(house, lot, approach, changes)
	plan.upgrade_local_layers()
	var errors: Array[String] = plan.validation_errors(_site.extent)
	return errors[0] if not errors.is_empty() else ""


func _stage_level_houses(plan: Resource, original: Dictionary, record: Dictionary, houses: Dictionary,
		changes: Array[Dictionary]) -> String:
	var old_footprint := Levels.outline(original.rect, original.get("points", PackedVector2Array()))
	var footprint := Levels.outline(record.rect, record.points)
	for lot: Dictionary in plan.regions:
		if lot.kind != "construction": continue
		var house := _site.find_piece(Site.HOUSE, lot.id)
		if house == null: continue
		var boundary := Site.Math.plan_controls(lot)
		var inside := Geometry2D.clip_polygons(boundary, footprint).is_empty() if not record.points.is_empty() else \
			Array(boundary).all(func(point: Vector2): return Levels.contains(record, point, 0.01))
		if not inside:
			if not Geometry2D.intersect_polygons(boundary, footprint).is_empty() or not Geometry2D.intersect_polygons(boundary, old_footprint).is_empty():
				return "Граница площадки проходит под домом «%s». Оставьте весь участок внутри." % house.name
			continue
		var door := _site.entrance_frame(house)
		if door == Transform3D.IDENTITY: continue
		var at := _site.props.to_global(door.origin)
		var point := _site.coords(at)
		var previous := _site.construction_deck(point, false)
		var before := _site.map.surface_floor_sample(at)
		if not previous.is_empty():
			before = {"solid": true, "position": _site.props.to_global(_site.deck_position(point, previous))}
		var ground := _site.construction_floor(point)
		if not ground.is_finite(): return "Площадка под домом «%s» должна оставаться выше воды." % house.name
		if not before.get("solid", false): continue
		var delta: float = _site.props.to_global(ground).y - before.position.y
		if absf(delta) < 0.001: continue
		var fresh := house.duplicate() as Node3D
		fresh.name = house.name
		fresh.position.y += delta
		var apron := fresh.get_node_or_null(NodePath(Site.Apron.NAME))
		if apron != null and apron.has_meta(Site.Apron.PROFILE):
			var profile: Dictionary = apron.get_meta(Site.Apron.PROFILE)
			apron.set_meta(Site.Apron.PROFILE, profile.merged({"floor_y": float(profile.floor_y) + delta}, true))
		var approach := fresh.get_node_or_null("Подход")
		if approach != null: approach.free()
		houses[lot.id] = fresh
		changes.append({"parent": _site.props, "added": fresh, "removed": house})
	return ""


func _refresh_terrace_preview() -> void:
	_terrace_preview.clear()
	if not _path_points.is_empty() and _pointer.is_finite():
		var variant := int(_choices.get(_tool, 0))
		if _tool == "stairs" and variant >= 2 and _path_points.size() < 2: return
		var landing := _path_points[1] if _path_points.size() == 2 else Vector2.INF
		var finish := _terrace_end(_pointer, landing)
		if _tool == "stairs": finish = Levels.quay_gate(_site, finish).get("point", finish)
		_terrace_preview = _terrace_profile(_path_points[0], finish, variant, landing)
		_message(_terrace_preview.get("error", _stair_angle(_terrace_preview) + "Щёлкните для постройки · Esc отменяет."))


func _terrace_profile(first: Vector2, last: Vector2, variant: int, landing: Vector2, exit_length := 0.0) -> Dictionary:
	if _tool == "stairs":
		var gate := Levels.quay_gate(_site, first, 0.05)
		if gate.is_empty(): gate = Levels.quay_gate(_site, last, 0.05)
		if not gate.is_empty():
			var points := PackedVector2Array([first, landing, last] if landing.is_finite() else [first, last])
			return Levels.quay_stair_profile(_site, {"points": points, "variant": variant}, gate.level)
	return _site.terrace_profile(_tool, first, last, variant, landing, exit_length)


func _terrace_click(point: Vector2) -> void:
	if _tool == "stairs" and (_path_points.size() != 1 or int(_choices.get(_tool, 0)) < 2):
		point = Levels.quay_gate(_site, point).get("point", point)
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
		var handles := PackedVector3Array()
		for point: Vector2 in data.points: handles.append(_road_handle_position(point, null))
		var index := _point_handle_at(camera, handles, event.position)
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
		var point := saved + (at + _stair_offset - saved).snapped(Vector2.ONE * 0.25) if _snap_map_grid else at + _stair_offset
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
		var current := _terrace_profile(data.points[0], data.points[-1], data.variant, landing, data.get("exit_length", 0.0))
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


func _quay_stair(stair: Dictionary, record: Dictionary) -> Dictionary:
	var points: PackedVector2Array = stair.points
	var landing := points[1] if points.size() == 3 else Vector2.INF
	if not landing.is_finite() or not record.quay.get("grade_ground", false):
		return Levels.make_quay_stair(_site, stair, record)
	return _site.make_terrace_piece("stairs", points[0], points[-1], stair.variant, landing)


func _commit_quay_stair(points: PackedVector2Array, variant: int, replaced: Node3D) -> bool:
	var gate := Levels.quay_gate(_site, points[0], 0.05)
	if gate.is_empty(): gate = Levels.quay_gate(_site, points[-1], 0.05)
	if gate.is_empty(): return false
	var record: Dictionary = gate.level
	var coast: Node3D
	for node in _site.props.get_children():
		if node.get_meta(Levels.TAG, {}).get("id") == record.id:
			coast = node
			break
	var stair := {"points": points, "variant": variant, "old": replaced}
	var quay: Dictionary = record.quay.duplicate()
	if not quay.has("grade_ground"): quay.grade_ground = not record.patch.cells.is_empty()
	var staged := _stage_level(record.id, record.rect, coast, record.points, record.walls, record.height, quay, stair)
	if staged.has("error"):
		_message(staged.error)
		return true
	_commit_facade("Устроить спуск с набережной", staged.changes, [
		{"node": _site.map, "key": Site.Plan.META, "value": staged.plan},
	], [], false, staged.patch)
	_reset_pointer()
	_terrace_selected = staged.stair
	_refresh_cards()
	_plugin.update_overlays()
	_message("Спуск и проход на набережной готовы.")
	return true


func _commit_terrace(first: Vector2, last: Vector2, replaced: Node3D, landing := Vector2.INF) -> void:
	if _tool == "stairs":
		var points := PackedVector2Array([first, landing, last] if landing.is_finite() else [first, last])
		if _commit_quay_stair(points, int(_choices.get(_tool, 0)), replaced): return
	var data: Dictionary = replaced.get_meta(Site.TERRACE, {}) if replaced != null else {}
	var result := _site.make_terrace_piece(_tool, first, last, int(_choices.get(_tool, 0)), landing, data.get("exit_length", 0.0))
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


func _preview_road_along_wall(wall: Node3D) -> void:
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var data: Dictionary = wall.get_meta(Site.TERRACE)
	var points: PackedVector2Array = data.points
	_set_tool("wall_road")
	_pointer = points[0].lerp(points[-1], 0.5)
	_plugin.update_overlays()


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
	if index >= 0:
		if plan.regions[index].has("curb_style"): result.region.curb_style = plan.regions[index].curb_style
		plan.regions[index] = result.region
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


func _numeric_card(title: String, value: float, low: float, high: float, step: float, suffix: String,
		container: Container = null) -> SpinBox:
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
	(_cards if container == null else container).add_child(group)
	return field


func _balcony_cards(wall: Node3D) -> void:
	var house := wall.get_parent() as Node3D
	var installed := Site.house_balcony(house, wall.name)
	var run := Site.balcony_wall_run(wall)
	var span := run.y - run.x
	var min_center := Site.BALCONY_MIN_WIDTH * 0.5 + Site.BALCONY_END_MARGIN
	var defaults := {"station": clampf((_facade_selection.local.x - run.x) / span, min_center / span, 1.0 - min_center / span),
		"width": Site.BALCONY_MIN_WIDTH, "depth": 1.0, "rail": 0, "columns": false}
	var saved: Dictionary = installed.get_meta(Site.BALCONY) if installed != null else defaults
	var center := _numeric_card("От начала стены", span * float(saved.station), min_center, span - min_center, 0.025, "м")
	center.tooltip_text = "Сдвигает балкон вдоль фасада после нажатия «Применить балкон»."
	var width := _numeric_card("Ширина балкона", saved.width, Site.BALCONY_MIN_WIDTH, span - Site.BALCONY_END_MARGIN * 2.0, 0.025, "м")
	var depth := _numeric_card("Вылет балкона", saved.depth, 1.0, 4.0, 0.125, "м")
	var rail_ids := Site.BALCONY_RAILS.keys()
	var rail := _choice_card("Ограждение", Site.BALCONY_RAILS.values(), maxi(0, rail_ids.find(int(saved.rail))))
	var supports := _choice_card("Опоры", ["Без колонн", "Две колонны"], int(saved.columns))
	var apply := _button("Применить балкон", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyBalcony"
	center.name = "BalconyCenter"
	width.name = "BalconyWidth"
	depth.name = "BalconyDepth"
	rail.name = "BalconyRail"
	supports.name = "BalconySupports"
	var draft := func() -> Dictionary:
		return {"station": center.value / span, "width": width.value,
			"depth": depth.value, "rail": rail_ids[rail.selected], "columns": supports.selected == 1}
	var preview := func(_value: float): _preview_balcony(wall, draft.call())
	for field in [center, width, depth]: field.value_changed.connect(preview)
	preview.call(0.0)
	apply.pressed.connect(func():
		for field in [center, width, depth]: field.apply()
		_apply_balcony(wall, installed, draft.call()))
	_cards.add_child(apply)
	if installed != null:
		_balcony_exit_cards(house, wall, installed)
		var remove := _button("Убрать балкон", "WorkshopCardButton", "Remove")
		remove.name = "RemoveBalcony"
		remove.disabled = installed.get_meta(Site.BALCONY).has("link")
		remove.tooltip_text = "Сначала отключи выход на балкон." if remove.disabled else ""
		remove.pressed.connect(func():
			_commit_facade("Убрать балкон", [{"parent": house, "added": null, "removed": installed}]))
		_cards.add_child(remove)


func _preview_balcony(wall: Node3D, settings: Dictionary) -> void:
	var edges := Site.house_balcony_edges(wall, settings)
	var a := _site.props.to_global(edges[0])
	var b := _site.props.to_global(edges[1])
	var outward := a.direction_to(b).cross(Vector3.UP) * float(settings.depth)
	_balcony_outline = PackedVector3Array([a, b, b + outward, a + outward])
	var plan := _site.read_plan()
	var index: int = plan.index_of(_selected)
	if index < 0: return
	var lot: Dictionary = plan.regions[index]
	var inverse := Site.Math.plot_frame(lot).affine_inverse()
	var bounds := Site.Math.plot_rect(lot).grow(0.001)
	var half := float(settings.width) * 0.5 + Site.BALCONY_END_MARGIN
	var run := Site.balcony_wall_run(wall)
	var span := run.y - run.x
	var center := span * float(settings.station)
	_balcony_fits = center >= half - 0.001 and center <= span - half + 0.001
	for point in _balcony_outline:
		_balcony_fits = _balcony_fits and bounds.has_point(inverse * _site.coords(point))
	_plugin.update_overlays()


func _apply_balcony(wall: Node3D, installed: Node3D, settings: Dictionary) -> void:
	var house := wall.get_parent() as Node3D
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return
	if installed != null:
		var saved: Dictionary = installed.get_meta(Site.BALCONY)
		wall = house.get_node(NodePath(saved.host)) as Node3D
		if saved.has("link"): settings.link = saved.link
		if Site.Plot.placed_opening_kind(wall) == Site.Plot.WALL_DOOR:
			var opening := Site.Plot.placed_opening_options(wall, 1.0)
			if _site.balcony_door_frame(house, wall, settings, opening) == Transform3D.IDENTITY:
				_message("Дверь должна выходить на настил. Сдвинь дверь или увеличь ширину балкона.")
				return
	var result := _site.make_house_balcony(plan.regions[index], wall, settings)
	if result.has("error"):
		_message(result.error)
		return
	var built: Node3D = result.node
	built.name = installed.name if installed != null else StringName("Балкон_" + str(wall.name))
	_commit_facade("Обновить балкон", [{"parent": house, "added": built, "removed": installed}])
	_message("Балкон обновлён · Ctrl + Z отменяет.")


func _balcony_exit_cards(house: Node3D, wall: Node3D, balcony: Node3D) -> void:
	var settings: Dictionary = balcony.get_meta(Site.BALCONY)
	var enabled := settings.has("link")
	var host := house.get_node(NodePath(settings.host)) as Node3D
	var door := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	var source_path := EmberMapTransition.scene_path(_site.map.map_id)
	var can_link := door != null and ResourceLoader.exists(EmberMapTransition.scene_path(door.target_map_id)) \
		and _scene.scene_file_path == source_path
	if enabled or can_link or Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_DOOR:
		var title := "Поставить дверь на балкон"
		if enabled: title = "Отключить выход"
		elif can_link: title = "Подготовить дверь на балкон"
		var open := _button(title, "WorkshopCardButton", "PackedScene")
		open.name = "ToggleBalconyExit"
		open.tooltip_text = "Дверь останется на фасаде. Переход перестанет работать в обе стороны." if enabled \
			else "Дверь ставится в выбранную секцию стены на уровне настила."
		if enabled or can_link:
			open.pressed.connect(_toggle_balcony_exit.bind(house, host if enabled else wall, balcony, can_link))
		else:
			open.pressed.connect(_prepare_balcony_door.bind(host, balcony))
		_cards.add_child(open)
	if enabled:
		var interior := _button("Открыть интерьер", "WorkshopCardButton", "PackedScene")
		interior.pressed.connect(_open_house_interior)
		_cards.add_child(interior)
		var status := Label.new()
		status.text = "Связь сохранена" if EmberMapTransition.has_authored_region(settings.link.inside, settings.link.id + "_inside") else "Сохрани фасад, затем выбери выход в интерьере"
		_cards.add_child(status)


func _prepare_balcony_door(host: Node3D, balcony: Node3D) -> void:
	var profile: Dictionary = balcony.get_meta(Site.BALCONY)
	var run := Site.balcony_wall_run(host)
	var at := host.to_global(Vector3(lerpf(run.x, run.y, profile.station), 1.1, 0.0))
	_set_tool("door")
	for wall in Facade.side_walls(host):
		var local := wall.to_local(at)
		if local.x < 0.0 or local.x > Site.Plot.wall_end(wall): continue
		var kind := Site.Plot.placed_opening_kind(wall)
		_select_facade({"wall": wall, "local": local, "side": 1.0, "opening": kind != Site.Plot.WALL_SOLID})
		return
	_message("Выберите точку над настилом балкона.")


func _toggle_balcony_exit(house: Node3D, wall: Node3D, balcony: Node3D, link_to_interior: bool) -> void:
	var settings: Dictionary = balcony.get_meta(Site.BALCONY).duplicate(true)
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	var action := "Отключить выход на балкон"
	if settings.has("link"):
		settings.erase("link")
		wall = house.get_node(NodePath(settings.host)) as Node3D
	else:
		var entry := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
		if link_to_interior and entry == null: return
		var opening := Site.Plot.placed_opening_options(wall, 1.0)
		if Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_DOOR:
			var run := Site.balcony_wall_run(wall)
			var center := lerpf(run.x, run.y, settings.station)
			var margin := Rooms.PORTAL_WIDTH * 0.5 + 0.25
			if Site.Plot.wall_end(wall) < margin * 2.0:
				_message("Для балконной двери выбери более широкую секцию фасада.")
				return
			center = clampf(center, margin, Site.Plot.wall_end(wall) - margin)
			opening = Rooms.balcony_opening({"station": 0.5}, 1.0)
			opening.center = center
			var error := _window_error(wall, opening)
			if not error.is_empty():
				_message(error)
				return
			if not _stage_opening(wall, opening, null, {}, Site.Plot.WALL_DOOR, changes, metadata): return
		var outside := _site.map.map_id
		if _site.balcony_door_frame(house, wall, settings, opening) == Transform3D.IDENTITY:
			_discard_openings(changes)
			_message("Сдвинь балкон к выбранной секции, чтобы дверь выходила на середину настила.")
			return
		metadata.append({"node": wall, "key": Site.SECONDARY_DOOR, "value": true})
		if link_to_interior:
			settings.opening_draft = opening
			settings.link = {"id": "balcony_%s_%s" % [house.get_meta(Site.HOUSE), balcony.name],
				"inside": entry.target_map_id, "outside": outside, "house": str(house.get_meta(Site.HOUSE))}
			action = "Подготовить дверь на балкон"
		else:
			action = "Поставить дверь на балкон"
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0:
		_discard_openings(changes)
		return
	var result := _site.make_house_balcony(plan.regions[index], wall, settings)
	if result.has("error"):
		_discard_openings(changes)
		_message(result.error)
		return
	result.node.name = balcony.name
	changes.append({"parent": house, "added": result.node, "removed": balcony})
	_commit_facade(action, changes, metadata)
	var status := "Дверь на балкон установлена."
	if settings.has("link"): status = "Сохрани фасад. В интерьере выбери «Выход на балкон»."
	elif changes.size() == 1: status = "Переход отключён."
	_message(status)


func _basement_hatch() -> Node3D:
	return _site.props.get_node_or_null(NodePath("ЛюкЦоколя_" + _selected)) as Node3D


func _basement_hatch_cards(house: Node3D) -> void:
	if house == null: return
	var entry := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	var hatch := _basement_hatch()
	var button := _button("Перенести люк" if hatch != null else "Поставить люк", "WorkshopCardButton", "Marker3D")
	button.name = "PlaceBasementHatch"
	button.disabled = entry == null
	button.tooltip_text = "Сначала создай интерьер дома." if entry == null else ""
	button.pressed.connect(func():
		_placing_hatch = true
		_message("Щёлкни по свободной земле на выбранном участке. Esc отменяет."))
	_cards.add_child(button)
	if hatch == null: return
	var open := _button("Открыть интерьер", "WorkshopCardButton", "PackedScene")
	open.pressed.connect(_open_house_interior)
	_cards.add_child(open)
	var remove := _button("Убрать люк", "WorkshopCardButton", "Remove")
	remove.name = "RemoveBasementHatch"
	remove.pressed.connect(func(): _commit_facade("Убрать люк цоколя", [{"parent": _site.props, "removed": hatch}]))
	_cards.add_child(remove)


func _place_basement_hatch(lot: Dictionary, point: Vector2) -> void:
	if lot.get("id", "") != _selected:
		_message("Поставь люк внутри выбранного участка.")
		return
	if _scene.scene_file_path != EmberMapTransition.scene_path(_site.map.map_id):
		_message("Сначала сохрани наружную сцену по её адресу в scenes.")
		return
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	var previous := _basement_hatch()
	var result := _site.make_basement_hatch(lot, house, point, previous)
	if result.has("error"):
		_message(result.error)
		return
	_placing_hatch = false
	_commit_facade("Поставить люк цоколя", [{"parent": _site.props, "added": result.node, "removed": previous}])
	_message("Люк установлен. Сохрани карту и свяжи дверь через «Выход на улицу» в цоколе.")


func _porch_cards(house: Node3D) -> void:
	var saved := Site.porch_options(house)
	var profile := _choice_card("Крыльцо", Site.PORCH_STYLES, int(saved.style))
	profile.name = "PorchProfile"
	var width := _numeric_card("Ширина козырька", saved.width, 2.5, 4.0, 0.125, "м")
	var depth := _numeric_card("Глубина козырька", saved.depth, 1.0, 2.5, 0.125, "м")
	var height := _numeric_card("Высота над порогом", saved.height, 2.625, 4.0, 0.125, "м")
	width.name = "PorchWidth"
	depth.name = "PorchDepth"
	height.name = "PorchHeight"
	var color := _choice_card("Цвет козырька", Site.PORTICO_COLOR_NAMES, int(saved.color))
	color.name = "PorchColor"
	var apply := _button("", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyPorch"
	apply.disabled = _site.entrance_wall(house) == null
	if apply.disabled: apply.tooltip_text = "Сначала поставьте входную дверь на первом этаже."
	var update := func(index: int):
		for field in [width, depth, height, color]: field.get_parent().visible = index > 0
		apply.text = "Обновить подход" if index == 0 and saved.style == 0 else "Применить крыльцо"
	update.call(profile.selected)
	profile.item_selected.connect(update)
	apply.pressed.connect(func():
		for field in [width, depth, height]: field.apply()
		_apply_porch(house, {"style": profile.selected, "width": width.value, "depth": depth.value,
			"height": height.value, "color": color.selected}))
	_cards.add_child(apply)


func _apply_porch(house: Node3D, porch: Dictionary) -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return
	var lot: Dictionary = plan.regions[index]
	var road := _site.road_for_lot(plan.regions, lot)
	if road.is_empty():
		_message("Привяжи участок к улице, чтобы построить подход.")
		return
	var approach := _site.build_approach(house, road, lot, Transform3D.IDENTITY, porch)
	if approach == null:
		_message("Крыльцо не помещается. Проверь сухое место перед дверью, границы участка и ограду.")
		return
	var previous: Dictionary = house.get_meta(Site.STYLES)
	var styles := previous.merged({"porch": porch}, true)
	var metadata := [{"node": house, "key": Site.STYLES, "value": styles}] if styles != previous else []
	var changes: Array[Dictionary] = [{"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")}]
	_site.stage_apron_connection(house, lot, approach, changes)
	_commit_facade("Изменить крыльцо", changes, metadata)
	_message("Крыльцо и подход обновлены · Ctrl + Z отменяет.")


func _house_variant_cards() -> void:
	if not DirAccess.dir_exists_absolute(_house_variant_dir): return
	for file in DirAccess.get_files_at(_house_variant_dir):
		if file.get_extension() != "tres": continue
		var recipe := ResourceLoader.load(_house_variant_dir.path_join(file), "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if recipe == null or not recipe.has_meta(&"house_styles"): continue
		var item := {"file": file, "title": recipe.resource_name}
		var choose := func():
			_house_variant = item
			_refresh_cards()
			_message("Выберите свободный участок для варианта «%s»." % item.title)
		var card := _gallery_card(item.title, "PackedScene", _house_variant.get("file", "") == file, choose)
		card.name = "HouseVariant"
		var packed := recipe.get_meta(&"house_scene", null) as PackedScene if recipe.has_meta(&"house_scene") else null
		var key := "house:" + file
		if packed != null and _register_card_preview(card, key):
			_card_renderer.queue_packed_preview(key, packed)


func _ask_house_variant_name(house: Node3D) -> void:
	_ask_variant_name("Сохранить вариант дома", str(house.name), "Сохраняются корпус, комнаты и детали дома.",
		func(title: String):
			if is_instance_valid(house): _save_house_variant(house, title))


func _ask_variant_name(caption: String, initial: String, summary: String, save: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "SaveConstructionVariant"
	dialog.title = caption
	dialog.ok_button_text = "Сохранить"
	var body := VBoxContainer.new()
	var description := Label.new()
	description.text = summary
	body.add_child(description)
	var field := LineEdit.new()
	field.name = "VariantTitle"
	field.text = initial
	field.placeholder_text = "Название варианта"
	body.add_child(field)
	dialog.add_child(body)
	_plugin.add_child(dialog)
	dialog.confirmed.connect(func():
		save.call(field.text)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	field.text_submitted.connect(func(_title: String): dialog.get_ok_button().pressed.emit())
	dialog.popup_centered(Vector2i(360, 125))
	field.grab_focus()
	field.select_all()


func _save_house_variant(house: Node3D, title: String) -> String:
	title = title.strip_edges().left(80)
	if title.is_empty():
		_message("Введите название варианта дома.")
		return ""
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return ""
	var built := _site.pack_house_variant(house, plan.regions[index])
	if built.has("error"):
		_message(built.error)
		return ""
	var recipe: Resource = built.recipe
	recipe.resource_name = title
	var path := _write_construction_variant(recipe, "house")
	if not path.is_empty():
		_message("Вариант «%s» появится в карточках «Дома» на свободном участке." % title)
	return path


func _write_construction_variant(recipe: Resource, kind: String) -> String:
	var dir_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_house_variant_dir))
	if dir_error != OK:
		_message("Папка библиотеки шаблонов недоступна.")
		return ""
	var path := _house_variant_dir.path_join("%s_%s.tres" % [kind, ResourceUID.create_id()])
	if ResourceSaver.save(recipe, path) != OK:
		_message("Не удалось сохранить шаблон.")
		return ""
	EditorInterface.get_resource_filesystem().scan()
	return path


func _house_edit_cards(house: Node3D) -> void:
	var embedded := house.has_meta(Rooms.SHELL_META)
	_house_apron_card(house, not embedded)
	var move := _button("Отменить перенос" if _house_moving else "Перенести дом", "WorkshopCardButton", "ToolMove")
	move.name = "MoveHouse"
	move.pressed.connect(func(): _set_house_moving(not _house_moving))
	_cards.add_child(move)
	if _house_moving: return
	if house.has_meta(Site.STYLES):
		var variant := _button("Сохранить как вариант", "WorkshopCardButton", "Save")
		variant.pressed.connect(_ask_house_variant_name.bind(house))
		_cards.add_child(variant)
	if embedded:
		if house.has_node("PlotRoof"):
			_house_contour_card(house)
		var inside := _button("Редактировать внутри", "WorkshopCardButton", "PackedScene")
		inside.pressed.connect(_open_house_interior)
		_cards.add_child(inside)
		return
	var styles: Dictionary = house.get_meta(Site.STYLES)
	var roof := house.get_node_or_null("PlotRoof")
	if roof != null:
		var roof_data: Dictionary = roof.get_meta(Site.Plot.ROOF_META, {})
		var size: Vector2 = roof_data.get("size", Vector2.ZERO)
		if not styles.has(Site.CONTOUR) and size.x > 0.0 and size.y > 0.0:
			var width := _numeric_card("Ширина дома", size.x, 3.0, Site.HOUSE_MAX_SIZE, 0.25, "м")
			var depth := _numeric_card("Глубина дома", size.y, 3.0, Site.HOUSE_MAX_SIZE, 0.25, "м")
			width.name = "HouseWidth"
			depth.name = "HouseDepth"
			var angle := _numeric_card("Поворот дома", styles.get("rotation_deg", 0.0), -180.0, 180.0, 1.0, "°")
			angle.name = "HouseAngle"
			angle.tooltip_text = "Угол относительно участка. Контур в 3D учитывает свесы крыши."
			var wing_index := int(styles.get("wing_side", 0))
			if wing_index > 0 and styles.get("wing_on_side", false): wing_index += 2
			var side := _choice_card("Пристройка", ["Нет", "Сзади справа", "Сзади слева", "Справа", "Слева"], wing_index)
			side.name = "HouseWingSide"
			var wing_width := _numeric_card("Ширина пристройки", styles.get("wing_width_m", 2.0), 1.5, 3.0, 0.25, "м")
			wing_width.name = "HouseWingWidth"
			var wing_depth := _numeric_card("Вылет пристройки", styles.get("wing_length_m", 2.0), 1.0, 3.0, 0.25, "м")
			wing_depth.name = "HouseWingDepth"
			wing_width.get_parent().visible = wing_index > 0
			wing_depth.get_parent().visible = wing_index > 0
			var draft := func() -> Dictionary:
				return {"width_m": width.value, "depth_m": depth.value, "rotation_deg": angle.value,
					"wing_side": 1 + (side.selected - 1) % 2 if side.selected > 0 else 0,
					"wing_on_side": side.selected >= 3, "wing_width_m": wing_width.value, "wing_length_m": wing_depth.value}
			var preview := func(_value: float):
				var plan := _site.read_plan()
				var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
				if index < 0: return
				var settings := _site.house_settings(styles.merged(draft.call(), true))
				_house_outline = _site.house_placement(plan.regions[index], settings, angle.value, styles.get("offset_m", Vector2.ZERO))
				_plugin.update_overlays()
			for field in [width, depth, angle, wing_width, wing_depth]:
				field.value_changed.connect(preview)
			side.item_selected.connect(func(index: int):
				wing_width.get_parent().visible = index > 0
				wing_depth.get_parent().visible = index > 0
				preview.call(0.0))
			var resize := _button("Применить форму дома", "WorkshopCardButton")
			resize.name = "ApplyHouseSize"
			resize.pressed.connect(func():
				for field in [width, depth, angle, wing_width, wing_depth]:
					field.apply()
				_rebuild_house(house, draft.call()))
			_cards.add_child(resize)
	_house_contour_card(house)
	if styles.has(Site.CONTOUR):
		var shape := Site.contour_geometry(styles[Site.CONTOUR])
		var rectangle := Site.rectangular_contour_bounds(shape.get("outline", PackedVector2Array()))
		_contour_house_dimensions_cards(house, styles, rectangle)
		if int(styles.get("wing_side", 0)) > 0 or rectangle.has_area():
			_contour_wing_cards(house, styles)
	if not styles.has(Site.CONTOUR):
		var floors := _numeric_card("Этажи фасада", _house_floors(styles), 1, 2, 1, "")
		var apply := _button("Применить этажность", "WorkshopCardButton")
		apply.pressed.connect(func(): _set_house_floors(int(floors.value)))
		_cards.add_child(apply)
	_facade_trim_cards(house, styles)
	var heights: Array[SpinBox] = []
	for level in _house_floors(styles):
		var field := _numeric_card("Высота %d-го этажа" % (level + 1), Site.Plot.storey_height(styles, level), 2.5, 4.5, 0.125, "м")
		field.name = "StoreyHeight%d" % (level + 1)
		heights.append(field)
	var apply_heights := _button("Применить высоты этажей", "WorkshopCardButton")
	apply_heights.name = "ApplyStoreyHeights"
	apply_heights.tooltip_text = "Высоты наружного корпуса. Планировка интерьера хранится в отдельной сцене."
	apply_heights.pressed.connect(func():
		var values := PackedFloat32Array()
		for field in heights:
			field.apply()
			values.append(field.value)
		_rebuild_house(house, {"floor_heights_m": values}, "Изменить высоты этажей"))
	_cards.add_child(apply_heights)
	var door := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	if door == null:
		var shared := _button("Комнаты в этом доме", "WorkshopCardButton", "PackedScene")
		shared.name = "ShareHouseInterior"
		shared.pressed.connect(_create_shared_interior.bind(house))
		_cards.add_child(shared)
	var interior := _button("Открыть интерьер" if door != null else "Создать отдельный интерьер", "WorkshopCardButton", "PackedScene")
	interior.tooltip_text = "Интерьер хранится в отдельной сцене. Сохраните наружную карту после привязки двери."
	interior.pressed.connect(_open_house_interior)
	_cards.add_child(interior)


func _contour_house_dimensions_cards(house: Node3D, styles: Dictionary, rectangle: Rect2) -> void:
	var frame: Transform2D = styles[Site.CONTOUR].frame
	var width := _numeric_card("Ширина дома", rectangle.size.x, 3.0, Site.HOUSE_MAX_SIZE, 0.25, "м") if rectangle.has_area() else null
	var depth := _numeric_card("Глубина дома", rectangle.size.y, 3.0, Site.HOUSE_MAX_SIZE, 0.25, "м") if rectangle.has_area() else null
	var angle := _numeric_card("Поворот дома", rad_to_deg(frame.get_rotation()), -180.0, 180.0, 1.0, "°")
	angle.name = "HouseAngle"
	var apply := _button("Применить размеры и поворот" if width != null else "Применить поворот", "WorkshopCardButton")
	apply.name = "ApplyHouseSize"
	apply.pressed.connect(func():
		var dimensions := Vector2.INF
		if width != null and depth != null:
			width.apply()
			depth.apply()
			dimensions = Vector2(width.value, depth.value)
		angle.apply()
		_rebuild_house(house, Site.contour_house_dimensions(styles, dimensions, deg_to_rad(angle.value))))
	_cards.add_child(apply)


func _contour_wing_cards(house: Node3D, styles: Dictionary) -> void:
	var index := int(styles.get("wing_side", 0))
	if index > 0 and styles.get("wing_on_side", false): index += 2
	var side := _choice_card("Пристройка", ["Нет", "Сзади справа", "Сзади слева", "Справа", "Слева"], index)
	side.name = "HouseWingSide"
	var width := _numeric_card("Ширина пристройки", styles.get("wing_width_m", 2.0), 1.5, 3.0, 0.25, "м")
	width.name = "HouseWingWidth"
	var length := _numeric_card("Вылет пристройки", styles.get("wing_length_m", 2.0), 1.0, 3.0, 0.25, "м")
	length.name = "HouseWingDepth"
	var apply := _button("Применить пристройку", "WorkshopCardButton")
	apply.name = "ApplyContourWing"
	apply.pressed.connect(func():
		width.apply()
		length.apply()
		_rebuild_house(house, {"wing_side": 1 + (side.selected - 1) % 2 if side.selected > 0 else 0,
			"wing_on_side": side.selected >= 3, "wing_width_m": width.value, "wing_length_m": length.value},
			"Изменить пристройку дома"))
	_cards.add_child(apply)


func _draw_room_shell_wall(overlay: Control, camera: Camera3D, layout: Dictionary) -> void:
	var guide := layout.merged({"level": float(layout.level) + 1.15}, true)
	var motion: Dictionary = _contour_wall_drag.get("move", {})
	var points: PackedVector2Array = motion.get("points", layout.points)
	var selected: int = _contour_wall_drag.get("edge", _contour_edge.get("index", -1))
	for i in points.size():
		var a := _contour_world(guide, points[i])
		var b := _contour_world(guide, points[(i + 1) % points.size()])
		var color := Color("f18b78") if motion.has("error") else SELECTED if i == selected else OUTLINE
		_draw_grid_segment(overlay, camera, a, b, color, 3.2 if i == selected else 1.8)
		_draw_wall_handle(overlay, camera, (a + b) * 0.5, color)


func _house_contour_card(house: Node3D) -> void:
	var edit := _button("Править контур", "WorkshopCardButton", "GridMap")
	edit.name = "EditHouseContour"
	edit.pressed.connect(_open_house_contour.bind(house))
	_cards.add_child(edit)


func _open_house_contour(house: Node3D) -> void:
	if not house.get_meta(Site.STYLES, {}).has(Site.CONTOUR):
		var edited := house.duplicate() as Node3D
		var error := _site.use_house_contour(edited)
		if not error.is_empty():
			edited.free()
			_message(error)
			return
		_commit_facade("Открыть общий контур дома", [{"parent": house.get_parent(), "added": edited, "removed": house}])
	_set_tool("contour")


func _house_apron_card(house: Node3D, can_toggle := true) -> void:
	var apron := house.get_node_or_null(NodePath(Site.Apron.NAME)) as Node3D
	var has_apron := apron != null
	if can_toggle:
		var card := _button("Убрать отмостку" if has_apron else "Добавить каменную отмостку", "WorkshopCardButton", "GridMap")
		card.name = "HouseApron"
		card.pressed.connect(func():
			if _rebuild_house(house, {"stone_apron": not has_apron}, "Изменить каменную отмостку"):
				var current := _site.find_piece(Site.HOUSE, _selected)
				if not has_apron and current != null and not current.has_node(NodePath(Site.Apron.NAME)):
					_message("Отмостка не помещается. Нужна сухая площадка и запас вдоль стен."))
		_cards.add_child(card)
	if not has_apron or not apron.has_meta(Site.Apron.PROFILE): return
	var title := Label.new()
	title.text = "Мощение отмостки"
	_cards.add_child(title)
	var styles: Dictionary = house.get_meta(Site.STYLES, {})
	var finish := Site.Apron.Paving.DEFAULT.merged(styles.get(Site.Apron.FINISH, {}), true)
	var fields := _paving_finish_cards(finish, false, "HouseApronPaving")
	var apply := _button("Применить мощение отмостки", "WorkshopCardButton")
	apply.name = "ApplyHouseApronPaving"
	apply.pressed.connect(func():
		for field in fields: field.apply()
		_apply_house_apron_paving(house, apron, finish))
	_cards.add_child(apply)


func _apply_house_apron_paving(house: Node3D, old: Node3D, finish: Dictionary) -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return
	var profile: Dictionary = old.get_meta(Site.Apron.PROFILE)
	var apron := _site.make_house_apron(house, plan.regions[index], profile.points, profile.floor_y,
		Transform3D.IDENTITY, null, finish)
	if apron == null:
		_message("Отмостка не помещается на участке.")
		return
	var styles: Dictionary = house.get_meta(Site.STYLES, {}).duplicate(true)
	styles[Site.Apron.FINISH] = finish.duplicate()
	_commit_facade("Изменить мощение отмостки", [{"parent": house, "added": apron, "removed": old}],
		[{"node": house, "key": Site.STYLES, "value": styles}])
	_message("Мощение отмостки обновлено · Ctrl + Z отменяет.")


func _facade_trim_cards(house: Node3D, styles: Dictionary) -> void:
	for group in [["Цоколь", "plinth_style"], ["Угловые стойки", "corner_post_style"], ["Межэтажный пояс", "belt_style"]]:
		var key: String = group[1]
		if key == "belt_style" and _house_floors(styles) < 2: continue
		var titles: Array = Site.FACADE_TRIM_STYLES[key].map(func(variant: Array): return variant[0])
		var field := _choice_card(group[0], titles, int(styles.get(key, 0)))
		field.name = key
		field.item_selected.connect(func(index: int):
			if not _rebuild_house(house, {key: index}, "Отделка фасада: " + group[0]): _refresh_cards())


func _set_house_moving(enabled: bool) -> void:
	_house_moving = enabled
	_house_move_point = Vector2.INF
	_refresh_cards()
	_plugin.update_overlays()
	var house := _site.find_piece(Site.HOUSE, _selected) if enabled else null
	var step := _site.terrain.vertex_spacing if house != null and Site.house_has_basement(house) else BUILD_GRID_FINE
	_message("Укажи новый центр дома на участке · шаг %g см · Esc отменяет." % (step * 100.0) if enabled else INSTRUCTIONS.house)


func _house_move_input(camera: Camera3D, event: InputEvent) -> int:
	const PASS := EditorPlugin.AFTER_GUI_INPUT_PASS
	const STOP := EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_set_house_moving(false)
			return STOP
		if event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
			_set_house_moving(false)
			return PASS
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE): return PASS
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not click and not event is InputEventMouseMotion: return PASS
	_camera = camera
	var ray := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	var plan := _site.read_plan()
	var index: int = plan.index_of(_selected)
	var house := _site.find_piece(Site.HOUSE, _selected)
	if index < 0 or house == null:
		_set_house_moving(false)
		if index < 0: _message("Для переноса привяжи дом к участку.")
		return STOP
	var surface := ObjectBrush.terrain_intersection(_site.terrain, ray, direction, camera.far)
	surface = Levels.pick_quay_surface(_site, ray, direction, surface, camera.far)
	surface = _site.basement_move_surface(house, ray, direction, surface)
	if not surface.is_finite():
		_house_outline.clear()
		_house_move_point = Vector2.INF
		_plugin.update_overlays()
		if click: _message("Укажи новое место на поверхности Terrain3D.")
		return STOP if click else PASS
	var point := _site.coords(surface)
	if not click and point.is_equal_approx(_house_move_point): return PASS
	_house_move_point = point
	_house_outline = _site.house_move_preview(plan.regions[index], house, point)
	_plugin.update_overlays()
	if not click: return PASS
	if not _house_outline.fits:
		_message(_house_outline.get("error", "Дом со свесами должен помещаться внутри участка."))
	elif _house_outline.changed:
		if _apply_house_move(house, plan, plan.regions[index]):
			_set_house_moving(false)
			_message("Дом перенесён · Ctrl + Z отменяет.")
		else:
			_house_outline.fits = false
			_plugin.update_overlays()
	return STOP


func _apply_house_move(house: Node3D, plan: Resource, lot: Dictionary) -> bool:
	if not house.has_meta(Rooms.SHELL_META):
		return _rebuild_house(house, _house_outline.draft, "Перенести дом")
	var output := _site.move_shared_house(lot, _site.road_for_lot(plan.regions, lot), house, _house_outline)
	if output.has("error"):
		_message(output.error)
		return false
	var patch: Dictionary = output.get("basement_patch", {})
	var action := "Перенести дом с комнатами" if patch.is_empty() else "Перенести дом с подвалом"
	var changes: Array[Dictionary] = [{"parent": house.get_parent(), "added": output.node, "removed": house}]
	_commit_facade(action, changes, [], [], false, patch)
	return true


func _rebuild_house(house: Node3D, draft: Dictionary, action := "Изменить форму дома") -> bool:
	var saved: Dictionary = house.get_meta(Site.STYLES)
	var styles := saved.merged(draft, true)
	var old_wing := house.get_node_or_null("WingRoof")
	if saved == styles and not draft.has("stone_apron") and (old_wing == null or old_wing.has_meta(Site.WING_ROOF_JOIN)): return false
	var settings := _site.house_settings(styles)
	if not styles.has(Site.CONTOUR) and int(settings.wing_side) > 0 \
			and not is_equal_approx(float(settings.wing_width_m), float(styles.get("wing_width_m", 2.0))):
		_message("Уменьшите ширину пристройки: у стены должен остаться 1 м свободного места.")
		return false
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return false
	var lot: Dictionary = plan.regions[index]
	var output := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles, house)
	if output.has("error"):
		_message(output.error)
		return false
	_commit_facade(action, [{"parent": house.get_parent(), "added": output.node, "removed": house}])
	_message("Дом обновлён · Ctrl + Z отменяет.")
	return true


func _create_shared_interior(house: Node3D) -> void:
	var source := _inherited_house_source(house)
	if not source.is_empty():
		_message("Открой исходную сцену дома для подключения комнат: " + source)
		return
	var result := _site.with_shared_interior(house)
	if result.has("error"):
		_message(result.error)
		return
	_commit_facade("Добавить комнаты в дом", [{"parent": house.get_parent(), "removed": house, "added": result.node}])
	_set_mode(2)


func _inherited_house_source(house: Node3D) -> String:
	var path := str(_scene.get_path_to(house))
	if not ResourceLoader.exists(_scene.scene_file_path, "PackedScene"): return ""
	var scene := load(_scene.scene_file_path) as PackedScene
	while scene != null:
		var state := scene.get_state()
		scene = state.get_node_instance(0)
		if scene == null: break
		var base := scene.get_state()
		for index in base.get_node_count():
			if str(base.get_node_path(index)).trim_prefix("./") == path: return scene.resource_path
	return ""


func _open_house_interior() -> void:
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	if house.has_meta(Rooms.SHELL_META):
		_set_mode(2)
		return
	var door := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	if door != null:
		var path := EmberMapTransition.scene_path(door.target_map_id)
		if ResourceLoader.exists(path): EditorInterface.open_scene_from_path.call_deferred(path)
		else: _message("Сцена интерьера по адресу %s недоступна." % path)
		return
	var source := _site.map.map_id
	if source.is_empty() or _scene.scene_file_path != EmberMapTransition.scene_path(source):
		_message("Сначала сохраните наружную карту по её адресу в scenes, чтобы дверь могла вернуть Миру.")
		return
	var threshold := _site.entrance_frame(house)
	if threshold == Transform3D.IDENTITY:
		_message("У дома отсутствует входной проём.")
		return
	if not source.is_valid_filename() or not _selected.is_valid_filename():
		_message("В идентификаторе карты или участка есть символы, недопустимые в имени файла.")
		return
	var landing := "house_%s_return" % _selected
	var map_id := "%s_%s_interior" % [source, _selected]
	var built := Rooms.create_interior(map_id, source, _selected, landing)
	if built.has("error"):
		_message(built.error)
		return
	var local := house.transform.affine_inverse() * threshold
	var changes: Array[Dictionary] = [
		{"parent": house, "added": Rooms.house_door(local, map_id)},
		{"parent": house, "added": Rooms.house_landing(local, source, landing)},
	]
	_commit_facade("Связать дом с интерьером", changes)
	_message("Интерьер создан. Сохраните наружную карту и нажмите «Открыть интерьер».")


func _house_floors(styles: Dictionary) -> int:
	if styles.has(Site.CONTOUR): return 2 if styles[Site.CONTOUR].has(Site.UPPER_CONTOUR) else 1
	return int(styles.get("floors", clampi(int(styles.get("house", 0)), 0, Site.WIDTHS.size() - 1) + 1))


func _set_house_floors(floors: int) -> void:
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	var styles: Dictionary = house.get_meta(Site.STYLES).duplicate()
	var old_floors := _house_floors(styles)
	if old_floors == floors: return
	if floors < old_floors:
		for piece in house.get_children():
			if piece.has_meta(Site.BALCONY) and int(piece.get_meta(Site.Plot.LEVEL_META, 0)) >= floors:
				_message("Сначала убери балкон с удаляемого этажа.")
				return
	var roof := house.get_node_or_null("PlotRoof") as Node3D
	if roof == null:
		_message("У этого дома нет редактируемой крыши.")
		return
	styles.floors = floors
	var next_roof := roof.duplicate() as Node3D
	next_roof.position.y += Site.Plot.storey_elevation(styles, floors) - Site.Plot.storey_elevation(styles, old_floors)
	next_roof.set_meta(Site.Plot.LEVEL_META, floors - 1)
	var changes: Array[Dictionary] = [{"parent": house, "added": next_roof, "removed": roof}]
	if floors > old_floors:
		var plan := _site.read_plan()
		var lot: Dictionary = plan.regions[plan.index_of(_selected)]
		var built := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles)
		if built.has("error"):
			next_roof.free()
			_message(built.error)
			return
		var preview: Node3D = built.node
		var reference := preview.get_node("PlotRoof") as Node3D
		var align := next_roof.transform * reference.transform.affine_inverse()
		for piece in preview.get_children():
			if piece == reference: continue
			if int(piece.get_meta(Site.Plot.LEVEL_META, 0)) > 0 or piece.has_node("Cornice"):
				preview.remove_child(piece)
				piece.transform = align * piece.transform
				changes.append({"parent": house, "added": piece})
		preview.free()
	else:
		for piece in house.get_children():
			if piece != roof and (int(piece.get_meta(Site.Plot.LEVEL_META, 0)) >= floors or piece.has_node("Cornice")):
				changes.append({"parent": house, "removed": piece})
	_commit_facade("Изменить этажность фасада", changes, [{"node": house, "key": Site.STYLES, "value": styles}])
	_message("Этажность фасада обновлена.")


func _roof_size_cards(house: Node3D) -> void:
	var roof := house.get_node_or_null("PlotRoof")
	if roof == null: return
	var data: Dictionary = roof.get_meta(Facade.Plot.ROOF_META, {})
	var styles: Dictionary = house.get_meta(Site.STYLES)
	var selected_shape := Site.roof_shape(styles)
	var tabs := TabContainer.new()
	tabs.name = "RoofParameterTabs"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_child(tabs)
	var materials := _parameter_tab(tabs, "Материалы")
	var sizes := _parameter_tab(tabs, "Размеры")
	var details := _parameter_tab(tabs, "Детали")
	var color := _choice_card("Цвет кровли", Site.ROOF_TINTS, Site.roof_color_index(styles), materials)
	color.item_selected.connect(func(index: int): _edit_house_style(index))
	_roof_texture_card(styles, int(styles.get("roof_texture", 0)), materials)
	if selected_shape != Site.Layout.ROOF_FLAT:
		_roof_detail_card(details, "Цвет парапета" if selected_shape == Site.Layout.ROOF_PARAPET else "Цвет карниза", "roof_eave",
			["По умолчанию", "Тёплый коричневый", "Тёмный коричневый", "Светлый серо-бежевый"], styles)
	if selected_shape in [Site.Layout.ROOF_GABLE, Site.Layout.ROOF_HIP]:
		_roof_detail_card(details, "Профиль карниза", "roof_eave_profile", Site.Plot.EAVE_PROFILES, styles)
	if selected_shape == Site.Layout.ROOF_GABLE:
		_roof_detail_card(details, "Цвет фронтона", "roof_gable", ["В цвет стены"] + CARDS.wall, styles)
		var ridge_default := "Как кровля" if int(styles.get("roof_texture", 0)) > 0 else "Без накладки"
		_roof_detail_card(details, "Конёк", "roof_ridge", [ridge_default] + Site.ROOF_TINTS, styles)
		if styles.get("corner_offsets_m", PackedVector2Array()).is_empty():
			_roof_detail_card(details, "Дымоход", "chimney", ["Без дымохода", "Каменный"], styles)
			if styles.get("chimney", false):
				_roof_detail_card(details, "Колпак дымохода", "chimney_cap", ["Открытый", "Плоский металлический", "Двускатный"], styles)
			_roof_detail_card(details, "Балки фронтона", "braces", ["Только обводка", "С раскосами"], styles)
			_roof_detail_card(details, "Слуховое окно", "dormer", ["Без окна", "Правый скат", "Левый скат"], styles)
			_roof_detail_card(details, "Окно во фронтоне", "gable_window", ["Без окна", "Переднее"], styles)
	if house.has_node("WingRoof"):
		_roof_detail_card(details, "Цвет кровли пристройки", "wing_roof_color", ["Как основная"] + Site.ROOF_TINTS, styles)
	var overhang: Vector2 = data.get("overhang_axes", Vector2.ONE * float(data.get("overhang", Facade.Plot.ROOF_OVERHANG)))
	var width := _numeric_card("Свес по ширине", overhang.x, 0.125, 1.25, 0.025, "м", sizes)
	var depth := _numeric_card("Свес по длине", overhang.y, 0.125, 1.25, 0.025, "м", sizes)
	var height := _numeric_card("Высота крыши", data.get("height", 1.25), 0.25, 3.0, 0.05, "м", sizes)
	width.tooltip_text = "Дополнительная ширина с каждой стороны дома."
	depth.tooltip_text = "Дополнительная длина спереди и сзади дома."
	var apply := _button("Применить размеры", "WorkshopCardButton")
	apply.pressed.connect(func():
		for field in [width, depth, height]: field.apply()
		_edit_house_style(Site.roof_color_index(styles), {
			"roof_overhang_axes": Vector2(width.value, depth.value), "roof_rise_m": height.value}))
	sizes.add_child(apply)
	tabs.current_tab = _roof_settings_tab
	tabs.tab_changed.connect(func(index: int): _roof_settings_tab = index)


func _roof_texture_card(styles: Dictionary, selected: int, container: Container = null) -> void:
	var texture_menu := _choice_card("Фактура кровли", ["Гладкая"], 0, container)
	texture_menu.name = "roof_texture"
	texture_menu.set_item_icon(0, _small_texture_preview("roof:flat", _card_swatch(Site.ROOF_COLORS[Site.roof_color_index(styles)])))
	for id in Site.ROOF_TEXTURES.slice(1):
		var finish: Dictionary = Site.Plot.WALL_FINISHES[id]
		texture_menu.add_icon_item(_small_texture_preview(finish.texture), finish.title)
	texture_menu.select(clampi(selected, 0, texture_menu.item_count - 1))
	texture_menu.item_selected.connect(func(index: int):
		_edit_house_style(Site.roof_color_index(styles), {"roof_texture": index}))


func _small_texture_preview(key: String, source: Texture2D = null) -> Texture2D:
	var cache_key := "swatch:" + key
	if source == null and _card_images.has(cache_key): return _card_images[cache_key]
	var texture := source if source != null else load(key) as Texture2D
	if texture == null: return null
	var image := texture.get_image()
	if image == null or image.is_empty(): return null
	if image.is_compressed() and image.decompress() != OK: return null
	image.resize(40, 30, Image.INTERPOLATE_LANCZOS)
	var preview := ImageTexture.create_from_image(image)
	if source == null: _card_images[cache_key] = preview
	return preview


func _roof_detail_card(form: Container, title: String, key: String, options: Array, styles: Dictionary) -> void:
	var choice := _choice_card(title, options, int(styles.get(key, 0)), form)
	choice.name = key
	choice.item_selected.connect(func(index: int): _edit_house_style(Site.roof_color_index(styles), {key: index}))


func _size_cards() -> void:
	if _tool == "house":
		for spec in [["width_m", "Ширина дома", 3.0, Site.HOUSE_MAX_SIZE], ["depth_m", "Глубина дома", 3.0, Site.HOUSE_MAX_SIZE],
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
		var result := _draft_lot("preview", _site.read_plan().regions, _pointer, 2)
		_lot_preview = result.get("region", {})
		_plugin.update_overlays()


func _river_cards() -> void:
	var connected := _scene.get_node_or_null("ConnectedWater")
	if connected != null and connected.get("prepared_water_path") is String \
			and not str(connected.get("prepared_water_path")).is_empty():
		var bake := _button("Сохранить и запечь воду", "WorkshopCardButton", "Save")
		bake.name = "BakeNativeWater"
		bake.tooltip_text = "Сохраняет карту и готовит данные течения и волн в фоне."
		bake.disabled = _water_bake_pid > 0
		bake.pressed.connect(_bake_native_water)
		_cards.add_child(bake)
	var lake := Watercourse.lake_at(_site, _path_points[0]) if not _path_points.is_empty() else {}
	var receiving := Watercourse.lake_at(_site, _path_points[-1]) if _path_points.size() >= 2 and _river_link.is_empty() else {}
	var marine_outlet := Watercourse.adjustable_outlet(_site, receiving)
	for spec in [["width_m", "Ширина", Watercourse.MIN_WIDTH, Watercourse.MAX_WIDTH], ["depth_m", "Глубина", 0.25, 8.0],
			["shore_m", "Ширина откоса", 0.5, 8.0],
			["source_m", "Уровень истока", -512.0, 512.0], ["end_m", "Уровень устья", -512.0, 512.0],
			["flow", "Скорость течения", 0.0, 2.5]]:
		var key: String = spec[0]
		var field := _numeric_card(spec[1], _river_settings[key], spec[2], spec[3], 0.05, "м/с" if key == "flow" else "м")
		if key == "depth_m":
			field.tooltip_text = "Глубина русла под поверхностью. Чтобы поднять воду, меняйте уровни."
		elif key == "shore_m":
			field.tooltip_text = "Ширина перехода к земле с каждой стороны. Больше — положе, меньше — круче."
		if key == "source_m" and not lake.is_empty():
			field.value = lake.level
			field.editable = false
		elif key == "source_m" and not _river_source_host.is_empty():
			field.editable = false
		if key == "end_m" and not _river_link.is_empty():
			var join := Watercourse.resolve(_river_link, _river_targets)
			if not join.is_empty(): field.value = join.level
			field.editable = false
		elif key == "end_m" and not receiving.is_empty():
			field.value = receiving.level
			field.editable = false
			if marine_outlet:
				field.tooltip_text = "Уровень самого стыка задаёт море. Высоту русла перед морем меняйте по точкам."
		field.value_changed.connect(_river_value_changed.bind(key))
	if _path_points.size() >= 2:
		_river_width_point = clampi(_river_width_point, 0, _path_points.size() - 1)
		_add_path_point_choice(_path_points.size(), _river_width_point, _select_river_width_point)
		_add_river_point_width_cards()
		_add_river_point_level_cards()
	if _path_points.is_empty() and _pointer.is_finite() and _river_hover_host.begins_with("@/"):
		var intake := Watercourse.snap(_pointer, _river_targets, _river_hover_host)
		var opening := Watercourse.stone_end(_site, intake)
		if not opening.is_empty() and opening.end != 0 and (opening.bank.open_ends & opening.end) == 0:
			var open_source := _button("Открыть торец для истока", "WorkshopCardButton", "Path3D")
			open_source.pressed.connect(_open_canal_end.bind(opening.bank, opening.end))
			_cards.add_child(open_source)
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


func _add_river_point_level_cards() -> void:
	if _river_width_point <= 0 or _river_width_point >= _path_points.size() - 1: return
	_river_level_point = _river_width_point
	var levels: Dictionary = _river_settings.get("point_levels", {})
	var height := float(levels.get(_river_level_point, _river_settings.source_m))
	var shore_locked := false
	if _river_preview.has("axis"):
		var axis: Curve2D = _river_preview.axis
		var station := axis.get_closest_offset(_path_points[_river_level_point])
		shore_locked = station >= float(_river_preview.get("sea_station", INF)) - 0.05
		if not levels.has(_river_level_point) or shore_locked: height = Watercourse.level_at(_river_preview, station)
	var value := _numeric_card("Высота точки", height, -512.0, 512.0, 0.05, "м")
	value.name = "RiverPointElevation"
	value.editable = not shore_locked
	value.tooltip_text = "Точка уже в море и использует его уровень." if shore_locked \
		else "Высота поверхности воды в точке. Соседние участки соединяются плавно."
	value.value_changed.connect(_change_river_point_level)
	var reset := _button("Автовысота", "WorkshopCardButton")
	reset.name = "RiverPointAutoElevation"
	reset.pressed.connect(_reset_river_point_level)
	_cards.add_child(reset)


func _change_river_point_level(height: float) -> void:
	var levels: Dictionary = _river_settings.get("point_levels", {})
	levels[_river_level_point] = height
	_river_settings.point_levels = levels
	_river_point = -1
	_refresh_river_preview()
	_plugin.update_overlays()


func _reset_river_point_level() -> void:
	var levels: Dictionary = _river_settings.get("point_levels", {})
	levels.erase(_river_level_point)
	if _river_level_point == _path_points.size() - 2: _river_settings.erase("outlet_m")
	_river_point = -1
	_refresh_river_preview()
	_refresh_cards()
	_plugin.update_overlays()


func _add_river_point_width_cards() -> void:
	var widths: Dictionary = _river_settings.get("point_widths", {})
	var field := _numeric_card("Ширина точки", _river_point_width(), Watercourse.MIN_WIDTH, Watercourse.MAX_WIDTH, 0.05, "м")
	field.name = "RiverPointWidth"
	field.tooltip_text = "Полная ширина русла в точке. Между заданными точками ширина меняется плавно."
	field.value_changed.connect(_change_river_point_width)
	var reset := _button("Автоширина", "WorkshopCardButton")
	reset.name = "RiverPointAutoWidth"
	reset.disabled = not widths.has(_river_width_point)
	reset.pressed.connect(_reset_river_point_width)
	_cards.add_child(reset)


func _river_point_width() -> float:
	if _river_preview.has("axis"):
		var axis: Curve2D = _river_preview.axis
		return Watercourse.width_at(_river_preview, axis.get_closest_offset(_path_points[_river_width_point]))
	var widths: Dictionary = _river_settings.get("point_widths", {})
	return widths.get(_river_width_point, _river_settings.width_m)


func _select_river_width_point(index: int) -> void:
	_river_width_point = index
	_river_level_point = index if index > 0 and index < _path_points.size() - 1 else -1
	_river_point = -1
	_refresh_river_preview()
	_refresh_cards()
	_plugin.update_overlays()


func _change_river_point_width(width: float) -> void:
	var widths: Dictionary = _river_settings.get("point_widths", {})
	widths[_river_width_point] = width
	_river_settings.point_widths = widths
	_river_point = -1
	var reset := _cards.find_child("RiverPointAutoWidth", true, false) as Button
	if reset != null: reset.disabled = false
	_refresh_river_preview()
	_plugin.update_overlays()


func _reset_river_point_width() -> void:
	var widths: Dictionary = _river_settings.get("point_widths", {})
	widths.erase(_river_width_point)
	_river_point = -1
	_refresh_river_preview()
	_refresh_cards()
	_plugin.update_overlays()


func _bake_native_water() -> void:
	if _water_bake_pid > 0 or _scene == null or _site == null: return
	if not _path_points.is_empty():
		_message("Сначала примени русло или закрой его правку.")
		return
	var scene := _scene
	if EditorInterface.save_scene() != OK:
		_message("Не удалось сохранить карту.")
		return
	var log := ProjectSettings.globalize_path("user://native-water-%s.log" % str(Time.get_ticks_usec()))
	var root_path := ProjectSettings.globalize_path("res://")
	var args := PackedStringArray(["--headless", "--path", root_path, "--log-file", log,
		"--script", "res://tools/prepare_native_water.gd", "--", "bake-water",
		"--map=" + scene.scene_file_path, "--ember-library-check=water-preparation"])
	_water_bake_pid = OS.create_process(OS.get_executable_path(), args, false)
	if _water_bake_pid < 0:
		_message("Не удалось запустить запекание воды.")
		return
	_refresh_cards()
	_message("Карта сохранена. Вода запекается в фоне…")
	while OS.is_process_running(_water_bake_pid):
		await get_tree().create_timer(0.25).timeout
	var done := OS.get_process_exit_code(_water_bake_pid) == 0 \
		and FileAccess.get_file_as_string(log).contains("WATER_BAKE_PASS ")
	_water_bake_pid = -1
	print("EDITOR_WATER_BAKE ", "ready" if done else "failed", " ", log)
	if scene != _scene: return
	_refresh_cards()
	_message("Вода запечена. Карта готова к запуску." if done else "Запекание воды не удалось. Журнал: " + log)


func _river_value_changed(value: float, key: String) -> void:
	_river_settings[key] = value
	_refresh_river_preview()
	if key == "width_m" and _river_width_point >= 0 and _river_width_point < _path_points.size():
		var field := _cards.find_child("RiverPointWidth", true, false) as SpinBox
		if field != null: field.set_value_no_signal(_river_point_width())
	_plugin.update_overlays()


func _preview_water_level(value: float) -> void:
	_water_level_value = value
	var path: NodePath = _water_level_target.path
	var plan := _site.read_plan()
	var affected := Watercourse.level_records(plan, path)
	var proposed := Watercourse.stage_level(_site, plan, path, value)
	var names := PackedStringArray()
	for record in affected: names.append(record.name)
	for change in proposed.get("changes", []): change.new.free()
	_water_level_preview = {"affected": affected, "error": proposed.get("error", "")}
	_water_level_preview.profiles = proposed.get("profiles", {})
	_water_level_preview.shore = _water_level_shore(value)
	var status := "Уровень %.2f → %.2f м" % [_water_level_target.level, value]
	if not names.is_empty(): status += " · Стыки: " + ", ".join(names)
	if proposed.has("error"): status += " · " + str(proposed.error)
	_message(status)
	_plugin.update_overlays()


func _water_level_shore(level: float) -> PackedVector3Array:
	var outline: PackedVector2Array = _water_level_target.get("outline", PackedVector2Array())
	var bounds: Rect2 = _water_level_target.get("bounds", Rect2())
	if not outline.is_empty():
		bounds = Rect2(outline[0] + _site.origin, Vector2.ZERO)
		for point in outline: bounds = bounds.expand(point + _site.origin)
	var step := maxf(0.5, maxf(bounds.size.x, bounds.size.y) / 128.0)
	var cells := Vector2i((bounds.size / step).ceil())
	var result := PackedVector3Array()
	if cells.x <= 0 or cells.y <= 0: return result
	var samples := PackedFloat32Array()
	var stride := cells.x + 1
	samples.resize(stride * (cells.y + 1))
	var data := _site.terrain.data
	for z in range(cells.y + 1):
		for x in range(stride):
			var at := bounds.position + Vector2(x, z) * step
			samples[z * stride + x] = data.get_surface_height(Vector3(at.x, 0.0, at.y))
	for z in cells.y:
		for x in cells.x:
			var point := bounds.position + Vector2(x, z) * step
			if not outline.is_empty() and not Geometry2D.is_point_in_polygon(point + Vector2.ONE * step * 0.5 - _site.origin, outline): continue
			var i := z * stride + x
			var corners := [point, point + Vector2(step, 0), point + Vector2.ONE * step, point + Vector2(0, step)]
			var heights := [samples[i], samples[i + 1], samples[i + stride + 1], samples[i + stride]]
			for j in 4:
				var k := (j + 1) % 4
				var a: float = heights[j]
				var b: float = heights[k]
				if not is_finite(a) or not is_finite(b) or (a < level) == (b < level): continue
				var edge: Vector2 = corners[j].lerp(corners[k], inverse_lerp(a, b, level))
				result.append(Vector3(edge.x, level, edge.y))
			if result.size() % 2 != 0: result.resize(result.size() - 1)
	return result


func _commit_water_level() -> void:
	var before := _site.read_plan()
	var after: Resource = before.working_copy()
	var path: NodePath = _water_level_target.path
	var old_level: float = _water_level_target.level
	if is_equal_approx(old_level, _water_level_value): return
	var staged := Watercourse.stage_level(_site, after, path, _water_level_value)
	if staged.has("error"):
		_message(staged.error)
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("Изменить уровень воды", UndoRedo.MERGE_DISABLE, _scene)
	undo.add_do_method(self, "_apply_water_level", _scene, _site.map, path, _water_level_value, after, staged, true)
	undo.add_undo_method(self, "_apply_water_level", _scene, _site.map, path, old_level, before, staged, false)
	for change in staged.changes:
		undo.add_do_reference(change.new)
		undo.add_undo_reference(change.old)
	undo.commit_action()


func _apply_water_level(scene: Node, map: EmberMapLoader, path: NodePath, level: float,
		plan: Resource, staged: Dictionary, forward: bool) -> void:
	if not is_instance_valid(map) or not is_instance_valid(scene): return
	var site := Site.new(map)
	Watercourse.set_water_level(site, path, level)
	_apply_river(scene, map, plan, site.origin, staged.changes, staged.transaction, forward)
	if scene == _scene and _tool == "water_level" and _water_level_target.get("path") == path:
		_water_level_target.level = level
		_water_level_value = level
		_water_level_preview.error = ""
		_water_level_preview.profiles = staged.profiles if forward else {}
		_water_level_preview.shore = _water_level_shore(level)
		_refresh_cards()
		_message("Уровень воды и стыки обновлены.")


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
		_refresh_river_preview()
		_plugin.update_overlays()


func _river_click(point: Vector2) -> void:
	if not _river_id.is_empty() and _river_point < 0:
		for index in _path_points.size():
			if _path_points[index].distance_to(point) <= 0.75:
				_river_point = index
				_river_width_point = index
				_river_level_point = index if index > 0 and index < _path_points.size() - 1 else -1
				_refresh_cards()
				_message("Укажите новое место точки или задайте её высоту или ширину снизу.")
				_plugin.update_overlays()
				return
		_message("Выберите одну из отмеченных точек русла.")
		return
	if _path_points.is_empty():
		var source := _site.sample(point)
		if not source.get("solid", false):
			_message("Выберите точку истока на Terrain3D.")
			return
		var height: float = float(source.position.y) - 0.25
		var lake := Watercourse.lake_at(_site, point)
		if _river_hover_host.begins_with("@/"):
			var intake := Watercourse.snap(point, _river_targets, _river_hover_host)
			var opening := Watercourse.stone_end(_site, intake)
			if not opening.is_empty() and (opening.end == 0 or (opening.bank.open_ends & opening.end) == 0):
				_message("Выберите торец канала и откройте его для истока.")
				_refresh_cards()
				return
			if not intake.is_empty():
				_river_source_host = intake.target.id
				point = intake.point
				lake = {"level": intake.level}
		_river_settings.source_m = lake.get("level", snappedf(height + _site.props.global_position.y, 0.05))
		_river_settings.end_m = _river_settings.source_m
		_river_settings.erase("outlet_m")
		_river_settings.erase("point_levels")
		_river_settings.erase("point_widths")
		_path_points.append(point)
		_refresh_cards()
		_message("Исток · %.2f м. Поставьте следующую точку." % lake.level if not lake.is_empty()
			else "Задайте уровень воды у истока и продолжите линию.")
		return
	if _river_id.is_empty() and (not _river_link.is_empty() or _path_points.size() >= 32):
		_message("Enter применяет русло. Backspace удаляет последнюю точку.")
		return
	var at_end := _river_id.is_empty() or _river_point == _path_points.size() - 1
	var join := _snap_river_mouth(point) if at_end else {}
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
	_refresh_river_preview()
	_refresh_cards()
	_plugin.update_overlays()


func _select_river(point: Vector2) -> void:
	var visible_host := _river_hover_host
	_reset_pointer()
	var at := Watercourse.snap(point, _river_targets, visible_host)
	if at.is_empty():
		_message("Выберите существующую реку или канал.")
		return
	_edit_picked_water(at.target)


func _edit_picked_water(target: Dictionary) -> void:
	if str(target.id).begins_with("@/"):
		var canal := target.node as Path3D
		var id: String = canal.get_meta(Canal.GUIDE, "")
		if id.is_empty():
			_message("У этого канала нет редактируемой направляющей.")
			return
		_set_tool("road_points")
		_selected = id
		_refresh_cards()
		_message("Канал выбран. Выберите точку оси, чтобы сдвинуть её или изменить ширину воды.")
		_plugin.update_overlays()
		return
	var plan := _site.read_plan()
	var index: int = plan.index_of(target.id)
	if index < 0: return
	var river: Dictionary = plan.regions[index]
	var heights: Dictionary = river.get("native_water", {})
	if heights.is_empty(): return
	_river_id = river.id
	_river_targets = Watercourse.edit_targets(_site, plan, _river_id)
	_path_points = river.points_m.duplicate()
	_river_link = river.get("river_join", {}).duplicate()
	_river_source_host = heights.get("source_host", "")
	_river_settings = {"width_m": river.parameters.width_m, "depth_m": river.parameters.depth_m,
		"shore_m": river.parameters.get("shore_m", Watercourse.BANK),
		"source_m": heights.source_m, "end_m": heights.end_m,
		"flow": river.parameters.get("flow", Site.Math.RIVER_DEFAULTS.flow)}
	if heights.has("outlet_m"): _river_settings.outlet_m = heights.outlet_m
	if heights.has("point_levels"): _river_settings.point_levels = heights.point_levels.duplicate()
	if heights.has("point_widths"): _river_settings.point_widths = heights.point_widths.duplicate()
	_refresh_river_preview()
	_refresh_cards()
	_message("Щёлкните по точке русла, затем по её новому месту. Enter применяет изменения.")


func _can_extend_river() -> bool:
	return _river_id.is_empty() and _river_link.is_empty() and not _path_points.is_empty() and _path_points.size() < 32 \
		and _pointer.is_finite() and _pointer.distance_to(_path_points[-1]) >= 1.0


func _refresh_river_cursor() -> void:
	_river_cursor_join = _snap_river_mouth(_pointer) if _can_extend_river() else {}


func _snap_river_mouth(point: Vector2) -> Dictionary:
	if _river_source_host.is_empty():
		return Watercourse.snap(point, _river_targets, _river_hover_host)
	var candidates := _river_targets.filter(func(target: Dictionary): return target.id != _river_source_host)
	return Watercourse.snap(point, candidates, _river_hover_host)


func _refresh_river_preview(moving_point := false) -> void:
	_river_preview = {}
	_refresh_river_cursor()
	if _path_points.size() < 2:
		_message(INSTRUCTIONS["river"] if _path_points.is_empty() else "Поставьте следующую точку русла.")
		return
	var points := _path_points.duplicate()
	var join := Watercourse.resolve(_river_link, _river_targets)
	if moving_point and _river_point >= 0 and _pointer.is_finite():
		points[_river_point] = _pointer
		if _river_point == points.size() - 1:
			join = _snap_river_mouth(_pointer)
			points[_river_point] = join.get("point", _pointer)
	if not join.is_empty(): points[-1] = join.point
	var draft := {"points_m": points, "parameters": _river_settings, "native_water": {"source_host": _river_source_host},
		"river_join": {"host": join.target.id, "fraction": join.fraction} if not join.is_empty() else {}}
	_river_preview = Watercourse.record_profile(_site, draft, _river_targets)
	if not _river_preview.has("error"):
		var plan := _site.read_plan()
		var bank := Geometry2D.offset_polygon(_river_preview.outline, _river_preview.shore, Geometry2D.JOIN_ROUND)
		if bank.size() == 1:
			var error := Watercourse.conflict(_site, plan, bank[0], _river_preview)
			if error.is_empty() and not moving_point: error = Watercourse._check_bank_support(_site, _river_preview, {})
			if not error.is_empty(): _river_preview.error = error
		if not _river_id.is_empty() and not _river_preview.has("error"):
			var branches := Watercourse.dependent_preview(_site, plan, _river_id, _river_preview)
			_river_preview.branches = branches.profiles
			if branches.has("error"): _river_preview.error = branches.error
	var status := "Поставленная линия готова · Enter или «Применить русло»."
	if not join.is_empty():
		status = "Примыкание · уровень %.2f м · Enter применяет." % float(join.level)
	elif Watercourse.adjustable_outlet(_site, _river_preview.get("receiving_lake", {})):
		status = "Стык с морем на %.2f м · Enter применяет." % float(_river_preview.finish)
	elif not _river_preview.get("receiving_lake", {}).is_empty():
		status = "Впадение в озеро · уровень %.2f м · Enter применяет." % float(_river_preview.finish)
	if not _river_preview.get("branches", []).is_empty():
		status = "Притоков в предпросмотре: %d · Enter применяет всю правку." % _river_preview.branches.size()
	_message(_river_preview.get("error", status))


func _commit_river(remove: bool) -> void:
	if not remove and _river_point >= 0:
		_message("Щёлкните по новому месту точки перед применением.")
		return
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
		region.parameters.flow = _river_settings.flow
		region.parameters.shore_m = _river_settings.shore_m
		region.native_water = {"source_m": _river_settings.source_m, "end_m": _river_settings.end_m}
		if _river_settings.has("outlet_m"): region.native_water.outlet_m = _river_settings.outlet_m
		if _river_settings.has("point_levels"): region.native_water.point_levels = _river_settings.point_levels.duplicate()
		if _river_settings.has("point_widths"): region.native_water.point_widths = _river_settings.point_widths.duplicate()
		if not _river_source_host.is_empty(): region.native_water.source_host = _river_source_host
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
	var site := Site.new(map)
	Watercourse.refresh_canal_surfaces(site, plan, Watercourse.targets(site, ""), true)
	map.queue_native_road_finish()
	if _active and scene == _scene:
		_site.invalidate_crossing_surfaces()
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
	var side := OptionButton.new()
	side.name = "QuarterSide"
	side.tooltip_text = "Левая и правая стороны считаются от первой точки улицы к последней."
	for title in ["Обе стороны", "Слева по ходу", "Справа по ходу"]:
		side.add_item(title)
	side.item_selected.connect(_set_quarter_side)
	_quarter_actions.add_child(side)
	for action in [["QuarterAll", "Выбрать все"], ["QuarterNone", "Снять выбор"], ["QuarterApply", "Создать выбранные"]]:
		var button := _button(action[1], "WorkshopSegmentButton")
		button.name = action[0]
		_quarter_actions.add_child(button)
	_quarter_actions.get_node("QuarterAll").pressed.connect(_quarter_select_all.bind(true))
	_quarter_actions.get_node("QuarterNone").pressed.connect(_quarter_select_all.bind(false))
	_quarter_actions.get_node("QuarterApply").pressed.connect(_commit_quarter)


func _refresh_quarter_controls() -> void:
	_quarter_actions.get_node("QuarterNetwork").set_pressed_no_signal(_quarter_network)
	_quarter_actions.get_node("QuarterSide").select([0, -1, 1].find(_quarter_side))
	_quarter_actions.get_node("QuarterAll").disabled = _quarter_lots.is_empty()
	_quarter_actions.get_node("QuarterNone").disabled = _quarter_lots.is_empty()
	_quarter_actions.get_node("QuarterApply").disabled = _quarter_excluded.size() == _quarter_lots.size()


func _set_quarter_side(index: int) -> void:
	_quarter_side = [0, -1, 1][index]
	_preview_quarter()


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
		_quarter_lots = _site.propose_quarter(_selected, plan, int(_choices.get("quarter", 0)), _quarter_network, _custom_lot, _quarter_side)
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
			var at := _site.construction_global_surface(corner) + Vector3.UP * 0.10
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
	var canal := _editable_canal(road.get("id", ""))
	var axis := _canal_guide(plan, canal) if canal != null else road
	var points: PackedVector2Array = axis.get("points_m", PackedVector2Array())
	if event is InputEventMouseMotion:
		if not _road_drag.is_empty():
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_move_road_point(camera, event.position)
			else:
				_cancel_road_drag()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		var handles := _road_edit_handles(road, points, canal)
		_road_point_hover = _point_handle_at(camera, handles, event.position)
		if _road_point_hover >= 0:
			_show_road_point_cursor(handles[_road_point_hover], 0.0)
		else:
			var at := _construction_hit(camera.project_ray_origin(event.position),
				camera.project_ray_normal(event.position), camera.far)
			var surface: Vector3 = at.get("position", Vector3.INF)
			_surface_cursor = _cursor_marker(at, surface, _construction_coords(surface), 0.0) if at.has("road") else {}
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not event.pressed:
		if _road_drag.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_PASS
		_move_road_point(camera, event.position)
		_finish_road_drag(plan)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var junctions := _road_junctions(plan, road.get("id", ""))
	var markers := PackedVector3Array()
	for junction in junctions: markers.append(_road_handle_position(junction.point, null))
	var junction_index := _point_handle_at(camera, markers, event.position)
	if junction_index >= 0:
		var ground := _terrain_mouse_ground(camera, event.position)
		if not ground.is_finite(): return EditorPlugin.AFTER_GUI_INPUT_STOP
		_begin_junction_drag(plan, junctions[junction_index], ground)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var handles := _road_edit_handles(road, points, canal)
	var handle := _point_handle_at(camera, handles, event.position)
	var elevated: bool = road.has("road_lift_m") or road.get("road_structure", {}).get("span", false)
	var drag_height := handles[handle].y if handle >= 0 and canal == null and elevated else INF
	if handle >= 0:
		if canal == null and ((handle == 0 and (road.has("road_join") or road.has("road_end_join"))) \
				or (handle == points.size() - 1 and road.has("road_finish_join"))):
			_message("Точка стыка закреплена на исходной улице.")
		else:
			var ground := _road_drag_ground(camera, event.position, canal, drag_height)
			if not ground.is_finite(): return EditorPlugin.AFTER_GUI_INPUT_STOP
			_corner_index = handle
			_corner_preview = NAN
			_road_width_preview = NAN
			_refresh_cards()
			_road_drag = {"index": handle, "road": road.duplicate(true), "plan": plan, "start": ground,
				"points": points.duplicate(), "original": points.duplicate(), "canal": canal,
				"height": drag_height, "error": ""}
			_message("Тяните точку оси канала · Esc отменяет." if canal != null else "Тяните точку · отпустите для применения · Esc отменяет.")
	else:
		var picked := _road_at_cursor(plan, camera, event.position)
		_selected = picked.get("id", "")
		_road_point_hover = -1
		_corner_index = -1
		_corner_preview = NAN
		_road_width_preview = NAN
		_refresh_cards()
		var picked_canal := _editable_canal(_selected)
		_message("Перетащите точку общей оси канала." if picked_canal != null else
			INSTRUCTIONS[_tool])
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _road_junctions(plan: Resource, selected: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if plan == null or selected.is_empty(): return result
	for arm: Dictionary in plan.regions:
		var join: Dictionary = arm.get("road_join", {})
		if not join.has("opposite") or not arm.get("enabled", true) or selected not in [arm.id, join.host, join.opposite]:
			continue
		var index: int = plan.index_of(join.host)
		if index < 0: continue
		var host: Dictionary = plan.regions[index]
		if host.has("wall_join") or host.has("road_lift_m") or host.get("road_structure", {}).get("span", false) \
				or _canal_bank_street(host.id):
			continue
		result.append({"host": host, "source": join.opposite, "other": arm.id, "point": arm.points_m[0]})
	return result


func _begin_junction_drag(plan: Resource, junction: Dictionary, ground: Vector2) -> void:
	var host: Dictionary = junction.host
	var points: PackedVector2Array = host.points_m.duplicate()
	var radii := Site.Math.road_radii(host)
	var point: Vector2 = junction.point
	var loop: bool = host.get("closed_loop", false)
	var index := -1
	var nearest := 1.0
	for i in range(0 if loop else 1, points.size() if loop else points.size() - 1):
		var gap := points[i].distance_to(point)
		if gap >= nearest: continue
		index = i
		nearest = gap
	if index < 0:
		nearest = INF
		for i in range(1, points.size() + int(loop)):
			var at := Geometry2D.get_closest_point_to_segment(point, points[i - 1], points[i % points.size()])
			var gap := at.distance_squared_to(point)
			if gap >= nearest: continue
			nearest = gap
			index = i
		points.insert(index, point)
		radii.insert(index, -1.0)
	# The cursor follows the shared junction even when the original control point was on a fillet.
	_corner_index = -1
	_corner_preview = NAN
	_road_drag = {"index": index, "road": host.duplicate(true), "plan": plan, "start": ground,
		"points": points.duplicate(), "original": points, "radii": radii, "canal": null, "junction": junction, "error": ""}
	_refresh_road_geometry()
	_message("Тяните перекрёсток · отпустите для применения · Esc отменяет.")
	_plugin.update_overlays()


func _road_at_cursor(plan: Resource, camera: Camera3D, pixel: Vector2) -> Dictionary:
	if plan == null: return {}
	var start := camera.project_ray_origin(pixel)
	var query := PhysicsRayQueryParameters3D.create(start, start + camera.project_ray_normal(pixel) * camera.far)
	var hit := _site.props.get_world_3d().direct_space_state.intersect_ray(query)
	var node := hit.get("collider") as Node
	while node != null and node != _site.props:
		var index: int = plan.index_of(node.get_meta(Site.ROAD, ""))
		if index >= 0:
			var road: Dictionary = plan.regions[index]
			if road.kind == "road" and road.get("enabled", true): return road
		node = node.get_parent()
	# Keep the familiar edge tolerance for ground streets, including the canal promenade.
	return _road_at(plan, _terrain_mouse_ground(camera, pixel), [], true)


func _road_at(plan: Resource, point: Vector2, exclude := [], ground_only := false) -> Dictionary:
	var closest := {}
	var distance := INF
	if plan == null or not point.is_finite(): return closest
	for road: Dictionary in plan.regions:
		if road.kind != "road" or road.id in exclude or not road.get("enabled", true) or _site.find_piece(Site.ROAD, road.id) == null:
			continue
		if ground_only and (road.has("road_lift_m") or road.get("road_structure", {}).get("span", false)):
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
	var hit := _construction_hit(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel), camera.far)
	return _construction_coords(hit.get("position", Vector3.INF))


func _construction_hit(ray: Vector3, direction: Vector3, limit: float) -> Dictionary:
	var ground := ObjectBrush.terrain_intersection(_site.terrain, ray, direction, limit)
	var hit := {"position": ground, "kind": "Грунт", "normal": _site.terrain.data.get_normal(ground)} if ground.is_finite() else {}
	if _tool in QUAY_POINTER_TOOLS:
		var quay := Levels.pick_quay_surface(_site, ray, direction, ground, limit)
		if quay.is_finite() and quay != ground:
			hit = {"position": quay, "kind": "Настил", "normal": Vector3.UP}
	if _tool in ["road", "curve", "branch", "bridge", "road_points"]:
		var end := ray + direction * limit
		var world := _site.props.get_world_3d()
		var physical := world.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray, end, 1))
		var node := physical.get("collider") as Node
		while node != null and node != _site.props:
			if node.has_meta(Site.ROAD):
				var at: Vector3 = physical.position
				if hit.is_empty() or ray.distance_squared_to(at) <= ray.distance_squared_to(hit.position) + 0.01:
					hit = {"position": at, "normal": physical.normal, "kind": "Дорога", "road": node.get_meta(Site.ROAD)}
				break
			node = node.get_parent()
	if _tool == "traversal":
		var end := ray + direction * (minf(limit, ray.distance_to(ground)) if ground.is_finite() else limit)
		var world := _site.props.get_world_3d()
		var closest := ray.distance_squared_to(end)
		for id in RenderingServer.instances_cull_ray(ray, end, world.scenario):
			var visual := instance_from_id(id) as MeshInstance3D
			if not is_instance_valid(visual) or not visual.is_visible_in_tree() or visual.mesh == null or not _site.props.is_ancestor_of(visual):
				continue
			if visual.get_active_material(0) is ShaderMaterial and visual.get_active_material(0).shader == Watercourse.WaterShader:
				continue
			var surface := ObjectBrush.PlacementMath.mesh_surface_hit(visual, ray, end)
			if surface.is_empty(): continue
			var distance := ray.distance_squared_to(surface.position)
			if distance >= closest: continue
			closest = distance
			hit = surface
			hit.kind = "Объект"
	return hit


func _construction_coords(surface: Vector3, snap := 0.0) -> Vector2:
	if not surface.is_finite(): return Vector2.INF
	var point := _site.coords(surface)
	return point.snapped(Vector2.ONE * snap) if snap > 0.0 else point


func _cursor_marker(hit: Dictionary, raw: Vector3, point: Vector2, step: float) -> Dictionary:
	if not raw.is_finite(): return {}
	var result := hit.duplicate()
	var world := point + _site.origin
	if step > 0.0 and result.get("kind") == "Грунт":
		var at := Vector3(world.x, raw.y, world.y)
		var height: float = _site.terrain.data.get_surface_height(at)
		if is_finite(height):
			raw.y = height
			at.y = height
			result.normal = _site.terrain.data.get_normal(at)
	result.position = Vector3(world.x, raw.y, world.y)
	result.surface_position = result.position
	result.point = point
	result.step = step
	return result


func _track_construction_cursor(camera: Camera3D, event: InputEventMouse) -> void:
	var viewport := camera.get_viewport()
	if _cursor_viewport != viewport:
		_disconnect_cursor_host()
		_cursor_viewport = viewport
		var host := viewport.get_parent()
		while host != null and not host is Control: host = host.get_parent()
		_cursor_host = host as Control
		if _cursor_host != null: _cursor_host.mouse_exited.connect(_hide_construction_cursor)
	if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_hide_construction_cursor()
		return
	_cursor_pixel = event.position


func _disconnect_cursor_host() -> void:
	if is_instance_valid(_cursor_host) and _cursor_host.mouse_exited.is_connected(_hide_construction_cursor):
		_cursor_host.mouse_exited.disconnect(_hide_construction_cursor)
	_cursor_host = null


func _hide_construction_cursor() -> void:
	_cursor_pixel = Vector2.INF
	_surface_cursor.clear()
	_surface_grid.hide()


func _set_grid_snap(value: bool) -> void:
	if _mode == 1 and _tool in FACADE_PLACEMENT_TOOLS: _facade_snap = value
	else: _snap_map_grid = value
	_hide_construction_cursor()
	_plugin.update_overlays()


func _map_grid_step() -> float:
	if _mode == 0 and _tool in FREE_MAP_TOOLS and not _snap_map_grid: return 0.0
	return 0.25 if _tool in TERRACE_TOOLS or _tool in ["river", "hedge", "basement_entry"] else 0.5


func _show_road_point_cursor(at: Vector3, step: float, error := "") -> void:
	var support := at - Vector3.UP * 0.06
	_surface_cursor = {"position": at, "surface_position": support,
		"kind": "Точка дороги", "normal": Vector3.UP, "step": step}
	if not error.is_empty(): _surface_cursor.error = error


func _level_grid_anchor(camera: Camera3D, pixel: Vector2) -> void:
	var hit := _construction_hit(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel), camera.far)
	var raw: Vector3 = hit.get("position", Vector3.INF)
	var step: float = _site.terrain.vertex_spacing
	var point := _level_corners[_level_drag] if _level_drag >= 0 else _construction_coords(raw, step)
	_surface_cursor = _cursor_marker(hit, raw, point, step)
	if not _surface_cursor.is_empty() and is_finite(_level_height) and (_level_drag >= 0 or not _level_ready()):
		_surface_cursor.position.y = _level_height


func _road_grid_anchor() -> void:
	if _surface_cursor.is_empty(): return
	var points := _path_points
	var target := {}
	var plan := Site.Plan.read(_site.map)
	if _tool in ["road", "curve"]:
		var gate := Levels.quay_gate(_site, _pointer)
		if not gate.is_empty():
			_grid_quay_gate(gate)
			return
	if points.is_empty() and _tool in ["road", "curve", "branch"]:
		target = _join_hint(plan)
		if target.is_empty() and _tool == "branch":
			_surface_cursor.error = "Выберите главную дорогу"
			return
	elif _tool == "branch" or (_tool == "curve" and _road_span_toggle.button_pressed):
		target = _road_finish_anchor(_pointer, [_path_join.get("host", "")])
	if not target.is_empty():
		_move_grid_to_map_anchor(target.point, "Дорога", true)
		_grid_on_linked_road(str(target.get("anchor_road", target.get("host", ""))))
		if target.get("occupied", false): _surface_cursor.error = "Этот конец дороги занят"
	elif _tool in ["curve", "branch", "parallel"]:
		var snapped := _snap_road_point(_pointer)
		if snapped != _pointer: _move_grid_to_map_anchor(snapped, str(_surface_cursor.kind), false)


func _bridge_grid_anchor() -> void:
	if _surface_cursor.is_empty() or _bridge_hover.is_empty(): return
	var link: Dictionary = _bridge_hover.link
	var stations: Array = _bridge_preview.get("stations", [])
	if not stations.is_empty():
		var end: Transform3D = stations[-1]
		_surface_cursor.position = _site.props.to_global(end.origin)
		if not link.is_empty(): _surface_cursor.surface_position = _surface_cursor.position
		_surface_cursor.linked = not link.is_empty()
	elif not link.is_empty():
		_move_grid_to_map_anchor(_bridge_hover.point, "Проход" if link.has("quay_gate") else "Дорога", true)
		_grid_on_linked_road(str(link.get("road", "")))
	if _bridge_preview.has("error"): _surface_cursor.error = _bridge_preview.error


func _grid_quay_gate(gate: Dictionary) -> void:
	_move_grid_to_map_anchor(gate.point, "Проход", true)
	_surface_cursor.position.y = float(gate.level.height) + Levels.QUAY_LIFT
	_surface_cursor.surface_position = _surface_cursor.position
	_surface_cursor.normal = Vector3.UP


func _grid_on_linked_road(id: String) -> void:
	if id.is_empty(): return
	var road := _site.find_piece(Site.ROAD, id) as MeshInstance3D
	if road == null: return
	var at: Vector3 = _surface_cursor.surface_position
	var box := road.global_transform * road.get_aabb()
	var hit := ObjectBrush.PlacementMath.mesh_surface_hit(road, Vector3(at.x, box.end.y + 0.1, at.z),
		Vector3(at.x, box.position.y - 0.1, at.z))
	if not hit.is_empty():
		_surface_cursor.surface_position = hit.position
		_surface_cursor.position = hit.position
		_surface_cursor.normal = hit.normal


func _move_grid_to_map_anchor(point: Vector2, kind: String, linked: bool) -> void:
	var previous: Vector3 = _surface_cursor.surface_position
	var world := point + _site.origin
	var at := Vector3(world.x, previous.y, world.y)
	if kind == "Грунт":
		var height := _site.terrain.data.get_surface_height(at)
		if is_finite(height):
			at.y = height
			_surface_cursor.normal = _site.terrain.data.get_normal(at)
	_surface_cursor.surface_position = at
	_surface_cursor.position = at
	_surface_cursor.kind = kind
	_surface_cursor.linked = linked
	if linked:
		_surface_cursor.step = 0.0
	elif _surface_cursor.step > 0.0:
		_surface_cursor.grid_offset = point


func _level_pointer_height(hit: Dictionary, point: Vector2) -> Vector3:
	if hit.get("kind") == "Настил":
		var world := point + _site.origin
		return Vector3(world.x, hit.position.y, world.y)
	return _site.global_surface(point) if point.is_finite() else Vector3.INF


func _point_handle_at(camera: Camera3D, handles: PackedVector3Array, pixel: Vector2) -> int:
	var closest := -1
	var distance := 13.0
	for index in handles.size():
		var at := handles[index]
		if not at.is_finite() or camera.is_position_behind(at): continue
		var gap := camera.unproject_position(at).distance_to(pixel)
		if gap < distance:
			closest = index
			distance = gap
	return closest


func _road_drag_ground(camera: Camera3D, pixel: Vector2, canal: Path3D, height := INF) -> Vector2:
	if canal == null and not is_finite(height): return _terrain_mouse_ground(camera, pixel)
	var level := height if canal == null else _road_handle_position(Vector2.ZERO, canal).y
	var plane := Plane(Vector3.UP, level)
	var hit: Variant = plane.intersects_ray(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel))
	return _site.coords(hit) if hit != null else Vector2.INF


func _move_road_point(camera: Camera3D, pixel: Vector2) -> void:
	var index: int = _road_drag.index
	var saved: PackedVector2Array = _road_drag.original
	var canal: Path3D = _road_drag.canal
	var point := _road_drag_ground(camera, pixel, canal, _road_drag.get("height", INF))
	var draft := saved.duplicate()
	var finish := {}
	var error := "Выберите сухую поверхность Terrain3D."
	if point.is_finite():
		var delta: Vector2 = point - _road_drag.start
		if delta.length() >= 0.10:
			var start: Vector2 = _road_drag.get("junction", {}).get("point", saved[index])
			var target := (start + delta).snapped(Vector2.ONE * 0.5) if _snap_map_grid else start + delta
			if not target.is_equal_approx(start): draft[index] = target
			var road: Dictionary = _road_drag.road
			if not _road_drag.has("junction") and canal == null and index == draft.size() - 1 \
					and not road.get("closed_loop", false) and not road.has("wall_join"):
				var anchor := _road_finish_anchor(saved[index] + delta,
					[road.id, road.get("road_join", road.get("road_end_join", {})).get("host", "")])
				if not anchor.is_empty():
					draft[index] = anchor.point
					finish = {"host": anchor.host, "fraction": anchor.fraction}
		var road: Dictionary = _road_drag.road
		var span_interior: bool = index > 0 and index < draft.size() - 1 and road.get("road_structure", {}).get("span", false)
		if canal != null or span_interior or _site.construction_floor(draft[index]).is_finite():
			error = Site.Math.road_ring_error(_road_point_preview(road).merged({"points_m": draft}, true),
				_site.extent) if road.get("closed_loop", false) else Site.Math.path_error(draft, _site.extent)
		var handles := _road_edit_handles(road, draft, canal)
		if index < handles.size(): _show_road_point_cursor(handles[index], _map_grid_step(), error)
	else:
		_surface_cursor.clear()
		_plugin.update_overlays()
	if draft == _road_drag.points and error == _road_drag.error and finish == _road_drag.get("finish", {}): return
	_road_drag.finish = finish
	_road_drag.points = draft
	_road_drag.error = error
	_road_drag.erase("dependencies")
	_refresh_road_grade()
	if not _road_preview_pending:
		_road_preview_pending = true
		get_tree().create_timer(0.12).timeout.connect(_refresh_road_drag_preview)
	_message(error if not error.is_empty() else ("Тяните перекрёсток · отпустите для применения · Esc отменяет."
		if _road_drag.has("junction") else "Тяните точку · отпустите для применения · Esc отменяет."))
	_plugin.update_overlays()


func _refresh_road_drag_preview() -> void:
	_road_preview_pending = false
	if _road_drag.is_empty() or not _road_drag.error.is_empty() or (_road_drag.points == _road_drag.original and _road_drag.get("finish", {}).is_empty()):
		return
	var plan := Site.Plan.read(_site.map)
	if plan != _road_drag.plan: return
	var id: String = _road_drag.road.id
	var canal: Path3D = _road_drag.canal
	var staged: Dictionary
	if _road_drag.has("junction"):
		staged = _stage_junction(_road_drag)
	elif canal != null:
		staged = _stage_canal_axis(canal, _road_drag.points)
	else:
		staged = _stage_road(_road_drag.points, id, {}, true, PackedFloat32Array(), _road_drag.get("finish", {}))
	_road_drag.dependencies = staged if staged.has("error") else _road_dependency_preview(staged)
	var error: String = _road_drag.dependencies.get("error", "")
	if not error.is_empty():
		_message(error)
	_plugin.update_overlays()


func _road_dependency_preview(staged: Dictionary) -> Dictionary:
	var branches: Dictionary = staged.get("preview_roads", staged.roads).duplicate()
	branches.erase(staged.id)
	var markers: Array[Dictionary] = []
	var water: Array = staged.get("water", [])
	for change: Dictionary in staged.changes:
		var node: Node3D = change.added
		var parent: Node3D = change.parent
		var frame := parent.global_transform * node.transform
		if node.name == &"Подход":
			var door := _site.props.to_global(_site.entrance_frame(parent).origin)
			var foot := frame * (node.get_node("Лестница") as Node3D).position
			var join := Site.Math.road_curve(change.road).get_closest_point(_site.coords(door))
			markers.append({"label": "Подход к дому", "point": foot,
				"line": PackedVector3Array([_site.global_surface(join), foot, door])})
		elif node.has_meta(Site.LOT_FENCE):
			var path := node.get_node("Approach") as MeshInstance3D
			markers.append({"label": "Калитка", "point": frame * path.transform * path.get_aabb().get_center()})
		elif node.has_meta(Site.Plot.BRIDGE_AXES_META):
			var axes: PackedVector2Array = node.get_meta(Site.Plot.BRIDGE_AXES_META)
			for axis in axes:
				markers.append({"label": "Въезд на мост", "point": _site.global_surface(axis)})
		elif node is MeshInstance3D and not node.has_meta(Site.ROAD):
			markers.append({"label": "Въезд на мост", "point": frame * node.get_aabb().get_center()})
		node.free()
	return {"branches": branches, "markers": markers, "regions": staged.plan.regions, "water": water, "axis": staged.get("axis")}


func _finish_road_drag(plan: Resource) -> void:
	var draft := _road_drag
	_road_drag = {}
	var index: int = plan.index_of(draft.road.id) if plan != null else -1
	if plan != draft.plan or index < 0 or plan.regions[index] != draft.road:
		_message("План изменился. Выберите точку заново.")
	elif not draft.error.is_empty():
		_message(draft.error)
	elif draft.points == draft.original and draft.get("finish", {}).is_empty():
		_message("Перетащите одну из отмеченных точек.")
	elif draft.has("junction"):
		var staged := _stage_junction(draft)
		if staged.has("error"):
			_message(staged.error)
		else:
			_commit_road_plan("Сдвинуть перекрёсток", staged.plan, staged.roads, staged.changes)
			_message("Перекрёсток и обе улицы обновлены. Ctrl + Z отменяет всю правку.")
	elif draft.canal != null:
		var staged := _stage_canal_axis(draft.canal, draft.points)
		if staged.has("error"):
			_message(staged.error)
		else:
			_commit_road_plan("Сдвинуть точку канала", staged.plan, staged.roads, staged.changes, staged.patch)
			_message("Канал, улицы и стыки обновлены. Ctrl + Z отменяет всю правку.")
	else:
		_build_road(draft.points, draft.road.id, {}, true, PackedFloat32Array(), draft.get("finish", {}))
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
	if _road_drag.has("junction"):
		_draw_junction_drag(overlay, camera, plan)
		return
	var canal := _editable_canal(road.id)
	var guide := _canal_guide(plan, canal) if canal != null else {}
	var points: PackedVector2Array = _road_drag.get("points", guide.get("points_m", road.points_m))
	var dependencies: Dictionary = _road_drag.get("dependencies", {})
	var error: String = dependencies.get("error", _road_drag.get("error", ""))
	var valid := error.is_empty() and not _road_passage.has("error")
	var color := SELECTED if valid else Color("f18b78")
	var preview := _road_point_preview(road)
	var profile := Site.Math.road_attachment_profile(preview, plan.regions)
	if canal != null and points.size() >= 2:
		var axis := Site.Math.path_curve(points)
		if valid and points == guide.get("points_m"):
			axis = Site.Math.road_curve(guide)
		elif valid and dependencies.get("axis") != null:
			axis = dependencies.axis
		_draw_canal_line(overlay, camera, axis.get_baked_points(), canal, color)
		if is_finite(_road_width_preview) and _corner_index >= 0 and _corner_index < points.size():
			var point := points[_corner_index]
			var frame := Site.Math.road_frame(axis, axis.get_closest_offset(point))
			var half := frame.x * _road_width_preview * 0.5
			_draw_canal_line(overlay, camera, PackedVector2Array([point - half, point + half]), canal, OUTLINE)
	else:
		_draw_road_line(overlay, camera, preview, color, preview.has("corner_radii_m") or not profile.is_empty(), profile)
	_draw_grade_warnings(overlay, camera)
	if not dependencies.has("passage"): _draw_road_passage(overlay, camera, _road_passage)
	_draw_road_dependencies(overlay, camera, dependencies)
	if canal != null:
		for shore: PackedVector2Array in dependencies.get("water", []):
			_draw_canal_line(overlay, camera, shore, canal, Color("9cdfff"))
	var handles := _road_edit_handles(preview, points, canal)
	var junctions := _road_junctions(plan, road.id)
	for i in handles.size():
		var at := handles[i]
		if not at.is_finite() or camera.is_position_behind(at): continue
		if junctions.any(func(junction: Dictionary): return points[i].distance_squared_to(junction.point) < 0.01):
			continue
		var pixel := camera.unproject_position(at)
		var locked := canal == null and ((i == 0 and (road.has("road_join") or road.has("road_end_join"))) \
				or (i == points.size() - 1 and road.has("road_finish_join")))
		var focused: bool = i == _road_drag.get("index", _road_point_hover) or i == _corner_index
		var radius := 8.0 if focused else 6.0
		if not error.is_empty() and i == _road_drag.get("index", -1) and not dependencies.has("point") and not dependencies.has("passage"):
			_draw_overlay_marker(overlay, pixel, color, error)
		elif locked:
			overlay.draw_rect(Rect2(pixel - Vector2(5, 5), Vector2(10, 10)), OUTLINE, false, 2.0)
		else:
			overlay.draw_circle(pixel, radius + 2.0, Color("24312b"), true, -1.0, true)
			overlay.draw_circle(pixel, radius, color if focused else Color("e5efe7"), true, -1.0, true)


	for junction in junctions:
		_draw_junction_marker(overlay, camera, junction.point, SELECTED)


func _draw_junction_drag(overlay: Control, camera: Camera3D, plan: Resource) -> void:
	if plan != _road_drag.plan: return
	var junction: Dictionary = _road_drag.junction
	var moved: bool = _road_drag.points != _road_drag.original
	var host: Dictionary = _road_point_preview(_road_drag.road) if moved else _road_drag.road
	var at: Vector2 = _road_drag.points[_road_drag.index] if moved else junction.point
	var dependencies: Dictionary = _road_drag.get("dependencies", {})
	var error: String = dependencies.get("error", _road_drag.error)
	var color := SELECTED if error.is_empty() else Color("f18b78")
	if not _road_drag.error.is_empty():
		for i in range(1, host.points_m.size()):
			_segment(overlay, camera, host.points_m[i - 1], host.points_m[i], color)
	else:
		var profile := Site.Math.road_attachment_profile(host, plan.regions)
		_draw_road_line(overlay, camera, host, color, true, profile)
	if dependencies.has("branches"):
		_draw_road_dependencies(overlay, camera, dependencies, false)
	else:
		for id in [junction.source, junction.other]:
			var arm: Dictionary = plan.regions[plan.index_of(id)].duplicate(true)
			arm.points_m[0] = at
			if not Site.Math.path_error(arm.points_m, _site.extent).is_empty():
				continue
			_draw_road_line(overlay, camera, arm, color, true)
	_draw_junction_marker(overlay, camera, at, color, error)


func _draw_junction_marker(overlay: Control, camera: Camera3D, at: Vector2, color: Color, error := "") -> void:
	var world := _road_handle_position(at, null)
	if not world.is_finite() or camera.is_position_behind(world): return
	var pixel := camera.unproject_position(world)
	var r := 8.0
	var shape := PackedVector2Array([pixel + Vector2(0, -r), pixel + Vector2(r, 0),
		pixel + Vector2(0, r), pixel + Vector2(-r, 0), pixel + Vector2(0, -r)])
	overlay.draw_colored_polygon(shape.slice(0, 4), color)
	overlay.draw_polyline(shape, Color("24312b"), 2.0, true)
	var label := "Перекрёсток" if error.is_empty() else error
	var font := overlay.get_theme_default_font()
	var text_at := pixel + Vector2(13, 4)
	overlay.draw_string_outline(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, 3, Color("223134"))
	overlay.draw_string(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, color)


func _road_edit_handles(road: Dictionary, points: PackedVector2Array, canal: Path3D) -> PackedVector3Array:
	var handles := PackedVector3Array()
	if canal == null and road.get("road_structure", {}).get("span", false):
		var levels := _road_span_levels(road)
		if not levels.is_finite(): return handles
		var curve := Site.Math.road_curve(road)
		var length := curve.get_baked_length()
		if length <= 0.0: return handles
		for point in points:
			var at := point + _site.origin
			var height := lerpf(levels.x, levels.y, curve.get_closest_offset(point) / length)
			handles.append(Vector3(at.x, height + 0.12, at.y))
	else:
		var lifts: PackedFloat32Array = road.get("road_lift_m", PackedFloat32Array())
		for i in points.size():
			handles.append(_road_handle_position(points[i], canal, lifts[i] if i < lifts.size() else 0.0))
	return handles


func _road_handle_position(point: Vector2, canal: Path3D, lift := 0.0) -> Vector3:
	if canal == null: return _site.construction_global_surface(point) + Vector3.UP * (0.12 + lift)
	var at := point + _site.origin
	return Vector3(at.x, canal.to_global(canal.curve.get_point_position(0)).y + 0.98, at.y)


func _draw_canal_line(overlay: Control, camera: Camera3D, line: PackedVector2Array, canal: Path3D, color: Color) -> void:
	for index in range(1, line.size()):
		_water_level_segment(overlay, camera, _road_handle_position(line[index - 1], canal),
			_road_handle_position(line[index], canal), color)


func _draw_road_dependencies(overlay: Control, camera: Camera3D, preview: Dictionary, label_branches := true) -> void:
	if preview.has("passage"):
		_draw_road_passage(overlay, camera, preview.passage)
		return
	if preview.has("point"):
		var conflict := _site.global_surface(preview.point)
		if conflict.is_finite() and not camera.is_position_behind(conflict):
			_draw_overlay_marker(overlay, camera.unproject_position(conflict), Color("f18b78"), preview.error)
		return
	var branch_color := Color("9cdfff")
	var approach_color := Color("ffe2a0")
	for road: Dictionary in preview.get("branches", {}).values():
		var profile := Site.Math.road_attachment_profile(road, preview.regions)
		_draw_road_line(overlay, camera, road, branch_color, true, profile)
		if not label_branches or road.has("canal_bank"): continue
		var at := _site.global_surface(road.points_m[0])
		if at.is_finite() and not camera.is_position_behind(at):
			_draw_overlay_marker(overlay, camera.unproject_position(at), branch_color, "Примыкание")
	for marker: Dictionary in preview.get("markers", []):
		var point: Vector3 = marker.point
		if not point.is_finite() or camera.is_position_behind(point): continue
		var pixels := PackedVector2Array()
		for at: Vector3 in marker.get("line", []):
			if at.is_finite() and not camera.is_position_behind(at):
				pixels.append(camera.unproject_position(at + Vector3.UP * 0.12))
		if pixels.size() >= 2:
			overlay.draw_polyline(pixels, Color("24312b"), 5.0, true)
			overlay.draw_polyline(pixels, approach_color, 2.5, true)
		_draw_overlay_marker(overlay, camera.unproject_position(point), approach_color, marker.label)


func _hedge_click(point: Vector2) -> void:
	if not _site.dry(point).is_finite():
		_message("Поставьте точку на сухой земле.")
	elif _path_points.size() >= 32:
		_message("На линии 32 точки. Нажмите Enter, чтобы построить изгородь.")
	elif not _path_points.is_empty() and _path_points[-1].distance_to(point) < 0.75:
		_message("Между соседними точками нужно хотя бы 0,75 м.")
	else:
		_path_points.append(point)
		_message(INSTRUCTIONS.hedge)


func _commit_hedge() -> void:
	if _path_points.size() < 2:
		_message("Поставьте хотя бы две точки изгороди.")
		return
	var path := Site.Math.path_curve(_path_points)
	if path.get_baked_length() < 1.0 or path.get_baked_length() > HedgePath.MAX_LENGTH:
		_message("Длина изгороди должна быть от 1 до %d м." % int(HedgePath.MAX_LENGTH))
		return
	for point in path.get_baked_points():
		if not _site.dry(point).is_finite():
			_message("Проведите всю изгородь по сухой земле.")
			return
	var hedge := HedgePath.new()
	hedge.name = "ИзгородьПоКривой"
	hedge.position = _site.dry(_path_points[0])
	var axis := Curve3D.new()
	axis.resource_local_to_scene = true
	for index in _path_points.size():
		var handle := path.get_point_out(index)
		var tangent := _site.props.global_basis.inverse() * Vector3(handle.x, 0, handle.y)
		axis.add_point(_site.dry(_path_points[index]) - hedge.position, -tangent, tangent)
	if axis.get_baked_length() > HedgePath.MAX_LENGTH:
		hedge.free()
		_message("С учётом рельефа длина изгороди превышает %d м." % int(HedgePath.MAX_LENGTH))
		return
	hedge.curve = axis
	_commit_facade("Поставить изгородь", [{"parent": _site.props, "added": hedge}])
	close()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(hedge)
	EditorInterface.edit_node(hedge)


func _bridge_pier_mode_changed(enabled: bool) -> void:
	_bridge_is_pier = enabled
	if enabled and _bridge_pier_count == 0: _bridge_pier_count = 2
	_refresh_cards()
	_refresh_bridge_profile()
	_plugin.update_overlays()


func _bridge_bend_changed(value: float) -> void:
	_bridge_bend = value / 100.0
	_refresh_bridge_profile()
	_plugin.update_overlays()


func _bridge_rise_changed(value: float) -> void:
	_bridge_rise = value
	_refresh_bridge_profile()
	_plugin.update_overlays()


func _bridge_piers_changed(value: float) -> void:
	_bridge_pier_count = int(value)
	_refresh_bridge_profile()
	_plugin.update_overlays()


func _preview_bridge_piers() -> void:
	if _bridge_preview.has("stations") and not _bridge_preview.has("error"):
		_bridge_preview.merge(_site.bridge_piers(_bridge_preview, _bridge_pier_count))


func _select_bridge_rail(ray: Vector3, direction: Vector3, limit: float) -> void:
	var query := PhysicsRayQueryParameters3D.create(ray, ray + direction * limit)
	var hit := _site.props.get_world_3d().direct_space_state.intersect_ray(query)
	var bridge := hit.get("collider") as StaticBody3D
	if bridge != null and bridge.name == &"АрочныйНастил":
		bridge = bridge.get_parent() as StaticBody3D
	elif bridge != null and bridge.get_parent().name == &"BridgeSupports":
		bridge = bridge.get_parent().get_parent() as StaticBody3D
	if bridge == null or not _site.props.is_ancestor_of(bridge) or not bridge.has_meta(Site.Plot.BRIDGE_STYLE_META):
		_message("Shift + щелчок по настилу выбирает мост.")
		return
	_edit_picked_bridge(bridge)


func _edit_picked_bridge(bridge: StaticBody3D) -> void:
	_bridge_start.clear()
	_bridge_hover = {}
	_bridge_preview = {}
	_bridge_rail_target = bridge
	_bridge_edit_path = _site.props.get_path_to(bridge)
	_load_bridge_settings()
	_refresh_cards()
	_refresh_bridge_profile()


func _load_bridge_settings() -> void:
	var bridge := _bridge_rail_target
	_bridge_loaded_id = bridge.get_instance_id()
	var variant: String = bridge.get_meta(Site.Plot.BRIDGE_RAIL_META, "preset")
	_bridge_rail = maxi(0, BRIDGE_RAILS.find(variant))
	var profile: Dictionary = bridge.get_meta(Site.Plot.BRIDGE_PROFILE_META, {})
	_bridge_is_pier = profile.get("pier", false)
	_bridge_rise = profile.get("rise", 0.0)
	_bridge_pier_count = profile.get("piers", 0)
	_bridge_bend = profile.get("bend", 0.24)
	var style: String = bridge.get_meta(Site.Plot.BRIDGE_STYLE_META, "")
	var index := Site.BRIDGE_STYLES.find(style)
	if index >= 0: _choices.bridge = index


func _refresh_bridge_profile() -> void:
	var bridge := _bridge_rail_target
	if not is_instance_valid(bridge) or not bridge.is_inside_tree():
		_update_bridge_pointer(_bridge_pointer)
		return
	if not bridge.has_meta(Site.Plot.BRIDGE_PROFILE_META):
		_message("Выберите ограждение. Для выпуклого профиля поставьте мост по двум въездам.")
		return
	var axes: PackedVector2Array = bridge.get_meta(Site.Plot.BRIDGE_AXES_META)
	var links: Array = bridge.get_meta(Grade.BRIDGE_LINKS, [{}, {}])
	_bridge_preview = Grade.bridge_draft(_site, _site.read_plan().regions,
		{"point": axes[0], "link": links[0]}, {"point": axes[1], "link": links[1]}, _bridge_bend, _bridge_rise, null, _bridge_is_pier)
	_preview_bridge_piers()
	_message(_bridge_preview.get("error", "После настройки нажмите «Применить профиль»."))
	_plugin.update_overlays()


func _commit_bridge_profile() -> void:
	var bridge := _bridge_rail_target
	if not is_instance_valid(bridge) or not bridge.is_inside_tree(): return
	_refresh_bridge_profile()
	if _bridge_preview.has("error") or not _bridge_preview.has("stations"): return
	var style := int(_choices.get("bridge", 0))
	var fresh := _site.make_connected_bridge(_bridge_preview, style, _bridge_bend,
		{"rail": BRIDGE_RAILS[_bridge_rail], "piers": _bridge_preview.get("piers", [])})
	fresh.name = bridge.name
	fresh.set_meta(Grade.BRIDGE_LINKS, _bridge_preview.links)
	_commit_facade("Изменить профиль моста", [{"parent": bridge.get_parent(), "added": fresh, "removed": bridge}])
	_message("Профиль моста обновлён.")


func _bridge_rail_changed(index: int) -> void:
	_bridge_rail = index
	var bridge := _bridge_rail_target
	if not is_instance_valid(bridge) or not bridge.is_inside_tree(): return
	if bridge.has_meta(Site.Plot.BRIDGE_PROFILE_META):
		_refresh_bridge_profile()
		return
	var deck := bridge.get_node_or_null("DeckShape") as CollisionShape3D
	if deck == null or not deck.shape is BoxShape3D:
		_message("Чтобы изменить ограждение этого пролёта, повторно выберите его въезды.")
		return
	var fresh := bridge.duplicate() as StaticBody3D
	var style: String = bridge.get_meta(Site.Plot.BRIDGE_STYLE_META)
	var options := {"deck": bridge.get_meta(Site.Plot.BRIDGE_DECK_META, "preset"), "rail": BRIDGE_RAILS[index]}
	if not Site.Plot.style_street_bridge(fresh, style, 1.0, options):
		fresh.free()
		return
	_commit_facade("Изменить ограждение моста", [{"parent": bridge.get_parent(), "added": fresh, "removed": bridge}])
	_bridge_rail_target = fresh
	_message("Ограждение обновлено.")


func _update_bridge_pointer(point: Vector2, road_id := "") -> void:
	_bridge_pointer = point
	if is_instance_valid(_bridge_rail_target) and _bridge_rail_target.is_inside_tree(): return
	if not point.is_finite():
		_bridge_hover = {}
		_bridge_preview = {}
		return
	var plan := Site.Plan.read(_site.map)
	_bridge_hover = Grade.bridge_anchor(plan.regions if plan != null else [], point, road_id)
	if _bridge_start.is_empty():
		if _bridge_is_pier:
			var gate := Levels.quay_gate(_site, point)
			if not gate.is_empty():
				_bridge_hover = {"point": gate.point, "deck_y": float(gate.level.height) + Levels.QUAY_LIFT,
					"link": {"level": gate.level.id, "quay_gate": gate.gate.id}}
				_message("Вход причала привяжется к проходу набережной.")
		return
	_bridge_preview = Grade.bridge_draft(_site, plan.regions if plan != null else [],
		_bridge_start, _bridge_hover, _bridge_bend, _bridge_rise, null, _bridge_is_pier)
	_preview_bridge_piers()
	var status := _bridge_end_prompt()
	if _bridge_preview.has("stations") and not _bridge_preview.has("error"):
		var stations: Array = _bridge_preview.stations
		var start: Transform3D = stations[0]
		var end: Transform3D = stations[-1]
		var length: float = _bridge_preview.spacing * (stations.size() - 1)
		var grade := (end.origin.y - start.origin.y) / length * 100.0
		var entries: Array = _bridge_preview.links
		status = "%s → %s · %.1f м · уклон %+.1f%% · Щёлкните для применения" % [
			_bridge_entry_label(entries[0]), "Конец причала" if _bridge_is_pier else _bridge_entry_label(entries[1]), length, grade]
	_message(_bridge_preview.get("error", status))


func _bridge_end_prompt() -> String:
	return "Укажите конец причала в море · Esc отменяет." if _bridge_is_pier else "Поставьте второй въезд · Esc отменяет."


func _bridge_entry_label(link: Dictionary) -> String:
	if link.is_empty(): return "Грунт"
	if link.has("quay_gate"): return "Проход набережной"
	return "Торец дороги" if link.has("end") else "Боковой въезд"


func _bridge_click() -> void:
	if is_instance_valid(_bridge_rail_target) and _bridge_rail_target.is_inside_tree():
		_message("Примените профиль или нажмите Esc, чтобы поставить новый мост.")
		return
	if _bridge_hover.is_empty():
		_message("Щёлкните по дороге или сухой земле.")
		return
	if _bridge_start.is_empty():
		if _bridge_hover.link.is_empty() and not _site.crossing_floor(_bridge_hover.point).is_finite():
			_message("Для первого въезда нужна сухая опора.")
			return
		_bridge_start = _bridge_hover
		_message(_bridge_end_prompt())
		return
	if _bridge_preview.is_empty() or _bridge_preview.has("error"):
		_message(_bridge_preview.get("error", _bridge_end_prompt()))
		return
	var bridge := _site.make_connected_bridge(_bridge_preview, int(_choices.get("bridge", 0)), _bridge_bend,
		{"rail": BRIDGE_RAILS[_bridge_rail], "piers": _bridge_preview.get("piers", [])})
	bridge.set_meta(Grade.BRIDGE_LINKS, _bridge_preview.links)
	var previous := Grade.bridge_at_entries(_site, _bridge_preview.links)
	if previous != null: bridge.name = previous.name
	var pier := _bridge_is_pier
	var piers := _bridge_pier_count
	var action := "Поставить причал" if pier else ("Поставить мост" if previous == null else "Обновить мост")
	_commit_facade(action, [{"parent": _site.props, "added": bridge, "removed": previous}])
	_reset_pointer()
	_bridge_is_pier = pier
	if pier: _bridge_pier_count = piers
	_refresh_cards()
	_message("Причал готов." if pier else "Мост готов.")


func _selected_path_size() -> int:
	var plan := _site.read_plan()
	var index: int = plan.index_of(_path_existing)
	return plan.regions[index].points_m.size() if index >= 0 else 0


func _road_click(point: Vector2) -> void:
	var plan := _site.read_plan()
	var gate := Levels.quay_gate(_site, point) if _tool in ["road", "curve"] else {}
	point = gate.get("point", point)
	var endpoint := {}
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
		elif _tool in ["curve", "road"]:
			endpoint = _site.road_endpoint(plan.regions, point)
			if endpoint.get("occupied", false):
				_message("Этот конец уже соединён. Выберите свободный конец.")
				return
			if endpoint.is_empty():
				if _tool == "curve" and _separate_segment:
					_message("Щёлкните по свободному концу существующей улицы.")
					return
				_path_points.append(point)
				_path_radii.append(-1.0)
			elif _tool == "road" or _separate_segment or _road_span_toggle.button_pressed \
					or endpoint.road.has("wall_join") or _canal_bank_street(endpoint.road.id) \
					or (endpoint.end == 0 and endpoint.road.has("road_lift_m")):
				_path_points.append(endpoint.points[-1])
				_path_radii.append(-1.0)
				_path_join = {"host": endpoint.road.id, "end": endpoint.end}
				_choices[_tool] = _site.road_style(endpoint.road)
			else:
				_path_points = endpoint.points
				_path_radii = Site.Math.road_radii(endpoint.road)
				_path_lifts = _road_lifts(endpoint.road)
				_path_reversed = endpoint.end == 0
				if _path_reversed:
					_path_radii.reverse()
					_path_lifts.reverse()
				_path_existing = endpoint.road.id
				_road_wall_finish.select(_road_wall_finish.get_item_index(int(endpoint.road.get("road_structure", {}).get("finish", 2))))
				_path_join = endpoint.road.get("road_end_join", endpoint.road.get("road_join", {}))
				_choices[_tool] = _site.road_style(endpoint.road)
		else:
			_path_points.append(point)
			if _tool == "parallel": _path_radii.append(-1.0)
		if _tool == "curve" and _path_lifts.is_empty():
			_path_lifts.append(_road_lifts(endpoint.road)[0 if endpoint.end == 0 else -1] if not endpoint.is_empty() else 0.0)
		_refresh_cards()
		if _path_join.has("opposite"):
			_message("Проведите улицу с указанной стороны · Enter строит · Esc отменяет.")
		elif _tool == "ring":
			_message("Укажите радиус. Для стыка щёлкните по свободному концу улицы.")
		elif not gate.is_empty():
			_message("Начало на проходе набережной. Ведите дорогу к нижней точке на берегу.")
		else:
			_message("Поставьте конец · Esc отменяет." if _tool == "road" else "Добавьте точки · Enter строит · Esc отменяет.")
		return
	if gate.is_empty(): point = _snap_road_point(point)
	var span := _tool == "curve" and _road_span_toggle.button_pressed
	var finish := _road_finish_anchor(_pointer if _pointer.is_finite() else point, [_path_join.get("host", "")]) if _tool == "branch" or span else {}
	if span and finish.is_empty(): finish = _span_end_anchor(plan, point)
	if not finish.is_empty(): point = finish.point
	if _path_points[-1].distance_to(point) < 1.0:
		_message("Между соседними точками нужен хотя бы 1 м.")
		return
	if not finish.is_empty() and _path_points.size() < 32:
		var points := _path_points.duplicate()
		points.append(point)
		var structure := _road_span_structure() if span else {}
		_build_road(points, "", _path_join, false, _draft_road_radii(true),
			{"host": finish.host, "fraction": finish.fraction}, PackedFloat32Array(), structure)
	elif _tool == "road":
		_build_road(PackedVector2Array([_path_points[0], point]), "", _path_join.duplicate())
	else:
		if _path_points.size() == 32:
			_message("На линии 32 точки. Нажмите Enter, чтобы построить её.")
			return
		_path_radii = _draft_road_radii(true)
		_path_points.append(point)
		if _tool == "curve":
			_path_lifts.append(_road_lift_value.value if _road_lift_toggle.button_pressed else 0.0)
		_refresh_road_grade()
		_message("Продолжайте линию или нажмите Enter.")


func _span_end_anchor(plan: Resource, point: Vector2) -> Dictionary:
	var target := _site.road_endpoint(plan.regions, point)
	if target.is_empty() or target.get("occupied", false) or target.road.id == _path_join.get("host", ""): return {}
	return {"host": target.road.id, "fraction": float(target.end), "point": target.points[-1]}


func _road_finish_anchor(point: Vector2, exclude: Array) -> Dictionary:
	if not point.is_finite(): return {}
	var plan := _site.read_plan()
	var target := _road_at(plan, point, exclude)
	if target.is_empty() or target.has("support_placement_id"): return {}
	return Site.Math.road_branch_anchor(target, point)


func _editable_canal(id: String) -> Path3D:
	if id.is_empty(): return null
	for child in _site.props.get_children():
		var canal := child as Path3D
		if canal == null or not canal.has_meta(Canal.GUIDE) or not canal.has_meta(Watercourse.CUT): continue
		var bank := canal.get_node_or_null("Берега")
		if bank != null and bank.bank_road_ids.has(id): return canal
	return null


func _canal_guide(plan: Resource, canal: Path3D) -> Dictionary:
	var index: int = plan.index_of(canal.get_meta(Canal.GUIDE))
	return plan.regions[index].get("bank_guide", {}) if index >= 0 else {}


func _canal_bank_street(id: String) -> bool:
	if _editable_canal(id) != null: return true
	for child in _site.props.get_children():
		var bank := child.get_node_or_null("Берега")
		if bank != null and bank.has_method("owns_street") and bank.owns_street(id): return true
	return false


func _pick_room_edge(camera: Camera3D, pixel: Vector2, edges: Array) -> Dictionary:
	var eye := _room_props.to_local(camera.project_ray_origin(pixel))
	var ray := _room_props.global_basis.inverse() * camera.project_ray_normal(pixel)
	var from := Vector2(eye.x, eye.z)
	var to := from + Vector2(ray.x, ray.z) * camera.far
	var closest := {}
	var best := camera.far
	for wall: Dictionary in edges:
		var hit: Variant = Geometry2D.segment_intersects_segment(from, to, wall.a, wall.b)
		var distance := INF
		if hit is Vector2:
			distance = from.distance_to(hit) / Vector2(ray.x, ray.z).length()
			var y := eye.y + ray.y * distance - _room_floor_y()
			if y < 0.0 or y > _room_ceiling_y() + 0.13: continue
		elif from.distance_squared_to(to) < 0.001:
			if from.distance_to(Geometry2D.get_closest_point_to_segment(from, wall.a, wall.b)) <= 0.13 and ray.y < -0.0001:
				distance = (_room_floor_y() + _room_ceiling_y() - eye.y) / ray.y
		if distance >= 0.0 and distance < best:
			best = distance
			closest = wall
	return closest


func _select_room_window(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	var rooms := Rooms.read(_room_props)
	var edges := Rooms.exterior_edges(rooms, _room_level).filter(func(edge: Dictionary):
		return edge.a.distance_to(edge.b) >= 1.25 and Rooms.exterior_exit(rooms, edge).is_empty())
	_room_window_edge = _pick_room_edge(camera, event.position, edges)
	if not _room_window_edge.is_empty():
		var a: Vector2 = _room_window_edge.a
		var along := a.direction_to(_room_window_edge.b)
		var normal := along.orthogonal()
		var eye := _room_props.to_local(camera.project_ray_origin(event.position))
		var ray := _room_props.global_basis.inverse() * camera.project_ray_normal(event.position)
		var origin := Vector2(eye.x, eye.z)
		var direction := Vector2(ray.x, ray.z)
		var slope := normal.dot(direction)
		var at: Vector2 = (a + _room_window_edge.b) * 0.5 if is_zero_approx(slope) else origin + direction * (normal.dot(a - origin) / slope)
		_room_window_at = along.dot(at - a)
	_refresh_cards()
	_plugin.update_overlays()
	_message(INSTRUCTIONS.room_window)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _room_window_peers() -> Dictionary:
	var source: String = _scene.get_meta(Rooms.SOURCE_META, "")
	var path := EmberMapTransition.scene_path(source.get_slice("/", 0))
	if source.is_empty() or not ResourceLoader.exists(path, "PackedScene"): return {}
	var state := (load(path) as PackedScene).get_state()
	var peers := {}
	var house_path := ""
	for node in state.get_node_count():
		var node_path := str(state.get_node_path(node))
		for property in state.get_node_property_count(node):
			var name := state.get_node_property_name(node, property)
			if name == StringName("metadata/" + str(Site.HOUSE)):
				if state.get_node_property_value(node, property) == source.get_slice("/", 1): house_path = node_path + "/"
			elif not house_path.is_empty() and node_path.begins_with(house_path) and name == &"metadata/_ember_opening":
				var opening: Dictionary = state.get_node_property_value(node, property)
				var id: String = opening.get(Facade.Plot.WindowLight.LINK, "")
				if not id.is_empty(): peers[id] = str(state.get_node_name(node))
	return peers


func _room_window_cards() -> void:
	if _room_window_edge.is_empty(): return
	var edge := _room_window_edge
	var rooms := Rooms.read(_room_props)
	var saved := Rooms.room_window(rooms, edge)
	var span: float = edge.a.distance_to(edge.b)
	var opening: Dictionary = saved.get("opening", {})
	var profile: Dictionary = opening.get("daylight", {})
	var w: float = opening.get("width", minf(1.25, span - 0.55))
	var center: float = opening.get("center", clampf(_room_window_at, w * 0.5 + 0.25, span - w * 0.5 - 0.25))
	var fields := {
		"width": _numeric_card("Ширина окна", w, 0.65, span - 0.5, 0.05, "м"),
		"height": _numeric_card("Высота окна", opening.get("height", 1.1), 0.5, 1.8, 0.05, "м"),
		"bottom": _numeric_card("Подоконник", opening.get("bottom", 0.90), 0.45, 1.9, 0.05, "м"),
		"center": _numeric_card("От края стены", center, 0.3, span - 0.3, 0.05, "м"),
		"tilt": _numeric_card("Наклон луча вниз", profile.get("tilt", 39.0), 15, 62, 1, "°"),
		"yaw": _numeric_card("Поворот луча", profile.get("yaw", 0.0), -45, 45, 1, "°"),
		"energy": _numeric_card("Яркость из окна", profile.get("energy", 10.0), 0.0, 24.0, 0.1, ""),
		"spill": _numeric_card("Яркость на улице", profile.get("spill", 4.0), 0.0, 16.0, 0.1, "")
	}
	for key: String in fields: fields[key].name = "RoomWindow_" + key
	var peers := _room_window_peers()
	var ids := [""] + peers.keys()
	var peer := _choice_card("Связь со светом улицы", ["Без связи"] + peers.values(), maxi(0, ids.find(profile.get("peer", ""))))
	peer.name = "RoomWindowPeer"
	peer.tooltip_text = "У фасадного окна включи «Связать со светом комнаты» и сохрани наружную сцену."
	var apply := _button("Применить окно и свет", "WorkshopCardButton")
	apply.name = "ApplyRoomWindow"
	apply.pressed.connect(func():
		var options := {"grid": 1, "casing": true, "daylight": {"peer": ids[peer.selected],
			"side": 1.0 if Rooms.partition_owner(rooms, edge, 1.0) >= 0 else -1.0}}
		for key: String in fields:
			var field: SpinBox = fields[key]
			field.apply()
			var target: Dictionary = options if key in ["width", "height", "bottom", "center"] else options.daylight
			target[key] = field.value
		_write_room_window(edge, options))
	_cards.add_child(apply)
	if not saved.is_empty():
		var remove := _button("Убрать окно", "WorkshopCardButton")
		remove.pressed.connect(_write_room_window.bind(edge, {}))
		_cards.add_child(remove)


func _write_room_window(edge: Dictionary, opening: Dictionary) -> void:
	var exit := _room_props.get_node_or_null("Exit/Door") as MeshInstance3D
	if exit != null and edge.level == 0 and not opening.is_empty():
		var a: Vector2 = edge.a
		var along := a.direction_to(edge.b)
		var local_box: AABB = _room_props.global_transform.affine_inverse() * exit.global_transform * exit.get_aabb()
		var center := local_box.get_center()
		var delta := Vector2(center.x, center.z) - a
		var size := Vector2(local_box.size.x, local_box.size.z)
		var half_span := size.dot(along.abs()) * 0.5
		if absf(delta.dot(along.orthogonal())) <= size.dot(along.orthogonal().abs()) * 0.5 + 0.18:
			var door := Rect2(delta.dot(along) - half_span, local_box.position.y, half_span * 2.0, local_box.size.y)
			if Facade.opening_bounds(opening).intersects(door.grow(0.08)):
				_message("Окно перекрывает входную дверь. Сдвинь его по стене.")
				return
	var rooms := Rooms.read(_room_props)
	var room: Dictionary = rooms[edge.owners[0]]
	var old := Rooms.room_window(rooms, edge)
	var windows: Array = room.get("windows", [])
	windows.erase(old)
	if not opening.is_empty(): windows.append({"a": edge.a, "b": edge.b, "opening": opening})
	if windows.is_empty(): room.erase("windows")
	else: room.windows = windows
	if _commit_rooms("Изменить окно комнаты", rooms):
		_message("Окно и свет обновлены · Ctrl + Z отменяет.")


func _read_room_balconies() -> void:
	_room_balconies.clear()
	_room_hatches.clear()
	var source := str(_scene.get_meta(Rooms.SOURCE_META, ""))
	var outside := source.get_slice("/", 0)
	var house_id := source.get_slice("/", 1)
	var inside := Rooms.find_map(_scene).map_id
	var path := EmberMapTransition.scene_path(outside)
	if outside.is_empty() or house_id.is_empty() or not ResourceLoader.exists(path): return
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if scene == null: return
	var state := scene.get_state()
	for i in state.get_node_count():
		for j in state.get_node_property_count(i):
			var key := state.get_node_property_name(i, j)
			if key not in [&"metadata/_ember_basement_hatch", StringName("metadata/" + str(Site.BALCONY))]: continue
			var value: Dictionary = state.get_node_property_value(i, j)
			var hatch := key == &"metadata/_ember_basement_hatch"
			var link: Dictionary = value if hatch else value.get("link", {})
			if link.get("inside") != inside or link.get("outside") != outside or link.get("house") != house_id: continue
			var links := _room_hatches if hatch else _room_balconies
			links.append(link.merged({"title": "Люк во дворе" if hatch else str(state.get_node_name(i))}))
			break


func _select_room_balcony(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	var level := Rooms.BASEMENT if _tool == "room_basement_entry" else 1
	if _room_level == level:
		_room_balcony_edge = _pick_room_edge(camera, event.position, Rooms.exterior_edges(Rooms.read(_room_props), level))
		_read_room_balconies()
	_refresh_cards()
	_plugin.update_overlays()
	_message(INSTRUCTIONS[_tool])
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _room_balcony_cards() -> void:
	if _room_balcony_edge.is_empty(): return
	var rooms := Rooms.read(_room_props)
	var basement := _tool == "room_basement_entry"
	var key := Rooms.BASEMENT_EXIT_KEY if basement else "balcony_exit"
	var links := _room_hatches if basement else _room_balconies
	var saved := Rooms.exterior_exit(rooms, _room_balcony_edge)
	if not saved.is_empty():
		var remove := _button("Убрать выход из комнаты", "WorkshopCardButton", "Remove")
		remove.name = "UnlinkRoomBalcony"
		remove.pressed.connect(func():
			var current := Rooms.read(_room_props)
			current[_room_balcony_edge.owners[0]].erase(key)
			_commit_rooms("Убрать выход из комнаты", current))
		_cards.add_child(remove)
	if links.is_empty():
		var status := Label.new()
		status.text = "Поставь люк в режиме «Дом» и сохрани наружную сцену." if basement else "Подготовь дверь в инструменте «Балкон» и сохрани наружную сцену."
		_cards.add_child(status)
		return
	var labels: Array = links.map(func(link: Dictionary): return link.title)
	var choice := _choice_card("Выход", labels, maxi(0, links.find_custom(func(link: Dictionary): return link.id == saved.get("id", ""))))
	choice.name = "RoomBalconyChoice"
	var span: float = _room_balcony_edge.a.distance_to(_room_balcony_edge.b)
	var offset := _numeric_card("От начала стены", span * float(saved.get("station", 0.5)), 0.0, span, 0.025, "м")
	var apply := _button("Связать с люком" if basement else "Связать с балконом", "WorkshopCardButton", "CheckBox")
	apply.name = "LinkRoomBasement" if basement else "LinkRoomBalcony"
	apply.pressed.connect(func():
		offset.apply()
		var current := Rooms.read(_room_props)
		var link: Dictionary = links[choice.selected].duplicate()
		link.erase("title")
		link.merge({"a": _room_balcony_edge.a, "b": _room_balcony_edge.b, "station": offset.value / span})
		var owner: int = _room_balcony_edge.owners[0]
		if basement:
			for room: Dictionary in current: room.erase(key)
		current[owner][key] = link
		if _commit_rooms("Связать выход из комнаты", current):
			_message("Выход готов. Сохрани интерьер и проверь переход по F."))
	_cards.add_child(apply)


func _draw_room_balcony(overlay: Control, camera: Camera3D) -> void:
	if _room_balcony_edge.is_empty(): return
	var a: Vector2 = _room_balcony_edge.a
	var b: Vector2 = _room_balcony_edge.b
	_draw_grid_segment(overlay, camera, _room_wall_world(a, 0.025), _room_wall_world(b, 0.025), SELECTED, 2.5)


func _select_room_finish(camera: Camera3D, event: InputEvent) -> int:
	var rooms := Rooms.read(_room_props)
	_room_finish_hover = _pick_room_edge(camera, event.position, Rooms.partitions(rooms, _room_level)).duplicate()
	if not _room_finish_hover.is_empty():
		var eye := _room_props.to_local(camera.project_ray_origin(event.position))
		var a: Vector2 = _room_finish_hover.a
		var side := 1.0 if Rooms.partition_normal(_room_finish_hover).dot(Vector2(eye.x, eye.z) - a) >= 0.0 else -1.0
		_room_finish_hover.side = side
		_room_finish_hover.owner = Rooms.partition_owner(rooms, _room_finish_hover, side)
		if _room_finish_hover.owner < 0: _room_finish_hover.clear()
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	_room_finish_target = _room_finish_hover.duplicate()
	_refresh_cards()
	_message(INSTRUCTIONS.room_finish if _room_finish_target.is_empty() else "Выбери отделку выделенной стороны.")
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _room_finish_side_card() -> void:
	if _room_finish_target.is_empty(): return
	var owners: Array = _room_finish_target.owners
	var sides := _choice_card("Сторона стены", ["Комната %d" % (owners[0] + 1), "Комната %d" % (owners[1] + 1)],
		owners.find(_room_finish_target.owner))
	sides.name = "RoomFinishSide"
	sides.item_selected.connect(func(index: int):
		if owners[index] == _room_finish_target.owner: return
		_room_finish_target.owner = owners[index]
		_room_finish_target.side = -_room_finish_target.side
		_refresh_cards()
		_plugin.update_overlays())


func _draw_room_finish(overlay: Control, camera: Camera3D) -> void:
	var wall := _room_finish_target if not _room_finish_target.is_empty() else _room_finish_hover
	if wall.is_empty(): return
	var offset := Rooms.partition_normal(wall) * float(wall.side) * 0.105
	var a: Vector2 = wall.a + offset
	var b: Vector2 = wall.b + offset
	var corners := [_room_wall_world(a, 0.02), _room_wall_world(b, 0.02),
		_room_wall_world(b, _room_ceiling_y()), _room_wall_world(a, _room_ceiling_y())]
	for i in corners.size():
		_draw_grid_segment(overlay, camera, corners[i], corners[(i + 1) % corners.size()], SELECTED)


func _select_room_shelf(camera: Camera3D, event: InputEvent) -> int:
	var rooms := Rooms.read(_room_props)
	var walls := Rooms.mount_walls(rooms, _room_level)
	var wall := _pick_room_edge(camera, event.position, walls)
	_room_shelf_hover.clear()
	if not wall.is_empty():
		var eye := _room_props.to_local(camera.project_ray_origin(event.position))
		var ray := _room_props.global_basis.inverse() * camera.project_ray_normal(event.position)
		var normal := Rooms.partition_normal(wall)
		var a: Vector2 = wall.a
		var along := a.direction_to(wall.b)
		var camera_side := normal.dot(Vector2(eye.x, eye.z) - a)
		var side := 1.0 if camera_side >= 0.0 else -1.0
		var owner := Rooms.partition_owner(rooms, wall, side)
		if owner < 0:
			side = -side
			owner = Rooms.partition_owner(rooms, wall, side)
		var slope := normal.dot(Vector2(ray.x, ray.z))
		if owner >= 0 and not is_zero_approx(slope):
			var hit := eye - ray * (camera_side / slope)
			var station := along.dot(Vector2(hit.x, hit.z) - a)
			var height := hit.y - _room_floor_y()
			_room_shelf_hover = {"wall_at": a + along * snappedf(station, Rooms.WALL_GRID),
				"normal": normal * side, "height": snappedf(height, Rooms.WALL_GRID), "owner": owner, "wall": wall}
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _room_shelf_hover.is_empty():
		_message(INSTRUCTIONS.room_decor)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var at := _room_shelf_hover.duplicate()
	var owner: int = at.owner
	at.erase("owner")
	at.erase("wall")
	var selected := _selected_room_item(rooms)
	if _room_item_mode == "move" and not selected.is_empty():
		_write_room_shelf(rooms, selected.merged(at, true), owner, true)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	var items: Array = rooms[owner].get("wall_items", [])
	for index in items.size():
		var item: Dictionary = items[index]
		var delta: Vector2 = at.wall_at - item.wall_at
		if item.normal.dot(at.normal) > 0.999 and absf(item.normal.dot(delta)) < 0.005 \
				and delta.length() <= item.size.x * 0.5 + 0.08 and absf(item.height - at.height) <= item.size.y * 0.5 + 0.10:
			_room_index = owner
			_room_item_index = index
			_refresh_cards()
			_message("Деталь выбрана. Её настройки доступны внизу.")
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	at.tool = "room_decor"
	at = _apply_room_item_variant(at, int(_choices.get("room_decor", 0)))
	_write_room_shelf(rooms, at, owner, false)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _write_room_shelf(rooms: Array, item: Dictionary, owner: int, replace: bool) -> void:
	var branch := _room_props.get_node(NodePath(Rooms.NAME))
	var part := _room_wall_item_parent(branch, owner)
	var same_room := replace and owner == _room_index
	var walls := Rooms.mount_walls(rooms, int(rooms[owner].get("level", 0)))
	var error := Rooms.wall_item_error(rooms, owner, item, _room_item_index if same_room else -1, walls, _room_basement_depth)
	if not error.is_empty():
		_message(error)
		_refresh_cards()
		return
	var added := Rooms.make_wall_item(part, item)
	if added == null:
		_message("Модель настенной детали недоступна.")
		return
	var changes: Array[Dictionary] = []
	var old: Node3D
	if replace:
		var previous := _room_wall_item_parent(branch, _room_index)
		old = Rooms.find_wall_item(previous, _selected_room_item(rooms))
		if not same_room and old != null:
			changes.append({"parent": previous, "removed": old})
	var target: Array = rooms[owner].get("wall_items", [])
	var index := target.size()
	if same_room:
		if old != null: added.name = old.name
		index = _room_item_index
		target[index] = item
	else:
		if replace: rooms[_room_index].wall_items.remove_at(_room_item_index)
		target.append(item)
	rooms[owner].wall_items = target
	changes.append({"parent": part, "added": added, "removed": old if same_room else null})
	_room_index = owner
	_room_item_index = index
	_room_item_mode = ""
	_commit_facade("Изменить настенную деталь комнаты", changes,
		[{"node": branch, "key": Rooms.PLAN_META, "value": rooms}])
	_message("Деталь закреплена на стене выбранной комнаты.")


func _room_wall_item_parent(branch: Node, owner: int) -> Node3D:
	return branch.get_node(NodePath("Комната%d" % (owner + 1))) as Node3D


func _room_shelf_cards() -> void:
	var item := _selected_room_item(Rooms.read(_room_props))
	if item.is_empty(): return
	var height := _numeric_card("Высота центра", item.height, 0.1, _room_ceiling_y() - 0.08, 0.05, "м")
	height.name = "RoomShelfHeight"
	var apply := _button("Применить высоту", "WorkshopCardButton")
	apply.name = "RoomShelfApplyHeight"
	apply.pressed.connect(func():
		height.apply()
		var rooms := Rooms.read(_room_props)
		var current := _selected_room_item(rooms)
		if current.is_empty(): return
		current.height = height.value
		_write_room_shelf(rooms, current, _room_index, true))
	_cards.add_child(apply)
	var move := _button("Перенести", "WorkshopCardButton")
	move.name = "RoomShelfMove"
	move.pressed.connect(func():
		_room_item_mode = "move"
		_message("Щёлкни по стене на новом месте · Esc отменяет."))
	_cards.add_child(move)
	var remove := _button("Убрать", "WorkshopCardButton")
	remove.name = "RoomShelfRemove"
	remove.pressed.connect(func():
		var rooms := Rooms.read(_room_props)
		var selected := _selected_room_item(rooms)
		if selected.is_empty(): return
		var branch := _room_props.get_node(NodePath(Rooms.NAME))
		var part := _room_wall_item_parent(branch, _room_index)
		var removed := Rooms.find_wall_item(part, selected)
		var changes: Array[Dictionary] = []
		if removed != null: changes.append({"parent": part, "removed": removed})
		rooms[_room_index].wall_items.remove_at(_room_item_index)
		_room_item_index = -1
		_room_item_mode = ""
		_commit_facade("Убрать настенную деталь", changes,
			[{"node": branch, "key": Rooms.PLAN_META, "value": rooms}]))
	_cards.add_child(remove)
	var branch := _room_props.get_node(NodePath(Rooms.NAME))
	var mount := Rooms.find_wall_item(_room_wall_item_parent(branch, _room_index), item)
	var light := Facade.mount_light(mount) if mount != null else null
	if light != null:
		_light_cards(light, item.get("light", {}), false, func(settings: Dictionary):
			var rooms := Rooms.read(_room_props)
			var selected := _selected_room_item(rooms)
			if selected.is_empty(): return
			selected.light = settings
			_write_room_shelf(rooms, selected, _room_index, true))


func _draw_room_shelf(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var selected := _selected_room_item(rooms)
	var item := selected
	var color := SELECTED
	if not _room_shelf_hover.is_empty():
		var wall: Dictionary = _room_shelf_hover.wall
		var normal: Vector2 = _room_shelf_hover.normal
		var start: Vector2 = wall.a + normal * 0.104
		var along := start.direction_to(Vector2(wall.b) + normal * 0.104)
		var wall_height := _room_ceiling_y()
		var at := func(point: Vector2) -> Vector3: return _room_wall_world(start + along * point.x, point.y)
		_draw_build_grid(overlay, camera, Rect2(0, 0, Vector2(wall.a).distance_to(wall.b), wall_height),
			Rooms.WALL_GRID, at)
		item = _apply_room_item_variant(_room_shelf_hover.duplicate().merged({"tool": "room_decor"}), int(_choices.get("room_decor", 0)))
		if _room_item_mode == "move" and not selected.is_empty():
			item = selected.merged(_room_shelf_hover, true)
		var owner: int = _room_shelf_hover.owner
		var skip := _room_item_index if owner == _room_index and _room_item_mode == "move" else -1
		if not Rooms.wall_item_error(rooms, owner, item, skip, [wall], _room_basement_depth).is_empty():
			color = Color("f18b78")
	if item.is_empty(): return
	var n: Vector2 = item.normal
	var center: Vector2 = item.wall_at + n * 0.12
	var size := Rooms.item_size(item)
	var edge := Vector2(n.y, -n.x) * size.x * 0.5
	var top: float = item.height + size.y * 0.5
	var bottom: float = item.height - size.y * 0.5
	var corners := [_room_wall_world(center - edge, bottom), _room_wall_world(center + edge, bottom),
		_room_wall_world(center + edge, top), _room_wall_world(center - edge, top)]
	for index in corners.size():
		_draw_grid_segment(overlay, camera, corners[index], corners[(index + 1) % corners.size()], color)


func _select_room_passage(camera: Camera3D, event: InputEvent) -> int:
	_room_passage_hover = _pick_room_edge(camera, event.position, Rooms.shared_walls(Rooms.read(_room_props), _room_level))
	if event is InputEventMouseMotion:
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	_room_passage_wall = _room_passage_hover.duplicate()
	_reload_room_passage()
	_refresh_cards()
	_message("Выставь ширину и положение, затем нажми «Применить проход»." if not _room_passage_wall.is_empty() else INSTRUCTIONS.room_passage)
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _reload_room_passage() -> void:
	_room_passage_draft.clear()
	if _room_passage_wall.is_empty(): return
	var rooms := Rooms.read(_room_props)
	var current := Rooms.shared_walls(rooms, _room_level)
	var index := current.find_custom(func(edge: Dictionary):
		return edge.owners == _room_passage_wall.owners and edge.a.is_equal_approx(_room_passage_wall.a) and edge.b.is_equal_approx(_room_passage_wall.b))
	if index < 0:
		_room_passage_wall.clear()
		return
	_room_passage_draft = Rooms.passage_options(rooms, current[index])


func _room_passage_cards() -> void:
	if _room_passage_wall.is_empty(): return
	var length: float = _room_passage_wall.a.distance_to(_room_passage_wall.b)
	var center := _numeric_card("От начала стены", _room_passage_draft.center, 0.0, length, 0.01, "м")
	center.name = "RoomPassageCenter"
	var width := _numeric_card("Ширина прохода", _room_passage_draft.width,
		Rooms.MIN_PASSAGE_WIDTH, minf(Rooms.MAX_PASSAGE_WIDTH, length - 0.5), 0.01, "м")
	width.name = "RoomPassageWidth"
	var door := _choice_card("Заполнение", Rooms.DOOR_VARIANTS, int(_room_passage_draft.door))
	door.name = "RoomPassageDoor"
	var swing := _choice_card("Куда открывается", ["В сторону первой комнаты", "В сторону второй комнаты"],
		int(_room_passage_draft.swing))
	swing.name = "RoomPassageSwing"
	# Match the labels to the actual room on each side, regardless of winding.
	var points := Rooms.outline(Rooms.read(_room_props)[_room_passage_wall.owners[0]])
	var a: Vector2 = _room_passage_wall.a
	var b: Vector2 = _room_passage_wall.b
	var side := a.direction_to(b).orthogonal()
	var negative := Geometry2D.is_point_in_polygon((a + b) * 0.5 - side * 0.03, points)
	var toward: int = _room_passage_wall.owners[0 if negative else 1] + 1
	var away: int = _room_passage_wall.owners[1 if negative else 0] + 1
	swing.set_item_text(0, "В комнату %d" % toward)
	swing.set_item_text(1, "В комнату %d" % away)
	swing.get_parent().visible = door.selected > 0
	var update_door := func(_value: int):
		_room_passage_draft.door = door.selected
		_room_passage_draft.swing = swing.selected
		swing.get_parent().visible = door.selected > 0
		var error := Rooms.passage_error(Rooms.read(_room_props), _room_passage_wall, _room_passage_draft)
		_message("Дуга на полу показывает, куда откроется дверь." if error.is_empty() else error)
		_plugin.update_overlays()
	door.item_selected.connect(update_door)
	swing.item_selected.connect(update_door)
	for control in [center, width]:
		control.value_changed.connect(func(_value: float):
			_room_passage_draft.center = center.value
			_room_passage_draft.width = width.value
			var error := Rooms.passage_error(Rooms.read(_room_props), _room_passage_wall, _room_passage_draft)
			_message("Контур проёма показан на стене." if error.is_empty() else error)
			_plugin.update_overlays())
	var apply := _button("Применить проход", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyRoomPassage"
	apply.pressed.connect(func():
		var options := _room_passage_draft.duplicate()
		for field: SpinBox in [center, width]:
			var raw := field.get_line_edit().text.trim_suffix("м").strip_edges().replace(",", ".")
			if not raw.is_valid_float():
				_message("Введите положение и ширину в метрах.")
				return
			var value := raw.to_float()
			if not is_finite(value) or value < field.min_value - 0.001 or value > field.max_value + 0.001:
				_message("Значение выходит за пределы выбранной стены.")
				return
			options["center" if field == center else "width"] = value
		var rooms := Rooms.read(_room_props)
		var error := Rooms.set_passage(rooms, _room_passage_wall, options)
		if not error.is_empty():
			_message(error)
			return
		if _commit_rooms("Настроить проход", rooms): _message("Проход обновлён · Ctrl + Z отменяет."))
	_cards.add_child(apply)


func _draw_room_passage(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var wall := _room_passage_wall if not _room_passage_wall.is_empty() else _room_passage_hover
	if wall.is_empty(): return
	var options := _room_passage_draft if not _room_passage_draft.is_empty() else Rooms.passage_options(rooms, wall)
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var heading := a.direction_to(b)
	var length := a.distance_to(b)
	var face := heading.orthogonal() * 0.105
	var cam := _room_props.to_local(camera.global_position)
	if face.dot(Vector2(cam.x, cam.z) - a) < 0.0: face = -face
	a += face
	var color := SELECTED if Rooms.passage_error(rooms, wall, options).is_empty() else Color("f18b78")
	var wall_at := func(point: Vector2) -> Vector3: return _room_wall_world(a + heading * point.x, point.y)
	_draw_build_grid(overlay, camera, Rect2(0, 0, length, _room_ceiling_y()), BUILD_GRID_FINE, wall_at)
	var first := a + heading * (float(options.center) - float(options.width) * 0.5)
	var last := first + heading * float(options.width)
	var points := [_room_wall_world(first, 0.02), _room_wall_world(first, options.height),
		_room_wall_world(last, options.height), _room_wall_world(last, 0.02)]
	for i in points.size():
		_draw_grid_segment(overlay, camera, points[i], points[(i + 1) % points.size()], color, 2.6)
	_draw_wall_handle(overlay, camera, _room_wall_world(a, _room_ceiling_y() + 0.10), OUTLINE)
	var sweep := Rooms.door_sweep(wall, options)
	for i in sweep.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(sweep[i], 0.04),
			_room_wall_world(sweep[(i + 1) % sweep.size()], 0.04), color, 2.0)


func _room_wall_plane(camera: Camera3D, pixel: Vector2, height: float) -> Vector2:
	var start := _room_props.to_local(camera.project_ray_origin(pixel))
	var direction := _room_props.global_basis.inverse() * camera.project_ray_normal(pixel)
	if absf(direction.y) < 0.0001: return Vector2.INF
	var t := (height + _room_floor_y() - start.y) / direction.y
	var at := start + direction * t
	return Vector2(at.x, at.z) if t >= 0.0 else Vector2.INF


func _room_wall_handles(camera: Camera3D, pixel: Vector2) -> Dictionary:
	var candidates := Rooms.shared_walls(Rooms.read(_room_props), _room_level)
	var handles := PackedVector3Array()
	for wall: Dictionary in candidates:
		handles.append(_room_wall_world((wall.a + wall.b) * 0.5, _room_ceiling_y() + 0.13))
	var index := _point_handle_at(camera, handles, pixel)
	return candidates[index] if index >= 0 else {}


func _room_wall_world(point: Vector2, height: float) -> Vector3:
	return _room_props.to_global(Vector3(point.x, height + _room_floor_y(), point.y))


func _room_wall_input(camera: Camera3D, event: InputEvent) -> int:
	var passthrough := EditorPlugin.AFTER_GUI_INPUT_PASS
	var stop := EditorPlugin.AFTER_GUI_INPUT_STOP
	_camera = camera
	if event is InputEventKey and event.pressed and not event.echo and not _room_wall_drag.is_empty():
		if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
			_room_wall_drag.clear()
			_plugin.update_overlays()
			return stop if event.keycode == KEY_ESCAPE else passthrough
	if not event is InputEventMouse: return passthrough
	if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_room_wall_drag.clear()
		_plugin.update_overlays()
		return passthrough
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var wall := _room_wall_handles(camera, event.position)
			if wall.is_empty(): return passthrough
			var start := _room_wall_plane(camera, event.position, _room_ceiling_y() + 0.13)
			if not start.is_finite(): return passthrough
			_room_wall_drag = {"wall": wall, "start": start, "offset": 0.0, "preview": {}}
			_plugin.update_overlays()
			return stop
		if _room_wall_drag.is_empty(): return passthrough
		_preview_room_wall(camera, event.position)
		var draft: Dictionary = _room_wall_drag.preview
		_room_wall_drag.clear()
		if draft.has("rooms") and _commit_rooms("Сдвинуть общую стену", draft.rooms):
			_message("Общая стена сдвинута. Ctrl + Z отменяет обе комнаты сразу.")
		_plugin.update_overlays()
		return stop
	if event is InputEventMouseMotion and not _room_wall_drag.is_empty():
		_preview_room_wall(camera, event.position)
		return stop
	return passthrough


func _preview_room_wall(camera: Camera3D, pixel: Vector2) -> void:
	var point := _room_wall_plane(camera, pixel, _room_ceiling_y() + 0.13)
	var wall: Dictionary = _room_wall_drag.wall
	var a: Vector2 = wall.a
	var normal := a.direction_to(wall.b).orthogonal()
	var offset := snappedf(normal.dot(point - _room_wall_drag.start), BUILD_GRID_FINE) if point.is_finite() else 0.0
	if is_equal_approx(offset, float(_room_wall_drag.offset)): return
	var fixed: Array[Vector2] = []
	if _room_level == 0: fixed = _room_entries()
	var keep_perimeter := _room_props.has_meta(Rooms.SHELL_META)
	var preview := Rooms.shift_shared_wall(Rooms.read(_room_props), wall, offset, fixed, keep_perimeter) if offset != 0.0 else {}
	_room_wall_drag.offset = offset
	_room_wall_drag.preview = preview
	_message(preview.get("error", "Сдвиг %.2f м · Отпусти, чтобы применить." % offset))
	_plugin.update_overlays()


func _draw_room_walls(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var height := _room_ceiling_y() + 0.13
	for wall: Dictionary in Rooms.shared_walls(rooms, _room_level):
		var from := _room_wall_world(wall.a, height)
		var to := _room_wall_world(wall.b, height)
		_draw_grid_segment(overlay, camera, from, to, OUTLINE, 2.0)
		_draw_wall_handle(overlay, camera, (from + to) * 0.5, OUTLINE)
	if _room_wall_drag.is_empty(): return
	var draft: Dictionary = _room_wall_drag.preview
	var color := Color("f18b78") if draft.has("error") else SELECTED
	for outline: PackedVector2Array in draft.get("outlines", {}).values():
		for i in outline.size():
			var a := _room_wall_world(outline[i], 0.04)
			var b := _room_wall_world(outline[(i + 1) % outline.size()], 0.04)
			_draw_grid_segment(overlay, camera, a, b, color, 1.6)
	if is_zero_approx(float(_room_wall_drag.offset)): return
	var wall: Dictionary = _room_wall_drag.wall
	var a: Vector2 = wall.a
	var b: Vector2 = wall.b
	var delta := a.direction_to(b).orthogonal() * float(_room_wall_drag.offset)
	var from := _room_wall_world(draft.get("a", a + delta), height)
	var to := _room_wall_world(draft.get("b", b + delta), height)
	_draw_grid_segment(overlay, camera, from, to, color, 3.2)
	_draw_wall_handle(overlay, camera, (from + to) * 0.5, color)
	if not draft.has("rooms"): return
	var moved: Dictionary = draft.wall
	var options := Rooms.passage_options(draft.rooms, moved)
	var direction: Vector2 = moved.a.direction_to(moved.b)
	var first: Vector2 = moved.a + direction * (float(options.center) - float(options.width) * 0.5)
	var last := first + direction * float(options.width)
	var door_height: float = options.height
	_draw_grid_segment(overlay, camera, _room_wall_world(first, 0.025), _room_wall_world(first, door_height), color, 2.0)
	_draw_grid_segment(overlay, camera, _room_wall_world(first, door_height), _room_wall_world(last, door_height), color, 2.0)
	_draw_grid_segment(overlay, camera, _room_wall_world(last, door_height), _room_wall_world(last, 0.025), color, 2.0)


func _room_storeys() -> PackedFloat32Array:
	return _room_props.get_meta(Rooms.SHELL_STOREYS_META, PackedFloat32Array())


func _room_level_y(level: int) -> float:
	return Rooms.level_height(level, _room_basement_depth, _room_storeys())


func _room_floor_y() -> float:
	return _room_level_y(_room_level)


func _room_ceiling_y() -> float:
	if _room_level == 0 and _room_props.has_meta(Rooms.SHELL_HEIGHT_META):
		return _room_props.get_meta(Rooms.SHELL_HEIGHT_META)
	return Rooms.room_height(_room_level, _room_basement_depth, _room_storeys())


func _room_stair_level() -> int:
	return _room_level - 1 if _room_stair_down else _room_level


func _room_stair_pick_level() -> int:
	if not _room_stair_start.is_finite(): return _room_level
	return _room_level + (-1 if _room_stair_down else 1)


func _room_saved_stair() -> Dictionary:
	var level := _room_stair_level()
	if level == 0: return Rooms.read_stair(_room_props)
	return Rooms.basement_stair(Rooms.read_basement(_room_props), level)


func _room_stair_commit(action: String, rooms: Array, stair: Dictionary) -> bool:
	var level := _room_stair_level()
	if level == 0: return _commit_rooms(action, rooms, stair)
	var basement := Rooms.read_basement(_room_props)
	if level == Rooms.BASEMENT:
		if stair.is_empty(): basement.erase("stair")
		else: basement.stair = stair
	else:
		var stairs: Dictionary = basement.get("stairs", {})
		if stair.is_empty(): stairs.erase(level)
		else: stairs[level] = stair
		basement.stairs = stairs
	return _commit_rooms(action, rooms, null, basement)


func _clear_room_slice() -> void:
	for mesh in _room_hidden_meshes:
		if is_instance_valid(mesh) and mesh.is_inside_tree():
			RenderingServer.instance_set_visible(mesh.get_instance(), mesh.is_visible_in_tree())
	_room_hidden_meshes.clear()


func _sync_room_slice() -> void:
	_clear_room_slice()
	if _tool == "select_inside": return
	var level := _room_stair_pick_level() if _tool == "room_stair" and _room_stair_down else _room_level
	var branch := _room_props.get_node_or_null(NodePath(Rooms.NAME)) as Node3D
	if _room_props.has_meta(Rooms.SHELL_META):
		for part in _room_props.get_children():
			if part.has_meta(Facade.WALL_SECTION) or part.has_node("Wall") or part.name in [&"Крыша", &"PlotRoof"]:
				for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
					_hide_room_mesh(mesh)
		if level < 1:
			var terrace := _room_props.get_node_or_null("PlotFloor2")
			if terrace != null:
				for mesh: VisualInstance3D in terrace.find_children("*", "VisualInstance3D", true, false):
					_hide_room_mesh(mesh)
		if branch != null:
			for ceiling: VisualInstance3D in branch.find_children("Потолок*", "VisualInstance3D", true, false):
				_hide_room_mesh(ceiling)
	if level >= 0 and (not _room_props.has_meta(Rooms.SHELL_META) or _room_props.get_meta(Rooms.SHELL_FLOORS_META, 1) < 2): return
	var parts: Array[Node3D] = []
	if branch != null:
		parts = Rooms.BasementView.upper_parts(branch, _room_level_y(level))
	else:
		var exit := _room_props.get_node_or_null("Exit") as Node3D
		if exit != null: parts.append(exit)
	for part in parts:
		for mesh: VisualInstance3D in part.find_children("*", "VisualInstance3D", true, false):
			_hide_room_mesh(mesh)


func _hide_room_mesh(mesh: VisualInstance3D) -> void:
	if mesh in _room_hidden_meshes: return
	# Viewport visibility leaves the saved meshes and collision untouched.
	RenderingServer.instance_set_visible(mesh.get_instance(), false)
	_room_hidden_meshes.append(mesh)


func _select_room_level(level: int) -> void:
	_room_level = level
	_room_stair_down = level == 1
	_reset_pointer()
	_room_stair_width = _room_saved_stair().get("width", 1.5)
	_sync_room_slice()
	_refresh_cards()
	_message(INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _room_level_controls() -> void:
	var lowest := mini(Rooms.BASEMENT, Rooms.lowest_level(Rooms.read(_room_props)))
	var embedded := _room_props.has_meta(Rooms.SHELL_META)
	var values := [0, 1]
	if embedded and _room_props.get_meta(Rooms.SHELL_FLOORS_META, 1) < 2: values = [0]
	if not embedded or Rooms.lowest_level(Rooms.read(_room_props)) < 0:
		for level in range(Rooms.BASEMENT, mini(lowest, _room_level) - 1, -1): values.append(level)
	var labels := values.map(func(level: int): return Rooms.level_label(level))
	var levels := _choice_card("Этаж", labels, values.find(_room_level))
	levels.name = "RoomLevel"
	levels.item_selected.connect(func(index: int): _select_room_level(values[index]))
	if embedded and _tool in ["room", "room_contour", "room_stair"]: _house_mesh_card(_room_props)
	if _tool in ["room", "room_contour"]:
		var add := _button("Строить этаж ниже", "WorkshopCardButton", "MoveDown")
		add.name = "AddLowerRoomLevel"
		add.disabled = embedded or _room_level < lowest
		add.pressed.connect(func():
			var rooms := Rooms.read(_room_props)
			_select_room_level(Rooms.lowest_level(rooms) - 1)
			_message("Разметь первую комнату на этом этаже, затем соедини его лестницей."))
		_cards.add_child(add)
		if _room_level < 0: _room_depth_cards()
	if _tool != "room_stair": return
	var directions := _choice_card("Направление", ["Вверх", "Вниз"], int(_room_stair_down))
	directions.name = "RoomStairDirection"
	directions.set_item_disabled(0, _room_level == 1)
	directions.item_selected.connect(func(index: int):
		_room_stair_down = index == 1
		_room_stair_start = Vector2.INF
		_room_stair_width = _room_saved_stair().get("width", 1.5)
		_sync_room_slice()
		_refresh_cards()
		_message(INSTRUCTIONS.room_stair)
		_plugin.update_overlays())
	var saved := _room_saved_stair()
	var width := _numeric_card("Ширина марша", _room_stair_width, 1.25, 2.5, 0.25, "м")
	width.name = "RoomStairWidth"
	width.value_changed.connect(func(value: float):
		_room_stair_width = value
		_plugin.update_overlays())
	if saved.is_empty(): return
	var resize := _button("Применить ширину", "WorkshopCardButton", "CheckBox")
	resize.pressed.connect(func():
		var raw := width.get_line_edit().text.trim_suffix("м").strip_edges().replace(",", ".")
		if not raw.is_valid_float() or not is_finite(raw.to_float()):
			_message("Введи ширину марша числом в метрах.")
			return
		_room_stair_width = raw.to_float()
		_save_room_stair(saved.a, saved.b))
	_cards.add_child(resize)
	_room_stair_guard_cards(saved)
	var remove := _button("Убрать лестницу", "WorkshopCardButton", "Remove")
	remove.name = "RemoveRoomStair"
	remove.pressed.connect(func():
		if _room_stair_commit("Убрать лестницу и закрыть проём", Rooms.read(_room_props), {}):
			_room_stair_start = Vector2.INF
			_message("Лестница убрана. Перекрытие восстановлено."))
	_cards.add_child(remove)


func _room_depth_cards() -> void:
	var depth := _numeric_card("Высота подземного этажа", _room_basement_depth, Rooms.STOREY_HEIGHT, Rooms.BASEMENT_MAX_DEPTH, 0.05, "м")
	depth.name = "RoomBasementDepth"
	depth.tooltip_text = "Общая высота всех подземных этажей от пола до пола."
	var apply := _button("Применить высоту", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyRoomBasementDepth"
	apply.pressed.connect(func():
		var raw := depth.get_line_edit().text.trim_suffix("м").strip_edges().replace(",", ".")
		if not raw.is_valid_float() or not is_finite(raw.to_float()):
			_message("Введи высоту подземного этажа в метрах.")
			return
		var value := raw.to_float()
		if is_equal_approx(value, _room_basement_depth): return
		var basement := Rooms.read_basement(_room_props)
		basement.depth = value
		if _commit_rooms("Изменить высоту подземных этажей", Rooms.read(_room_props), null, basement):
			_message("Высота подземных этажей %.2f м." % value))
	_cards.add_child(apply)


func _room_stair_guard_cards(saved: Dictionary) -> void:
	var edge := _choice_card("Край проёма", Rooms.STAIR_GUARD_EDGES, maxi(0, _room_guard_edge))
	edge.name = "StairGuardEdge"
	var styles := Rooms.stair_guard_styles(saved)
	var style := _choice_card("Ограждение", Rooms.STAIR_GUARD_STYLES, styles[edge.selected])
	style.name = "StairGuardStyle"
	_room_guard_edge = edge.selected
	edge.item_selected.connect(func(index: int):
		_room_guard_edge = index
		style.select(styles[index])
		_plugin.update_overlays())
	var apply := _button("Применить ограждение", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyStairGuard"
	apply.pressed.connect(func():
		if styles[edge.selected] == style.selected: return
		styles[edge.selected] = style.selected
		if _room_stair_commit("Изменить ограждение лестницы", Rooms.read(_room_props), saved.merged({"guard_styles": styles}, true)):
			_message("Ограждение обновлено · Ctrl + Z отменяет."))
	_cards.add_child(apply)


func _save_room_stair(a: Vector2, b: Vector2) -> void:
	var rooms := Rooms.read(_room_props)
	var width := _room_stair_width
	var next := _room_saved_stair().merged({"a": a, "b": b, "width": width}, true)
	if _room_stair_commit("Соединить этажи лестницей", rooms, next):
		_room_stair_start = Vector2.INF
		_sync_room_slice()
		_message("Лестница соединяет этажи. Проём и ограждение построены.")
	_plugin.update_overlays()


func _room_stair_entry_error(profile: Dictionary) -> String:
	if not profile.has("bottom"): return ""
	if profile.level < Rooms.BASEMENT: return ""
	var area: PackedVector2Array = profile.top if profile.level == Rooms.BASEMENT else profile.bottom
	for entry in _room_entries():
		if Geometry2D.is_point_in_polygon(entry, area):
			return "Лестница перекрывает вход или выход из интерьера."
	return ""


func _room_entries() -> Array[Vector2]:
	var entries: Array[Vector2] = []
	if _room_props.has_meta(Rooms.SHELL_ENTRY_META):
		entries.append(_room_props.get_meta(Rooms.SHELL_ENTRY_META))
		return entries
	var map := Rooms.find_map(_scene)
	if map == null: return entries
	for path in ["Regions/Entry", "Props/Exit/Interact"]:
		var marker := map.get_node_or_null(path) as Node3D
		if marker == null: continue
		var local := _room_props.to_local(marker.global_position)
		entries.append(Vector2(local.x, local.z))
	return entries


func _room_stair_end(raw: Vector2) -> Vector2:
	var at := raw.snapped(Vector2.ONE * BUILD_GRID_FINE)
	var delta := at - _room_stair_start
	if absf(delta.x) >= absf(delta.y): at.y = _room_stair_start.y
	else: at.x = _room_stair_start.x
	return at


func _draw_room_stair(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var saved := _room_saved_stair()
	var a: Vector2 = saved.get("a", Vector2.INF)
	var b: Vector2 = saved.get("b", Vector2.INF)
	var width := _room_stair_width
	if _room_stair_start.is_finite():
		var target := _room_stair_end(_room_pointer) if _room_pointer.is_finite() else _room_stair_start
		a = target if _room_stair_down else _room_stair_start
		b = _room_stair_start if _room_stair_down else target
		if a.is_equal_approx(b):
			_draw_wall_handle(overlay, camera, _room_wall_world(_room_stair_start, 0.035), OUTLINE)
			return
	if not a.is_finite(): return
	var lower := _room_stair_level()
	var base := _room_level_y(lower) - _room_floor_y()
	var upper_y := _room_level_y(lower + 1)
	var floor := _room_wall_world(a, base + 0.035)
	_draw_wall_handle(overlay, camera, floor, OUTLINE)
	if not b.is_finite() or a.is_equal_approx(b): return
	var profile := Rooms.stair_profile(rooms, a, b, width, lower, _room_basement_depth, _room_storeys())
	var color := Color("f18b78") if profile.has("error") or not _room_stair_entry_error(profile).is_empty() else SELECTED
	var stripe := Rooms.stair_strip(a, b, a.direction_to(b).orthogonal() * (width * 0.5 + 0.1))
	for i in stripe.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(stripe[i], base + 0.035),
			_room_wall_world(stripe[(i + 1) % stripe.size()], base + 0.035), color, 1.6)
	var upper := _room_wall_world(b, upper_y - _room_floor_y() + 0.035)
	_draw_grid_segment(overlay, camera, floor, upper, color, 3.0)
	_draw_wall_handle(overlay, camera, upper, color)
	if _room_guard_edge >= 0 and not _room_stair_start.is_finite() and not saved.is_empty():
		var forward := a.direction_to(b)
		var basis := Basis(Vector3.UP, atan2(forward.x, forward.y))
		var run: Array = Rooms.stair_guard_runs(float(saved.width) * 0.5, a.distance_to(b))[_room_guard_edge]
		var origin := Vector3(a.x, upper_y + 0.04, a.y)
		var first := _room_props.to_global(origin + basis * Vector3(run[0].x, 0.0, run[0].y))
		var last := _room_props.to_global(origin + basis * Vector3(run[1].x, 0.0, run[1].y))
		_draw_grid_segment(overlay, camera, first, last, SELECTED, 3.4)


func _room_input(camera: Camera3D, event: InputEvent, ray: Vector3, direction: Vector3) -> int:
	var start := _room_props.to_local(ray)
	var line := _room_props.global_basis.inverse() * direction
	var level := _room_floor_y()
	if _tool == "room_stair":
		level = _room_level_y(_room_stair_pick_level())
	elif _tool == "pendant":
		level += _room_ceiling_y()
	var distance := (level - start.y) / line.y if not is_zero_approx(line.y) else INF
	if distance < 0.0 or distance > camera.far:
		_room_pointer = Vector2.INF
	else:
		var at := start + line * distance
		_room_pointer = Vector2(at.x, at.z)
	if _tool == "room_split":
		_room_split_preview = _room_split_target(Rooms.read(_room_props), _room_pointer)
	elif _tool == "room_template":
		_update_room_template_preview()
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _tool == "room_furnish_plan":
		var hit := _hit_furnish_ghost(ray, direction)
		if not hit.is_empty():
			_open_furnish_picker(hit)
			return EditorPlugin.AFTER_GUI_INPUT_STOP
	if _room_pointer.is_finite():
		if _tool in ["furnish", "pendant"]: _room_item_click(camera, event.position, _room_pointer)
		else: _room_click(_room_pointer)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _room_split_target(rooms: Array, raw: Vector2) -> Dictionary:
	if not raw.is_finite(): return {}
	var index := _room_index if _room_first.is_finite() else Rooms.room_at(rooms, raw, _room_level)
	if index < 0:
		for i in rooms.size():
			if int(rooms[i].get("level", 0)) != _room_level or Rooms.is_platform(rooms[i]): continue
			if _room_split_point(Rooms.outline(rooms[i]), raw).is_finite():
				index = i
				break
	if index < 0 or index >= rooms.size() or Rooms.is_platform(rooms[index]): return {}
	var point := _room_split_point(Rooms.outline(rooms[index]), raw)
	if not point.is_finite(): return {}
	if not _room_first.is_finite(): return {"point": point, "index": index}
	if _room_props.has_node("Комнаты/Комната%d/ЛюкВПодвал" % (index + 1)):
		return {"point": point, "error": "Сохрани комнату с люком для доступа в подвал."}
	var fixed: Array[Vector2] = []
	if _room_level == 0: fixed = _room_entries()
	var preview := Rooms.split_room(rooms, index, _room_first, point, fixed)
	preview.point = point
	return preview


func _room_split_point(outline: PackedVector2Array, raw: Vector2) -> Vector2:
	var best := Vector2.INF
	var distance := 0.45
	var snapped := raw.snapped(Vector2.ONE * BUILD_GRID_FINE)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var hit := Geometry2D.get_closest_point_to_segment(raw, a, b)
		if hit.distance_to(raw) >= distance: continue
		best = Geometry2D.get_closest_point_to_segment(snapped, a, b)
		distance = hit.distance_to(raw)
	return best


func _draw_room_split(overlay: Control, camera: Camera3D) -> void:
	if _room_first.is_finite():
		_draw_wall_handle(overlay, camera, _room_wall_world(_room_first, 0.045), OUTLINE)
	if not _room_split_preview.has("point"): return
	var color := Color("f18b78") if _room_split_preview.has("error") else SELECTED
	var point := _room_wall_world(_room_split_preview.point, 0.045)
	if _room_first.is_finite():
		_draw_grid_segment(overlay, camera, _room_wall_world(_room_first, 0.045), point, color, 3.0)
	_draw_wall_handle(overlay, camera, point, color)


func _furnish_room_cards(room: Dictionary) -> void:
	var options := VBoxContainer.new()
	var header := HBoxContainer.new()
	options.add_child(header)
	_cards.add_child(options)
	var kind := _choice_card("Назначение", RoomFurnisher.TYPES, _furnish_room_kind, header)
	kind.name = "FurnishRoomKind"
	kind.item_selected.connect(func(index: int):
		_furnish_room_kind = index
		_cancel_furnish_room())
	var pass_choice := _choice_card("Этап", FurnishCatalog.PASS_NAMES, int(_furnish_utensils), header)
	pass_choice.name = "FurnishPass"
	pass_choice.item_selected.connect(func(index: int):
		_furnish_utensils = index == 1
		_cancel_furnish_room())
	var profile := _choice_card("Достаток", FurnishCatalog.PROFILES, _furnish_profile, header)
	profile.name = "FurnishProfile"
	profile.item_selected.connect(func(index: int):
		_furnish_profile = index
		_cancel_furnish_room())
	var sets := FurnishCatalog.load_sets()
	var names := sets.keys()
	var set_choice := _choice_card("Набор", names, maxi(names.find(_furnish_set), 0), header)
	set_choice.name = "FurnishSet"
	set_choice.item_selected.connect(func(index: int):
		_furnish_set = names[index]
		_cancel_furnish_room())
	var actions := HBoxContainer.new()
	options.add_child(actions)
	var preview := _button("Предпросмотр", "WorkshopCardButton")
	preview.name = "PreviewRoomFurnishing"
	preview.disabled = room.is_empty() or Rooms.is_platform(room) or _furnish_applying
	preview.pressed.connect(_preview_furnish_room)
	actions.add_child(preview)
	if _furnish_room_preview.is_empty():
		return
	var change := _button("Другой вариант", "WorkshopCardButton")
	change.disabled = _furnish_applying
	change.pressed.connect(func():
		_furnish_seed += 1
		_furnish_picks.clear()
		_furnish_pins.clear()
		_preview_furnish_room())
	actions.add_child(change)
	var apply := _button("Применить расстановку", "WorkshopPrimaryButton")
	apply.name = "ApplyRoomFurnishing"
	apply.disabled = _furnish_applying
	apply.pressed.connect(_apply_furnish_room)
	actions.add_child(apply)
	var cancel := _button("Отменить", "WorkshopCardButton")
	cancel.disabled = _furnish_applying
	cancel.pressed.connect(_cancel_furnish_room)
	actions.add_child(cancel)
	var detail := VBoxContainer.new()
	_cards.add_child(detail)
	var models: Array = _furnish_room_preview.placements
	var labels := models.map(func(model: Dictionary):
		return "%s · %s" % [FurnishCatalog.LABELS[model.role], str(model.title).left(26)])
	var selected: int = maxi(models.find_custom(func(model: Dictionary): return model.slot == _furnish_selected), 0)
	var pick := _choice_card("Предметы в превью", labels, selected, detail)
	pick.name = "FurnishProposalItems"
	pick.item_selected.connect(func(index: int):
		_furnish_selected = models[index].slot)
	var edit := HBoxContainer.new()
	detail.add_child(edit)
	var replace := _button("Заменить…", "WorkshopCardButton")
	replace.name = "ReplaceRoomFurnishing"
	replace.pressed.connect(func(): _open_furnish_picker(models[pick.selected]))
	edit.add_child(replace)
	var remove := _button("Убрать", "WorkshopCardButton")
	remove.pressed.connect(func():
		_furnish_picks[models[pick.selected].slot] = "-"
		_preview_furnish_room())
	edit.add_child(remove)
	var save := _button("Сохранить набор…", "WorkshopCardButton")
	save.name = "SaveFurnishSet"
	save.pressed.connect(func():
		_ask_variant_name("Сохранить набор мебели", "Мой набор",
			"Выбранные модели можно использовать в других комнатах.", _save_furnish_set))
	edit.add_child(save)
	for button: BaseButton in [kind, pass_choice, profile, set_choice, replace, remove, save]:
		button.disabled = _furnish_applying


func _save_furnish_set(title: String) -> void:
	var sets := FurnishCatalog.load_sets()
	var roles: Dictionary = sets.get(_furnish_set, FurnishCatalog.CORE).duplicate(true)
	var chosen := {}
	for part: Dictionary in _furnish_room_preview.get("placements", []):
		if not chosen.has(part.role): chosen[part.role] = []
		if part.id not in chosen[part.role]: chosen[part.role].append(part.id)
	roles.merge(chosen, true)
	var error := FurnishCatalog.save_set(title, roles)
	if not error.is_empty():
		_message(error)
		return
	_furnish_set = title.strip_edges()
	_refresh_cards()
	_message("Набор «%s» сохранён." % _furnish_set)


func _open_furnish_picker(model: Dictionary) -> void:
	if _furnish_applying or is_instance_valid(_furnish_picker):
		return
	_furnish_selected = model.slot
	var candidates: Array[Dictionary] = []
	var compatible: Array[Dictionary] = []
	for choice: Dictionary in _furnish_sources.values():
		if choice.item.tool == FurnishCatalog.slot_for(model.role) and (
				choice.role == model.role or choice.id == model.id
				or (model.role == "dish" and choice.role in ["cup", "jug", "plate"])):
			candidates.append(choice)
		if choice.item.tool == FurnishCatalog.slot_for(model.role):
			compatible.append(choice)
	var dialog := Window.new()
	dialog.name = "FurnishModelPicker"
	dialog.title = FurnishCatalog.LABELS[model.role]
	dialog.transient = true
	dialog.exclusive = true
	_furnish_picker = dialog
	_plugin.add_child(dialog)
	var picker := FurnishPicker.new() as EmberVisualLibraryPicker
	picker.set_page_size(48)
	picker.setup("Выбери модель", candidates, model.id)
	picker.set_choose_text("Вставить в превью")
	var body := HBoxContainer.new()
	dialog.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	body.add_child(picker)
	picker.custom_minimum_size.x = 490.0
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := VBoxContainer.new()
	details.custom_minimum_size.x = 150.0
	body.add_child(details)
	var filter := OptionButton.new()
	filter.add_item("По назначению")
	filter.add_item("Все с той же опорой")
	filter.item_selected.connect(func(index: int):
		picker.set_entries(candidates if index == 0 else compatible, picker.selected_id(), false))
	details.add_child(filter)
	var texture := TextureRect.new()
	texture.custom_minimum_size = Vector2(150, 140)
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	details.add_child(texture)
	var view := _button("Показать модель", "WorkshopCardButton")
	details.add_child(view)
	var current := {"key": ""}
	var render := func(key: String, thumbnail: Texture2D):
		if is_instance_valid(texture) and key == current.key:
			texture.texture = thumbnail
	_card_renderer.preview_ready.connect(render)
	dialog.tree_exiting.connect(func():
		if is_instance_valid(_card_renderer) and _card_renderer.preview_ready.is_connected(render):
			_card_renderer.preview_ready.disconnect(render))
	picker.selection_changed.connect(func(_id: String):
		current.key = ""
		texture.texture = null)
	view.pressed.connect(func():
		var id := picker.selected_id()
		if id.is_empty(): return
		var entry: Dictionary = _furnish_sources[id]
		current.key = "furnishing:" + id
		var thumbnail_model: Node3D
		if entry.has("warehouse"):
			var raw := FurnishCatalog.Warehouse.load_model(FurnishCatalog.Warehouse.root_path(), entry.warehouse)
			if raw.has("error"):
				texture.tooltip_text = str(raw.error)
				return
			thumbnail_model = raw.model
		elif entry.item.tool == "room_decor":
			thumbnail_model = Rooms.make_wall_item_model(entry.item)
		else:
			thumbnail_model = Rooms.make_item(entry.item)
		if thumbnail_model == null: return
		for part in thumbnail_model.find_children("*", "", true, false):
			part.owner = thumbnail_model
		var packed := PackedScene.new()
		var status := packed.pack(thumbnail_model)
		thumbnail_model.free()
		if status == OK:
			_card_renderer.queue_packed_preview(current.key, packed, true))
	dialog.close_requested.connect(dialog.queue_free)
	picker.value_chosen.connect(func(id: String):
		dialog.queue_free()
		var previous := _furnish_picks.duplicate()
		_furnish_picks[model.slot] = id
		var result := _furnish_room_plan(Rooms.read(_room_props))
		if result.has("error") or not result.placements.any(func(part: Dictionary): return part.slot == model.slot):
			_furnish_picks = previous
			_message("Эта модель не помещается с учётом проходов.")
			return
		_preview_furnish_room())
	dialog.popup_centered(Vector2i(720, 520))


func _furnish_room_plan(rooms: Array) -> Dictionary:
	var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(_room_props),
		Rooms.read_basement(_room_props), _room_storeys())
	if profiles.has("error"):
		return profiles
	if _furnish_sources.is_empty():
		_furnish_sources = FurnishCatalog.entries(_library_parts)
	var sets := FurnishCatalog.load_sets()
	var selection: Dictionary = sets.get(_furnish_set, FurnishCatalog.CORE)
	var specs := FurnishCatalog.specs(_furnish_room_kind, _furnish_profile, _furnish_utensils,
		_furnish_sources, selection, _furnish_picks, _furnish_seed)
	for spec: Dictionary in specs:
		spec.preferred = _furnish_pins.get(spec.slot, {})
	var windows := RoomFurnisher.facade_windows(_room_props, _room_level)
	var wall_spans := RoomFurnisher.facade_wall_spans(_room_props, _room_level)
	var roof := _room_props.get_node_or_null("PlotRoof") as Node3D
	var needs_flue := _furnish_room_kind in [RoomFurnisher.RoomKind.COMMON, RoomFurnisher.RoomKind.STUDIO]
	var roof_faces := Rooms.flue_roof_faces(roof) if not _furnish_utensils and needs_flue else PackedVector3Array()
	return RoomFurnisher.propose(rooms, _room_index, _furnish_room_kind, _room_entries(), profiles, specs,
		0, windows, wall_spans, roof_faces, Rooms.flue_facade_openings(_room_props) if not roof_faces.is_empty() else {})


func _preview_furnish_room() -> void:
	_clear_furnish_ghost()
	var result := _furnish_room_plan(Rooms.read(_room_props))
	if not result.has("error"):
		result = _prepare_furnish_preview(result)
	_furnish_room_preview = {} if result.has("error") else result
	if not _furnish_room_preview.is_empty():
		for part: Dictionary in result.placements:
			var item := _furnish_part_item(result.rooms[_room_index], part)
			_furnish_pins[part.slot] = {"wall_at": item.wall_at, "height": item.height} if part.get("wall", false) \
				else {"at": item.at, "turn": item.get("turn", 0)}
		_draw_furnish_ghost()
	_refresh_cards()
	_plugin.update_overlays()
	if result.has("error"):
		_message(result.error)
		return
	var status := "%d предметов к добавлению" % result.placements.size()
	if result.budget > 0:
		status += " · будет %d из %d" % [result.total, result.budget]
	if result.missing > 0 and (result.budget == 0 or result.total < result.budget):
		status += " · Не поместились: %s" % ", ".join(result.omitted)
	if result.windows < result.window_target:
		status += " · Окна: %d из %d · Добавь окно на фасаде" % [result.windows, result.window_target]
	_message(status)


func _prepare_furnish_preview(plan: Dictionary) -> Dictionary:
	while not plan.has("error"):
		var loaded := _load_furnish_models(plan.placements)
		if loaded.has("error"): return loaded
		if not loaded.changed: break
		plan = _furnish_room_plan(Rooms.read(_room_props))
	return plan


func _load_furnish_models(parts: Array) -> Dictionary:
	var changed := false
	for part: Dictionary in parts:
		var entry: Dictionary = _furnish_sources[part.id]
		if not entry.has("warehouse") or _furnish_meshes.has(part.id):
			continue
		var result := FurnishCatalog.Warehouse.load_model(FurnishCatalog.Warehouse.root_path(), entry.warehouse)
		if result.has("error"):
			return {"error": "%s · %s" % [part.title, result.error]}
		var model: Node3D = result.model
		var box := FurnishCatalog.Assets.mesh_bounds(model)
		Rooms.align_item_model(model, entry.item.tool, box)
		for child in model.find_children("*", "", true, false):
			child.owner = model
		var packed := PackedScene.new()
		var status := packed.pack(model)
		model.free()
		if status != OK or not box.has_volume():
			return {"error": "Не удалось построить превью «%s»." % part.title}
		_furnish_meshes[part.id] = packed
		if entry.item.size.distance_to(box.size) > 0.002:
			entry.item.size = box.size
			entry.size = box.size
			if entry.item.has("surface"):
				entry.item.surface = FurnishCatalog.stock_top(entry.warehouse.key, box.size)
			changed = true
	return {"changed": changed}


func _furnish_part_item(room: Dictionary, part: Dictionary) -> Dictionary:
	if part.get("wall", false):
		return room.wall_items[part.index]
	var host: Dictionary = room.items[part.index]
	return host if part.surface < 0 else host.contents[part.surface]


func _furnish_part_pose(room: Dictionary, part: Dictionary) -> Transform3D:
	if part.get("wall", false):
		var pose := Rooms.wall_item_pose(room.wall_items[part.index])
		pose.origin.y += _room_floor_y()
		return pose
	var host: Dictionary = room.items[part.index]
	if part.surface < 0:
		var at := Rooms.item_origin(host, room)
		var height: float = _room_floor_y() + (room.get("height_m", _room_ceiling_y()) if host.tool == "pendant" else 0.0)
		return Transform3D(Basis(Vector3.UP, Rooms.item_rotation(host)), Vector3(at.x, height, at.y))
	var item: Dictionary = host.contents[part.surface]
	var support := Rooms.surface_transform(host, room, _room_floor_y())
	return support * Transform3D(Basis(Vector3.UP, Rooms.item_rotation(item)), Vector3(item.at.x, 0.0, item.at.y))


func _draw_furnish_ghost() -> void:
	var room: Dictionary = _furnish_room_preview.rooms[_room_index]
	_furnish_ghost = Node3D.new()
	_furnish_ghost.name = "RoomFurnishPreview"
	for part: Dictionary in _furnish_room_preview.placements:
		var item := _furnish_part_item(room, part).duplicate()
		item.erase("contents")
		var visual := Node3D.new()
		visual.transform = _furnish_part_pose(room, part)
		if _furnish_meshes.has(part.id) and not item.has("asset"):
			var packed: PackedScene = _furnish_meshes[part.id]
			visual.add_child(packed.instantiate())
		elif item.tool == "room_decor":
			var model := Rooms.make_wall_item_model(item)
			if model != null: visual.add_child(model)
		else:
			item.at = Vector2.ZERO
			item.turn = 0
			visual.add_child(Rooms.make_item(item, 0.0))
		if Rooms.is_hearth(item):
			var rooms: Array = _furnish_room_preview.rooms
			var basement := Rooms.read_basement(_room_props)
			var storeys := _room_storeys()
			var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(_room_props), basement, storeys)
			var roof := _room_props.get_node_or_null("PlotRoof") as Node3D
			var chimney := Rooms.flues(rooms, roof, profiles, basement.get("depth", Rooms.STOREY_HEIGHT), storeys,
				Rooms.flue_facade_openings(_room_props))
			if chimney.get("node") != null:
				chimney.node.transform = visual.transform.affine_inverse()
				visual.add_child(chimney.node)
		for shape: CollisionShape3D in visual.find_children("*", "CollisionShape3D", true, false):
			shape.disabled = true
		for light: Light3D in visual.find_children("*", "Light3D", true, false):
			light.hide()
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			mesh.transparency = 0.32
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_furnish_ghost.add_child(visual)
	_room_props.add_child(_furnish_ghost)


func _clear_furnish_ghost() -> void:
	if not is_instance_valid(_furnish_ghost):
		return
	var parent := _furnish_ghost.get_parent()
	if parent != null:
		parent.remove_child(_furnish_ghost)
	_furnish_ghost.queue_free()
	_furnish_ghost = null


func _hit_furnish_ghost(ray: Vector3, direction: Vector3) -> Dictionary:
	if _furnish_room_preview.is_empty():
		return {}
	var room: Dictionary = _furnish_room_preview.rooms[_room_index]
	var best := {}
	var distance := INF
	var from := _room_props.to_local(ray)
	var to := _room_props.to_local(ray + direction * 1000.0)
	for part: Dictionary in _furnish_room_preview.placements:
		var inverse := _furnish_part_pose(room, part).affine_inverse()
		var item := _furnish_part_item(room, part)
		var size := Rooms.item_size(item)
		var offset := Vector3(-size.x * 0.5, 0, -size.z * 0.5)
		if part.get("wall", false): offset = Vector3(-size.x * 0.5, -size.y * 0.5, 0)
		if item.tool == "pendant": offset.y = -size.y
		var box := AABB(offset, size)
		var hit: Variant = box.intersects_segment(inverse * from, inverse * to)
		if hit is Vector3:
			var length: float = (hit - inverse * from).length_squared()
			if length < distance:
				best = part
				distance = length
	return best


func _apply_furnish_room() -> void:
	if _furnish_room_preview.is_empty() or _furnish_applying:
		return
	var target := _room_props
	var index := _room_index
	var before := Rooms.read(target)
	var result := _furnish_room_plan(before)
	if result.has("error") or result.rooms != _furnish_room_preview.rooms or result.placements != _furnish_room_preview.placements:
		_preview_furnish_room()
		return
	_furnish_applying = true
	_refresh_cards()
	var task := _furnish_sources.duplicate()
	var imported := {}
	var error := ""
	for part: Dictionary in result.placements:
		if target != _room_props or index != _room_index or _tool != "room_furnish_plan":
			break
		var entry: Dictionary = task[part.id]
		if not entry.has("warehouse") or imported.has(part.id):
			continue
		_message("Добавляется «%s»…" % part.title)
		var asset: Dictionary = entry.warehouse.duplicate()
		asset.usage = entry.item.tool
		if entry.item.has("surface"):
			asset.authoring = {"surface": entry.item.surface.duplicate()}
		var output: Dictionary = await _plugin.publish_warehouse_asset(asset)
		if not output.ok:
			error = "%s · %s" % [part.title, output.error]
			break
		imported[part.id] = output.path
	_furnish_applying = false
	if not is_instance_valid(target) or target != _room_props or index != _room_index or _tool != "room_furnish_plan":
		return
	if not error.is_empty():
		_refresh_cards()
		_message(error)
		return
	if Rooms.read(target) != before:
		_preview_furnish_room()
		_message("Комната изменилась во время импорта. Проверь новый предпросмотр.")
		return
	for part: Dictionary in result.placements:
		if imported.has(part.id):
			_furnish_part_item(result.rooms[index], part).asset = imported[part.id]
	if not _commit_rooms("Обставить комнату", result.rooms):
		_refresh_cards()
		return
	_clear_furnish_ghost()
	_furnish_room_preview.clear()
	_furnish_picks.clear()
	_furnish_pins.clear()
	_furnish_sources.clear()
	_furnish_meshes.clear()
	_library_parts = Facade.library_parts()
	_refresh_cards()
	_plugin.update_overlays()
	_message("Добавлено предметов: %d. Для ручной правки выбери нужную опору в «Расстановке»." % result.placements.size())


func _cancel_furnish_room() -> void:
	_clear_furnish_ghost()
	_furnish_room_preview.clear()
	_furnish_picks.clear()
	_furnish_pins.clear()
	_furnish_selected = ""
	_furnish_seed = 0
	_refresh_cards()
	_message(INSTRUCTIONS.room_furnish_plan)
	_plugin.update_overlays()


func _room_template_cards(selected: Dictionary) -> void:
	var save := _button("Сохранить комнату как шаблон…", "WorkshopCardButton", "Save")
	save.name = "SaveRoomTemplate"
	save.disabled = selected.is_empty() or Rooms.is_platform(selected) or _room_template != null
	save.pressed.connect(func():
		_ask_variant_name("Сохранить шаблон комнаты", "Комната %d" % (_room_index + 1),
			"Сохраняются контур, отделка и расстановка мебели.", _save_room_template.bind(selected.duplicate(true))))
	_cards.add_child(save)
	if _room_template != null:
		var cancel := _button("Отменить размещение", "WorkshopCardButton")
		cancel.pressed.connect(_cancel_room_template)
		_cards.add_child(cancel)
	if not DirAccess.dir_exists_absolute(_house_variant_dir): return
	for file in DirAccess.get_files_at(_house_variant_dir):
		if file.get_extension() != "tres" or not file.begins_with("room_"): continue
		var recipe := ResourceLoader.load(_house_variant_dir.path_join(file), "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if recipe == null or not recipe.has_meta(Rooms.TEMPLATE_META): continue
		var choose := func():
			_room_template = recipe
			_update_room_template_preview()
			_refresh_cards()
			_message("Выберите пустую комнату с тем же контуром или место на свободном полу. Esc отменяет.")
			_plugin.update_overlays()
		var active := _room_template != null and _room_template.resource_path == recipe.resource_path
		var card := _gallery_card(recipe.resource_name, "PackedScene", active, choose)
		card.name = "RoomTemplate"
		_preview_model_card(card, "room:" + file, _room_template_model.bind(recipe))


func _room_template_model(recipe: Resource) -> Node3D:
	var room: Dictionary = recipe.get_meta(Rooms.TEMPLATE_META, {}).duplicate(true)
	if not room.has("points"): return null
	var model := Rooms.build([room])
	if model == null: return null
	for ceiling in model.find_children("Потолок*", "MeshInstance3D", true, false): ceiling.free()
	var walls := model.get_node_or_null("Стены")
	if walls != null: walls.free()
	return model


func _save_room_template(title: String, room: Dictionary) -> String:
	title = title.strip_edges().left(80)
	if title.is_empty():
		_message("Введите название шаблона комнаты.")
		return ""
	var recipe := Rooms.pack_template(room, title)
	if recipe == null:
		_message("Выберите комнату с полом и потолком.")
		return ""
	var path := _write_construction_variant(recipe, "room")
	if not path.is_empty():
		_refresh_cards()
		_message("«%s» сохранена в «Шаблонах комнат»." % title)
	return path


func _cancel_room_template() -> void:
	_room_template = null
	_room_template_preview.clear()
	_refresh_cards()
	_message(INSTRUCTIONS.room_template)
	_plugin.update_overlays()


func _room_template_candidate(rooms: Array, point: Vector2) -> Dictionary:
	var owner := Rooms.room_at(rooms, point, _room_level)
	var anchor := point.snapped(Vector2.ONE * BUILD_GRID_FINE)
	var candidate := Rooms.template_plan(rooms, _room_template, anchor, _room_level, owner)
	if candidate.has("error"): return candidate
	var outline: PackedVector2Array = candidate.outline
	var boundary := _room_boundary(_room_level)
	if not boundary.is_empty() and not Geometry2D.clip_polygons(outline, boundary).is_empty():
		candidate.error = "Комната должна помещаться внутри стен выбранного этажа."
	elif owner < 0 and _room_level == 0 and not rooms.any(func(room: Dictionary): return int(room.get("level", 0)) == 0):
		var entries := _room_entries()
		if not entries.is_empty() and not Rooms.item_fits(outline, entries[0]):
			candidate.error = "Первая комната должна включать точку входа."
	if not candidate.has("error"):
		var error := Rooms.wall_items_error(candidate.rooms, _room_basement_depth)
		if not error.is_empty(): candidate.error = error
	return candidate


func _update_room_template_preview() -> void:
	_room_template_preview = _room_template_candidate(Rooms.read(_room_props), _room_pointer) \
		if _room_template != null and _room_pointer.is_finite() else {}


func _click_room_template(rooms: Array, point: Vector2) -> void:
	if _room_template == null:
		_room_index = Rooms.room_at(rooms, point, _room_level)
		_refresh_cards()
		return
	var candidate := _room_template_candidate(rooms, point)
	if candidate.has("error"):
		_message(candidate.error)
		return
	var title := _room_template.resource_name
	if _commit_rooms("Разместить комнату по шаблону", candidate.rooms):
		_room_index = candidate.index
		_room_template = null
		_room_template_preview.clear()
		_refresh_cards()
		_message("Комната «%s» размещена. Ctrl+S сохраняет карту." % title)


func _draw_room_template(overlay: Control, camera: Camera3D) -> void:
	var points: PackedVector2Array = _room_template_preview.get("outline", PackedVector2Array())
	var color := Color("f18b78") if _room_template_preview.has("error") else SELECTED
	for i in points.size():
		_draw_grid_segment(overlay, camera, _room_wall_world(points[i], 0.05),
			_room_wall_world(points[(i + 1) % points.size()], 0.05), color, 2.0)


func _room_click(point: Vector2) -> void:
	var rooms := Rooms.read(_room_props)
	if _tool == "room_template":
		_click_room_template(rooms, point)
		return
	if _tool == "room_split":
		var draft := _room_split_target(rooms, point)
		if draft.has("error"):
			_message(draft.error)
		elif not _room_first.is_finite() and draft.has("point"):
			_room_first = draft.point
			_room_index = draft.index
			_message("Поставь вторую точку на границе этой комнаты.")
		elif draft.has("rooms"):
			if _commit_rooms("Разделить комнату стеной", draft.rooms):
				_room_first = Vector2.INF
				_room_split_preview.clear()
				_message("Перегородка с дверью готова. Двигай её инструментом «Общая стена».")
		else:
			_message(INSTRUCTIONS.room_split)
		return
	if _tool == "room_stair":
		if not _room_stair_start.is_finite():
			var target_level := _room_level + (-1 if _room_stair_down else 1)
			if not rooms.any(func(room: Dictionary): return int(room.get("level", 0)) == target_level):
				_message("Сначала построй комнату на уровне «%s»." % Rooms.level_label(target_level))
				return
			_room_stair_start = point.snapped(Vector2.ONE * BUILD_GRID_FINE)
			_sync_room_slice()
			_message("Теперь щёлкни на уровне «%s» у конца марша." % Rooms.level_label(target_level))
		else:
			var target := _room_stair_end(point)
			if _room_stair_down: _save_room_stair(target, _room_stair_start)
			else: _save_room_stair(_room_stair_start, target)
		return
	if _tool in ["room_contour", "room_platform"]:
		if _tool == "room_platform" and _room_level != 1:
			_message("Выбери второй этаж, чтобы построить площадку.")
			return
		_click_room_contour(point, rooms)
		return
	if _tool == "room":
		var corner := point.snapped(Vector2.ONE * BUILD_GRID_MAJOR)
		if not _room_first.is_finite():
			_room_first = corner
			_message("Поставьте противоположный угол · Esc отменяет.")
			return
		var rect := Rooms.room_rect(_room_first, corner)
		var error := Rooms.validate_rectangle(rect, rooms, _room_level)
		if not error.is_empty():
			_message(error)
			return
		rooms.append({"bounds": rect, "floor": 0, "ceiling": 0, "items": [], "level": _room_level})
		_room_first = Vector2.INF
		_room_index = rooms.size() - 1
		if _commit_rooms("Построить комнату", rooms):
			_message("Комната готова. Проход появляется в общей стене.")
		return
	_room_index = Rooms.room_at(rooms, point, _room_level)
	if _tool == "room_furnish_plan":
		_cancel_furnish_room()
		return
	if _tool == "ceiling" and _room_index >= 0 and Rooms.is_platform(rooms[_room_index]):
		_refresh_cards()
		_message("У открытой площадки нет потолка.")
		return
	if _room_index < 0:
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])
		return
	_refresh_cards()
	_message("Выберите вариант на нижней полке.")


func _find_room_surface(rooms: Array, start: Vector3, ray: Vector3, nearest: float) -> Dictionary:
	if is_zero_approx(ray.y): return {}
	var hit := {}
	for owner in rooms.size():
		var room: Dictionary = rooms[owner]
		if int(room.get("level", 0)) != _room_level: continue
		for index in room.items.size():
			var host: Dictionary = room.items[index]
			var surface := Rooms.item_surface(host)
			if surface.is_empty(): continue
			var pose := Rooms.surface_transform(host, room, _room_floor_y())
			var distance := (pose.origin.y - start.y) / ray.y
			if distance < 0.0 or distance >= nearest: continue
			var point := pose.affine_inverse() * (start + ray * distance)
			var local := Vector2(point.x, point.z)
			if not Rect2(surface.bounds).has_point(local): continue
			nearest = distance
			hit = {"owner": owner, "host": index, "pose": pose, "bounds": surface.bounds,
				"raw": local, "at": local.snapped(Vector2.ONE * Rooms.SURFACE_GRID)}
	return hit


func _room_surface_input(event: InputEventMouse, ray: Vector3, direction: Vector3, limit: float) -> int:
	var rooms := Rooms.read(_room_props)
	_room_surface_hover = _find_room_surface(rooms, _room_props.to_local(ray),
		_room_props.global_basis.inverse() * direction, limit)
	_plugin.update_overlays()
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	if _room_surface_hover.is_empty(): return EditorPlugin.AFTER_GUI_INPUT_STOP
	var owner: int = _room_surface_hover.owner
	var host: int = _room_surface_hover.host
	var items: Array = rooms[owner].items[host].get("contents", [])
	var selected := _selected_room_item(rooms)
	if _room_item_mode == "move" and not selected.is_empty():
		selected.at = _room_surface_hover.at
		_write_room_surface(rooms, selected, owner, host)
	else:
		for i in items.size():
			var size := Rooms.item_bounds(items[i])
			if not Rect2(items[i].at - size * 0.5, size).has_point(_room_surface_hover.raw): continue
			_room_index = owner
			_room_surface_host = host
			_room_item_index = i
			_refresh_cards()
			return EditorPlugin.AFTER_GUI_INPUT_STOP
		var item := _surface_item_draft()
		_write_room_surface(rooms, item, owner, host)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _surface_item_draft() -> Dictionary:
	return _apply_room_item_variant({"tool": "room_surface", "at": _room_surface_hover.at},
		int(_choices.get("room_surface", 0)))


func _write_room_surface(rooms: Array, item: Dictionary, owner: int, host_index: int, replace := -1) -> void:
	var host: Dictionary = rooms[owner].items[host_index]
	var moving := _room_item_mode == "move" and not _selected_room_item(rooms).is_empty()
	var same_host := _room_index == owner and _room_surface_host == host_index
	var skip := _room_item_index if moving and same_host else replace
	var error := Rooms.surface_item_error(host, item, skip)
	if not error.is_empty():
		_message(error)
		return
	var items: Array = host.get("contents", [])
	var next := skip
	if skip >= 0: items[skip] = item
	else:
		if moving: rooms[_room_index].items[_room_surface_host].contents.remove_at(_room_item_index)
		next = items.size()
		items.append(item)
	host.contents = items
	if not _commit_rooms("Поставить предмет на мебель", rooms): return
	_room_index = owner
	_room_surface_host = host_index
	_room_item_index = next
	_room_item_mode = ""
	_refresh_cards()
	_message("Предмет закреплён на мебели.")


func _room_surface_cards() -> void:
	if _selected_room_item(Rooms.read(_room_props)).is_empty(): return
	var move := _button("Перенести", "WorkshopCardButton")
	move.name = "RoomSurfaceMove"
	move.pressed.connect(func():
		_room_item_mode = "move"
		_message("Выберите новую клетку на мебели. Esc отменяет перенос."))
	_cards.add_child(move)
	var turn := _button("Повернуть на 90°", "WorkshopCardButton")
	turn.name = "RoomSurfaceTurn"
	turn.pressed.connect(func():
		var rooms := Rooms.read(_room_props)
		var item := _selected_room_item(rooms)
		if item.is_empty(): return
		item.turn = posmod(int(item.get("turn", 0)) + 1, 4)
		_write_room_surface(rooms, item, _room_index, _room_surface_host, _room_item_index))
	_cards.add_child(turn)
	var remove := _button("Убрать предмет", "WorkshopCardButton")
	remove.name = "RoomSurfaceRemove"
	remove.pressed.connect(func():
		var rooms := Rooms.read(_room_props)
		if _selected_room_item(rooms).is_empty(): return
		rooms[_room_index].items[_room_surface_host].contents.remove_at(_room_item_index)
		if _commit_rooms("Убрать предмет с мебели", rooms):
			_room_item_index = -1
			_room_item_mode = ""
			_refresh_cards())
	_cards.add_child(remove)


func _draw_room_surface(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	if _room_surface_hover.is_empty(): return
	var pose: Transform3D = _room_surface_hover.pose
	var world_at := func(at: Vector2) -> Vector3:
		return _room_props.to_global(pose * Vector3(at.x, 0.012, at.y))
	var boundary: Rect2 = _room_surface_hover.bounds
	_draw_build_grid(overlay, camera, boundary, Rooms.SURFACE_GRID, world_at)
	var selected := _selected_room_item(rooms) if _room_item_mode == "move" else {}
	var item := _surface_item_draft() if selected.is_empty() else selected
	item.at = _room_surface_hover.at
	var owner: int = _room_surface_hover.owner
	var host: int = _room_surface_hover.host
	if owner >= rooms.size() or host >= rooms[owner].items.size(): return
	var ignore := _room_item_index if not selected.is_empty() and _room_index == owner and _room_surface_host == host else -1
	var error := Rooms.surface_item_error(rooms[owner].items[host], item, ignore)
	var size := Rooms.item_bounds(item)
	var box := Rect2(Vector2(item.at) - size * 0.5, size)
	var color := SELECTED if error.is_empty() else Color("f18b78")
	_draw_room_placement_box(overlay, camera, box, world_at, color)


func _room_item_click(camera: Camera3D, pixel: Vector2, point: Vector2) -> void:
	var rooms := Rooms.read(_room_props)
	if _room_item_mode == "move" or _room_item_mode == "copy":
		var target := Rooms.room_at(rooms, point, _room_level)
		var selected := _selected_room_item(rooms)
		if target < 0 or selected.is_empty(): return
		selected.at = point.snapped(Vector2.ONE * BUILD_GRID_FINE) - Rooms.bounds(Rooms.outline(rooms[target])).position
		_write_room_item(rooms, selected, target, _room_item_mode == "copy")
		return
	for i in rooms.size():
		var room: Dictionary = rooms[i]
		if int(room.get("level", 0)) != _room_level: continue
		for j in room.items.size():
			var item: Dictionary = room.items[j]
			if item.tool != _tool: continue
			var tall := Rooms.item_size(item)
			var height := tall.y * 0.5 if _tool == "furnish" else _room_ceiling_y() - tall.y * 0.5
			var at := _room_wall_plane(camera, pixel, height)
			var size := Rooms.item_bounds(item)
			var center := Rooms.item_origin(item, room)
			if Rect2(center - size * 0.5, size).grow(0.12).has_point(at):
				_room_index = i
				_room_item_index = j
				_refresh_cards()
				_message("Предмет выбран. Другой вариант снизу заменит модель.")
				return
	var target := Rooms.room_at(rooms, point, _room_level)
	if target < 0: return
	_room_index = target
	_room_item_index = -1
	var item := {"tool": _tool, "at": point.snapped(Vector2.ONE * BUILD_GRID_FINE) - Rooms.bounds(Rooms.outline(rooms[target])).position}
	_write_room_item(rooms, _apply_room_item_variant(item, int(_choices.get(_tool, 0))), target, true)


func _selected_room_item(rooms: Array) -> Dictionary:
	if _room_index < 0 or _room_index >= rooms.size(): return {}
	var items: Array = rooms[_room_index].get("wall_items", []) if _tool == "room_decor" else rooms[_room_index].items
	if _tool == "room_surface":
		if int(rooms[_room_index].get("level", 0)) != _room_level or _room_surface_host < 0 or _room_surface_host >= items.size(): return {}
		items = items[_room_surface_host].get("contents", [])
	if _room_item_index < 0 or _room_item_index >= items.size(): return {}
	var item: Dictionary = items[_room_item_index]
	return item.duplicate(true) if item.tool == _tool else {}


func _apply_room_item_variant(item: Dictionary, variant: int) -> Dictionary:
	var entry := _library_part(variant)
	item.erase("asset")
	item.erase("size")
	item.erase("surface")
	item.variant = variant if entry.is_empty() else 0
	if not entry.is_empty():
		item.asset = entry.previewPath
		item.size = (entry.bounds as AABB).size
		if entry.get("authoring", {}).has("surface"): item.surface = entry.authoring.surface
	elif item.tool == "room_decor": item.size = Rooms.SHELF_SIZE
	return item


func _write_room_item(rooms: Array, item: Dictionary, target: int, append: bool) -> void:
	var ignore := _room_item_index if _room_index == target and not append else -1
	var error := Rooms.item_error(rooms, target, item, ignore)
	if not error.is_empty():
		_message(error)
		return
	var list: Array = rooms[target].items
	var next_index := list.size() if append or target != _room_index else _room_item_index
	if not append and _room_item_index >= 0:
		if target == _room_index: list[_room_item_index] = item
		else:
			rooms[_room_index].items.remove_at(_room_item_index)
			list.append(item)
	else:
		list.append(item)
	error = Rooms.saved_passage_error(rooms)
	if not error.is_empty():
		_message(error)
		return
	if _commit_rooms("Изменить предмет интерьера", rooms):
		_room_index = target
		_room_item_index = next_index
		_room_item_mode = ""
		_refresh_cards()
		_message("Предмет закреплён на выбранной поверхности.")


func _room_item_cards() -> void:
	var rooms := Rooms.read(_room_props)
	var item := _selected_room_item(rooms)
	if item.is_empty(): return
	for action in [["Перенести", "move"], ["Дублировать", "copy"]]:
		var button := _button(action[0], "WorkshopCardButton")
		button.name = "RoomItem_" + action[1]
		button.pressed.connect(func():
			_room_item_mode = action[1]
			_message("Щёлкни по новому месту на выбранном этаже. Esc отменяет.")
			_plugin.update_overlays())
		_cards.add_child(button)
	var turn := _button("Повернуть на 90°", "WorkshopCardButton")
	turn.name = "RoomItemTurn"
	turn.pressed.connect(func():
		var current := Rooms.read(_room_props)
		var selected := _selected_room_item(current)
		selected.turn = posmod(int(selected.get("turn", 0)) + 1, 4)
		_write_room_item(current, selected, _room_index, false))
	_cards.add_child(turn)
	var remove := _button("Убрать предмет", "WorkshopCardButton")
	remove.name = "RoomItemRemove"
	remove.pressed.connect(func():
		var current := Rooms.read(_room_props)
		if _selected_room_item(current).is_empty(): return
		current[_room_index].items.remove_at(_room_item_index)
		if _commit_rooms("Убрать предмет", current):
			_room_item_index = -1
			_room_item_mode = ""
			_refresh_cards())
	_cards.add_child(remove)
	if _tool != "pendant": return
	var branch := _room_props.get_node(NodePath(Rooms.NAME))
	var part := branch.get_node(NodePath("Комната%d" % (_room_index + 1)))
	for pendant: Node3D in part.find_children("Подвес*", "Node3D", false, false):
		if not Vector2(pendant.position.x, pendant.position.z).is_equal_approx(item.at): continue
		_light_cards(Facade.mount_light(pendant), item.get("light", {}), true, func(settings: Dictionary):
			var current := Rooms.read(_room_props)
			var selected := _selected_room_item(current)
			if selected.is_empty(): return
			selected.light = settings
			current[_room_index].items[_room_item_index] = selected
			var fresh := Rooms.make_item(selected, pendant.position.y)
			fresh.name = pendant.name
			var changes: Array[Dictionary] = [{"parent": part, "added": fresh, "removed": pendant}]
			_commit_facade("Изменить свет подвеса", changes, [{"node": branch, "key": Rooms.PLAN_META, "value": current}])
			_message("Свет обновлён · Ctrl + Z отменяет."))
		break


func _draw_room_item(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var item := _selected_room_item(rooms)
	if item.is_empty() and not _room_pointer.is_finite(): return
	var preview := item.is_empty() or (not _room_item_mode.is_empty() and _room_pointer.is_finite())
	var height := 0.035 if _tool == "furnish" else _room_ceiling_y() - 0.02
	var color := OUTLINE
	var center := Vector2.ZERO
	if preview:
		center = _room_pointer.snapped(Vector2.ONE * BUILD_GRID_FINE)
		if item.is_empty():
			item = _apply_room_item_variant({"tool": _tool, "at": center}, int(_choices.get(_tool, 0)))
		var target := Rooms.room_at(rooms, _room_pointer, _room_level)
		color = Color("f18b78")
		if target >= 0:
			item.at = center - Rooms.bounds(Rooms.outline(rooms[target])).position
			var skip := _room_item_index if _room_item_mode == "move" and target == _room_index else -1
			if Rooms.item_error(rooms, target, item, skip).is_empty(): color = SELECTED
	else:
		center = Rooms.item_origin(item, rooms[_room_index])
	var size := Rooms.item_bounds(item)
	var world_at := func(at: Vector2) -> Vector3: return _room_wall_world(at, height)
	_draw_room_placement_box(overlay, camera, Rect2(center - size * 0.5, size), world_at, color)


func _draw_room_placement_box(overlay: Control, camera: Camera3D, box: Rect2, world_at: Callable, color: Color) -> void:
	var edge := Site.Math.rectangle_points(box)
	for i in edge.size():
		_draw_grid_segment(overlay, camera, world_at.call(edge[i]), world_at.call(edge[(i + 1) % edge.size()]), color, 2.0)
	var center: Vector3 = world_at.call(box.get_center())
	if not camera.is_position_behind(center):
		overlay.draw_circle(camera.unproject_position(center), 3.5, color, true, -1.0, true)


func _choose_room_card(variant: int) -> void:
	var rooms := Rooms.read(_room_props)
	if _tool == "room_platform_rail":
		if not _room_rail_edge.is_empty() and Rooms.platform_rail_style(rooms, _room_rail_edge) != variant:
			Rooms.set_platform_rail_style(rooms, _room_rail_edge, variant)
			_commit_rooms("Изменить ограждение площадки", rooms)
		else: _refresh_cards()
		return
	if _tool == "room_finish":
		if not _room_finish_target.is_empty() and Rooms.set_partition_finish(rooms, _room_finish_target, _room_finish_target.owner, variant):
			_commit_rooms("Изменить отделку перегородки", rooms)
		else: _refresh_cards()
		return
	if _tool == "room_decor":
		var shelf := _selected_room_item(rooms)
		if not shelf.is_empty() and _room_item_mode.is_empty():
			_write_room_shelf(rooms, _apply_room_item_variant(shelf, variant), _room_index, true)
		else:
			_refresh_cards()
		return
	var item := _selected_room_item(rooms) if _tool in ["furnish", "pendant", "room_surface"] else {}
	if _tool == "room_surface":
		if not item.is_empty() and _room_item_mode.is_empty():
			_write_room_surface(rooms, _apply_room_item_variant(item, variant), _room_index, _room_surface_host, _room_item_index)
		else: _refresh_cards()
		return
	if not item.is_empty():
		_write_room_item(rooms, _apply_room_item_variant(item, variant), _room_index, false)
		return
	if _tool in ["floor", "ceiling"] and _room_index >= 0 and _room_index < rooms.size():
		var room: Dictionary = rooms[_room_index]
		if _tool == "ceiling" and Rooms.is_platform(room): return
		var key := Rooms.covering_key(_tool)
		var previous: Dictionary = room.get(key, {})
		var builtin: int = CARDS[_tool].size()
		if variant < builtin:
			if previous.is_empty() and int(room[_tool]) == variant: return
			room[_tool] = variant
			room.erase(key)
		else:
			var material: Dictionary = Rooms.covering_materials(_tool)[variant - builtin]
			if previous.get("texture", "") == material.texture: return
			room[key] = {"texture": material.texture, "repeat_m": material.repeat_m,
				"angle_deg": previous.get("angle_deg", 0.0)}
		_commit_room_covering(rooms)
	else:
		_refresh_cards()
		_message(INSTRUCTIONS[_tool])


func _room_covering_cards(covering: Dictionary) -> void:
	var repeat := _numeric_card("Длина повтора", covering.repeat_m, Rooms.COVER_REPEAT_MIN, Rooms.COVER_REPEAT_MAX, 0.05, "м")
	repeat.name = "CoverRepeat"
	repeat.tooltip_text = "Расстояние в метрах, через которое повторяется весь рисунок."
	var angle := _numeric_card("Угол рисунка", covering.angle_deg, -180, 180, 1.0, "°")
	angle.name = "CoverAngle"
	var apply := _button("Применить рисунок", "WorkshopCardButton", "CheckBox")
	apply.name = "ApplyRoomCovering"
	apply.pressed.connect(func():
		var next := covering.duplicate(true)
		for field: SpinBox in [repeat, angle]:
			var raw := field.get_line_edit().text.trim_suffix(field.suffix).strip_edges().replace(",", ".")
			var value := raw.to_float()
			if not raw.is_valid_float() or not is_finite(value) or value < field.min_value or value > field.max_value:
				_message("Проверь длину повтора и угол рисунка.")
				return
			next["repeat_m" if field == repeat else "angle_deg"] = value
		if next == covering: return
		var rooms := Rooms.read(_room_props)
		if _room_index < 0 or _room_index >= rooms.size(): return
		rooms[_room_index][Rooms.covering_key(_tool)] = next
		_commit_room_covering(rooms))
	_cards.add_child(apply)


func _commit_room_covering(rooms: Array) -> void:
	var branch := _room_props.get_node_or_null(NodePath(Rooms.NAME))
	if branch == null: return
	var parent := branch.get_node_or_null(NodePath("Комната%d" % (_room_index + 1))) as Node3D
	if parent == null: return
	for child in parent.get_children():
		if child is StaticBody3D and child.has_node("ПолShape"):
			parent = child
			break
	var floor := _tool == "floor"
	var previous: Array[MeshInstance3D] = []
	var support: Array[MeshInstance3D] = []
	for child in parent.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Покрытие" if floor else "Потолок"):
			previous.append(child)
		elif floor and child is MeshInstance3D and child.name == &"Пол":
			support.append(child)
		elif floor and child is StaticBody3D and str(child.name).begins_with("Пол") and child.has_node("Surface"):
			support.append(child.get_node("Surface") as MeshInstance3D)
	var basement := Rooms.read_basement(_room_props)
	var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(_room_props), basement, _room_storeys())
	if profiles.has("error"):
		_message(profiles.error)
		return
	var next := Rooms.covering_visuals(rooms, _room_index, profiles, _tool, basement.get("depth", Rooms.STOREY_HEIGHT))
	var changes: Array[Dictionary] = []
	for i in maxi(previous.size(), next.size()):
		var removed: MeshInstance3D = previous[i] if i < previous.size() else null
		var added: MeshInstance3D = next[i] if i < next.size() else null
		if added != null and removed != null: added.name = removed.name
		changes.append({"parent": parent, "removed": removed, "added": added})
	var materials: Array = []
	if floor and not rooms[_room_index].has(Rooms.covering_key("floor")):
		var underlay := Rooms.floor_underlay(int(rooms[_room_index].floor))
		for mesh in support: materials.append({"node": mesh, "material": underlay})
	var label := "Изменить покрытие пола" if floor else "Изменить отделку потолка"
	_commit_facade(label, changes, [{"node": branch, "key": Rooms.PLAN_META, "value": rooms}], materials)
	_message("Рисунок сохранён в настройках комнаты · Ctrl + Z отменяет.")


func _commit_rooms(action: String, rooms: Array, replacement: Variant = null, basement_edit: Variant = null) -> bool:
	var previous := _room_props.get_node_or_null(NodePath(Rooms.NAME))
	var stair: Dictionary = Rooms.read_stair(_room_props) if replacement == null else replacement
	var basement: Dictionary = Rooms.read_basement(_room_props) if basement_edit == null else basement_edit
	var storeys := _room_storeys()
	var profiles := Rooms.stair_profiles(rooms, stair, basement, storeys)
	if profiles.has("error"):
		_message(profiles.error)
		return false
	for profile: Dictionary in profiles.values():
		var error := _room_stair_entry_error(profile)
		if not error.is_empty():
			_message(error)
			return false
	var balcony_error := Rooms.balcony_exit_error(rooms, profiles.get(0, {}))
	if not balcony_error.is_empty():
		_message(balcony_error)
		return false
	var exit_error := Rooms.basement_exit_error(rooms, profiles)
	if not exit_error.is_empty():
		_message(exit_error)
		return false
	var window_error := Rooms.window_layout_error(rooms, basement.get("depth", Rooms.STOREY_HEIGHT))
	if not window_error.is_empty():
		_message(window_error)
		return false
	var shelf_error := Rooms.wall_items_error(rooms, basement.get("depth", Rooms.STOREY_HEIGHT))
	if not shelf_error.is_empty():
		_message(shelf_error)
		return false
	var shell: PackedVector2Array = _room_props.get_meta(Rooms.SHELL_META, PackedVector2Array())
	var upper_layout := Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {}))
	if not shell.is_empty():
		var lowest := Rooms.lowest_level(Rooms.read(_room_props))
		for room: Dictionary in rooms:
			var level: int = room.get("level", 0)
			if level < lowest or level >= int(_room_props.get_meta(Rooms.SHELL_FLOORS_META, 1)):
				_message("В проходном доме доступны этажи существующего корпуса.")
				return false
			var boundary := Rooms.shell_at(level, shell, upper_layout)
			if not Geometry2D.clip_polygons(Rooms.outline(room), boundary).is_empty():
				_message("Комната должна помещаться внутри стен выбранного этажа.")
				return false
			if level >= 0 and not storeys.is_empty():
				room.height_m = Rooms.room_height(level, _room_basement_depth, storeys)
			elif level == 0:
				room.height_m = _room_props.get_meta(Rooms.SHELL_HEIGHT_META, Rooms.HEIGHT)
		if Rooms.read_basement(_room_props) != basement:
			_message("Марш и люк этого дома используют готовый проём.")
			return false
	var built := Rooms.build(rooms, stair, basement, shell, storeys, upper_layout)
	if built == null:
		_message("Не удалось собрать пол и стены по этому контуру.")
		return false
	var changes: Array[Dictionary] = [{"parent": _room_props, "removed": previous, "added": built}]
	var roof := _room_props.get_node_or_null("PlotRoof") as Node3D
	var chimney := Rooms.flues(rooms, roof, profiles, basement.get("depth", Rooms.STOREY_HEIGHT), storeys,
		Rooms.flue_facade_openings(_room_props))
	if chimney.has("error"):
		built.free()
		_message(chimney.error)
		return false
	var old_flues := _room_props.get_node_or_null(NodePath(Rooms.FLUES))
	var properties: Array = []
	if old_flues != null or chimney.node != null:
		changes.append({"parent": _room_props, "removed": old_flues, "added": chimney.node})
		for detail in Rooms.decorative_chimney(roof):
			properties.append({"node": detail, "property": &"visible", "value": chimney.node == null})
	var cover := _room_props.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	if not shell.is_empty():
		var issue := Rooms.keep_basement_hatches(previous, built, rooms)
		if not issue.is_empty():
			built.free()
			if chimney.node != null: chimney.node.free()
			_message(issue)
			return false
	var paths: Array[NodePath] = []
	if cover != null:
		for path in cover.ceiling_paths:
			if not str(path).begins_with("../" + str(Rooms.NAME) + "/"): paths.append(path)
		for mesh in built.find_children("Потолок*", "MeshInstance3D", true, false):
			paths.append(NodePath("../" + str(Rooms.NAME) + "/" + str(built.get_path_to(mesh))))
		properties.append({"node": cover, "property": &"ceiling_paths", "value": paths})
	_commit_facade(action, changes, [], [], false, {}, {}, properties)
	return true


func _room_boundary(level: int) -> PackedVector2Array:
	var shell: PackedVector2Array = _room_props.get_meta(Rooms.SHELL_META, PackedVector2Array())
	return Rooms.shell_at(level, shell, Site.shared_room_layout(_room_props.get_meta(Site.STYLES, {})))


func _room_grid_point(raw: Vector2, rooms: Array) -> Vector2:
	var step := _contour_step()
	var snapped := raw.snapped(Vector2.ONE * step)
	var point := snapped
	var distance := minf(0.35, step * 0.5)
	var outlines: Array[PackedVector2Array] = [_room_boundary(_room_level)]
	for room: Dictionary in rooms:
		if int(room.get("level", 0)) == _room_level: outlines.append(Rooms.outline(room))
	for outline in outlines:
		for i in outline.size():
			var start := outline[i]
			var end := outline[(i + 1) % outline.size()]
			var hit := Geometry2D.get_closest_point_to_segment(snapped, start, end)
			if hit.distance_to(raw) < distance:
				distance = hit.distance_to(raw)
				point = hit
	return point


func _draw_room_floor_grid(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var level := _room_stair_pick_level() if _tool == "room_stair" else _room_level
	var height := _room_level_y(level) - _room_floor_y() + 0.025
	if _tool == "pendant": height = _room_ceiling_y() - 0.015
	var world_at := func(point: Vector2) -> Vector3: return _room_wall_world(point, height)
	var step := BUILD_GRID_MAJOR if _tool in ["room", "floor", "ceiling"] else BUILD_GRID_FINE
	if _tool in ["room_contour", "room_platform"]: step = _contour_step()
	var boundary := _room_boundary(level)
	if not boundary.is_empty():
		_draw_build_grid(overlay, camera, Rooms.bounds(boundary), step, world_at, boundary)
		return
	var rect := Rect2()
	var anchor := _room_pointer.round()
	if anchor.is_finite(): rect = Rect2(anchor - Vector2.ONE * 4, Vector2.ONE * 8)
	for room: Dictionary in rooms:
		if int(room.get("level", 0)) != level: continue
		var bounds := Rooms.bounds(Rooms.outline(room))
		rect = bounds if not rect.has_area() else rect.merge(bounds)
	if not _room_draft.is_empty():
		var draft := Rooms.bounds(_room_draft).grow(1.0)
		rect = draft if not rect.has_area() else rect.merge(draft)
	if rect.has_area(): _draw_build_grid(overlay, camera, rect, step, world_at)


func _draw_room_contour(overlay: Control, camera: Camera3D, rooms: Array) -> void:
	var at := func(p: Vector2) -> Vector3: return _room_wall_world(p, 0.028)
	for room in rooms:
		if int(room.get("level", 0)) != _room_level: continue
		var outline := Rooms.outline(room)
		for i in outline.size():
			_draw_grid_segment(overlay, camera, at.call(outline[i]), at.call(outline[(i + 1) % outline.size()]), OUTLINE, 1.8)
	var cursor := _room_grid_point(_room_pointer, rooms) if _room_pointer.is_finite() else Vector2.INF
	var line := _room_draft.duplicate()
	var color := SELECTED
	if cursor.is_finite():
		var closes := line.size() >= 3 and cursor.is_equal_approx(line[0])
		if closes:
			if not Rooms.contour_validation(line, rooms, _room_level, _tool == "room_platform").is_empty(): color = Color("f18b78")
			line.append(line[0])
		elif line.is_empty() or not cursor.is_equal_approx(line[-1]):
			line.append(cursor)
			if not Site.contour_error(line, false).is_empty(): color = Color("f18b78")
	for i in range(1, line.size()):
		_draw_grid_segment(overlay, camera, at.call(line[i - 1]), at.call(line[i]), color, 2.8)
	for i in _room_draft.size():
		_draw_wall_handle(overlay, camera, at.call(_room_draft[i]), OUTLINE if i == 0 else SELECTED)
	if cursor.is_finite(): _draw_wall_handle(overlay, camera, at.call(cursor), color)


func _click_room_contour(raw: Vector2, rooms: Array) -> void:
	var point := _room_grid_point(raw, rooms)
	var boundary := _room_boundary(_room_level)
	if _room_level >= 0 and not boundary.is_empty() and not Geometry2D.is_point_in_polygon(point, boundary):
		_message("Поставьте точку внутри стен выбранного этажа.")
		return
	var platform := _tool == "room_platform"
	if _room_draft.size() >= 3 and (_room_draft[0].is_equal_approx(point) or _room_draft[0].distance_to(raw) < 0.20):
		var error := Rooms.contour_validation(_room_draft, rooms, _room_level, platform)
		if not error.is_empty():
			_message(error)
			return
		if _room_level == 0 and not rooms.any(func(room: Dictionary): return int(room.get("level", 0)) == 0):
			var entries := _room_entries()
			if not entries.is_empty() and not Rooms.item_fits(_room_draft, entries[0]):
				_message("Первый контур должен включать точку входа в интерьер.")
				return
		var room := {"points": _room_draft.duplicate(), "floor": 0, "ceiling": 0, "items": [], "level": _room_level}
		if platform: room.platform = true
		rooms.append(room)
		_room_index = rooms.size() - 1
		if _commit_rooms("Построить площадку" if platform else "Замкнуть контур комнаты", rooms):
			_room_draft.clear()
			_message("Площадка готова. По открытым краям стоят перила." if platform else "Комната готова. У общей стены проход создаётся автоматически.")
		return
	var draft := _room_draft.duplicate()
	draft.append(point)
	var error := Site.contour_error(draft, false)
	if error.is_empty() and draft.size() >= 2:
		var rect := Rooms.bounds(draft)
		if maxf(rect.size.x, rect.size.y) > 16: error = "Контур комнаты должен помещаться в 16 × 16 м."
	if error.is_empty(): _room_draft = draft
	else: _message(error)


func _select_platform_rail(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	_room_rail_edge = {}
	if _room_level == 1:
		var nearest := 12.0
		for edge: Dictionary in Rooms.platform_edges(Rooms.read(_room_props)):
			for height in [0.18, 0.55, 1.02]:
				var a := _room_wall_world(edge.a, height)
				var b := _room_wall_world(edge.b, height)
				if camera.is_position_behind(a) or camera.is_position_behind(b): continue
				var hit := Geometry2D.get_closest_point_to_segment(event.position, camera.unproject_position(a), camera.unproject_position(b))
				var distance := hit.distance_to(event.position)
				if distance < nearest:
					nearest = distance
					_room_rail_edge = edge
	_refresh_cards()
	_plugin.update_overlays()
	_message("Выбери материал ограждения снизу." if not _room_rail_edge.is_empty() else INSTRUCTIONS.room_platform_rail)
	return EditorPlugin.AFTER_GUI_INPUT_STOP


func _draw_furnish_room_plan(overlay: Control, camera: Camera3D) -> void:
	var room: Dictionary = _furnish_room_preview.rooms[_room_index]
	var project := func(at: Vector2) -> Vector3: return _room_wall_world(at, 0.065)
	for zone: Rect2 in _furnish_room_preview.keep_clear:
		_draw_furnish_room_area(overlay, camera, zone, project, Color("7ccdeb"))
	var models: Array = _furnish_room_preview.get("placements", [])
	for part: Dictionary in models:
		var item := _furnish_part_item(room, part)
		var pose := _furnish_part_pose(room, part)
		if item.tool == "furnish":
			var box := RoomFurnisher.item_box(item, room)
			_draw_furnish_room_area(overlay, camera, box, project, SELECTED)
		if item.tool != "furnish" and part.slot != _furnish_selected: continue
		var lift := 0.10
		var center := _room_props.to_global(pose.origin + Vector3.UP * lift)
		if camera.is_position_behind(center): continue
		var name: String = FurnishCatalog.LABELS[part.role]
		var font := overlay.get_theme_default_font()
		var size := 15
		var width := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
		var at := camera.unproject_position(center) + Vector2(-width * 0.5, 5.0)
		overlay.draw_string_outline(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, 4, Color("223134"))
		overlay.draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, SELECTED)


func _draw_furnish_room_area(overlay: Control, camera: Camera3D, box: Rect2, project: Callable, color: Color) -> bool:
	var corners := PackedVector2Array()
	for point in Site.Math.rectangle_points(box):
		var world: Vector3 = project.call(point)
		if camera.is_position_behind(world):
			return false
		corners.append(camera.unproject_position(world))
	overlay.draw_colored_polygon(corners, Color(color, 0.22))
	corners.append(corners[0])
	overlay.draw_polyline(corners, color, 2.0, true)
	return true


func _draw_rooms(overlay: Control, camera: Camera3D) -> void:
	if _tool in ["room_balcony", "room_basement_entry"]:
		_draw_room_balcony(overlay, camera)
		return
	var rooms := Rooms.read(_room_props)
	if _tool in ROOM_GRID_TOOLS: _draw_room_floor_grid(overlay, camera, rooms)
	if _tool == "room_template" and _room_template != null:
		_draw_room_template(overlay, camera)
		return
	if _tool == "room_furnish_plan" and not _furnish_room_preview.is_empty():
		_draw_furnish_room_plan(overlay, camera)
	if _tool == "room_surface":
		_draw_room_surface(overlay, camera, rooms)
		return
	if _tool in ["furnish", "pendant"]:
		_draw_room_item(overlay, camera, rooms)
		return
	if _tool == "room_decor":
		_draw_room_shelf(overlay, camera, rooms)
		return
	if _tool == "room_window":
		if not _room_window_edge.is_empty():
			_draw_grid_segment(overlay, camera, _room_wall_world(_room_window_edge.a, 1.35),
				_room_wall_world(_room_window_edge.b, 1.35), SELECTED, 3.0)
		return
	if _tool == "room_stair":
		_draw_room_stair(overlay, camera, rooms)
		return
	if _tool == "room_split":
		_draw_room_split(overlay, camera)
		return
	if _tool == "room_wall":
		_draw_room_walls(overlay, camera, rooms)
		return
	if _tool == "room_finish":
		_draw_room_finish(overlay, camera)
		return
	if _tool == "room_passage":
		_draw_room_passage(overlay, camera, rooms)
		return
	if _tool in ["room_contour", "room_platform"]:
		_draw_room_contour(overlay, camera, rooms)
		return
	if _tool == "room_platform_rail":
		if _room_level == 1:
			for edge: Dictionary in Rooms.platform_edges(rooms):
				var color := SELECTED if edge == _room_rail_edge else OUTLINE
				_draw_grid_segment(overlay, camera, _room_wall_world(edge.a, 1.05), _room_wall_world(edge.b, 1.05), color, 2.5)
		return
	var outline := PackedVector2Array()
	var color := SELECTED
	if _tool == "room" and _room_first.is_finite() and _room_pointer.is_finite():
		var draft := Rooms.room_rect(_room_first, _room_pointer.snapped(Vector2.ONE * BUILD_GRID_MAJOR))
		outline = Rooms.outline({"bounds": draft})
		color = SELECTED if Rooms.validate_rectangle(draft, rooms, _room_level).is_empty() else Color("d97c69")
	else:
		var index := _room_index
		if index < 0 and _room_pointer.is_finite(): index = Rooms.room_at(rooms, _room_pointer, _room_level)
		if index >= 0 and index < rooms.size(): outline = Rooms.outline(rooms[index])
	if outline.is_empty(): return
	var y := _room_ceiling_y() if _tool in ["ceiling", "pendant"] else 0.025
	outline.append(outline[0])
	var points := PackedVector2Array()
	for corner in outline:
		var point := _room_wall_world(corner, y)
		if camera.is_position_behind(point): return
		points.append(camera.unproject_position(point))
	overlay.draw_polyline(points, color, 2.0, true)


func _opening_fields(wall: Node3D) -> void:
	for child in _window_controls.get_children():
		_window_controls.remove_child(child)
		child.queue_free()
	var door := _tool == "door"
	var sheet := VBoxContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window_controls.add_child(sheet)
	var tabs := TabContainer.new()
	tabs.name = "OpeningParameterTabs"
	sheet.add_child(tabs)
	var placement := _parameter_tab(tabs, "Размер и положение")
	var design := _parameter_tab(tabs, "Оформление")
	var lighting := _parameter_tab(tabs, "Ставни и свет") if not door else null
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	sheet.add_child(actions)
	var kind := Facade.Plot.placed_opening_kind(wall)
	var existing := kind == (Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW)
	_window_draft = Facade.Plot.placed_opening_options(wall, 1.0) if existing else _new_opening_draft(_facade_selection)
	var insert := _facade_opening_insert(wall, door) if existing else null
	_opening_asset = insert.scene_file_path if insert != null else ""
	if _opening_card >= 0:
		var entry := _library_part(_opening_card)
		_opening_asset = entry.get("previewPath", "")
		_style_opening(_window_draft, _opening_card, door)
		if not existing: _snap_opening_to_wall(wall, _window_draft, _facade_selection.local, door)
	var imported := not _opening_asset.is_empty()
	var specs := [
		["width", "Ширина", 0.7 if door else 0.5, Facade.Plot.wall_end(wall)],
		["height", "Высота", 1.85 if door else 0.5, Facade.Plot.wall_height(wall)],
		["center", "Вдоль стены", 0.0, Facade.Plot.wall_end(wall)],
	]
	if not door: specs.append(["bottom", "Подоконник от пола", 0.25, Facade.Plot.wall_height(wall)])
	for field: Array in specs:
		var input := _numeric_card(field[1], _window_draft[field[0]], field[2], field[3], 0.001, "м", placement)
		input.name = field[0]
		input.editable = not imported or field[0] in ["center", "bottom"]
		if not input.editable: input.tooltip_text = "Габариты модели из «Ассетов». Для своего размера выберите встроенный вариант."
		input.value_changed.connect(_window_value_changed.bind(field[0]))
	if not imported:
		_opening_option(design, "top_shape", "Форма", ["Прямая", "Арочная", "Треугольная"])
		_opening_option(design, "casing", "Наличник", ["Без наличника", "С наличником"], true)
		if door:
			_opening_option(design, "double_leaf", "Створки", ["Одна", "Две"], true)
			_opening_option(design, "handle", "Ручка", ["Латунная", "Тёмная", "Без ручки"])
		else:
			_opening_option(design, "grid", "Переплёт", ["Без переплёта", "2 × 2", "4 × 2", "3 × 3", "4 × 3"])
			_opening_option(design, "sill", "Подоконник", ["Без подоконника", "С подоконником"], true)
		var frame := Facade.Plot.piece_finish(wall, 1.0, Facade.Plot.FINISH_FRAME)
		_window_draft.frame_color = frame.get("color", Color.WHITE)
		var colors: Array = [["frame_color", "Цвет рамы", _window_draft.frame_color]]
		if door:
			var panel := Facade.Plot.piece_finish(wall, 1.0, Facade.Plot.FINISH_DOOR)
			_window_draft.panel_color = Site.DOOR_COLORS[_opening_card] if _opening_card >= 0 and _opening_card < Site.DOOR_COLORS.size() else panel.get("color", Site.DOOR_COLORS[0])
			colors.append(["panel_color", "Цвет полотна", _window_draft.panel_color])
		elif not _window_draft.get("glass_optics", false):
			colors.append(["glass_tint", "Цвет стекла", _window_draft.get("glass_tint", Facade.Plot.GLASS_TINT)])
		for item: Array in colors:
			var field := VBoxContainer.new()
			var label := Label.new()
			label.text = item[1]
			field.add_child(label)
			var picker := ColorPickerButton.new()
			picker.name = item[0]
			picker.edit_alpha = false
			picker.color = item[2]
			picker.color_changed.connect(_window_value_changed.bind(item[0]))
			field.add_child(picker)
			design.add_child(field)
	if not door:
		if not _window_draft.has("asset_outline"):
			_opening_option(design, "flower_box", "Цветочный ящик", ["Без ящика", "С ящиком"], true)
			_opening_option(lighting, "shutters", "Ставни", ["Без ставней", "Открытые", "Закрытые"])
			_opening_option(lighting, "shutter_style", "Отделка ставней", Facade.Plot.SHUTTER_STYLES.map(func(style: Array): return style[0]))
		var linked := CheckButton.new()
		linked.name = "WindowLightLink"
		linked.text = "Связать со светом комнаты"
		linked.button_pressed = _window_draft.has(Facade.Plot.WindowLight.LINK)
		lighting.add_child(linked)
	if existing:
		var move := _button("Перенести на стену…", "WorkshopSegmentButton")
		move.name = "MoveOpening"
		move.pressed.connect(func():
			_moving_opening = true
			_opening_move_hit.clear()
			_sync_facade_actions()
			_message("Выберите место на свободной стене этого дома · Esc отменяет.")
			_plugin.update_overlays())
		actions.add_child(move)
		var removal := "Убрать дверь" if door else "Убрать окно"
		var remove := _button(removal, "WorkshopSegmentButton")
		remove.name = "RemoveDoor" if door else "RemoveWindow"
		var house := wall.get_parent() as Node3D
		remove.disabled = door and _site.entrance_wall(house) == wall
		remove.tooltip_text = "Сначала назначьте другую дверь главным входом." if remove.disabled else "Закрывает проём стеной."
		remove.pressed.connect(_replace_opening.bind(wall, {}, null, removal, {}, Facade.Plot.WALL_SOLID))
		actions.add_child(remove)
		if door and not remove.disabled and int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0:
			var entrance := _button("Сделать входом", "WorkshopSegmentButton")
			entrance.name = "SetMainDoor"
			entrance.pressed.connect(_choose_entrance.bind(house, wall))
			actions.add_child(entrance)
	tabs.current_tab = mini(_opening_settings_tab, tabs.get_tab_count() - 1)
	tabs.tab_changed.connect(func(index: int): _opening_settings_tab = index)
	_window_controls.show()


func _parameter_tab(tabs: TabContainer, title: String) -> HFlowContainer:
	var form := HFlowContainer.new()
	form.name = title
	form.add_theme_constant_override("h_separation", 12)
	form.add_theme_constant_override("v_separation", 8)
	tabs.add_child(form)
	return form


func _opening_option(form: Container, key: String, title: String, values: Array, flag := false) -> void:
	var group := VBoxContainer.new()
	var label := Label.new()
	label.text = title
	group.add_child(label)
	var menu := OptionButton.new()
	menu.name = key
	for value: String in values: menu.add_item(value)
	menu.select(clampi(int(_window_draft.get(key, 0)), 0, values.size() - 1))
	menu.item_selected.connect(func(index: int): _window_value_changed(bool(index) if flag else index, key))
	group.add_child(menu)
	form.add_child(group)


func _window_value_changed(value: Variant, key: String) -> void:
	_window_draft[key] = value
	_plugin.update_overlays()


func _facade_opening_insert(wall: Node3D, door: bool) -> Node3D:
	if not door: return wall.get_node_or_null("Wall/FacadeWindow") as Node3D
	var insert := wall.get_node_or_null("Wall/FacadeDoor") as Node3D
	return insert if insert != null else wall.get_node_or_null("НаружнаяДверь/SwingLeaf/FacadeDoor") as Node3D


func _new_opening_draft(hit: Dictionary) -> Dictionary:
	var wall: Node3D = hit.wall
	var door := _tool == "door"
	var options := Site.Plot.opening_defaults(Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW)
	options.casing = true
	if not door: options.grid = 1
	if _opening_card >= 0: _style_opening(options, _opening_card, door)
	_snap_opening_to_wall(wall, options, hit.local, door)
	return options


func refresh_facade_assets() -> void:
	var card := int(_choices.get("lot_fence", 0)) if _tool == "lot_fence" else _opening_card
	var previous: String = _library_part(card).get("id", "")
	_library_parts = Facade.library_parts()
	if _tool == "roof":
		_refresh_cards()
		return
	if _tool in ROOM_PLACEMENT_TOOLS:
		_refresh_cards()
		return
	if not _tool in ["window", "door", "lot_fence", "open_contour", "wall"]: return
	if not previous.is_empty():
		var entries: Array = _library_parts.get(_tool, [])
		var index := entries.find_custom(func(part: Dictionary): return part.id == previous)
		var variant: int = -1 if index < 0 else CARDS[_tool].size() + index
		if _tool == "lot_fence": _choices.lot_fence = maxi(0, variant)
		else: _opening_card = variant
	_refresh_cards()


func _house_mesh_card(house: Node3D) -> void:
	var edit := _button("Меши дома…", "WorkshopCardButton", "MeshInstance3D")
	edit.name = "EditHouseMeshes"
	edit.pressed.connect(func():
		if is_instance_valid(house) and house.is_inside_tree():
			_plugin.open_house_mesh_authoring(_scene, house, _commit_house_mesh))
	_cards.add_child(edit)


func _commit_house_mesh(house: Node3D, part: Dictionary, mesh: Mesh, source: String) -> bool:
	if not is_instance_valid(house) or not house.is_inside_tree(): return false
	if mesh != null and (not is_instance_valid(part.node) or not house.is_ancestor_of(part.node)): return false
	var styles: Dictionary = house.get_meta(Site.STYLES, {}).duplicate(true)
	var edits: Dictionary = styles.get(HouseMeshes.EDITS, {})
	if mesh == null: edits.erase(part.key)
	else:
		edits[part.key] = HouseMeshes.part_profile(house, part.node).merged(
			{"mesh": mesh, "source": source, "label": part.label})
	if edits.is_empty(): styles.erase(HouseMeshes.EDITS)
	else: styles[HouseMeshes.EDITS] = edits
	_commit_facade("Изменить меш детали дома", [], [{"node": house, "key": Site.STYLES, "value": styles}])
	return true


func _open_facade_asset_authoring() -> void:
	if _tool == "wall":
		var picked := _facade_selection.get("wall") as Node3D
		var module := Facade.wall_module(picked)
		var size := Vector2(Site.Plot.wall_end(picked), Site.Plot.wall_height(picked)) if is_instance_valid(picked) else Vector2(4.0, 3.25)
		var depth := Site.Plot.wall_depth(picked) if is_instance_valid(picked) else Site.Plot.WALL_DEPTH_M
		_plugin.open_facade_authoring("wall", size, depth, module.scene_file_path if module != null else "")
		return
	if _tool in ["lot_fence", "open_contour"]:
		var path: String = _library_part(int(_choices.get("lot_fence", 0))).get("previewPath", "") if _tool == "lot_fence" \
			else _contour_layout().get("saved", {}).get("fence_asset", _contour_fence_asset)
		_plugin.open_facade_authoring("lot_fence", Vector2(1.60, 1.10), 0.145, path)
		return
	var kind := Site.Plot.WALL_DOOR if _tool == "door" else Site.Plot.WALL_WINDOW
	var options := Site.Plot.opening_defaults(kind).merged(_window_draft, true)
	var wall := _facade_selection.get("wall") as Node3D
	var depth := Site.Plot.wall_depth(wall) if is_instance_valid(wall) else Site.Plot.WALL_DEPTH_M
	_plugin.open_facade_authoring(_tool, Vector2(options.width, options.height), depth, _opening_asset)


func _style_opening(options: Dictionary, variant: int, door: bool) -> void:
	options.erase("asset_outline")
	options.erase("asset_hinge")
	var entry := _library_part(variant)
	var profile: Dictionary = entry.get("authoring", {})
	if not profile.is_empty():
		Facade.use_authored_profile(options, profile)
	elif not entry.is_empty():
		var size: Vector3 = entry.bounds.size
		var frame := 2.0 * Site.Plot.OPENING_BORDER if door else 0.0
		options.width = size.x + frame
		options.height = size.y + frame
		options.top_shape = 0
		options.double_leaf = false
	elif not door:
		options.top_shape = variant
		options.grid = 1 if variant == 0 else 2


func _door_landing_error(wall: Node3D, options: Dictionary, side: float) -> String:
	if int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0: return ""
	var house := wall.get_parent() as Node3D
	var balcony := Site.house_balcony(house, wall.name)
	if side <= 0.0: return "Выберите наружную стену с выходом на настил."
	var terrace := Site.contour_terrace_fits(wall, options)
	if not terrace and balcony == null: return "На этом месте двери нужен балкон или настил второго этажа."
	if not terrace and not Site.balcony_door_fits(wall, balcony.get_meta(Site.BALCONY), options):
		return "Дверь должна выходить на свободный настил. Сдвиньте точку или расширьте балкон."
	if options.get("double_leaf", false): return "Для балкона выберите одну открывающуюся створку."
	return ""


func _facade_opening_error(hit: Dictionary, options: Dictionary, door: bool) -> String:
	var wall: Node3D = hit.wall
	var error := _window_error(wall, options)
	return _door_landing_error(wall, options, hit.side) if door and error.is_empty() else error


func _window_error(wall: Node3D, options: Dictionary) -> String:
	if bool(options.get("double_leaf", false)) and float(options.width) < Facade.Plot.DOUBLE_DOOR_MIN_WIDTH:
		return "Для двух створок нужна ширина от 1,5 м."
	if not Facade.Plot.opening_fits(options, Facade.Plot.wall_height(wall)) or not Facade.Plot.opening_position_fits(options, Facade.Plot.wall_end(wall)):
		return "Проём должен помещаться в стене. Уменьшите размер или сдвиньте проём."
	var house := wall.get_parent() as Node3D
	if house != null and house.has_node(NodePath(Rooms.FLUES)):
		var half := float(options.width) * 0.5
		var first := wall.transform * Vector3(float(options.center) - half, 0, 0)
		var last := wall.transform * Vector3(float(options.center) + half, 0, 0)
		var level: int = wall.get_meta(Facade.Plot.LEVEL_META, 0)
		for shaft in Rooms.flue_areas(Rooms.read(house), level + 1):
			if Rooms.flue_intersects_opening(shaft, Vector2(first.x, first.z), Vector2(last.x, last.z)):
				return "В этой стене проходит дымоход. Сдвиньте проём."
	for piece in wall.get_parent().get_children():
		if not piece.has_meta(Site.YARD_WALL): continue
		var attachment: Dictionary = piece.get_meta(Site.YARD_WALL)
		if attachment.host == str(wall.name):
			var at := float(attachment.fraction) * Facade.Plot.wall_end(wall)
			if absf(float(options.center) - at) < Facade.Plot.opening_horizontal_margin(options) + float(attachment.depth) * 0.5:
				return "Проём пересекает примыкание стены двора."
	var rect := Facade.opening_bounds(options)
	var extra := 0.04
	if int(options.get("shutters", 0)) == 1:
		extra = maxf(extra, Facade.Plot.opening_horizontal_margin(options) - float(options.width) * 0.5)
	elif options.get("casing", false) or options.get("sill", false):
		extra += Facade.Plot.OPENING_BORDER
	rect = rect.grow_individual(extra, 0.04, extra, 0.04)
	if Facade.window_mount_conflict(wall, rect):
		return "Проём пересекает настенную деталь. Сдвиньте проём или уменьшите размер."
	return ""


func _apply_opening() -> void:
	var wall := _facade_selection.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree() or _window_draft.is_empty(): return
	var door := _tool == "door"
	var options := _window_draft.duplicate()
	if not door:
		var linked := _window_controls.find_child("WindowLightLink", true, false) as CheckButton
		var key := Facade.Plot.WindowLight.LINK
		if linked.button_pressed and not options.has(key): options[key] = Crypto.new().generate_random_bytes(12).hex_encode()
		elif not linked.button_pressed: options.erase(key)
	for name in ["width", "height", "center", "bottom"]:
		var field := _window_controls.find_child(name, true, false) as SpinBox
		if field == null or not field.editable: continue
		var raw := field.get_line_edit().text.trim_suffix(" м").strip_edges().replace(",", ".")
		if not raw.is_valid_float():
			_message("Введите размер числом в метрах.")
			return
		var value := raw.to_float()
		if not is_finite(value) or value < field.min_value or value > field.max_value:
			_message("Введите размер в пределах, указанных в поле.")
			return
		options[name] = value
	var colors := {}
	for key in ["frame_color", "panel_color"]:
		if options.has(key):
			colors[key] = options[key]
			options.erase(key)
	var error := _facade_opening_error(_facade_selection, options, door)
	if not error.is_empty():
		_message(error)
		return
	var insert: Node3D
	if not door and not _opening_asset.is_empty():
		insert = Facade.make_window_insert(wall, _opening_asset, Facade.opening_bounds(options))
		if insert == null:
			_message("Модель окна не помещается в этот проём.")
			return
	_replace_opening(wall, options, insert, "Изменить дверь" if door else "Изменить окно", colors,
		Facade.Plot.WALL_DOOR if door else Facade.Plot.WALL_WINDOW, _opening_asset if door else "")


func _decor_mount() -> Node3D:
	if _decor_path.is_empty() or _scene == null: return null
	var mount := _scene.get_node_or_null(_decor_path) as Node3D
	return mount if is_instance_valid(mount) and Facade.is_mount(mount) else null


func _decor_variant(mount: Node3D) -> int:
	var asset := Facade.mount_asset(mount)
	if asset.is_empty(): return 0
	var parts: Array = _library_parts.get("decor", [])
	var index := parts.find_custom(func(entry: Dictionary): return entry.previewPath == asset)
	return CARDS.decor.size() + index if index >= 0 else -1


func _make_decor(wall: Node3D, point: Vector3, side: float, variant: int) -> Node3D:
	var entry := _library_part(variant)
	var at := Facade.mount_position(wall, point, side)
	return Facade.make_lantern(at, side) if entry.is_empty() else Facade.make_wall_part(wall, at, side, entry.previewPath)


func _decor_target(hit: Dictionary) -> Dictionary:
	var wall: Node3D = hit.wall
	var side: float = hit.side
	var action: String = hit.get("action", _decor_placement)
	var point: Vector3 = hit.local if action == "replace" else _snap_wall_point(hit.local)
	var selected := _decor_mount()
	var source := selected if action in ["move", "copy"] else null
	var rect: Rect2
	var error := ""
	if source != null:
		var bounds := Facade.SceneAssets.mesh_bounds(source)
		var pose := Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), point)
		var box := pose * bounds
		rect = Rect2(Vector2(box.position.x, box.position.y), Vector2(box.size.x, box.size.y))
	else:
		var asset := _library_part(int(_choices.get("decor", 0)))
		var at := Vector2(point.x, point.y)
		if asset.is_empty():
			if not _lantern_preview_bounds.has_area():
				var lantern := Facade.make_lantern(Vector3.ZERO, 1.0)
				_lantern_preview_bounds = Facade.mount_bounds(lantern)
				lantern.free()
			rect = Rect2(at + _lantern_preview_bounds.position, _lantern_preview_bounds.size)
		else:
			var size: Vector3 = asset.bounds.size
			rect = Rect2(at - Vector2(size.x, size.y) * 0.5, Vector2(size.x, size.y))
			if not Facade.wall_part_fits(wall, point, asset.bounds): error = "Деталь не помещается на выбранной стене."
	if error.is_empty(): error = Facade._mount_rect_error(wall, rect, side, selected if action in ["move", "replace"] else null)
	var result := {"wall": wall, "local": point, "side": side, "action": action, "rect": rect}
	if not error.is_empty(): result.error = error
	return result


func _decor_click(hit: Dictionary, picked: Node3D = null) -> void:
	if _decor_placement.is_empty() and picked != null:
		_decor_draft.clear()
		_decor_path = _scene.get_path_to(picked)
		_selected = str(picked.get_parent().get_parent().get_meta(Site.HOUSE))
		_refresh_cards()
		_message("Деталь выбрана. Доступны замена, перенос и дублирование.")
		_plugin.update_overlays()
		return
	var wall := hit.get("wall") as Node3D
	if wall == null:
		_message(INSTRUCTIONS.decor)
		return
	var target := _decor_target(hit)
	if target.has("error"):
		_message(target.error)
		return
	_decor_draft = target
	_selected = str(wall.get_parent().get_meta(Site.HOUSE))
	_refresh_cards()
	_message("Место выбрано · Enter подтвердить · Esc отменить.")
	_plugin.update_overlays()


func _apply_decor_draft() -> void:
	if _decor_draft.has("error"):
		_message(_decor_draft.error)
		return
	var wall := _decor_draft.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var action: String = _decor_draft.get("action", "")
	var variant := int(_choices.get("decor", 0))
	if action == "replace":
		if _decor_mount() == null or _decor_variant(_decor_mount()) == variant:
			_cancel_facade_placement()
		else:
			_replace_wall_decor(variant)
		return
	var source := _decor_mount() if not action.is_empty() else null
	if not action.is_empty() and source == null: return
	var point: Vector3 = _decor_draft.local
	var side: float = _decor_draft.side
	var fresh := _make_decor(wall, point, side, variant) if source == null else source.duplicate() as Node3D
	if source != null:
		fresh.position = Facade.mount_position(wall, point, side)
		fresh.rotation.y = 0.0 if side > 0.0 else PI
	var label: String = {"copy": "Дублировать настенную деталь", "move": "Перенести настенную деталь"}.get(action, "Разместить настенную деталь")
	_install_wall_decor(wall, fresh, source if action == "move" else null, label)


func _replace_wall_decor(variant: int) -> void:
	var old := _decor_mount()
	if old == null or _decor_variant(old) == variant: return
	var wall := old.get_parent() as Node3D
	var mount := _make_decor(wall, old.position, Facade.mount_side(old), variant)
	if mount != null:
		var from := Facade.mount_light(old)
		var to := Facade.mount_light(mount)
		if from != null and to != null and old.get_script() == Facade.WallDecor:
			var settings: Dictionary = old.get("light_settings")
			if not settings.is_empty(): Facade.configure_mount_light(mount, settings)
	_install_wall_decor(wall, mount, old, "Заменить настенную деталь")


func _install_wall_decor(wall: Node3D, fresh: Node3D, old: Node3D, action: String, check_position := true) -> void:
	if fresh == null:
		_message("Модель не помещается на выбранной стене.")
		_refresh_cards()
		return
	var error := Facade.mount_error(wall, fresh, old) if check_position else ""
	if not error.is_empty():
		fresh.free()
		_message(error)
		_refresh_cards()
		return
	var same_wall := old != null and old.get_parent() == wall
	var used := 1
	if same_wall: fresh.name = old.name
	else:
		while wall.has_node(NodePath("%s%d" % [Facade.MOUNT, used])): used += 1
		fresh.name = "%s%d" % [Facade.MOUNT, used]
	var changes: Array[Dictionary] = [{"parent": wall, "added": fresh, "removed": old if same_wall else null}]
	if old != null and not same_wall:
		changes.insert(0, {"parent": old.get_parent(), "added": null, "removed": old})
	var destination := NodePath("%s/%s" % [_scene.get_path_to(wall), fresh.name])
	var selection := {"do": destination, "undo": _decor_path}
	_decor_draft.clear()
	_decor_placement = ""
	_commit_facade(action, changes, [], [], false, {}, selection)
	_message("Настенная деталь обновлена · Ctrl + Z отменяет.")


func _wall_decor_cards() -> void:
	var mount := _decor_mount()
	if mount == null: return
	for action in [["Перенести", "WallDecorMove", "ToolMove", "move"], ["Дублировать", "WallDecorCopy", "ActionCopy", "copy"]]:
		var button := _button(action[0], "WorkshopCardButton", action[2])
		button.name = action[1]
		button.pressed.connect(func():
			_decor_draft.clear()
			_decor_placement = action[3]
			_sync_facade_actions()
			_message("Выберите место на стене · Esc отменяет.")
			_plugin.update_overlays())
		_cards.add_child(button)
	var remove := _button("Убрать предмет", "WorkshopCardButton", "Remove")
	remove.name = "WallDecorRemove"
	remove.pressed.connect(func():
		_decor_draft.clear()
		_decor_placement = ""
		_commit_facade("Убрать настенную деталь", [{"parent": mount.get_parent(), "added": null, "removed": mount}])
		_message("Деталь убрана · Ctrl + Z возвращает."))
	_cards.add_child(remove)
	var light := Facade.mount_light(mount)
	if light == null: return
	var settings: Dictionary = mount.get("light_settings") if mount.get_script() == Facade.WallDecor else {}
	_light_cards(light, settings, false, func(changes: Dictionary):
		var fresh := mount.duplicate() as Node3D
		Facade.configure_mount_light(fresh, changes)
		_install_wall_decor(mount.get_parent(), fresh, mount, "Изменить настенный свет", false))


func _light_cards(light: Light3D, settings: Dictionary, ceiling: bool, apply_settings: Callable) -> void:
	var prefix := "RoomItemLight" if ceiling else "WallDecor"
	var is_spot: bool = settings.get("kind", "spot" if light is SpotLight3D else "point") == "spot"
	var type := _choice_card("Тип света", ["Точечный · во все стороны", "Прожектор · конус"], int(is_spot))
	type.name = prefix + "Kind"
	var color := ColorPickerButton.new()
	color.name = prefix + "Color"
	color.tooltip_text = "Цвет света"
	color.color = settings.get("color", light.light_color if light != null else Color("ffd38c"))
	color.edit_alpha = false
	_cards.add_child(color)
	var energy := _numeric_card("Яркость", settings.get("energy", light.light_energy if light != null else 0.95), 0.0, 12.0, 0.05, "")
	energy.name = prefix + "Energy"
	var reach := _numeric_card("Дальность", settings.get("range", Facade.WallDecor.light_range(light) if light != null else 4.1), 0.1, 24.0, 0.1, "м")
	reach.name = prefix + "Range"
	var shadows := CheckButton.new()
	shadows.name = prefix + "Shadows"
	shadows.text = "Тени"
	shadows.button_pressed = settings.get("shadows", light != null and light.shadow_enabled)
	_cards.add_child(shadows)
	var cone := HBoxContainer.new()
	_cards.add_child(cone)
	cone.visible = is_spot
	type.item_selected.connect(func(index: int): cone.visible = index == 1)
	var angle := _numeric_card("Полуугол конуса", settings.get("angle", light.spot_angle if light is SpotLight3D else 38.0), 1, 89, 1, "°", cone)
	angle.name = prefix + "Angle"
	var tilt := _numeric_card("Наклон вниз", settings.get("tilt", 90.0 if ceiling else 45.0), -90, 90, 1, "°", cone)
	tilt.name = prefix + "Tilt"
	var azimuth := _numeric_card("Поворот", settings.get("azimuth", 0.0), -180, 180, 1, "°", cone)
	azimuth.name = prefix + "Azimuth"
	var apply := _button("Применить свет", "WorkshopCardButton")
	apply.name = "RoomItemApplyLight" if ceiling else "WallDecorApplyLight"
	apply.pressed.connect(func():
		var spot := type.selected == 1
		var result := {"kind": "spot" if spot else "point", "color": color.color, "shadows": shadows.button_pressed}
		var fields := {"energy": energy, "range": reach}
		if spot: fields.merge({"angle": angle, "tilt": tilt, "azimuth": azimuth})
		for key: String in fields:
			var field: SpinBox = fields[key]
			var raw := field.get_line_edit().text.trim_suffix(field.suffix.strip_edges()).strip_edges().replace(",", ".")
			var value := raw.to_float()
			if not raw.is_valid_float() or not is_finite(value) or value < field.min_value or value > field.max_value:
				_message("Проверь числовые настройки света.")
				return
			result[key] = value
		apply_settings.call(result))
	_cards.add_child(apply)


func _draw_wall_decor(overlay: Control, camera: Camera3D) -> void:
	var selected := _decor_mount()
	if selected != null:
		var wall := selected.get_parent() as Node3D
		var box := Facade.mount_bounds(selected)
		var z := selected.position.z + Facade.mount_side(selected) * 0.025
		var edge := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
		for i in edge.size():
			var a: Vector2 = edge[i]
			var b: Vector2 = edge[(i + 1) % edge.size()]
			_draw_grid_segment(overlay, camera, wall.to_global(Vector3(a.x, a.y, z)), wall.to_global(Vector3(b.x, b.y, z)), OUTLINE, 2.1)
	var hit := _facade_hover if _decor_draft.is_empty() else _decor_draft
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var target := _decor_target(hit) if _decor_draft.is_empty() else _decor_draft
	_draw_wall_grid(overlay, camera, wall, target.side)
	var point: Vector3 = target.local
	point.z = float(target.side) * (Site.Plot.wall_depth(wall) * 0.5 + 0.025)
	var color := Color("f18b78") if target.has("error") else SELECTED
	if target.has("rect"):
		var rect: Rect2 = target.rect
		var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		for i in corners.size():
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % corners.size()]
			_draw_grid_segment(overlay, camera, wall.to_global(Vector3(a.x, a.y, point.z)), wall.to_global(Vector3(b.x, b.y, point.z)), color, 2.0)
	_draw_wall_handle(overlay, camera, wall.to_global(point), color)


func _select_facade(hit: Dictionary) -> void:
	_facade_selection = {}
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall):
		_message(INSTRUCTIONS[_tool])
		_refresh_cards()
		return
	if _tool == "balcony":
		var run := Site.balcony_wall_run(wall)
		if hit.side < 0.0 or int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0 or run.y - run.x < Site.BALCONY_MIN_WIDTH + Site.BALCONY_END_MARGIN * 2.0 - 0.001:
			_message("Выбери наружную сторону стены выше первого этажа, длиной от 2,94 м.")
			_refresh_cards()
			return
	if _tool == "window":
		var kind := Facade.Plot.placed_opening_kind(wall)
		if kind != Facade.Plot.WALL_SOLID and (kind != Facade.Plot.WALL_WINDOW or not hit.opening):
			_message("Щёлкните по стеклу или по свободной стене.")
			_refresh_cards()
			return
	if _tool == "door":
		var kind := Facade.Plot.placed_opening_kind(wall)
		var upper := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
		if kind != Site.Plot.WALL_SOLID and (not hit.opening or (kind != Site.Plot.WALL_DOOR and not (upper and kind == Site.Plot.WALL_WINDOW))):
			_message("Выберите дверь, свободную секцию или окно над балконом.")
			_refresh_cards()
			return
		if upper and kind != Site.Plot.WALL_DOOR:
			var error := _door_landing_error(wall, _new_opening_draft(hit), hit.side)
			if not error.is_empty():
				_message(error)
				_refresh_cards()
				return
	_selected = str(wall.get_parent().get_meta(Site.HOUSE))
	_facade_selection = hit
	if _tool == "decor":
		_decor_click(hit)
		return
	var hint := "Место выбрано · Enter подтвердить · Esc отменить." if _tool in ["window", "door"] else "Выберите вариант на нижней полке."
	if _tool == "balcony": hint = "Настрой балкон снизу и нажми «Применить балкон»."
	if _tool == "wall" and _editing_house_corners:
		hint = "Потяните угловую точку." if not _site.house_corner_handles(wall.get_parent(), wall).is_empty() else "Углы пока доступны на корпусе без пристройки."
	elif _tool == "wall" and not _site.house_wall_handle(wall.get_parent(), wall).is_empty():
		hint = "Потяните точку, чтобы сдвинуть стену · отделка внизу."
	_message(hint)
	_refresh_cards()


func _round_part_cards(wall: Node3D) -> void:
	if not is_instance_valid(wall) or not wall.is_inside_tree() or wall.get_meta(Site.Plot.LEVEL_META, 0) != 0: return
	var house := wall.get_parent() as Node3D
	if house.has_meta(Rooms.SHELL_META) or not house.get_meta(Site.STYLES, {}).has(Site.CONTOUR): return
	var part := Site.round_part(house, wall.name)
	if part == null and (_facade_selection.side <= 0.0 or Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_SOLID): return
	var section := VBoxContainer.new()
	_cards.add_child(section)
	var title := Label.new()
	title.text = "Круглая пристройка"
	section.add_child(title)
	var row := HBoxContainer.new()
	section.add_child(row)
	var data: Dictionary = part.get_meta(Site.ROUND_PART) if part != null else Site.ROUND_PART_DEFAULT
	var opening := Site.Plot.placed_opening_options(wall, 1.0) if part != null else {}
	var station := snappedf(float(_facade_selection.local.x), BUILD_GRID_FINE)
	var center := _numeric_card("Ось прохода", opening.get("center", station), 0.0, Site.Plot.wall_end(wall),
		BUILD_GRID_FINE, "м", row)
	center.name = "RoundPartCenter"
	var radius := _numeric_card("Радиус по верху", data.radius, 1.75, 6.0, 0.25, "м", row)
	radius.name = "RoundPartRadius"
	var height := _numeric_card("Высота стен", data.height, 3.25, 12.0, 0.25, "м", row)
	height.name = "RoundPartHeight"
	var base := _numeric_card("Толщина у пола", data.base_depth, Site.Plot.WALL_DEPTH_M, 0.95, 0.025, "м", row)
	base.name = "RoundPartBaseDepth"
	var top := _numeric_card("Высота крыши", data.roof_height, 0.75, 7.0, 0.25, "м", row)
	top.name = "RoundPartRoofHeight"
	var apply := _button("Применить круглую пристройку", "WorkshopPrimaryButton", "CheckBox")
	apply.name = "ApplyRoundPart"
	apply.pressed.connect(func():
		for field in [center, radius, height, base, top]: field.apply()
		_apply_round_part(wall, center.value, {"radius": radius.value, "height": height.value,
			"base_depth": base.value, "roof_height": top.value}))
	section.add_child(apply)
	if part != null:
		var remove := _button("Убрать круглую пристройку", "WorkshopCardButton", "Remove")
		remove.name = "RemoveRoundPart"
		remove.pressed.connect(func(): _apply_round_part(wall, 0.0, {}))
		section.add_child(remove)


func _apply_round_part(wall: Node3D, center: float, settings: Dictionary) -> void:
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var house := wall.get_parent() as Node3D
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE))
	if index < 0: return
	var old := Site.round_part(house, wall.name)
	var opening := {}
	var kind := Site.Plot.WALL_SOLID
	var added: Node3D
	if not settings.is_empty():
		if old == null and Site.Plot.placed_opening_kind(wall) != Site.Plot.WALL_SOLID: return
		kind = Site.Plot.WALL_PASSAGE
		opening = Site.Plot.opening_defaults(kind).merged({"center": center, "width": 1.5}, true)
		var error := _window_error(wall, opening)
		if not error.is_empty():
			_message(error)
			return
		var built := _site.make_round_part(plan.regions[index], wall, opening, settings)
		if built.has("error"):
			_message(built.error)
			return
		added = built.node
	elif old == null:
		return
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	if not _stage_opening(wall, opening, null, {}, kind, changes, metadata, null, "", true):
		if added != null: added.free()
		return
	changes.append({"parent": house, "added": added, "removed": old})
	_commit_facade("Изменить круглую пристройку" if added != null else "Убрать круглую пристройку", changes, metadata)
	_message("Пристройка и проход применены одним действием." if added != null else "Пристройка убрана, стена восстановлена.")


func _yard_wall_cards(selected: Node3D) -> void:
	var draw := _button("Стена двора", "WorkshopCardButton")
	draw.name = "DrawYardWall"
	draw.toggle_mode = true
	draw.set_pressed_no_signal(_drawing_yard_wall)
	draw.pressed.connect(func():
		var active := draw.button_pressed
		_stop_yard_wall()
		_drawing_yard_wall = active
		_splitting_wall = false
		_editing_house_corners = false
		_wall_drag.clear()
		_refresh_cards()
		_message("Щёлкните по наружной стене первого этажа." if active else INSTRUCTIONS.wall)
		_plugin.update_overlays())
	_cards.add_child(draw)
	if _drawing_yard_wall:
		var height := _numeric_card("Высота стены", _yard_wall_height, 1.0, 4.5, 0.125, "м")
		height.name = "YardWallHeight"
		height.value_changed.connect(func(value: float): _yard_wall_height = value)
		var depth := _numeric_card("Толщина стены", _yard_wall_depth, 0.125, 0.625, 0.125, "м")
		depth.name = "YardWallDepth"
		depth.value_changed.connect(func(value: float): _yard_wall_depth = value)
	if is_instance_valid(selected) and selected.is_inside_tree() and selected.has_meta(Site.YARD_WALL):
		var erase := _button("Убрать стену двора", "WorkshopCardButton")
		erase.pressed.connect(func():
			_facade_selection.clear()
			_facade_hover.clear()
			_commit_facade("Убрать стену двора", [{"parent": selected.get_parent(), "removed": selected, "added": null}]))
		_cards.add_child(erase)


func _stop_yard_wall() -> void:
	_drawing_yard_wall = false
	_yard_wall_start.clear()
	_yard_wall_preview.clear()


func _yard_wall_input(camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_stop_yard_wall()
		_refresh_cards()
		_message(INSTRUCTIONS.wall)
		_plugin.update_overlays()
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if not event is InputEventMouse or event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if not click and not event is InputEventMouseMotion: return EditorPlugin.AFTER_GUI_INPUT_PASS
	_camera = camera
	if _yard_wall_start.is_empty():
		var hit := Facade.pick(_site.props, Site.HOUSE, camera.project_ray_origin(event.position), camera.project_ray_normal(event.position), camera.far)
		_facade_hover = hit
		if click:
			var host := hit.get("wall") as Node3D
			if host != null and hit.side > 0.0 and not hit.opening and not host.has_meta(Site.YARD_WALL) \
					and not host.has_meta(Site.WING_PART) and int(host.get_meta(Site.Plot.LEVEL_META, 0)) == 0:
				var plan := _site.read_plan()
				var id = host.get_parent().get_meta(Site.HOUSE, "")
				var index: int = plan.index_of(id)
				if index >= 0:
					_yard_wall_start = {"host": host, "lot": plan.regions[index], "fraction": hit.local.x / Site.Plot.wall_end(host)}
					_selected = id
					_message("Щёлкните на земле, чтобы задать конец стены.")
			else:
				_message("Начните на глухом участке наружной стены первого этажа.")
	else:
		var host := _yard_wall_start.host as Node3D
		if not is_instance_valid(host) or not host.is_inside_tree():
			_stop_yard_wall()
			_refresh_cards()
			return EditorPlugin.AFTER_GUI_INPUT_PASS
		var point := _terrain_mouse_ground(camera, event.position)
		if not point.is_finite():
			_yard_wall_preview.clear()
		else:
			var span := Site.Plot.wall_end(host)
			var start := host.to_global(Vector3(float(_yard_wall_start.fraction) * span, 0, Site.Plot.wall_depth(host) * 0.5 - 0.025))
			var shift := point - _site.coords(start)
			var local := host.global_basis.inverse() * Vector3(shift.x, 0, shift.y)
			var attachment := {"host": str(host.name), "fraction": _yard_wall_start.fraction,
				"vector": Vector2(local.x, local.z).snapped(Vector2.ONE * 0.125), "height": _yard_wall_height, "depth": _yard_wall_depth}
			_yard_wall_preview = _site.yard_wall_profile(_yard_wall_start.lot, host, attachment)
			if _yard_wall_preview.has("error"): _message(_yard_wall_preview.error)
			else:
				_message("Щёлкните, чтобы поставить стену · Esc отменяет.")
				if click:
					var result := _site.make_yard_wall(_yard_wall_start.lot, host, attachment)
					if result.has("error"): _message(result.error)
					else:
						_stop_yard_wall()
						_commit_facade("Поставить стену двора", [{"parent": host.get_parent(), "added": result.node}])
						_message("Стена поставлена. Щёлкните по ней для отделки.")
	_plugin.update_overlays()
	return EditorPlugin.AFTER_GUI_INPUT_STOP if click else EditorPlugin.AFTER_GUI_INPUT_PASS


func _wall_move_input(camera: Camera3D, event: InputEvent) -> bool:
	if not _wall_drag.is_empty() and event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or (event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]):
			_wall_drag.clear()
			_message("Перемещение отменено.")
			_plugin.update_overlays()
			return true
	if _splitting_wall or not event is InputEventMouse: return false
	if event.alt_pressed or event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_wall_drag.clear()
		_plugin.update_overlays()
		return false
	var left: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if _wall_drag.is_empty():
		if not left or not event.pressed: return false
		var wall := _facade_selection.get("wall") as Node3D
		if not is_instance_valid(wall) or not wall.is_inside_tree(): return false
		var house := wall.get_parent() as Node3D
		var handle := _site.house_wall_handle(house, wall)
		if _editing_house_corners:
			var points := _site.house_corner_handles(house, wall)
			var corner := _point_handle_at(camera, points, event.position)
			if corner < 0: return false
			handle = {"point": points[corner], "corner": corner}
		elif handle.is_empty() or _point_handle_at(camera, PackedVector3Array([handle.point]), event.position) < 0: return false
		var plan := _site.read_plan()
		var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
		var at := _road_drag_ground(camera, event.position, null, handle.point.y)
		if index < 0 or not at.is_finite(): return false
		_wall_drag = {"house": house, "lot": plan.regions[index], "handle": handle, "mouse": at}
		_camera = camera
		_message("Отпустите для применения · Esc отменяет.")
		return true
	if not left and not event is InputEventMouseMotion: return false
	if not left and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_wall_drag.clear()
		_plugin.update_overlays()
		return true
	var house: Node3D = _wall_drag.house
	var handle: Dictionary = _wall_drag.handle
	var level: float = handle.point.y
	var at := _road_drag_ground(camera, event.position, null, level)
	if not is_instance_valid(house) or not house.is_inside_tree() or not at.is_finite():
		_wall_drag.clear()
		_plugin.update_overlays()
		return true
	var shift := at - (_wall_drag.mouse as Vector2)
	var preview := _site.move_house_corner(_wall_drag.lot, house, handle.corner, shift) if handle.has("corner") \
		else _site.move_house_side(_wall_drag.lot, house.get_meta(Site.STYLES), handle, shift.dot(handle.normal))
	_wall_drag.preview = preview
	_plugin.update_overlays()
	if left and not event.pressed:
		_wall_drag.clear()
		if not preview.fits:
			_message("Контур должен быть выпуклым и помещаться со свесами на участке.")
		elif preview.get("changed", not is_zero_approx(float(preview.get("delta", 0.0)))):
			_rebuild_house(house, preview.draft, "Переместить угол дома" if handle.has("corner") else "Переместить стену дома")
	return true


func _draw_wall_move(overlay: Control, camera: Camera3D, wall: Node3D) -> void:
	var house := wall.get_parent() as Node3D
	if _editing_house_corners:
		var points := _site.house_corner_handles(house, wall)
		var pending: Dictionary = _wall_drag.get("preview", {})
		var tint := SELECTED
		if not pending.is_empty():
			var corner: int = _wall_drag.handle.corner
			points[corner] += pending.moved
			if not pending.fits: tint = Color("f18b78")
			_outline(overlay, camera, pending.outline, tint)
		for at in points: _draw_wall_handle(overlay, camera, at, tint)
		return
	var handle := _site.house_wall_handle(house, wall)
	if handle.is_empty(): return
	var point: Vector3 = handle.point
	var preview: Dictionary = _wall_drag.get("preview", {})
	var color := SELECTED
	if not preview.is_empty():
		if not preview.fits: color = Color("f18b78")
		_outline(overlay, camera, preview.outline, color)
		var normal: Vector2 = handle.normal
		point += Vector3(normal.x, 0.0, normal.y) * float(preview.delta)
	_draw_wall_handle(overlay, camera, point, color)


func _draw_wall_handle(overlay: Control, camera: Camera3D, point: Vector3, color: Color) -> void:
	if not camera.is_position_behind(point):
		var pixel := camera.unproject_position(point)
		overlay.draw_circle(pixel, 9.0, Color("253733"), true, -1.0, true)
		overlay.draw_circle(pixel, 6.0, color, true, -1.0, true)


func _facade_split_error(wall: Node3D, at: float) -> String:
	var house := wall.get_parent() as Node3D
	if Site.round_part(house, wall.name) != null: return "Сначала уберите связанную круглую пристройку."
	if house.get_meta(Site.STYLES, {}).has(Site.CONTOUR):
		if house.has_meta(Rooms.SHELL_META): return "Согласуйте новый контур с планом комнат."
		if minf(at, Site.Plot.wall_end(wall) - at) < Site.CONTOUR_MIN_EDGE - 0.001:
			return "Оставьте по метру стены с каждой стороны."
	if Site.house_balcony(wall.get_parent(), wall.name) != null:
		return "Сначала убери балкон с этой стены."
	if wall.has_meta(Site.WING_PART) or wall.has_meta(Site.YARD_WALL): return "Выберите стену основного корпуса."
	for item in wall.get_parent().get_children():
		if item.has_meta(Site.YARD_WALL) and item.get_meta(Site.YARD_WALL).host == str(wall.name):
			return "Сначала уберите стену двора, привязанную к этой секции."
	return Facade.wall_split_error(wall, at)


func _split_facade_wall(hit: Dictionary) -> void:
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall): return
	var at := snappedf(hit.local.x, BUILD_GRID_FINE)
	var error := _facade_split_error(wall, at)
	if not error.is_empty():
		_message(error)
		return
	var house := wall.get_parent() as Node3D
	var styles: Dictionary = house.get_meta(Site.STYLES, {})
	if styles.has(Site.CONTOUR):
		_split_contour_facade(house, wall, styles[Site.CONTOUR], at)
		return
	var result := _site.split_house_wall(wall, at)
	if result.has("error"):
		_message(result.error)
		return
	var first: Node3D = result.pieces[0]
	var second: Node3D = result.pieces[1]
	second.name = str(wall.name) + "_Секция"
	var parent := wall.get_parent()
	_splitting_wall = false
	_facade_selection.clear()
	_facade_hover.clear()
	_decor_path = NodePath()
	_decor_placement = ""
	_commit_facade("Разделить стену", [{"parent": parent, "added": first, "removed": wall},
		{"parent": parent, "added": second}])
	_message("Стена разделена. Щёлкните по секции для отделки.")


func _split_contour_facade(house: Node3D, wall: Node3D, base: Dictionary, at: float) -> void:
	var level := int(wall.get_meta(Site.Plot.LEVEL_META, 0))
	var contour: Dictionary = base if level == 0 else base.get(Site.UPPER_CONTOUR, {})
	if contour.is_empty(): return
	var ids := Site.contour_ids(contour)
	var points: PackedVector2Array = contour.points
	var plan := _site.read_plan()
	var lot_index: int = plan.index_of(house.get_meta(Site.HOUSE))
	if lot_index < 0: return
	for i in ids.size():
		if Site.contour_wall_name(ids[i], level) != wall.name: continue
		var station := at + float(wall.get_meta(Site.CONTOUR_WALL_CUT, 0.0))
		var inserted := Site.contour_wall_point(points, i, station)
		var lot: Dictionary = plan.regions[lot_index]
		var result := _site.edit_contour(lot, _site.road_for_lot(plan.regions, lot), house, i, inserted, level)
		if result.has("error"):
			_message(result.error)
			return
		_splitting_wall = false
		_facade_selection.clear()
		_facade_hover.clear()
		_commit_facade("Разделить стену контура", [{"parent": _site.props, "added": result.node, "removed": house}])
		_message("Стена разделена по сетке · Ctrl + Z отменяет.")
		return


func _apply_facade_card(variant: int) -> void:
	var wall := _facade_selection.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree():
		if _tool in ["window", "door"]: _opening_card = variant
		_message(INSTRUCTIONS[_tool])
		_plugin.update_overlays()
		return
	if _tool == "wall":
		var part := _library_part(variant)
		if not part.is_empty():
			_apply_wall_module(wall, part)
			return
		if Facade.wall_module(wall) != null:
			_message("Отделку этой секции можно поменять в Blender.")
			return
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
	_opening_card = variant
	_refresh_cards()
	_plugin.update_overlays()
	_message("Вариант выбран · Enter подтвердить · Esc отменить.")


func _apply_wall_module(wall: Node3D, part: Dictionary) -> void:
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var house := wall.get_parent() as Node3D
	var previous := Facade.wall_module(wall)
	var profile: Dictionary = part.get("authoring", {})
	if previous == null:
		if part.is_empty(): return
		if wall.has_meta(Site.YARD_WALL) or wall.has_meta(Site.CONTOUR_CORNER):
			_message("Выбери прямую секцию наружной стены.")
			return
		if Facade.Plot.placed_opening_kind(wall) != Facade.Plot.WALL_SOLID or Site.round_part(house, wall.name) != null:
			_message("Выбери стену без окна, двери или прохода.")
			return
	var layout := {"kind": Facade.Plot.WALL_SOLID, "options": {}} if part.is_empty() \
		else Facade.wall_module_layout(profile, Facade.Plot.wall_end(wall), Facade.Plot.wall_height(wall))
	if layout.has("error"):
		_message(layout.error)
		return
	if layout.kind == Facade.Plot.WALL_PASSAGE:
		if house.has_meta(Rooms.SHELL_META):
			_message("Для секции с проходом сначала согласуй проём с планом комнат.")
			return
		if int(wall.get_meta(Facade.Plot.LEVEL_META, 0)) != 0:
			_message("Секция с проходом ставится на первом этаже.")
			return
		var error := _window_error(wall, layout.options)
		if not error.is_empty():
			_message(error)
			return
	var finish := Facade.Plot.window_wall_finish(wall)
	var next := Facade.Plot.remake_opening_wall(wall, layout.options, finish.color, finish.finish, 1.0, null, layout.kind)
	if next == null:
		_message("Не удалось собрать выбранную секцию.")
		return
	if not part.is_empty():
		var model := Facade._instantiate_part(part.previewPath)
		if model == null:
			next.free()
			_message("Модель секции отсутствует в библиотеке.")
			return
		Facade.fit_wall_module(next, model, profile)
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	_stage_facade_wall(wall, next, changes, metadata)
	_commit_facade("Вернуть обычную стену" if part.is_empty() else "Заменить секцию стены", changes, metadata)
	_message("Обычная стена восстановлена." if part.is_empty() else "Секция установлена · Ctrl + Z отменяет.")


func _replace_opening(wall: Node3D, options: Dictionary, insert: Node3D, action: String,
		colors := {}, new_kind := -1, door_asset := "") -> void:
	var kind := Facade.Plot.placed_opening_kind(wall) if new_kind < 0 else new_kind
	var is_door := kind == Facade.Plot.WALL_DOOR
	var house := wall.get_parent() as Node3D
	var balcony := Site.house_balcony(house, wall.name)
	if balcony != null:
		var profile: Dictionary = balcony.get_meta(Site.BALCONY)
		if profile.has("link") and profile.host == wall.name:
			if insert != null: insert.free()
			_message("Эта дверь связана с балконом. Сначала отключи выход в инструменте «Балкон».")
			return
	var primary := _site.entrance_wall(house)
	if kind == Facade.Plot.WALL_SOLID and primary == wall: return
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	if is_door:
		var error := _door_landing_error(wall, options, float(_facade_selection.get("side", 1.0)))
		if not error.is_empty():
			if insert != null: insert.free()
			_message(error)
			return
	if not _stage_opening(wall, options, insert, colors, kind, changes, metadata, null, door_asset): return
	if is_door:
		var entrance := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) == 0 and (primary == wall or primary == null) \
			and not wall.has_meta(Site.WING_PART) and not wall.has_meta(Site.YARD_WALL)
		metadata.append({"node": wall, "key": Site.SECONDARY_DOOR, "value": null if entrance else true})
		if entrance and not _stage_entrance(house, wall, options, changes):
			_discard_openings(changes)
			return
	elif kind == Facade.Plot.WALL_SOLID:
		metadata.append({"node": wall, "key": Site.SECONDARY_DOOR, "value": null})
	_opening_card = -1
	_commit_facade(action, changes, metadata)
	_message("Проём обновлён · Ctrl + Z отменяет.")


func _stage_opening(wall: Node3D, options: Dictionary, insert: Node3D, colors: Dictionary,
		kind: int, changes: Array[Dictionary], metadata: Array[Dictionary], source: Node3D = null,
		door_asset := "", edit_round_passage := false) -> bool:
	if not edit_round_passage and Site.round_part(wall.get_parent(), wall.name) != null:
		if insert != null: insert.free()
		_message("Проход связан с башней. Меняйте его в инструменте «Круглая пристройка».")
		return false
	if Facade.wall_module(wall) != null:
		if insert != null: insert.free()
		_message("Для отдельного проёма сначала верни обычную стену.")
		return false
	var is_door := kind == Facade.Plot.WALL_DOOR
	var upper := int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
	var shared := wall.get_parent().has_meta(Rooms.SHELL_META)
	var old_entry := wall.get_node_or_null("НаружнаяДверь")
	if shared and not upper and old_entry != null and not wall.get_meta(Site.SECONDARY_DOOR, false):
		if insert != null: insert.free()
		_message("Вход этого дома связан с анимированной дверью.")
		return false
	var finish := Facade.Plot.window_wall_finish(wall)
	var next := Facade.Plot.remake_opening_wall(wall, options, finish.color, finish.finish, 1.0,
		null if is_door else insert, kind)
	if next == null:
		if insert != null: insert.free()
		_message("Вариант не помещается в этот проём.")
		return false
	if is_door and not door_asset.is_empty():
		insert = Facade.make_door_insert(next, door_asset)
		if insert == null:
			next.free()
			_message("Габариты модели двери не совпадают с проёмом.")
			return false
	if is_door and insert != null:
		var panel := next.get_node_or_null("Wall/DoorPanel") as MeshInstance3D
		if panel == null:
			insert.free()
			next.free()
			_message("Для модели из «Ассетов» выберите одностворчатую дверь.")
			return false
		panel.hide()
		for part in panel.get_parent().get_children():
			if str(part.name).begins_with("OuterHandle") or str(part.name).begins_with("InnerHandle"):
				part.hide()
		panel.get_parent().add_child(insert)
	if source != null:
		for group in [Facade.Plot.FINISH_FRAME, Facade.Plot.FINISH_DOOR, Facade.Plot.FINISH_SHUTTERS, Facade.Plot.FINISH_PLANTER]:
			Facade.Plot.copy_piece_finish(source, next, group)
	var groups := {"frame_color": Facade.Plot.FINISH_FRAME, "panel_color": Facade.Plot.FINISH_DOOR}
	for key in colors:
		var parts := Facade.Plot.finish_parts(next, groups[key])
		if parts.is_empty(): continue
		var current := parts[0].get_active_material(0) as StandardMaterial3D
		if current.albedo_color == colors[key]: continue
		var material := current.duplicate() as StandardMaterial3D
		material.albedo_color = colors[key]
		Facade.Plot.set_initial_finish(next, material, groups[key])
	if is_door and (shared or upper or options.has("asset_hinge")) and not Rooms.animate_facade_door(next, options):
		next.free()
		_message("Для открывающейся двери выберите одну створку.")
		return false
	_stage_facade_wall(wall, next, changes, metadata)
	return true


func _stage_facade_wall(wall: Node3D, next: Node3D, changes: Array[Dictionary], metadata: Array[Dictionary]) -> void:
	var old_entry := wall.get_node_or_null("НаружнаяДверь")
	var new_entry := next.get_node_or_null("НаружнаяДверь")
	if new_entry != null: next.remove_child(new_entry)
	if new_entry != null or old_entry != null:
		changes.append({"parent": wall, "added": new_entry, "removed": old_entry})
	var new_body := next.get_node("Wall")
	changes.append({"parent": wall, "added": new_body, "removed": wall.get_node("Wall")})
	for side in [1.0, -1.0]:
		var layer := wall.get_node_or_null(NodePath(Facade.finish_name(side))) as MeshInstance3D
		if layer != null:
			var updated := Facade.finish_surface(next, side, layer.material_override, wall)
			if updated != null:
				updated.visible = Facade.wall_module(next) == null
				changes.append({"parent": wall, "added": updated, "removed": layer})
	for key in [Facade.Plot.OPENING_META, Facade.Plot.INITIAL_FINISH_META]:
		metadata.append({"node": wall, "key": key, "value": next.get_meta(key) if next.has_meta(key) else null})
	next.remove_child(new_body)
	next.free()


func _discard_openings(changes: Array[Dictionary]) -> void:
	for change in changes:
		if change.added != null: change.added.free()


func _opening_target(hit: Dictionary) -> Dictionary:
	var source := _facade_selection.get("wall") as Node3D
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(source) or not is_instance_valid(wall) or source == wall:
		return {"error": "Щёлкните по другой свободной стене этого дома."}
	if source.get_parent() != wall.get_parent() or Facade.Plot.placed_opening_kind(wall) != Facade.Plot.WALL_SOLID:
		return {"error": "Проём можно перенести на свободную стену этого дома."}
	if source.get_meta(Facade.Plot.LEVEL_META, 0) != wall.get_meta(Facade.Plot.LEVEL_META, 0):
		return {"error": "Выберите стену на том же этаже."}
	var options := Facade.Plot.placed_opening_options(source, 1.0)
	if options.is_empty(): return {"error": "Сначала выберите существующий проём."}
	var margin := Facade.Plot.opening_horizontal_margin(options)
	options.center = clampf(hit.local.x, margin, maxf(margin, Facade.Plot.wall_end(wall) - margin))
	_snap_opening_to_wall(wall, options, hit.local, options.kind == Facade.Plot.WALL_DOOR)
	var error := _facade_opening_error(hit, options, options.kind == Facade.Plot.WALL_DOOR)
	var target := {"wall": wall, "options": options}
	if error.is_empty() and _site.entrance_wall(source.get_parent()) == source:
		if wall.has_meta(Site.WING_PART) or wall.has_meta(Site.YARD_WALL):
			return {"error": "Вход в отдельную сцену интерьера привязан к основному корпусу."}
		var threshold := _site.door_frame(source.get_parent(), wall, options)
		error = _entrance_direction_error(source.get_parent(), threshold)
	if not error.is_empty(): target.error = error
	return target


func _move_opening(hit: Dictionary) -> void:
	var target := _opening_target(hit)
	if target.has("error"):
		_message(target.error)
		return
	var source: Node3D = _facade_selection.wall
	var linked := Site.house_balcony(source.get_parent(), source.name)
	if linked != null and linked.get_meta(Site.BALCONY).has("link") and linked.get_meta(Site.BALCONY).host == source.name:
		_message("Сначала отключи выход в инструменте «Балкон».")
		return
	var wall: Node3D = target.wall
	var options: Dictionary = target.options
	var house := source.get_parent() as Node3D
	var kind := Facade.Plot.placed_opening_kind(source)
	var door := kind == Facade.Plot.WALL_DOOR
	var main := door and _site.entrance_wall(house) == source
	var insert := _facade_opening_insert(source, door)
	var door_asset := insert.scene_file_path if door and insert != null else ""
	if insert != null and not door:
		insert = insert.duplicate() as Node3D
		var before := Facade.opening_rect(source)
		insert.position.x += float(options.center) - before.get_center().x
		insert.position.y += float(options.bottom) - before.position.y
	else:
		insert = null
	var changes: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	if not _stage_opening(wall, options, insert, {}, kind, changes, metadata, source, door_asset): return
	if not _stage_opening(source, {}, null, {}, Facade.Plot.WALL_SOLID, changes, metadata):
		_discard_openings(changes)
		return
	if main and not _stage_entrance(house, wall, options, changes):
		_discard_openings(changes)
		return
	if door:
		metadata.append({"node": source, "key": Site.SECONDARY_DOOR, "value": null})
		metadata.append({"node": wall, "key": Site.SECONDARY_DOOR, "value": null if main else true})
	_moving_opening = false
	_opening_move_hit.clear()
	_commit_facade("Перенести проём", changes, metadata)
	_select_facade(hit.merged({"opening": true}, true))
	_message("Проём перенесён · Ctrl + Z отменяет.")


func _choose_entrance(house: Node3D, wall: Node3D) -> void:
	if wall.has_meta(Site.WING_PART) or wall.has_meta(Site.YARD_WALL) or int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0:
		_message("Главный вход должен быть на первом этаже основного корпуса.")
		return
	var primary := _site.entrance_wall(house)
	if primary == wall: return
	var changes: Array[Dictionary] = []
	if not _stage_entrance(house, wall, Facade.Plot.placed_opening_options(wall, 1.0), changes): return
	var metadata := [{"node": wall, "key": Site.SECONDARY_DOOR, "value": null}]
	if primary != null:
		metadata.append({"node": primary, "key": Site.SECONDARY_DOOR, "value": true})
	_commit_facade("Перенести главный вход", changes, metadata)
	_message("Главный вход перенесён.")


func _entrance_direction_error(house: Node3D, threshold: Transform3D) -> String:
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return "Участок дома недоступен."
	var road := _site.road_for_lot(plan.regions, plan.regions[index])
	if road.is_empty(): return ""
	var at := Vector2(threshold.origin.x, threshold.origin.z) - _site.origin
	var toward_street := Site.Math.road_curve(road).get_closest_point(at) - at
	var outward := Vector2(threshold.basis.z.x, threshold.basis.z.z)
	return "Главный вход должен выходить в сторону улицы." if toward_street.dot(outward) <= 0.0 else ""


func _stage_entrance(house: Node3D, wall: Node3D, options: Dictionary, changes: Array[Dictionary]) -> bool:
	var threshold := _site.door_frame(house, wall, options)
	var previous := _site.entrance_frame(house)
	if threshold.is_equal_approx(previous): return true
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE, ""))
	if index < 0: return false
	var lot: Dictionary = plan.regions[index]
	var road := _site.road_for_lot(plan.regions, lot)
	if not road.is_empty():
		var at := Vector2(threshold.origin.x, threshold.origin.z) - _site.origin
		var toward_street := Site.Math.road_curve(road).get_closest_point(at) - at
		var outward := Vector2(threshold.basis.z.x, threshold.basis.z.z)
		if toward_street.dot(outward) <= 0.0:
			_message("Главный вход должен выходить в сторону улицы.")
			return false
	if not road.is_empty() or lot.get("free_placement", false):
		var approach := _site.build_approach(house, road, lot, threshold)
		if approach == null:
			_message("К новому порогу не помещается сухой подход. Сдвиньте дверь ближе к прежнему месту.")
			return false
		changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход")})
		_site.stage_apron_connection(house, lot, approach, changes, threshold)
	var local := house.transform.affine_inverse() * threshold
	var entry := house.get_node_or_null(NodePath(Rooms.ENTRY)) as EmberInteract
	var landing := house.get_node_or_null(NodePath(Rooms.RETURN)) as EmberRegion
	if entry != null:
		var moved := entry.duplicate() as EmberInteract
		moved.transform = local.translated_local(Vector3(0.0, 0.76, 0.25))
		changes.append({"parent": house, "added": moved, "removed": entry})
	if landing != null:
		var moved := landing.duplicate() as EmberRegion
		moved.transform = local.translated_local(Vector3(0.0, 0.0, 0.52))
		changes.append({"parent": house, "added": moved, "removed": landing})
	return true


func _edit_contour_roof(house: Node3D, draft: Dictionary, action: String) -> void:
	var saved: Dictionary = house.get_meta(Site.STYLES)
	var styles := saved.merged(draft, true)
	if saved == styles: return
	var plan := _site.read_plan()
	var index: int = plan.index_of(house.get_meta(Site.HOUSE))
	var old_roof := house.get_node_or_null("PlotRoof") as Node3D
	var floor := house.get_node_or_null("PlotFloor") as Node3D
	if index < 0 or old_roof == null or floor == null: return
	var floor_y := house.position.y if house.has_meta(Rooms.SHELL_META) else (house.transform * floor.position).y
	if styles[Site.CONTOUR].has(Site.UPPER_FLOOR):
		var error := Site.upper_floor_error(plan.regions[index], styles, Site.upper_floor_outline(styles))
		if not error.is_empty():
			_message(error)
			_refresh_cards()
			return
	var result := _site.make_contour_roof(plan.regions[index], styles, floor_y)
	if result.has("error"):
		_message(result.error)
		_refresh_cards()
		return
	var roof := result.node as Node3D
	var canopy := _site.make_canopy_supports(styles, floor_y)
	if canopy.has("error"):
		roof.free()
		_message(canopy.error)
		_refresh_cards()
		return
	var relative := house.transform.affine_inverse()
	roof.transform = relative * roof.transform
	var changes: Array[Dictionary] = [{"parent": house, "removed": old_roof, "added": roof}]
	var previous := house.get_node_or_null(NodePath(Site.CANOPY_SUPPORTS)) as Node3D
	var supports := canopy.get("node") as Node3D
	if supports != null: supports.transform = relative * supports.transform
	if previous != null or supports != null:
		changes.append({"parent": house, "removed": previous, "added": supports})
	var chimney_error := _update_roof_flues(house, roof, changes)
	if not chimney_error.is_empty():
		roof.free()
		if supports != null: supports.free()
		_message(chimney_error)
		_refresh_cards()
		return
	var metadata := [{"node": house, "key": Site.STYLES, "value": styles}]
	var properties: Array = []
	var cutaway := house.get_node_or_null("ВнутриДома") as EmberCutawayVolume
	var rooms := house.get_node_or_null(NodePath(Rooms.NAME)) as Node3D
	if cutaway != null and rooms != null:
		var cover := Site.room_cover_paths(roof, cutaway, rooms)
		properties = [{"node": cutaway, "property": &"roof_path", "value": cover.roof_path},
			{"node": cutaway, "property": &"ceiling_paths", "value": cover.ceiling_paths}]
	_roof_straight_from = -1
	_roof_straight_hover = -1
	_commit_facade(action, changes, metadata, [], false, {}, {}, properties)
	_message("Крыша обновлена · Ctrl + Z отменяет · Ctrl + S сохраняет сцену.")


func _edit_house_style(variant: int, dimensions: Dictionary = {}) -> void:
	var house := _site.find_piece(Site.HOUSE, _selected)
	if house == null: return
	var saved: Dictionary = house.get_meta(Site.STYLES)
	if saved.has(Site.CONTOUR):
		_edit_contour_roof(house, {"roof": variant}.merged(dimensions, true), "Изменить отделку крыши")
		return
	var styles := saved.merged({"roof_shape": Site.roof_shape(saved), "roof": variant}, true).merged(dimensions, true)
	if saved == styles: return
	var settings := _site.house_settings(styles)
	if settings.roof_shape == Site.Layout.ROOF_GABLE and settings.roof_height_m < 1.0 \
			and (int(styles.get("dormer", 0)) > 0 or bool(styles.get("gable_window", false))):
		_refresh_cards()
		_message("Для чердачного окна нужна высота крыши от 1 м.")
		return
	var metadata := [{"node": house, "key": Site.STYLES, "value": styles}]
	var plan := _site.read_plan()
	var lot: Dictionary = plan.regions[plan.index_of(_selected)]
	var output := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles, house)
	if output.has("error"):
		_message(output.error)
		return
	var preview: Node3D = output.node
	var changes: Array[Dictionary] = []
	var main := house.get_node("PlotRoof") as Node3D
	var fresh := preview.get_node("PlotRoof") as Node3D
	var align := main.transform * fresh.transform.affine_inverse()
	for name in ["PlotRoof", "WingRoof"]:
		var installed := house.get_node_or_null(name) as Node3D
		var roof := preview.get_node_or_null(name) as Node3D
		if installed == null or roof == null: continue
		preview.remove_child(roof)
		roof.transform = align * roof.transform
		changes.append({"parent": house, "added": roof, "removed": installed})
	preview.free()
	if not changes.is_empty():
		var chimney_error := _update_roof_flues(house, changes[0].added, changes)
		if not chimney_error.is_empty():
			for change in changes: change.added.free()
			_message(chimney_error)
			_refresh_cards()
			return
	_commit_facade("Обновить крышу", changes, metadata)
	_message("Крыша обновлена.")


func _update_roof_flues(house: Node3D, roof: Node3D, changes: Array[Dictionary]) -> String:
	var installed := house.get_node_or_null(NodePath(Rooms.FLUES))
	if installed == null: return ""
	var rooms := Rooms.read(house)
	var basement := Rooms.read_basement(house)
	var storeys: PackedFloat32Array = house.get_meta(Rooms.SHELL_STOREYS_META, PackedFloat32Array())
	var profiles := Rooms.stair_profiles(rooms, Rooms.read_stair(house), basement, storeys)
	if profiles.has("error"): return profiles.error
	var chimney := Rooms.flues(rooms, roof, profiles, basement.get("depth", Rooms.STOREY_HEIGHT), storeys,
		Rooms.flue_facade_openings(house))
	if chimney.has("error"): return chimney.error
	changes.append({"parent": house, "removed": installed, "added": chimney.node})
	if chimney.node != null:
		for detail in Rooms.decorative_chimney(roof): detail.visible = false
	return ""


func _mesh_edit_house(node: Node, targets: Array[Node3D], force := false) -> void:
	while is_instance_valid(node) and node != _scene:
		if node is Node3D and node.has_meta(Site.HOUSE):
			if (force or not HouseMeshes.edits(node).is_empty()) and not targets.has(node):
				targets.append(node)
			return
		node = node.get_parent()


func _refresh_house_meshes(houses: Array[Node3D]) -> void:
	for house in houses:
		if is_instance_valid(house) and house.is_inside_tree():
			HouseMeshes.apply(house)


func _commit_facade(label: String, changes: Array[Dictionary], metadata: Array = [], materials: Array = [],
		refresh_streets := false, excavation := {}, decor_selection := {}, properties: Array = []) -> void:
	var mesh_houses: Array[Node3D] = []
	for record in changes:
		_mesh_edit_house(record.parent, mesh_houses)
		_mesh_edit_house(record.get("removed"), mesh_houses)
		_mesh_edit_house(record.get("added"), mesh_houses)
	for record in metadata:
		var needs_mesh_apply: bool = record.key == Site.STYLES and record.value is Dictionary and record.value.has(HouseMeshes.EDITS)
		_mesh_edit_house(record.node, mesh_houses, needs_mesh_apply)
	var history := _plugin.get_undo_redo()
	history.create_action(label, UndoRedo.MERGE_DISABLE, _scene)
	if not excavation.is_empty():
		history.add_do_method(self, "_apply_terrain_excavation", _site.terrain, excavation, true)
		history.add_undo_method(self, "_apply_terrain_excavation", _site.terrain, excavation, false)
	for change in changes:
		var added: Node = change.get("added")
		var removed: Node = change.get("removed")
		refresh_streets = refresh_streets or _affects_road_finish(added) or _affects_road_finish(removed)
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
	for item in properties:
		history.add_do_property(item.node, item.property, item.value)
		history.add_undo_property(item.node, item.property, item.node.get(item.property))
	if not decor_selection.is_empty():
		history.add_do_method(self, "_restore_decor_selection", _scene, decor_selection.do)
		history.add_undo_method(self, "_restore_decor_selection", _scene, decor_selection.undo)
	if not mesh_houses.is_empty():
		history.add_do_method(self, "_refresh_house_meshes", mesh_houses)
		history.add_undo_method(self, "_refresh_house_meshes", mesh_houses)
	history.add_do_method(self, "_refresh_facade_view", _scene, refresh_streets)
	history.add_undo_method(self, "_refresh_facade_view", _scene, refresh_streets)
	history.commit_action()


func _restore_decor_selection(scene: Node, path: NodePath) -> void:
	if _scene != scene or _tool != "decor": return
	_decor_draft.clear()
	_decor_path = path
	_decor_placement = ""
	var mount := _decor_mount()
	if mount != null: _selected = str(mount.get_parent().get_parent().get_meta(Site.HOUSE))


func _apply_terrain_excavation(terrain: Terrain3D, patch: Dictionary, forward: bool) -> void:
	if not is_instance_valid(terrain): return
	if patch.has("close"): Site.BasementGround.apply(terrain, patch, forward)
	else: Watercourse.apply(terrain, patch, forward)


func _swap_facade_node(scene: Node, parent: Node, removed: Node, added: Node3D) -> void:
	if removed != null: parent.remove_child(removed)
	if added != null: Facade.Plot.attach(scene, parent, added)


func _affects_road_finish(node: Node) -> bool:
	return node != null and (node.has_meta(Site.ROAD) or node.has_meta(Site.Plot.BRIDGE_AXES_META)
		or node.has_meta(Site.HOUSE) or node.has_meta(Site.LOT_FENCE) or node.has_meta(Site.TERRACE)
		or node.has_meta(Roadside.TAG) or node.has_meta(Levels.TAG) or node.name == &"Подход")


func _refresh_facade_view(scene: Node, refresh_streets: bool) -> void:
	if refresh_streets:
		var map := scene as EmberMapLoader
		if map == null: map = scene.get_node_or_null("Map") as EmberMapLoader
		if map != null: map.queue_native_road_finish()
	if _active:
		if scene == _scene and _site != null: _site.refresh_decks()
		if scene == _scene and _tool in ["room_balcony", "room_basement_entry"] and not _room_balcony_edge.is_empty():
			var edge := _room_balcony_edge
			if not Rooms.exterior_edges(Rooms.read(_room_props), _room_level).any(func(item: Dictionary): return item == edge):
				_room_balcony_edge.clear()
		if scene == _scene and _mode == 2 and _site != null:
			var house := _site.find_piece(Site.HOUSE, _selected)
			var host := house if house != null and house.has_meta(Rooms.SHELL_META) else null
			if _room_props != host: _set_mode(2)
		if scene == _scene and _room_props != null:
			_room_basement_depth = Rooms.read_basement(_room_props).get("depth", Rooms.STOREY_HEIGHT)
			_sync_room_slice()
			if _tool == "room_stair":
				_room_stair_width = _room_saved_stair().get("width", _room_stair_width)
		if scene == _scene and _tool == "room_platform_rail" and not _room_rail_edge.is_empty():
			if _room_rail_edge not in Rooms.platform_edges(Rooms.read(_room_props)): _room_rail_edge = {}
		if scene == _scene and _tool == "room_passage": _reload_room_passage()
		if scene == _scene and _tool == "room_finish" and not _room_finish_target.is_empty():
			var wall := _room_finish_target
			var edges := Rooms.partitions(Rooms.read(_room_props), _room_level)
			if not edges.any(func(edge: Dictionary): return edge.owners == wall.owners and edge.a.is_equal_approx(wall.a) and edge.b.is_equal_approx(wall.b)):
				_room_finish_target.clear()
			_room_finish_hover.clear()
		if scene == _scene and _tool == "bridge" and not _bridge_edit_path.is_empty():
			var selected := _site.props.get_node_or_null(_bridge_edit_path) as StaticBody3D
			_bridge_rail_target = selected
			if selected != null and selected.get_instance_id() != _bridge_loaded_id:
				_load_bridge_settings()
				_refresh_bridge_profile()
		if scene == _scene and _tool == "roadside" and not _row_settings.is_empty():
			var saved := Roadside.row(_site.props, _row_settings.id)
			if saved != _row_source:
				_row_source = saved
				_row_settings = saved.get_meta(Roadside.TAG).duplicate(true) if saved != null else {}
				_row_layout = {}
			_preview_roadside()
		if scene == _scene and _tool == "lot" and not _lot_edit.is_empty():
			var current: Resource = Site.Plan.read(_site.map)
			if current != _lot_edit_source:
				var index: int = current.index_of(_lot_edit.id) if current != null else -1
				_lot_edit = current.regions[index].duplicate(true) if index >= 0 else {}
				_lot_edit_source = current
				_lot_edit_error = ""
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
	var bank_ids := PackedStringArray()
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
		if _parallel_canal.button_pressed:
			built.region.curb_style = "granite"
			bank_ids.append(id)
		changed[id] = built.region
		changes.append({"parent": _site.props, "added": built.node})
	if error.is_empty():
		plan.upgrade_local_layers()
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	var excavation := {}
	if error.is_empty() and not bank_ids.is_empty():
		var canal := Canal.stage(_site, plan, layout, gap, bank_ids)
		if canal.has("error"): error = canal.error
		else:
			changes.append({"parent": _site.props, "added": canal.node})
			excavation = canal.patch
	if not error.is_empty():
		for change in changes: change.added.free()
		_message(error)
		return
	_commit_road_plan("Построить канал" if not bank_ids.is_empty() else "Проложить две параллельные улицы",
		plan, changed, changes, excavation)
	_reset_pointer()
	_refresh_cards()
	_message("Канал и две береговые улицы готовы." if not bank_ids.is_empty() else "Две улицы готовы. Каждую можно править через «Точки дороги».")


func _stage_canal_axis(old: Path3D, points: PackedVector2Array, gaps := PackedFloat32Array()) -> Dictionary:
	var plan := _site.read_plan()
	var previous: Array = plan.regions.duplicate(true)
	var guide := _canal_guide(plan, old)
	var ids: PackedStringArray = old.get_node("Берега").bank_road_ids
	if guide.is_empty() or ids.size() != 2 or plan.index_of(ids[0]) < 0 or plan.index_of(ids[1]) < 0:
		return {"error": "В плане не найдены направляющая и обе улицы канала."}
	var first: float = plan.regions[plan.index_of(ids[0])].parameters.width_m
	var last: float = plan.regions[plan.index_of(ids[1])].parameters.width_m
	if gaps.is_empty(): gaps = guide.get("gap_profile_m", PackedFloat32Array())
	var layout := Site.Math.parallel_roads(points, first, guide.gap_m, _site.extent, last, gaps)
	if layout.has("error"): return layout

	var target_id := "@/" + str(_site.props.get_path_to(old))
	var records := Watercourse.canal_records(plan, target_id)
	var cuts: Array[Node3D] = [old]
	var exclude := {target_id: true}
	for river in records:
		var node := _site.find_piece(Watercourse.TAG, river.id)
		if node == null: return {"error": "В сцене отсутствует связанное русло «%s»." % river.name}
		cuts.append(node)
		exclude[river.id] = true
	var restored := Watercourse._restore_cuts(_site.terrain, cuts, true)
	if restored.has("error"): return restored

	var changes: Array[Dictionary] = []
	_site.terrain_draft = restored.heights
	var result := _rebuild_canal_axis(plan, previous, guide, layout, ids, old, records, exclude, changes)
	_site.terrain_draft = {}
	if result.has("error"):
		for change in changes: change.added.free()
	return result


func _rebuild_canal_axis(plan: Resource, previous: Array, guide: Dictionary, layout: Dictionary,
		ids: PackedStringArray, old: Path3D, records: Array[Dictionary], exclude: Dictionary,
		changes: Array[Dictionary]) -> Dictionary:
	var roads := {}
	for side in ids.size():
		var id := ids[side]
		var index: int = plan.index_of(id)
		var road: Dictionary = plan.regions[index]
		var next: Dictionary = layout.roads[side]
		var built := _site.make_road(id, next.points_m, _site.road_style(road), {}, next.corner_radii_m)
		if built.has("error"): return built
		changes.append({"parent": _site.props, "removed": _site.find_piece(Site.ROAD, id), "added": built.node})
		if road.has("curb_style"): built.region.curb_style = road.curb_style
		if road.has("bank_guide"):
			built.region.bank_guide = guide.merged({"points_m": layout.center.points_m,
				"corner_radii_m": layout.center.corner_radii_m, "gap_profile_m": layout.gap_profile_m}, true)
			if layout.gap_profile_m.count(0.0) == layout.gap_profile_m.size():
				built.region.bank_guide.erase("gap_profile_m")
		roads[id] = built.region
		plan.regions[index] = built.region

	var heights := _site.terrain_draft
	var relocated: bool = layout.center.points_m != guide.points_m or layout.center.corner_radii_m != guide.corner_radii_m
	var original := {"node": old, "heights": heights, "exclude": exclude}
	if not relocated:
		original.level = old.to_global(old.curve.get_point_position(0)).y - _site.props.global_position.y
	var canal := Canal.stage(_site, plan, layout, guide.gap_m, ids, original)
	if canal.has("error"): return canal
	changes.append({"parent": _site.props, "removed": old, "added": canal.node})
	var cut: Dictionary = canal.patch
	for index in cut.cells.size():
		heights[Vector2i(cut.cells[index])] = cut.after[index]
	var error := _update_road_dependents(plan, previous, roads, changes)
	if not error.is_empty(): return {"error": error}
	var target := Watercourse._node_target(_site, canal.node, "@/" + str(_site.props.get_path_to(old)))
	if target.is_empty(): return {"error": "Не удалось построить поверхность канала."}
	target.relocated = relocated
	var rivers := Watercourse.stage_canal_rivers(_site, plan, records, target, heights)
	if rivers.has("error"): return rivers
	for change in rivers.changes:
		change.new.name = change.old.name
		changes.append({"parent": _site.props, "removed": change.old, "added": change.new})
	var water: Array[PackedVector2Array] = [target.outline + PackedVector2Array([target.outline[0]])]
	for river: Dictionary in rivers.profiles.values():
		water.append(river.axis.get_baked_points())
	var preview_roads := roads.duplicate()
	for id in ids: preview_roads[id] = roads[id].merged({"canal_bank": true})
	return {"plan": plan, "roads": roads, "preview_roads": preview_roads, "changes": changes,
		"patch": rivers.transaction, "id": "", "water": water, "axis": Site.Math.road_curve(layout.center)}


func _commit_road_plan(label: String, plan: Resource, changed: Dictionary, changes: Array[Dictionary], excavation := {}) -> void:
	_stage_road_medians(plan, changed, changes)
	_commit_facade(label, changes, [
		{"node": _site.map, "key": Site.Plan.META, "value": plan},
		{"node": _site.map, "key": Site.ORIGIN, "value": _site.origin},
	], [], false, excavation)


func _build_road(points: PackedVector2Array, id := "", join := {}, moving_point := false,
		radii := PackedFloat32Array(), finish := {}, lifts := PackedFloat32Array(), structure := {}, edit := {}) -> void:
	var staged := _stage_road(points, id, join, moving_point, radii, finish, lifts, structure, edit)
	if staged.has("error"):
		_message(staged.error)
		return
	var editing_corner := _tool == "road_points" and not radii.is_empty()
	var action := "Построить кольцо" if staged.loop else ("Собрать перекрёсток" if staged.new_road and staged.crossing else "Проложить улицу")
	if _tool == "road_points":
		action = "Изменить угол дороги" if editing_corner else ("Сдвинуть точку дороги" if moving_point else "Изменить профиль дороги")
	_commit_road_plan(action, staged.plan, staged.roads, staged.changes)
	var corner := _corner_index
	_reset_pointer()
	_corner_index = corner
	_selected = staged.id
	_refresh_cards()
	if _tool == "road_points":
		_message("Дорога, примыкания и подходы обновлены.")
	elif staged.roads[staged.id].get("road_structure", {}).has("quay_entry"):
		_message("Дорога привязана к набережной. Точки и отделку можно изменить.")
	elif staged.roads[staged.id].get("road_structure", {}).get("span", false):
		_message("Дорога через перепад готова. В «Точках дороги» можно сменить опору и отделку.")
	else:
		_message("Перекрёсток готов." if staged.crossing else "Улица готова. «Участок» ориентирует дом по её краю.")


func _stage_junction(draft: Dictionary) -> Dictionary:
	return _stage_road(draft.points, draft.road.id, {}, true, draft.radii, {}, PackedFloat32Array(), {},
		{"junction": {"source": draft.junction.source, "other": draft.junction.other, "point": draft.points[draft.index]}})


func _quay_road_structure(points: PackedVector2Array, structure: Dictionary, detect: bool, draft := {}) -> Dictionary:
	var saved: Dictionary = structure.get("quay_entry", {})
	if saved.is_empty() and not detect: return structure
	var entry := Levels.road_quay_entry(_site, points, saved,
		draft if saved.is_empty() or saved.get("level") == draft.get("id") else {})
	if entry.has("error"): return entry
	if entry.is_empty(): return structure
	return {"auto_arch": false, "finish": 6}.merged(structure, true).merged(
		{"span": entry.elevated or structure.get("span", false), "quay_entry": entry}, true)


func _stage_road(points: PackedVector2Array, id: String, join: Dictionary, moving_point: bool,
		radii: PackedFloat32Array, finish := {}, lifts := PackedFloat32Array(), structure := {}, edit := {}) -> Dictionary:
	var plan := _site.read_plan()
	var junction: Dictionary = edit.get("junction", {})
	var styles: Dictionary = edit.get("styles", {})
	var old_regions: Array = plan.regions.duplicate(true)
	var index: int = plan.index_of(id) if not id.is_empty() else -1
	if index < 0:
		id = _next_id(plan, "road")
	else:
		if join.is_empty(): join = plan.regions[index].get("road_end_join", plan.regions[index].get("road_join", {}))
		if finish.is_empty(): finish = plan.regions[index].get("road_finish_join", {})
	var loop: bool = _tool == "ring" or (index >= 0 and plan.regions[index].get("closed_loop", false))
	var host := {}
	if not join.is_empty():
		var host_index: int = plan.index_of(join.host)
		if host_index < 0:
			return {"error": "Главная дорога больше недоступна."}
		host = plan.regions[host_index]
		if not join.has("end"):
			var direction_error := Site.Math.road_branch_error(host, join.fraction, points, _opposite_points(plan, join))
			if not direction_error.is_empty():
				return {"error": direction_error}
	var editing_corner := _tool == "road_points" and not radii.is_empty()
	var style := int(_choices.get(_tool, 0))
	if index >= 0 and (moving_point or editing_corner or not styles.is_empty()):
		style = int(styles.get(id, _site.road_style(plan.regions[index])))
	if index >= 0:
		if radii.is_empty(): radii = Site.Math.road_radii(plan.regions[index])
		if lifts.is_empty(): lifts = plan.regions[index].get("road_lift_m", PackedFloat32Array())
		structure = plan.regions[index].get("road_structure", {}).merged(structure, true)
	if not loop:
		structure = _quay_road_structure(points, structure,
			index < 0 and _tool in ["road", "curve"] and lifts.count(0.0) == lifts.size())
		if structure.has("error"): return structure
	if index < 0 and _tool in ["road", "curve"] and not structure.has("quay_entry"):
		var draft := {"points_m": points, "parameters": {"width_m": 6.0 if style >= Site.ROAD_SURFACES.size() else 3.0, "edge_m": 0.5},
			"road_structure": structure, "road_end_join": join, "road_finish_join": finish}
		if not radii.is_empty() and radii.count(-1.0) != radii.size(): draft.corner_radii_m = radii
		if lifts.count(0.0) != lifts.size(): draft.road_lift_m = lifts
		var crossing := _site.through_crossing(draft, _site.road_crossings(draft, old_regions), old_regions)
		if not crossing.is_empty(): return _stage_through_road(plan, crossing, style, join, finish)
	var output := {}
	if index >= 0 and plan.regions[index].has("wall_join"):
		if moving_point:
			return {"error": "Эта дорога следует за подпорной стеной. Для продолжения добавьте отдельный отрезок."}
		var binding: Dictionary = plan.regions[index].wall_join
		var wall := _site.find_piece(Site.WALL_ID, binding.host)
		if wall == null:
			return {"error": "Подпорная стена для дороги отсутствует."}
		output = Grade.road_along_wall(_site, wall, id, style, binding)
	else:
		if index >= 0 and (moving_point or editing_corner) and _canal_bank_street(id):
			return {"error": "Береговая улица держит кромку канала. Продолжите её от свободного конца."}
		var finish_error := _road_finish_error(plan, finish, points)
		if not finish_error.is_empty(): return {"error": finish_error}
		if join.has("end") and lifts.is_empty() and host.has("road_lift_m") and not structure.get("span", false):
			lifts.resize(points.size())
			lifts[0] = host.road_lift_m[0 if join.end == 0 else -1]
		var finish_host := _road_link_host(plan, finish)
		var saved_width := 0.0
		var widths: PackedFloat32Array = edit.get("point_widths", PackedFloat32Array())
		if index >= 0:
			if not edit.get("resize", false) or not styles.has(id):
				saved_width = float(plan.regions[index].parameters.width_m)
			if not edit.has("point_widths"):
				widths = Site.Math.road_widths_for_points(plan.regions[index], points)
		output = _site.make_road(id, points, style, join, radii, host, loop, finish, lifts, structure, finish_host,
			true, saved_width, widths)
	if output.has("error"):
		return {"error": output.error}
	var passage := _site.road_passage(output.region, old_regions)
	if not passage.has("error") and output.node.has_node("RoadMasonry"):
		for region: Dictionary in old_regions:
			if region.kind != "road" or region.id == id or not region.get("enabled", true): continue
			if not Rect2(region.bounds).intersects(Rect2(output.region.bounds)): continue
			passage = _site.road_passage(region, [output.region], output.node)
			if passage.has("error"):
				passage.error = "Кладка сужает нижний проезд. Измените число арок или положение дороги."
				break
	if passage.has("error"):
		output.node.free()
		return {"error": passage.error, "passage": passage}
	if index < 0 and join.has("end") and _canal_bank_street(join.host):
		var bank_road := _site.find_piece(Site.ROAD, join.host) as MeshInstance3D
		output.region.curb_style = host.get("curb_style", RoadFinish.default_curb_style(bank_road))
	if index >= 0:
		for key in ["bank_guide", "curb_style", "ring_curb_offset_m"]:
			if plan.regions[index].has(key): output.region[key] = plan.regions[index][key]
		plan.regions[index] = output.region
	else:
		plan.regions.append(output.region)
	var changes: Array[Dictionary] = [{"parent": _site.props, "added": output.node, "removed": _site.find_piece(Site.ROAD, id)}]
	var changed_roads := {id: output.region}
	var conflict := {}
	var error := _update_road_dependents(plan, old_regions, changed_roads, changes, conflict, {}, edit) if index >= 0 else ""
	if error.is_empty() and (not junction.is_empty() or not styles.is_empty()):
		var affected: Array = [junction.source, junction.other] if not junction.is_empty() else styles.keys()
		for arm_id in affected:
			if arm_id == id: continue
			var arm_passage := _site.road_passage(changed_roads[arm_id], plan.regions)
			if arm_passage.has("error"):
				conflict.passage = arm_passage
				error = arm_passage.error
				break
	var previous_finish: Dictionary = old_regions[index].get("road_finish_join", {}) if index >= 0 else {}
	if (index < 0 and (loop or join.has("end") or join.has("opposite"))) or finish != previous_finish:
		for lot: Dictionary in plan.regions:
			if lot.kind == "construction" and _road_crosses_lot(output.region, lot, plan.regions):
				error = "Улица пересекает участок «%s»." % lot.name
				break
	if error.is_empty():
		plan.upgrade_local_layers()
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	if not error.is_empty():
		for change in changes: change.added.free()
		conflict.error = error
		return conflict
	return {"plan": plan, "roads": changed_roads, "changes": changes, "id": id,
		"loop": loop, "new_road": index < 0, "crossing": join.has("opposite")}


func _stage_through_road(plan: Resource, crossing: Dictionary, style: int, start: Dictionary, finish: Dictionary) -> Dictionary:
	if crossing.has("error"): return crossing
	var changes: Array[Dictionary] = []
	var changed := {}
	var joins := {"host": crossing.host.id, "fraction": crossing.fraction}
	var left_finish := {"host": start.host, "fraction": float(start.end)} if start.has("end") else {}
	var error := ""
	var first := ""
	for side in 2:
		var arm: Dictionary = crossing.arms[side]
		var end := left_finish if side == 0 else finish
		error = _road_finish_error(plan, end, arm.points)
		if not error.is_empty(): break
		var id := _next_id(plan, "road")
		var built := _site.make_road(id, arm.points, style, joins.duplicate(), arm.radii, crossing.host, false, end)
		error = built.get("error", "")
		if not error.is_empty(): break
		changes.append({"parent": _site.props, "added": built.node})
		for lot: Dictionary in plan.regions:
			if lot.kind == "construction" and _road_crosses_lot(built.region, lot, plan.regions):
				error = "Улица пересекает участок «%s»." % lot.name
				break
		if not error.is_empty(): break
		error = _site.road_passage(built.region, plan.regions).get("error", "")
		if not error.is_empty(): break
		plan.regions.append(built.region)
		changed[id] = built.region
		if side == 0:
			first = id
			joins.opposite = id
	if error.is_empty():
		plan.upgrade_local_layers()
		var errors: Array[String] = plan.validation_errors(_site.extent)
		if not errors.is_empty(): error = errors[0]
	if not error.is_empty():
		for change in changes: change.added.free()
		return {"error": error}
	return {"plan": plan, "roads": changed, "changes": changes, "id": first, "loop": false,
		"new_road": true, "crossing": true}


func _road_link_host(plan: Resource, link: Dictionary) -> Dictionary:
	var index: int = plan.index_of(link.get("host", ""))
	return plan.regions[index] if index >= 0 else {}


func _road_finish_error(plan: Resource, finish: Dictionary, points: PackedVector2Array) -> String:
	if finish.is_empty(): return ""
	var index: int = plan.index_of(finish.host)
	if index < 0: return "Дорога у конца ответвления больше недоступна."
	var host: Dictionary = plan.regions[index]
	var reverse := points.duplicate()
	reverse.reverse()
	if finish.fraction in [0.0, 1.0]:
		return Site.Math.road_end_error(Site.Math.road_end_profile(host, int(finish.fraction)), reverse,
			float(host.parameters.width_m))
	return Site.Math.road_branch_error(host, finish.fraction, reverse)


func _update_road_dependents(plan: Resource, previous: Array, changed: Dictionary,
		changes: Array[Dictionary], conflict := {}, staged_houses := {}, edit := {}) -> String:
	var junction: Dictionary = edit.get("junction", {})
	var styles: Dictionary = edit.get("styles", {})
	# Hosts precede their connections in the plan, so one pass follows a whole chain.
	for index in plan.regions.size():
		var branch: Dictionary = plan.regions[index]
		var join: Dictionary = branch.get("road_end_join", branch.get("road_join", {})).duplicate()
		var host_id: String = join.get("host", "")
		var source_id: String = join.get("opposite", "")
		var finish: Dictionary = branch.get("road_finish_join", {})
		var finish_moved := changed.has(finish.get("host", ""))
		var start_moved := changed.has(host_id) or changed.has(source_id)
		if not start_moved and not finish_moved: continue
		var host: Dictionary = plan.regions[plan.index_of(host_id)] if not join.is_empty() else {}
		var points: PackedVector2Array = branch.points_m.duplicate()
		conflict.point = points[0]
		if start_moved and join.has("end"):
			points[0] = host.points_m[0 if join.end == 0 else -1]
		elif start_moved:
			if branch.id == junction.get("source", ""):
				var anchor := Site.Math.road_branch_anchor(host, junction.point)
				if anchor.is_empty() or Vector2(anchor.point).distance_to(junction.point) > 0.05:
					return "Перекрёсток не помещается в этой точке основной дороги."
				points[0] = anchor.point
				join.fraction = anchor.fraction
			elif source_id.is_empty():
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
		if finish_moved:
			var finish_host: Dictionary = plan.regions[plan.index_of(finish.host)]
			points[-1] = Site.Math.road_branch_frame(finish_host, finish.fraction).origin
		var finish_error := _road_finish_error(plan, finish, points)
		if not finish_error.is_empty(): return finish_error
		var lifts: PackedFloat32Array = branch.get("road_lift_m", PackedFloat32Array()).duplicate()
		var structure: Dictionary = branch.get("road_structure", {})
		if start_moved and join.has("end") and not structure.get("span", false) and (not lifts.is_empty() or host.has("road_lift_m")):
			lifts = _road_lifts(branch)
			var host_lifts := _road_lifts(host)
			lifts[0] = host_lifts[0 if join.end == 0 else -1]
		var style: int = styles.get(branch.id, _site.road_style(branch))
		var saved_width := 0.0
		if not styles.is_empty() and not (edit.get("resize", false) and styles.has(branch.id)):
			saved_width = float(branch.parameters.width_m)
		var built := _site.make_road(branch.id, points, style, join, Site.Math.road_radii(branch), host,
			branch.get("closed_loop", false), finish, lifts, structure, _road_link_host(plan, finish), true,
			saved_width, Site.Math.road_widths_for_points(branch, points))
		if built.has("error"): return str(built.error)
		for key in ["curb_style", "ring_curb_offset_m"]:
			if branch.has(key): built.region[key] = branch[key]
		plan.regions[index] = built.region
		changed[branch.id] = built.region
		changes.append({"parent": _site.props, "added": built.node, "removed": _site.find_piece(Site.ROAD, branch.id)})
	for lot: Dictionary in plan.regions:
		if lot.get("kind") != "construction": continue
		var old_road := _site.road_for_lot(previous, lot)
		if not changed.has(old_road.get("id", "")): continue
		var road: Dictionary = changed[old_road.id]
		conflict.point = Site.Math.plot_frame(lot) * Site.Math.plot_rect(lot).get_center()
		if _road_crosses_lot(road, lot, plan.regions):
			return "Улица пересекает участок «%s»." % lot.name
		var fence := _site.find_piece(Site.LOT_FENCE, lot.id)
		if fence != null:
			var rebuilt := _site.make_lot_fence(lot, road,
				int(fence.get_meta(Site.LOT_FENCE_STYLE, 0)), int(fence.get_meta(Site.LOT_GATE_STYLE, 0)),
				fence.get_meta(Site.LOT_FENCE_ASSET, ""))
			if rebuilt.has("error"):
				return "После правки улицы не помещается ограда участка «%s»." % lot.name
			changes.append({"parent": _site.props, "added": rebuilt.node, "removed": fence})
		var house: Node3D = staged_houses.get(lot.id, _site.find_piece(Site.HOUSE, lot.id))
		if house == null: continue
		var approach := _site.build_approach(house, road, lot)
		if approach == null: return "После правки к дому «%s» не помещается подход." % house.name
		if staged_houses.has(lot.id):
			house.add_child(approach)
			var balcony_error := _site.rebuild_house_balconies(lot, house, _site.find_piece(Site.HOUSE, lot.id))
			if not balcony_error.is_empty(): return balcony_error
		else:
			changes.append({"parent": house, "added": approach, "removed": house.get_node_or_null("Подход"), "road": road})
			_site.stage_apron_connection(house, lot, approach, changes)
	conflict.erase("point")
	return Grade.stage_moved_bridges(_site, previous, changed, changes)


func _stage_road_medians(plan: Resource, changed: Dictionary, changes: Array[Dictionary]) -> void:
	var replacements := {}
	for change in changes:
		var node: Node3D = change.added
		if node.has_meta(Site.ROAD): replacements[node.get_meta(Site.ROAD)] = node
	var affected := changed.duplicate()
	for road: Dictionary in changed.values():
		for key in ["road_join", "road_finish_join"]:
			var host: String = road.get(key, {}).get("host", "")
			if host.is_empty() or affected.has(host): continue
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


func _place_house_variant(lot: Dictionary, plan: Resource) -> void:
	var path := _house_variant_dir.path_join(_house_variant.file)
	var recipe := ResourceLoader.load(path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	if recipe == null or not recipe.has_meta(&"house_styles"):
		_message("Вариант дома недоступен по этому адресу.")
		return
	var output := _site.make_house_variant(lot, _site.road_for_lot(plan.regions, lot), recipe)
	if output.has("error"):
		_message(output.error)
		return
	_commit_facade("Поставить вариант дома", [{"parent": _site.props, "added": output.node}], [],
		[], false, output.get("basement_patch", {}))
	_message("Вариант поставлен. Его детали и комнаты можно редактировать отдельно.")


func _build_house(id: String, styles: Dictionary) -> void:
	var plan := _site.read_plan()
	var index: int = plan.index_of(id)
	if index < 0: return
	var lot: Dictionary = plan.regions[index]
	var output := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), styles)
	if output.has("error"):
		_message(output.error)
		return
	var house := output.node as Node3D
	var error := _site.use_house_contour(house)
	if not error.is_empty():
		house.free()
		_message(error)
		return
	var shared := _site.make_house(lot, _site.road_for_lot(plan.regions, lot), house.get_meta(Site.STYLES), house)
	house.free()
	if shared.has("error"):
		_message(shared.error)
		return
	if _commit("Собрать фасад дома", plan, shared.node, _site.find_piece(Site.HOUSE, id)):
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
	if _affects_road_finish(added) or _affects_road_finish(removed) or _has_roadside(map):
		map.queue_native_road_finish()
	if _active and scene == _scene:
		_refresh_cards()
		_plugin.update_overlays()


func _own_branch(node: Node, scene: Node) -> void:
	node.owner = scene
	for child in node.get_children(): _own_branch(child, scene)


func draw(overlay: Control) -> void:
	if not _active or _traversal_gizmo: return
	var camera := _camera
	if not is_instance_valid(camera):
		var viewport := EditorInterface.get_editor_viewport_3d(0)
		if viewport != null: camera = viewport.get_camera_3d()
	if not is_instance_valid(camera): return
	if _mode == 0 and _tool == "select":
		_draw_map_selection(overlay, camera)
		return
	if _mode == 0:
		_draw_construction_cursor(overlay, camera)
	if _tool == "traversal":
		_draw_traversal(overlay, camera)
		return
	if _tool in ["contour", "open_contour"]:
		_draw_contour(overlay, camera)
		return
	if _room_props != null:
		_draw_rooms(overlay, camera)
		return
	if _mode == 1 and _tool in FACADE_TOOLS:
		_draw_facade_target(overlay, camera)
		return
	if _tool == "level":
		_draw_level(overlay, camera)
		return
	if _tool == "roadside":
		_draw_roadside(overlay, camera)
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
	if _tool == "water_level":
		_draw_water_level(overlay, camera)
		return
	if _tool == "bridge":
		_draw_bridge(overlay, camera)
		return
	if _tool == "hedge":
		_draw_hedge(overlay, camera)
		return
	for region: Dictionary in _site.read_plan().regions:
		if region.kind == "construction" and region.id != _lot_edit.get("id", ""):
			_outline(overlay, camera, Site.Math.plan_controls(region), SELECTED if region.id == _selected else OUTLINE)
	if _tool == "house" and not _house_outline.is_empty():
		var color := SELECTED if _house_outline.fits else Color("f18b78")
		var outline: PackedVector2Array = _house_outline.outline
		if _house_outline.has("basement_y"):
			var y: float = _house_outline.basement_y + 0.1
			for i in outline.size():
				var a := outline[i] + _site.origin
				var b := outline[(i + 1) % outline.size()] + _site.origin
				_draw_grid_segment(overlay, camera, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), color, 2.0)
		else:
			_outline(overlay, camera, outline, color)
		for part: PackedVector2Array in _house_outline.get("attachments", []):
			_outline(overlay, camera, part, color)
	if _tool == "lot" and not _lot_edit.is_empty():
		_draw_lot_edit(overlay, camera)
		return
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
			valid = valid and not _road_passage.has("error") and not _through_preview.has("error")
			_draw_road_line(overlay, camera, road, SELECTED if valid else Color("f18b78"), _tool in ROAD_TOOLS, profile)
			_draw_grade_warnings(overlay, camera)
			_draw_road_passage(overlay, camera, _road_passage)
			_draw_through_crossing(overlay, camera, road)
	_draw_join_hint(overlay, camera, hint)


func _draw_through_crossing(overlay: Control, camera: Camera3D, road: Dictionary) -> void:
	if _through_preview.is_empty(): return
	var crossing := _through_preview
	var at: Vector2 = crossing.point + _site.origin
	var marker := Vector3(at.x, float(crossing.height) + 0.13, at.y)
	if camera.is_position_behind(marker): return
	var color := Color("f18b78") if crossing.has("error") else SELECTED
	var host: Dictionary = crossing.host
	var draft_outline := Site.Math.road_end_outline(road, Site.Math.road_curve(road), {})
	var host_outline := Site.Math.road_end_outline(host, Site.Math.road_curve(host), {})
	for area in Geometry2D.intersect_polygons(draft_outline, host_outline):
		if not Geometry2D.is_point_in_polygon(crossing.point, area): continue
		var pixels := PackedVector2Array()
		for vertex in area:
			var world := vertex + _site.origin
			pixels.append(camera.unproject_position(Vector3(world.x, marker.y, world.y)))
		overlay.draw_colored_polygon(pixels, Color(color, 0.34))
		break
	_draw_overlay_marker(overlay, camera.unproject_position(marker), color, crossing.get("error", "Перекрёсток"))


func _draw_water_level(overlay: Control, camera: Camera3D) -> void:
	if _water_level_target.is_empty(): return
	var color := Color("f18b78") if not str(_water_level_preview.get("error", "")).is_empty() else SELECTED
	var shore: PackedVector3Array = _water_level_preview.get("shore", PackedVector3Array())
	for i in range(0, shore.size(), 2):
		_water_level_segment(overlay, camera, shore[i], shore[i + 1], color)
	for record in _water_level_preview.get("affected", []):
		var profile: Dictionary = _water_level_preview.get("profiles", {}).get(record.id, {})
		if not profile.is_empty():
			_draw_river_outline(overlay, camera, profile, color)
		for i in [0, record.points_m.size() - 1]:
			var at: Vector2 = record.points_m[i] + _site.origin
			var level: float = record.native_water.get("source_m" if i == 0 else "end_m", _water_level_value)
			if not profile.is_empty(): level = profile.start if i == 0 else profile.finish
			var point := Vector3(at.x, level, at.y)
			if not camera.is_position_behind(point):
				_draw_overlay_marker(overlay, camera.unproject_position(point), color, "%s · %.2f м" % [record.name, level])


func _water_level_segment(overlay: Control, camera: Camera3D, start: Vector3, finish: Vector3, color: Color) -> void:
	if not camera.is_position_behind(start) and not camera.is_position_behind(finish):
		overlay.draw_line(camera.unproject_position(start), camera.unproject_position(finish), color, 2.0, true)


func _draw_river(overlay: Control, camera: Camera3D) -> void:
	var color := Color("f18b78") if _river_preview.has("error") else Color("8ce1e8")
	if _river_preview.has("outline"):
		_draw_river_outline(overlay, camera, _river_preview, color)
		for branch: Dictionary in _river_preview.get("branches", []):
			_draw_river_outline(overlay, camera, branch, color)
	elif _river_preview.has("error"):
		for index in range(1, _path_points.size()):
			_segment(overlay, camera, _path_points[index - 1], _path_points[index], color)
	for index in _path_points.size():
		var point := _path_points[index] + _site.origin
		var at := Vector3(point.x, _river_settings.source_m, point.y)
		if _river_preview.has("axis"):
			at.y = Watercourse.level_at(_river_preview, _river_preview.axis.get_closest_offset(_path_points[index]))
		if at.is_finite() and not camera.is_position_behind(at):
			var selected := index == _river_point or index == _river_width_point or index == _river_level_point
			overlay.draw_circle(camera.unproject_position(at), 6.0 if selected else 4.0, SELECTED)
			if index == _river_width_point and _river_preview.has("axis"):
				var axis: Curve2D = _river_preview.axis
				var width := Watercourse.width_at(_river_preview, axis.get_closest_offset(_path_points[index]))
				_draw_overlay_marker(overlay, camera.unproject_position(at), color, "%.2f м" % width)
	if _can_extend_river():
		_draw_river_cursor(overlay, camera)
	elif _path_points.is_empty() and not _river_hover_water.is_empty() and _river_hover_host.is_empty():
		var at: Vector3 = _river_hover_water.position
		if not camera.is_position_behind(at):
			_draw_overlay_marker(overlay, camera.unproject_position(at), color, "Озеро · %.2f м" % at.y)


func _draw_construction_cursor(overlay: Control, camera: Camera3D) -> void:
	if not _cursor_pixel.is_finite() or camera.get_viewport() != _cursor_viewport:
		return
	if _surface_cursor.is_empty():
		_surface_grid.hide()
		_draw_overlay_marker(overlay, _cursor_pixel, SurfaceCursor.INVALID_COLOR, "Нет подходящей опоры")
		return
	var at: Vector3 = _surface_cursor.position
	var support: Vector3 = _surface_cursor.surface_position
	if camera.is_position_behind(at) or camera.is_position_behind(support):
		_surface_grid.hide()
		return
	_surface_grid.show_on(camera.get_world_3d().scenario, _surface_cursor,
		camera.global_position.distance_to(support), _site.terrain)
	var color := SurfaceCursor.color_for(_surface_cursor)
	var step: float = _surface_cursor.get("step", 0.0)
	var mode := "Стык" if _surface_cursor.get("linked", false) else ("Сетка %.2f м" % step if step > 0.0 else "Точная точка")
	var label := "%s · %s · %.2f м" % [mode, _surface_cursor.get("kind", "Опора"), at.y]
	var screen := camera.unproject_position(at)
	if at.distance_squared_to(support) > 0.0025:
		var foot := camera.unproject_position(support)
		overlay.draw_line(foot, screen, Color("182125"), 5.0, true)
		overlay.draw_line(foot, screen, color, 2.0, true)
	if _surface_cursor.has("error"): label = str(_surface_cursor.error)
	var center := Color("182125")
	overlay.draw_circle(screen, 10.0, center, false, 4.0, true)
	_draw_overlay_marker(overlay, screen, color, label)
	overlay.draw_circle(screen, 2.5, color, true, -1.0, true)

func _draw_overlay_marker(overlay: Control, screen: Vector2, color: Color, label: String) -> void:
	overlay.draw_circle(screen, 7.0, color, false, 2.0, true)
	var text_position := screen + Vector2(12, -8)
	var font := overlay.get_theme_default_font()
	overlay.draw_string_outline(font, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, 3, Color("223134"))
	overlay.draw_string(font, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, color)


func _draw_river_cursor(overlay: Control, camera: Camera3D) -> void:
	var last := _path_points[-1] + _site.origin
	var level: float = _river_preview.get("finish", _river_settings.end_m)
	var start := Vector3(last.x, level, last.y)
	var target: Vector3 = _river_hover_water.get("position", _site.global_surface(_pointer)) + Vector3.UP * 0.10
	if not _river_cursor_join.is_empty():
		var point: Vector2 = _river_cursor_join.point + _site.origin
		target = Vector3(point.x, _river_cursor_join.level, point.y)
	if not target.is_finite() or camera.is_position_behind(start) or camera.is_position_behind(target):
		return
	var tip := camera.unproject_position(target)
	var color := Color("b5dce0b8")
	overlay.draw_dashed_line(camera.unproject_position(start), tip, color, 2.0, 7.0)
	if not _river_cursor_join.is_empty():
		var kind := "Канал" if str(_river_cursor_join.target.id).begins_with("@/") else "Река"
		_draw_overlay_marker(overlay, tip, color, "%s · %.2f м" % [kind, target.y])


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
		var color := Color("f18b78") if profile.has("error") or not _room_stair_entry_error(profile).is_empty() else SELECTED
		if profile.has("error"):
			_segment(overlay, camera, points[0], points[1], color)
			_segment(overlay, camera, points[1], points[2], color)
		_draw_ground_handles(overlay, camera, points, color, _stair_drag, 1)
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


func _roadside_cards() -> void:
	if _row_settings.is_empty(): return
	var kinds := ["hedge", "lamp", "tree"]
	var kind: String = _row_settings.kind
	var on_road: bool = _row_settings.edge < 0
	_roadside_option("Объект", ["Изгородь", "Фонари", "Деревья"], kinds.find(kind), func(index: int):
		_row_settings.kind = kinds[index]
		_row_settings.variant = 0
		_row_settings.skipped = PackedInt32Array()
		_row_settings.gaps = []
		_preview_roadside()
		_refresh_cards())
	var sides := ["Слева", "Справа"] if on_road else ["Снаружи", "Внутри"]
	var side := _choice_card("Сторона", sides, 0 if _row_settings.side > 0 else 1)
	side.tooltip_text = "Сторона по направлению стрелки от начала улицы к концу." if on_road else ""
	side.item_selected.connect(func(index: int):
		_row_settings.side = 1 if index == 0 else -1
		_preview_roadside())
	if kind != "hedge":
		var variants := ["Уличный", "Бумажный"] if kind == "lamp" else ["Дуб", "Берёза"]
		_roadside_option("Вариант", variants, _row_settings.variant, func(index: int):
			_row_settings.variant = index
			_preview_roadside())
		_roadside_number("Шаг", "spacing", 1.5, 30.0, 0.25, "м")
	_roadside_number("Отступ", "offset", 0.35, 15.0, 0.1, "м")
	_roadside_number("Начало", "start", 0, 100, 1, "%", 100.0)
	_roadside_number("Конец", "end", 0, 100, 1, "%", 100.0)
	var saved := Roadside.row(_site.props, _row_settings.id)
	var apply := _button("Сохранить ряд" if saved == null else "Сохранить изменения", "WorkshopCardButton", "Save")
	apply.pressed.connect(_commit_roadside)
	_cards.add_child(apply)
	if saved != null:
		var add := _button("Добавить ряд", "WorkshopCardButton", "Add")
		add.tooltip_text = "Сохраняет выбор улицы и стороны для нового ряда."
		add.pressed.connect(_new_roadside_row)
		_cards.add_child(add)
		var remove := _button("Убрать ряд", "WorkshopCardButton", "Remove")
		remove.pressed.connect(func():
			_row_settings = {}
			_row_layout = {}
			_commit_facade("Убрать оформление", [{"parent": _site.props, "added": null, "removed": saved}])
			_message(INSTRUCTIONS.roadside))
		_cards.add_child(remove)


func _new_roadside_row() -> void:
	_row_source = null
	_row_settings.id = ""
	_row_settings.skipped = PackedInt32Array()
	_row_settings.gaps = []
	_preview_roadside()
	_refresh_cards()
	_message("Выберите объект и отступ нового ряда, затем нажмите Enter.")


func _roadside_option(title: String, labels: Array, selected: int, change: Callable) -> void:
	_choice_card(title, labels, selected).item_selected.connect(change)


func _choice_card(title: String, labels: Array, selected: int, container: Container = null) -> OptionButton:
	var card := VBoxContainer.new()
	var label := Label.new()
	label.text = title
	card.add_child(label)
	var options := OptionButton.new()
	for caption: String in labels: options.add_item(caption)
	options.select(selected)
	card.add_child(options)
	(_cards if container == null else container).add_child(card)
	return options


func _roadside_number(title: String, key: String, low: float, high: float, step: float, unit: String, scale := 1.0) -> void:
	var control := _numeric_card(title, _row_settings[key] * scale, low, high, step, unit)
	control.value_changed.connect(func(value: float):
		_row_settings[key] = value / scale
		_preview_roadside())


func _has_roadside(map: EmberMapLoader) -> bool:
	var props := map.get_node_or_null("Props")
	return props != null and props.get_children().any(func(node: Node): return node.has_meta(Roadside.TAG))


func _roadside_click(point: Vector2, existing: bool, camera: Camera3D = null, pixel := Vector2.ZERO) -> void:
	var plan := _site.read_plan()
	if existing:
		var best := 1.35
		var selected: Node3D
		for child in _site.props.get_children():
			if not child.has_meta(Roadside.TAG): continue
			var settings: Dictionary = child.get_meta(Roadside.TAG)
			var layout := Roadside.layout(_site, plan.regions, settings)
			for slot: Dictionary in layout.get("slots", []):
				var distance: float = point.distance_to(slot.point)
				if distance >= best: continue
				best = distance
				selected = child
		if selected == null:
			_message("Щёлкните ближе к готовому ряду.")
			return
		_row_source = selected
		_row_settings = selected.get_meta(Roadside.TAG).duplicate(true)
		_selected = _row_settings.host
	elif _toggle_roadside_gap(point):
		_preview_roadside()
		return
	else:
		var road := _road_at_cursor(plan, camera, pixel) if camera != null else _road_at(plan, point)
		var host := road if not road.is_empty() else _site.lot_at(plan.regions, point)
		if host.is_empty():
			_message(INSTRUCTIONS.roadside)
			return
		var edge := -1
		if road.is_empty():
			var corners := Site.Math.plan_controls(host)
			var best := INF
			for i in corners.size():
				var near := Geometry2D.get_closest_point_to_segment(point, corners[i], corners[(i + 1) % corners.size()])
				var distance := point.distance_squared_to(near)
				if distance >= best: continue
				best = distance
				edge = i
		var side := 1
		if not road.is_empty():
			var previous := int(_row_settings.side) if _row_settings.get("host") == host.id else 1
			side = Roadside.road_side(road, point, previous)
		_row_source = null
		_row_settings = {"id": "", "host": host.id, "edge": edge, "kind": "hedge", "side": side,
			"offset": 0.95, "start": 0.02, "end": 0.98, "spacing": 5.0, "variant": 0,
			"skipped": PackedInt32Array(), "gaps": []}
		_selected = host.id
	_preview_roadside()
	_refresh_cards()


func _toggle_roadside_gap(point: Vector2) -> bool:
	var best := 0.9
	var selected := {}
	for slot: Dictionary in _row_layout.get("slots", []):
		var distance := point.distance_to(slot.point)
		if distance >= best: continue
		best = distance
		selected = slot
	if selected.is_empty() or selected.reason not in ["", "Ручной пропуск"]: return false
	if _row_settings.kind == "hedge":
		var fraction: float = selected.fraction
		var gaps: Array = _row_settings.gaps
		for gap: Vector2 in gaps:
			if fraction >= gap.x and fraction <= gap.y:
				gaps.erase(gap)
				return true
		var radius: float = 0.95 / _row_layout.length
		gaps.append(Vector2(maxf(0.0, fraction - radius), minf(1.0, fraction + radius)))
	else:
		var skipped: PackedInt32Array = _row_settings.skipped
		var index := skipped.find(selected.index)
		if index < 0: skipped.append(selected.index)
		else: skipped.remove_at(index)
		_row_settings.skipped = skipped
	return true


func _preview_roadside() -> void:
	if _row_settings.is_empty() or _site == null: return
	_row_layout = Roadside.layout(_site, _site.read_plan().regions, _row_settings)
	if _row_layout.is_empty():
		_message("Конец ряда должен быть дальше начала на выбранной линии.")
	else:
		var blocked := 0
		for slot: Dictionary in _row_layout.slots:
			if not slot.reason.is_empty(): blocked += 1
		var summary := "Оранжевые метки — пропуски. Наведите курсор, чтобы увидеть причину." if blocked > 0 else "Щёлкните по метке, чтобы оставить проход. Enter сохраняет ряд."
		_message(summary)
	_plugin.update_overlays()


func _commit_roadside() -> void:
	_preview_roadside()
	if _row_layout.is_empty(): return
	var saved := Roadside.row(_site.props, _row_settings.id)
	if saved == null and _row_settings.id.is_empty(): _row_settings.id = "row_%s" % Time.get_ticks_usec()
	var row := Node3D.new()
	row.name = {"hedge": "Изгородь вдоль линии", "lamp": "Фонари вдоль линии", "tree": "Деревья вдоль линии"}[_row_settings.kind]
	row.set_meta(Roadside.TAG, _row_settings.duplicate(true))
	_commit_facade("Сохранить оформление вдоль линии", [{"parent": _site.props, "added": row, "removed": saved}])
	_message("Ряд сохранён в сцене. Ctrl + Z отменяет правку.")


func _draw_roadside(overlay: Control, camera: Camera3D) -> void:
	if _row_layout.is_empty(): return
	var continuous: bool = _row_settings.kind == "hedge"
	var green := Color("b1e5a3")
	var orange := Color("ffc381")
	if _row_settings.edge < 0:
		var guide: Transform2D = _row_layout.guide
		var end := guide.origin + guide.y * 0.7
		_segment(overlay, camera, guide.origin - guide.y * 0.7, end, OUTLINE)
		for side in [-1.0, 1.0]:
			_segment(overlay, camera, end, end - guide.y * 0.32 + guide.x * side * 0.22, OUTLINE)
	for points: PackedVector2Array in _row_layout.runs:
		for i in range(1, points.size()): _segment(overlay, camera, points[i - 1], points[i], green)
	var hover := {}
	var nearest := 0.85
	for slot: Dictionary in _row_layout.slots:
		var distance: float = _pointer.distance_to(slot.point)
		if distance < nearest:
			hover = slot
			nearest = distance
		if continuous and int(slot.index) % 3 != 0: continue
		var at := _site.global_surface(slot.point) + Vector3.UP * 0.18
		if not at.is_finite() or camera.is_position_behind(at): continue
		var tint := green if slot.reason.is_empty() else orange
		overlay.draw_circle(camera.unproject_position(at), 3.0 if continuous else 5.0, tint, true, -1.0, true)
	if not hover.is_empty():
		var at := _site.global_surface(hover.point) + Vector3.UP * 0.2
		if at.is_finite() and not camera.is_position_behind(at):
			var reason: String = hover.reason
			_draw_overlay_marker(overlay, camera.unproject_position(at), green if reason.is_empty() else orange,
				"Оставить проход" if reason.is_empty() else reason)


func _draw_hedge(overlay: Control, camera: Camera3D) -> void:
	var points := _path_points.duplicate()
	if _pointer.is_finite() and (points.is_empty() or points[-1].distance_to(_pointer) >= 0.75):
		points.append(_pointer)
	if points.size() >= 2:
		var samples := Site.Math.path_curve(points).get_baked_points()
		for index in range(1, samples.size()):
			_segment(overlay, camera, samples[index - 1], samples[index], SELECTED)
	_draw_ground_handles(overlay, camera, points, SELECTED)


func _draw_bridge(overlay: Control, camera: Camera3D) -> void:
	var pixels := PackedVector2Array()
	for anchor: Dictionary in [_bridge_start, _bridge_hover]:
		if anchor.is_empty(): continue
		var at := _site.global_surface(anchor.point)
		if anchor.has("deck_y"):
			var point: Vector2 = anchor.point + _site.origin
			at = Vector3(point.x, anchor.deck_y, point.y)
		if not at.is_finite() or camera.is_position_behind(at): continue
		var pixel := camera.unproject_position(at + Vector3.UP * 0.12)
		pixels.append(pixel)
		var color := SELECTED if not anchor.link.is_empty() else Color("e5efe7")
		overlay.draw_circle(pixel, 7.0, Color("24312b"), true, -1.0, true)
		overlay.draw_circle(pixel, 5.0, color, true, -1.0, true)
	var color := Color("f18b78") if _bridge_preview.has("error") else SELECTED
	var stations: Array = _bridge_preview.get("stations", [])
	for index in range(1, stations.size()):
		var a: Transform3D = stations[index - 1]
		var b: Transform3D = stations[index]
		for side: float in [-1.0, 0.0, 1.0]:
			var start := _site.props.to_global(a * Vector3(side, 0.03, 0))
			var end := _site.props.to_global(b * Vector3(side, 0.03, 0))
			if not camera.is_position_behind(start) and not camera.is_position_behind(end):
				overlay.draw_line(camera.unproject_position(start), camera.unproject_position(end), color, 2.0, true)
	for pier: Dictionary in _bridge_preview.get("piers", []):
		var at: Vector3 = pier.frame.origin
		var top := _site.props.to_global(Vector3(at.x, pier.top, at.z))
		var foot := _site.props.to_global(Vector3(at.x, pier.foot, at.z))
		_water_level_segment(overlay, camera, foot, top, OUTLINE)
		if not camera.is_position_behind(top):
			overlay.draw_circle(camera.unproject_position(top), 4.0, OUTLINE, true, -1.0, true)
	if stations.is_empty() and pixels.size() == 2:
		overlay.draw_line(pixels[0], pixels[1], color, 2.0, true)


func _draw_ground_handles(overlay: Control, camera: Camera3D, points: PackedVector2Array, color: Color, active := -1, accent := -1) -> void:
	for index in points.size():
		var at := _site.global_surface(points[index]) + Vector3.UP * 0.12
		if not at.is_finite() or camera.is_position_behind(at): continue
		var pixel := camera.unproject_position(at)
		var radius := 8.0 if index == accent or index == active else 6.0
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


func _snap_wall_point(at: Vector3) -> Vector3:
	if not _facade_snap: return at
	return Vector3(snappedf(at.x, BUILD_GRID_FINE), snappedf(at.y, BUILD_GRID_FINE), at.z)


func _snap_opening_to_wall(wall: Node3D, options: Dictionary, at: Vector3, door: bool) -> void:
	var margin := Facade.Plot.opening_horizontal_margin(options)
	var first := margin
	var last := Facade.Plot.wall_end(wall) - margin
	if _facade_snap:
		first = ceilf(first / BUILD_GRID_FINE) * BUILD_GRID_FINE
		last = floorf(last / BUILD_GRID_FINE) * BUILD_GRID_FINE
	options.center = at.x
	if first <= last: options.center = clampf(_snap_wall_point(at).x, first, last)
	if not door:
		var top := Facade.Plot.wall_height(wall) - float(options.height) - 0.125
		if _facade_snap: top = floorf(top / BUILD_GRID_FINE) * BUILD_GRID_FINE
		if top >= BUILD_GRID_FINE:
			var bottom := _snap_wall_point(at - Vector3.UP * float(options.height) * 0.5).y
			options.bottom = clampf(bottom, BUILD_GRID_FINE, top)


func _facade_has_draft() -> bool:
	if _tool == "decor": return not _decor_draft.is_empty()
	if _moving_opening: return not _opening_move_hit.is_empty()
	var wall := _facade_selection.get("wall") as Node3D
	return is_instance_valid(wall) and wall.is_inside_tree()


func _sync_facade_actions() -> void:
	if not is_instance_valid(_facade_actions): return
	_facade_actions.visible = _mode == 1 and _tool in FACADE_PLACEMENT_TOOLS and _facade_has_draft()
	if not _facade_actions.visible: return
	var title := "Подтвердить перенос" if _moving_opening else "Подтвердить деталь"
	if _tool in ["door", "window"] and not _moving_opening:
		var wall: Node3D = _facade_selection.wall
		var kind := Site.Plot.placed_opening_kind(wall)
		title = "Подтвердить окно" if _tool == "window" else "Подтвердить дверь"
		if _tool == "door" and kind == Site.Plot.WALL_WINDOW: title = "Заменить окно дверью"
	_facade_apply.text = title + " · Enter"


func _confirm_facade_placement() -> void:
	if not _facade_has_draft(): return
	if _tool == "decor": _apply_decor_draft()
	elif _moving_opening: _move_opening(_opening_move_hit)
	else: _apply_opening()


func _cancel_facade_placement() -> void:
	var moving := _moving_opening
	_moving_opening = false
	_opening_move_hit.clear()
	_decor_placement = ""
	_decor_draft.clear()
	_opening_card = -1
	if not moving:
		_facade_selection.clear()
		_window_draft.clear()
	_refresh_cards()
	_message("Черновик сброшен · " + INSTRUCTIONS[_tool])
	_plugin.update_overlays()


func _draw_wall_grid(overlay: Control, camera: Camera3D, wall: Node3D, side: float) -> void:
	var size := Vector2(Facade.Plot.wall_end(wall), Facade.Plot.wall_height(wall))
	var z := side * (Facade.Plot.wall_depth(wall) * 0.5 + 0.025)
	var world_at := func(point: Vector2) -> Vector3: return wall.to_global(Vector3(point.x, point.y, z))
	_draw_build_grid(overlay, camera, Rect2(Vector2.ZERO, size), BUILD_GRID_FINE, world_at)


func _draw_facade_target(overlay: Control, camera: Camera3D) -> void:
	if _tool == "balcony":
		var color := SELECTED if _balcony_fits else Color("f18b78")
		for i in _balcony_outline.size():
			_draw_grid_segment(overlay, camera, _balcony_outline[i], _balcony_outline[(i + 1) % _balcony_outline.size()], color, 2.5)
		return
	if _drawing_yard_wall and not _yard_wall_start.is_empty():
		if _yard_wall_preview.has("outline"):
			_outline(overlay, camera, _yard_wall_preview.outline, Color("f18b78") if _yard_wall_preview.has("error") else SELECTED)
		return
	if _tool == "decor":
		_draw_wall_decor(overlay, camera)
		return
	var hit := _facade_hover if _splitting_wall or _moving_opening or _facade_selection.is_empty() else _facade_selection
	if _moving_opening and not _opening_move_hit.is_empty(): hit = _opening_move_hit
	var wall := hit.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.is_inside_tree(): return
	var local: Vector3 = hit.local
	if _splitting_wall:
		var cut := snappedf(local.x, BUILD_GRID_FINE)
		var plane: float = hit.side * (Facade.Plot.wall_depth(wall) * 0.5 + 0.025)
		var from := wall.to_global(Vector3(cut, 0, plane))
		var to := from + Vector3.UP * Facade.Plot.wall_height(wall)
		if not camera.is_position_behind(from) and not camera.is_position_behind(to):
			var color := SELECTED if _facade_split_error(wall, cut).is_empty() else Color("f18b78")
			overlay.draw_line(camera.unproject_position(from), camera.unproject_position(to), color, 3.0, true)
		return
	var rect := Rect2(0, 0, Facade.Plot.wall_end(wall), Facade.Plot.wall_height(wall))
	var move_error := false
	var mark := Vector2.INF
	var outline := PackedVector2Array()
	if _tool in ["window", "door"]:
		_draw_wall_grid(overlay, camera, wall, hit.side)
		var door := _tool == "door"
		var options: Dictionary
		if _moving_opening:
			var target := _opening_target(hit)
			options = target.get("options", {})
			move_error = target.has("error")
		elif hit == _facade_selection and not _window_draft.is_empty():
			options = _window_draft
		else:
			var kind := Site.Plot.placed_opening_kind(wall)
			var desired := Site.Plot.WALL_DOOR if door else Site.Plot.WALL_WINDOW
			options = Site.Plot.placed_opening_options(wall, 1.0) if kind == desired and hit.opening else _new_opening_draft(hit)
			var balcony_window: bool = door and kind == Site.Plot.WALL_WINDOW and hit.opening and int(wall.get_meta(Site.Plot.LEVEL_META, 0)) > 0
			move_error = kind != Site.Plot.WALL_SOLID and (kind != desired or not hit.opening) and not balcony_window
		if not options.is_empty():
			rect = Facade.opening_bounds(options)
			outline = Facade.Plot.asset_opening_outline(options)
			mark = Vector2(rect.get_center().x, rect.position.y if door else rect.get_center().y)
			move_error = move_error or not _facade_opening_error(hit, options, door).is_empty()
		else:
			var snapped := _snap_wall_point(local)
			mark = Vector2(snapped.x, snapped.y)
	else:
		for piece in Facade.side_walls(wall):
			var x := wall.to_local(piece.global_position).x
			rect = rect.merge(Rect2(x, 0, Facade.Plot.wall_end(piece), rect.size.y))
	var points := PackedVector2Array()
	var z: float = hit.side * (Facade.Plot.wall_depth(wall) * 0.5 + 0.025)
	if outline.is_empty():
		outline = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
	for corner in outline:
		var point := wall.to_global(Vector3(corner.x, corner.y, z))
		if camera.is_position_behind(point): return
		points.append(camera.unproject_position(point))
	points.append(points[0])
	var color := SELECTED if hit == _facade_selection or _moving_opening else OUTLINE
	if move_error: color = Color("f18b78")
	if mark.is_finite(): overlay.draw_polyline(points, Color("253733"), 4.5, true)
	overlay.draw_polyline(points, color, 2.0, true)
	if mark.is_finite():
		_draw_wall_handle(overlay, camera, wall.to_global(Vector3(mark.x, mark.y, z)), color)
	if _tool == "wall" and hit == _facade_selection:
		_draw_wall_move(overlay, camera, wall)


func _outline(overlay: Control, camera: Camera3D, points: PackedVector2Array, color: Color) -> void:
	for index in points.size():
		_segment(overlay, camera, points[index], points[(index + 1) % points.size()], color, 0.0, 0.0, true)


func _segment(overlay: Control, camera: Camera3D, first: Vector2, last: Vector2, color: Color,
		first_lift := 0.0, last_lift := 0.0, on_deck := false) -> void:
	var a := (_site.construction_global_surface(first) if on_deck else _site.global_surface(first)) + Vector3.UP * first_lift
	var b := (_site.construction_global_surface(last) if on_deck else _site.global_surface(last)) + Vector3.UP * last_lift
	if not a.is_finite() or not b.is_finite() or camera.is_position_behind(a) or camera.is_position_behind(b): return
	overlay.draw_line(camera.unproject_position(a + Vector3.UP * 0.10),
		camera.unproject_position(b + Vector3.UP * 0.10), color, 2.0, true)
